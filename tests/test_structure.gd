extends RefCounted
## Load paths, corrosion and collapse.


func run(t: TestLog) -> void:
	_placement(t)
	_loads(t)
	_failure(t)
	_cascade(t)


func _placement(t: TestLog) -> void:
	var hv := Hive.new(12, 12, 4)
	t.ok(hv.slab_error(3, 1, 3) != "", "no floor without a column below")
	TestTower.put(hv, "column", 3, 0, 3)
	t.eq(hv.slab_error(3, 1, 3), "", "a column makes the cell above it buildable")
	t.eq(hv.slab_error(6, 1, 0), "", "and cells up to three away")
	t.ok(hv.slab_error(7, 1, 3) != "", "but not four away")
	t.ok(hv.slab_error(3, 2, 3) != "", "nor two decks up")
	t.ok(hv.build_error(hv.defs.id_of("hab"), 3, 1, 3) != "", "nothing is built on a void")
	t.ok(hv.place_slab(3, 1, 3), "placing the slab works")
	t.ok(TestTower.put(hv, "hab", 3, 1, 3), "and then building on it")
	t.ok(not TestTower.put(hv, "hab", 3, 1, 3), "but not twice in one cell")
	t.ok(not hv.remove_slab(3, 1, 3), "a floor under a building cannot be pulled")


func _loads(t: TestLog) -> void:
	var df := HiveDefs.shared()
	var cap := df.capacity[df.id_of("column")]
	var own := df.weight[df.id_of("column")]
	var slab := float(df.cfg["slab_weight"])
	var penalty := float(df.cfg["transfer_penalty"])
	var deck := 49.0 * slab  # the 7 x 7 test floor

	var hv := TestTower.make(1, "column")
	HiveStructure.step(hv)
	t.near(hv.stress[hv.idx(3, 0, 3)], (deck + own) / cap, 1e-4, "a column carries the slabs it holds up plus itself")

	# A second deck on a column directly above: the lower column carries both.
	hv = TestTower.make(2, "column")
	HiveStructure.step(hv)
	t.near(hv.stress[hv.idx(3, 1, 3)], (deck + own) / cap, 1e-4, "the upper column carries one deck")
	t.near(hv.stress[hv.idx(3, 0, 3)], (2.0 * deck + 2.0 * own) / cap, 1e-4, "the lower column carries two")

	# Nine slabs of an upper deck on a column that is NOT above the lower one: its load goes
	# through the slab it stands on, with the transfer penalty.
	hv = TestTower.make(1, "column")
	TestTower.put(hv, "column", 4, 1, 3)
	for z in range(2, 5):
		for x in range(3, 6):
			hv.place_slab(x, 2, z)
	HiveStructure.step(hv)
	t.near(hv.stress[hv.idx(4, 1, 3)], (9.0 * slab + own) / cap, 1e-4, "the offset column carries its nine slabs")
	t.near(hv.stress[hv.idx(3, 0, 3)], (deck + own + 9.0 * slab * penalty + own) / cap, 1e-4, "the column below pays the transfer penalty")
	t.ok(penalty > 1.0, "(and the penalty is a penalty)")

	# Two columns the same distance from a slab share it.
	hv = Hive.new(12, 12, 4)
	TestTower.put(hv, "column", 0, 0, 0)
	TestTower.put(hv, "column", 2, 0, 0)
	hv.place_slab(1, 1, 0)
	HiveStructure.step(hv)
	t.near(hv.stress[hv.idx(0, 0, 0)], (0.5 * slab + own) / cap, 1e-5, "tied columns share a slab evenly")
	t.near(hv.stress[hv.idx(2, 0, 0)], (0.5 * slab + own) / cap, 1e-5, "both of them")

	# Weight on the floor counts; grime eats a column's capacity.
	hv = TestTower.make(1, "column")
	TestTower.put(hv, "manufactory", 1, 1, 1)
	hv.refuse[hv.idx(5, 1, 5)] = 100.0
	HiveStructure.step(hv)
	var loaded := deck + own + df.weight[df.id_of("manufactory")] + 100.0 * float(df.cfg["contents_weight"])
	t.near(hv.stress[hv.idx(3, 0, 3)], loaded / cap, 1e-4, "buildings and loose filth add load")
	hv.grime[hv.idx(3, 0, 3)] = 1.0
	HiveStructure.step(hv)
	var rotten := cap * (1.0 - float(df.cfg["corrosion"]))
	t.near(hv.stress[hv.idx(3, 0, 3)], loaded / rotten, 1e-4, "a fully grimed column loses capacity to corrosion")
	t.near(hv.max_stress, loaded / rotten, 1e-4, "max_stress reports the worst column")


