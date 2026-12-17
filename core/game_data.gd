extends RefCounted
## Loads content JSON from res://data. Returns {} and logs an error if a file
## is missing or malformed, so callers can fall back safely.

const DATA_DIR: String = "res://data/"


static func load_json(file_name: String) -> Dictionary:
	var path: String = DATA_DIR + file_name
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("game_data: cannot read %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("game_data: %s is not a JSON object" % path)
		return {}
	return parsed


static func class_stats(class_id: String) -> Dictionary:
	var all: Dictionary = load_json("classes.json")
	var d: Dictionary = all.get(class_id, {}).duplicate(true)
	if not d.is_empty():
		d["id"] = class_id
	return d
