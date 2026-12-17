extends "res://tests/test_case.gd"
## M6C: Passport Stamps, Emergency Orders, skipped rulers and alliances.
## Effects must stack the same way everywhere (run/modifiers.gd).

const SyncTest := preload("res://tests/test_sync.gd")
const Modifiers := preload("res://run/modifiers.gd")
const RulesScript := preload("res://run/run_rules.gd")
const WavePlan := preload("res://run/wave_plan.gd")
const SeededRng := preload("res://core/rng.gd")

var _s: RefCounted


func _env() -> RefCounted:
	_s = SyncTest.new()
	_s.tree = tree
	return _s


func _finish() -> void:
	failures.append_array(_s.failures)
	Modifiers.fx = {}
	await _s._teardown()


func test_effects_stack() -> void:
	var fx: Dictionary = Modifiers.combine([{"effects": {"cash_mult": 2.0, "elite_extra": 1}}, {"effects": {"cash_mult": 1.15, "price_mult": 0.9}},
		{"effects": {"elite_extra": 1, "pity_add": -3, "no_ruler_crate": true}}, {"effects": {"pity_add": -2, "price_mult": 0.9}}])
	check_near(fx["cash_mult"], 2.3, 0.0001, "_mult keys multiply")
	check_near(fx["price_mult"], 0.81, 0.0001, "two discounts multiply")
	check_eq(int(fx["elite_extra"]), 2, "counts add")
	check_eq(int(fx["pity_add"]), -5, "negative adds add")
	check_eq(fx["no_ruler_crate"], true, "flags or")
	Modifiers.fx = {}
	check_near(Modifiers.get_fx("cash_mult"), 1.0, 0.0, "missing _mult is 1")
	check_near(Modifiers.get_fx("elite_extra"), 0.0, 0.0, "missing add is 0")
	var rules: RefCounted = RulesScript.new()
	rules.reset(["bounty_hunter", "bargain_hunter", "frequent_flyer", "lucky_charm", "field_medic", "early_bird"])
	check_eq(rules.stamps.size(), 5, "at most 5 stamps")
	var rng: SeededRng = SeededRng.new(4)
	rules.offer_orders(rng)
	check_eq(rules.offers.size(), 3, "3 orders offered")
	var q: Array = [{"type": "grunt", "elite": ""}, {"type": "brute", "elite": "armoured"}, {"type": "grunt", "elite": ""}]
	WavePlan.promote_elites(q, 2)
	check_eq(q.map(func(k: Dictionary) -> String: return k["elite"]), ["armoured", "armoured", "armoured"], "extra elites promote plain enemies")
	Modifiers.fx = {}


func test_stamps_unlock_from_profile() -> void:
	var rules: RefCounted = RulesScript.new()
	check(rules.unlocked({"cities_freed": 0, "runs_completed": 0}).is_empty(), "stamps unlocked from nothing")
	var some: Array = rules.unlocked({"cities_freed": 3, "runs_completed": 1})
	for id: String in ["frequent_flyer", "bargain_hunter", "field_medic", "lucky_charm"]:
		check(some.has(id), "%s should be unlocked" % id)
	check(not some.has("deep_pockets"), "deep pockets unlocked too early")
	check_eq(rules.unlocked({"cities_freed": 99, "runs_completed": 99}).size(), 10, "10 stamps in all")


