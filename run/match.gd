extends Node3D
## One arena session. The host simulates players, enemies, projectiles and
## the wave set from player inputs and sends snapshots (30 per second);
## clients send inputs and draw what the host says.

signal shot_fired(from: Vector3, to: Vector3)

const PlayerScript := preload("res://actors/player.gd")
const PistolScript := preload("res://combat/pistol.gd")
const Aim := preload("res://combat/aim.gd")
const Tracer := preload("res://combat/tracer.gd")
const HitRules := preload("res://combat/hit_rules.gd")
const Heat := preload("res://combat/heat.gd")
const SeededRng := preload("res://core/rng.gd")
const Snapshot := preload("res://run/snapshot.gd")
const Bot := preload("res://run/bot.gd")
const GameData := preload("res://core/game_data.gd")
const InputSetup := preload("res://core/input_setup.gd")
const Toon := preload("res://core/toon.gd")
const INPUT_TIMEOUT: float = 0.5
const SHOT_MASK: int = 1 | 4
const FALL_LIMIT: float = -20.0
const SNAPSHOT_EVERY: int = 2  # physics ticks
const SPAWNS: Array[Vector3] = [Vector3(-2, 0, 4), Vector3(2, 0, 4), Vector3(-4, 0, 6), Vector3(4, 0, 6)]

var input_override: PlayerInput = null  # tests set this instead of devices
var bot: bool = false  # debug autopilot, see run/bot.gd
var run_seed: int = 0
var stats: Dictionary = {}
var level_rules: Dictionary = {}
var _inputs: Dictionary = {}  # peer id -> PlayerInput
var _input_time: Dictionary = {}  # peer id -> time of last input
var _pistols: Dictionary = {}  # peer id -> pistol
var _ready_peers: Dictionary = {}  # peers whose arena exists (they sent input)
var _time: float = 0.0
var _tick: int = 0
var _next_log: float = 1.0
var _fx_rng: SeededRng

@onready var players: Node3D = $Players
@onready var enemies: Node3D = $Enemies
@onready var projectiles: Node3D = $Projectiles
@onready var session: Node = $Session
@onready var economy: Node = $Economy
@onready var city: Node3D = $City
@onready var camera: Camera3D = $Camera


func _ready() -> void:
	InputSetup.ensure_actions()
	city.session = session
	city.load_city("sydney")
	Toon.apply(self)
	stats = GameData.class_stats("courier")
	level_rules = GameData.load_json("rules.json").get("level_up", {})
	camera.local_id = multiplayer.get_unique_id()
	camera.players = players
	if run_seed == 0:
		run_seed = int(Time.get_unix_time_from_system())
	session.city = city
	session.economy = economy
	session.setup(players, enemies, projectiles, run_seed)
	city.allies.setup(city.data.get("ally", {}), players, enemies, economy, session)
	city.boss.is_replica = not multiplayer.is_server()
	economy.setup(players, enemies, session, run_seed, stats)
	economy.shop_pos = $Quartermaster.global_position
	_fx_rng = SeededRng.new(run_seed).fork("on_hit")
	if multiplayer.is_server():
		enemies.hurt = hurt
		enemies.civilians = city.civilians.live
		enemies.fire_projectile = projectiles.fire
		projectiles.hurt = hurt
		city.boss.damage_player = damage_player
		city.boss.fire_rocks = _fire_rocks
		city.boss.call_crew = session.add_crew
		session.phase_changed.connect(_on_phase)
		enemies.enemy_killed.connect(session.on_enemy_killed)
		enemies.enemy_killed.connect(economy.on_enemy_killed)
		session.phase_changed.connect(economy.on_phase)
		session.run_reset.connect(economy.reset_run)
		economy.ready_peers = _connected_ready_peers
		multiplayer.peer_connected.connect(_add_player)
		multiplayer.peer_disconnected.connect(_remove_player)
		_add_player(1)
		for id: int in multiplayer.get_peers():
			_add_player(id)


