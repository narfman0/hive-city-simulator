extends Node3D
## The spike: the starter hive, running, with the deck camera and build tools.
##
## Options after `--` on the command line, as key=value:
##   scenario=starter|empty  seed=N  ticks=N (run the sim that long before showing it)
##   deck=N  yaw=DEG  pitch=DEG  dist=M  x=M  z=M  exterior=1  overlay=NAME  speed=N
##   art=0 (plain boxes even if the models are there)  ui=0
##   shot=PATH (save one picture and quit: see tools/shots.sh)

const TPS := 4.0

var hv: Hive
var view: HiveView
var rig: DeckCamera
var hud: HiveHud
var speed := 1
var tool := "inspect"

var _args := {}
var _acc := 0.0
var _hover := Vector3i(-1, -1, -1)
var _painting := false
var _last_painted := Vector3i(-1, -1, -1)
var _hud_clock := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			_args[kv[0]] = kv[1]
	if _args.get("scenario", "starter") == "empty":
		hv = HiveScenario.empty()
	else:
		hv = HiveScenario.starter(int(_args.get("seed", "1")))
	hv.run(int(_args.get("ticks", "0")))
	hv.find_top()

	var kit := HiveKit.new()
	kit.load_file("res://data/kit.json", _args.get("art", "1") != "0")
	print("kit: %d of %d models loaded" % [kit.loaded, kit.wanted])
	_make_world()
	view = HiveView.new()
	add_child(view)
	view.setup(hv, kit)
	rig = DeckCamera.new()
	add_child(rig)
	rig.bounds = view.hive_size() * 0.5
	rig.cam.make_current()
	hud = HiveHud.new()
	add_child(hud)
	hud.tool_picked.connect(_set_tool)
	hud.overlay_picked.connect(_set_overlay)
	hud.speed_picked.connect(func(s: int) -> void: speed = s)
	hud.deck_stepped.connect(func(by: int) -> void: _set_focus(view.focus + by))
	hud.exterior_toggled.connect(func() -> void: _set_exterior(not view.exterior))
	hud.visible = _args.get("ui", "1") != "0"

	speed = int(_args.get("speed", "1"))
	_set_focus(int(_args.get("deck", str(hv.top))))
	if _args.get("exterior", "0") == "1":
		_set_exterior(true)
	if _args.has("yaw"):
		rig.yaw = deg_to_rad(float(_args["yaw"]))
	if _args.has("pitch"):
		rig.pitch = deg_to_rad(float(_args["pitch"]))
	if _args.has("dist"):
		rig.dist = float(_args["dist"])
	rig.target.x = float(_args.get("x", "0"))
	rig.target.z = float(_args.get("z", "0"))
	rig.snap()
	if _args.has("overlay"):
		_set_overlay(_args["overlay"])
	_refresh_hud()
	if _args.has("shot"):
		_shoot(_args["shot"])


func _make_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.028, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.5, 0.56)
	env.ambient_light_energy = 0.32
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.88
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.ssao_enabled = not _args.has("shot")
	env.fog_enabled = true
	env.fog_light_color = Color(0.2, 0.17, 0.12)
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-56, 38, 0)
	# Not a sun: the wash of work lights from the deck above, dim and cold.
	sun.light_color = Color(0.78, 0.84, 1.0)
	sun.light_energy = 0.55
	sun.light_specular = 0.0  # or it glares white off every wet floor facing it
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 700.0
	add_child(sun)


func _process(delta: float) -> void:
	if speed > 0:
		_acc += delta * TPS * float(speed)
		var steps := mini(int(_acc), 4)
		_acc -= float(int(_acc))
		if steps > 0:
			for _i in steps:
				hv.step()
			view.sync()
			if view.exterior:
				view.refresh_visibility()
	_update_hover()
	_hud_clock += delta
	if _hud_clock > 0.25:
		_hud_clock = 0.0
		_refresh_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_PAGEUP, KEY_BRACKETRIGHT:
				_set_focus(view.focus + 1)
			KEY_PAGEDOWN, KEY_BRACKETLEFT:
				_set_focus(view.focus - 1)
			KEY_TAB:
				_set_exterior(not view.exterior)
			KEY_SPACE:
				speed = 0 if speed > 0 else 1
			KEY_ESCAPE:
				_set_tool("inspect")
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				_set_overlay(HiveView.OVERLAYS[event.keycode - KEY_1])
		_refresh_hud()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_painting = event.pressed
		_last_painted = Vector3i(-1, -1, -1)
		if event.pressed:
			_apply_tool()
	elif event is InputEventMouseMotion and _painting:
		_update_hover()
		_apply_tool()


func _set_tool(id: String) -> void:
	tool = id
	view.set_grid(tool != "inspect")
	_refresh_hud()


