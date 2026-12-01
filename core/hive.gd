class_name Hive
extends RefCounted
## The simulated hive: a w x d footprint of cells stacked h decks high. Deterministic and
## headless; nothing here knows about nodes or rendering.
##
## Cell index = (y * d + z) * w + x. Deck 0 is the sump floor: it sits on bedrock, always has
## a floor and is always supported. Every deck above needs a slab to build on, and a slab
## needs a column within reach on the deck below. A cell with no slab is a void: whatever is
## loose in it falls to the deck below.

var w: int
var d: int
var h: int
var layer: int
var n: int
var defs: HiveDefs
var cfg: Dictionary

# --- state that is the hive ---
var slab := PackedByteArray()        ## 1 = floor present
var kind := PackedInt32Array()       ## building kind id, 0 = none
var refuse := PackedFloat32Array()   ## loose solid waste
var effluent := PackedFloat32Array() ## loose liquid waste
var smog := PackedFloat32Array()     ## airborne waste
var grime := PackedFloat32Array()    ## 0..1, what the cell has soaked up over its life
var store := PackedFloat32Array()    ## cistern contents
var fail_ticks := PackedInt32Array() ## structure passes a column has spent overloaded
var reclaim_out := PackedFloat32Array() ## clean water a reclaimer made last tick

# --- derived each tick, read by the view ---
var water_ok := PackedFloat32Array() ## consumers: share of water need met
var pressure := PackedByteArray()    ## water trunk cells: 1 = water reaches this deck
var flow_load := PackedFloat32Array() ## trunk cells: flow / capacity (above 1 = bursting)
var stress := PackedFloat32Array()   ## columns: load / capacity
var supported := PackedByteArray()   ## slabs: 1 = a column holds this up

# --- scratch, kept to avoid reallocating ---
var need := PackedFloat32Array()
var got := PackedFloat32Array()
var pend_s := PackedFloat32Array()
var pend_r := PackedFloat32Array()
var rc_used := PackedFloat32Array()
var d_eff := PackedFloat32Array()
var d_ref := PackedFloat32Array()
var d_smog := PackedFloat32Array()
var col_load := PackedFloat32Array()
var point_load := PackedFloat32Array()
var sup: Array = []                  ## per slab cell: PackedInt32Array of the columns under it

var runs_water: Array[Vector4i] = []
var runs_sewage: Array[Vector4i] = []
var runs_refuse: Array[Vector4i] = []

var top := 0          ## highest deck with any floor; nothing is built above it
var loose_top := 0    ## highest deck that may still hold loose filth (wreckage can outlive its floor)
var tick_no := 0
var produced := 0.0  ## filth ever created (including rubble)
var removed := 0.0   ## filth ever treated or vented
var energy := 0.0    ## pump work last tick (amount x decks lifted)
var goods_total := 0.0
var max_stress := 0.0 ## worst column load / capacity at the last structure pass
var stats := {}
var events: Array[Dictionary] = []
var topo_dirty := true  ## slabs or columns changed: support map is stale
var net_dirty := true   ## trunks changed: run lists are stale
var changed := {}       ## cell index -> true, for the view to drain


func _init(width: int, depth: int, height: int, p_defs: HiveDefs = null) -> void:
	w = width
	d = depth
	h = height
	layer = w * d
	n = layer * h
	defs = p_defs if p_defs != null else HiveDefs.shared()
	cfg = defs.cfg
	slab.resize(n)
	kind.resize(n)
	refuse.resize(n)
	effluent.resize(n)
	smog.resize(n)
	grime.resize(n)
	store.resize(n)
	fail_ticks.resize(n)
	reclaim_out.resize(n)
	water_ok.resize(n)
	pressure.resize(n)
	flow_load.resize(n)
	stress.resize(n)
	supported.resize(n)
	need.resize(n)
	got.resize(n)
	pend_s.resize(n)
	pend_r.resize(n)
	rc_used.resize(n)
	d_eff.resize(n)
	d_ref.resize(n)
	d_smog.resize(n)
	col_load.resize(n)
	point_load.resize(n)
	sup.resize(n)
	for i in layer:
		slab[i] = 1
		supported[i] = 1
	water_ok.fill(1.0)
	loose_top = h - 1


func idx(x: int, y: int, z: int) -> int:
	return (y * d + z) * w + x


func cell_x(i: int) -> int:
	return i % w


@warning_ignore("integer_division")
func cell_z(i: int) -> int:
	return (i / w) % d


