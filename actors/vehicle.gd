extends CharacterBody3D
## A city vehicle (M6D, docs/cities.md 7C): a driver and passengers who
## can shoot. Press E next to it to get in (the first free seat; seat 0
## drives) and E again to get out. The driver steers with WASD, sprint
## boosts. Ramming an enemy at speed hurts it. Damage to riders goes to the
## vehicle; at 0 HP it breaks, everyone is thrown out, and it comes back
## at its spot at the start of the next wave. Host simulates; clients
## draw snapshots.

const Toon := preload("res://core/toon.gd")
const GRAVITY: float = 20.0
const SMOOTH: float = 12.0

var stats: Dictionary = {}
var home: Transform3D
var hp: float = 1.0
var broken: bool = false
var seats: Array = []  # peer id per seat, 0 = empty
var speed: float = 0.0
var yaw: float = 0.0
var is_replica: bool = false
var _target: Transform3D
var _rammed: Dictionary = {}  # enemy id -> cooldown
var _was_e: Dictionary = {}  # peer -> interact last tick (E is an edge)
var _model: Node3D


func setup(p_stats: Dictionary, at: Vector3, rot_deg: float) -> void:
	stats = p_stats
	collision_layer = 1
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var b: Array = stats.get("body", [2, 1.4, 4.6])
	box.size = Vector3(b[0], b[1], b[2])
	shape.shape = box
	shape.position.y = box.size.y * 0.5 + 0.2
	add_child(shape)
	_model = (load("res://assets/models/%s.glb" % stats.get("model", "ute")) as PackedScene).instantiate()
	add_child(_model)
	Toon.apply(_model)
	var label := Label3D.new()
	label.text = "%s\n[E] get in / out" % str(stats.get("name", "Vehicle")).to_upper()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 20
	label.outline_size = 8
	label.position.y = 3.0
	add_child(label)
	seats.resize((stats.get("seats", [[0, 1, 0]]) as Array).size())
	seats.fill(0)
	home = Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg)), at)
	restore()


## Back at its spot, whole (start of a wave, after breaking).
func restore() -> void:
	global_transform = home
	yaw = home.basis.get_euler().y
	_target = home
	hp = float(stats.get("hp", 300))
	broken = false
	speed = 0.0
	visible = true
	collision_layer = 1


func seat_of(peer: int) -> int:
	return seats.find(peer)


func seat_pos(i: int) -> Vector3:
	var s: Array = stats["seats"][i]
	return global_transform * Vector3(s[0], s[1], s[2])


## Host: E pressed (edge) by players near it, or by riders to get out.
func host_seats(players: Node3D, inputs: Dictionary) -> void:
	for p: Node3D in players.get_children():
		var input: PlayerInput = inputs.get(p.peer_id)
		var e: bool = input != null and input.interact
		var pressed: bool = e and not _was_e.get(p.peer_id, true)
		_was_e[p.peer_id] = e
		if not pressed:
			continue
		var i: int = seat_of(p.peer_id)
		if i >= 0:
			_get_out(p, i)
		elif not broken and p.is_standing() and p.global_position.distance_to(global_position) <= float(stats.get("enter_range", 3.2)) + 2.0:
			var free: int = seats.find(0)
			if free >= 0:
				seats[free] = p.peer_id
				p.riding = true
	for i: int in seats.size():
		if seats[i] != 0 and players.get_node_or_null(str(seats[i])) == null:
			seats[i] = 0


func _get_out(p: Node3D, i: int) -> void:
	seats[i] = 0
	p.riding = false
	p.global_position = global_transform * Vector3(2.4 * (1 if i % 2 else -1), 0.3, 0)
	p.velocity = Vector3.ZERO


func eject_all(players: Node3D) -> void:
	for i: int in seats.size():
		var p: Node3D = players.get_node_or_null(str(seats[i])) if seats[i] != 0 else null
		if p != null:
			_get_out(p, i)
		seats[i] = 0


## Host tick: drive from seat 0's input, carry riders, ram enemies.
func drive(delta: float, players: Node3D, inputs: Dictionary, enemies: Node) -> void:
	if broken:
		return
	var input: PlayerInput = inputs.get(seats[0]) if seats[0] != 0 else null
	var throttle: float = input.move.y if input != null else 0.0
	var steer: float = input.move.x if input != null else 0.0
	var top: float = float(stats.get("speed", 15.0)) * (float(stats.get("boost_mult", 1.3)) if input != null and input.sprint else 1.0)
	var want: float = throttle * (top if throttle > 0.0 else float(stats.get("reverse", 6.0)))
	var rate: float = float(stats.get("accel", 12.0)) if absf(want) > absf(speed) else float(stats.get("brake", 20.0))
	speed = move_toward(speed, want, rate * delta)
	yaw -= steer * float(stats.get("turn", 1.9)) * delta * clampf(speed / 6.0, -1.0, 1.0)
	rotation.y = yaw
	var fwd: Vector3 = Basis(Vector3.UP, yaw) * Vector3.FORWARD
	velocity.x = fwd.x * speed
	velocity.z = fwd.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	if get_slide_collision_count() > 0 and absf(speed) > 3.0 and get_real_velocity().length() < absf(speed) * 0.3:
		speed *= 0.3  # hit a wall
	for i: int in seats.size():
		var p: Node3D = players.get_node_or_null(str(seats[i])) if seats[i] != 0 else null
		if p != null:
			p.global_position = seat_pos(i)
			p.velocity = Vector3.ZERO
			p.yaw = inputs[seats[i]].yaw if inputs.has(seats[i]) else p.yaw
	_ram(delta, enemies)


func _ram(delta: float, enemies: Node) -> void:
	for k: int in _rammed.keys():
		_rammed[k] -= delta
		if _rammed[k] <= 0.0:
			_rammed.erase(k)
	if absf(speed) < float(stats.get("ram_speed", 7.0)) or enemies == null:
		return
	var front: Vector3 = global_transform * Vector3(0, 0.8, -2.0 * signf(speed))
	for e: Node3D in enemies.live_enemies():
		if not _rammed.has(e.id) and e.global_position.distance_to(front) <= float(stats.get("ram_range", 2.6)):
			_rammed[e.id] = 1.0
			enemies.hit(e, float(stats.get("ram_damage", 45)), seats[0])


## Host: a rider was hit; the vehicle takes it. Returns true if it broke.
func absorb(amount: float, players: Node3D) -> bool:
	if broken:
		return false
	hp -= amount
	if hp > 0.0:
		return false
	hp = 0.0
	broken = true
	speed = 0.0
	eject_all(players)
	visible = false
	collision_layer = 0
	return true


func encode() -> Array:
	return [global_position, yaw, hp, broken, seats]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 5 or not s[0] is Vector3:
		return
	_target = Transform3D(Basis(Vector3.UP, float(s[1])), s[0])
	yaw = float(s[1])
	hp = float(s[2])
	broken = bool(s[3])
	seats = s[4]
	visible = not broken


func _process(delta: float) -> void:
	if is_replica:
		var t: float = minf(1.0, delta * SMOOTH)
		global_position = global_position.lerp(_target.origin, t)
		rotation.y = lerp_angle(rotation.y, yaw, t)
