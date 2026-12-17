extends "res://tests/test_case.gd"
## Cash, shop and crates in co-op over ENet loopback (host-authoritative).

const SyncTest := preload("res://tests/test_sync.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func test_kill_cash_goes_to_killer() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		host.session.timer = 999.0
		var cid: int = s._client_net.my_id()
		var e: Node = host.enemies.spawn("brute", "", Vector3(0, 0.1, -12), 10.0)
		host.enemies.hit(e, 50.0, cid)
		check_eq(s._player(host, cid).cash, 12, "brute $10 + Courier 20%")
		check_eq(s._player(host, 1).cash, 0, "host got cash for client kill")
		var cv: Node = s._player(s._client_match(), cid)
		check(await s._wait(func() -> bool: return cv.cash == 12), "client cash not synced")
	await _finish()


func test_client_buys_from_quartermaster() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		var me: Node3D = s._player(host, cid)
		host.session._set_phase("intermission", 999.0)
		me.cash = 1000
		check(await s._wait(func() -> bool: return client.economy.offers.size() == 3), "client got no offers")
		var id: String = client.economy.offers[0]
		var price: int = host.economy.loot.price(id)
		client.economy.request_buy.rpc_id(1, 0)
		await s._frames(20)
		check_eq(me.cash, 1000, "bought while away from the Quartermaster")
		me.position = host.economy.shop_pos + Vector3(1, 0, 0)
		client.economy.request_buy.rpc_id(1, 0)
		check(await s._wait(func() -> bool: return host.economy.inventory(cid).has(id)), "host did not grant item")
		check_eq(me.cash, 1000 - price, "price charged")
		check(await s._wait(func() -> bool: return client.economy.inventory(cid).has(id)), "client luggage not synced")
		check(await s._wait(func() -> bool: return client.economy.offers[0] == ""), "offer not marked sold")
		client.economy.request_buy.rpc_id(1, 0)
		await s._frames(20)
		check_eq(me.cash, 1000 - price, "sold-out offer bought twice")
	await _finish()


func test_client_crate_rolls_on_host_and_shows_on_client() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		var me: Node3D = s._player(host, cid)
		host.session._set_phase("intermission", 999.0)
		me.cash = 60
		me.position = host.economy.shop_pos + Vector3(1, 0, 0)
		var seen: Array = []
		client.economy.crate_opened.connect(func(r: Dictionary) -> void: seen.append(r))
		client.economy.request_crate.rpc_id(1)
		check(await s._wait(func() -> bool: return not seen.is_empty()), "client never saw the crate")
		check_eq(me.cash, 0, "crate price")
		if not seen.is_empty():
			check(host.economy.inventory(cid).has(seen[0]["item"]), "host luggage lacks the crate item")
			check_eq((seen[0]["strip"] as Array).size(), 24, "scanner strip size")
		client.economy.request_crate.rpc_id(1)
		await s._frames(20)
		check_eq(seen.size(), 1, "crate opened with no cash")
	await _finish()


func test_items_change_stats_and_red_button() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var p: Node3D = s._player(host, 1)
		host.session.timer = 999.0
		host.economy.grant(1, "glass_crown")
		check_near(p.max_hp, 50.0, 0.01, "Glass Crown halves HP")
		check_near(p.damage_mult(), 1.8, 0.001, "Glass Crown damage")
		host.economy.grant(1, "second_sunrise")
		p.take_damage(9999.0)
		check(p.is_standing() and absf(p.hp - 15.0) < 0.01, "Second Sunrise did not save")
		p.take_damage(9999.0)
		check(p.downed, "Second Sunrise worked twice")
		p.revive_up(1.0)
		var doom0: float = host.session.doom.value
		host.session.doom.value = 20.0
		host.economy.grant(1, "borrowed_time")
		check_near(host.session.doom.value, 10.0, 0.01, "Borrowed Time")
		host.economy.grant(1, "red_button")
		for i: int in 3:
			host.enemies.spawn("grunt", "", p.position + Vector3(4 + i, 0.1, 0), 40.0)
		host.economy.use_item(1)
		check_eq(host.enemies.live_count(), 0, "Red Button left enemies")
		host.enemies.spawn("grunt", "", p.position + Vector3(4, 0.1, 0), 40.0)
		host.economy.use_item(1)
		check_eq(host.enemies.live_count(), 1, "Red Button used twice in one city")
		host.session.doom.value = doom0
	await _finish()
