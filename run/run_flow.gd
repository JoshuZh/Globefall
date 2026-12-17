extends Node
## The run (M6): which cities this run visits. After each photocard the
## team boards the plane hub (M6A) and votes at the map table for the next
## stop (storms may close one, a damaged plane cannot fly long legs), then
## flies; half the legs bring a flight event. After the last city the run
## is complete. Doom, levels, cash, items and hull carry between cities.
## Host-authoritative: clients only send votes and draw the result.

signal city_changed(city_id: String)

const GameData := preload("res://core/game_data.gd")
const SaveGame := preload("res://core/save_game.gd")
const Routes := preload("res://run/routes.gd")
const SeededRng := preload("res://core/rng.gd")
const PlaneScript := preload("res://run/plane.gd")
const EventsScript := preload("res://run/flight_events.gd")
const StoryScript := preload("res://run/story.gd")
const RulesScript := preload("res://run/run_rules.gd")
const Modifiers := preload("res://run/modifiers.gd")
const EVENTS: Array[String] = ["pirates", "fire", "turbulence", "distress"]

var cfg: Dictionary = {}
var route: Array = []  # cities freed or being fought, in order
var options: Array = []  # next-stop choices while on the globe map
var votes: Dictionary = {}  # peer -> city id
var grades: Array = []  # photocard grade per freed city
var legs: Array = []  # this leg's choices with open/closed and why (run/routes.gd)
var chosen: String = ""  # where the plane is flying
var plane: Node3D
var events: Node3D
var story: Node  # taunts, news, awards (run/story.gd)
var rules: RefCounted = RulesScript.new()  # stamps, orders, alliances (run/run_rules.gd)
var _rng: SeededRng
var save_path: String = SaveGame.RUN_PATH
var _saved_players: Array = []  # from a resumed save, applied by join order
var _resume: Dictionary = {}
var _m: Node


func setup(m: Node) -> void:
	_m = m
	cfg = GameData.load_json("run.json")
	route = [start_city()]
	_rng = SeededRng.new(m.run_seed).fork("route")
	if plane == null:
		plane = PlaneScript.new()
		plane.name = "Plane"
		m.add_child(plane)
		plane.build()
		plane.session = m.session
		plane.notify = func(_peer: int, text: String) -> void: _tell_all(text)
		events = EventsScript.new()
		plane.add_child(events)
		story = StoryScript.new()
		story.name = "Story"
		m.add_child(story)
		story.setup(m.run_seed)
		m.enemies.enemy_killed.connect(func(_t: String, _e: String, killer: int) -> void: story.add(killer, "kills"))
		m.economy.tally = story.add
	_resume = SaveGame.migrate(m.resume) if m.multiplayer.is_server() else {}
	if not _resume.is_empty():
		route = _resume.get("route", route).duplicate()
		grades = _resume.get("grades", []).duplicate()
		_saved_players = _resume.get("players", [])
		plane.hull = float(_resume.get("hull", 100.0))
	if m.multiplayer.is_server():
		rules.reset(m.stamps)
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
		plane.hull = plane.max_hull()  # a new run: stamps apply
		_m.session.doom.add(Modifiers.get_fx("doom_start"))
		for p: Node in _m.players.get_children():
			p.cash += int(Modifiers.get_fx("start_cash"))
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
	story.make_news(_m)
	if is_last_city():
		story.make_awards(_m.players.get_children().map(func(p: Node) -> int: return p.peer_id))
		SaveGame.record_run(route, grades)
		SaveGame.erase(save_path)
		_m.session.set_run_complete(float(cfg.get("run_complete_seconds", 14.0)))
		return
	var leg_cfg: Dictionary = cfg.duplicate()
	leg_cfg["closure_chance"] = float(cfg.get("closure_chance", 0.35)) * Modifiers.get_fx("closure_mult")
	legs = Routes.legs(leg_cfg, str(route.back()), route, plane.hull, _rng)
	options = Routes.open_ids(legs)
	rules.offer_orders(_rng)
	rules.plan_alliances(options, route, _rng)
	for c: String in rules.alliances:
		story.news += "\nRUMOUR: %s is talking to %s. Fly there and you fight both." % [city_info(rules.alliances[c]).get("ruler", ""), city_info(c).get("ruler", "")]
	story.version += 1
	votes.clear()
	chosen = ""
	_m.session.go_to_globe(float(cfg.get("globe_seconds", 25.0)))
	for p: Node3D in _m.players.get_children():
		p.position = plane.spawn_point(p.get_index())
		p.velocity = Vector3.ZERO
	SaveGame.save_run(save_path, snapshot_for_save())


