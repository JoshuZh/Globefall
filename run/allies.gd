extends Node3D
## Hired boxing roos from Sydney's kangaroo keeper (docs/cities.md, local
## ally). One per player per city, bought with run cash between waves.
## Host simulates; clients draw from snapshots.

const Toon := preload("res://core/toon.gd")
const RigAnim := preload("res://actors/rig_anim.gd")
const ROO := preload("res://assets/models/kangaroo.glb")
const Modifiers := preload("res://run/modifiers.gd")
const KEEPER_RANGE: float = 3.5
const SMOOTH: float = 12.0

var stats: Dictionary = {}
var keeper_pos: Vector3 = Vector3.ZERO
var players: Node3D
var enemies: Node3D
var economy: Node
var session: Node
var _roos: Dictionary = {}  # owner peer -> {node, punch_t, target}


func setup(p_stats: Dictionary, p_players: Node3D, p_enemies: Node3D, p_economy: Node, p_session: Node) -> void:
	stats = p_stats
	players = p_players
	enemies = p_enemies
	economy = p_economy
	session = p_session


func has_roo(peer: int) -> bool:
	return _roos.has(peer)


func near_keeper(p: Node3D) -> bool:
	return p != null and not stats.is_empty() and p.position.distance_to(keeper_pos) <= KEEPER_RANGE


func clear() -> void:
	for r: Dictionary in _roos.values():
		r["node"].queue_free()
	_roos.clear()


func remove(peer: int) -> void:
	if _roos.has(peer):
		_roos[peer]["node"].queue_free()
		_roos.erase(peer)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo():
		return
	var me: Node3D = players.get_node_or_null(str(multiplayer.get_unique_id()))
	if near_keeper(me) and session.phase == "intermission":
		request_roo.rpc_id(1)


@rpc("any_peer", "call_local", "reliable")
func request_roo() -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if peer == 0:
		peer = multiplayer.get_unique_id()
	var p: Node3D = players.get_node_or_null(str(peer))
	var price: int = int(round(float(stats.get("price", 90)) * Modifiers.get_fx("price_mult") * Modifiers.get_fx("ally_price_mult")))
	if p == null or not near_keeper(p) or session.phase != "intermission" or has_roo(peer):
		return
	if p.cash < price:
		economy._notify(peer, "A boxing roo costs $%d" % price)
		return
	p.cash -= price
	_spawn(peer, p.position + Vector3(1.5, 0, 1.0))
	economy._notify(peer, "Hired a boxing roo!")


## Host tick: follow the owner, box the nearest enemy in reach.
func step(delta: float) -> void:
	for peer: int in _roos.keys():
		var r: Dictionary = _roos[peer]
		var roo: Node3D = r["node"]
		var owner: Node3D = players.get_node_or_null(str(peer))
		if owner == null:
			remove(peer)
			continue
		r["punch_t"] = maxf(0.0, r["punch_t"] - delta)
		var target: Node3D = _nearest_enemy(owner.global_position, float(stats.get("reach", 7.0)))
		var goal: Vector3 = owner.global_position + Basis(Vector3.UP, owner.yaw) * Vector3(1.6, 0, 1.4)
		if target != null:
			goal = target.global_position
		var to: Vector3 = goal - roo.position
		to.y = 0.0
		var stop: float = 1.4 if target != null else 0.4
		if to.length() > stop:
			roo.position += to.normalized() * minf(float(stats.get("speed", 8.0)) * delta, to.length() - stop)
			roo.rotation.y = atan2(-to.x, -to.z)
		elif target != null and r["punch_t"] <= 0.0:
			r["punch_t"] = float(stats.get("punch_every", 0.8))
			enemies.hit(target, float(stats.get("punch_damage", 14)) * Modifiers.get_fx("ally_damage_mult"), peer)
		roo.position.y = absf(sin(Time.get_ticks_msec() / 160.0)) * 0.35 if to.length() > stop else 0.0


## Peer ids are large, so this is a plain Array (floats would round them).
func encode() -> Array:
	var out: Array = []
	for peer: int in _roos:
		var n: Node3D = _roos[peer]["node"]
		out.append([peer, n.position, n.rotation.y])
	return out


func apply_snapshot(data: Array) -> void:
	var seen: Dictionary = {}
	for e: Variant in data:
		if not e is Array or e.size() != 3 or not e[1] is Vector3:
			continue
		var peer: int = int(e[0])
		seen[peer] = true
		var pos: Vector3 = e[1]
		if not _roos.has(peer):
			_spawn(peer, pos)
		var n: Node3D = _roos[peer]["node"]
		n.set_meta("goal", pos)
		n.set_meta("yaw", float(e[2]))
	for peer: int in _roos.keys():
		if not seen.has(peer):
			remove(peer)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		return
	for r: Dictionary in _roos.values():
		var n: Node3D = r["node"]
		if n.has_meta("goal"):
			var t: float = minf(1.0, delta * SMOOTH)
			n.position = n.position.lerp(n.get_meta("goal"), t)
			n.rotation.y = lerp_angle(n.rotation.y, n.get_meta("yaw"), t)


func _spawn(peer: int, pos: Vector3) -> void:
	var roo: Node3D = ROO.instantiate()
	roo.name = "Roo%d" % peer
	add_child(roo)
	Toon.apply(roo)
	var anim: Node = RigAnim.new()
	anim.set("run_speed", float(stats.get("speed", 8.0)))
	roo.add_child(anim)
	roo.position = pos
	_roos[peer] = {"node": roo, "punch_t": 0.0}


func _nearest_enemy(at: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = reach
	for e: Node3D in enemies.live_enemies():
		var d: float = e.global_position.distance_to(at)
		if d < best_d:
			best_d = d
			best = e
	return best
