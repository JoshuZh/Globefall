extends CharacterBody3D
## One enemy (Grunt, Shooter or Brute), pooled. The host runs its AI with
## step(); clients are replicas fed by snapshots. Every attack has a
## visible wind-up telegraph that clients draw from the same state.

enum State { CHASE, WINDUP, RECOVER, PATROL, IDLE, ALERT, SEARCH }

const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
const Brain := preload("res://actors/enemy_brain.gd")
const Telegraph := preload("res://actors/enemy_telegraph.gd")
const Moves := preload("res://actors/enemy_moves.gd")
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
# Awareness and travel (actors/enemy_brain.gd), host only.
var home: Vector3 = Vector3.ZERO
var last_seen: Vector3 = Vector3.ZERO
var lost_t: float = 0.0
var look_t: float = 0.0
var unaware_t: float = 0.0
var idle_t: float = 0.0
var patrol_to: Vector3 = Vector3.ZERO
var hunting_civilian: bool = false
var just_alerted: bool = false
var path: PackedVector3Array = PackedVector3Array()
var path_i: int = 0
var path_goal: Vector3 = Vector3.INF
var repath_t: float = 0.0
var rng := RandomNumberGenerator.new()
var cover_t: float = 0.0  # shooters: seconds left hiding (actors/enemy_brain.gd)
var cover_at: Vector3 = Vector3.INF
var _mark: Label3D
# Attack moves (actors/enemy_moves.gd), host only.
var attack_kind: String = "hit"  # hit, lunge or combo
var lunge_cd: float = 0.0
var dash_t: float = 0.0
var dash_vel: Vector3 = Vector3.ZERO
var hit_done: bool = false
var burst_left: int = 0
var burst_t: float = 0.0
var wave_hit: Variant = null  # Dictionary of players the slam ring already hit
var combo_left: int = 0
var restart: bool = false
var leap_cd: float = 0.0
var stuck_t: float = 0.0
var side_t: float = 0.0
var sense_t: float = 0.0
var _ring: MeshInstance3D
var _capsule: CapsuleShape3D
var _shape_node: CollisionShape3D
var _base_radius: float = 0.45
var _base_height: float = 1.8


func setup(p_type: String, p_stats: Dictionary) -> void:
	type = p_type
	stats = p_stats
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = float(stats.get("radius", 0.45))
	capsule.height = {"brute": 2.3, "shooter": 2.0}.get(type, 1.8)
	_capsule = capsule
	_shape_node = shape
	_base_radius = capsule.radius
	_base_height = capsule.height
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
	_ring = Telegraph.make_ring()
	add_child(_ring)
	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.font_size = 64
	_mark.pixel_size = 0.014
	_mark.no_depth_test = true
	_mark.outline_size = 12
	_mark.modulate = Color(1.0, 0.85, 0.2)
	_mark.position.y = {"brute": 3.3, "shooter": 2.9}.get(type, 2.6)
	add_child(_mark)
	deactivate()


func activate(p_id: int, pos: Vector3, p_hp: float, p_elite: String, elite_scale: float) -> void:
	id = p_id
	name = "E%d" % id
	elite = p_elite
	max_hp = p_hp
	hp = p_hp
	state = State.IDLE
	state_t = 0.0
	velocity = Vector3.ZERO
	home = pos
	patrol_to = pos
	idle_t = 0.5
	lost_t = 0.0
	unaware_t = 0.0
	look_t = 0.0
	target = null
	hunting_civilian = false
	path = PackedVector3Array()
	path_goal = Vector3.INF
	rng.seed = p_id * 7919
	global_position = pos
	_target_pos = pos
	_scale = elite_scale
	_model.scale = Vector3.ONE * _scale
	_capsule.radius = _base_radius * _scale  # elites are bigger: so is what you can hit
	_capsule.height = _base_height * _scale
	_shape_node.position.y = _capsule.height * 0.5
	_strafe = 1.0 if id % 2 == 0 else -1.0
	collision_layer = 0 if is_replica else 4
	burn_t = 0.0
	burn_dps = 0.0
	attack_kind = "hit"
	lunge_cd = rng.randf_range(0.5, 2.0)
	dash_t = 0.0
	burst_left = 0
	wave_hit = null
	combo_left = 0
	restart = false
	stuck_t = 0.0
	side_t = 0.0
	sense_t = 0.0
	active = true
	visible = true
	set_physics_process(true)


func deactivate() -> void:
	active = false
	visible = false
	collision_layer = 0
	target = null
	_telegraph.visible = false
	if _ring != null:
		_ring.visible = false
	set_physics_process(false)


func body_radius() -> float:
	return _capsule.radius


func body_height() -> float:
	return _capsule.height


func take_damage(amount: float) -> bool:
	hp -= amount
	_flash = 0.12
	if stats.get("cover", false) and cover_t <= 0.0 and target != null and hp > 0.0:
		cover_t = float(Brain.cfg["cover_seconds"])
		cover_at = Vector3.INF
	return hp <= 0.0


func burn(dps: float, seconds: float, owner: int) -> void:
	burn_dps = maxf(burn_dps if burn_t > 0.0 else 0.0, dps)
	burn_t = seconds
	burn_owner = owner