## Host, every tick: repairs and the vote on the ground, events in the air.
func host_step(delta: float, inputs: Dictionary) -> void:
	story.host_step(delta, _m)
	if _m.city.boss.active:
		rules.ally_uses = _m.city.boss.lend_uses
	match _m.session.phase:
		"globe":
			plane.repair_step(delta, _m.players, inputs)
			if not options.is_empty() and (_m.session.timer <= 0.0 or votes.size() >= _m.players.get_child_count()):
				_take_off(winner())
		"flight":
			var over: bool = events.host_step(delta, _m, inputs) if events.active() else false
			if over or _m.session.timer <= 0.0:
				if events.active():
					events._timeout(_m)
				travel(chosen)


## Host: leave for `id`. Storms shake the plane; half the legs roll an event.
func _take_off(id: String) -> void:
	chosen = id
	rules.take_order(_m.session)
	var lend: Dictionary = _lend(str(rules.alliances.get(id, "")))
	rules.on_take_off(id, legs, int(lend.get("uses", 0)))
	if legs.any(func(l: Dictionary) -> bool: return not l["open"] and str(l["why"]).contains(" over ")):
		plane.damage(float(cfg.get("plane", {}).get("storm_hull", 8.0)))
	var ev: Dictionary = cfg.get("events", {})
	if _rng.randf() >= float(ev.get("chance", 0.5)):
		_m.session._set_phase("flight", float(ev.get("cruise_seconds", 6.0)))
		return
	var kind: String = EVENTS[_rng.randi_range(0, EVENTS.size() - 1)]
	var k: Dictionary = ev.get(kind, {})
	var secs: float = float(k.get("seconds", _rng.randf_range(60.0, 90.0)))
	_m.session._set_phase("flight", secs + 0.5)
	events.start(kind, k, plane, secs, _rng)
	if kind == "pirates":
		var n: int = int(k.get("pirates", 3)) + _m.players.get_child_count()
		var at: Array = plane.spots("pirates")
		for i: int in n:
			var e: Node = _m.enemies.spawn("grunt" if i % 3 else "shooter", "", at[i % at.size()], float(k.get("pirate_hp", 35.0)))
			e.home = at[i % at.size()]
			var them: Array = _m.session.standing_players()
			if not them.is_empty():
				e.alert(them[0])
	_tell_all(events.status(_m.players.get_child_count()))


func _tell_all(text: String) -> void:
	for p: Node in _m.players.get_children():
		_m.economy._notify(p.peer_id, text)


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
	legs.clear()
	rules.reset(rules.stamps)
	plane.hull = plane.max_hull()
	story.reset()
	_m.session.doom.add(Modifiers.get_fx("doom_start"))
	for p: Node in _m.players.get_children():
		p.cash += int(Modifiers.get_fx("start_cash"))
	_rng = SeededRng.new(_m.run_seed).fork("route")
	if _m.city.id != start_city():
		_m.change_city(start_city())


func encode() -> Array:
	var v: Array = []
	for peer: int in votes:
		v.append_array([peer, votes[peer]])
	var l: Array = []
	for x: Dictionary in legs:
		l.append_array([x["id"], x["open"], x["why"], x["km"]])
	return [route, options, v, grades, l, plane.encode(), events.encode(), chosen, rules.encode()]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 9:
		return
	legs.clear()
	for i: int in range(0, (s[4] as Array).size() - 3, 4):
		legs.append({"id": s[4][i], "open": s[4][i + 1], "why": s[4][i + 2], "km": s[4][i + 3]})
	plane.apply_snapshot(s[5])
	events.apply_snapshot(s[6])
	chosen = str(s[7])
	rules.apply_snapshot(s[8])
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
		"doom": _m.session.doom.value, "hull": plane.hull, "second_winds": _m.session.second_winds, "players": players}


@rpc("any_peer", "call_local", "reliable")
func request_order(order_id: String) -> void:
	if not multiplayer.is_server() or _m.session.phase != "globe" or not rules.offers.has(order_id):
		return
	var peer: int = multiplayer.get_remote_sender_id()
	rules.votes[peer if peer != 0 else 1] = order_id


## The gimmick a ruler lends when allied (cities.json boss "lend").
func _lend(ruler_city: String) -> Dictionary:
	if ruler_city == "":
		return {}
	var bosses: Dictionary = city_info(ruler_city).get("boss", {})
	return bosses.values()[0].get("lend", {}) if not bosses.is_empty() else {}
