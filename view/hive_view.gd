class_name HiveView
extends Node3D
## Draws a Hive as stacked decks. Reads the sim, never writes it.
##
## Each deck owns two small textures with one texel per cell: `state` (grime, effluent,
## refuse, smog, straight from the sim) and `overlay` (the colour of whichever overlay is on).
## Floors, buildings, walls and haze all sample them by world position, so dirt is not an
## asset: it is the sim's numbers showing through the shaders.
##
## Interior view shows the focus deck and everything below it, so open shafts look down into
## the lower hive. Exterior view shows the whole stack with its skin on.

const CELL := 8.0
const DECK_H := 10.0
const SLAB_T := 0.6
const SUMP_PER_METRE := 1500.0  ## effluent per sump cell that draws as one metre of depth

const OVERLAYS: Array[String] = ["none", "stench", "water", "sewage", "structure"]

const FALLBACK_TINT := {
	HiveDefs.ROLE_HAB: Color(0.62, 0.55, 0.42), HiveDefs.ROLE_FACTORY: Color(0.55, 0.36, 0.2),
	HiveDefs.ROLE_PUMP: Color(0.25, 0.5, 0.7), HiveDefs.ROLE_RISER: Color(0.3, 0.6, 0.8),
	HiveDefs.ROLE_CISTERN: Color(0.35, 0.55, 0.75), HiveDefs.ROLE_STACK: Color(0.45, 0.4, 0.2),
	HiveDefs.ROLE_CHUTE: Color(0.6, 0.3, 0.25), HiveDefs.ROLE_RECLAIMER: Color(0.3, 0.6, 0.45),
	HiveDefs.ROLE_COLUMN: Color(0.5, 0.5, 0.52),
}

## Lamp colour by role: the hive has no sun, only what its buildings give off.
const LAMPS := {
	HiveDefs.ROLE_HAB: Color(1.0, 0.72, 0.38), HiveDefs.ROLE_FACTORY: Color(1.0, 0.45, 0.15),
	HiveDefs.ROLE_PUMP: Color(0.45, 0.8, 1.0), HiveDefs.ROLE_RECLAIMER: Color(0.5, 1.0, 0.6),
}

var hv: Hive
var kit: HiveKit
var focus := 0
var exterior := false
var overlay := "none"
var show_grid := false  ## the build grid on the focus deck

var _floor_shader: Shader = preload("res://view/shaders/floor.gdshader")
var _building_shader: Shader = preload("res://view/shaders/building.gdshader")
var _smog_shader: Shader = preload("res://view/shaders/smog.gdshader")

var _decks: Array[Node3D] = []
var _building_roots: Array[Node3D] = []
var _walls_full: Array[Node3D] = []
var _walls_kerb: Array[Node3D] = []
var _smog_mats: Array = []          # per deck: Array[ShaderMaterial]
var _state_tex: Array[ImageTexture] = []
var _overlay_tex: Array[ImageTexture] = []
var _floor_mm: Array[MultiMesh] = []
var _refuse_mm: Array = []          # per deck: Array[MultiMesh], one per pile model
var _refuse_level: Array[PackedByteArray] = []
var _pile_norm: Array[Transform3D] = []
var _buildings := {}                # cell index -> Node3D
var _mats: Array[ShaderMaterial] = []  # every material with an overlay switch
var _bmat_cache := {}
var _floor_dirty := {}
var _grid: MeshInstance3D
var _sump: MeshInstance3D
var _cursor: MeshInstance3D
var _cursor_mat: StandardMaterial3D
var _state_buf := PackedFloat32Array()
var _overlay_buf := PackedByteArray()
var _reach := PackedByteArray()


func setup(hive: Hive, p_kit: HiveKit) -> void:
	hv = hive
	kit = p_kit
	_state_buf.resize(hv.layer * 4)
	_overlay_buf.resize(hv.layer * 4)
	_reach.resize(hv.n)
	var piles := _pile_models()
	for y in hv.h:
		_make_deck(y, piles)
	_make_ground()
	_make_sump()
	_make_grid()
	_make_cursor()
	for i in hv.n:
		if hv.kind[i] != 0:
			_rebuild_building(i)
	hv.changed.clear()
	focus = hv.top
	refresh_visibility()


func hive_min() -> Vector2:
	return Vector2(-hv.w * 0.5 * CELL, -hv.d * 0.5 * CELL)


func hive_size() -> Vector2:
	return Vector2(hv.w * CELL, hv.d * CELL)


