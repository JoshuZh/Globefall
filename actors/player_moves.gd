extends RefCounted
## Crouch and slide (M5A), host-simulated like walking. Crouch: half speed,
## a shorter hitbox, harder for enemies to see and silent. Crouch while
## sprinting on the ground: a slide that starts faster than a sprint and
## slows to a crouch; downhill it keeps its speed longer. Jumping out of a
## slide keeps the speed. Numbers: data/classes.json.
## Feel pass: momentum (accelerate / decelerate, keep speed in the air),
## coyote time, jump buffering, short hops on an early release and a
## heavier fall, so movement flows instead of snapping.

const STAND_HEIGHT: float = 1.8
const LOW_HEIGHT: float = 1.1
const GRAVITY: float = 20.0
const FALL_MULT: float = 1.45  # falling is heavier than rising: snappier arcs
const GROUND_ACCEL: float = 75.0  # m/s² towards the wanted speed
const GROUND_DECEL: float = 60.0  # m/s² to a stop with no input
const OVERSPEED_DECEL: float = 18.0  # m/s² bleeding off slide / dodge speed on the ground
const AIR_ACCEL: float = 32.0  # air control
const AIR_DRAG: float = 1.5  # m/s² lost per second above the wanted speed in the air
const COYOTE: float = 0.12  # s after leaving a ledge you can still jump
const BUFFER: float = 0.15  # s a jump press is remembered before landing
const JUMP_CUT: float = 0.5  # rise kept when jump is let go early
const SPRINT_HOP: float = 0.6  # m/s forward kick on a sprint jump


## Returns the flat velocity for this tick and updates p.crouching / p.sliding.
static func step(p: CharacterBody3D, input: PlayerInput, dir: Vector3, delta: float, stats: Dictionary) -> Vector3:
	p.slide_cd = maxf(0.0, p.slide_cd - delta)
	var run: float = p.speed * (p.sprint_multiplier if input.sprint else 1.0)
	var grounded: bool = p.is_on_floor()
	if p.sliding:
		var downhill: bool = grounded and p.get_floor_normal().dot(p.slide_dir) > 0.08
		p.slide_t += delta * (0.35 if downhill else 1.0)
		var length: float = float(stats.get("slide_time", 0.8))
		if not input.crouch or p.slide_t >= length or (grounded and p.get_slide_collision_count() > 0 and p.get_real_velocity().length() < 1.0):
			p.sliding = false
			p.slide_cd = float(stats.get("slide_cooldown", 0.5))
		else:
			var start: float = p.speed * p.sprint_multiplier * float(stats.get("slide_boost", 1.35))
			var end: float = p.speed * float(stats.get("crouch_speed", 0.5))
			return p.slide_dir * lerpf(start, end, p.slide_t / length)
	elif input.crouch and input.sprint and grounded and dir.length() > 0.5 and p.slide_cd <= 0.0 and not p.crouching:
		p.sliding = true
		p.slide_t = 0.0
		p.slide_dir = dir.normalized()
		return step(p, input, dir, 0.0, stats)
	p.crouching = input.crouch and not p.sliding
	if p.crouching:
		run = p.speed * float(stats.get("crouch_speed", 0.5))
	return dir * run


## New flat velocity: ease towards `wish`. Slides are exact. In the air you
## steer but keep any extra speed (slide-jumps, dodges) with light drag.
static func accelerate(p: CharacterBody3D, cur: Vector3, wish: Vector3, delta: float) -> Vector3:
	if p.sliding:
		return wish
	var want: float = wish.length()
	var have: float = cur.length()
	if p.is_on_floor():
		if have > want + 0.5 and want > 0.1 and cur.dot(wish) > 0.0:
			return cur.move_toward(wish.normalized() * maxf(want, have - OVERSPEED_DECEL * delta), GROUND_ACCEL * delta)
		return cur.move_toward(wish, (GROUND_ACCEL if want > 0.1 else GROUND_DECEL) * delta)
	if have > want and have > 0.1:
		var keep: float = maxf(want, have - AIR_DRAG * delta)
		var steer: Vector3 = wish.normalized() * keep if want > 0.1 else cur.normalized() * keep
		return cur.move_toward(steer, AIR_ACCEL * delta)
	return cur.move_toward(wish, AIR_ACCEL * delta)


## Gravity and jumping: coyote time, buffered presses, held-jump hops, extra
## jumps from items, and a cut rise when you let go early.
static func vertical(p: CharacterBody3D, input: PlayerInput, pressed: bool, can_act: bool, delta: float) -> void:
	p.jump_buf = BUFFER if pressed else maxf(0.0, p.jump_buf - delta)
	if p.is_on_floor():
		p.air_t = 0.0
		p._jumps_left = int(p.items.get("extra_jumps", 0.0))
		if p.velocity.y < 0.0:
			p.velocity.y = 0.0
	else:
		p.air_t += delta
		p.velocity.y -= GRAVITY * (FALL_MULT if p.velocity.y < 0.0 else 1.0) * delta
	if not can_act:
		return
	var ground_ok: bool = p.air_t <= COYOTE and p.velocity.y <= 0.5
	if ground_ok and (p.jump_buf > 0.0 or input.jump):
		_jump(p, input)
	elif pressed and p._jumps_left > 0 and p.air_t > COYOTE:
		p._jumps_left -= 1
		_jump(p, input)
	elif not input.jump and not p.jump_cut and p.velocity.y > 0.0 and p.air_t > 0.05:
		p.jump_cut = true
		p.velocity.y *= JUMP_CUT


static func _jump(p: CharacterBody3D, input: PlayerInput) -> void:
	p.velocity.y = p.jump_velocity
	p.jump_buf = 0.0
	p.jump_cut = false
	p.air_t = COYOTE + 0.01  # no second coyote jump
	if input.sprint and input.move.y > 0.5:
		var fwd: Vector3 = Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
		p.velocity += fwd * SPRINT_HOP


## Shrinks the capsule while low. Same on every peer (from the synced flags).
static func fit_hitbox(shape: CollisionShape3D, low: bool) -> void:
	var capsule: CapsuleShape3D = shape.shape
	var h: float = LOW_HEIGHT if low else STAND_HEIGHT
	if not is_equal_approx(capsule.height, h):
		capsule.height = h
		shape.position.y = h * 0.5
