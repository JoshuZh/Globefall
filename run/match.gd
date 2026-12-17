extends Node3D
## One arena session. The host simulates every player from their inputs and
## sends snapshots; clients send inputs and draw what the host says.

signal shot_fired(from: Vector3, to: Vector3)

const PlayerScript := preload("res://actors/player.gd")
const PistolScript := preload("res://combat/pistol.gd")
const Aim := preload("res://combat/aim.gd")
const Snapshot := preload("res://run/snapshot.gd")
const GameData := preload("res://core/game_data.gd")
const InputSetup := preload("res://core/input_setup.gd")
const Toon := preload("res://core/toon.gd")
const INPUT_TIMEOUT: float = 0.5
const SHOT_MASK: int = 1 | 4
const TRACER_TIME: float = 0.06
const FALL_LIMIT: float = -20.0
const SPAWNS: Array[Vector3] = [Vector3(-2, 0, 4), Vector3(2, 0, 4), Vector3(-4, 0, 6), Vector3(4, 0, 6)]

var input_override: PlayerInput = null  # tests set this instead of devices
var bot: bool = false  # debug: walk around and shoot the dummy
var stats: Dictionary = {}
var _inputs: Dictionary = {}  # peer id -> PlayerInput
var _input_time: Dictionary = {}  # peer id -> time of last input
var _pistols: Dictionary = {}  # peer id -> pistol
var _ready_peers: Dictionary = {}  # peers whose arena exists (they sent input)
var _time: float = 0.0
var _next_log: float = 1.0

@onready var players: Node3D = $Players
@onready var dummy: Node = $Dummy
@onready var camera: Camera3D = $Camera


func _ready() -> void:
	InputSetup.ensure_actions()
	Toon.apply(self)
	stats = GameData.class_stats("courier")
	camera.local_id = multiplayer.get_unique_id()
	camera.players = players
	if multiplayer.is_server():
		multiplayer.peer_connected.connect(_add_player)
		multiplayer.peer_disconnected.connect(_remove_player)
		_add_player(1)
		for id: int in multiplayer.get_peers():
			_add_player(id)


func _physics_process(delta: float) -> void:
	_time += delta
	var local: PlayerInput = _local_input()
	if multiplayer.is_server():
		_inputs[1] = local
		_input_time[1] = _time
		_step_host(delta)
	else:
		_submit_input.rpc_id(1, local.to_array())
	if bot and _time >= _next_log:
		_next_log += 1.0
		_log_sync()


func _local_input() -> PlayerInput:
	if bot:
		return _bot_input()
	if input_override != null:
		return input_override
	return camera.read_input()


func _step_host(delta: float) -> void:
	for p: Node in players.get_children():
		var id: int = p.get("peer_id")
		var input: PlayerInput = _inputs.get(id)
		if input == null or _time - float(_input_time.get(id, 0.0)) > INPUT_TIMEOUT:
			input = PlayerInput.new()
			input.yaw = p.get("yaw")
			input.pitch = p.get("pitch")
		p.simulate(input, delta)
		if p.position.y < FALL_LIMIT:
			p.position = SPAWNS[p.get_index() % SPAWNS.size()]
			p.set("velocity", Vector3.ZERO)
		if input.fire and _pistols[id].try_fire(_time):
			_fire(p)
	var snap: Array = Snapshot.encode(players.get_children(), dummy.hp, dummy.knockdowns)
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
	_ready_peers[id] = true


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(data: Variant) -> void:
	var s: Dictionary = Snapshot.decode(data)
	if s.is_empty():
		return
	dummy.set_remote(s["dummy_hp"], s["knockdowns"])
	var seen: Dictionary = {}
	var index: int = 0
	for e: Dictionary in s["players"]:
		seen[e["id"]] = true
		var p: Node = players.get_node_or_null(str(e["id"]))
		if p == null:
			p = _spawn(e["id"], index)
			p.set("is_replica", true)
			p.set("collision_layer", 0)
		p.apply_remote(e["pos"], e["yaw"], e["pitch"], e["hp"])
		index += 1
	for p: Node in players.get_children():
		if not seen.has(p.get("peer_id")):
			p.queue_free()


