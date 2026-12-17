extends RefCounted
## Attack moves on top of the basic chase (feel pass), host only:
## - lunge: grunts and drones leap the last few metres at you (Lemurian /
##   Elden Ring style gap closer). Stats: lunge_range, lunge_speed, lunge_cooldown.
## - burst: shooters fire burst shots, leading a moving target. Stats: burst, burst_gap.
## - shockwave + combo: a brute slam sends a ring along the ground you can
##   jump over, and sometimes follows up with a quick second slam.
##   Stats: wave_range, wave_speed, wave_mult, combo_chance.
## - unstick and climb: an enemy that walks into something hops and sidesteps;
##   a melee enemy below you on a ledge jumps up.

const SEPARATION: float = 1.4
const GRAVITY: float = 20.0
const CHASE: int = 0
const WINDUP: int = 1
const RECOVER: int = 2


## In CHASE with a target in sight: start a lunge if it is in lunge range.
static func try_lunge(e: Node3D) -> bool:
	var lr: float = float(e.stats.get("lunge_range", 0.0))
	if lr <= 0.0 or e.lunge_cd > 0.0 or e.target == null:
		return false
	var d: float = e._flat_distance(e.target.global_position)
	if d <= float(e.stats.get("range", 2.0)) or d > lr or absf(e.target.global_position.y - e.global_position.y) > 1.5:
		return false
	e.lunge_cd = float(e.stats.get("lunge_cooldown", 3.0)) * e.rng.randf_range(0.8, 1.3)
	e.attack_kind = "lunge"
	return true


## The wind-up finished. Returns true if the attack lands now (the normal hit).
static func release(e: Node3D) -> bool:
	if e.attack_kind == "lunge":
		var to: Vector3 = e.aim_point - e.global_position
		to.y = 0.0
		e.dash_vel = to.normalized() * float(e.stats.get("lunge_speed", 13.0))
		e.dash_t = clampf(to.length() / float(e.stats.get("lunge_speed", 13.0)) + 0.1, 0.15, 0.5)
		e.velocity.y = 4.0
		e.hit_done = false
		return false
	e.burst_left = int(e.stats.get("burst", 1)) - 1
	e.burst_t = float(e.stats.get("burst_gap", 0.2))
	if str(e.stats.get("attack")) == "slam":
		e.wave_hit = {}
		e.combo_left = 1 if e.attack_kind != "combo" and e.rng.randf() < float(e.stats.get("combo_chance", 0.0)) else 0
	return true


## RECOVER tick. Returns true when another hit lands (lunge contact, burst shot).
## Sets e.restart to start the combo slam.
static func recover(e: Node3D, delta: float) -> bool:
	var struck: bool = false
	if e.attack_kind == "lunge" and not e.hit_done and e.target != null and e.dash_t > 0.0:
		if e._flat_distance(e.target.global_position) <= float(e.stats.get("reach", 2.0)):
			e.hit_done = true
			struck = true
	if e.burst_left > 0 and e.target != null:
		e.burst_t -= delta
		if e.burst_t <= 0.0:
			e.burst_left -= 1
			e.burst_t = float(e.stats.get("burst_gap", 0.2))
			e.aim_point = lead(e, e.target)
			e.yaw = e._yaw_to(e.aim_point)
			struck = true
	if e.combo_left > 0 and e.state_t >= float(e.stats.get("combo_gap", 0.5)) and e.target != null:
		e.combo_left = 0
		e.attack_kind = "combo"
		e.aim_point = e.target.global_position + Vector3(0, 1.0, 0)
		e.yaw = e._yaw_to(e.aim_point)
		e.restart = true
	return struck


## Where to shoot so a slow projectile meets a moving player.
static func lead(e: Node3D, t: Node3D) -> Vector3:
	var at: Vector3 = t.global_position + Vector3(0, 1.0, 0)
	var spd: float = float(e.stats.get("projectile_speed", 12.0))
	var v: Vector3 = t.velocity if t is CharacterBody3D else Vector3.ZERO
	v.y = 0.0
	return at + v * (e.global_position.distance_to(at) / maxf(spd, 1.0)) * 0.75


## Horizontal velocity while dashing (lunge or climb), else `normal`.
static func dash(e: Node3D, normal: Vector3, delta: float) -> Vector3:
	if e.dash_t <= 0.0:
		return normal
	e.dash_t -= delta
	return e.dash_vel


