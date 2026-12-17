extends "res://tests/test_case.gd"
## M6B: destructible landmarks, ruler taunts, plane news, end-of-run awards.
## Each must show the same on host and client.

const SyncTest := preload("res://tests/test_sync.gd")
const HitRules := preload("res://combat/hit_rules.gd")
const Landmarks := preload("res://run/landmarks.gd")
const GameData := preload("res://core/game_data.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	await _s._teardown()


func test_landmark_falls_hurts_and_costs_a_grade() -> void:
	check_eq(Landmarks.lower("S", 1), "A", "one grade down")
	check_eq(Landmarks.lower("B", 5), "C", "never below C")
	for id: String in ["sydney", "tokyo", "washington"]:
		check_eq((GameData.load_json("maps/%s.json" % id).get("landmarks", []) as Array).size(), 3, "%s has 3 landmarks" % id)
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.session._set_phase("active", 9999.0)
		await s._frames(3)
		var lm: Node3D = host.city.landmarks
		var at: Vector3 = lm.impact(1)
		var e: Node = host.enemies.spawn("brute", "", at, 9999.0)
		var p: Node3D = s._player(host, 1)
		var support: Node = lm.get_node("Support1")
		HitRules.resolve(host, p, support, 50.0, null)
		check(not lm.broken[1], "support broke from one shot")
		HitRules.resolve(host, p, support, 500.0, null)
		check(lm.broken[1], "support did not break")
		check_near(e.hp, 9999.0 - float(lm.list[1]["damage"]), 0.5, "the falling landmark hits enemies where it lands")
		check_eq(host.run.story.stats[1].get("landmarks", 0), 1, "landmark counted for the shooter")
		check(await s._wait(func() -> bool: return client.city.landmarks.broken[1]), "client did not see the fall")
		await s._frames(70)
		check(absf(client.city.landmarks._pivots[1].basis.get_euler().length()) > 1.2, "client landmark did not topple")
		lm.hit(1, 500.0, 1, host)
		check_eq(lm.broken_count(), 1, "a fallen landmark breaks twice")
		check_eq(host.run.story.stats[1].get("landmarks", 0), 1, "a fallen landmark counted twice")
		var boss: Node = host.city.boss
		boss.activate(lm.impact(2), 1000.0)
		HitRules.resolve(host, p, lm.get_node("Support2"), 9999.0, null)
		check_near(boss.hp, 1000.0 - float(lm.list[2]["damage"]), 0.5, "landmark ignores the ruler's armour")
		host.session.reset_run()
		check(await s._wait(func() -> bool: return client.city.landmarks.broken_count() == 0), "landmarks not rebuilt for a new run")
	await _finish()


func test_taunts_sync_and_never_repeat() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var story: Node = host.run.story
		var seen: Dictionary = {}
		for i: int in 10:
			var v: int = story.version
			story.say(host, "wave")
			if story.version != v:
				check(not seen.has(story.taunt), "taunt repeated: %s" % story.taunt)
				seen[story.taunt] = true
		check_eq(seen.size(), 4, "every wave line once, then silence")
		story.taunt = ""
		story._used.clear()
		host.session.wave_index = 0
		host.session._set_phase("intermission", 0.0)
		check(await s._wait(func() -> bool: return client.run.story.taunt.begins_with("GIDEON ROOK")), "client did not get the wave taunt")
		var p: Node3D = s._player(host, s._client_net.my_id())
		p.hp = 0.0
		p.downed = true
		check(await s._wait(func() -> bool: return int(story.stats.get(p.peer_id, {}).get("downs", 0)) == 1), "down not counted")
	await _finish()


func test_news_and_awards_sync() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		var story: Node = host.run.story
		var cid: int = s._client_net.my_id()
		host.city.grade = "B"
		story.city_add("saved", 3)
		story.add(cid, "harms", 2)
		host.session.doom.value = 80.0
		var news: String = story.make_news(host)
		check(news.contains("3 civilians led to safety"), "news misses the saved civilians: %s" % news)
		check(news.contains("2 civilians were hit"), "news misses the harmed civilians")
		check(news == news.to_upper() or news.contains("SAVED") or news.contains("THIS JUST IN"), "Apocalypse news is not panicked")
		check(await s._wait(func() -> bool: return client.run.story.news == news), "client TV shows other news")
		story.add(1, "kills", 30)
		story.add(cid, "kills", 10)
		story.add(cid, "revives", 2)
		var aw: Array = story.make_awards([1, cid])
		var by: Dictionary = {}
		for a: Array in aw:
			by[a[1]] = a[0]
		check_eq(by.get("Sharpshooter"), 1, "Sharpshooter to the host")
		check_eq(by.get("Guardian Angel"), cid, "Guardian Angel to the reviver")
		check_eq(by.get("Public Menace"), cid, "Public Menace")
		for peer: int in [1, cid]:
			check(aw.any(func(a: Array) -> bool: return a[0] == peer), "player %d got no award" % peer)
		story.make_awards([1, cid, 99])
		check(story.awards.any(func(a: Array) -> bool: return a[0] == 99 and a[1] == "Steady Hands"), "quiet player got nothing")
		check(await s._wait(func() -> bool: return client.run.story.awards.size() == story.awards.size()), "client did not get the awards")
	await _finish()


func test_every_city_ally_can_be_bought() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		for id: String in ["sydney", "tokyo", "washington"]:
			host.change_city(id)
			await s._frames(5)
			host.session._set_phase("intermission", 9999.0)
			var al: Node = host.city.allies
			check(not al.stats.is_empty(), "%s has no local ally" % id)
			var p: Node3D = s._player(host, 1)
			p.position = al.keeper_pos
			p.cash = 1000
			al.request_roo()
			var tip: bool = al.stats.get("kind", "fighter") == "tip"
			check(al.leak if tip else al.has_roo(1), "%s: buying %s did nothing" % [id, al.stats.get("name", "")])
			check(p.cash < 1000, "%s: the ally was free" % id)
			if tip:
				var boss: Node = host.city.boss
				boss.activate(boss.global_position, 1000.0)
				var hits: Array = []
				for leaked: bool in [false, true]:
					al.leak = leaked
					var hp: float = boss.hp
					preload("res://combat/hit_rules.gd").hit_boss(host, 10.0, "vent")
					hits.append(hp - boss.hp)
				check_near(hits[1], hits[0] * float(al.stats["weak_mult"]), 0.01, "%s: the leak should boost weak point damage" % id)
				boss.deactivate()
			else:
				for i: int in 30:
					al.step(1.0 / 60.0)
				check(al.encode().size() == 1, "%s: ally not in the snapshot" % id)
	await _finish()
