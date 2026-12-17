extends "res://tests/test_case.gd"
## M6E: luggage slots, the plane's carousel and lockers, souvenirs.
## No item may be duplicated or vanish: every copy is in a bag, on the
## carousel, in a locker or sold for cash.

const SyncTest := preload("res://tests/test_sync.gd")
const Modifiers := preload("res://run/modifiers.gd")
const Inventory := preload("res://run/inventory.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	Modifiers.fx = {}
	await _s._teardown()


func _ids(econ: Node, n: int) -> Array:
	var out: Array = []
	for id: String in econ.items_data["items"]:
		if not econ.item(id).get("unique", false) and not econ.item(id).get("effects", {}).has("doom_now"):
			out.append(id)
	return out.slice(0, n)


## Copies of every item across bags, the carousel and lockers.
func _census(econ: Node, peers: Array) -> Dictionary:
	var c: Dictionary = {}
	for peer: int in peers:
		for id: String in econ.inventory(peer).counts:
			c[id] = int(c.get(id, 0)) + int(econ.inventory(peer).counts[id])
		for id: String in econ.luggage.lockers.get(peer, []):
			c[id] = int(c.get(id, 0)) + 1
	for e: Array in econ.luggage.carousel:
		c[e[0]] = int(c.get(e[0], 0)) + 1
	return c


func test_full_bag_swap_or_sell() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		host.session._set_phase("intermission", 9999.0)
		var econ: Node = host.economy
		var ids: Array = _ids(econ, 10)
		var p: Node3D = s._player(host, 1)
		for i: int in 8:
			econ.grant(1, ids[i], false)
		econ.grant(1, ids[8], false)
		check_eq(econ.inventory(1).counts.size(), 8, "still 8 types")
		check(econ.luggage.pending.has(1), "the 9th waits for a choice")
		p.cash = 0
		econ.luggage.request_swap(2)
		check(not econ.inventory(1).has(ids[2]) and econ.inventory(1).has(ids[8]), "slot 3 swapped for the new item")
		check_eq(p.cash, int(econ.loot.price(ids[2]) * 0.5), "the old one is sold")
		check(not econ.luggage.pending.has(1), "choice done")
		econ.grant(1, ids[9], false)
		econ.luggage.request_swap(-1)
		check(not econ.inventory(1).has(ids[9]), "0 sells the new one")
		econ.grant(1, ids[9], false)
		econ.luggage.step(25.0)
		check(not econ.luggage.pending.has(1) and not econ.inventory(1).has(ids[9]), "no choice in time: sold")
		econ.luggage.request_swap(0)
		check_eq(econ.inventory(1).counts.size(), 8, "a swap with nothing pending does nothing")
	await _finish()


func test_trading_never_duplicates_or_loses_items() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		var econ: Node = host.economy
		var lug: Node = econ.luggage
		host.session._set_phase("globe", 9999.0)
		var a: Node3D = s._player(host, 1)
		var b: Node3D = s._player(host, cid)
		var ids: Array = _ids(econ, 9)
		econ.grant(1, ids[0], false)
		econ.grant(1, ids[0], false)
		econ.grant(1, ids[1], false)
		for i: int in range(1, 9):
			econ.grant(cid, ids[i], false)  # the client's bag is full
		var before: Dictionary = _census(econ, [1, cid])
		a.global_position = host.run.plane.spot("locker") + Vector3(0, 0.1, 0)
		lug.request_put(0)
		check(lug.carousel.is_empty(), "cannot use the carousel from the locker")
		a.global_position = host.run.plane.spot("carousel") + Vector3(0, 0.1, 0)
		b.global_position = host.run.plane.spot("carousel") + Vector3(1, 0.1, 0)
		lug.request_put(0)
		lug.request_put(7)
		lug.request_take(5)
		check_eq(lug.carousel.size(), 1, "one copy on the carousel; bad indices ignored")
		check_eq(econ.inventory(1).counts[ids[0]], 1, "one copy left the bag")
		check_eq(_census(econ, [1, cid]), before, "put keeps every copy")
		check(await s._wait(func() -> bool: return client.economy.luggage.carousel.size() == 1), "client sees the carousel")
		lug.call("request_take", 0)  # the host takes it back (as sender 1)
		check(lug.carousel.is_empty() and econ.inventory(1).counts[ids[0]] == 2, "took it back")
		check_eq(_census(econ, [1, cid]), before, "take keeps every copy")
		lug.request_put(0)
		client.economy.luggage.request_take.rpc_id(1, 0)
		await s._frames(10)
		check_eq(lug.carousel.size(), 1, "a full bag cannot take: the item stays")
		check_eq(_census(econ, [1, cid]), before, "a failed take keeps every copy")
		client.economy.luggage.request_put.rpc_id(1, 7)
		client.economy.luggage.request_take.rpc_id(1, 0)
		await s._frames(10)
		check(econ.inventory(cid).has(ids[0]), "client traded: its slot 8 out, the host's item in")
		check_eq(_census(econ, [1, cid]), before, "trading keeps every copy")
		check(await s._wait(func() -> bool: return client.economy.inventory(cid).has(ids[0])), "client bag mirror updated")
		a.global_position = host.run.plane.spot("locker") + Vector3(0, 0.1, 0)
		for i: int in 5:
			lug.request_locker(0, true)
		check_eq(lug.lockers[1].size(), 2, "the locker holds what the bag had (2 copies here)")
		lug.request_locker(9, false)
		lug.request_locker(0, false)
		check_eq(lug.lockers[1].size(), 1, "one taken back")
		check_eq(_census(econ, [1, cid]), before, "lockers keep every copy")
		host.session._set_phase("intermission", 9999.0)
		lug.request_locker(0, false)
		check_eq(lug.lockers[1].size(), 1, "lockers only on the plane")
	await _finish()


func test_souvenirs_and_light_packer() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var econ: Node = host.economy
		var p: Node3D = s._player(host, 1)
		var ric: float = float(p.items.get("ricochet", 0.0))
		econ.luggage.add_souvenir("sydney", "B")
		econ.luggage.add_souvenir("sydney", "S")
		check_eq(econ.luggage.souvenirs.size(), 1, "one souvenir per city")
		check_near(float(p.items.get("ricochet", 0.0)), ric + 1.0, 0.01, "Boomerang: one more bounce")
		check_eq(econ.inventory(1).counts.size(), 0, "souvenirs take no slot")
		econ.luggage.add_souvenir("washington", "S")
		check_near(float(p.items.get("slide_shock", 0.0)), 45.0, 0.01, "S photocard: stronger Gavel")
		check(await s._wait(func() -> bool: return client.economy.luggage.souvenirs.size() == 2), "client sees souvenirs")
		Modifiers.fx = Modifiers.combine([{"effects": {"item_slots_add": -2, "stack_mult": 1.5}}])
		check_eq(econ.inventory(1).slots, 6, "Light Packer: 6 types")
		var inv: RefCounted = Inventory.new(6)
		inv.counts = {"x": 3}
		check_near(float(inv.totals({"x": {"effects": {"damage_pct": 0.1}}}, 1.5)["damage_pct"]), 0.1 * (1.0 + 2.0 * 1.5), 0.0001, "stacks 50% stronger")
	await _finish()
