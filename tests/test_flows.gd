extends RefCounted
## Loose filth: falling, pooling, slumping, venting, and the books balancing.


func run(t: TestLog) -> void:
	_falls(t)
	_slab_holds(t)
	_refuse_slumps(t)
	_smog(t)
	_grime(t)


func _falls(t: TestLog) -> void:
	var hv := Hive.new(6, 6, 4)
	hv.effluent[hv.idx(2, 3, 2)] = 5.0
	hv.refuse[hv.idx(4, 2, 1)] = 3.0
	HiveFlows.step(hv)
	t.near(hv.effluent[hv.idx(2, 2, 2)], 5.0, 1e-5, "effluent in a void drops one deck per tick")
	t.near(hv.refuse[hv.idx(4, 1, 1)], 3.0, 1e-5, "refuse in a void drops one deck per tick")
	HiveFlows.step(hv)
	HiveFlows.step(hv)
	for _i in 20:
		HiveFlows.step(hv)
	var sump := hv.deck_filth(0)
	var above := 0.0
	for y in range(1, 4):
		var f := hv.deck_filth(y)
		above += f[0] + f[1]
	t.near(above, 0.0, 1e-5, "nothing solid or liquid is left hanging above the sump")
	t.ok(sump[1] > 4.9, "the effluent reached the sump")
	t.near(hv.filth_total(), 8.0, 1e-3, "falling and spreading conserve mass")
	t.ok(hv.effluent[hv.idx(3, 0, 2)] > 0.0, "effluent spreads across the sump floor")


func _slab_holds(t: TestLog) -> void:
	var hv := TestTower.make(1)
	var c := hv.idx(3, 1, 3)
	hv.effluent[c] = 4.0
	HiveFlows.step(hv)
	var on_deck := hv.deck_filth(1)[1]
	t.ok(on_deck > 3.9 and on_deck < 4.0, "a floor holds effluent, bar a little seepage (%f)" % on_deck)
	t.ok(hv.effluent[hv.idx(3, 0, 3)] > 0.0, "seepage drips onto the cell below")
	for _i in 400:
		HiveFlows.step(hv)
	t.near(hv.filth_total(), 4.0, 1e-3, "seeping and spilling conserve mass")
	t.ok(hv.deck_filth(0)[1] > 2.0, "given time most of it finds its way down (%f)" % hv.deck_filth(0)[1])
	t.ok(TestTower.sane(hv), "no negative or non-finite values")


func _refuse_slumps(t: TestLog) -> void:
	var hv := Hive.new(9, 9, 2)
	var repose := float(hv.cfg["refuse_repose"])
	var c := hv.idx(4, 0, 4)
	hv.refuse[c] = repose * 0.6
	for _i in 50:
		HiveFlows.step(hv)
	t.near(hv.refuse[hv.idx(5, 0, 4)], 0.0, 1e-6, "a pile lower than the angle of repose stays put")
	t.ok(hv.refuse[c] < repose * 0.6 and hv.effluent[c] > 0.0 and hv.smog[c] + hv.smog[hv.idx(5, 0, 4)] > 0.0, "refuse rots into effluent and smog")
	hv = Hive.new(9, 9, 2)
	hv.refuse[c] = repose * 10.0
	for _i in 300:
		HiveFlows.step(hv)
	var side := hv.refuse[hv.idx(5, 0, 4)]
	t.ok(side > repose * 0.5, "a tall pile slumps onto its neighbours (%f)" % side)
	t.ok(hv.refuse[c] - side <= repose * 1.05, "and settles near its angle of repose")
	t.ok(absf(hv.filth_total() - repose * 10.0) < repose * 0.001, "slumping and rotting conserve mass")


func _smog(t: TestLog) -> void:
	var hv := Hive.new(6, 6, 4)
	hv.smog[hv.idx(2, 0, 2)] = 10.0
	for _i in 100:
		HiveFlows.step(hv)
	t.near(hv.removed, 0.0, 1e-9, "smog on the sump deck has nowhere to vent")
	t.near(hv.filth_total(), 10.0, 1e-3, "and is all still there")

	hv = Hive.new(6, 6, 4)
	hv.smog[hv.idx(0, 3, 0)] = 10.0
	HiveFlows.step(hv)
	t.ok(hv.removed > 0.0, "smog at the skin vents")
	t.ok(hv.smog[hv.idx(0, 2, 0)] > 0.0, "smog sinks")
	t.near(hv.filth_total() + hv.removed, 10.0, 1e-3, "vented plus remaining is what there was")

	# A floor slows sinking.
	var open := Hive.new(12, 12, 10)
	var floored := TestTower.make(1)
	open.smog[open.idx(3, 1, 3)] = 10.0
	floored.smog[floored.idx(3, 1, 3)] = 10.0
	HiveFlows.step(open)
	HiveFlows.step(floored)
	t.ok(floored.smog[floored.idx(3, 0, 3)] < open.smog[open.idx(3, 0, 3)], "a floor slows smog sinking")


func _grime(t: TestLog) -> void:
	var hv := Hive.new(6, 6, 2)
	var dirty := hv.idx(1, 0, 1)
	var clean := hv.idx(5, 0, 5)
	var rate := float(hv.cfg["grime_rate"])
	var ticks := int(1.0 / rate)
	for _i in ticks:
		hv.effluent.fill(0.0)
		hv.effluent[dirty] = 100000.0
		HiveFlows.step(hv)
	# Saturated exposure the whole time: grime approaches 1 as 1 - (1 - rate)^ticks.
	t.near(hv.grime[dirty], 1.0 - pow(1.0 - rate, float(ticks)), 0.02, "standing filth grimes a cell up at the configured rate")
	t.ok(hv.grime[dirty] <= 1.0, "grime tops out at 1")
	t.ok(hv.grime[clean] < hv.grime[dirty] * 0.5, "a cell far from it stays cleaner (%f against %f)" % [hv.grime[clean], hv.grime[dirty]])
	var before := hv.grime[dirty]
	hv.effluent.fill(0.0)
	for _i in 50:
		HiveFlows.step(hv)
	t.near(hv.grime[dirty], before, 1e-6, "grime does not wash off by itself")
