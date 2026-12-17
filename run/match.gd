extends Node3D
## One arena session. The host simulates players, enemies, projectiles and
## the wave set from player inputs and sends snapshots (30 per second);
## clients send inputs and draw what the host says.

signal shot_fired(from: Vector3, to: Vector3)

const PlayerScript := preload("res://actors/player.gd")
const PistolScript := preload("res://combat/pistol.gd")
const Aim := preload("res://combat/aim.gd")
const Tracer := preload("res://combat/tracer.gd")
const HostActions := preload("res://run/host_actions.gd")
const Heat := preload("res://combat/heat.gd")
const SeededRng := preload("res://core/rng.gd")
const Snapshot := preload("res://run/snapshot.gd")
const Bot := preload("res://run/bot.gd")
const GameData := preload("res://core/game_data.gd")
const InputSetup := preload("res://core/input_setup.gd")
const Toon := preload("res://core/toon.gd")
const Modifiers := preload("res://run/modifiers.gd")
const SnapExtras := preload("res://run/snapshot_extras.gd")
const INPUT_TIMEOUT: float = 0.5
const FALL_LIMIT: float = -20.0
const SNAPSHOT_EVERY: int = 2  # physics ticks

var input_override: PlayerInput = null  # tests set this instead of devices
var bot: bool = false  # debug autopilot, see run/bot.gd
var kit: Node  # class abilities (run/class_kit.gd)
var my_class: String = "courier"  # picked in the menu; sent to the host once (M8)
var _class_sent: bool = false
var stamps: Array = []  # Passport Stamps the host equipped (run/run_rules.gd)
var resume: Dictionary = {}  # a saved run to continue (core/save_game.gd), host only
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
var _story_sent: int = -1

@onready var players: Node3D = $Players
@onready var enemies: Node3D = $Enemies
@onready var projectiles: Node3D = $Projectiles
@onready var session: Node = $Session
@onready var economy: Node = $Economy
@onready var city: Node3D = $City
@onready var camera: Camera3D = $Camera
@onready var run: Node = $Run


func _ready() -> void:
	InputSetup.ensure_actions()
	city.session = session
	city.is_replica = not multiplayer.is_server()
	if multiplayer.is_server():
		city.hooks = {"damage_player": damage_player, "call_crew": session.add_crew,
			"fire_rocks": func(f: Vector3, t: Array, c: int) -> void: HostActions.fire_rocks(f, t, c, self)}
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
	var spawn_fx: Node3D = preload("res://run/spawn_fx.gd").new()
	spawn_fx.session = session
	add_child(spawn_fx)
	economy.setup(players, enemies, session, run_seed, stats)
	kit = preload("res://run/class_kit.gd").new()
	kit.name = "Kit"
	add_child(kit)
	kit.setup(self)
	var juice: Node3D = preload("res://core/juice.gd").new()
	juice.name = "Juice"
	add_child(juice)
	juice.setup(self)
	run.setup(self)
	city.ghosts.notify = economy._notify
	change_city(run.current_city())
	city.switch_requested.connect(change_city)
	_fx_rng = SeededRng.new(run_seed).fork("on_hit")
	if multiplayer.is_server():
		enemies.hurt = hurt
		enemies.civilians = city.civilians.live
		enemies.fire_projectile = projectiles.fire
		projectiles.hurt = hurt
		session.phase_changed.connect(func(ph: String) -> void: HostActions.on_phase(ph, self))
		enemies.enemy_killed.connect(session.on_enemy_killed)
		enemies.enemy_killed.connect(economy.on_enemy_killed)
		session.phase_changed.connect(economy.on_phase)
		session.run_reset.connect(economy.reset_run)
		session.run_reset.connect(kit.reset)
		economy.ready_peers = _connected_ready_peers
		multiplayer.peer_connected.connect(_add_player)
		multiplayer.peer_disconnected.connect(_remove_player)
		_add_player(1)
		for id: int in multiplayer.get_peers():
			_add_player(id)
		run.after_ready()


## Host and clients: swap the stage for another city (M6). The host calls
## this when the team flies on; clients follow the city id in snapshots.
func change_city(id: String) -> void:
	kit.bombs.clear()
	if city.set_scene != null:
		city.unload()
	enemies.clear()
	projectiles.clear()
	city.load_city(id)
	Toon.apply(city.set_scene)
	Toon.apply(city.boss)
	city.allies.setup(city.data.get("ally", {}), players, enemies, economy, session)
	city.allies.on_stomp = func(at: Vector3, r: float) -> void: kit.blasts.append([at, r, 0.4])
	$Quartermaster.global_position = city.set_scene.get_node("ShopSpot").global_position
	economy.shop_pos = $Quartermaster.global_position
	for p: Node3D in players.get_children():
		p.position = city.player_spawn(p.get_index())
		p.riding = false
		p.velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_time += delta
	_tick += 1
	if not _class_sent and players.has_node(str(multiplayer.get_unique_id())):
		_class_sent = true
		request_class.rpc_id(1, my_class)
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
		HostActions.debug_clear(self)



