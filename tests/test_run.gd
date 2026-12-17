extends "res://tests/test_case.gd"
## M6: run structure (3 cities, globe vote, run complete), Tokyo and
## Washington (maps, bosses, weather), ghost markers, versioned saves.

const SyncTest := preload("res://tests/test_sync.gd")
const SaveGame := preload("res://core/save_game.gd")
const Director := preload("res://run/director.gd")
const GameData := preload("res://core/game_data.gd")
const SAVE: String = "user://test_m6_run.json"
const PROFILE: String = "user://test_m6_profile.json"

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func _quiet(host: Node) -> void:
	host.session._set_phase("intermission", 9999.0)
	await _s._frames(3)


func test_saves_are_versioned() -> void:
	SaveGame.erase(SAVE)
	check(SaveGame.load_run(SAVE).is_empty(), "no save reads as empty")
	check(SaveGame.save_run(SAVE, {"route": ["sydney", "tokyo"], "grades": ["S", "B"], "doom": 22.5}), "save failed")
	var d: Dictionary = SaveGame.load_run(SAVE)
	check_eq(int(d.get("version", 0)), SaveGame.VERSION, "version written")
	check_eq(d.get("route"), ["sydney", "tokyo"], "route round trip")
	check_near(float(d.get("doom", 0)), 22.5, 0.001, "doom round trip")
	check_eq(SaveGame.migrate({"doom": 3.0})["route"], ["sydney"], "version 0 upgraded")
	check(SaveGame.migrate({"version": SaveGame.VERSION + 1, "route": ["x"]}).is_empty(), "future version refused")
	var f: FileAccess = FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	check(SaveGame.load_run(SAVE).is_empty(), "corrupt save reads as empty")
	SaveGame.erase(SAVE)
	SaveGame.erase(PROFILE)
	SaveGame.record_run(["sydney", "tokyo", "washington"], ["A", "S", "C"], PROFILE)
	SaveGame.record_run(["sydney", "washington", "tokyo"], ["S", "B", "B"], PROFILE)
	var p: Dictionary = SaveGame.load_profile(PROFILE)
	check_eq(p["runs_completed"], 2, "runs completed")
	check_eq(p["cities_freed"], 6, "cities freed")
	check_eq(p["best_grades"], {"sydney": "S", "tokyo": "S", "washington": "B"}, "best grades kept")
	SaveGame.erase(PROFILE)


func test_three_city_run_completes() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.run.save_path = SAVE
		var profile_before: int = SaveGame.load_profile()["runs_completed"]
		for i: int in 3:
			var city_id: String = host.city.id
			host.session.wave_index = host.session.wave_count() - 1
			host.session._set_phase("intermission", 0.0)
			check(await s._wait(func() -> bool: return host.city.boss.active), "%s boss never came" % city_id)
			host.city.boss.hit(999999.0, "vent")
			host.city.boss.deactivate()
			host.session.on_boss_dead()
			check(await s._wait(func() -> bool: return host.session.phase == "liberation"), "%s not liberated" % city_id)
			host.session.timer = 0.0
			check(await s._wait(func() -> bool: return host.session.phase == "photocard"), "no photocard in %s" % city_id)
			host.session.timer = 0.0
			if i < 2:
				check(await s._wait(func() -> bool: return client.session.phase == "globe"), "no globe after %s" % city_id)
				check(not client.run.options.has(city_id), "freed city offered again")
				host.session.timer = 0.0
				check(await s._wait(func() -> bool: return host.session.phase == "flight"), "no take-off from %s" % city_id)
				host.session.timer = 0.0
				check(await s._wait(func() -> bool: return client.city.id != city_id and client.session.phase == "intermission"), "did not leave %s" % city_id)
		check(await s._wait(func() -> bool: return client.session.phase == "victory" and client.run.grades.size() == 3), "run did not complete")
		check_eq(host.run.route.size(), 3, "three cities")
		check_eq(host.run.route.duplicate().filter(func(c: String) -> bool: return host.run.route.count(c) == 1).size(), 3, "no city twice")
		check_eq(SaveGame.load_profile()["runs_completed"], profile_before + 1, "profile counts the run")
		check(not FileAccess.file_exists(SAVE), "run save cleared at the end")
		host.session.timer = 0.0
		check(await s._wait(func() -> bool: return client.city.id == "sydney" and client.session.phase == "intermission" and client.run.route.size() == 1), "new run did not start in Sydney")
	await _finish()


