extends RefCounted
## Host-only actions the match runs (split from match.gd): shooting, the
## boss's rocks, the liberation pose and the F9 debug clear. `m` is the Match.

const HitRules := preload("res://combat/hit_rules.gd")
const Aim := preload("res://combat/aim.gd")
const SHOT_MASK: int = 1 | 4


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
static func fire(m: Node, p: Node3D, pistol: RefCounted, rng: SeededRng) -> Array:
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var exclude: Array[RID] = [p.get_rid()]
	# Ray 1: from the shooter's camera through the crosshair.
	var cam: Transform3D = Aim.camera_transform(p.global_position, p.yaw, p.pitch)
	var far: Vector3 = cam.origin - cam.basis.z * pistol.weapon_range
	var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.origin, far, SHOT_MASK, exclude))
	var aim_point: Vector3 = hit["position"] if not hit.is_empty() else far
	# Ray 2: from the barrel to that point, so cover blocks shots.
	var muzzle: Vector3 = p.muzzle_point(aim_point)
	var past: Vector3 = aim_point + (aim_point - muzzle).normalized() * 0.1
	var hit2: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(muzzle, past, SHOT_MASK, exclude))
	var end: Vector3 = hit2["position"] if not hit2.is_empty() else aim_point
	var segments: Array = [[muzzle, end]]
	if not hit2.is_empty():
		segments.append_array(HitRules.resolve(m, p, hit2["collider"], pistol.damage * p.damage_mult(), rng))
	m.enemies.noise(p.global_position, p)
	return segments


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