@warning_ignore("integer_division")
func cell_y(i: int) -> int:
	return i / layer


func in_bounds(x: int, y: int, z: int) -> bool:
	return x >= 0 and x < w and y >= 0 and y < h and z >= 0 and z < d


func role_at(i: int) -> int:
	return defs.role[kind[i]]


# --- building ---

## Why a slab cannot go here, or "" if it can.
func slab_error(x: int, y: int, z: int) -> String:
	if not in_bounds(x, y, z):
		return "outside the hive"
	if y == 0:
		return "the sump floor is bedrock"
	if slab[idx(x, y, z)] == 1:
		return "already floored"
	if HiveStructure.columns_under(self, x, y, z).is_empty():
		return "no column within reach on the deck below"
	return ""


func place_slab(x: int, y: int, z: int) -> bool:
	if slab_error(x, y, z) != "":
		return false
	var i := idx(x, y, z)
	slab[i] = 1
	top = maxi(top, y)
	topo_dirty = true
	changed[i] = true
	return true


func remove_slab(x: int, y: int, z: int) -> bool:
	if not in_bounds(x, y, z) or y == 0:
		return false
	var i := idx(x, y, z)
	if slab[i] == 0 or kind[i] != 0:
		return false
	slab[i] = 0
	grime[i] = 0.0
	find_top()
	topo_dirty = true
	changed[i] = true
	return true


## Why this kind cannot be built here, or "" if it can.
func build_error(k: int, x: int, y: int, z: int) -> String:
	if k <= 0 or k >= defs.kinds.size():
		return "no such building"
	if not in_bounds(x, y, z):
		return "outside the hive"
	var i := idx(x, y, z)
	if slab[i] == 0:
		return "needs a floor"
	if kind[i] != 0:
		return "occupied"
	return ""


func build(k: int, x: int, y: int, z: int) -> bool:
	if build_error(k, x, y, z) != "":
		return false
	var i := idx(x, y, z)
	kind[i] = k
	_touch(i, defs.role[k])
	return true


func demolish(x: int, y: int, z: int) -> bool:
	if not in_bounds(x, y, z):
		return false
	var i := idx(x, y, z)
	if kind[i] == 0:
		return false
	_clear_building(i)
	return true


func _clear_building(i: int) -> void:
	var r := defs.role[kind[i]]
	kind[i] = 0
	store[i] = 0.0
	stress[i] = 0.0
	fail_ticks[i] = 0
	flow_load[i] = 0.0
	pressure[i] = 0
	reclaim_out[i] = 0.0
	water_ok[i] = 1.0
	_touch(i, r)


func _touch(i: int, r: int) -> void:
	changed[i] = true
	if r == HiveDefs.ROLE_COLUMN:
		topo_dirty = true
	elif r != HiveDefs.ROLE_HAB and r != HiveDefs.ROLE_FACTORY and r != HiveDefs.ROLE_RECLAIMER:
		net_dirty = true


# --- running ---

func step() -> void:
	tick_no += 1
	find_top()
	HiveNetworks.step(self)
	HiveFlows.step(self)
	if topo_dirty or tick_no % int(cfg["struct_every"]) == 0:
		HiveStructure.step(self)


@warning_ignore("integer_division")
func find_top() -> void:
	top = slab.rfind(1) / layer


func run(ticks: int) -> void:
	for _i in ticks:
		step()


func filth_total() -> float:
	var t := 0.0
	for i in n:
		t += refuse[i] + effluent[i] + smog[i]
	return t


## Filth on one deck, as [refuse, effluent, smog].
func deck_filth(y: int) -> Array[float]:
	var r := 0.0
	var e := 0.0
	var s := 0.0
	for i in range(y * layer, (y + 1) * layer):
		r += refuse[i]
		e += effluent[i]
		s += smog[i]
	return [r, e, s]


func log_event(type: String, i: int, text: String) -> void:
	events.append({"tick": tick_no, "type": type, "cell": i, "text": text})
	if events.size() > 200:
		events.pop_front()


## Stable fingerprint of everything that makes up the hive's state.
func state_hash() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(slab)
	ctx.update(kind.to_byte_array())
	ctx.update(refuse.to_byte_array())
	ctx.update(effluent.to_byte_array())
	ctx.update(smog.to_byte_array())
	ctx.update(grime.to_byte_array())
	ctx.update(store.to_byte_array())
	ctx.update(fail_ticks.to_byte_array())
	ctx.update(reclaim_out.to_byte_array())
	return ctx.finish().hex_encode()
