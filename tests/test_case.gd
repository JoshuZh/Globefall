extends RefCounted
## Base for test files. Each `test_*` method is one test. Assert helpers record
## failures instead of stopping, so one run reports every broken check.

var failures: Array[String] = []
var skipped: String = ""
var tree: SceneTree = null  # set by the runner, for tests that await frames


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual: Variant, expected: Variant, message: String = "") -> void:
	if actual != expected:
		failures.append("%s expected %s, got %s" % [message, str(expected), str(actual)])


func check_near(actual: float, expected: float, tolerance: float, message: String = "") -> void:
	if absf(actual - expected) > tolerance:
		failures.append("%s expected %s +/- %s, got %s" % [message, expected, tolerance, actual])


## Marks the current test as skipped (counted, not failed).
func skip(reason: String) -> void:
	skipped = reason
