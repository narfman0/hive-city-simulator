extends RefCounted
## Water trunks: lift limits, relays, reach, priority, cisterns, pump work. Expected numbers
## come from the building definitions, so retuning them does not break these.

var lift: int
var pump_cap: float
var hab_water: float


func run(t: TestLog) -> void:
	var df := HiveDefs.shared()
	lift = int(df.lift[df.id_of("pump")])
	pump_cap = df.capacity[df.id_of("pump")]
	hab_water = df.water[df.id_of("hab")]
	t.ok(lift >= 1 and lift <= 6, "these cases need a pump lift between 1 and 6 (it is %d)" % lift)
	_lift(t)
	_reach_and_priority(t)
	_cistern(t)


## A 9-deck tower with a hab on every deck beside a trunk at (2, 2).
func _tower(trunk: Array) -> Hive:
	var hv := TestTower.make(8)
	for y in trunk.size():
		if trunk[y] != "":
			TestTower.put(hv, trunk[y], 2, y, 2)
	for y in 9:
		TestTower.put(hv, "hab", 1, y, 1)
	return hv


func _trunk(pumps: Array, gaps: Array = [], height: int = 9) -> Array:
	var out := []
	for y in height:
		out.append("" if gaps.has(y) else ("pump" if pumps.has(y) else "riser"))
	return out


## Which decks (0..8) have their hab fully served.
func _wet(hv: Hive) -> Array:
	var out := []
	for y in 9:
		if hv.water_ok[hv.idx(1, y, 1)] > 0.999:
			out.append(y)
		elif hv.water_ok[hv.idx(1, y, 1)] > 0.001:
			out.append(-y)
	return out


func _lift(t: TestLog) -> void:
	var hv := _tower(_trunk([0]))
	HiveNetworks.step(hv)
	t.eq(_wet(hv), range(0, lift + 1), "one pump lifts %d decks and no further" % lift)
	t.eq(hv.pressure[hv.idx(2, lift, 2)], 1, "the riser is pressurised at the top of the lift")
	t.eq(hv.pressure[hv.idx(2, lift + 1, 2)], 0, "and dry above it")
	var work := 0.0
	for y in lift + 1:
		work += hab_water * float(y)
	t.near(hv.energy, work, 1e-4, "pump work is amount times decks lifted")

	hv = _tower(_trunk([0, lift]))
	HiveNetworks.step(hv)
	t.eq(_wet(hv), range(0, mini(2 * lift, 8) + 1), "a relay pump inside the reach carries it on")

	hv = _tower(_trunk([0, lift + 2]))
	HiveNetworks.step(hv)
	t.eq(_wet(hv), range(0, lift + 1), "a relay pump beyond the reach has nothing to pump")

	hv = _tower(_trunk([], [0]))
	HiveNetworks.step(hv)
	t.eq(_wet(hv), [], "a trunk with no pump on the sump deck is dry")

	hv = _tower(_trunk([0], [2]))
	HiveNetworks.step(hv)
	t.eq(_wet(hv), [0, 1], "a gap in the trunk cuts off everything above it")


func _reach_and_priority(t: TestLog) -> void:
	var radius := int(HiveDefs.shared().cfg["service_radius"])
	var hv := Hive.new(16, 16, 4)
	TestTower.put(hv, "pump", 2, 0, 2)
	TestTower.put(hv, "hab", 2 + radius, 0, 2)
	TestTower.put(hv, "hab", 3 + radius, 0, 2)
	HiveNetworks.step(hv)
	t.near(hv.water_ok[hv.idx(2 + radius, 0, 2)], 1.0, 1e-6, "a consumer %d cells from the trunk is served" % radius)
	t.near(hv.water_ok[hv.idx(3 + radius, 0, 2)], 0.0, 1e-6, "one a cell further is not")

	# 40 habs on the sump deck and 40 on deck 2 want more than one pump gives; the top eats first.
	hv = TestTower.make(2)
	TestTower.put(hv, "pump", 2, 0, 2)
	TestTower.put(hv, "riser", 2, 1, 2)
	TestTower.put(hv, "riser", 2, 2, 2)
	TestTower.fill(hv, "hab", 0, 40)
	TestTower.fill(hv, "hab", 2, 40)
	t.ok(80.0 * hab_water > pump_cap, "(80 habs out-drink one pump)")
	HiveNetworks.step(hv)
	var low := 0.0
	var high := 0.0
	for i in hv.layer:
		low += hv.got[i]
		high += hv.got[2 * hv.layer + i]
	var want_high := minf(40.0 * hab_water, pump_cap)
	t.near(high, want_high, 1e-3, "the upper deck is served first")
	t.near(low, pump_cap - want_high, 1e-3, "the sump deck gets what is left")
	t.near(float(hv.stats["water_served"]), pump_cap, 1e-3, "the pump's capacity is the ceiling")
	t.near(hv.flow_load[hv.idx(2, 0, 2)], 1.0, 1e-4, "and the trunk reads fully loaded")


func _cistern(t: TestLog) -> void:
	var df := HiveDefs.shared()
	var size := df.store[df.id_of("cistern")]
	var hv := TestTower.make(3)
	TestTower.put(hv, "pump", 2, 0, 2)
	TestTower.put(hv, "riser", 2, 1, 2)
	TestTower.put(hv, "riser", 2, 2, 2)
	TestTower.put(hv, "cistern", 2, 3, 2)
	TestTower.put(hv, "hab", 1, 1, 1)
	var c := hv.idx(2, 3, 2)
	HiveNetworks.step(hv)
	t.near(hv.store[c], minf(pump_cap, size) - hab_water, 1e-3, "spare flow fills the cistern, which feeds the hab below")
	for _i in int(size / pump_cap * 3.0) + 10:
		HiveNetworks.step(hv)
	t.near(hv.store[c], size, 1e-3, "up to its capacity")
	hv.demolish(2, 0, 2)
	HiveNetworks.step(hv)
	t.near(hv.water_ok[hv.idx(1, 1, 1)], 1.0, 1e-6, "with the pump gone the cistern feeds downhill by gravity")
	t.near(hv.store[c], size - hab_water, 1e-3, "and drains as it does")
	TestTower.put(hv, "hab", 1, 3, 1)
	hv.demolish(2, 2, 2)
	HiveNetworks.step(hv)
	t.near(hv.water_ok[hv.idx(1, 3, 1)], 1.0, 1e-6, "it still serves its own deck")
	t.near(hv.water_ok[hv.idx(1, 1, 1)], 0.0, 1e-6, "but not past a break in the trunk")
