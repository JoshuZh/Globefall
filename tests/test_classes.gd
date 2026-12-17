extends "res://tests/test_case.gd"
## M8: class abilities. Courier: parcel bomb (secondary), sprint burst
## (special), dodge with invulnerability; cooldowns and sync.

const SyncTest := preload("res://tests/test_sync.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func _tap(host: Node, field: String) -> void:
	var i := PlayerInput.new()
	i.yaw = 0.0
	i.set(field, true)
	host.input_override = i
	await _s._frames(2)
	host.input_override = PlayerInput.new()
	await _s._frames(1)


func test_input_flags_round_trip() -> void:
	var i := PlayerInput.new()
	i.secondary = true
	i.dodge = true
	var o: PlayerInput = PlayerInput.from_array(i.to_array())
	check(o.secondary and o.dodge and not o.special, "ability flags survive the network")


func test_courier_kit() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.session._set_phase("intermission", 9999.0)
		var p: Node3D = s._player(host, 1)
		p.position = host.city.player_spawn(0)
		p.yaw = 0.0
		await s._frames(5)
		var e: Node = host.enemies.spawn("grunt", "", Vector3.ZERO, 9999.0)
		var spot: Vector3 = preload("res://run/kit_effects.gd").throw_point(p, 16.0)
		e.global_position = spot
		var hp: float = e.hp
		await _tap(host, "secondary")
		check_eq(host.kit.bombs.size(), 1, "a parcel was thrown")
		check(await s._wait(func() -> bool: return client.kit.bombs.size() == 1), "client sees the parcel")
		await _tap(host, "secondary")
		check_eq(host.kit.bombs.size(), 1, "secondary is on cooldown")
		check(await s._wait(func() -> bool: return host.kit.bombs.is_empty(), 120), "parcel never went off")
		check(not e.active or e.hp <= hp - 39.0, "the blast missed an enemy on the spot (hp %.0f)" % e.hp)
		var sp: float = p.speed
		await _tap(host, "special")
		check_near(p.speed, sp * 1.6, 0.01, "sprint burst speeds you up")
		check(await s._wait(func() -> bool: return client.kit.st(1)["spec"] > 0.0), "client sees the special cooldown")
		check(await s._wait(func() -> bool: return is_equal_approx(p.speed, sp), 60 * 6), "sprint burst wears off")
		var start: Vector3 = p.global_position
		var di := PlayerInput.new()
		di.move = Vector2(0, 1)
		di.dodge = true
		host.input_override = di
		await s._frames(2)
		check(p.iframes > 0.0, "dodging grants invulnerability")
		var before: float = p.hp
		p.take_damage(30.0)
		check_near(p.hp, before, 0.01, "no damage while dodging")
		await s._frames(20)
		host.input_override = null
		check(p.global_position.distance_to(start) > 4.0, "dodge moved %.1f m" % p.global_position.distance_to(start))
		check(host.kit.st(1)["dodge"] > 2.0, "dodge cooldown started")
	await _finish()


func test_unlocks_follow_the_profile() -> void:
	var U := preload("res://core/unlocks.gd")
	var none: Dictionary = {}
	for c: Array in U.classes(none):
		check_eq(c[1], c[0] == "courier", "%s unlocked on a new profile" % c[0])
	var some: Dictionary = {"cities_freed": 1}
	check(U.classes(some).any(func(c: Array) -> bool: return c[0] == "boxer" and c[1]), "boxer after freeing 1 city")


func test_boxer_picked_and_synced() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		host.session._set_phase("intermission", 9999.0)
		await s._wait(func() -> bool: return client._class_sent and host._class_sent)
		await s._frames(10)  # their own first picks (Courier) land first
		client.request_class.rpc_id(1, "boxer")
		var b: Node3D = s._player(host, cid)
		check(await s._wait(func() -> bool: return b._stats.get("id", "") == "boxer"), "host did not switch the client to boxer")
		check_near(b.max_hp, 150.0, 0.01, "boxer HP")
		var cb: Node3D = s._player(client, cid)
		check(await s._wait(func() -> bool: return cb._stats.get("id", "") == "boxer" and cb._model.find_child("arm_R", true, false) != null), "client did not see its new class and model")
		host.request_class("boxer")
		host.session._set_phase("active", 9999.0)
		host.request_class("courier")
		check_eq(s._player(host, 1)._stats.get("id", ""), "boxer", "no class change mid-wave")
		host.session._set_phase("intermission", 9999.0)
		host.request_class("boxer")  # the host too
		var p: Node3D = s._player(host, 1)
		check_eq(p._stats.get("id", ""), "boxer", "host is a boxer")
		p.position = host.city.player_spawn(0)
		p.yaw = 0.0
		await s._frames(3)
		var front: Vector3 = p.global_position + Vector3(0, 0, -1.8)
		var e: Node = host.enemies.spawn("grunt", "", front, 9999.0)
		var behind: Node = host.enemies.spawn("grunt", "", p.global_position + Vector3(0, 0, 2.2), 9999.0)
		var hp: float = e.hp
		var bhp: float = behind.hp
		preload("res://run/host_actions.gd").melee(host, p, host._pistols[1])
		check(e.hp < hp, "a punch hits the enemy in front")
		check_near(behind.hp, bhp, 0.01, "a punch misses the enemy behind")
		var full: float = p.damage_mult()
		p.hp = p.max_hp * 0.5
		check_near(p.damage_mult(), full * 1.3, 0.01, "hurt boxer hits harder")
		host.kit.st(1)["spec"] = 0.0
		await _tap(host, "special")
		check_near(p.damage_buff, 1.5, 0.01, "rage")
		host.kit.st(1)["sec"] = 0.0
		var e2: Node = host.enemies.spawn("grunt", "", p.global_position + Vector3(3, 0, 0), 9999.0)
		var hp2: float = e2.hp
		await _tap(host, "secondary")
		check(not e2.active or e2.hp < hp2 - 40.0, "ground slam hits around you")
	await _finish()


func test_medic_heals_and_revives() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var cid: int = s._client_net.my_id()
		host.session._set_phase("intermission", 9999.0)
		await s._wait(func() -> bool: return host._class_sent)
		await s._frames(10)
		host.request_class("medic")
		var p: Node3D = s._player(host, 1)
		var c: Node3D = s._player(host, cid)
		check_near(p.max_hp, 70.0, 0.01, "medic HP")
		p.position = host.city.player_spawn(0)
		c.position = p.position + Vector3(2, 0, 0)
		c.hp = 20.0
		await s._frames(60)
		check(c.hp > 20.5 and c.hp < 23.5, "aura heals about 2 HP/s (got %.1f)" % c.hp)
		var before: float = p.hp
		p.hp = p.max_hp - 1.0
		await s._frames(30)
		check(p.hp <= p.max_hp - 0.99, "the aura does not heal the medic")
		host.kit.bombs.append([c.global_position, 0.05, 1, -35.0, 5.0])
		var h: float = c.hp
		await s._frames(10)
		check(c.hp >= minf(c.max_hp, h + 34.0), "heal canister heals 35")
		c.take_damage(1000.0)
		check(c.downed, "client downed")
		host.kit.st(1)["spec"] = 0.0
		await _tap(host, "special")
		check(not c.downed and c.hp > 0.0, "revive pulse brings them back")
	await _finish()


func test_ultimate_volley_hits_nearby_enemies() -> void:
	var o: PlayerInput = PlayerInput.from_array((func() -> PlayerInput:
		var i := PlayerInput.new()
		i.ult = true
		return i).call().to_array())
	check(o.ult and not o.dodge, "ultimate flag survives the network")
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.session._set_phase("intermission", 9999.0)
		var p: Node3D = s._player(host, 1)
		p.position = host.city.player_spawn(0)
		await s._frames(5)
		var list: Array = []
		for i: int in 3:
			var e: Node = host.enemies.spawn("grunt", "", Vector3.ZERO, 9999.0)
			e.global_position = p.global_position + Vector3(4.0 + i * 3.0, 0, 2.0)
			list.append(e)
		await _tap(host, "ult")
		check_eq(host.kit.bombs.size(), 3, "one strike per nearby enemy")
		check(await s._wait(func() -> bool: return client.kit.st(1)["ult"] > 0.0), "client sees the ultimate cooldown")
		check(await s._wait(func() -> bool: return host.kit.bombs.is_empty(), 120), "strikes never landed")
		for e: Node in list:
			check(not e.active or e.hp < e.max_hp, "a strike missed an enemy")
	await _finish()
