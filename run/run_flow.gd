extends Node
## The run (M6): which cities this run visits. After each photocard the
## team votes on the globe map for the next stop; after the last city the
## run is complete. Doom, levels, cash and items carry between cities.
## Host-authoritative: clients only send votes and draw the result.

signal city_changed(city_id: String)

const GameData := preload("res://core/game_data.gd")
const SaveGame := preload("res://core/save_game.gd")

var cfg: Dictionary = {}
var route: Array = []  # cities freed or being fought, in order
var options: Array = []  # next-stop choices while on the globe map
var votes: Dictionary = {}  # peer -> city id
var grades: Array = []  # photocard grade per freed city
var save_path: String = SaveGame.RUN_PATH
var _saved_players: Array = []  # from a resumed save, applied by join order
var _resume: Dictionary = {}
var _m: Node


func setup(m: Node) -> void:
	_m = m
	cfg = GameData.load_json("run.json")
	route = [start_city()]
	_resume = SaveGame.migrate(m.resume) if m.multiplayer.is_server() else {}
	if not _resume.is_empty():
		route = _resume.get("route", route).duplicate()
		grades = _resume.get("grades", []).duplicate()
		_saved_players = _resume.get("players", [])
	if m.multiplayer.is_server() and not m.session.city_finished.is_connected(_on_city_finished):
		m.session.city_finished.connect(_on_city_finished)
		m.session.run_reset.connect(_on_run_reset)
		m.city.liberated.connect(_on_liberated)


func _on_liberated(grade: String) -> void:
	grades.append(grade)


func start_city() -> String:
	return str(cfg.get("start", "sydney"))


## The city to load first: the start, or the one a resumed save just freed.
func current_city() -> String:
	return str(route.back())


## Host, once the first players exist: a resumed run opens on the globe map.
func after_ready() -> void:
	if _resume.is_empty():
		return
	_m.session.doom.value = float(_resume.get("doom", 0.0))
	_m.session.second_winds = int(_resume.get("second_winds", 2))
	_on_city_finished()
	_resume = {}


## Host: a joining player gets the level, XP, cash and items saved for
## their seat (join order), if the run was resumed.
func on_player_added(p: Node) -> void:
	var i: int = p.get_index()
	if i >= _saved_players.size() or not _saved_players[i] is Dictionary:
		return
	var d: Dictionary = _saved_players[i]
	p.progression.level = int(d.get("level", 1))
	p.progression.xp = float(d.get("xp", 0.0))
	p.add_xp(0.0)
	p._recalc_max_hp()
	p.hp = p.max_hp
	p.cash = int(d.get("cash", 0))
	_m.economy.inventory(p.peer_id).from_array(d.get("items", []))
	_m.economy._apply(p)
	_m.economy._broadcast(p.peer_id)
	_saved_players[i] = null


func is_last_city() -> bool:
	return route.size() >= int(cfg.get("cities_per_run", 3))


func city_info(id: String) -> Dictionary:
	return GameData.load_json("cities.json").get(id, {})


## Host: the photocard is over.
func _on_city_finished() -> void:
	if is_last_city():
		SaveGame.record_run(route, grades)
		SaveGame.erase(save_path)
		_m.session.set_run_complete(float(cfg.get("run_complete_seconds", 14.0)))
		return
	options = (cfg.get("pool", []) as Array).filter(func(c: String) -> bool: return not route.has(c))
	votes.clear()
	_m.session.go_to_globe(float(cfg.get("globe_seconds", 25.0)))
	SaveGame.save_run(save_path, snapshot_for_save())


## Host, every tick.
func host_step() -> void:
	if _m.session.phase != "globe" or options.is_empty():
		return
	if _m.session.timer <= 0.0 or votes.size() >= _m.players.get_child_count():
		travel(winner())


func winner() -> String:
	var best: String = options[0]
	var best_n: int = -1
	for c: String in options:
		var n: int = votes.values().count(c)
		if n > best_n:
			best_n = n
			best = c
	return best


## Host: fly on to `id` and start its first intermission.
func travel(id: String) -> void:
	route.append(id)
	options.clear()
	votes.clear()
	_m.change_city(id)
	_m.session.start_city()
	city_changed.emit(id)


@rpc("any_peer", "call_local", "reliable")
func request_vote(city_id: String) -> void:
	if not multiplayer.is_server() or _m.session.phase != "globe" or not options.has(city_id):
		return
	var peer: int = multiplayer.get_remote_sender_id()
	votes[peer if peer != 0 else 1] = city_id


func _on_run_reset() -> void:
	route = [start_city()]
	grades.clear()
	options.clear()
	votes.clear()
	if _m.city.id != start_city():
		_m.change_city(start_city())


func encode() -> Array:
	var v: Array = []
	for peer: int in votes:
		v.append_array([peer, votes[peer]])
	return [route, options, v, grades]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 4:
		return
	route = s[0]
	options = s[1]
	grades = s[3]
	votes.clear()
	for i: int in range(0, (s[2] as Array).size() - 1, 2):
		votes[int(s[2][i])] = str(s[2][i + 1])


## What the run save keeps (core/save_game.gd), host only.
func snapshot_for_save() -> Dictionary:
	var players: Array = []
	for p: Node in _m.players.get_children():
		players.append({"level": p.level, "xp": p.xp, "cash": p.cash, "items": _m.economy.inventory(p.peer_id).to_array()})
	return {"seed": _m.run_seed, "route": route, "grades": grades, "options": options,
		"doom": _m.session.doom.value, "second_winds": _m.session.second_winds, "players": players}
