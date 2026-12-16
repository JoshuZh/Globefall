extends "res://tests/test_case.gd"

const NetScript := preload("res://net/net.gd")
const TEST_PORT: int = 24599


func _new_net() -> Node:
	return NetScript.new()


func _pump(nets: Array[Node], until: Callable, timeout_ms: int = 3000) -> bool:
	var start: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < timeout_ms:
		for n: Node in nets:
			n.poll()
		if until.call():
			return true
		OS.delay_msec(10)
	return false


func test_offline_defaults() -> void:
	var net: Node = _new_net()
	check(not net.is_online(), "online before host")
	check(not net.is_host(), "host before host()")
	check_eq(net.my_id(), 1, "offline id")
	check_eq(net.peer_ids().size(), 0, "offline peers")
	net.free()


func test_host_and_close() -> void:
	var net: Node = _new_net()
	check_eq(net.host(TEST_PORT), OK, "host()")
	check(net.is_host(), "is_host after host()")
	check(net.is_online(), "online after host()")
	check_eq(net.my_id(), 1, "host id")
	net.close()
	check(not net.is_online(), "online after close()")
	net.free()


func test_steam_backend_unavailable_until_m7() -> void:
	var net: Node = _new_net()
	net.backend = NetScript.Backend.STEAM
	check_eq(net.host(TEST_PORT), ERR_UNAVAILABLE, "steam host")
	check_eq(net.join("127.0.0.1", TEST_PORT), ERR_UNAVAILABLE, "steam join")
	net.free()


func test_loopback_join_and_leave() -> void:
	var server: Node = _new_net()
	var client: Node = _new_net()
	var joined: Array[int] = []
	var left: Array[int] = []
	server.peer_joined.connect(func(id: int) -> void: joined.append(id))
	server.peer_left.connect(func(id: int) -> void: left.append(id))
	check_eq(server.host(TEST_PORT + 1), OK, "host()")
	check_eq(client.join("127.0.0.1", TEST_PORT + 1), OK, "join()")
	var nets: Array[Node] = [server, client]
	var ok: bool = _pump(nets, func() -> bool: return client.is_online() and joined.size() == 1)
	check(ok, "client did not connect within 3s")
	if ok:
		check_eq(joined[0], client.my_id(), "joined id")
		check(not client.is_host(), "client is_host")
		check_eq(server.peer_ids().size(), 1, "server peer count")
		client.close()
		check(_pump([server] as Array[Node], func() -> bool: return left.size() == 1), "server saw no leave")
	server.close()
	client.close()
	server.free()
	client.free()
