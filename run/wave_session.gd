extends Node
## The wave set (M3): intermission -> wave -> ... -> victory, plus Doom,
## downed / revive / bleed-out, Second Winds and XP. Host-authoritative;
## clients mirror the state from snapshots (see encode / apply_snapshot).

signal phase_changed(phase: String)
signal run_reset

const GameData := preload("res://core/game_data.gd")
const SeededRng := preload("res://core/rng.gd")
const DoomScript := preload("res://run/doom.gd")
const WavePlan := preload("res://run/wave_plan.gd")
const PHASES: Array[String] = ["intermission", "active", "victory", "run_over", "liberation", "photocard"]
const Director := preload("res://run/director.gd")
const Brain := preload("res://actors/enemy_brain.gd")

var phase: String = "intermission"
var wave_index: int = 0
var timer: float = 0.0
var second_winds: int = 2
var doom: RefCounted
var waves: Dictionary = {}
var enemy_data: Dictionary = {}
var rules: Dictionary = {}
var players: Node3D
var enemies: Node3D
var projectiles: Node3D
var markers: Array = []  # pending spawns: {type, elite, pos, t}
var enemies_left: int = 0  # clients: from snapshot
var city: Node3D = null  # set before setup(); null = plain wave set
var economy: Node = null
var ready_peers: Dictionary = {}  # peers ready for the next wave (G)
var ready_count: int = 0
var _queue: Array = []
var _spawn_t: float = 0.0
var _rng: SeededRng
var _seed: int = 1


func setup(p_players: Node3D, p_enemies: Node3D, p_projectiles: Node3D, run_seed: int) -> void:
	players = p_players
	enemies = p_enemies
	projectiles = p_projectiles
	waves = GameData.load_json("waves.json")
	enemy_data = GameData.load_json("enemies.json")
	rules = GameData.load_json("rules.json")
	enemies.setup(enemy_data)
	_seed = run_seed
	reset_run()


func reset_run() -> void:
	doom = DoomScript.new(rules.get("doom", {}))
	_rng = SeededRng.new(_seed)
	wave_index = 0
	second_winds = int(rules.get("death", {}).get("second_winds", 2))
	if city != null:
		city.reset()
	_clear_field()
	for p: Node in players.get_children():
		p.reset_progress(rules.get("level_up", {}))
		_restore(p, 1.0, true)
	run_reset.emit()
	_set_phase("intermission", float(waves.get("first_intermission", 6.0)))


func wave_list() -> Array:
	if city != null and not city.waves().is_empty():
		return city.waves()
	return waves.get("waves", [])


func wave_count() -> int:
	return wave_list().size()


func wave_name() -> String:
	var list: Array = wave_list()
	return str(list[mini(wave_index, list.size() - 1)].get("name", "Wave %d" % (wave_index + 1))) if not list.is_empty() else ""


func remaining() -> int:
	return _queue.size() + markers.size() + enemies.live_count() + (1 if city != null and city.boss_alive() else 0)


func standing_players() -> Array:
	return players.get_children().filter(func(p: Node) -> bool: return p.is_standing())


## Host tick. `inputs` maps peer id -> PlayerInput (for revive holds).
func host_step(delta: float, inputs: Dictionary) -> void:
	timer -= delta
	if city != null:
		city.tick(delta)
	match phase:
		"intermission":
			_ready_step(inputs)
			if timer <= 0.0:
				_start_wave()
		"active":
			doom.tick_combat(delta)
			enemies.damage_mult = doom.enemy_damage_mult()
			_spawn_step(delta)
			_revive_step(delta, inputs)
			if players.get_child_count() > 0 and standing_players().is_empty():
				_team_wiped()
			elif remaining() == 0:
				_wave_cleared()
		"liberation":
			if timer <= 0.0:
				_set_phase("photocard", float(city.data.get("photocard_seconds", 14.0)))
		"victory", "run_over", "photocard":
			if timer <= 0.0:
				reset_run()
	enemies_left = remaining()