## Centre of a cell's floor, in the deck's own space.
func cell_pos(x: int, z: int) -> Vector3:
	return Vector3((x - hv.w * 0.5 + 0.5) * CELL, 0.0, (z - hv.d * 0.5 + 0.5) * CELL)


## The cell of the focus deck under a ray, or (-1, -1, -1).
func cell_at(origin: Vector3, dir: Vector3) -> Vector3i:
	if absf(dir.y) < 0.0001:
		return Vector3i(-1, -1, -1)
	var t := (focus * DECK_H - origin.y) / dir.y
	if t < 0.0:
		return Vector3i(-1, -1, -1)
	var p := origin + dir * t
	var x := int(floor(p.x / CELL + hv.w * 0.5))
	var z := int(floor(p.z / CELL + hv.d * 0.5))
	if not hv.in_bounds(x, focus, z):
		return Vector3i(-1, -1, -1)
	return Vector3i(x, focus, z)


# --- construction ---

func _make_deck(y: int, piles: Array) -> void:
	var deck := Node3D.new()
	deck.name = "Deck%d" % y
	deck.position = Vector3(0, y * DECK_H, 0)
	add_child(deck)
	_decks.append(deck)

	var img := Image.create_empty(hv.w, hv.d, false, Image.FORMAT_RGBAF)
	_state_tex.append(ImageTexture.create_from_image(img))
	var oimg := Image.create_empty(hv.w, hv.d, false, Image.FORMAT_RGBA8)
	_overlay_tex.append(ImageTexture.create_from_image(oimg))

	# Floor slabs.
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(CELL, SLAB_T, CELL)
	var fmat := ShaderMaterial.new()
	fmat.shader = _floor_shader
	_wire(fmat, y)
	if y == 0:
		fmat.set_shader_parameter("base_color", Color(0.2, 0.19, 0.18))
	slab_mesh.material = fmat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = slab_mesh
	mm.instance_count = hv.layer
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.custom_aabb = _deck_aabb()
	deck.add_child(mmi)
	_floor_mm.append(mm)
	_rebuild_floor(y)

	var broot := Node3D.new()
	broot.name = "Buildings"
	deck.add_child(broot)
	_building_roots.append(broot)

	# Refuse heaps: one MultiMesh per pile model, each cell uses one of them.
	var deck_piles: Array[MultiMesh] = []
	for pile: Array in piles:
		var pm := MultiMesh.new()
		pm.transform_format = MultiMesh.TRANSFORM_3D
		pm.mesh = pile[0]
		pm.instance_count = hv.layer
		for i in hv.layer:
			pm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		var pmi := MultiMeshInstance3D.new()
		pmi.multimesh = pm
		pmi.custom_aabb = _deck_aabb()
		pmi.material_override = _bmat(y, pile[2], pile[3])
		deck.add_child(pmi)
		deck_piles.append(pm)
	_refuse_mm.append(deck_piles)
	var levels := PackedByteArray()
	levels.resize(hv.layer)
	_refuse_level.append(levels)

	# Haze sheets.
	var mats: Array[ShaderMaterial] = []
	var heights: Array[float] = [0.3, 0.55, 0.85]
	for k in heights.size():
		var plane := PlaneMesh.new()
		plane.size = hive_size()
		var smat := ShaderMaterial.new()
		smat.shader = _smog_shader
		smat.set_shader_parameter("state_tex", _state_tex[y])
		smat.set_shader_parameter("hive_min", hive_min())
		smat.set_shader_parameter("hive_size", hive_size())
		smat.set_shader_parameter("seed", float(y * 7 + k * 3))
		plane.material = smat
		var pi := MeshInstance3D.new()
		pi.mesh = plane
		pi.position = Vector3(0, DECK_H * heights[k], 0)
		pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deck.add_child(pi)
		mats.append(smat)
	_smog_mats.append(mats)

	_walls_full.append(_make_walls(deck, y, DECK_H))
	_walls_kerb.append(_make_walls(deck, y, 1.2))


func _make_walls(deck: Node3D, y: int, height: float) -> Node3D:
	var root := Node3D.new()
	deck.add_child(root)
	var size := hive_size()
	var mat := _bmat(y, null, Color(0.2, 0.2, 0.23))
	var thick := 1.5
	for side in 4:
		var box := BoxMesh.new()
		var along_x := side < 2
		box.size = Vector3(size.x + thick * 2.0, height, thick) if along_x else Vector3(thick, height, size.y)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.material_override = mat
		var off := (size.y if along_x else size.x) * 0.5 + thick * 0.5
		var sign_ := -1.0 if side % 2 == 0 else 1.0
		mi.position = Vector3(0, height * 0.5 - SLAB_T, sign_ * off) if along_x else Vector3(sign_ * off, height * 0.5 - SLAB_T, 0)
		root.add_child(mi)
	return root


