extends CharacterBody3D
## Gideon Rook, "The Pit King", in his giant digger (M5 boss). Host runs
## step(); clients mirror snapshots. Armour soaks most damage: the weak
## points are two exhaust vents on the back that open after each slam.
## Every attack is telegraphed: the boom rises over a red strip (slam) or
## the bucket glows while aiming (rocks).

enum State { DRIVE, SLAM_WINDUP, SLAM_RECOVER, VENTED, ROCK_WINDUP }

const Toon := preload("res://core/toon.gd")
const DEFAULT_MODEL: String = "res://assets/models/pit_king.glb"
const GRAVITY: float = 20.0
const SMOOTHING: float = 10.0
const STOP_RANGE: float = 5.0
## Vent centres in Godot space (art_src/sydney.py VENTS, x and z flipped).
## Other rulers reuse this body and list their own "weak_points" in cities.json.
const VENTS: Array[Vector3] = [Vector3(1.45, 2.55, 1.9), Vector3(-1.45, 2.55, 1.9)]

var stats: Dictionary = {}
var max_hp: float = 1.0
var hp: float = 1.0
var state: State = State.DRIVE
var state_t: float = 0.0
var yaw: float = PI
var active: bool = false
var is_replica: bool = false
var target: Node3D = null
var phase2: bool = false
var crew_called: int = 0
var fire_rocks: Callable  # (from: Vector3, targets: Array, count: int)
var damage_player: Callable  # (peer_id: int, amount: float)
var call_crew: Callable  # (crew: Dictionary)
var arena_centre: Vector3 = Vector3.ZERO  # it stays in its boss area (set by the city)
var arena_radius: float = 0.0
var vents: Array[Vector3] = []  # weak points, model space
var lend: Dictionary = {}  # a gimmick borrowed from an allied ruler (M6C)
var lend_uses: int = 0
var _lend_t: float = 0.0
var _rock_t: float = 0.0
var _model: Node3D
var _boom: Node3D
var _telegraph: MeshInstance3D
var _vent_glow: Array[MeshInstance3D] = []
var _target_pos: Vector3
var _flash: float = 0.0


func setup(p_stats: Dictionary) -> void:
	stats = p_stats
	vents.assign(VENTS)
	if stats.has("weak_points"):
		vents.clear()
		for w: Array in stats["weak_points"]:
			vents.append(Vector3(w[0], w[1], w[2]))
	collision_layer = 0
	collision_mask = 1
	var body := CollisionShape3D.new()
	var box := BoxShape3D.new()
	var bs: Array = stats.get("body_size", [4.0, 3.2, 5.4])
	box.size = Vector3(bs[0], bs[1], bs[2])
	body.shape = box
	body.position = Vector3(0, box.size.y * 0.5, 0)
	add_child(body)
	# Camera blocker (layer 8) on every peer, so the view never ends up inside the digger.
	var cam_block := StaticBody3D.new()
	cam_block.name = "CamBlock"
	cam_block.collision_layer = 8
	cam_block.collision_mask = 0
	var cb := CollisionShape3D.new()
	cb.shape = box
	cb.position = body.position
	cam_block.add_child(cb)
	add_child(cam_block)
	_model = (load(str(stats.get("model", DEFAULT_MODEL))) as PackedScene).instantiate()
	add_child(_model)
	Toon.apply(_model)
	_boom = _model.find_child("arm_R", true, false)
	for i: int in vents.size():
		var vent := StaticBody3D.new()
		vent.name = "Vent%d" % i
		vent.set_meta("boss_part", "vent")
		vent.collision_layer = 0
		vent.collision_mask = 0
		var s := CollisionShape3D.new()
		var vb := BoxShape3D.new()
		vb.size = Vector3(1.0, 0.9, 0.7)
		s.shape = vb
		vent.add_child(s)
		vents[i].z = signf(vents[i].z) * maxf(absf(vents[i].z), box.size.z * 0.5 + 0.1)  # on the surface, not buried in the body box
		vent.position = vents[i]
		add_child(vent)
		var glow := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.8, 0.6)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.9, 0.3)
		q.material = mat
		glow.mesh = q
		glow.position = vents[i] + Vector3(0, 0, signf(vents[i].z) * 0.36)
		add_child(glow)
		_vent_glow.append(glow)
	_telegraph = MeshInstance3D.new()
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tmat.albedo_color = Color(1.0, 0.15, 0.1, 0.45)
	_telegraph.material_override = tmat
	_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_telegraph)
	deactivate()


