extends RefCounted
## The starter hive as a whole: same seed, same result; the books balance; filth goes down.


func run(t: TestLog) -> void:
	var a := HiveScenario.starter(1)
	var b := HiveScenario.starter(1)
	var c := HiveScenario.starter(2)
	t.eq(a.state_hash(), b.state_hash(), "the same seed builds the same hive")
	t.ok(a.state_hash() != c.state_hash(), "a different seed builds a different one")
	var start := Time.get_ticks_usec()
	a.run(300)
	var per_tick := float(Time.get_ticks_usec() - start) / 300.0 / 1000.0
	b.run(300)
	print("  starter hive: %.2f ms per tick (%d cells)" % [per_tick, a.n])
	t.eq(a.state_hash(), b.state_hash(), "300 ticks later the two are still identical")
	t.ok(TestTower.sane(a), "no negative or non-finite values")
	var total := a.filth_total()
	t.ok(absf(a.produced - a.removed - total) <= total * 0.001, "made minus removed equals what is lying about (%f vs %f)" % [a.produced - a.removed, total])
	t.eq(a.events.size(), 0, "the starter hive stands up for 300 ticks")
	t.ok(a.max_stress > 0.2 and a.max_stress < 1.0, "its columns are loaded but within capacity (%f)" % a.max_stress)

	var pop := float(a.stats["pop"])
	t.ok(pop > 5000.0, "it has people in it (%d)" % int(pop))
	var served := float(a.stats["water_served"]) / float(a.stats["water_demand"])
	t.ok(served > 0.1 and served < 0.9, "some of them have water and some do not (%.0f%%)" % (served * 100.0))

	var sump := a.deck_filth(0)
	var top := a.deck_filth(5)
	t.ok(sump[1] > top[1] * 3.0, "effluent collects in the sump (%f against %f on the top deck)" % [sump[1], top[1]])
	var low_smog := a.deck_filth(0)[2] + a.deck_filth(1)[2]
	var high_smog := a.deck_filth(4)[2] + a.deck_filth(5)[2]
	t.ok(low_smog > high_smog, "smog settles low (%f against %f)" % [low_smog, high_smog])
	var grime_low := 0.0
	var grime_high := 0.0
	for i in a.layer:
		grime_low += a.grime[a.layer + i]
		grime_high += a.grime[5 * a.layer + i]
	t.ok(grime_low > grime_high, "the lowest built deck is grimier than the highest (%f against %f)" % [grime_low, grime_high])
