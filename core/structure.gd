class_name HiveStructure
extends RefCounted
## Load paths. A column on deck y-1 holds up the slabs of deck y within cfg.span cells of it
## (each slab cell leans on its nearest columns, sharing evenly between ties). Loads are
## summed from the top deck down in one pass:
##
##   slab load   = slab + building + loose contents + anything standing on it as a point load
##   column load = its share of the slabs above + its own weight + the column directly above
##
## A column standing directly on another passes its load straight down. A column with no
## column beneath it rests on the slab, and its load reaches the next columns down multiplied
## by cfg.transfer_penalty: discontinuous load paths are expensive. Columns on the sump deck
## stand on bedrock.
##
## Grime corrodes: capacity shrinks by up to cfg.corrosion at grime 1. A column over capacity
## for cfg.fail_passes passes in a row fails. Slabs left with nothing under them fall, and
## take whatever stood on them along as rubble.


## The columns on deck y-1 that would hold up a slab at (x, y, z): all those at the smallest
## Chebyshev distance within span.
static func columns_under(hv: Hive, x: int, y: int, z: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if y <= 0:
		return out
	var span := int(hv.cfg["span"])
	var base := (y - 1) * hv.layer
	var best := span + 1
	for dz in range(-span, span + 1):
		var zz := z + dz
		if zz < 0 or zz >= hv.d:
			continue
		for dx in range(-span, span + 1):
			var xx := x + dx
			if xx < 0 or xx >= hv.w:
				continue
			var j := base + zz * hv.w + xx
			if hv.defs.role[hv.kind[j]] != HiveDefs.ROLE_COLUMN:
				continue
			var dist := maxi(absi(dx), absi(dz))
			if dist < best:
				best = dist
				out.clear()
				out.append(j)
			elif dist == best:
				out.append(j)
	return out


static func rebuild(hv: Hive) -> void:
	hv.find_top()
	var i := hv.layer
	for y in range(1, hv.top + 1):
		for z in hv.d:
			for x in hv.w:
				if hv.slab[i] == 1:
					var cols := columns_under(hv, x, y, z)
					hv.sup[i] = cols
					hv.supported[i] = 0 if cols.is_empty() else 1
				else:
					hv.sup[i] = null
					hv.supported[i] = 0
				i += 1
	hv.topo_dirty = false


static func step(hv: Hive) -> void:
	# Failures change the support map, which can strand more slabs: repeat until it settles.
	for _pass in hv.h + 1:
		if hv.topo_dirty:
			rebuild(hv)
		_loads(hv)
		if not _fail(hv):
			break
	var worst := 0.0
	for i in (hv.top + 1) * hv.layer:
		if hv.stress[i] > worst:
			worst = hv.stress[i]
	hv.max_stress = worst


static func _loads(hv: Hive) -> void:
	var df := hv.defs
	var layer := hv.layer
	var c := hv.cfg
	var slab_w: float = c["slab_weight"]
	var cont_w: float = c["contents_weight"]
	var store_w: float = c["store_weight"]
	var penalty: float = c["transfer_penalty"]
	var corrosion: float = c["corrosion"]
	var col := hv.col_load
	var point := hv.point_load
	col.fill(0.0)
	point.fill(0.0)
	hv.stress.fill(0.0)
	for y in range(hv.top + 1, 0, -1):
		if y <= hv.top:
			for i in range(y * layer, (y + 1) * layer):
				if hv.slab[i] == 0:
					continue
				var cols: PackedInt32Array = hv.sup[i]
				if cols.is_empty():
					continue
				var bearing := slab_w + df.weight[hv.kind[i]] + point[i] \
						+ (hv.refuse[i] + hv.effluent[i]) * cont_w + hv.store[i] * store_w
				var share := bearing / float(cols.size())
				for cidx in cols:
					col[cidx] += share
		# Every load on the columns of deck y-1 is now known.
		for i in range((y - 1) * layer, y * layer):
			var k := hv.kind[i]
			if df.role[k] != HiveDefs.ROLE_COLUMN:
				continue
			var total := col[i] + df.weight[k]
			hv.stress[i] = total / (df.capacity[k] * (1.0 - corrosion * hv.grime[i]))
			if y - 1 == 0:
				continue
			# The column's own weight already reaches the deck below through the slab it
			# stands on; what it carries goes down separately.
			var below := i - layer
			if df.role[hv.kind[below]] == HiveDefs.ROLE_COLUMN:
				col[below] += col[i]
			else:
				point[i] += col[i] * penalty


## Apply failures. Returns true if anything fell (so loads need another pass).
static func _fail(hv: Hive) -> bool:
	var df := hv.defs
	var c := hv.cfg
	var passes := int(c["fail_passes"])
	var rubble_slab: float = c["rubble_slab"]
	var rubble_w: float = c["rubble_per_weight"]
	var fell := false
	var active := (hv.top + 1) * hv.layer
	for i in active:
		var k := hv.kind[i]
		if df.role[k] != HiveDefs.ROLE_COLUMN:
			continue
		if hv.stress[i] > 1.0:
			hv.fail_ticks[i] += 1
			if hv.fail_ticks[i] >= passes:
				var rubble := df.weight[k] * rubble_w
				hv._clear_building(i)
				hv.refuse[i] += rubble
				hv.produced += rubble
				hv.log_event("column_failed", i, "A column gave way on deck %d." % hv.cell_y(i))
				fell = true
		elif hv.fail_ticks[i] > 0:
			hv.fail_ticks[i] -= 1
	if fell:
		rebuild(hv)
	for i in range(hv.layer, active):
		if hv.slab[i] == 0 or hv.supported[i] == 1:
			continue
		var rubble := rubble_slab
		var k := hv.kind[i]
		if k != 0:
			rubble += df.weight[k] * rubble_w
			hv._clear_building(i)
		hv.slab[i] = 0
		hv.grime[i] = 0.0
		hv.loose_top = maxi(hv.loose_top, hv.cell_y(i))
		hv.refuse[i] += rubble
		hv.produced += rubble
		hv.changed[i] = true
		hv.topo_dirty = true
		hv.log_event("slab_fell", i, "Floor collapsed on deck %d." % hv.cell_y(i))
		fell = true
	return fell
