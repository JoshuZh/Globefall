extends CharacterBody3D
## A Courier. On the host it simulates from PlayerInput and owns HP, downed /
## dead state and level; clients are replicas fed by snapshots.
## Model: assets/models/courier.glb.

const GRAVITY: float = 20.0
const SMOOTHING: float = 15.0
const COURIER_MODEL := preload("res://assets/models/courier.glb")
const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
const Progression := preload("res://run/progression.gd")
const COLORS: Array[Color] = [Color(0.95, 0.55, 0.15), Color(0.2, 0.6, 0.95), Color(0.4, 0.85, 0.35), Color(0.85, 0.35, 0.8)]

var peer_id: int = 1
var base_hp: float = 100.0
var max_hp: float = 100.0
var hp: float = 100.0
var speed: float = 7.0
var sprint_multiplier: float = 1.4
var jump_velocity: float = 7.5
var yaw: float = 0.0
var pitch: float = 0.0
var is_replica: bool = false
## Down: waiting for a teammate (bleed timer runs). Dead: bled out, back next wave.
var downed: bool = false
var dead: bool = false
var revive: float = 0.0  # seconds of revive progress
var bleed: float = 0.0  # seconds spent downed
var level: int = 1
var xp: float = 0.0
var xp_next: float = 50.0
var progression: RefCounted = null  # host only
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _model: Node3D
var _tag: Label3D
var _tag_text: String = ""


func setup(id: int, stats: Dictionary, color_index: int, level_rules: Dictionary = {}) -> void:
	peer_id = id
	name = str(id)
	base_hp = float(stats.get("max_hp", base_hp))
	max_hp = base_hp
	hp = max_hp
	speed = float(stats.get("speed", speed))
	sprint_multiplier = float(stats.get("sprint_multiplier", sprint_multiplier))
	jump_velocity = float(stats.get("jump_velocity", jump_velocity))
	progression = Progression.new(level_rules)
	xp_next = progression.xp_to_next()
	collision_layer = 2
	collision_mask = 1 | 4
	_build_model(COLORS[color_index % COLORS.size()])


func is_standing() -> bool:
	return not downed and not dead


func damage_mult() -> float:
	return progression.damage_mult() if progression != null else 1.0


## Host only: advance one physics tick.
func simulate(input: PlayerInput, delta: float) -> void:
	pitch = input.pitch
	var can_act: bool = is_standing()
	if can_act:
		yaw = input.yaw
	rotation.y = yaw
	var dir: Vector3 = Basis(Vector3.UP, yaw) * Vector3(input.move.x, 0.0, -input.move.y) if can_act else Vector3.ZERO
	var move_speed: float = speed * (sprint_multiplier if input.sprint else 1.0)
	velocity.x = dir.x * move_speed
	velocity.z = dir.z * move_speed
	if is_on_floor():
		if input.jump and can_act:
			velocity.y = jump_velocity
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()


## Host: returns true if this hit put the player down.
func take_damage(amount: float) -> bool:
	if not is_standing():
		return false
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0:
		downed = true
		revive = 0.0
		bleed = 0.0
		return true
	return false


func revive_up(hp_fraction: float) -> void:
	downed = false
	dead = false
	revive = 0.0
	bleed = 0.0
	hp = max_hp * hp_fraction


func bleed_out() -> void:
	downed = false
	dead = true
	revive = 0.0


## Host: XP from a kill. Returns levels gained (HP grows with level).
func add_xp(amount: float) -> int:
	var gained: int = progression.add_xp(amount)
	if gained > 0:
		var old_max: float = max_hp
		max_hp = base_hp * progression.hp_mult()
		if is_standing():
			hp += max_hp - old_max
	level = progression.level
	xp = progression.xp
	xp_next = progression.xp_to_next()
	return gained


func reset_progress(level_rules: Dictionary) -> void:
	progression = Progression.new(level_rules)
	level = 1
	xp = 0.0
	xp_next = progression.xp_to_next()
	max_hp = base_hp


## Client only: take the host's latest state.
func apply_remote(s: Dictionary) -> void:
	_target_pos = s["pos"]
	yaw = s["yaw"]
	pitch = s["pitch"]
	hp = s["hp"]
	max_hp = s["max_hp"]
	downed = s["downed"]
	dead = s["dead"]
	revive = s["revive"]
	bleed = s["bleed"]
	level = s["level"]
	xp = s["xp"]
	xp_next = s["xp_next"]
	if not _has_target:
		position = _target_pos
		_has_target = true


func _process(delta: float) -> void:
	if is_replica:
		var t: float = minf(1.0, delta * SMOOTHING)
		position = position.lerp(_target_pos, t)
		rotation.y = lerp_angle(rotation.y, yaw, t)
	visible = not dead
	_model.rotation.x = -1.35 if downed else 0.0
	_model.position.y = 0.35 if downed else 0.0
	var text: String = _tag.get_meta("name")
	if downed:
		text += "\nDOWNED" if revive <= 0.0 else "\nREVIVING %d%%" % int(revive / 4.0 * 100.0)
	if text != _tag_text:
		_tag_text = text
		_tag.text = text


func _build_model(color: Color) -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_model = COURIER_MODEL.instantiate()
	_model.name = "Model"
	add_child(_model)
	Toon.apply(_model)
	var anim: Node = RigAnim.new()
	anim.set("run_speed", speed)
	_model.add_child(anim)
	_tag = Label3D.new()
	_tag.set_meta("name", "P%d" % (COLORS.find(color) + 1))
	_tag.text = _tag.get_meta("name")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = 2.5
	_tag.modulate = color
	_tag.outline_modulate = Color(0.08, 0.06, 0.12)
	add_child(_tag)