func _make_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = hive_size() * 6.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.085, 0.08)
	mat.roughness = 1.0
	plane.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.position = Vector3(0, -SLAB_T - 0.05, 0)
	add_child(mi)


func _make_sump() -> void:
	var plane := PlaneMesh.new()
	plane.size = hive_size()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.035, 0.032, 0.014, 0.93)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.15
	mat.metallic = 0.3
	mat.specular = 0.3
	# A faint sick glow, so the lake reads in the dark.
	mat.emission_enabled = true
	mat.emission = Color(0.05, 0.075, 0.02)
	mat.emission_energy_multiplier = 0.6
	plane.material = mat
	_sump = MeshInstance3D.new()
	_sump.mesh = plane
	_sump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sump.visible = false
	add_child(_sump)


func _make_grid() -> void:
	var im := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.85, 1.0, 0.1)
	im.surface_begin(Mesh.PRIMITIVE_LINES, mat)
	var lo := hive_min()
	var hi := lo + hive_size()
	for x in hv.w + 1:
		im.surface_add_vertex(Vector3(lo.x + x * CELL, 0, lo.y))
		im.surface_add_vertex(Vector3(lo.x + x * CELL, 0, hi.y))
	for z in hv.d + 1:
		im.surface_add_vertex(Vector3(lo.x, 0, lo.y + z * CELL))
		im.surface_add_vertex(Vector3(hi.x, 0, lo.y + z * CELL))
	im.surface_end()
	_grid = MeshInstance3D.new()
	_grid.mesh = im
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid)


func _make_cursor() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(CELL, 0.3, CELL)
	_cursor_mat = StandardMaterial3D.new()
	_cursor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_mat.albedo_color = Color(1, 1, 1, 0.35)
	box.material = _cursor_mat
	_cursor = MeshInstance3D.new()
	_cursor.mesh = box
	_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor.visible = false
	add_child(_cursor)


func _deck_aabb() -> AABB:
	var lo := hive_min()
	return AABB(Vector3(lo.x, -SLAB_T, lo.y), Vector3(hive_size().x, DECK_H, hive_size().y))


## Pile models as [mesh, normalising transform, texture, colour]. The transform makes the
## model 1 m across, centred, sitting on y = 0.
func _pile_models() -> Array:
	var out := []
	for scene: PackedScene in kit.props.get("refuse", []):
		var part := HiveKit.first_mesh(scene)
		if part.is_empty():
			continue
		var bb: AABB = (part[1] as Transform3D) * (part[2] as AABB)
		var s := 1.0 / maxf(maxf(bb.size.x, bb.size.z), 0.001)
		var centre := bb.position + bb.size * 0.5
		var norm := Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3(-centre.x * s, -bb.position.y * s, -centre.z * s)) * (part[1] as Transform3D)
		var src := (part[0] as Mesh).surface_get_material(0) as BaseMaterial3D
		out.append([part[0], norm, src.albedo_texture if src != null else null, Color.WHITE])
	if out.is_empty():
		var blob := SphereMesh.new()
		blob.radius = 0.5
		blob.height = 0.55
		blob.radial_segments = 8
		blob.rings = 4
		out.append([blob, Transform3D(Basis.IDENTITY, Vector3(0, 0.1, 0)), null, Color(0.3, 0.26, 0.2)])
	_pile_norm.clear()
	for p: Array in out:
		_pile_norm.append(p[1])
	return out


func _wire(mat: ShaderMaterial, y: int) -> void:
	mat.set_shader_parameter("state_tex", _state_tex[y])
	mat.set_shader_parameter("overlay_tex", _overlay_tex[y])
	mat.set_shader_parameter("hive_min", hive_min())
	mat.set_shader_parameter("hive_size", hive_size())
	mat.set_shader_parameter("overlay_on", 0.0 if overlay == "none" else 1.0)
	_mats.append(mat)


