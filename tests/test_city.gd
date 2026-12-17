extends "res://tests/test_case.gd"
## Sydney start to finish in co-op (M5): boss, civilians, roo, heatwave,
## liberation and the photocard, host + client over ENet loopback.

const SyncTest := preload("res://tests/test_sync.gd")
const PhotoGrade := preload("res://run/photo_grade.gd")
const GameData := preload("res://core/game_data.gd")
const Heat := preload("res://combat/heat.gd")
const SaveGame := preload("res://core/save_game.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


## Jump the host straight to the start of wave `index`.
func _start_wave(host: Node, index: int) -> void:
	host.session.wave_index = index
	host.session._set_phase("intermission", 0.0)
	await _s._frames(3)


func test_photo_grades() -> void:
	var grades: Array = GameData.load_json("cities.json")["sydney"]["grades"]
	check_eq(PhotoGrade.grade(7.0, 10.0, grades), "S", "fast and calm")
	check_eq(PhotoGrade.grade(7.0, 30.0, grades), "A", "fast but Doom 30")
	check_eq(PhotoGrade.grade(14.0, 10.0, grades), "B", "slow")
	check_eq(PhotoGrade.grade(30.0, 80.0, grades), "C", "slow and doomed")


func test_heatwave_jams_gun() -> void:
	var weather: Dictionary = GameData.load_json("cities.json")["sydney"]["weather"]
	var p := {"heat": 0.0, "jam": 0.0, "since_shot": 0.0}
	var shots: int = 0
	while Heat.can_fire(p) and shots < 100:
		Heat.on_shot(p, weather)
		Heat.step(p, weather, 0.25)
		shots += 1
	check_eq(shots, ceili(100.0 / float(weather["heat_per_shot"])), "shots before the gun jams (no cooling while firing)")
	Heat.step(p, weather, 2.0)
	check(Heat.can_fire(p), "still jammed after 2 s")


func test_boss_armour_vents_and_sync() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _start_wave(host, 3)
		var boss: Node = host.city.boss
		check(boss.active, "boss did not arrive in the boss wave")
		check_near(boss.max_hp, float(host.city.data["boss"]["pit_king"]["hp"]) * 1.6, 0.5, "boss HP with 2 players (+60%)")
		var hp0: float = boss.hp
		boss.hit(100.0, "body")
		check_near(hp0 - boss.hp, 35.0, 0.01, "armour")
		boss.hit(100.0, "vent")
		check_near(hp0 - boss.hp, 70.0, 0.01, "closed vent is armour")
		boss._set_state(boss.State.VENTED)
		boss.hit(100.0, "vent")
		check_near(hp0 - boss.hp, 370.0, 0.01, "open vent x3")
		var cb: Node = s._client_match().city.boss
		check(await s._wait(func() -> bool: return cb.active and absf(cb.hp - boss.hp) < 0.01), "client boss HP differs")
		check(await s._wait(func() -> bool: return cb.global_position.distance_to(boss.global_position) < 0.3), "client boss position differs")
	await _finish()


func test_boss_slam_hits_only_the_strip() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _start_wave(host, 3)
		var boss: Node = host.city.boss
		var front: Node3D = s._player(host, 1)
		var side: Node3D = s._player(host, s._client_net.my_id())
		var basis := Basis(Vector3.UP, boss.yaw)
		front.global_position = boss.global_position + basis * Vector3(0, 0, -4.0)
		side.global_position = boss.global_position + basis * Vector3(6.0, 0, -4.0)
		var hp_front: float = front.hp
		var hp_side: float = side.hp
		boss._slam(host.session.standing_players())
		check_near(hp_front - front.hp, 30.0, 0.01, "slam damage in the strip")
		check_eq(side.hp, hp_side, "slam hit outside the strip")
	await _finish()


func test_liberation_then_photocard_then_globe() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.run.save_path = "user://test_run.json"
		host.run.cfg["closure_chance"] = 0.0  # no storms: the vote below must be allowed
		await _start_wave(host, 3)
		host.session.doom.value = 10.0
		host.city.clear_time = 300.0
		var boss: Node = host.city.boss
		boss.hp = 1.0
		boss._set_state(boss.State.VENTED)
		var HitRules: GDScript = load("res://combat/hit_rules.gd")
		HitRules.resolve(host, s._player(host, 1), boss.get_node("Vent0"), 50.0, null)
		check(not boss.active, "boss still active at 0 HP")
		check(await s._wait(func() -> bool: return host.session.phase == "liberation"), "no liberation")
		check_eq(host.city.grade, "S", "grade for 5 min and Doom 10")
		check_near(host.session.doom.value, 5.0, 0.01, "Doom -5% on liberation")
		for id: int in [1, s._client_net.my_id()]:
			check_eq(host.economy.inventory(id).counts.size(), 1, "ruler crate for %d" % id)
		check(await s._wait(func() -> bool: return client.session.phase == "liberation" and client.city.grade == "S"), "client missed liberation")
		host.session.timer = 0.0
		check(await s._wait(func() -> bool: return client.session.phase == "photocard"), "client never got the photocard")
		var cp: Node = s._player(client, s._client_net.my_id())
		check(await s._wait(func() -> bool: return cp.posing), "client not posing")
		var card: Node = client.get_node("HUD/Photocard")
		check(await s._wait(func() -> bool: return card.visible and card.saved_path != ""), "photocard not shown or saved")
		host.session.timer = 0.0
		check(await s._wait(func() -> bool: return client.session.phase == "globe" and client.run.options.size() == 2), "client never saw the globe map")
		check(not card.visible and not cp.posing, "photocard still up on the globe")
		check(FileAccess.file_exists("user://test_run.json"), "run not saved on the globe")
		host.run.rules.offers.clear()  # no Emergency Order this time (Evacuation would change Doom)
		client.run.request_vote.rpc_id(1, "washington")
		check(await s._wait(func() -> bool: return host.run.votes.size() == 1), "client vote not counted")
		host.run.request_vote("washington")
		check(await s._wait(func() -> bool: return host.session.phase == "flight"), "plane did not take off")
		host.session.timer = 0.0
		check(await s._wait(func() -> bool: return client.city.id == "washington" and client.session.phase == "intermission" and client.session.wave_index == 0), "client did not fly to the voted city")
		check_eq(host.run.route, ["sydney", "washington"], "route")
		check_near(host.session.doom.value, 5.0, 0.01, "Doom carries to the next city")
		check_eq(host.economy.inventory(1).counts.size(), 1, "items carry to the next city")
		check(cp.global_position.distance_to(client.city.player_spawn(0)) < 6.0, "client not at the new spawn")
		SaveGame.erase("user://test_run.json")
	await _finish()


func test_civilians_protected_or_harmed() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _start_wave(host, 1)
		var civ: Array = host.city.civilians.live()
		check_eq(civ.size(), 3, "civilians in wave 2")
		check(await s._wait(func() -> bool: return s._client_match().city.civilians._people.size() == 3), "client sees no civilians")
		var shooter: Node3D = s._player(host, 1)
		var hp0: float = shooter.hp
		var doom0: float = host.session.doom.value
		var HitRules: GDScript = load("res://combat/hit_rules.gd")
		HitRules.resolve(host, shooter, civ[0], 12.0, null)
		HitRules.resolve(host, shooter, civ[0], 12.0, null)
		check_near(hp0 - shooter.hp, 10.0, 0.01, "two aimed hits cost 5 HP each")
		check(shooter.outrage > 19.0, "no Public Outrage")
		check_near(shooter.damage_mult(), 0.85, 0.001, "outrage -15% damage")
		check_near(host.session.doom.value - doom0, 3.0, 0.01, "Doom +3% once per outrage")
		check_eq(civ[0].get_meta("hp"), 60.0, "players hurt a civilian")
		host.hurt(civ[1], 10.0)
		check_eq(civ[1].get_meta("hp"), 50.0, "enemy attack on civilian")
		host.session._queue.clear()
		host.session.markers.clear()
		host.enemies.clear()
		check(await s._wait(func() -> bool: return host.session.phase == "intermission"), "wave did not end")
		for id: int in [1, s._client_net.my_id()]:
			check_eq(host.economy.inventory(id).counts.size(), 1, "rescue crate for %d" % id)
		check_eq(host.city.civilians._people.size(), 0, "civilians not cleared")
	await _finish()


func test_client_hires_a_roo_that_boxes() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var cid: int = s._client_net.my_id()
		var me: Node3D = s._player(host, cid)
		host.session._set_phase("intermission", 999.0)
		me.cash = 100
		me.global_position = host.city.allies.keeper_pos + Vector3(1, 0, 0)
		await s._frames(5)
		client.city.allies.request_roo.rpc_id(1)
		check(await s._wait(func() -> bool: return host.city.allies.has_roo(cid)), "no roo on host")
		check_eq(me.cash, 10, "roo price")
		check(await s._wait(func() -> bool: return client.city.allies.has_roo(cid)), "no roo on client")
		client.city.allies.request_roo.rpc_id(1)
		await s._frames(20)
		check_eq(me.cash, 10, "second roo bought")
		var e: Node = host.enemies.spawn("brute", "", me.global_position + Vector3(4, 0.1, 0), 500.0)
		check(await s._wait(func() -> bool: return e.hp < 500.0), "roo never punched")
		host.enemies.hit(e, 9999.0, 0)
		var far: Node = host.enemies.spawn("brute", "", me.global_position + Vector3(16, 0.1, 0), 500.0)
		check(await s._wait(func() -> bool: return far.hp < 470.0, 60 * 6), "roo never hunted a far enemy (hp %.0f)" % far.hp)
	await _finish()
