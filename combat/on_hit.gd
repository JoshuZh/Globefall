extends RefCounted
## Item effects when a player's shot hits an enemy (host only): burn,
## ricochet and chain lightning. Splash and bounces never touch civilians.

const Tracer := preload("res://combat/tracer.gd")
const BURN_TIME: float = 3.0
const RICOCHET_RANGE: float = 10.0
const RICOCHET_SHARE: float = 0.6
const CHAIN_RANGE: float = 8.0
const CHAIN_TARGETS: int = 3
const CHAIN_SHARE: float = 0.5


## Returns segments [from, to] for tracers so clients can draw them too.
static func apply(enemies: Node3D, shooter: Node3D, first: Node3D, damage: float, rng: RefCounted) -> Array:
	var fx: Array = []
	var items: Dictionary = shooter.items
	var burn: float = float(items.get("burn", 0.0))
	var hit: Array[Node3D] = [first]
	if burn > 0.0 and first.active:
		first.burn(burn * shooter.damage_mult(), BURN_TIME, shooter.peer_id)
	var bounces: int = int(items.get("ricochet", 0.0))
	var from: Node3D = first
	for i: int in bounces:
		var next: Node3D = _nearest(enemies, from.global_position, RICOCHET_RANGE, hit)
		if next == null:
			break
		fx.append([_chest(from), _chest(next)])
		hit.append(next)
		enemies.hit(next, damage * RICOCHET_SHARE, shooter.peer_id)
		from = next
	if float(items.get("chain", 0.0)) > 0.0 and rng.chance(minf(float(items["chain"]), 1.0)):
		var origin: Vector3 = first.global_position
		for i: int in CHAIN_TARGETS:
			var next: Node3D = _nearest(enemies, origin, CHAIN_RANGE, hit)
			if next == null:
				break
			fx.append([origin + Vector3(0, 1.2, 0), _chest(next)])
			hit.append(next)
			enemies.hit(next, damage * CHAIN_SHARE, shooter.peer_id)
	return fx


static func _chest(n: Node3D) -> Vector3:
	return n.global_position + Vector3(0, 1.2, 0)


static func _nearest(enemies: Node3D, at: Vector3, max_range: float, skip: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_d: float = max_range
	for e: Node3D in enemies.live_enemies():
		if skip.has(e):
			continue
		var d: float = e.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = e
	return best