func activate(pos: Vector3, p_hp: float) -> void:
	global_position = pos
	_target_pos = pos
	max_hp = p_hp
	hp = p_hp
	state = State.DRIVE
	state_t = 0.0
	phase2 = false
	crew_called = 0
	_rock_t = 0.0
	_lend_t = 0.0
	lend = {}
	lend_uses = 0
	yaw = 0.0
	active = true
	visible = true
	_set_layers(not is_replica)
	$CamBlock.collision_layer = 8


func deactivate() -> void:
	active = false
	visible = false
	_set_layers(false)
	$CamBlock.collision_layer = 0


func _set_layers(on: bool) -> void:
	collision_layer = 4 if on else 0
	for i: int in vents.size():
		get_node("Vent%d" % i).collision_layer = 4 if on else 0


func vents_open() -> bool:
	return state == State.VENTED


## Host: a player's shot. Returns true when the boss dies.
func hit(amount: float, part: String) -> bool:
	if not active:
		return false
	var mult: float = float(stats.get("vent_mult", 3.0)) if part == "vent" and vents_open() else float(stats.get("armour_mult", 0.25))
	if part == "landmark":
		mult = 1.0  # a dropped landmark ignores armour (M6B)
	hp = maxf(0.0, hp - amount * mult)
	_flash = 0.1
	if not phase2 and hp <= max_hp * 0.5:
		phase2 = true
	var crew_at: Array = stats.get("crew_at", [])
	if crew_called < crew_at.size() and hp <= max_hp * float(crew_at[crew_called]):
		crew_called += 1
		call_crew.call(stats.get("crew", {}))
	return hp <= 0.0


## Host AI tick.
func step(delta: float, standing: Array) -> void:
	state_t += delta
	_rock_t += delta
	target = _nearest(standing)
	var move := Vector3.ZERO
	match state:
		State.DRIVE:
			if target != null:
				var to: Vector3 = target.global_position - global_position
				to.y = 0.0
				var want: float = atan2(-to.x, -to.z)
				yaw = rotate_toward(yaw, want, float(stats.get("turn_speed", 0.9)) * delta * (1.3 if phase2 else 1.0))
				var facing: bool = absf(angle_difference(yaw, want)) < 0.35
				if to.length() > STOP_RANGE:
					move = Basis(Vector3.UP, yaw) * Vector3.FORWARD
				if facing and to.length() < float(stats.get("slam_length", 7.5)) and state_t > 0.8:
					_set_state(State.SLAM_WINDUP)
				elif _rock_t >= float(stats.get("rock_every", 7.0)) and state_t > 0.8:
					_set_state(State.ROCK_WINDUP)
		State.SLAM_WINDUP:
			if state_t >= float(stats.get("slam_windup", 1.4)):
				_slam(standing)
				_set_state(State.SLAM_RECOVER)
		State.SLAM_RECOVER:
			if state_t >= float(stats.get("slam_recover", 1.0)):
				_set_state(State.VENTED)
		State.VENTED:
			if state_t >= float(stats.get("vent_open_seconds", 4.0)):
				_set_state(State.DRIVE)
		State.ROCK_WINDUP:
			if state_t >= float(stats.get("rock_windup", 1.0)):
				_rock_t = 0.0
				var count: int = int(stats.get("rocks_phase2" if phase2 else "rocks", 3))
				fire_rocks.call(global_position + Basis(Vector3.UP, yaw) * Vector3(0, 2.5, -4.0), standing, count)
				_set_state(State.DRIVE)
	var speed: float = float(stats.get("speed", 2.2)) * (1.3 if phase2 else 1.0)
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	rotation.y = yaw
	move_and_slide()
	_lend_step(delta, standing)
	var off := Vector3(global_position.x - arena_centre.x, 0, global_position.z - arena_centre.z)
	if arena_radius > 0.0 and off.length() > arena_radius:
		global_position -= off.normalized() * (off.length() - arena_radius)


