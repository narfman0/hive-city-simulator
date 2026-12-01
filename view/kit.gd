class_name HiveKit
extends RefCounted
## The look: which model stands for which building kind, read from data/kit.json. Models are
## the owner's Synty packs, fetched into the git-ignored assets/synty/ by
## tools/fetch_assets.sh. Anything missing falls back to a plain box, so the game runs with no
## art at all.

const LOCAL_ROOT := "res://assets/synty/"

var kinds: Dictionary = {}   ## kind id -> its data/kit.json entry, plus "scenes": Array[PackedScene]
var props: Dictionary = {}   ## prop name -> Array[PackedScene]
var loaded := 0
var wanted := 0


static func local_path(server_path: String) -> String:
	return LOCAL_ROOT + server_path.trim_prefix("assets/")


static func load_model(server_path: String) -> PackedScene:
	var p := local_path(server_path)
	if not ResourceLoader.exists(p):
		return null
	return load(p) as PackedScene


## Read the kit. With `with_models` false only the fitting rules are read, as if no model had
## been fetched.
func load_file(path: String = "res://data/kit.json", with_models: bool = true) -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for id: String in data.get("kinds", {}):
		var entry: Dictionary = data["kinds"][id]
		var kind := entry.duplicate()
		kind["scenes"] = _load_all(entry.get("models", []) if with_models else [])
		kinds[id] = kind
	for id: String in data.get("props", {}):
		props[id] = _load_all(data["props"][id] if with_models else [])


func _load_all(paths: Array) -> Array[PackedScene]:
	var out: Array[PackedScene] = []
	for p: String in paths:
		wanted += 1
		var scene := load_model(p)
		if scene != null:
			loaded += 1
			out.append(scene)
	return out


## Combined bounds of every mesh under `node`, in the space of `node`'s parent.
static func bounds(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var meshes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		meshes.append(node)
	for mi: MeshInstance3D in meshes:
		var xf := mi.transform
		var p := mi.get_parent()
		while p != null and p != node.get_parent() and p != mi:
			if p is Node3D:
				xf = (p as Node3D).transform * xf
			if p == node:
				break
			p = p.get_parent()
		var bb := xf * mi.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out


## Scale and move `node` so it stands centred on the origin inside `box` (x and z are the
## footprint, y the height). `stretch` scales height separately so the model fills the full
## height: for trunks and columns, which must meet the deck above.
static func fit(node: Node3D, box: Vector3, stretch: bool = false) -> void:
	var bb := bounds(node)
	if bb.size.x <= 0.0001 or bb.size.y <= 0.0001 or bb.size.z <= 0.0001:
		return
	var side := minf(box.x / bb.size.x, box.z / bb.size.z)
	var scale := Vector3.ONE * minf(side, box.y / bb.size.y)
	if stretch:
		scale = Vector3(side, box.y / bb.size.y, side)
	var centre := bb.position + bb.size * 0.5
	var shift := Vector3(-centre.x * scale.x, -bb.position.y * scale.y, -centre.z * scale.z)
	node.transform = Transform3D(Basis.from_scale(scale), shift) * node.transform


## Every (mesh, material, transform) under a scene, flattened: for feeding a MultiMesh.
static func first_mesh(scene: PackedScene) -> Array:
	var inst := scene.instantiate() as Node3D
	var holder := Node3D.new()
	holder.add_child(inst)
	var out := []
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	if inst is MeshInstance3D:
		meshes.append(inst)
	if not meshes.is_empty():
		var mi: MeshInstance3D = meshes[0]
		var xf := mi.transform
		var p := mi.get_parent()
		while p != null and p != holder:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		out = [mi.mesh, xf, mi.get_aabb()]
	holder.free()
	return out
