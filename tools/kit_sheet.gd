extends SceneTree
## Contact sheet of candidate models, each fitted into one 8 m cell, for choosing the kit.
##   tools/soft_godot.sh -s res://tools/kit_sheet.gd -- shots/candidates.json shots/sheet
## The manifest is {"groups": {name: [server paths]}}. Writes <out>_1.png, <out>_2.png, ...

const COLS := 6
const ROWS := 4
const PITCH := 11.0


func _initialize() -> void:
	_run()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var man: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out: String = args[1]
	var items: Array = []
	for g: String in man["groups"]:
		for p: String in man["groups"][g]:
			items.append([g, p])
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.16, 0.17, 0.2)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ROWS * PITCH * 0.95
	root.add_child(cam)
	cam.look_at_from_position(Vector3((COLS - 1) * PITCH * 0.5, 60, (ROWS - 1) * PITCH * 0.5 + 62),
			Vector3((COLS - 1) * PITCH * 0.5, 2.0, (ROWS - 1) * PITCH * 0.5 - 1.0))
	var page := 0
	var holder := Node3D.new()
	root.add_child(holder)
	while page * COLS * ROWS < items.size():
		for c in holder.get_children():
			c.queue_free()
		await process_frame
		for n in COLS * ROWS:
			var k := page * COLS * ROWS + n
			if k >= items.size():
				break
			var pos := Vector3((n % COLS) * PITCH, 0, (n / COLS) * PITCH)
			var pad := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(8, 0.1, 8)
			pad.mesh = pm
			pad.position = pos + Vector3(0, -0.05, 0)
			holder.add_child(pad)
			var scene := HiveKit.load_model(items[k][1])
			var name := String(items[k][1]).get_file().get_basename()
			if scene != null:
				var inst := scene.instantiate() as Node3D
				var cell := Node3D.new()
				cell.position = pos
				holder.add_child(cell)
				cell.add_child(inst)
				var bb := HiveKit.bounds(inst)
				name += "\n%.0fx%.0fx%.0f m" % [bb.size.x, bb.size.y, bb.size.z]
				HiveKit.fit(inst, Vector3(7.2, 8.0, 7.2))
			else:
				name += "\n(not imported)"
			var label := Label3D.new()
			label.text = "%d %s: %s" % [k + 1, items[k][0], name.trim_prefix("SM_")]
			label.font_size = 96
			label.pixel_size = 0.0075
			label.outline_size = 24
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.no_depth_test = true
			label.position = pos + Vector3(0, 0.2, 5.0)
			holder.add_child(label)
		for _i in 8:
			await process_frame
		var img := root.get_texture().get_image()
		page += 1
		img.save_png("%s_%d.png" % [out, page])
		print("wrote %s_%d.png" % [out, page])
	quit()