func _physics_process(delta: float) -> void:
	_time += delta
	_tick += 1
	var local: PlayerInput = Bot.input(self, _time) if bot else (input_override if input_override != null else camera.read_input())
	if multiplayer.is_server():
		_inputs[1] = local
		_input_time[1] = _time
		_step_host(delta)
	else:
		_submit_input.rpc_id(1, local.to_array())
	if bot and _time >= _next_log:
		_next_log += 1.0
		Bot.log_sync(self, _time)


func _unhandled_input(event: InputEvent) -> void:
	if not multiplayer.is_server() or not OS.is_debug_build():
		return
	if event.is_action_pressed("debug_doom"):
		session.doom.add(10.0)
	elif event.is_action_pressed("debug_clear_wave"):
		debug_clear()


## Host debug (F9): kill every enemy, and the boss.
func debug_clear() -> void:
	for e: Node in enemies.live_enemies():
		enemies.hit(e, 1e9)
	if city.boss.active:
		HitRules.resolve(self, players.get_child(0), city.boss.get_node("Vent0"), 1e9, null)


## Host: an enemy attack landed on a player or a civilian.
func hurt(target: Node3D, amount: float) -> void:
	if target.has_meta("civilian"):
		city.civilians.damage(target, amount)
	else:
		target.take_damage(amount)


## Host: the boss lobs rocks at the standing players (slow, dodgeable).
func _fire_rocks(from: Vector3, targets: Array, count: int) -> void:
	var b: Dictionary = city.boss.stats
	for i: int in count:
		if targets.is_empty():
			return
		var t: Node3D = targets[i % targets.size()]
		var spread: Vector3 = Vector3(i - count / 2, 0, 0) * 1.6
		projectiles.fire(from, t.global_position + Vector3(0, 0.9, 0) + spread, float(b.get("rock_speed", 12.0)), float(b.get("rock_damage", 12)) * session.doom.enemy_damage_mult())


## Host: liberation and the photocard freeze everyone in a team pose.
func _on_phase(phase: String) -> void:
	var posing: bool = phase == "liberation" or phase == "photocard"
	for p: Node3D in players.get_children():
		p.posing = posing
		if phase == "photocard":
			var spot: Node3D = city.set_scene.get_node("Photo/Pose%d" % (p.get_index() % 4 + 1))
			p.global_position = spot.global_position
			p.yaw = 0.0


## Host: damage from enemies and projectiles.
func damage_player(peer_id: int, amount: float) -> void:
	var p: Node = players.get_node_or_null(str(peer_id))
	if p != null:
		p.take_damage(amount)


