class_name TestLog
extends RefCounted
## Collects check results for tools/run_tests.gd.

var passed := 0
var failed := 0
var current := ""
var failures: Array[String] = []


func begin(name: String) -> void:
	current = name


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		failures.append("%s: %s" % [current, what])
		print("  FAIL %s: %s" % [current, what])


func eq(a: Variant, b: Variant, what: String) -> void:
	ok(a == b, "%s (got %s, want %s)" % [what, str(a), str(b)])


func near(a: float, b: float, tol: float, what: String) -> void:
	ok(absf(a - b) <= tol, "%s (got %f, want %f +/- %f)" % [what, a, b, tol])