func test_new_cities_reachable() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _quiet(host)
		for id: String in ["tokyo", "washington"]:
			host.change_city(id)
			await s._frames(30)
			var nav: RID = host.get_world_3d().navigation_map
			var home: Vector3 = host.city.player_spawn(0)
			var spots: Array = host.city.layout["spawn_points"].map(func(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2]))
			spots.append(host.city.set_scene.get_node("BossSpawn").global_position)
			spots.append(host.economy.shop_pos)
			for p: Vector3 in spots + host.city.civilians.spots:
				check(Director.reachable(nav, Director.snap(nav, p), home), "%s: cannot walk from the spawn to %s" % [id, str(p)])
			check(host.city.in_safe_zone(home), "%s spawn not in its safe zone" % id)
	await _finish()


func test_bosses_gimmicks_and_weak_points() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _quiet(host)
		for id: String in ["sydney", "tokyo", "washington"]:
			host.change_city(id)
			await s._frames(2)
			var boss: Node = host.city.boss
			boss.activate(Vector3(0, 0.3, -54), 1000.0)
			await s._frames(3)
			var vent: Node3D = boss.get_node("Vent0")
			var out: Vector3 = vent.global_position + (vent.global_position - boss.global_position) * Vector3(1, 0, 1).normalized() * 6.0
			var q := PhysicsRayQueryParameters3D.create(out, vent.global_position, 4)
			var hit: Dictionary = host.get_world_3d().direct_space_state.intersect_ray(q)
			check(not hit.is_empty() and hit["collider"] == vent, "%s: a shot at the weak point hits the body first" % id)
			boss.deactivate()
		host.change_city("tokyo")
		await s._frames(2)
		var k: Node = host.city.boss
		var crews: Array = []
		k.call_crew = func(c: Dictionary) -> void: crews.append(c)
		k.activate(Vector3(0, 0.3, -54), 1000.0)
		k.hit(1000.0 * 0.3 / 0.35, "body")
		check_eq(crews.size(), 1, "Kurogane splits once at 70%")
		check_eq(int(crews[0].get("drone", 0)), 2, "two drones break off")
		check(await s._wait(func() -> bool: return not k._drones[0].visible and k._drones[2].visible, 30), "split drones leave his body")
		host.change_city("washington")
		await s._frames(2)
		var g: Node = host.city.boss
		var buys: Array = []
		g.call_crew = func(c: Dictionary) -> void: buys.append(c)
		g.activate(Vector3(0, 0.3, -54), 1000.0)
		for i: int in 20 * 60:
			g.step(1.0 / 60.0, [])
		check_eq(buys.size(), 0, "no buy before the bell finishes")
		check(g.ringing > 0.0 and g.vents_open(), "bell rings and opens the lamp")
		g.hit(10.0, "vent")
		check_eq(g.ringing, 0.0, "lamp hit cancels the purchase")
		for i: int in 22 * 60:
			g.step(1.0 / 60.0, [])
		check_eq(buys.size(), 1, "a full ring buys a squad")
		check_eq([int(buys[0].get("grunt", 0)), int(buys[0].get("shooter", 0))], [2, 2], "the squad")
		check(g.encode().size() == 9, "bell state synced")
	await _finish()


func test_weather_typhoon_and_lightning() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _quiet(host)
		host.change_city("tokyo")
		await s._frames(2)
		var w: Node = host.city.field_weather
		check_eq(w.kind(), "typhoon", "Tokyo has a typhoon")
		var p: CharacterBody3D = s._player(host, 1)
		p.global_position = Vector3(0, 0.1, 20)
		var start: Vector3 = p.global_position
		for i: int in int((12.0 + 1.5 + 3.0) * 60.0) + 2:
			w.host_step(1.0 / 60.0, [p], host.enemies)
		var moved: float = Vector2(p.global_position.x - start.x, p.global_position.z - start.z).length()
		check(moved > 10.0, "gust pushed the player only %.1f m" % moved)
		host.change_city("washington")
		await s._frames(2)
		w = host.city.field_weather
		check_eq(w.kind(), "thunderstorm", "Washington has a thunderstorm")
		var hurt: Array = []
		w.damage_player = func(peer: int, amount: float) -> void: hurt.append([peer, amount])
		p.global_position = Vector3(0, 0.1, 20)
		for i: int in int(9.0 * 60.0) + 2:
			w.host_step(1.0 / 60.0, [p], host.enemies)
		check(w.strike_t > 0.0 and w.status() != "", "lightning warns first")
		p.global_position += Vector3(8, 0, 0)  # step off the ring
		for i: int in int(1.7 * 60.0):
			w.host_step(1.0 / 60.0, [p], host.enemies)
		check(hurt.is_empty(), "dodged strike still hurt")
		for i: int in int(10.7 * 60.0):
			w.host_step(1.0 / 60.0, [p], host.enemies)
		check_eq(hurt.size(), 1, "standing still gets struck")
		check(w.encode().size() == 4, "weather synced")
	await _finish()


