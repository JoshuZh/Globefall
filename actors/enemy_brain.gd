extends RefCounted
## Enemy awareness and travel (M5A), host only. Enemies patrol near where
## they spawned until they see or hear a player, shout "!" (ALERT), chase
## along the navigation mesh, hunt the last place they saw you ("?") and
## give up after LOSE_AFTER seconds or when dragged past their leash.
## Numbers come from data/enemies.json "awareness"; these are defaults.

const EYE: Vector3 = Vector3(0, 1.5, 0)
const CHEST: Vector3 = Vector3(0, 1.0, 0)
const WORLD_MASK: int = 1
# Mirrors enemy.gd State (CHASE, WINDUP, RECOVER, PATROL, IDLE, ALERT, SEARCH).
const CHASE: int = 0
const PATROL: int = 3
const SEARCH: int = 6
const IDLE: int = 4

static var cfg: Dictionary = {
	"sight": 30.0, "hear": 8.0, "cone_deg": 70.0, "crouch_sight": 0.6, "alert_time": 0.6,
	"lose_after": 8.0, "leash": 70.0, "patrol_radius": 12.0, "patrol_speed": 0.45,
	"idle_min": 1.5, "idle_max": 4.0, "look_every": 0.25, "repath_every": 0.5, "shout_radius": 15.0,
	"noise_radius": 25.0, "hunt_after": 45.0, "cover_seconds": 3.0, "cover_radius": 7.0,
	"relentless": false, "sense_every": 2.5,
}


## The nearest standing player this enemy can see or hear right now, or null.
static func look(e: Node3D, standing: Array, space: PhysicsDirectSpaceState3D) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	var forward: Vector3 = Basis(Vector3.UP, e.yaw) * Vector3.FORWARD
	var cone: float = cos(deg_to_rad(float(cfg["cone_deg"])))
	for p: Node3D in standing:
		var crouch: bool = p.get("crouching") == true
		var sight: float = float(cfg["sight"]) * (float(cfg["crouch_sight"]) if crouch else 1.0)
		if p.has_method("has_aggro") and p.has_aggro():
			sight *= 1.5
		var to: Vector3 = p.global_position - e.global_position
		var d: float = to.length()
		if d > sight or d >= best_d:
			continue
		var heard: bool = d <= float(cfg["hear"]) and not crouch
		var in_cone: bool = forward.dot(Vector3(to.x, 0, to.z).normalized()) >= cone
		if not heard and not in_cone:
			continue
		if not line_of_sight(space, e.global_position + EYE, p.global_position + CHEST):
			continue
		best = p
		best_d = d
	return best


static func line_of_sight(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	if space == null:
		return true
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK)).is_empty()


## Flat direction towards `goal`, along the navigation mesh when there is one.
static func travel(e: Node3D, goal: Vector3, nav: RID, delta: float) -> Vector3:
	e.repath_t -= delta
	if e.repath_t <= 0.0 or e.path_goal.distance_to(goal) > 2.0:
		e.repath_t = float(cfg["repath_every"])
		e.path_goal = goal
		e.path = PackedVector3Array()
		e.path_i = 0
		if nav.is_valid() and NavigationServer3D.map_get_iteration_id(nav) > 0:
			e.path = NavigationServer3D.map_get_path(nav, e.global_position, goal, true)
	var target: Vector3 = goal
	while e.path_i < e.path.size():
		var corner: Vector3 = e.path[e.path_i]
		if Vector2(corner.x - e.global_position.x, corner.z - e.global_position.z).length() > 0.6:
			target = corner
			break
		e.path_i += 1
	var to: Vector3 = target - e.global_position
	to.y = 0.0
	return to.normalized() if to.length() > 0.3 else Vector3.ZERO


## A new wander point near home, on the navigation mesh.
static func patrol_point(e: Node3D, nav: RID) -> Vector3:
	var r: float = float(cfg["patrol_radius"])
	var p: Vector3 = e.home + Vector3(e.rng.randf_range(-r, r), 0, e.rng.randf_range(-r, r))
	if nav.is_valid() and NavigationServer3D.map_get_iteration_id(nav) > 0:
		p = NavigationServer3D.map_get_closest_point(nav, p)
	return p


## Has this chase gone on too long without seeing the target?
static func should_give_up(e: Node3D) -> bool:
	if bool(cfg["relentless"]):
		return false  # waves hunt you down (see sense())
	if e.lost_t >= float(cfg["lose_after"]):
		return true
	return e.global_position.distance_to(e.home) > float(cfg["leash"]) and e.lost_t > 2.0


