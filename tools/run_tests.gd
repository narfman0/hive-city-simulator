extends SceneTree
## Runs every tests/test_*.gd (a RefCounted with `run(t: TestLog)`).
##   godot --headless -s res://tools/run_tests.gd            # all
##   godot --headless -s res://tools/run_tests.gd -- flows   # files whose name contains "flows"
## Passing means the summary line reads ALL PASS and the process exits 0.


func _init() -> void:
	var filters := OS.get_cmdline_user_args()
	var names: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd"):
			var keep := filters.is_empty()
			for flt in filters:
				if f.contains(flt):
					keep = true
			if keep:
				names.append(f)
	names.sort()
	var t := TestLog.new()
	for f in names:
		var before_pass := t.passed
		var before_fail := t.failed
		var start := Time.get_ticks_msec()
		t.begin(f.get_basename())
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			t.ok(false, "script did not load")
			continue
		script.new().run(t)
		print("%s: %d passed, %d failed (%d ms)" % [f, t.passed - before_pass, t.failed - before_fail, Time.get_ticks_msec() - start])
	print("---")
	if t.failed == 0 and t.passed > 0:
		print("ALL PASS: %d checks in %d files" % [t.passed, names.size()])
	else:
		print("FAILED: %d of %d checks" % [t.failed, t.passed + t.failed])
		for line in t.failures:
			print("  " + line)
	quit(0 if t.failed == 0 and t.passed > 0 else 1)
