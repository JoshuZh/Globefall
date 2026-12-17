extends CharacterBody3D
## A Courier. On the host it simulates from PlayerInput and owns HP, downed /
## dead state and level; clients are replicas fed by snapshots.
## Model: assets/models/courier.glb.

const SMOOTHING: float = 15.0
const COURIER_MODEL := preload("res://assets/models/courier.glb")
const BLADE_MODEL := preload("res://assets/models/blade.glb")
const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
const Progression := preload("res://run/progression.gd")
const Aim := preload("res://combat/aim.gd")
const Moves := preload("res://actors/player_moves.gd")
const GameData := preload("res://core/game_data.gd")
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
var base_speed: float = 7.0
var items: Dictionary = {"max_hp_mult": 1.0}  # summed item effects (run/inventory.gd)
var cash: int = 0
var outrage: float = 0.0  # seconds of Public Outrage left (-15% damage)
var cheat_used: int = 0
var heat: float = 0.0  # weather: gun heat 0..100 (combat/heat.gd)
var jam: float = 0.0  # seconds left jammed
var since_shot: float = 0.0
var posing: bool = false  # liberation and photocard pose
var crouching: bool = false  # synced; actors/player_moves.gd
var riding: bool = false  # synced; in a vehicle seat (actors/vehicle.gd)
var sliding: bool = false
var slide_t: float = 0.0
var slide_cd: float = 0.0
var slide_dir: Vector3 = Vector3.FORWARD
var aiming: bool = false  # fired in the last 0.6 s: gun arm up
var speed_mult: float = 1.0  # class specials (run/class_kit.gd)
var damage_buff: float = 1.0  # class specials (Rage)
var iframes: float = 0.0  # seconds of dodge invulnerability left (host)
var _stats: Dictionary = {}
var _shape: CollisionShape3D
var _jumps_left: int = 0
var air_t: float = 0.0  # seconds since last on the floor (coyote time)
var jump_buf: float = 0.0  # seconds left on a buffered jump press
var jump_cut: bool = false  # released jump early: the rise was cut once
var land_t: float = 0.0  # 0..1 how hard the last landing was (host)
var _jump_held: bool = false
var _target_pos: Vector3 = Vector3.ZERO
var _has_target: bool = false
var _model: Node3D
var _tag: Label3D
var _tag_text: String = ""
var _blades: Array[Node3D] = []


func setup(id: int, stats: Dictionary, color_index: int, level_rules: Dictionary = {}) -> void:
	peer_id = id
	_stats = stats
	name = str(id)
	base_hp = float(stats.get("max_hp", base_hp))
	max_hp = base_hp
	hp = max_hp
	speed = float(stats.get("speed", speed))
	base_speed = speed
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
	var m: float = progression.damage_mult() if progression != null else 1.0
	var hurt: float = 1.0 + float(_stats.get("hurt_damage", 0.0)) * (1.0 - hp / maxf(max_hp, 1.0))  # Boxer passive
	return m * (1.0 + float(items.get("damage_pct", 0.0))) * (0.85 if outrage > 0.0 else 1.0) * hurt * damage_buff


func fire_rate_mult() -> float:
	return 1.0 + float(items.get("fire_rate_pct", 0.0))


func has_aggro() -> bool:
	return float(items.get("aggro", 0.0)) > 0.0


## Host: item effects changed (or level). Keeps the same HP fraction.
func apply_items(totals: Dictionary) -> void:
	items = totals
	_recalc_max_hp()
	speed = base_speed * (1.0 + float(items.get("speed_pct", 0.0))) * speed_mult


func _recalc_max_hp() -> void:
	var lvl: float = progression.hp_mult() if progression != null else 1.0
	var new_max: float = maxf(1.0, (base_hp * lvl + float(items.get("max_hp", 0.0))) * float(items.get("max_hp_mult", 1.0)))
	if is_standing():
		hp = clampf(hp + (new_max - max_hp), 1.0, new_max) if new_max > max_hp else minf(hp, new_max)
	max_hp = new_max


## Host only: advance one physics tick. Momentum movement (see
## actors/player_moves.gd): you accelerate and keep speed in the air, so
## sprint, slide and dodge speed carry through jumps.
func simulate(input: PlayerInput, delta: float) -> void:
	pitch = input.pitch
	var can_act: bool = is_standing()
	if can_act:
		yaw = input.yaw
	rotation.y = yaw
	var dir: Vector3 = Basis(Vector3.UP, yaw) * Vector3(input.move.x, 0.0, -input.move.y) if can_act else Vector3.ZERO
	var wish: Vector3 = Moves.step(self, input, dir, delta, _stats) if can_act else Vector3.ZERO
	var flat: Vector3 = Moves.accelerate(self, Vector3(velocity.x, 0.0, velocity.z), wish, delta)
	velocity.x = flat.x
	velocity.z = flat.z
	aiming = since_shot < 0.6
	var pressed: bool = input.jump and not _jump_held
	_jump_held = input.jump
	Moves.vertical(self, input, pressed and can_act, can_act, delta)
	var was_air: bool = not is_on_floor()
	var fall: float = velocity.y
	move_and_slide()
	if was_air and is_on_floor():
		land_t = clampf(-fall / 14.0, 0.0, 1.0)  # camera dip and squash (clients read it from y speed)
	outrage = maxf(0.0, outrage - delta)
	if can_act and hp < max_hp:
		hp = minf(max_hp, hp + float(items.get("regen", 0.0)) * delta)