func on_enemy_killed(type: String, elite: String, _killer: int = 0) -> void:
	var xp: float = float(enemy_data.get(type, {}).get("xp", 1))
	if elite != "":
		xp *= float(enemies.elite_mod(elite).get("xp_mult", 1.0))
	for p: Node in players.get_children():
		p.add_xp(xp)


func encode() -> Array:
	var m := PackedFloat32Array()
	var warn: float = float(waves.get("spawn_warning", 1.0))
	for k: Dictionary in markers:
		m.append_array([k["pos"].x, k["pos"].y, k["pos"].z, clampf(k["t"] / warn, 0.0, 1.0)])
	return [PHASES.find(phase), wave_index, timer, doom.value, second_winds, remaining(), m, ready_count]


func apply_snapshot(s: Array) -> void:
	if s.size() != 8:
		return
	ready_count = int(s[7])
	phase = PHASES[clampi(int(s[0]), 0, PHASES.size() - 1)]
	wave_index = int(s[1])
	timer = float(s[2])
	doom.value = float(s[3])
	second_winds = int(s[4])
	enemies_left = int(s[5])
	markers.clear()
	var m: PackedFloat32Array = s[6]
	for i: int in range(0, m.size() - 3, 4):
		markers.append({"pos": Vector3(m[i], m[i + 1], m[i + 2]), "t": m[i + 3]})


func _start_wave() -> void:
	var list: Array = wave_list()
	var extra: Dictionary = waves.get("per_extra_player", {})
	_queue = WavePlan.build(list[wave_index], enemy_data, players.get_child_count(),
		float(extra.get("budget", 0.3)), _rng.fork("wave%d" % wave_index))
	_spawn_t = 0.0
	for p: Node in players.get_children():
		if p.dead:
			_restore(p, 1.0, true)  # bled-out players return for the next wave
	if city != null:
		city.on_wave_start(list[wave_index], players.get_child_count(), doom.enemy_hp_mult())
	_set_phase("active", 0.0)


func _spawn_step(delta: float) -> void:
	var warn: float = float(waves.get("spawn_warning", 1.0))
	for k: Dictionary in markers.duplicate():
		k["t"] += delta
		if k["t"] >= warn:
			markers.erase(k)
			_spawn_enemy(k)
	_spawn_t -= delta
	var cap: int = int(waves.get("max_alive", 60))
	if _spawn_t <= 0.0 and not _queue.is_empty() and enemies.live_count() + markers.size() < cap:
		_spawn_group()


func _spawn_enemy(k: Dictionary) -> void:
	var def: Dictionary = enemy_data.get(k["type"], {})
	var extra: Dictionary = waves.get("per_extra_player", {})
	var elite_mult: float = float(enemies.elite_mod(k["elite"]).get("hp_mult", 1.0)) if k["elite"] != "" else 1.0
	var hp: float = WavePlan.enemy_hp(float(def.get("hp", 10)), players.get_child_count(),
		float(extra.get("enemy_hp", 0.35)), doom.enemy_hp_mult(), elite_mult)
	var e: Node = enemies.spawn(k["type"], k["elite"], k["pos"], hp)
	e.home = k.get("home", k["pos"])
	if k.get("alert", false) and not standing_players().is_empty():
		e.alert(Brain.nearest(e, standing_players()))  # called in by the boss: already angry


