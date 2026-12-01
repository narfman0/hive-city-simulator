class_name TestTower
extends RefCounted
## A small test hive: 12 x 12 x 10, one column line at (3, 3) and a 7 x 7 floor around it on
## each built deck (cells 0..6 in x and z).


static func make(decks: int, column_kind: String = "column_heavy") -> Hive:
	var hv := Hive.new(12, 12, 10)
	var col := hv.defs.id_of(column_kind)
	for y in range(1, decks + 1):
		hv.build(col, 3, y - 1, 3)
		for z in 7:
			for x in 7:
				hv.place_slab(x, y, z)
	return hv


static func put(hv: Hive, kind_name: String, x: int, y: int, z: int) -> bool:
	return hv.build(hv.defs.id_of(kind_name), x, y, z)


static func sane(hv: Hive) -> bool:
	for arr: PackedFloat32Array in [hv.refuse, hv.effluent, hv.smog, hv.grime, hv.store, hv.stress]:
		for v in arr:
			if is_nan(v) or is_inf(v) or v < 0.0:
				return false
	return true


## Build `count` of a kind on deck y, filling free cells of the 7 x 7 floor in reading order.
static func fill(hv: Hive, kind_name: String, y: int, count: int) -> int:
	var k := hv.defs.id_of(kind_name)
	var placed := 0
	for z in 7:
		for x in 7:
			if placed < count and hv.build(k, x, y, z):
				placed += 1
	return placed
