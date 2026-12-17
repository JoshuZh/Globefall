extends "res://tests/test_case.gd"
## Host + client in one process over real ENet loopback. Each side gets its
## own SubViewport (own physics world) and its own multiplayer branch.

const NetScript := preload("res://net/net.gd")
const ArenaScene := preload("res://levels/arena.tscn")
const Aim := preload("res://combat/aim.gd")
const PORT: int = 24610
const TIMEOUT_FRAMES: int = 300

var _host_net: Node
var _client_net: Node
var _host_vp: SubViewport
var _client_vp: SubViewport


func _setup() -> bool:
	_host_net = NetScript.new()
	_client_net = NetScript.new()
	_host_vp = _make_root("SyncHost", _host_net)
	_client_vp = _make_root("SyncClient", _client_net)
	if _host_net.host(PORT) != OK or _client_net.join("127.0.0.1", PORT) != OK:
		check(false, "could not open loopback ENet")
		return false
	_host_vp.add_child(ArenaScene.instantiate())
	if not await _wait(func() -> bool: return _client_net.is_online()):
		check(false, "client did not connect")
		return false
	_client_vp.add_child(ArenaScene.instantiate())
	_host_match().input_override = PlayerInput.new()
	_client_match().input_override = PlayerInput.new()
	if not await _wait(func() -> bool: return _client_match().players.get_child_count() == 2):
		check(false, "client never saw both players")
		return false
	return true


func _teardown() -> void:
	for vp: SubViewport in [_host_vp, _client_vp]:
		if vp != null:
			tree.set_multiplayer(null, vp.get_path())
			vp.queue_free()
	for n: Node in [_client_net, _host_net]:
		if n != null:
			n.close()
			n.free()
	await tree.process_frame


func _make_root(node_name: String, net: Node) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = node_name
	vp.own_world_3d = true
	tree.root.add_child(vp)
	tree.set_multiplayer(net.api, vp.get_path())
	return vp


func _host_match() -> Node:
	return _host_vp.get_node("Match")


func _client_match() -> Node:
	return _client_vp.get_node("Match")


func _wait(condition: Callable) -> bool:
	for i: int in TIMEOUT_FRAMES:
		if condition.call():
			return true
		await tree.physics_frame
	return false


func _frames(count: int) -> void:
	for i: int in count:
		await tree.physics_frame


func _player(m: Node, id: int) -> Node3D:
	return m.players.get_node_or_null(str(id))


## Every player's position on the client is within `tol` of the host's.
func _positions_match(tol: float) -> bool:
	for hp: Node3D in _host_match().players.get_children():
		var cp: Node3D = _player(_client_match(), hp.get("peer_id"))
		if cp == null or cp.position.distance_to(hp.position) > tol:
			return false
	return true


func test_client_movement_syncs() -> void:
	if await _setup():
		var cid: int = _client_net.my_id()
		var start: Vector3 = _player(_host_match(), cid).position
		var walk := PlayerInput.new()
		walk.move = Vector2(1, 0)  # strafe right, away from the dummy
		_client_match().input_override = walk
		await _frames(40)
		_client_match().input_override = PlayerInput.new()
		var moved: float = _player(_host_match(), cid).position.x - start.x
		check(moved > 2.0, "host saw client move only %.2f m" % moved)
		check(await _wait(func() -> bool: return _positions_match(0.05)), "positions differ after settling")
		check(_player(_host_match(), 1).position.distance_to(_host_match().SPAWNS[0]) < 0.2, "idle host drifted")
	await _teardown()


func test_client_shot_damages_dummy_on_both() -> void:
	if await _setup():
		var cid: int = _client_net.my_id()
		var me: Node3D = _player(_host_match(), cid)
		var dummy_pos: Vector3 = _host_match().dummy.global_position
		# Aim so the camera ray (offset right of the eye) crosses the dummy.
		var yaw0: float = Aim.yaw_to(me.global_position, dummy_pos)
		var right: Vector3 = Basis(Vector3.UP, yaw0) * Vector3.RIGHT
		var shoot := PlayerInput.new()
		shoot.yaw = Aim.yaw_to(me.global_position, dummy_pos - right * Aim.CAMERA_OFFSET.x)
		shoot.fire = true
		_client_match().input_override = shoot
		await _frames(40)
		_client_match().input_override = PlayerInput.new()
		var host_hp: float = _host_match().dummy.hp
		check(host_hp < _host_match().dummy.max_hp, "dummy took no damage on host")
		check_eq(int(fmod(_host_match().dummy.max_hp - host_hp, 12.0)), 0, "damage not a multiple of 12:")
		check(await _wait(func() -> bool: return _client_match().dummy.hp == _host_match().dummy.hp), "client dummy HP differs")
	await _teardown()


func test_host_leaving_removes_client_view() -> void:
	if await _setup():
		var lost: Array[bool] = [false]
		_client_net.disconnected.connect(func() -> void: lost[0] = true)
		_host_net.close()
		check(await _wait(func() -> bool: return lost[0]), "client not told the host left")
	await _teardown()


func test_fallen_player_respawns() -> void:
	var vp := SubViewport.new()
	vp.own_world_3d = true
	tree.root.add_child(vp)
	tree.set_multiplayer(SceneMultiplayer.new(), vp.get_path())  # offline = host
	var arena: Node = ArenaScene.instantiate()
	vp.add_child(arena)
	arena.input_override = PlayerInput.new()
	var p: Node3D = arena.players.get_node("1")
	p.position = Vector3(60, 0, 0)  # off the floor (90 m square)
	var ok: bool = await _wait(func() -> bool: return p.position.distance_to(arena.SPAWNS[0]) < 0.5)
	check(ok, "fallen player not respawned (y=%.1f)" % p.position.y)
	tree.set_multiplayer(null, vp.get_path())
	vp.queue_free()
	await tree.process_frame