## Host: an enemy attack landed on a player or a civilian.
func hurt(target: Node3D, amount: float) -> void:
	if target.has_meta("civilian"):
		city.civilians.damage(target, amount)
	elif target.get("riding") == true and city.vehicle != null:
		city.vehicle.absorb(amount, players)  # the vehicle shields its riders
	else:
		target.take_damage(amount)




## Host: damage from enemies and projectiles.
func damage_player(peer_id: int, amount: float) -> void:
	var p: Node = players.get_node_or_null(str(peer_id))
	if p != null:
		if p.riding and city.vehicle != null:
			city.vehicle.absorb(amount, players)
			return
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
		var was_sliding: bool = p.sliding
		var dashed: bool = kit.step(p, input, delta)  # secondary, special, dodge (run/class_kit.gd)
		if p.riding:
			p.yaw = input.yaw  # seated: the vehicle moves them (actors/vehicle.gd)
			p.pitch = input.pitch
		elif not dashed:
			p.simulate(input, delta)
		kit.after_move(p, was_sliding, delta)
		Heat.step(p, city.weather(), delta)
		if run.plane.contains(p.position) and p.position.y < run.plane.position.y - 15.0:
			p.position = run.plane.spawn_point(p.get_index())  # fell off a wing
			p.velocity = Vector3.ZERO
		elif p.position.y < FALL_LIMIT:
			p.position = city.player_spawn(p.get_index())
			p.velocity = Vector3.ZERO
		if input.fire and p.is_standing() and Heat.can_fire(p) and _pistols[id].try_fire(_time, p.fire_rate_mult() * Modifiers.get_fx("fire_rate_mult")):
			Heat.on_shot(p, city.weather())
			for s: Array in (HostActions.melee(self, p, _pistols[id]) if _pistols[id].kind == "melee" else HostActions.fire(self, p, _pistols[id], _fx_rng)):
				_show_shot(s[0], s[1])
				for peer: int in _connected_ready_peers():
					_shot_fx.rpc_id(peer, s[0], s[1])
		if input.use_item:
			economy.use_item(id)
	if city.vehicle != null:
		city.vehicle.host_seats(players, _inputs)
		city.vehicle.drive(delta, players, _inputs, enemies)
	session.host_step(delta, _inputs)
	run.host_step(delta, _inputs)
	economy.step(delta, _time)
	kit.world_step(delta)
	var standing: Array = session.standing_players()
	enemies.step(delta, standing)
	projectiles.step(delta, standing + city.civilians.live())
	if city.boss.active:
		city.boss.step(delta, standing)
	if session.phase == "active":
		city.field_weather.host_step(delta, standing, enemies)
	city.ghosts.step(players)
	city.allies.step(delta)
	if _tick % SNAPSHOT_EVERY == 0:
		var snap: Dictionary = Snapshot.encode(players.get_children(), enemies.encode(), projectiles.encode(), session.encode(), city.encode())
		SnapExtras.add(self, snap, _tick)  # run, story, kit, luggage (run/snapshot_extras.gd)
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
	SnapExtras.apply(self, data)


@rpc("authority", "call_remote", "unreliable")
func _shot_fx(from: Vector3, to: Vector3) -> void:
	_show_shot(from, to)


## A player picks a class (not mid-wave). Level, items and cash stay.
@rpc("any_peer", "call_local", "reliable")
func request_class(class_id: String) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	id = id if id != 0 else 1
	var p: Node = players.get_node_or_null(str(id))
	var st: Dictionary = GameData.class_stats(class_id)
	if not multiplayer.is_server() or p == null or st.is_empty() or session.phase == "active":
		return
	p.set_class(st)
	_pistols[id] = PistolScript.new(st.get("primary", {}))


func _add_player(id: int) -> void:
	if players.has_node(str(id)):
		return
	_spawn(id, players.get_child_count())
	_pistols[id] = PistolScript.new(stats.get("primary", {}))
	economy.add_player(id)
	run.on_player_added(players.get_node(str(id)))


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
	p.position = city.player_spawn(index)
	players.add_child(p)
	return p



func _show_shot(from: Vector3, to: Vector3) -> void:
	shot_fired.emit(from, to)
	Tracer.spawn(self, from, to)
	for p: Node3D in players.get_children():
		if p.global_position.distance_to(from) < 2.5:
			p.get_node("Model/Anim").kick()  # recoil


func _connected_ready_peers() -> Array[int]:
	var out: Array[int] = []
	for id: int in multiplayer.get_peers():
		if _ready_peers.has(id):
			out.append(id)
	return out
