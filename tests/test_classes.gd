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
