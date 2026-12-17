extends RefCounted
## Versioned saves (M6). Two files in user://:
## - run.json: the run in progress, written on the globe map between cities
##   (seed, route, grades, Doom, Second Winds, each player's level/XP/cash/items).
## - profile.json: what lasts between runs (runs started, completed, cities freed).
## Every file carries "version"; older versions are upgraded in migrate(),
## unknown future versions are refused rather than misread.

const VERSION: int = 1
const RUN_PATH: String = "user://run.json"
const PROFILE_PATH: String = "user://profile.json"


static func save_run(path: String, data: Dictionary) -> bool:
	var d: Dictionary = data.duplicate(true)
	d["version"] = VERSION
	return _write(path, d)


## Returns {} when there is no save or it cannot be read.
static func load_run(path: String) -> Dictionary:
	return migrate(_read(path))


static func erase(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func migrate(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return {}
	var v: int = int(d.get("version", 0))
	if v > VERSION:
		push_warning("Save is from a newer version (%d); ignored" % v)
		return {}
	if v < 1:  # version 0 (pre-M6 dev files) had no route; treat as a fresh Sydney run
		d["route"] = d.get("route", ["sydney"])
		d["grades"] = d.get("grades", [])
	d["version"] = VERSION
	return d


static func load_profile(path: String = PROFILE_PATH) -> Dictionary:
	var p: Dictionary = migrate(_read(path))
	for k: String in ["runs_completed", "cities_freed"]:
		p[k] = int(p.get(k, 0))
	p["best_grades"] = p.get("best_grades", {})
	return p


## A finished run goes into the profile.
static func record_run(route: Array, grades: Array, path: String = PROFILE_PATH) -> void:
	var p: Dictionary = load_profile(path)
	p["runs_completed"] += 1
	p["cities_freed"] += grades.size()
	for i: int in mini(route.size(), grades.size()):
		var best: String = str(p["best_grades"].get(route[i], "Z"))
		if "SABC".find(str(grades[i])) < "SABCZ".find(best):
			p["best_grades"][route[i]] = grades[i]
	p["version"] = VERSION
	_write(path, p)


static func _write(path: String, d: Dictionary) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	return true


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## The Passport Stamps the player equipped (M6C), kept in the profile.
static func save_stamps(stamps: Array, path: String = PROFILE_PATH) -> void:
	var p: Dictionary = load_profile(path)
	p["stamps"] = stamps
	p["version"] = VERSION
	_write(path, p)


## One profile setting (M8: the chosen class).
static func save_profile_key(key: String, value: Variant, path: String = PROFILE_PATH) -> void:
	var p: Dictionary = load_profile(path)
	p[key] = value
	p["version"] = VERSION
	_write(path, p)