## Host: returns true if this hit put the player down.
func take_damage(amount: float) -> bool:
	if not is_standing() or iframes > 0.0:
		return false
	hp = maxf(0.0, hp - amount)
	if hp <= 0.0 and cheat_used < int(items.get("cheat_death", 0.0)):
		cheat_used += 1  # Second Sunrise
		hp = max_hp * 0.3
		return false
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
		_recalc_max_hp()
	level = progression.level
	xp = progression.xp
	xp_next = progression.xp_to_next()
	return gained


func reset_progress(level_rules: Dictionary) -> void:
	progression = Progression.new(level_rules)
	level = 1
	xp = 0.0
	xp_next = progression.xp_to_next()
	cheat_used = 0
	outrage = 0.0
	_recalc_max_hp()


## Client only: take the host's latest state.
func apply_remote(s: Dictionary) -> void:
	if str(s.get("cls", "courier")) != str(_stats.get("id", "courier")):
		set_class(GameData.class_stats(str(s["cls"])))  # a remote player changed class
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
	cash = s["cash"]
	outrage = s["outrage"]
	heat = s["heat"]
	jam = s["jam"]
	posing = s["posing"]
	crouching = s.get("crouching", false)
	riding = s.get("riding", false)
	sliding = s.get("sliding", false)
	aiming = s.get("aiming", false)
	if not _has_target:
		position = _target_pos
		_has_target = true


func _process(delta: float) -> void:
	if is_replica:
		var t: float = minf(1.0, delta * SMOOTHING)
		position = position.lerp(_target_pos, t)
		rotation.y = lerp_angle(rotation.y, yaw, t)
	visible = not dead
	_update_blades()
	Moves.fit_hitbox(_shape, crouching or sliding)
	var anim: Node = _model.get_node("Anim")
	anim.set("crouch", 1.0 if crouching or riding else 0.0)
	anim.set("slide", 1.0 if sliding else 0.0)
	anim.set("aim", 1.0 if aiming else 0.0)
	anim.set("pitch", pitch)
	_model.get_node("Anim").set("action", 0.6 + 0.4 * sin(Time.get_ticks_msec() / 150.0) if posing else 0.0)
	_model.rotation.x = -1.35 if downed else 0.0
	_model.position.y = 0.35 if downed else (-0.5 if riding else 0.0)  # seated: legs go below the seat
	var text: String = _tag.get_meta("name")
	if downed:
		text += "\nDOWNED" if revive <= 0.0 else "\nREVIVING %d%%" % int(revive / 4.0 * 100.0)
	if text != _tag_text:
		_tag_text = text
		_tag.text = text


## Orbiting Blade item: purely visual here, the host deals the damage.
func _update_blades() -> void:
	var want: int = int(items.get("orbit", 0.0)) if is_standing() else 0
	while _blades.size() < want:
		var b: Node3D = BLADE_MODEL.instantiate()
		Toon.apply(b)
		add_child(b)
		_blades.append(b)
	while _blades.size() > want:
		_blades.pop_back().queue_free()
	var t: float = Time.get_ticks_msec() / 1000.0
	for k: int in _blades.size():
		var a: float = t * 3.0 + TAU * k / _blades.size()
		_blades[k].global_position = global_position + Vector3(cos(a) * 1.8, 1.0, sin(a) * 1.8)
		_blades[k].rotation = Vector3(0, -a, 0)


## The class model (stats "model", default the Courier), with its rig animator.
func _swap_model() -> void:
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	var path: String = "res://assets/models/%s.glb" % _stats.get("model", "courier")
	_model = (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else COURIER_MODEL.instantiate()
	_model.name = "Model"
	add_child(_model)
	Toon.apply(_model)
	var anim: Node = RigAnim.new()
	anim.name = "Anim"
	anim.set("run_speed", speed)
	_model.add_child(anim)


## M8: change class (between waves). Keeps level, items and cash.
func set_class(stats: Dictionary) -> void:
	_stats = stats
	base_hp = float(stats.get("max_hp", 100.0))
	base_speed = float(stats.get("speed", 7.0))
	sprint_multiplier = float(stats.get("sprint_multiplier", 1.4))
	jump_velocity = float(stats.get("jump_velocity", 7.5))
	_recalc_max_hp()
	hp = max_hp
	apply_items(items)
	_swap_model()


func _build_model(color: Color) -> void:
	var shape := CollisionShape3D.new()
	_shape = shape
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	_swap_model()
	_tag = Label3D.new()
	_tag.set_meta("name", "P%d" % (COLORS.find(color) + 1))
	_tag.text = _tag.get_meta("name")
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = 2.5
	_tag.modulate = color
	_tag.outline_modulate = Color(0.08, 0.06, 0.12)
	add_child(_tag)


## Where shots leave the gun: the right shoulder plus the gun's length
## towards the aim point (the Muzzle marker's rest distance in the model).
func muzzle_point(aim_point: Vector3) -> Vector3:
	var arm: Node3D = _model.find_child("arm_R", true, false)
	var muzzle: Node3D = _model.find_child("Muzzle", true, false)
	if arm == null or muzzle == null:
		return global_position + Aim.EYE
	var length: float = (muzzle.global_position - arm.global_position).length()
	return arm.global_position + (aim_point - arm.global_position).normalized() * length
