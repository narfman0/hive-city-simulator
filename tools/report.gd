extends SceneTree
## Runs the starter hive headless and prints what the sim says, deck by deck.
##   godot --headless -s res://tools/report.gd -- [ticks=1200] [seed=1] [every=0]
## `every=N` prints the table every N ticks instead of only at the end.


func _init() -> void:
	var args := {"ticks": "1200", "seed": "1", "every": "0"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var hv := HiveScenario.starter(int(args["seed"]))
	var ticks := int(args["ticks"])
	var every := int(args["every"])
	var start := Time.get_ticks_usec()
	var seen := 0
	for i in ticks:
		hv.step()
		while seen < hv.events.size():
			var e := hv.events[seen]
			if e["type"] != "slab_fell":
				print("tick %d: %s" % [e["tick"], e["text"]])
			seen += 1
		if every > 0 and hv.tick_no % every == 0 and hv.tick_no < ticks:
			_table(hv)
	var ms := float(Time.get_ticks_usec() - start) / 1000.0 / maxf(1.0, float(ticks))
	_table(hv)
	var total := hv.filth_total()
	print("books: made %.0f - removed %.0f = %.0f, lying about %.0f (off by %.4f%%)" % [hv.produced, hv.removed, hv.produced - hv.removed, total, 100.0 * absf(hv.produced - hv.removed - total) / maxf(total, 1.0)])
	print("%.1f ms per tick over %d ticks; state %s" % [ms, ticks, hv.state_hash().substr(0, 16)])
	quit()


func _table(hv: Hive) -> void:
	var df := hv.defs
	print("--- tick %d: %d people, water %.0f of %.0f, goods %.0f, worst column %.0f%% ---" % [hv.tick_no, hv.stats["pop"], hv.stats["water_served"], hv.stats["water_demand"], hv.goods_total, hv.max_stress * 100.0])
	print("deck  floor  bldgs  watered   refuse  effluent     smog  grime  columns (load %: min..max)")
	for y in range(maxi(hv.top, hv.loose_top), -1, -1):
		var slabs := 0
		var buildings := 0
		var need := 0.0
		var got := 0.0
		var grime := 0.0
		var lo := 1e9
		var hi := 0.0
		var cols := 0
		for i in range(y * hv.layer, (y + 1) * hv.layer):
			slabs += hv.slab[i]
			var k := hv.kind[i]
			if hv.slab[i] == 1:
				grime += hv.grime[i]
			if k == 0:
				continue
			buildings += 1
			if df.water[k] > 0.0:
				need += df.water[k]
				got += df.water[k] * hv.water_ok[i]
			if df.role[k] == HiveDefs.ROLE_COLUMN:
				cols += 1
				lo = minf(lo, hv.stress[i])
				hi = maxf(hi, hv.stress[i])
		var f := hv.deck_filth(y)
		print("%4d  %5d  %5d  %6s%%  %7.0f  %8.0f  %7.0f  %4.0f%%  %s" % [
			y, slabs, buildings, ("%.0f" % (100.0 * got / need)) if need > 0.0 else "-", f[0], f[1], f[2],
			100.0 * grime / maxf(1.0, float(slabs)),
			("%d: %.0f..%.0f" % [cols, lo * 100.0, hi * 100.0]) if cols > 0 else "-",
		])