## The grime material for one deck and one source texture / colour.
func _bmat(y: int, tex: Texture2D, tint: Color) -> ShaderMaterial:
	var key := "%d|%d|%s" % [y, tex.get_rid().get_id() if tex != null else 0, tint.to_html()]
	if _bmat_cache.has(key):
		return _bmat_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = _building_shader
	_wire(mat, y)
	if tex != null:
		mat.set_shader_parameter("albedo_tex", tex)
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("deck_y", y * DECK_H)
	mat.set_shader_parameter("deck_h", DECK_H)
	_bmat_cache[key] = mat
	return mat


func _rebuild_floor(y: int) -> void:
	var mm := _floor_mm[y]
	var base := y * hv.layer
	var hidden := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
	for z in hv.d:
		for x in hv.w:
			var c := z * hv.w + x
			if hv.slab[base + c] == 1:
				mm.set_instance_transform(c, Transform3D(Basis.IDENTITY, cell_pos(x, z) + Vector3(0, -SLAB_T * 0.5, 0)))
			else:
				mm.set_instance_transform(c, hidden)


func _rebuild_building(i: int) -> void:
	if _buildings.has(i):
		(_buildings[i] as Node3D).queue_free()
		_buildings.erase(i)
	var k := hv.kind[i]
	if k == 0:
		return
	var x := hv.cell_x(i)
	var y := hv.cell_y(i)
	var z := hv.cell_z(i)
	var holder := Node3D.new()
	holder.position = cell_pos(x, z)
	var pick := absi(hash(i * 7919 + 13))
	var id: String = hv.defs.kinds[k]["id"]
	var entry: Dictionary = kit.kinds.get(id, {})
	var scenes: Array = entry.get("scenes", [])
	var tall := String(entry.get("fit", "box")) == "tall"
	var width: float = entry.get("width", 0.8)
	if not scenes.is_empty():
		var inst := (scenes[pick % scenes.size()] as PackedScene).instantiate() as Node3D
		holder.add_child(inst)
		var turn: Array = entry.get("rotate", [])
		if turn.size() == 3:
			inst.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(turn[0]), deg_to_rad(turn[1]), deg_to_rad(turn[2]))), Vector3.ZERO) * inst.transform
		if tall:
			HiveKit.fit(inst, Vector3(CELL * width, DECK_H, CELL * width), true)
		else:
			var tallness: float = entry.get("height", 0.8) * (0.8 + 0.2 * float((pick >> 4) % 5) / 4.0)
			var room := (DECK_H - SLAB_T) * tallness
			HiveKit.fit(inst, Vector3(CELL * width, room, CELL * width), false)
			holder.rotation.y = float((pick >> 8) % 4) * PI * 0.5
			# Stack more of them while there is headroom: hab blocks pile up to the ceiling.
			var used := HiveKit.bounds(inst).size.y
			var tiers := 1 + (pick >> 12) % int(entry.get("tiers", 1))
			for tier in range(1, tiers):
				var more := (scenes[(pick >> (4 * tier)) % scenes.size()] as PackedScene).instantiate() as Node3D
				holder.add_child(more)
				HiveKit.fit(more, Vector3(CELL * width * 0.92, room, CELL * width * 0.92), false)
				var add := HiveKit.bounds(more).size.y
				if used + add > DECK_H - SLAB_T - 0.3:
					more.free()
					break
				more.position.y += used
				more.rotation.y = float((pick >> (6 + tier)) % 4) * PI * 0.5
				used += add
		var meshes := holder.find_children("*", "MeshInstance3D", true, false)
		for mi: MeshInstance3D in meshes:
			for s in mi.mesh.get_surface_count():
				var src := mi.get_active_material(s) as BaseMaterial3D
				mi.set_surface_override_material(s, _bmat(y, src.albedo_texture if src != null else null, src.albedo_color if src != null else Color.WHITE))
	else:
		# No art: a box in the role's colour.
		var box := BoxMesh.new()
		var role := hv.defs.role[k]
		box.size = Vector3(CELL * width, DECK_H, CELL * width) if tall else Vector3(CELL * 0.8, DECK_H * (0.35 + 0.1 * float(pick % 4)), CELL * 0.8)
		var mi := MeshInstance3D.new()
		mi.mesh = box
		mi.position.y = box.size.y * 0.5
		mi.material_override = _bmat(y, null, FALLBACK_TINT.get(role, Color.GRAY))
		holder.add_child(mi)
	var lamp_color: Color = LAMPS.get(hv.defs.role[k], Color.BLACK)
	if lamp_color != Color.BLACK and (hv.defs.role[k] != HiveDefs.ROLE_HAB or pick % 3 == 0):
		var lamp := OmniLight3D.new()
		lamp.light_color = lamp_color
		lamp.light_energy = 2.2
		lamp.omni_range = CELL * 1.7
		lamp.omni_attenuation = 1.4
		lamp.shadow_enabled = false
		lamp.position = Vector3(CELL * 0.3, DECK_H * 0.55, CELL * 0.3)
		holder.add_child(lamp)
	_building_roots[y].add_child(holder)
	_buildings[i] = holder