## The director picks where the next group of 3-5 appears (run/director.gd).
func _spawn_group() -> void:
	var cfg: Dictionary = waves.get("director", {})
	_spawn_t = float(cfg.get("group_interval", 5.0))
	var nav: RID = players.get_world_3d().navigation_map
	var at: Variant = _queue[0].get("at")
	var centre: Vector3 = Director.snap(nav, at) if at is Vector3 else Director.pick(_rng, standing_players().map(func(p: Node3D) -> Vector3: return p.global_position), city, nav, cfg)
	var spread: float = float(cfg.get("spread", 3.0))
	for i: int in _rng.randi_range(int(cfg.get("group_min", 3)), int(cfg.get("group_max", 5))):
		if _queue.is_empty():
			break
		var next: Dictionary = _queue.pop_front()
		var pos: Vector3 = Director.snap(nav, centre + Vector3((_rng.randf() - 0.5) * spread * 2.0, 0, (_rng.randf() - 0.5) * spread * 2.0))
		markers.append({"type": next["type"], "elite": next["elite"], "pos": pos + Vector3(0, 0.1, 0), "t": 0.0, "home": centre, "alert": at is Vector3})


func _revive_step(delta: float, inputs: Dictionary) -> void:
	var death: Dictionary = rules.get("death", {})
	var need: float = float(death.get("revive_seconds", 4.0))
	var reach: float = float(death.get("revive_range", 2.2))
	for p: Node3D in players.get_children():
		if not p.downed:
			continue
		var helped: bool = false
		for q: Node3D in standing_players():
			var input: PlayerInput = inputs.get(q.peer_id)
			if input != null and input.interact and q.position.distance_to(p.position) <= reach:
				helped = true
		if helped:
			p.revive += delta
			if p.revive >= need:
				p.revive_up(float(death.get("revive_hp_fraction", 0.5)))
		else:
			p.revive = 0.0
			p.bleed += delta
			if p.bleed >= float(death.get("bleed_out_seconds", 20.0)):
				p.bleed_out()


func _team_wiped() -> void:
	if second_winds > 0:
		second_winds -= 1
		_clear_field()
		for p: Node in players.get_children():
			_restore(p, 1.0)
		_set_phase("intermission", 4.0)  # same wave again
	else:
		_clear_field()
		_set_phase("run_over", float(waves.get("victory_pause", 10.0)))


func _wave_cleared() -> void:
	for p: Node in players.get_children():
		_restore(p, 1.0)
	if city != null and city.on_wave_cleared(wave_list()[wave_index], economy, players.get_children()):
		_set_phase("liberation", float(city.data.get("liberation_seconds", 7.0)))
		return
	wave_index += 1
	if wave_index >= wave_count():
		wave_index = wave_count() - 1
		_set_phase("victory", float(waves.get("victory_pause", 10.0)))
	else:
		_set_phase("intermission", float(waves.get("intermission", 10.0)))


func _restore(p: Node, fraction: float, home: bool = false) -> void:
	p.revive_up(fraction)
	if home and city != null:
		p.position = city.player_spawn(p.get_index())  # back to the safe zone
		p.velocity = Vector3.ZERO


func _clear_field() -> void:
	_queue.clear()
	markers.clear()
	enemies.clear()
	projectiles.clear()
	if city != null:
		city.clear()


## Host: the ruler fell. His crew gives up too.
func on_boss_dead() -> void:
	_queue.clear()
	markers.clear()
	enemies.clear()
	projectiles.clear()


## Host: the boss calls reinforcements (spawned with the usual warning).
func add_crew(crew: Dictionary) -> void:
	for type: String in crew:
		for i: int in int(crew[type]):
			_queue.push_front({"type": type, "elite": "", "at": city.boss.global_position if city != null else Vector3.ZERO})


func _set_phase(p: String, t: float) -> void:
	phase = p
	timer = t
	ready_peers.clear()
	ready_count = 0
	phase_changed.emit(p)


## Everyone pressed G: start the wave in 3 s.
func _ready_step(inputs: Dictionary) -> void:
	for p: Node in players.get_children():
		var input: PlayerInput = inputs.get(p.peer_id)
		if input != null and input.ready:
			ready_peers[p.peer_id] = true
	ready_count = ready_peers.size()
	if ready_count >= players.get_child_count() and players.get_child_count() > 0:
		timer = minf(timer, 3.0)