func _failure(t: TestLog) -> void:
	var df := HiveDefs.shared()
	# Enough refuse on the floor to load the column to three times its capacity.
	var heap := 3.0 * df.capacity[df.id_of("column")] / float(df.cfg["contents_weight"])
	var hv := TestTower.make(1, "column")
	TestTower.put(hv, "hab", 1, 1, 1)
	hv.refuse[hv.idx(5, 1, 5)] = heap
	hv.produced = heap
	var passes := int(hv.cfg["fail_passes"])
	for _i in passes - 1:
		HiveStructure.step(hv)
	t.ok(hv.kind[hv.idx(3, 0, 3)] != 0, "an overloaded column holds for a while")
	t.ok(hv.stress[hv.idx(3, 0, 3)] > 1.0, "while reading over capacity")
	HiveStructure.step(hv)
	t.eq(hv.kind[hv.idx(3, 0, 3)], 0, "then it fails")
	var slabs := 0
	for i in range(hv.layer, 2 * hv.layer):
		slabs += hv.slab[i]
	t.eq(slabs, 0, "and the deck it held comes down")
	t.eq(hv.kind[hv.idx(1, 1, 1)], 0, "taking its buildings with it")
	t.ok(hv.events.size() >= 50, "the collapse is logged (%d events)" % hv.events.size())
	t.ok(absf(hv.produced - hv.filth_total()) < heap * 0.0001, "rubble is counted as filth made")
	for _i in 3:
		HiveFlows.step(hv)
	t.near(hv.deck_filth(1)[0], 0.0, 1e-4, "the wreckage falls to the deck below")
	t.ok(hv.deck_filth(0)[0] > heap * 0.9, "all of it")

	# Relief: take the weight off in time and the column recovers.
	hv = TestTower.make(1, "column")
	hv.refuse[hv.idx(5, 1, 5)] = heap
	for _i in passes - 1:
		HiveStructure.step(hv)
	hv.refuse[hv.idx(5, 1, 5)] = 0.0
	for _i in passes * 2:
		HiveStructure.step(hv)
	t.ok(hv.kind[hv.idx(3, 0, 3)] != 0, "a column relieved in time stands")
	t.eq(hv.fail_ticks[hv.idx(3, 0, 3)], 0, "and its strain eases off")


func _cascade(t: TestLog) -> void:
	var hv := TestTower.make(3)
	TestTower.put(hv, "hab", 0, 3, 0)
	hv.demolish(3, 0, 3)
	hv.step()
	var slabs := 0
	for i in range(hv.layer, hv.n):
		slabs += hv.slab[i]
	t.eq(slabs, 0, "pulling the bottom column brings down every deck above it")
	t.eq(hv.kind[hv.idx(3, 1, 3)], 0, "including the columns that stood on those decks")
	hv.run(6)
	var rubble := 49.0 * 3.0 * float(hv.cfg["rubble_slab"])
	t.ok(hv.deck_filth(0)[0] > rubble * 0.95, "and the rubble ends up in the sump (%f of %f)" % [hv.deck_filth(0)[0], rubble])
	t.near(hv.deck_filth(1)[0] + hv.deck_filth(2)[0] + hv.deck_filth(3)[0], 0.0, 1e-4, "none of it left hanging where the decks were")
	t.ok(TestTower.sane(hv), "no negative or non-finite values")