## The allied ruler's gimmick at half strength, on its own counter.
func _lend_step(delta: float, standing: Array) -> void:
	if lend_uses <= 0 or lend.is_empty():
		return
	_lend_t += delta
	if _lend_t < float(lend.get("every", 20.0)):
		return
	_lend_t = 0.0
	lend_uses -= 1
	if lend.get("kind", "") == "rocks":
		fire_rocks.call(global_position + Vector3(0, 3.0, 0), standing, int(lend.get("count", 2)))
	else:
		call_crew.call(lend.get("crew", {}))


func _set_state(s: State) -> void:
	state = s
	state_t = 0.0


## Everyone inside the telegraphed strip in front of the bucket gets hit.
func _slam(standing: Array) -> void:
	var inv: Transform3D = global_transform.affine_inverse()
	var length: float = float(stats.get("slam_length", 7.5))
	var half_w: float = float(stats.get("slam_width", 3.0)) * 0.5
	for p: Node3D in standing:
		var local: Vector3 = inv * p.global_position
		if local.z < 0.5 and local.z > -length and absf(local.x) <= half_w + 0.4:
			damage_player.call(p.peer_id, float(stats.get("slam_damage", 30)))


func _nearest(standing: Array) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for p: Node3D in standing:
		var d: float = global_position.distance_squared_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func encode() -> Array:
	return [active, global_position, yaw, hp, max_hp, state, state_t, phase2]


func apply_snapshot(s: Array) -> void:
	if s.size() != 8 or not s[1] is Vector3:
		return
	if bool(s[0]) and not active:
		activate(s[1], float(s[4]))
	elif not bool(s[0]) and active:
		deactivate()
	_target_pos = s[1]
	yaw = float(s[2])
	if float(s[3]) < hp:
		_flash = 0.1
	hp = float(s[3])
	max_hp = float(s[4])
	state = int(s[5]) as State
	state_t = float(s[6])
	phase2 = bool(s[7])


func _process(delta: float) -> void:
	if not active:
		return
	if is_replica:
		var t: float = minf(1.0, delta * SMOOTHING)
		global_position = global_position.lerp(_target_pos, t)
		rotation.y = lerp_angle(rotation.y, yaw, t)
		state_t += delta
	_flash = maxf(0.0, _flash - delta)
	_model.scale = Vector3.ONE * (1.03 if _flash > 0.0 else 1.0)
	var windup: float = clampf(state_t / float(stats.get("slam_windup", 1.4)), 0.0, 1.0)
	if _boom != null:
		match state:
			State.SLAM_WINDUP:
				_boom.rotation.x = 0.7 * windup
			State.SLAM_RECOVER:
				_boom.rotation.x = -0.12
			State.ROCK_WINDUP:
				_boom.rotation.x = 0.35
			_:
				_boom.rotation.x = move_toward(_boom.rotation.x, 0.0, delta)
	for g: MeshInstance3D in _vent_glow:
		g.visible = vents_open()
		g.scale = Vector3.ONE * (1.0 + 0.15 * sin(Time.get_ticks_msec() / 80.0))
	_telegraph.visible = state == State.SLAM_WINDUP
	if _telegraph.visible:
		var box := BoxMesh.new()
		var length: float = float(stats.get("slam_length", 7.5))
		box.size = Vector3(float(stats.get("slam_width", 3.0)), 0.05, length * (0.3 + 0.7 * windup))
		_telegraph.mesh = box
		_telegraph.position = Vector3(0, 0.06, -box.size.z * 0.5 - 0.5)