func windup_time() -> float:
	return float(stats.get("windup", 1.0)) * (0.6 if attack_kind == "combo" else 1.0)


func windup_progress() -> float:
	return clampf(state_t / float(stats.get("windup", 1.0)), 0.0, 1.0) if state == State.WINDUP else 0.0


## Host AI tick. ctx: {standing, space, nav}. Returns true on the frame the attack lands.
func step(delta: float, others: Array, ctx: Dictionary = {}) -> bool:
	state_t += delta
	var struck: bool = false
	var move := Vector3.ZERO
	var pace: float = 1.0
	var standing: Array = ctx.get("standing", [])
	var nav: RID = ctx.get("nav", RID())
	var seen: Node3D = null
	look_t -= delta
	if look_t <= 0.0 and state != State.WINDUP and state != State.RECOVER:
		look_t = float(Brain.cfg["look_every"])
		seen = Brain.look(self, standing, ctx.get("space"))
	match state:
		State.PATROL, State.IDLE:
			unaware_t += delta
			if seen != null:
				alert(seen)
			elif unaware_t >= float(Brain.cfg["hunt_after"]) and not standing.is_empty():
				alert(Brain.nearest(self, standing))  # the wave hunts you down eventually
			elif state == State.PATROL:
				move = Brain.travel(self, patrol_to, nav, delta)
				pace = float(Brain.cfg["patrol_speed"])
				if _flat_distance(patrol_to) < 1.0 or state_t > 12.0:
					idle_t = rng.randf_range(float(Brain.cfg["idle_min"]), float(Brain.cfg["idle_max"]))
					_set_state(State.IDLE)
			elif state_t >= idle_t:
				patrol_to = Brain.patrol_point(self, nav)
				_set_state(State.PATROL)
		State.ALERT:
			if target != null:
				yaw = _yaw_to(target.global_position)
			if state_t >= float(Brain.cfg["alert_time"]):
				_set_state(State.CHASE)
		State.CHASE, State.SEARCH:
			move = Brain.hunt(self, delta, seen, standing, nav)
			var go: bool = false
			if state == State.CHASE and target != null and lost_t < 0.3 and state_t > 0.2 and cover_t <= 0.0:
				go = _in_attack_range()
				if go:
					attack_kind = "hit"
				else:
					go = Moves.try_lunge(self)
			if go:
				aim_point = target.global_position + Vector3(0, 1.0, 0)
				yaw = _yaw_to(aim_point)
				_set_state(State.WINDUP)
			elif state == State.CHASE and stats.get("attack") == "slam" and lost_t < 0.3 and target != null and _flat_distance(target.global_position) < 15.0:
				pace = float(stats.get("charge_mult", 1.0))  # Brutes charge
		State.WINDUP:
			if state_t >= windup_time():
				struck = Moves.release(self)
				_set_state(State.RECOVER)
		State.RECOVER:
			struck = Moves.recover(self, delta)
			if restart:
				restart = false
				_set_state(State.WINDUP)
			elif state_t >= float(stats.get("recover", 1.0)):
				wave_hit = null
				_set_state(State.CHASE)
	lunge_cd = maxf(0.0, lunge_cd - delta)
	move = Moves.unstick(self, move * pace + _separation(others), delta)
	var speed: float = float(stats.get("speed", 4.0))
	var flat: Vector3 = Moves.dash(self, move * speed, delta)
	velocity.x = flat.x
	velocity.z = flat.z
	velocity.y = 0.0 if is_on_floor() and velocity.y <= 0.0 else velocity.y - GRAVITY * delta
	if state in [State.CHASE, State.PATROL, State.SEARCH] and Vector2(move.x, move.z).length() > 0.1:
		yaw = lerp_angle(yaw, atan2(-move.x, -move.z), minf(1.0, delta * 10.0))
	rotation.y = yaw
	move_and_slide()
	return struck


func _set_state(s: State) -> void:
	state = s
	state_t = 0.0


## Spotted, heard or told about `p`: shout, then chase.
func alert(p: Node3D) -> void:
	if p == null or state in [State.CHASE, State.ALERT, State.WINDUP, State.RECOVER]:
		return
	target = p
	last_seen = p.global_position
	lost_t = 0.0
	just_alerted = true
	_set_state(State.ALERT)



func _yaw_to(p: Vector3) -> float:
	return atan2(-(p.x - global_position.x), -(p.z - global_position.z))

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
	if d > 3.5:
		dir = dir.rotated(Vector3.UP, _strafe * 0.4 * clampf((d - 3.5) / 6.0, 0.0, 1.0))  # fan out and surround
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
		if state == State.WINDUP or state == State.RECOVER:
			state_t += delta
	_flash = maxf(0.0, _flash - delta)
	_model.scale = Vector3.ONE * _scale * (1.08 if _flash > 0.0 else 1.0)
	_rig.set("action", windup_progress())
	Telegraph.update(_telegraph, stats, windup_progress())
	Telegraph.ring(_ring, Moves.wave_radius(stats, state_t) if state == State.RECOVER else 0.0)
	_mark.text = {State.ALERT: "!", State.SEARCH: "?"}.get(state, "")

