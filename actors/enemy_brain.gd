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

static var cfg: Dictionary = {
	"sight": 30.0, "hear": 8.0, "cone_deg": 70.0, "crouch_sight": 0.6, "alert_time": 0.6,
	"lose_after": 8.0, "leash": 70.0, "patrol_radius": 12.0, "patrol_speed": 0.45,
	"idle_min": 1.5, "idle_max": 4.0, "look_every": 0.25, "repath_every": 0.5, "shout_radius": 15.0,
	"noise_radius": 25.0, "hunt_after": 45.0,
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
		if e.state == SEARCH:
			e._set_state(CHASE)
	else:
		e.lost_t += delta
	if e.target != null and e.lost_t < 0.3:
		e.last_seen = e.target.global_position
	if not e.hunting_civilian and should_give_up(e):
		e.target = null
		e.patrol_to = e.home
		e.unaware_t = 0.0
		e._set_state(PATROL)
		return Vector3.ZERO
	if e.state == CHASE and (e.target == null or e.lost_t > 1.0):
		e._set_state(SEARCH)
	if e.state == SEARCH:
		if e._flat_distance(e.last_seen) < 1.5:
			e.yaw += delta * 2.0  # look around
			return Vector3.ZERO
		return travel(e, e.last_seen, nav, delta)
	if e.lost_t < 0.3 and e._flat_distance(e.target.global_position) < 10.0 and absf(e.target.global_position.y - e.global_position.y) < 1.5:
		return e._chase_move()
	return travel(e, e.target.global_position, nav, delta)


static func nearest(e: Node3D, list: Array) -> Node3D:
	var best: Node3D = null
	for p: Node3D in list:
		if best == null or p.global_position.distance_squared_to(e.global_position) < best.global_position.distance_squared_to(e.global_position):
			best = p
	return best