func test_orders_and_stamps_change_the_run() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		var client: Node = s._client_match()
		host.session._set_phase("intermission", 9999.0)
		var rules: RefCounted = host.run.rules
		rules.reset(["bounty_hunter", "bargain_hunter", "frequent_flyer", "field_medic"])
		rules.offers = ["martial_law", "evacuation", "overclock"]
		rules.votes = {1: "martial_law"}
		check_eq(rules.take_order(host.session), "martial_law", "voted order taken")
		var p: Node3D = s._player(host, 1)
		p.cash = 0
		host.economy.on_enemy_killed("grunt", "", 1)
		var base: float = float(host.session.enemy_data["grunt"]["cash"])
		var own: float = 1.0 + float(host.economy.class_stats.get("cash_bonus", 0.0)) + float(p.items.get("cash_pct", 0.0))
		check_eq(p.cash, int(round(base * own * 2.0 * 1.15)), "Martial Law x Bounty Hunter cash")
		check_eq(host.economy.price_of("orbiting_blade"), int(round(host.economy.loot.price("orbiting_blade") * 0.9)), "Bargain Hunter price")
		check_near(host.run.plane.max_hull(), 150.0, 0.01, "Frequent Flyer hull")
		var doom0: float = host.session.doom.value
		rules.offers = ["evacuation", "overclock", "rationing"]
		rules.votes = {}
		check_eq(rules.take_order(host.session), "evacuation", "no votes: the first order")
		check_near(host.session.doom.value, maxf(0.0, doom0 - 10.0), 0.01, "Evacuation Doom -10%")
		check_eq(rules.ruler_crates(), 0, "Evacuation: no ruler crate next city")
		check_eq(rules.ruler_crates(), 1, "...only once")
		check(await s._wait(func() -> bool: return client.run.rules.orders == ["martial_law", "evacuation"]), "client does not see the orders")
		check_eq(client.economy.price_of("orbiting_blade"), host.economy.price_of("orbiting_blade"), "client shows the same price")
		host.session.wave_index = 0
		host.session._start_wave()
		var elites: int = host.session._queue.filter(func(k: Dictionary) -> bool: return k["elite"] != "").size()
		check(elites >= 1, "Martial Law adds an elite to wave 1")
	await _finish()


func test_skipped_rulers_and_alliances() -> void:
	var rules: RefCounted = RulesScript.new()
	rules.reset([])
	var legs: Array = [{"id": "tokyo", "open": true, "why": ""}, {"id": "washington", "open": true, "why": ""}, {"id": "london", "open": false, "why": "Storm"}]
	rules.plan_alliances(["tokyo", "washington"], ["sydney"], SeededRng.new(1))
	check(rules.alliances.is_empty(), "no alliance before any ruler is skipped")
	rules.on_take_off("tokyo", legs, 3)
	check_eq(rules.skipped, ["washington"], "open leg not taken is skipped; storm-closed is not")
	var hits: int = 0
	for seed: int in 200:
		rules.plan_alliances(["london", "pyongyang"], ["sydney"], SeededRng.new(seed))
		hits += 1 if rules.alliances.has("london") else 0
		check(rules.alliances.get("london", "washington") == "washington", "ally must be a skipped ruler")
	check(hits > 60 and hits < 140, "second-city alliance odds should be about 50%%: got %d/200" % hits)
	rules.plan_alliances(["london"], ["sydney", "tokyo"], SeededRng.new(9))
	check_eq(rules.alliances.get("london", ""), "washington", "from the third stop on it is guaranteed")
	rules.on_take_off("london", [{"id": "london", "open": true, "why": ""}], 3)
	check_eq(rules.ally, "washington", "London's ruler is allied")
	check_eq(rules.ruler_crates(), 2, "beating an alliance gives an extra crate")


func test_borrowed_gimmick_has_its_own_counter() -> void:
	var s: RefCounted = _env()
	if await s._setup():
		var host: Node = s._host_match()
		host.session._set_phase("intermission", 9999.0)
		await s._frames(2)
		var boss: Node = host.city.boss
		var calls: Array = []
		boss.call_crew = func(c: Dictionary) -> void: calls.append(c)
		boss.activate(Vector3(0, 0.3, -54), 1000.0)
		boss.lend = host.run._lend("washington")
		boss.lend_uses = int(boss.lend["uses"])
		for i: int in 120 * 60:
			boss.step(1.0 / 60.0, [])
		check_eq(calls.size(), 3, "lent gimmick used exactly its 3 uses")
		check_eq(boss.lend_uses, 0, "counter runs out")
		check_eq(int(calls[0].get("grunt", 0)) + int(calls[0].get("shooter", 0)), 2, "half of Graves' squad")
	await _finish()
