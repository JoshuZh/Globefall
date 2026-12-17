extends CharacterBody3D
## One enemy (Grunt, Shooter or Brute), pooled. The host runs its AI with
## step(); clients are replicas fed by snapshots. Every attack has a
## visible wind-up telegraph that clients draw from the same state.

enum State { CHASE, WINDUP, RECOVER }

const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
const GRAVITY: float = 20.0
const SEPARATION: float = 1.4
const SMOOTHING: float = 12.0
const TELEGRAPH_COLOR: Color = Color(1.0, 0.18, 0.12, 0.45)

var id: int = 0
var type: String = ""
var stats: Dictionary = {}
var elite: String = ""
var max_hp: float = 1.0
var hp: float = 1.0
var state: State = State.CHASE
var state_t: float = 0.0
var target: Node3D = null
var aim_point: Vector3 = Vector3.ZERO
var yaw: float = 0.0
var is_replica: bool = false
var active: bool = false
var _model: Node3D
var _rig: Node
var _telegraph: MeshInstance3D
var _target_pos: Vector3
var _flash: float = 0.0
var _scale: float = 1.0
var _strafe: float = 1.0
var burn_dps: float = 0.0
var burn_t: float = 0.0
var burn_owner: int = 0


func setup(p_type: String, p_stats: Dictionary) -> void:
	type = p_type
	stats = p_stats
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(stats.get("radius", 0.45))
	capsule.height = {"brute": 2.3, "shooter": 2.0}.get(type, 1.8)
	shape.shape = capsule
	shape.position.y = capsule.height * 0.5
	add_child(shape)
	_model = (load("res://assets/models/%s.glb" % stats.get("model", type)) as PackedScene).instantiate()
	add_child(_model)
	Toon.apply(_model)
	_rig = RigAnim.new()
	_rig.set("run_speed", float(stats.get("speed", 4.0)))
	_model.add_child(_rig)
	_telegraph = MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = TELEGRAPH_COLOR
	mat.no_depth_test = false
	_telegraph.material_override = mat
	_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_telegraph)
	deactivate()


func activate(p_id: int, pos: Vector3, p_hp: float, p_elite: String, elite_scale: float) -> void:
	id = p_id
	name = "E%d" % id
	elite = p_elite
	max_hp = p_hp
	hp = p_hp
	state = State.CHASE
	state_t = 0.0
	velocity = Vector3.ZERO
	global_position = pos
	_target_pos = pos
	_scale = elite_scale
	_model.scale = Vector3.ONE * _scale
	_strafe = 1.0 if id % 2 == 0 else -1.0
	collision_layer = 0 if is_replica else 4
	burn_t = 0.0
	burn_dps = 0.0
	active = true
	visible = true
	set_physics_process(true)


func deactivate() -> void:
	active = false
	visible = false
	collision_layer = 0
	target = null
	_telegraph.visible = false
	set_physics_process(false)


func take_damage(amount: float) -> bool:
	hp -= amount
	_flash = 0.12
	return hp <= 0.0


func burn(dps: float, seconds: float, owner: int) -> void:
	burn_dps = maxf(burn_dps if burn_t > 0.0 else 0.0, dps)
	burn_t = seconds
	burn_owner = owner


func windup_progress() -> float:
	return clampf(state_t / float(stats.get("windup", 1.0)), 0.0, 1.0) if state == State.WINDUP else 0.0


## Host AI tick. Returns true on the frame the attack lands.
func step(delta: float, others: Array) -> bool:
	state_t += delta
	var struck: bool = false
	var move := Vector3.ZERO
	match state:
		State.CHASE:
			move = _chase_move()
			if target != null and state_t > 0.2 and _in_attack_range():
				aim_point = target.global_position + Vector3(0, 1.0, 0)
				yaw = atan2(-(aim_point.x - global_position.x), -(aim_point.z - global_position.z))
				_set_state(State.WINDUP)
		State.WINDUP:
			if state_t >= float(stats.get("windup", 1.0)):
				struck = true
				_set_state(State.RECOVER)
		State.RECOVER:
			if state_t >= float(stats.get("recover", 1.0)):
				_set_state(State.CHASE)
	move += _separation(others)
	var speed: float = float(stats.get("speed", 4.0))
	velocity.x = move.x * speed
	velocity.z = move.z * speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	if state == State.CHASE and Vector2(move.x, move.z).length() > 0.1:
		yaw = lerp_angle(yaw, atan2(-move.x, -move.z), minf(1.0, delta * 10.0))
	rotation.y = yaw
	move_and_slide()
	return struck


