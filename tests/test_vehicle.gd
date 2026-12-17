extends "res://tests/test_case.gd"
## M6D: the Sydney ute. Driver and passenger stay in sync; it shields its
## riders, breaks, throws them out and comes back next wave.

const SyncTest := preload("res://tests/test_sync.gd")

var _s: RefCounted


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func _press(s: RefCounted, m: Node, peer: int, on: bool) -> void:
	var i: PlayerInput = m._inputs.get(peer, PlayerInput.new())
	i.interact = on
	m._inputs[peer] = i


func test_driver_and_passenger_stay_in_sync() -> void:
	_s = SyncTest.new()
	_s.tree = tree
	var s: RefCounted = _s
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.session._set_phase("intermission", 9999.0)
		var v: CharacterBody3D = host.city.vehicle
		check(v != null, "Sydney has a vehicle")
		check(client.city.vehicle != null and client.city.vehicle.is_replica, "client has a replica vehicle")
		await s._frames(30)
		check(v.is_on_floor() or v.global_position.y < 1.0, "ute rests on the ground")
		var a: Node3D = s._player(host, 1)
		var b: Node3D = s._player(host, s._client_net.my_id())
		a.global_position = v.global_position + Vector3(2.5, 0.3, 0)
		b.global_position = v.global_position + Vector3(-2.5, 0.3, 0)
		for peer: int in [1, s._client_net.my_id()]:
			_press(s, host, peer, false)
		v.host_seats(host.players, host._inputs)
		for peer: int in [1, s._client_net.my_id()]:
			_press(s, host, peer, true)
		v.host_seats(host.players, host._inputs)
		check_eq(v.seats.slice(0, 2), [1, s._client_net.my_id()], "host drives, client rides")
		check(a.riding and b.riding, "both riding")
		var start: Vector3 = v.global_position
		var drive := PlayerInput.new()
		drive.move = Vector2(0, 1)
		drive.interact = true
		host.input_override = drive
		await s._frames(90)
		drive.move = Vector2.ZERO
		check(v.global_position.distance_to(start) > 3.0, "ute drives forward")
		check(a.global_position.distance_to(v.seat_pos(0)) < 0.05 and b.global_position.distance_to(v.seat_pos(1)) < 0.05, "riders sit in their seats")
		check(await s._wait(func() -> bool: return client.city.vehicle.seats.slice(0, 2) == [1, s._client_net.my_id()] and client.city.vehicle.global_position.distance_to(v.global_position) < 1.0), "client sees the ute and both seats")
		var cb: Node3D = s._player(client, s._client_net.my_id())
		check(await s._wait(func() -> bool: return cb.riding and cb.global_position.distance_to(v.seat_pos(1)) < 1.0), "client sees itself in the passenger seat")
		var hp: float = b.hp
		host.damage_player(s._client_net.my_id(), 40.0)
		check_near(b.hp, hp, 0.01, "rider is shielded")
		check_near(v.hp, float(v.stats["hp"]) - 40.0, 0.01, "vehicle takes the hit")
		host.damage_player(1, 1000.0)
		check(v.broken, "vehicle breaks at 0 HP")
		check(not a.riding and not b.riding and v.seats.count(0) == v.seats.size(), "everyone thrown out")
		check(await s._wait(func() -> bool: return client.city.vehicle.broken and not client.city.vehicle.visible), "client sees it broken")
		host.session.wave_index = 0
		host.session._start_wave()
		host.input_override = null
		check(not v.broken and v.global_position.distance_to(v.home.origin) < 0.01, "back at its spot next wave")
		_press(s, host, s._client_net.my_id(), false)
		v.host_seats(host.players, host._inputs)
		b.global_position = v.global_position + Vector3(2.0, 0.3, 0)
		_press(s, host, s._client_net.my_id(), true)
		v.host_seats(host.players, host._inputs)
		check_eq(v.seats[0], s._client_net.my_id(), "first free seat is the driver's")
		_press(s, host, s._client_net.my_id(), false)
		v.host_seats(host.players, host._inputs)
		_press(s, host, s._client_net.my_id(), true)
		v.host_seats(host.players, host._inputs)
		check(not b.riding and v.seats[0] == 0, "E again gets out")
	await _finish()


## The two cab seats keep their riders inside the cab (no head through the roof).
func test_cab_riders_stay_inside() -> void:
	_s = SyncTest.new()
	_s.tree = tree
	var s: RefCounted = _s
	if await s._setup():
		var host: Node = s._host_match()
		host.session._set_phase("intermission", 9999.0)
		var v: CharacterBody3D = host.city.vehicle
		var a: Node3D = s._player(host, 1)
		a.global_position = v.global_position + Vector3(2.5, 0.3, 0)
		_press(s, host, 1, false)
		v.host_seats(host.players, host._inputs)
		_press(s, host, 1, true)
		v.host_seats(host.players, host._inputs)
		await s._frames(40)
		var top: float = -INF
		for mi: Node in a._model.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			top = maxf(top, box.end.y)
		var roof: float = v.global_position.y + 1.95
		check(top < roof + 0.1, "rider's head %.2f should stay under the cab roof %.2f" % [top, roof])
	await _finish()
