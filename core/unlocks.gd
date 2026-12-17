extends RefCounted
## Class unlocks (M8, docs/classes.md) from the profile (core/save_game.gd).
## classes.json "unlock": {"stat", "at"}; stats: cities_freed,
## runs_completed, distinct_rulers (cities with a best grade), s_cards.

const GameData := preload("res://core/game_data.gd")


static func stat(profile: Dictionary, name: String) -> int:
	var best: Dictionary = profile.get("best_grades", {})
	match name:
		"distinct_rulers":
			return best.size()
		"s_cards":
			return best.values().count("S")
	return int(profile.get(name, 0))


## Class ids in data order, each with whether it is unlocked.
static func classes(profile: Dictionary) -> Array:
	var out: Array = []
	var all: Dictionary = GameData.load_json("classes.json")
	for id: String in all:
		if all[id] is Dictionary:
			var u: Dictionary = all[id].get("unlock", {})
			out.append([id, u.is_empty() or stat(profile, str(u.get("stat", ""))) >= int(u.get("at", 0))])
	return out
