extends SceneTree
## Headless test runner. Runs every `test_*` method in tests/test_*.gd.
## Usage: godot --headless --path . -s res://tests/run_tests.gd
## Prints each failure and one summary line. Exits 1 if anything failed.
## Tests may `await` frames: each test case gets `tree` set to this SceneTree.

const TEST_DIR: String = "res://tests/"


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame  # root joins the tree after _initialize
	var passed: int = 0
	var failed: int = 0
	var skipped: int = 0
	var files: PackedStringArray = _test_files()
	for path: String in files:
		var script: GDScript = load(path) as GDScript
		if script == null or not script.can_instantiate():
			print("FAIL %s: could not load script" % path)
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var name: String = method["name"]
			if not name.begins_with("test_"):
				continue
			var tc: RefCounted = script.new()
			tc.set("tree", self)
			await tc.call(name)
			var errors: Array[String] = tc.get("failures")
			var skip_reason: String = tc.get("skipped")
			if not errors.is_empty():
				failed += 1
				for e: String in errors:
					print("FAIL %s::%s: %s" % [path.get_file(), name, e])
			elif skip_reason != "":
				skipped += 1
				print("SKIP %s::%s: %s" % [path.get_file(), name, skip_reason])
			else:
				passed += 1
	print("Tests: %d passed, %d failed, %d skipped (%d files)" % [passed, failed, skipped, files.size()])
	quit(1 if failed > 0 or passed == 0 else 0)


func _test_files() -> PackedStringArray:
	var out: PackedStringArray = []
	for f: String in DirAccess.get_files_at(TEST_DIR):
		var only: PackedStringArray = OS.get_cmdline_user_args()
		if not only.is_empty() and not only.has(f.get_basename()):
			continue  # e.g. -- test_city runs one file
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			out.append(TEST_DIR + f)
	out.sort()
	return out
