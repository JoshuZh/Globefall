extends RefCounted
## Crouch and slide (M5A), host-simulated like walking. Crouch: half speed,
## a shorter hitbox, harder for enemies to see and silent. Crouch while
## sprinting on the ground: a slide that starts faster than a sprint and
## slows to a crouch; downhill it keeps its speed longer. Jumping out of a
## slide keeps the speed. Numbers: data/classes.json.

const STAND_HEIGHT: float = 1.8
const LOW_HEIGHT: float = 1.1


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


## Shrinks the capsule while low. Same on every peer (from the synced flags).
static func fit_hitbox(shape: CollisionShape3D, low: bool) -> void:
	var capsule: CapsuleShape3D = shape.shape
	var h: float = LOW_HEIGHT if low else STAND_HEIGHT
	if not is_equal_approx(capsule.height, h):
		capsule.height = h
		shape.position.y = h * 0.5