func test_ghost_marker() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		await _quiet(host)
		var cid: int = s._client_net.my_id()
		var p: Node3D = s._player(host, cid)
		p.cash = 100
		p.progression.xp = 40.0
		p.xp = 40.0
		var at: Vector3 = Vector3(10, 0.1, 30)
		p.global_position = at
		host.city.ghosts.drop(p)
		p.global_position = Vector3(30, 0.1, 30)
		check_eq(p.cash, 75, "25% of cash left in the ghost")
		check_near(p.progression.xp, 30.0, 0.01, "25% of XP left in the ghost")
		check(await s._wait(func() -> bool: return client.city.ghosts.count() == 1), "client does not see the ghost")
		p.global_position = Vector3(30, 0.1, 30)
		host.city.ghosts.step(host.players)
		check_eq(host.city.ghosts.count(), 1, "ghost taken from afar")
		var other: Node3D = s._player(host, 1)
		other.global_position = at
		host.city.ghosts.step(host.players)
		check_eq(host.city.ghosts.count(), 1, "someone else took the ghost")
		other.global_position = Vector3(-20, 0.1, 40)
		p.global_position = at
		host.city.ghosts.step(host.players)
		check_eq(host.city.ghosts.count(), 0, "ghost not recovered")
		check_eq(p.cash, 75 + 13, "half the cash back")
		check_near(p.progression.xp, 35.0, 0.01, "half the XP back")
		check(await s._wait(func() -> bool: return client.city.ghosts.count() == 0), "client still sees the ghost")
	await _finish()


func test_resume_saved_run() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _quiet(host)
		host.run.save_path = SAVE
		var saved: Dictionary = {"version": 1, "route": ["sydney", "tokyo"], "grades": ["A", "S"], "doom": 33.0, "second_winds": 1,
			"players": [{"level": 4, "xp": 12.0, "cash": 210, "items": []}]}
		host.resume = saved
		host.run.setup(host)
		var p: Node = s._player(host, 1)
		host.run.on_player_added(p)
		host.run.after_ready()
		check_eq(p.level, 4, "level restored")
		check_eq(p.cash, 210, "cash restored")
		check_near(host.session.doom.value, 33.0, 0.01, "Doom restored")
		check_eq(host.session.second_winds, 1, "Second Winds restored")
		check_eq(host.session.phase, "globe", "resumed run opens on the globe")
		check_eq(host.run.options, ["washington"], "only the unfreed city is offered")
		SaveGame.erase(SAVE)
	await _finish()


# ---- M6A: plane hub, routes, hull, flight events ----

const Routes := preload("res://run/routes.gd")
const SeededRng := preload("res://core/rng.gd")


func test_every_seeded_map_has_an_open_route() -> void:
	var cfg: Dictionary = GameData.load_json("run.json")
	cfg["pool"] = ["sydney", "tokyo", "washington", "pyongyang", "london"]
	cfg["pins"]["pyongyang"] = [39.0, 125.7]
	cfg["pins"]["london"] = [51.5, -0.1]
	cfg["finale"] = "london"
	cfg["closure_chance"] = 1.0
	var closed_seen: int = 0
	var locked_seen: int = 0
	for seed: int in 500:
		var rng: SeededRng = SeededRng.new(seed)
		var hull: float = [100.0, 25.0, 0.0][seed % 3]
		var visited: Array = ["sydney"] if seed % 2 == 0 else ["sydney", "tokyo", "pyongyang", "london"]
		var l: Array = Routes.legs(cfg, str(visited.back()), visited, hull, rng)
		if Routes.open_ids(l).is_empty():
			check(false, "seed %d hull %d: no open route" % [seed, hull])
			return
		for x: Dictionary in l:
			check(not (x["id"] == "london" and str(x["why"]).contains(" over ")), "the finale was closed by a storm")
			closed_seen += 1 if str(x["why"]).contains(" over ") else 0
			locked_seen += 1 if str(x["why"]).begins_with("Too far") else 0
	check(closed_seen > 100, "storms never closed a city")
	check(locked_seen > 50, "a damaged plane never lost a long leg")
	var last: Array = Routes.legs(cfg, "sydney", ["sydney", "tokyo", "pyongyang", "london"], 0.0, SeededRng.new(3))
	check_eq(Routes.open_ids(last), ["washington"], "the only city left is always open")
	check_near(Routes.km([-33.9, 151.2], [35.7, 139.7]), 7820.0, 60.0, "Sydney-Tokyo distance")


