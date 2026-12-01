class_name HiveDefs
extends RefCounted
## Building kinds and tuning numbers, read once from data/*.json. Kind 0 means "nothing built".
## Per-kind numbers are also kept in packed arrays (index = kind id) so the tick never touches
## a Dictionary.

const ROLE_NONE := 0
const ROLE_HAB := 1
const ROLE_FACTORY := 2
const ROLE_PUMP := 3
const ROLE_RISER := 4
const ROLE_CISTERN := 5
const ROLE_STACK := 6
const ROLE_CHUTE := 7
const ROLE_RECLAIMER := 8
const ROLE_COLUMN := 9

const ROLE_IDS := {
	"hab": ROLE_HAB, "factory": ROLE_FACTORY, "pump": ROLE_PUMP, "riser": ROLE_RISER,
	"cistern": ROLE_CISTERN, "stack": ROLE_STACK, "chute": ROLE_CHUTE,
	"reclaimer": ROLE_RECLAIMER, "column": ROLE_COLUMN,
}

var kinds: Array[Dictionary] = [{"id": "", "name": "", "role": ""}]
var ids: Dictionary = {}
var cfg: Dictionary = {}

var role := PackedInt32Array()
var weight := PackedFloat32Array()
var water := PackedFloat32Array()
var sewage := PackedFloat32Array()
var refuse := PackedFloat32Array()
var smog := PackedFloat32Array()
var goods := PackedFloat32Array()
var pop := PackedFloat32Array()
var workers := PackedFloat32Array()
var capacity := PackedFloat32Array()
var lift := PackedFloat32Array()
var store := PackedFloat32Array()
var yield_ := PackedFloat32Array()

static var _shared: HiveDefs


static func shared() -> HiveDefs:
	if _shared == null:
		_shared = HiveDefs.new()
		_shared.load_files("res://data/buildings.json", "res://data/sim.json")
	return _shared


func load_files(buildings_path: String, sim_path: String) -> void:
	var b: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(buildings_path))
	cfg = JSON.parse_string(FileAccess.get_file_as_string(sim_path))
	for k: Dictionary in b["kinds"]:
		ids[k["id"]] = kinds.size()
		kinds.append(k)
	var count := kinds.size()
	role.resize(count)
	weight.resize(count)
	water.resize(count)
	sewage.resize(count)
	refuse.resize(count)
	smog.resize(count)
	goods.resize(count)
	pop.resize(count)
	workers.resize(count)
	capacity.resize(count)
	lift.resize(count)
	store.resize(count)
	yield_.resize(count)
	for i in range(1, count):
		var k := kinds[i]
		role[i] = int(ROLE_IDS.get(k.get("role", ""), ROLE_NONE))
		weight[i] = float(k.get("weight", 0.0))
		water[i] = float(k.get("water", 0.0))
		sewage[i] = float(k.get("sewage", 0.0))
		refuse[i] = float(k.get("refuse", 0.0))
		smog[i] = float(k.get("smog", 0.0))
		goods[i] = float(k.get("goods", 0.0))
		pop[i] = float(k.get("pop", 0.0))
		workers[i] = float(k.get("workers", 0.0))
		capacity[i] = float(k.get("capacity", 0.0))
		lift[i] = float(k.get("lift", 0.0))
		store[i] = float(k.get("store", 0.0))
		yield_[i] = float(k.get("yield", 0.0))


func id_of(name: String) -> int:
	return int(ids.get(name, 0))


func name_of(kind: int) -> String:
	return String(kinds[kind].get("name", "")) if kind > 0 and kind < kinds.size() else ""
