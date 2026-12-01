class_name HiveScenario
extends RefCounted
## Ready-made hives. Everything is placed through the same build calls the player uses, so a
## scenario cannot contain anything the rules forbid.


static func empty(w: int = 24, d: int = 24, h: int = 12) -> Hive:
	return Hive.new(w, d, h)


## Columns on deck y in a regular grid, every `pitch` cells starting at `offset`.
static func column_grid(hv: Hive, y: int, kind_name: String, pitch: int = 6, offset: int = 3) -> void:
	var k := hv.defs.id_of(kind_name)
	for z in range(offset, hv.d, pitch):
		for x in range(offset, hv.w, pitch):
			hv.build(k, x, y, z)


## Floor every cell of deck y that a column can reach, except the listed (x, z) holes.
static func floor_deck(hv: Hive, y: int, holes: Dictionary = {}) -> void:
	for z in hv.d:
		for x in hv.w:
			if not holes.has(Vector2i(x, z)):
				hv.place_slab(x, y, z)


## A trunk: `kinds_by_deck[i]` is built at deck y0 + i in column (x, z).
static func trunk(hv: Hive, x: int, z: int, y0: int, kinds_by_deck: Array) -> void:
	for i in kinds_by_deck.size():
		hv.build(hv.defs.id_of(kinds_by_deck[i]), x, y0 + i, z)


## The demonstration hive: a sump deck and five built decks with an open shaft through the
## middle. It is deliberately under-plumbed in places, so that left to run it shows dry
## quarters, bursting stacks, filth collecting low down and the sump filling.
static func starter(rng_seed: int = 1) -> Hive:
	var hv := Hive.new(24, 24, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var top := 5

	var holes := {}
	for z in [11, 12]:
		for x in [11, 12]:
			holes[Vector2i(x, z)] = true
	for y in range(1, top + 1):
		column_grid(hv, y - 1, "column_heavy")
		if y == top:
			# The weak spot: one corner of the top deck stands on a column that is too light.
			hv.demolish(21, y - 1, 21)
			hv.build(hv.defs.id_of("column"), 21, y - 1, 21)
		var deck_holes := holes.duplicate()
		if y >= 3:
			for _i in 6:
				deck_holes[Vector2i(rng.randi_range(0, hv.w - 1), rng.randi_range(0, hv.d - 1))] = true
		floor_deck(hv, y, deck_holes)

	# Water: one trunk that runs out of lift below the top deck, one with a relay pump, one
	# that stops a deck short.
	trunk(hv, 5, 5, 0, ["pump", "riser", "riser", "riser", "riser", "riser"])
	trunk(hv, 17, 17, 0, ["pump", "riser", "riser", "pump", "riser", "riser"])
	trunk(hv, 17, 5, 0, ["pump", "riser", "riser", "riser", "riser"])
	# Sewage: a narrow stack that dumps into the sump, a trunk stack ending at a reclaimer.
	trunk(hv, 7, 5, 1, ["stack", "stack", "stack", "stack", "stack"])
	trunk(hv, 15, 17, 1, ["stack_wide", "stack_wide", "stack_wide", "stack_wide", "stack_wide"])
	hv.build(hv.defs.id_of("reclaimer"), 15, 1, 19)
	# Refuse: one chute for the whole hive.
	trunk(hv, 5, 7, 1, ["chute", "chute", "chute", "chute", "chute"])

	var hab := hv.defs.id_of("hab")
	var fac := hv.defs.id_of("manufactory")
	for y in range(1, top + 1):
		var p_fac := 0.2 if y <= 2 else 0.05
		var p_hab := 0.26 if y <= 2 else 0.45
		for z in hv.d:
			for x in hv.w:
				var roll := rng.randf()
				if roll < p_fac:
					hv.build(fac, x, y, z)
				elif roll < p_fac + p_hab:
					hv.build(hab, x, y, z)
	hv.changed.clear()
	return hv