func _set_focus(y: int) -> void:
	view.set_focus(y)
	if not view.exterior:
		rig.target.y = view.focus * HiveView.DECK_H
	_refresh_hud()


func _set_exterior(on: bool) -> void:
	view.set_exterior(on)
	if on:
		rig.target.y = maxi(hv.top, 1) * HiveView.DECK_H * 0.5
		rig.dist = maxf(rig.dist, 420.0)
		rig.pitch = minf(rig.pitch, 0.55)
	else:
		rig.target.y = view.focus * HiveView.DECK_H
		rig.dist = minf(rig.dist, 220.0)
		rig.pitch = maxf(rig.pitch, 0.8)
	_refresh_hud()


func _set_overlay(mode: String) -> void:
	if HiveView.OVERLAYS.has(mode):
		view.set_overlay(mode)
	_refresh_hud()


func _update_hover() -> void:
	if _args.has("shot"):
		return
	var mouse := get_viewport().get_mouse_position()
	_hover = view.cell_at(rig.cam.project_ray_origin(mouse), rig.cam.project_ray_normal(mouse))
	if _hover.x < 0 or view.exterior:
		view.show_cursor(Vector3i(-1, -1, -1), false)
		hud.show_hover("")
		return
	var err := _tool_error(_hover)
	view.show_cursor(_hover, err == "")
	hud.show_hover(_describe(_hover, err))


## Why the current tool cannot be used on this cell, or "".
func _tool_error(c: Vector3i) -> String:
	match tool:
		"inspect":
			return ""
		"floor":
			return hv.slab_error(c.x, c.y, c.z)
		"bulldoze":
			var i := hv.idx(c.x, c.y, c.z)
			if hv.kind[i] != 0:
				return ""
			if c.y == 0 or hv.slab[i] == 0:
				return "nothing to remove"
			return ""
	return hv.build_error(hv.defs.id_of(tool), c.x, c.y, c.z)


func _apply_tool() -> void:
	if _hover.x < 0 or view.exterior or tool == "inspect" or _hover == _last_painted:
		return
	_last_painted = _hover
	var c := _hover
	match tool:
		"floor":
			hv.place_slab(c.x, c.y, c.z)
		"bulldoze":
			if not hv.demolish(c.x, c.y, c.z):
				hv.remove_slab(c.x, c.y, c.z)
		_:
			hv.build(hv.defs.id_of(tool), c.x, c.y, c.z)
	view.sync()
	_refresh_hud()


func _describe(c: Vector3i, err: String) -> String:
	var i := hv.idx(c.x, c.y, c.z)
	var k := hv.kind[i]
	var what := hv.defs.name_of(k) if k != 0 else ("open floor" if hv.slab[i] == 1 else "void")
	var lines: Array[String] = ["Deck %d, cell %d, %d: %s" % [c.y, c.x, c.z, what]]
	var role := hv.defs.role[k]
	if hv.defs.water[k] > 0.0:
		lines.append("water %d%% of need" % int(hv.water_ok[i] * 100.0))
	elif role == HiveDefs.ROLE_COLUMN:
		lines.append("carrying %d%% of capacity" % int(hv.stress[i] * 100.0))
	elif role == HiveDefs.ROLE_STACK or role == HiveDefs.ROLE_CHUTE:
		lines.append("flow %d%% of capacity" % int(hv.flow_load[i] * 100.0))
	elif role == HiveDefs.ROLE_PUMP or role == HiveDefs.ROLE_RISER:
		lines.append("pressurised, %d%% of flow used" % int(hv.flow_load[i] * 100.0) if hv.pressure[i] == 1 else "dry")
	elif role == HiveDefs.ROLE_CISTERN:
		lines.append("holding %d" % int(hv.store[i]))
	lines.append("refuse %.0f   effluent %.0f   smog %.0f   grime %d%%" % [hv.refuse[i], hv.effluent[i], hv.smog[i], int(hv.grime[i] * 100.0)])
	if tool != "inspect":
		lines.append("%s: %s" % [tool, "click to place" if err == "" else err])
	return "\n".join(lines)


func _refresh_hud() -> void:
	hud.show_state(hv, view.focus, view.exterior, tool, view.overlay, speed)


func _shoot(path: String) -> void:
	speed = 0
	# Pictures are usually rendered on the CPU (tools/soft_godot.sh): keep them affordable.
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	var t0 := Time.get_ticks_msec()
	for _i in int(_args.get("frames", "3")):
		await get_tree().process_frame
		print("frame at %d ms" % (Time.get_ticks_msec() - t0))
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	img.save_png(path)
	print("wrote %s (%dx%d)" % [path, img.get_width(), img.get_height()])
	get_tree().quit()