func _step_host(delta: float) -> void:
	for p: Node in players.get_children():
		var id: int = p.peer_id
		var input: PlayerInput = _inputs.get(id)
		if input == null or _time - float(_input_time.get(id, 0.0)) > INPUT_TIMEOUT:
			input = PlayerInput.new()
			input.yaw = p.yaw
			input.pitch = p.pitch
			_inputs[id] = input
		if p.posing:
			input = PlayerInput.new()
			input.yaw = p.yaw
		p.simulate(input, delta)
		Heat.step(p, city.weather(), delta)
		if p.position.y < FALL_LIMIT:
			p.position = SPAWNS[p.get_index() % SPAWNS.size()]
			p.velocity = Vector3.ZERO
		if input.fire and p.is_standing() and Heat.can_fire(p) and _pistols[id].try_fire(_time, p.fire_rate_mult()):
			Heat.on_shot(p, city.weather())
			_fire(p)
		if input.use_item:
			economy.use_item(id)
	session.host_step(delta, _inputs)
	economy.step(delta, _time)
	var standing: Array = session.standing_players()
	enemies.step(delta, standing)
	projectiles.step(delta, standing + city.civilians.live())
	if city.boss.active:
		city.boss.step(delta, standing)
	city.allies.step(delta)
	if _tick % SNAPSHOT_EVERY == 0:
		var snap: Dictionary = Snapshot.encode(players.get_children(), enemies.encode(), projectiles.encode(), session.encode(), city.encode())
		for id: int in _connected_ready_peers():
			_receive_snapshot.rpc_id(id, snap)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _submit_input(data: Variant) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if not players.has_node(str(id)):
		return
	_inputs[id] = PlayerInput.from_array(data)
	_input_time[id] = _time
	if not _ready_peers.has(id):
		_ready_peers[id] = true
		economy.welcome(id)


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(data: Variant) -> void:
	var s: Dictionary = Snapshot.decode(data)
	if s.is_empty():
		return
	var seen: Dictionary = {}
	var index: int = 0
	for e: Dictionary in s["players"]:
		seen[e["id"]] = true
		var p: Node = players.get_node_or_null(str(e["id"]))
		if p == null:
			p = _spawn(e["id"], index)
			p.is_replica = true
			p.collision_layer = 0
		p.apply_remote(e)
		index += 1
	for p: Node in players.get_children():
		if not seen.has(p.peer_id):
			p.queue_free()
	enemies.apply_snapshot(s["enemies"])
	projectiles.apply_snapshot(s["shots"])
	session.apply_snapshot(s["session"])
	city.apply_snapshot(s["city"])


@rpc("authority", "call_remote", "unreliable")
func _shot_fx(from: Vector3, to: Vector3) -> void:
	_show_shot(from, to)


func _add_player(id: int) -> void:
	if players.has_node(str(id)):
		return
	_spawn(id, players.get_child_count())
	_pistols[id] = PistolScript.new(stats.get("primary", {}))
	economy.add_player(id)


func _remove_player(id: int) -> void:
	var p: Node = players.get_node_or_null(str(id))
	if p != null:
		players.remove_child(p)
		p.queue_free()
	for d: Dictionary in [_inputs, _input_time, _pistols, _ready_peers]:
		d.erase(id)
	city.allies.remove(id)
	economy.remove_player(id)


func _spawn(id: int, index: int) -> Node:
	var p: CharacterBody3D = PlayerScript.new()
	p.setup(id, stats, index, level_rules)
	p.position = SPAWNS[index % SPAWNS.size()]
	players.add_child(p)
	return p


func _fire(p: Node3D) -> void:
	var pistol: RefCounted = _pistols[p.peer_id]
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = [p.get_rid()]
	# Ray 1: from the shooter's camera through the crosshair.
	var cam: Transform3D = Aim.camera_transform(p.global_position, p.yaw, p.pitch)
	var far: Vector3 = cam.origin - cam.basis.z * pistol.weapon_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, far, SHOT_MASK, exclude))
	var aim_point: Vector3 = hit["position"] if not hit.is_empty() else far
	# Ray 2: from the gun to that point, so cover blocks shots.
	var muzzle: Vector3 = p.global_position + Aim.EYE
	var past: Vector3 = aim_point + (aim_point - muzzle).normalized() * 0.1
	var hit2: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, past, SHOT_MASK, exclude))
	var end: Vector3 = hit2["position"] if not hit2.is_empty() else aim_point
	var segments: Array = [[muzzle, end]]
	if not hit2.is_empty():
		segments.append_array(HitRules.resolve(self, p, hit2["collider"], pistol.damage * p.damage_mult(), _fx_rng))
	for s: Array in segments:
		_show_shot(s[0], s[1])
		for id: int in _connected_ready_peers():
			_shot_fx.rpc_id(id, s[0], s[1])


func _show_shot(from: Vector3, to: Vector3) -> void:
	shot_fired.emit(from, to)
	Tracer.spawn(self, from, to)


func _connected_ready_peers() -> Array[int]:
	var out: Array[int] = []
	for id: int in multiplayer.get_peers():
		if _ready_peers.has(id):
			out.append(id)
	return out
