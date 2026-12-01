extends RefCounted
## Drop stacks, chutes, outfalls and reclaimers. These call HiveNetworks.step alone, so what
## lands on a floor stays where it landed and can be measured. Expected numbers come from the
## building definitions.

var dry: float      # sewage a hab makes per tick with no water
var refuse: float   # refuse a hab makes per tick
var narrow: float
var wide: float
var chute: float
var plant: float
var plant_yield: float


func run(t: TestLog) -> void:
	var df := HiveDefs.shared()
	dry = df.sewage[df.id_of("hab")] * 0.3
	refuse = df.refuse[df.id_of("hab")]
	narrow = df.capacity[df.id_of("stack")]
	wide = df.capacity[df.id_of("stack_wide")]
	chute = df.capacity[df.id_of("chute")]
	plant = df.capacity[df.id_of("reclaimer")]
	plant_yield = df.yield_[df.id_of("reclaimer")]
	_collect_and_outfall(t)
	_burst(t)
	_reclaim(t)
	_chute(t)


func _stack(hv: Hive, y0: int, kinds: Array) -> void:
	for i in kinds.size():
		TestTower.put(hv, kinds[i], 2, y0 + i, 2)


func _collect_and_outfall(t: TestLog) -> void:
	var hv := TestTower.make(5)
	_stack(hv, 1, ["stack", "stack", "stack", "stack", "stack"])
	TestTower.fill(hv, "hab", 5, 5)
	TestTower.put(hv, "hab", 9, 0, 9)
	t.ok(5.0 * dry < narrow, "(five habs fit in a narrow stack)")
	HiveNetworks.step(hv)
	t.near(hv.effluent[hv.idx(2, 0, 2)], 5.0 * dry, 1e-4, "the stack carries five habs' sewage to the deck below its foot")
	t.near(hv.deck_filth(5)[1], 0.0, 1e-6, "none of it lands on the deck it came from")
	t.near(hv.deck_filth(5)[0], 5.0 * refuse, 1e-4, "with no chute the refuse stays where it was made")
	t.near(hv.effluent[hv.idx(9, 0, 9)], dry, 1e-5, "a hab out of reach of any stack fouls its own cell")
	t.near(hv.flow_load[hv.idx(2, 3, 2)], 5.0 * dry / narrow, 1e-4, "stack load is flow over capacity")
	t.near(hv.produced, hv.filth_total(), 1e-3, "everything made is accounted for")


func _burst(t: TestLog) -> void:
	# A wide stack up top feeding a narrow one below, with more coming down than the narrow
	# part holds.
	var hv := TestTower.make(5)
	_stack(hv, 1, ["stack", "stack", "stack", "stack_wide", "stack_wide"])
	var habs := TestTower.fill(hv, "hab", 5, 45)
	var flow := float(habs) * dry
	t.ok(flow > narrow and flow < wide, "(%d habs overfill a narrow stack but not a wide one)" % habs)
	TestTower.put(hv, "hab", 1, 2, 2)
	HiveNetworks.step(hv)
	t.near(hv.effluent[hv.idx(2, 3, 2)], flow - narrow, 1e-3, "the excess bursts out where the stack narrows")
	t.near(hv.flow_load[hv.idx(2, 3, 2)], flow / narrow, 1e-3, "that section reads over 100%")
	t.near(hv.effluent[hv.idx(2, 4, 2)], 0.0, 1e-6, "the wide section above is fine")
	t.near(hv.effluent[hv.idx(2, 0, 2)], narrow, 1e-3, "the stack delivers its capacity to the outfall")
	t.near(hv.effluent[hv.idx(1, 2, 2)], dry, 1e-5, "a hab beside a full stack lower down cannot discharge")


func _reclaim(t: TestLog) -> void:
	var hv := TestTower.make(3)
	_stack(hv, 1, ["stack", "stack", "stack"])
	TestTower.put(hv, "reclaimer", 3, 1, 2)
	TestTower.fill(hv, "hab", 3, 5)
	HiveNetworks.step(hv)
	var rc := hv.idx(3, 1, 2)
	t.near(hv.removed, 5.0 * dry, 1e-4, "a reclaimer at the foot of the stack treats the flow")
	t.near(hv.effluent[hv.idx(2, 0, 2)], 0.0, 1e-6, "so nothing is dumped below")
	t.near(hv.reclaim_out[rc], 5.0 * dry * plant_yield, 1e-4, "and it yields water")
	TestTower.put(hv, "hab", 5, 1, 2)
	HiveNetworks.step(hv)
	var hab_water := hv.defs.water[hv.defs.id_of("hab")]
	t.near(hv.water_ok[hv.idx(5, 1, 2)], minf(1.0, 5.0 * dry * plant_yield / hab_water), 1e-3, "which goes to its neighbours next tick")

	# Over capacity: two decks of habs send more than the plant takes.
	hv = TestTower.make(3)
	_stack(hv, 1, ["stack_wide", "stack_wide", "stack_wide"])
	TestTower.put(hv, "reclaimer", 3, 1, 2)
	var habs := TestTower.fill(hv, "hab", 3, 45) + TestTower.fill(hv, "hab", 2, 45)
	var flow := float(habs) * dry
	t.ok(flow > plant and flow < wide, "(%d habs out-produce one plant)" % habs)
	HiveNetworks.step(hv)
	t.near(hv.removed, plant, 1e-3, "a reclaimer treats no more than its capacity")
	t.near(hv.effluent[hv.idx(2, 0, 2)], flow - plant, 1e-3, "the rest goes down the outfall")

	# Skimming the sump.
	hv = Hive.new(6, 6, 2)
	TestTower.put(hv, "reclaimer", 2, 0, 2)
	var pool := minf(5.0, plant)
	hv.effluent[hv.idx(3, 0, 2)] = pool
	hv.effluent[hv.idx(5, 0, 5)] = 5.0
	HiveNetworks.step(hv)
	t.near(hv.effluent[hv.idx(3, 0, 2)], 0.0, 1e-6, "a reclaimer skims effluent standing beside it")
	t.near(hv.effluent[hv.idx(5, 0, 5)], 5.0, 1e-6, "but not across the deck")
	t.near(hv.removed, pool, 1e-5, "and what it skims is counted as removed")


func _chute(t: TestLog) -> void:
	var hv := TestTower.make(4)
	for y in range(1, 5):
		TestTower.put(hv, "chute", 2, y, 2)
	var up := TestTower.fill(hv, "hab", 4, 15)
	var down := TestTower.fill(hv, "hab", 2, 15)
	var total := float(up + down) * refuse
	t.ok(float(up) * refuse < chute and total > chute, "(the upper deck fits in the chute, both decks do not)")
	HiveNetworks.step(hv)
	t.near(hv.refuse[hv.idx(2, 0, 2)], chute, 1e-4, "a chute drops refuse at its foot, up to its capacity")
	t.near(hv.deck_filth(4)[0], 0.0, 1e-6, "the upper deck is cleared")
	t.near(hv.deck_filth(2)[0], total - chute, 1e-4, "the lower deck keeps what did not fit")
