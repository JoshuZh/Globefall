extends Node3D
## Owns every enemy: pooling (max 60 live), host AI ticks, attack results,
## and syncing to clients as a compact float array.

signal enemy_killed(type: String, elite: String, killer: int)

const EnemyScript := preload("res://actors/enemy.gd")
const Brain := preload("res://actors/enemy_brain.gd")
const Moves := preload("res://actors/enemy_moves.gd")
const TYPES: Array[String] = ["brute", "grunt", "shooter", "drone"]  # index = wire id (append only)
const STRIDE: int = 11

var defs: Dictionary = {}
var modifiers: Dictionary = {}
var damage_mult: float = 1.0  # Doom, set by the session
var hurt: Callable  # (target: Node3D, amount: float): a player or a civilian
var civilians: Callable  # () -> Array of civilians enemies may hunt
var fire_projectile: Callable  # (from: Vector3, to: Vector3, speed: float, damage: float)
var _pool: Dictionary = {}  # type -> Array of inactive enemies
var _live: Dictionary = {}  # id -> enemy
var _next_id: int = 1


func setup(data: Dictionary) -> void:
	modifiers = data.get("elite_modifiers", {})
	Brain.cfg.merge(data.get("awareness", {}), true)
	for t: String in TYPES:
		defs[t] = data.get(t, {})


func live_count() -> int:
	return _live.size()


func live_enemies() -> Array:
	return _live.values()


func elite_mod(name: String) -> Dictionary:
	return modifiers.get(name, {})


## Host: brings an enemy into play.
func spawn(type: String, elite: String, pos: Vector3, hp: float) -> Node:
	var scale: float = float(elite_mod(elite).get("scale", 1.0)) if elite != "" else 1.0
	var e: Node = _take(type, false)
	e.activate(_next_id, pos, hp, elite, scale)
	_live[_next_id] = e
	_next_id += 1
	return e


func clear() -> void:
	for id: int in _live.keys():
		_release(id)


## Host: AI for every live enemy against the players still standing.
func step(delta: float, standing: Array) -> void:
	var others: Array = _live.values()
	var hunted: Array = standing.filter(func(p: Node) -> bool: return p.has_aggro())
	var civ: Array = civilians.call() if civilians.is_valid() else []
	var ctx: Dictionary = {"standing": standing, "space": get_world_3d().direct_space_state, "nav": get_world_3d().navigation_map}
	for e: Node in others:
		if e.burn_t > 0.0:
			e.burn_t -= delta
			if hit(e, e.burn_dps * delta, e.burn_owner):
				continue
		if e.id % 3 == 0 and not civ.is_empty() and hunted.is_empty():
			e.target = _nearest(e, civ)  # civilians wave: some go for the people
			e.hunting_civilian = true
			if e.state > 2:
				e._set_state(0)
		elif e.hunting_civilian:
			e.hunting_civilian = false
			e.target = null
		elif not hunted.is_empty() and e.state <= 2:
			e.target = _nearest(e, hunted)  # Loud Boots: everyone who is fighting wants you
		if e.step(delta, others, ctx):
			_resolve(e, standing + civ)
		Moves.shockwave(e, standing, hurt, float(e.stats.get("damage", 5)) * damage_mult)
		if e.just_alerted:
			e.just_alerted = false
			shout(e, others)


## An alerted enemy calls nearby friends who have not noticed yet.
func shout(from: Node, others: Array) -> void:
	var r: float = float(Brain.cfg["shout_radius"])
	for o: Node in others:
		if o != from and o.state >= 3 and o.state != 5 and o.global_position.distance_to(from.global_position) <= r:
			o.alert(from.target)
			o.just_alerted = false  # one hop only


## Host: a gunshot at `pos` by `p` alerts enemies in earshot.
func noise(pos: Vector3, p: Node3D) -> void:
	var r: float = float(Brain.cfg["noise_radius"])
	for e: Node in _live.values():
		if e.state >= 3 and e.state != 5 and e.global_position.distance_to(pos) <= r:
			e.alert(p)


## Host: a player shot hit `e`. Returns true if it died.
func hit(e: Node, amount: float, killer: int = 0) -> bool:
	if not _live.has(e.id):
		return false
	if e.take_damage(amount):
		enemy_killed.emit(e.type, e.elite, killer)
		_release(e.id)
		return true
	return false


func encode() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for e: Node in _live.values():
		out.append_array([e.id, TYPES.find(e.type), e.global_position.x, e.global_position.y, e.global_position.z,
			e.yaw, e.hp, e.max_hp, e.state, e.state_t, 1.0 if e.elite != "" else 0.0])
	return out


func apply_snapshot(data: PackedFloat32Array) -> void:
	var seen: Dictionary = {}
	for i: int in range(0, data.size() - STRIDE + 1, STRIDE):
		var id: int = int(data[i])
		var type_idx: int = int(data[i + 1])
		if type_idx < 0 or type_idx >= TYPES.size():
			continue
		seen[id] = true
		var pos := Vector3(data[i + 2], data[i + 3], data[i + 4])
		var e: Node = _live.get(id)
		if e == null:
			var elite: String = "elite" if data[i + 10] > 0.5 else ""
			var scale: float = 1.2 if elite != "" else 1.0
			e = _take(TYPES[type_idx], true)
			e.activate(id, pos, data[i + 7], elite, scale)
			_live[id] = e
		e.apply_remote(pos, data[i + 5], data[i + 6], int(data[i + 8]), data[i + 9])
	for id: int in _live.keys():
		if not seen.has(id):
			_release(id)


func _resolve(e: Node, standing: Array) -> void:
	var dmg: float = float(e.stats.get("damage", 5)) * damage_mult
	var reach: float = float(e.stats.get("reach", e.stats.get("range", 2.0)))
	var forward: Vector3 = Basis(Vector3.UP, e.yaw) * Vector3.FORWARD
	match str(e.stats.get("attack")):
		"ranged":
			var from: Vector3 = e.global_position + Vector3(0, 1.3, 0) + forward * 0.9
			fire_projectile.call(from, e.aim_point, float(e.stats.get("projectile_speed", 12.0)), dmg)
		"slam":
			for p: Node3D in standing:
				if _flat(p.global_position - e.global_position).length() <= reach:
					hurt.call(p, dmg)
		_:
			for p: Node3D in standing:
				var to: Vector3 = _flat(p.global_position - e.global_position)
				if to.length() <= reach and (to.length() < 0.8 or forward.dot(to.normalized()) > 0.2):
					hurt.call(p, dmg)


func _nearest(e: Node3D, standing: Array) -> Node3D:
	var best: Node3D = null
	var best_d: float = INF
	for p: Node3D in standing:
		var d: float = e.global_position.distance_squared_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func _take(type: String, replica: bool) -> Node:
	var pool: Array = _pool.get(type, [])
	var e: Node
	if pool.is_empty():
		e = EnemyScript.new()
		e.is_replica = replica
		add_child(e)
		e.setup(type, defs[type])
	else:
		e = pool.pop_back()
	e.is_replica = replica
	return e


func _release(id: int) -> void:
	var e: Node = _live[id]
	_live.erase(id)
	e.deactivate()
	if not _pool.has(e.type):
		_pool[e.type] = []
	_pool[e.type].append(e)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
