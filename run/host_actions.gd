extends RefCounted
## Host-only actions the match runs (split from match.gd): shooting, the
## boss's rocks, the liberation pose and the F9 debug clear. `m` is the Match.

const HitRules := preload("res://combat/hit_rules.gd")
const Aim := preload("res://combat/aim.gd")
const SHOT_MASK: int = 1 | 4
const ASSIST_RADIUS: float = 0.35  # metres of forgiveness around an enemy body


## Host debug (F9): kill every enemy, and the boss.
static func debug_clear(m: Node) -> void:
	for e: Node in m.enemies.live_enemies():
		m.enemies.hit(e, 1e9)
	if m.city.boss.active:
		HitRules.resolve(m, m.players.get_child(0), m.city.boss.get_node("Vent0"), 1e9, null)


## The boss lobs rocks at the standing players (slow, dodgeable).
static func fire_rocks(from: Vector3, targets: Array, count: int, m: Node) -> void:
	var b: Dictionary = m.city.boss.stats
	for i: int in count:
		if targets.is_empty():
			return
		var t: Node3D = targets[i % targets.size()]
		var spread: Vector3 = Vector3(i - count / 2, 0, 0) * 1.6
		m.projectiles.fire(from, t.global_position + Vector3(0, 0.9, 0) + spread, float(b.get("rock_speed", 12.0)), float(b.get("rock_damage", 12)) * m.session.doom.enemy_damage_mult())


## Liberation and the photocard freeze everyone in a team pose.
static func on_phase(phase: String, m: Node) -> void:
	var posing: bool = phase == "liberation" or phase == "photocard"
	for p: Node3D in m.players.get_children():
		p.posing = posing
		if phase == "photocard":
			var spot: Node3D = m.city.set_scene.get_node("Photo/Pose%d" % (p.get_index() % 4 + 1))
			p.global_position = spot.global_position
			p.yaw = 0.0


## A pistol shot: aim through the crosshair, fire from the gun barrel.
## The aim ray starts from the same camera the shooter sees through (wall
## pull included) and from level with the player, so nothing behind you
## catches it; a near miss on an enemy snaps to it (ASSIST_RADIUS).
static func fire(m: Node, p: Node3D, pistol: RefCounted, rng: SeededRng) -> Array:
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var exclude: Array[RID] = [p.get_rid()]
	# Ray 1: from the shooter's camera through the crosshair.
	var cam: Transform3D = Aim.shot_camera(space, p, p.yaw, p.pitch)
	var fwd: Vector3 = -cam.basis.z
	var start: Vector3 = cam.origin + fwd * maxf(0.0, (p.global_position + Aim.EYE - cam.origin).dot(fwd))
	var far: Vector3 = cam.origin + fwd * pistol.weapon_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(start, far, SHOT_MASK, exclude))
	var aim_point: Vector3 = hit["position"] if not hit.is_empty() else far
	if hit.is_empty() or hit["collider"].get_parent() != m.enemies:
		aim_point = _assist(m, space, start, fwd, aim_point)
	# Ray 2: from the barrel to that point, so cover blocks shots.
	var muzzle: Vector3 = p.muzzle_point(aim_point)
	var past: Vector3 = aim_point + (aim_point - muzzle).normalized() * 0.6
	var hit2: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, past, SHOT_MASK, exclude))
	var end: Vector3 = hit2["position"] if not hit2.is_empty() else aim_point
	var segments: Array = [[muzzle, end]]
	if not hit2.is_empty():
		segments.append_array(HitRules.resolve(m, p, hit2["collider"], pistol.damage * p.damage_mult(), rng))
	m.enemies.noise(p.global_position, p)
	return segments


## Bullet magnetism: the nearest enemy whose body passes within
## ASSIST_RADIUS of the aim ray, in front of what the ray hit and in sight.
static func _assist(m: Node, space: PhysicsDirectSpaceState3D, start: Vector3, fwd: Vector3, aim_point: Vector3) -> Vector3:
	var limit: float = start.distance_to(aim_point)
	var best: Vector3 = aim_point
	var best_t: float = limit
	for e: Node3D in m.enemies.live_enemies():
		var lo: Vector3 = e.global_position + Vector3(0, 0.4, 0)
		var hi: Vector3 = e.global_position + Vector3(0, e.body_height() - 0.3, 0)
		var t: float = (lo.lerp(hi, 0.5) - start).dot(fwd)
		if t <= 0.5 or t >= best_t:
			continue
		var on_ray: Vector3 = start + fwd * t
		var core: Vector3 = Geometry3D.get_closest_point_to_segment(on_ray, lo, hi)
		if core.distance_to(on_ray) > e.body_radius() + ASSIST_RADIUS:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(start, core, 1)).is_empty():
			continue
		best = core
		best_t = t
	return best


## A melee swing (M8 fists, baton): every enemy in a cone in front, within
## reach; the boss if it is in reach. No tracer segments.
static func melee(m: Node, p: Node3D, weapon: RefCounted) -> Array:
	var fwd: Vector3 = Basis(Vector3.UP, p.yaw) * Vector3.FORWARD
	var dmg: float = weapon.damage * p.damage_mult()
	for e: Node3D in m.enemies.live_enemies():
		var to: Vector3 = e.global_position - p.global_position
		to.y = 0.0
		if to.length() <= weapon.weapon_range and (to.length() < 0.8 or fwd.dot(to.normalized()) > 0.5):
			m.enemies.hit(e, dmg, p.peer_id)
	var boss: Node3D = m.city.boss
	if boss.active and boss.global_position.distance_to(p.global_position) <= weapon.weapon_range + 3.0:
		HitRules.hit_boss(m, dmg, "body")
	m.enemies.noise(p.global_position, p)
	return []