func _set_state(s: State) -> void:
	state = s
	state_t = 0.0


func _in_attack_range() -> bool:
	var d: float = _flat_distance(target.global_position)
	if stats.get("attack") == "ranged":
		return d <= float(stats.get("range", 12.0)) and d >= float(stats.get("min_range", 0.0)) * 0.7
	return d <= float(stats.get("range", 2.0))


func _chase_move() -> Vector3:
	if target == null:
		return Vector3.ZERO
	var to: Vector3 = target.global_position - global_position
	to.y = 0.0
	var d: float = to.length()
	if d < 0.01:
		return Vector3.ZERO
	var dir: Vector3 = to / d
	if stats.get("attack") == "ranged":
		if d > float(stats.get("range", 12.0)):
			return dir
		if d < float(stats.get("min_range", 6.0)):
			return -dir
		return dir.cross(Vector3.UP) * _strafe * 0.6
	return dir if d > float(stats.get("range", 2.0)) * 0.8 else Vector3.ZERO


func _separation(others: Array) -> Vector3:
	var push := Vector3.ZERO
	for o: Node3D in others:
		if o == self:
			continue
		var away: Vector3 = global_position - o.global_position
		away.y = 0.0
		var d: float = away.length()
		if d > 0.001 and d < SEPARATION:
			push += away / d * (SEPARATION - d) / SEPARATION
	return push


func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Client: latest host state.
func apply_remote(pos: Vector3, p_yaw: float, p_hp: float, p_state: int, p_state_t: float) -> void:
	_target_pos = pos
	yaw = p_yaw
	if p_hp < hp:
		_flash = 0.12
	hp = p_hp
	state = p_state as State
	state_t = p_state_t


func _process(delta: float) -> void:
	if not active:
		return
	if is_replica:
		var t: float = minf(1.0, delta * SMOOTHING)
		global_position = global_position.lerp(_target_pos, t)
		rotation.y = lerp_angle(rotation.y, yaw, t)
		if state == State.WINDUP:
			state_t += delta
	_flash = maxf(0.0, _flash - delta)
	_model.scale = Vector3.ONE * _scale * (1.08 if _flash > 0.0 else 1.0)
	_rig.set("action", windup_progress())
	_update_telegraph()


func _update_telegraph() -> void:
	var p: float = windup_progress()
	_telegraph.visible = p > 0.0
	if p <= 0.0:
		return
	var reach: float = float(stats.get("reach", stats.get("range", 2.0)))
	match str(stats.get("attack")):
		"slam":
			_telegraph.mesh = _disc(reach * (0.35 + 0.65 * p))
			_telegraph.position = Vector3(0, 0.05, 0)
		"melee":
			_telegraph.mesh = _disc(reach * 0.55)
			_telegraph.position = Vector3(0, 0.05, -reach * 0.5)
		"ranged":
			var box := BoxMesh.new()
			var length: float = float(stats.get("range", 12.0))
			box.size = Vector3(0.06 + 0.08 * p, 0.06, length)
			_telegraph.mesh = box
			_telegraph.position = Vector3(0, 1.3, -length * 0.5)


static var _discs: Dictionary = {}


static func _disc(radius: float) -> Mesh:
	var key: int = int(radius * 20.0)
	if not _discs.has(key):
		var c := CylinderMesh.new()
		c.top_radius = key / 20.0
		c.bottom_radius = key / 20.0
		c.height = 0.04
		c.radial_segments = 16
		_discs[key] = c
	return _discs[key]
