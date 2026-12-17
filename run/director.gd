extends RefCounted
## The spawn director (M5A): where the next enemy group appears. A point on
## the navigation mesh `near`..`far` metres from a random player, never in
## the safe zone, never within `min_gap` of anyone, and reachable from the
## player spawn (so nothing appears on a roof it cannot leave).

const TRIES: int = 30


## cfg: data/waves.json "director". Returns the group's centre.
static func pick(rng: SeededRng, players: Array, city: Node, nav: RID, cfg: Dictionary) -> Vector3:
	var near: float = float(cfg.get("near", 25.0))
	var far: float = float(cfg.get("far", 60.0))
	if not players.is_empty():
		for i: int in TRIES:
			var anchor: Vector3 = players[rng.randi_range(0, players.size() - 1)]
			var a: float = rng.randf() * TAU
			var d: float = lerpf(near, far, rng.randf())
			var p: Vector3 = snap(nav, anchor + Vector3(cos(a) * d, 0.0, sin(a) * d))
			if valid(p, players, city, nav, cfg):
				return p
	# Fallback: the stage's listed spawn points, the farthest valid one first.
	var best: Vector3 = Vector3.ZERO
	var best_gap: float = -1.0
	for a: Array in city.layout.get("spawn_points", [[0, 0, 0]]):
		var p := Vector3(a[0], a[1], a[2])
		var gap: float = _gap(p, players)
		if (gap > best_gap and not city.in_safe_zone(p)) or best_gap < 0.0:
			best_gap = gap
			best = p
	return best


static func valid(p: Vector3, players: Array, city: Node, nav: RID, cfg: Dictionary) -> bool:
	if city.in_safe_zone(p) or _gap(p, players) < float(cfg.get("min_gap", 20.0)):
		return false
	var size: Array = city.layout.get("size", [100, 100])
	if absf(p.x) > size[0] * 0.5 - 4.0 or absf(p.z) > size[1] * 0.5 - 4.0:
		return false
	return reachable(nav, p, city.player_spawn(0))


static func reachable(nav: RID, from: Vector3, to: Vector3) -> bool:
	if not nav.is_valid() or NavigationServer3D.map_get_iteration_id(nav) == 0:
		return true
	var path: PackedVector3Array = NavigationServer3D.map_get_path(nav, from, to, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(snap(nav, to)) < 1.5 and path[0].distance_to(from) < 1.5


static func snap(nav: RID, p: Vector3) -> Vector3:
	if not nav.is_valid() or NavigationServer3D.map_get_iteration_id(nav) == 0:
		return p
	return NavigationServer3D.map_get_closest_point(nav, p)


static func _gap(p: Vector3, players: Array) -> float:
	var gap: float = INF
	for q: Vector3 in players:
		gap = minf(gap, Vector2(q.x - p.x, q.z - p.z).length())
	return gap