## Stuck against something while trying to move: hop and sidestep. A melee
## enemy right below its target on a ledge jumps up to it.
static func unstick(e: Node3D, wanted: Vector3, delta: float) -> Vector3:
	e.leap_cd = maxf(0.0, e.leap_cd - delta)
	if not e.is_on_floor() or e.dash_t > 0.0:
		return wanted
	var t: Node3D = e.target
	if t != null and e.state == CHASE and str(e.stats.get("attack")) != "ranged" and e.leap_cd <= 0.0:
		var dy: float = t.global_position.y - e.global_position.y
		var d: float = e._flat_distance(t.global_position)
		if dy > 1.6 and dy < 6.0 and d < 6.0:
			e.leap_cd = 2.5
			e.velocity.y = minf(sqrt(2.0 * GRAVITY * (dy + 0.8)), 13.0)
			var to: Vector3 = t.global_position - e.global_position
			to.y = 0.0
			e.dash_vel = to.normalized() * maxf(d / 0.7, 3.0)
			e.dash_t = 0.7
			return wanted
	var real: Vector3 = e.get_real_velocity()
	real.y = 0.0
	if wanted.length() > 0.5 and real.length() < 0.4:
		e.stuck_t += delta
	else:
		e.stuck_t = maxf(0.0, e.stuck_t - delta)
	if e.stuck_t > 0.45:
		e.stuck_t = 0.0
		e.repath_t = 0.0
		e.velocity.y = 6.0
		e.side_t = 0.5
		e._strafe = -e._strafe
	if e.side_t > 0.0:
		e.side_t -= delta
		return (wanted + wanted.cross(Vector3.UP) * e._strafe).normalized()
	return wanted


## Host: the brute's ground ring. Players on the floor where the ring is
## passing get hurt once per slam; jump over it.
static func shockwave(e: Node3D, standing: Array, hurt: Callable, damage: float) -> void:
	if e.wave_hit == null or e.state != RECOVER or str(e.stats.get("attack")) != "slam":
		return
	var r: float = wave_radius(e.stats, e.state_t)
	if r <= 0.0:
		return
	for p: Node3D in standing:
		if e.wave_hit.has(p) or not (p is CharacterBody3D and (p as CharacterBody3D).is_on_floor()):
			continue
		var d: float = e._flat_distance(p.global_position)
		if absf(d - r) < 0.8 and absf(p.global_position.y - e.global_position.y) < 1.5:
			e.wave_hit[p] = true
			hurt.call(p, damage * float(e.stats.get("wave_mult", 0.5)))


## Ring radius `t` seconds after a slam, 0 once it has faded. Same on clients.
static func wave_radius(stats: Dictionary, t: float) -> float:
	var r: float = float(stats.get("reach", 3.0)) + t * float(stats.get("wave_speed", 0.0))
	return r if t > 0.0 and r <= float(stats.get("wave_range", 0.0)) else 0.0


## Which way to walk at the target: ranged ones keep their distance and
## strafe; melee ones fan out to surround.
static func chase(e: CharacterBody3D) -> Vector3:
	if e.target == null:
		return Vector3.ZERO
	var to: Vector3 = e.target.global_position - e.global_position
	to.y = 0.0
	var d: float = to.length()
	if d < 0.01:
		return Vector3.ZERO
	var dir: Vector3 = to / d
	if e.stats.get("attack") == "ranged":
		if d > float(e.stats.get("range", 12.0)):
			return dir
		if d < float(e.stats.get("min_range", 6.0)):
			return -dir
		return dir.cross(Vector3.UP) * e._strafe * 0.6
	if d > 3.5:
		dir = dir.rotated(Vector3.UP, e._strafe * 0.4 * clampf((d - 3.5) / 6.0, 0.0, 1.0))  # fan out and surround
	return dir if d > float(e.stats.get("range", 2.0)) * 0.8 else Vector3.ZERO


## A push away from crowding enemies.
static func separation(e: CharacterBody3D, others: Array) -> Vector3:
	var push := Vector3.ZERO
	for o: Node3D in others:
		if o == e:
			continue
		var away: Vector3 = e.global_position - o.global_position
		away.y = 0.0
		var d: float = away.length()
		if d > 0.001 and d < SEPARATION:
			push += away / d * (SEPARATION - d) / SEPARATION
	return push


## Fresh attack state when an enemy is (re)used from the pool.
static func reset(e: CharacterBody3D) -> void:
	e.attack_kind = "hit"
	e.lunge_cd = e.rng.randf_range(0.5, 2.0)
	e.dash_t = 0.0
	e.burst_left = 0
	e.wave_hit = null
	e.combo_left = 0
	e.restart = false
	e.stuck_t = 0.0
	e.side_t = 0.0
	e.sense_t = 0.0


static func in_attack_range(e: CharacterBody3D) -> bool:
	var d: float = e._flat_distance(e.target.global_position)
	if e.stats.get("attack") == "ranged":
		return d <= float(e.stats.get("range", 12.0)) and d >= float(e.stats.get("min_range", 0.0)) * 0.7
	return d <= float(e.stats.get("range", 2.0))