func test_hull_repair_and_emergency_landing() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		await _quiet(host)
		var plane: Node3D = host.run.plane
		var doom0: float = host.session.doom.value
		plane.damage(250.0)
		check_eq(plane.landings, 1, "landing at 0 hull")
		check_near(plane.hull, 30.0, 0.01, "hull patched to 30")
		check_near(host.session.doom.value, doom0 + 5.0, 0.01, "Doom +5% on landing")
		var p: Node3D = s._player(host, 1)
		var input := PlayerInput.new()
		input.interact = true
		p.cash = 5
		p.global_position = plane.spot("repair_cash")
		for i: int in 120:
			plane.repair_step(1.0 / 60.0, host.players, {1: input})
		check_eq(p.cash, 0, "paid repair spends cash")
		check_near(plane.hull, 35.0, 1.01, "1 cash per point, stops when broke")
		var doom1: float = host.session.doom.value
		p.global_position = plane.spot("repair_free")
		for i: int in 600:
			plane.repair_step(1.0 / 60.0, host.players, {1: input})
		check_near(plane.hull, 100.0, 0.01, "free repair to full")
		check_near(host.session.doom.value - doom1, 65.0 * 0.08, 0.1, "free repair costs Doom")
	await _finish()


func test_plane_hub_and_flight_events() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		await _quiet(host)
		var plane: Node3D = host.run.plane
		await s._frames(20)
		var nav: RID = host.get_world_3d().navigation_map
		var start: Vector3 = Director.snap(nav, plane.spawn_point(0))
		check(start.distance_to(plane.spawn_point(0)) < 1.5, "no navmesh on the plane")
		for name: String in ["map_table", "repair_cash", "repair_free", "carousel", "locker"]:
			check(Director.reachable(nav, Director.snap(nav, plane.spot(name)), start), "cannot walk to the %s" % name)
		for a: Vector3 in plane.spots("fires") + plane.spots("pirates"):
			check(Director.reachable(nav, Director.snap(nav, a), start), "cannot walk to %s" % str(a))
		host.run.legs = [{"id": "tokyo", "km": 7820.0, "open": true, "why": ""}]
		host.run.options = ["tokyo"]
		host.run.cfg["events"]["chance"] = 1.0
		host.session._set_phase("globe", 30.0)
		var ev: Node = host.run.events
		var kinds: Dictionary = {}
		for i: int in 40:
			host.enemies.clear()
			host.session._set_phase("globe", 30.0)
			host.run._take_off("tokyo")
			kinds[ev.kind] = true
			ev._end(host, "")
		check_eq(kinds.size(), 4, "all four events roll")
		host.enemies.clear()
		host.session._set_phase("globe", 30.0)
		for i: int in 200:
			host.run._take_off("tokyo")
			if ev.kind == "fire":
				break
			ev._end(host, "")
			host.enemies.clear()
		check(await s._wait(func() -> bool: return client.run.events.kind == "fire" and client.run.events.points.size() >= 2), "client does not see the fire")
		var hull0: float = plane.hull
		await s._frames(60)
		check(plane.hull < hull0, "burning engine does not hurt the hull")
		var p: Node3D = s._player(host, 1)
		for i: int in ev.points.size():
			ev.progress[i] = ev.HOLD
		await s._frames(3)
		check(not ev.active(), "fire event did not end when all fires were out")
		check(await s._wait(func() -> bool: return client.session.phase == "intermission" and client.city.id == "tokyo"), "did not land after the event")
		check(p.global_position.distance_to(host.city.player_spawn(0)) < 6.0, "players left on the plane after landing")
	await _finish()


func test_every_city_enemy_type_is_known() -> void:
	var known: Array = preload("res://run/enemy_manager.gd").TYPES
	var cities: Dictionary = GameData.load_json("cities.json")
	for id: String in cities:
		for w: Dictionary in cities[id].get("waves", []):
			for t: String in w.get("mix", {}):
				check(known.has(t), "%s wave uses unknown enemy %s" % [id, t])
		for b: Dictionary in cities[id].get("boss", {}).values():
			for key: String in ["crew", "buy"]:
				for t: String in b.get(key, {}):
					check(known.has(t), "%s boss %s uses unknown enemy %s" % [id, key, t])