## Chasing or searching: follow the target, lose it, give up.
static func hunt(e: Node3D, delta: float, seen: Node3D, standing: Array, nav: RID) -> Vector3:
	if e.hunting_civilian and e.target != null and is_instance_valid(e.target):
		e.lost_t = 0.0  # civilians stand still and scream: always found
	elif e.target != null and not standing.has(e.target):
		e.target = null
	if seen != null:
		e.target = seen
		e.lost_t = 0.0
		e.last_seen = seen.global_position  # only where it really saw you
		if e.state == SEARCH:
			e._set_state(CHASE)
	else:
		e.lost_t += delta
	if e.cover_t > 0.0 and e.target != null:
		return take_cover(e, delta, nav)
	if not e.hunting_civilian and should_give_up(e):
		e.target = null
		e.patrol_to = e.home
		e.unaware_t = 0.0
		e._set_state(PATROL)
		return Vector3.ZERO
	if e.state == CHASE and (e.target == null or e.lost_t > 1.0):
		e._set_state(SEARCH)
	if e.state == SEARCH:
		sense(e, delta, standing)
		if e._flat_distance(e.last_seen) < 1.5:
			e.yaw += delta * 2.0  # look around
			return Vector3.ZERO
		return travel(e, e.last_seen, nav, delta)
	if e.lost_t < 0.3 and e._flat_distance(e.target.global_position) < 10.0 and absf(e.target.global_position.y - e.global_position.y) < 1.5:
		return preload("res://actors/enemy_moves.gd").chase(e)
	return travel(e, e.target.global_position, nav, delta)


## Relentless waves (feel pass): a searching enemy gets a fresh fix on the
## nearest standing player every sense_every seconds, so nobody stays lost
## behind a building and the last enemy always comes to you.
static func sense(e: Node3D, delta: float, standing: Array) -> void:
	if not bool(cfg["relentless"]) or standing.is_empty() or e.hunting_civilian:
		return
	e.sense_t += delta
	if e.sense_t >= float(cfg["sense_every"]) or (e._flat_distance(e.last_seen) < 1.5 and e.sense_t > 0.8):
		e.sense_t = 0.0
		var n: Node3D = nearest(e, standing)
		e.target = n
		e.last_seen = n.global_position


## Shooters (M5A): when hit, go to the nearest spot within cover_radius the
## target cannot see, wait out cover_seconds, then hunt (peek) again.
static func take_cover(e: Node3D, delta: float, nav: RID) -> Vector3:
	if e.cover_at == Vector3.INF:
		e.cover_at = find_cover(e, e.target.global_position, nav, e.get_world_3d().direct_space_state)
		if e.cover_at == Vector3.INF:
			e.cover_t = 0.0  # nowhere to hide: keep fighting
			return preload("res://actors/enemy_moves.gd").chase(e)
	e.cover_t -= delta
	if e.cover_t <= 0.0:
		e.cover_at = Vector3.INF
	if e._flat_distance(e.cover_at) < 1.0:
		e.yaw = e._yaw_to(e.target.global_position)
		return Vector3.ZERO
	return travel(e, e.cover_at, nav, delta)


## Hidden from the threat here and half a metre to either side.
static func _hidden(space: PhysicsDirectSpaceState3D, p: Vector3, threat: Vector3) -> bool:
	var side: Vector3 = (threat - p).cross(Vector3.UP).normalized() * 0.6
	for o: Vector3 in [Vector3.ZERO, side, -side]:
		if line_of_sight(space, p + o + Vector3(0, 1.2, 0), threat + Vector3(0, 1.5, 0)):
			return false
	return true


static func find_cover(e: Node3D, threat: Vector3, nav: RID, space: PhysicsDirectSpaceState3D) -> Vector3:
	var best: Vector3 = Vector3.INF
	var r_max: float = float(cfg["cover_radius"])
	for ring: int in 3:
		for i: int in 12:
			var dir := Vector3(cos(i * TAU / 12.0), 0, sin(i * TAU / 12.0))
			var p: Vector3 = NavigationServer3D.map_get_closest_point(nav, e.global_position + dir * r_max * (ring + 1) / 3.0)
			var inside := PhysicsPointQueryParameters3D.new()
			inside.position = p + Vector3(0, 1.0, 0)
			inside.collision_mask = WORLD_MASK
			if not space.intersect_point(inside, 1).is_empty():
				continue  # inside a wall: the navmesh does not know about every prop
			if absf(p.y - e.global_position.y) > 1.5 or not _hidden(space, p, threat):
				continue
			if best == Vector3.INF or e.global_position.distance_to(p) < e.global_position.distance_to(best):
				best = p
	return best


static func nearest(e: Node3D, list: Array) -> Node3D:
	var best: Node3D = null
	for p: Node3D in list:
		if best == null or p.global_position.distance_squared_to(e.global_position) < best.global_position.distance_squared_to(e.global_position):
			best = p
	return best


## Patrolling or idle: notice a player, hunt the wave down after a while,
## or wander between patrol points. Returns [move, pace].
static func unaware(e: CharacterBody3D, delta: float, seen: Node3D, standing: Array, nav: RID) -> Array:
	var move := Vector3.ZERO
	var pace: float = 1.0
	e.unaware_t += delta
	if seen != null:
		e.alert(seen)
	elif e.unaware_t >= float(cfg["hunt_after"]) and not standing.is_empty():
		e.alert(nearest(e, standing))  # the wave hunts you down eventually
	elif e.state == PATROL:
		move = travel(e, e.patrol_to, nav, delta)
		pace = float(cfg["patrol_speed"])
		if e._flat_distance(e.patrol_to) < 1.0 or e.state_t > 12.0:
			e.idle_t = e.rng.randf_range(float(cfg["idle_min"]), float(cfg["idle_max"]))
			e._set_state(IDLE)
	elif e.state_t >= e.idle_t:
		e.patrol_to = patrol_point(e, nav)
		e._set_state(PATROL)
	return [move, pace]