@rpc("authority", "call_remote", "unreliable")
func _shot_fx(from: Vector3, to: Vector3) -> void:
	_show_shot(from, to)


func _add_player(id: int) -> void:
	if players.has_node(str(id)):
		return
	_spawn(id, players.get_child_count())
	_pistols[id] = PistolScript.new(stats.get("primary", {}))


func _remove_player(id: int) -> void:
	var p: Node = players.get_node_or_null(str(id))
	if p != null:
		p.queue_free()
	for d: Dictionary in [_inputs, _input_time, _pistols, _ready_peers]:
		d.erase(id)


func _spawn(id: int, index: int) -> Node:
	var p: CharacterBody3D = PlayerScript.new()
	p.setup(id, stats, index)
	p.position = SPAWNS[index % SPAWNS.size()]
	players.add_child(p)
	return p


func _fire(p: Node3D) -> void:
	var pistol: RefCounted = _pistols[p.get("peer_id")]
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var exclude: Array[RID] = [p.get_rid()]
	# Ray 1: from the shooter's camera through the crosshair.
	var cam: Transform3D = Aim.camera_transform(p.global_position, p.get("yaw"), p.get("pitch"))
	var far: Vector3 = cam.origin - cam.basis.z * pistol.weapon_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, far, SHOT_MASK, exclude))
	var aim_point: Vector3 = hit["position"] if not hit.is_empty() else far
	# Ray 2: from the gun to that point, so cover blocks shots.
	var muzzle: Vector3 = p.global_position + Aim.EYE
	var past: Vector3 = aim_point + (aim_point - muzzle).normalized() * 0.1
	var hit2: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, past, SHOT_MASK, exclude))
	var end: Vector3 = hit2["position"] if not hit2.is_empty() else aim_point
	if not hit2.is_empty() and hit2["collider"] == dummy:
		dummy.take_damage(pistol.damage)
	_show_shot(muzzle, end)
	for id: int in _connected_ready_peers():
		_shot_fx.rpc_id(id, muzzle, end)


func _show_shot(from: Vector3, to: Vector3) -> void:
	shot_fired.emit(from, to)
	var length: float = from.distance_to(to)
	if length < 0.05:
		return
	var tracer := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, length)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.9, 0.4)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = mat
	tracer.mesh = box
	add_child(tracer)
	var up: Vector3 = Vector3.FORWARD if absf((to - from).normalized().y) > 0.99 else Vector3.UP
	tracer.look_at_from_position((from + to) * 0.5, to, up)
	get_tree().create_timer(TRACER_TIME).timeout.connect(tracer.queue_free)


func _connected_ready_peers() -> Array[int]:
	var out: Array[int] = []
	for id: int in multiplayer.get_peers():
		if _ready_peers.has(id):
			out.append(id)
	return out


func _bot_input() -> PlayerInput:
	var input := PlayerInput.new()
	input.move = Vector2(sin(_time * 1.3), cos(_time * 0.9)) * 0.8
	var me: Node3D = players.get_node_or_null(str(multiplayer.get_unique_id()))
	if me != null:
		input.yaw = Aim.yaw_to(me.global_position, dummy.global_position)
	input.fire = true
	camera.yaw = input.yaw
	input.pitch = camera.pitch
	return input


func _log_sync() -> void:
	var parts: PackedStringArray = []
	for p: Node3D in players.get_children():
		parts.append("%d=(%.2f, %.2f, %.2f)" % [p.get("peer_id"), p.position.x, p.position.y, p.position.z])
	print("SYNC t=%.0f %s dummy=%d/%d cam_pitch=%.2f %s" % [_time, "host" if multiplayer.is_server() else "client", ceili(dummy.hp), dummy.knockdowns, camera.pitch, " ".join(parts)])
