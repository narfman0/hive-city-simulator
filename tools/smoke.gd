extends SceneTree
## Headless run of the real game scene: it builds, steps the sim, drives every view mode and
## uses every build tool. There is no renderer when headless, so this proves the scripts run,
## not that the picture is right (tools/shots.sh is for that).
##   godot --headless -s res://tools/smoke.gd
## Passing means the log has "SMOKE OK" and no "SCRIPT ERROR" (tools/check.sh checks both).


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node = (load("res://game/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	var hv: Hive = main.hv
	var view: HiveView = main.view
	var fails: Array[String] = []
	main.speed = 0

	var buildings := 0
	for i in hv.n:
		if hv.kind[i] != 0:
			buildings += 1
	if view._buildings.size() != buildings:
		fails.append("view drew %d buildings, the hive has %d" % [view._buildings.size(), buildings])

	for mode in HiveView.OVERLAYS:
		main._set_overlay(mode)
		for _i in 3:
			hv.step()
		view.sync()
		await process_frame
	main._set_overlay("none")
	for y in [0, 3, hv.top, hv.top + 1, hv.h + 5, -2]:
		main._set_focus(y)
		await process_frame
	main._set_exterior(true)
	await process_frame
	main._set_exterior(false)

	# Build a new deck with the player's tools: columns on the top deck, floor above, a hab.
	var top := hv.top
	main._set_focus(top)
	var spot := Vector3i(-1, -1, -1)
	for z in hv.d:
		for x in hv.w:
			if spot.x < 0 and hv.build_error(hv.defs.id_of("column"), x, top, z) == "":
				spot = Vector3i(x, top, z)
	for step: Array in [["column", spot], ["floor", spot + Vector3i(0, 1, 0)], ["hab", spot + Vector3i(0, 1, 0)]]:
		main._set_tool(step[0])
		main._set_focus(step[1].y)
		main._hover = step[1]
		main._last_painted = Vector3i(-1, -1, -1)
		if main._tool_error(step[1]) != "":
			fails.append("%s at %s refused: %s" % [step[0], str(step[1]), main._tool_error(step[1])])
		main._apply_tool()
		main._describe(step[1], "")
	var up := hv.idx(spot.x, top + 1, spot.z)
	if hv.slab[up] != 1 or hv.defs.role[hv.kind[up]] != HiveDefs.ROLE_HAB:
		fails.append("the tools did not build a hab on a new deck")
	if not view._buildings.has(up):
		fails.append("the view did not draw the new hab")
	if hv.top != top + 1:
		fails.append("the hive did not grow a deck")

	# Knock the column out: the new floor and hab come down, and the view follows.
	main._set_tool("bulldoze")
	main._set_focus(top)
	main._hover = spot
	main._last_painted = Vector3i(-1, -1, -1)
	main._apply_tool()
	hv.step()
	view.sync()
	main._refresh_hud()
	await process_frame
	if hv.slab[up] != 0 or hv.kind[up] != 0:
		fails.append("the floor stayed up with its column gone")
	if view._buildings.has(up):
		fails.append("the view still draws the fallen hab")
	if hv.events.is_empty():
		fails.append("the collapse was not logged")

	main.speed = 16
	for _i in 20:
		await process_frame
	if fails.is_empty():
		print("SMOKE OK (%d buildings, tick %d)" % [buildings, hv.tick_no])
	else:
		for f in fails:
			print("SMOKE FAIL: " + f)
	quit(0 if fails.is_empty() else 1)
