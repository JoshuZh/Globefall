extends "res://tests/test_case.gd"
## M7: Steam lobbies on one PC. Needs GodotSteam and a running, logged-in
## Steam client; skipped otherwise. A second PC is needed to test joining.

const SteamLobby := preload("res://net/steam_lobby.gd")


func test_lobby_args() -> void:
	var s: Node = SteamLobby.new()
	check_eq(s.lobby_from_args(PackedStringArray(["--bot", "+connect_lobby", "109775241234567890"])), 109775241234567890, "lobby id from the command line")
	check_eq(s.lobby_from_args(PackedStringArray(["--bot"])), 0, "no lobby id")
	check(not s.invite(), "no invite without a lobby")
	s.free()


func test_steam_host_makes_a_lobby() -> void:
	var net: Node = tree.root.get_node_or_null("Net")
	if net == null:
		net = preload("res://net/net.gd").new()
		net.name = "NetSteamTest"
		tree.root.add_child(net)
	if not net.steam.start():
		skip(net.steam.status)
		return
	var got: Array = []
	net.steam.lobby_ready.connect(func(id: int) -> void: got.append(id))
	net.steam.failed.connect(func(r: String) -> void: got.append(r))
	check(net.steam.host_lobby(), "host_lobby refused: %s" % net.steam.status)
	for i: int in 600:
		if not got.is_empty():
			break
		await tree.process_frame
	check(not got.is_empty(), "no lobby after 10 s: %s" % net.steam.status)
	if not got.is_empty():
		check(got[0] is int and int(got[0]) != 0, "lobby failed: %s" % str(got[0]))
		check(net.is_host() and net.my_id() == 1, "Steam host should be peer 1")
	net.close()
	check_eq(net.steam.lobby_id, 0, "left the lobby on close")
	if net.name == "NetSteamTest":
		net.queue_free()