# --- per-tick refresh ---

## Bring the picture up to date with the sim. Cheap for hidden decks: they are skipped and
## caught up when they come into view.
func sync() -> void:
	for i: int in hv.changed:
		_rebuild_building(i)
		_floor_dirty[hv.cell_y(i)] = true
		_refuse_level[hv.cell_y(i)][i % hv.layer] = 255  # redraw its heap whatever its size
	hv.changed.clear()
	for y: int in _floor_dirty:
		_rebuild_floor(y)
	_floor_dirty.clear()
	if overlay == "water" or overlay == "sewage":
		_mark_reach()
	for y in hv.h:
		if _decks[y].visible:
			_sync_deck(y)
	# The sump's surface rises with what has drained into it. (The height is a picture of
	# the amount; flooding has no effect in the sim yet.)
	var depth := minf(hv.deck_filth(0)[1] / float(hv.layer) / SUMP_PER_METRE, DECK_H - 1.5)
	_sump.visible = depth > 0.1
	_sump.position.y = depth


func _sync_deck(y: int) -> void:
	var base := y * hv.layer
	var buf := _state_buf
	var levels := _refuse_level[y]
	var piles: Array = _refuse_mm[y]
	var variants := piles.size()
	for c in hv.layer:
		var i := base + c
		var o := c * 4
		var r := hv.refuse[i]
		buf[o] = hv.grime[i]
		buf[o + 1] = hv.effluent[i]
		buf[o + 2] = r
		buf[o + 3] = hv.smog[i]
		# Heaps change size in steps, so most cells need no transform update most ticks.
		var level := 0
		if r > 6.0:
			level = clampi(int(pow(r / 500.0, 0.45) * 22.0) + 1, 1, 24)
		if hv.slab[i] == 0 and y > 0:
			level = 0
		if level != levels[c]:
			levels[c] = level
			var pick := absi(hash(i * 2654435 + 7))
			var v := pick % variants
			var mm: MultiMesh = piles[v]
			if level == 0:
				mm.set_instance_transform(c, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
			else:
				var size := CELL * (0.2 + 0.05 * float(level))
				@warning_ignore("integer_division")
				var at := cell_pos(c % hv.w, c / hv.w)
				if hv.kind[i] != 0:
					# Heaped against the building, in one corner of its cell.
					size *= 0.5
					at += Vector3(CELL * (0.34 if pick & 1 == 0 else -0.34), 0, CELL * (0.34 if pick & 2 == 0 else -0.34))
				var basis := Basis(Vector3.UP, float(pick % 628) * 0.01).scaled(Vector3(size, size * 1.15, size))
				mm.set_instance_transform(c, Transform3D(basis, at) * _pile_norm[v])
	var img := Image.create_from_data(hv.w, hv.d, false, Image.FORMAT_RGBAF, buf.to_byte_array())
	_state_tex[y].update(img)
	if overlay != "none":
		_sync_overlay(y)


func _mark_reach() -> void:
	_reach.fill(0)
	var radius := int(hv.cfg["service_radius"])
	var runs := hv.runs_water if overlay == "water" else hv.runs_sewage
	for run in runs:
		for y in range(run.z, run.w + 1):
			if overlay == "water" and hv.pressure[hv.idx(run.x, y, run.y)] == 0:
				continue
			for z in range(maxi(0, run.y - radius), mini(hv.d, run.y + radius + 1)):
				for x in range(maxi(0, run.x - radius), mini(hv.w, run.x + radius + 1)):
					_reach[hv.idx(x, y, z)] = 1


static func _ramp(t: float) -> Color:
	# green -> yellow -> red
	t = clampf(t, 0.0, 1.0)
	if t < 0.5:
		return Color(0.2, 0.75, 0.25).lerp(Color(0.95, 0.85, 0.2), t * 2.0)
	return Color(0.95, 0.85, 0.2).lerp(Color(0.9, 0.15, 0.1), (t - 0.5) * 2.0)


func _sync_overlay(y: int) -> void:
	var base := y * hv.layer
	var buf := _overlay_buf
	var df := hv.defs
	for c in hv.layer:
		var i := base + c
		var col := Color(0, 0, 0, 0)
		var role := df.role[hv.kind[i]]
		match overlay:
			"stench":
				var filth := hv.refuse[i] + hv.effluent[i] + hv.smog[i]
				if filth > 1.0:
					# Filth spans orders of magnitude between a swept deck and the sump:
					# 10 reads green, 100 yellow, 1000 and up red.
					var t := clampf((log(filth) / log(10.0) - 1.0) / 2.0, 0.0, 1.0)
					col = _ramp(t)
					col.a = 0.35 + 0.5 * t
			"water":
				if role == HiveDefs.ROLE_PUMP or role == HiveDefs.ROLE_RISER or role == HiveDefs.ROLE_CISTERN:
					col = Color(0.1, 0.8, 1.0, 1.0) if hv.pressure[i] == 1 else Color(0.5, 0.2, 0.2, 1.0)
				elif df.water[hv.kind[i]] > 0.0:
					col = Color(0.9, 0.15, 0.1).lerp(Color(0.15, 0.45, 0.95), hv.water_ok[i])
					col.a = 1.0
				elif _reach[i] == 1:
					col = Color(0.15, 0.45, 0.95, 0.22)
			"sewage":
				if role == HiveDefs.ROLE_STACK or role == HiveDefs.ROLE_CHUTE:
					col = _ramp(hv.flow_load[i]) if hv.flow_load[i] <= 1.0 else Color(1.0, 0.1, 0.9)
					col.a = 1.0
				elif df.sewage[hv.kind[i]] > 0.0:
					col = Color(0.3, 0.7, 0.3, 1.0) if _reach[i] == 1 else Color(0.95, 0.5, 0.1, 1.0)
				elif hv.effluent[i] > 0.5:
					col = Color(0.45, 0.3, 0.05, 0.3 + 0.6 * (1.0 - exp(-hv.effluent[i] / 60.0)))
				elif _reach[i] == 1:
					col = Color(0.3, 0.7, 0.3, 0.15)
			"structure":
				if role == HiveDefs.ROLE_COLUMN:
					col = _ramp(hv.stress[i])
					col.a = 1.0
				elif y > 0 and hv.slab[i] == 1:
					var cols: PackedInt32Array = hv.sup[i] if hv.sup[i] != null else PackedInt32Array()
					var worst := 0.0
					for cidx in cols:
						worst = maxf(worst, hv.stress[cidx])
					col = _ramp(worst)
					col.a = 0.55
		var o := c * 4
		buf[o] = int(col.r * 255.0)
		buf[o + 1] = int(col.g * 255.0)
		buf[o + 2] = int(col.b * 255.0)
		buf[o + 3] = int(col.a * 255.0)
	_overlay_tex[y].update(Image.create_from_data(hv.w, hv.d, false, Image.FORMAT_RGBA8, buf))


# --- what is shown ---

func set_focus(y: int) -> void:
	focus = clampi(y, 0, hv.h - 1)
	refresh_visibility()


func set_exterior(on: bool) -> void:
	exterior = on
	refresh_visibility()


func set_overlay(mode: String) -> void:
	overlay = mode
	for mat in _mats:
		mat.set_shader_parameter("overlay_on", 0.0 if overlay == "none" else 1.0)
	sync()


func refresh_visibility() -> void:
	var live := maxi(hv.top, hv.loose_top)
	for y in hv.h:
		var show := y <= live if exterior else y <= focus
		_decks[y].visible = show
		var cut := not exterior and y == focus
		_walls_full[y].visible = not cut
		_walls_kerb[y].visible = cut
		for mat: ShaderMaterial in _smog_mats[y]:
			mat.set_shader_parameter("strength", 0.3 if cut else 0.55)
	_grid.visible = show_grid and not exterior
	_grid.position = Vector3(0, focus * DECK_H + 0.06, 0)
	sync()


func set_grid(on: bool) -> void:
	show_grid = on
	_grid.visible = show_grid and not exterior


## Show the build cursor on a cell of the focus deck; `ok` colours it.
func show_cursor(cell: Vector3i, ok: bool) -> void:
	if cell.x < 0 or exterior:
		_cursor.visible = false
		return
	_cursor.visible = true
	_cursor.position = cell_pos(cell.x, cell.z) + Vector3(0, cell.y * DECK_H + 0.2, 0)
	_cursor_mat.albedo_color = Color(0.3, 1.0, 0.4, 0.4) if ok else Color(1.0, 0.25, 0.2, 0.4)
