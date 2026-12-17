extends "res://tests/test_case.gd"
## Pure rules: Doom, XP / levels, wave budgets and scaling.

const DoomScript := preload("res://run/doom.gd")
const Progression := preload("res://run/progression.gd")
const WavePlan := preload("res://run/wave_plan.gd")
const SeededRng := preload("res://core/rng.gd")
const GameData := preload("res://core/game_data.gd")


func test_doom_rate_and_stages() -> void:
	var doom: RefCounted = DoomScript.new(GameData.load_json("rules.json")["doom"])
	doom.tick_combat(60.0)
	check_near(doom.value, 1.5, 0.001, "1.5% per combat minute")
	check_eq(doom.stage_name(), "Uneasy", "stage at 1.5")
	for pair: Array in [[25.0, "Grim"], [50.0, "Dire"], [75.0, "Apocalypse"]]:
		doom.value = pair[0]
		check_eq(doom.stage_name(), pair[1], "stage at %d" % pair[0])
	doom.add(500.0)
	check_eq(doom.value, 100.0, "clamped at 100")
	doom.value = 50.0
	check_near(doom.enemy_hp_mult(), 1.4, 0.001, "HP x(1+0.8D)")
	check_near(doom.enemy_damage_mult(), 1.2, 0.001, "damage x(1+0.4D)")


func test_xp_curve_and_level_bonuses() -> void:
	var p: RefCounted = Progression.new(GameData.load_json("rules.json")["level_up"])
	check_near(p.xp_to_next(), 50.0, 0.001, "level 1 needs 50")
	check_eq(p.add_xp(49.0), 0, "no level at 49")
	check_eq(p.add_xp(1.0), 1, "level at 50")
	check_near(p.xp_to_next(), 67.5, 0.001, "level 2 needs 50*1.35")
	check_eq(p.add_xp(160.0), 2, "two levels at once (67.5 + 91.1)")
	check_eq(p.level, 4, "level 4")
	check_near(p.hp_mult(), 1.3, 0.001, "+10% HP per level")
	check_near(p.damage_mult(), 1.24, 0.001, "+8% damage per level")


func test_wave_budgets_and_mix() -> void:
	var waves: Array = GameData.load_json("waves.json")["waves"]
	var enemies: Dictionary = GameData.load_json("enemies.json")
	check_eq(waves.size(), 3, "three waves")
	for i: int in waves.size():
		var plan: Array = WavePlan.build(waves[i], enemies, 1, 0.3, SeededRng.new(5).fork("w%d" % i))
		var spent: float = 0.0
		for e: Dictionary in plan:
			spent += float(enemies[e["type"]]["cost"])
			check(waves[i]["mix"].has(e["type"]) or e["elite"] != "", "wave %d has unlisted %s" % [i + 1, e["type"]])
		check(spent <= float(waves[i]["budget"]), "wave %d overspent %.0f" % [i + 1, spent])
		check(spent >= float(waves[i]["budget"]) - 1.0, "wave %d underspent %.0f" % [i + 1, spent])
	var w3: Array = WavePlan.build(waves[2], enemies, 1, 0.3, SeededRng.new(9))
	check_eq(w3.filter(func(e: Dictionary) -> bool: return e["elite"] == "armoured").size(), 1, "wave 3 has one elite")


func test_wave_plan_is_seeded() -> void:
	var waves: Array = GameData.load_json("waves.json")["waves"]
	var enemies: Dictionary = GameData.load_json("enemies.json")
	var a: Array = WavePlan.build(waves[1], enemies, 2, 0.3, SeededRng.new(42))
	var b: Array = WavePlan.build(waves[1], enemies, 2, 0.3, SeededRng.new(42))
	check_eq(a, b, "same seed, same wave")


func test_player_count_scaling() -> void:
	var waves: Array = GameData.load_json("waves.json")["waves"]
	var enemies: Dictionary = GameData.load_json("enemies.json")
	var solo: Array = WavePlan.build(waves[0], enemies, 1, 0.3, SeededRng.new(1))
	var four: Array = WavePlan.build(waves[0], enemies, 4, 0.3, SeededRng.new(1))
	check_eq(solo.size(), 10, "solo wave 1 = 10 grunts")
	check_eq(four.size(), 19, "4 players: budget x1.9")
	check_near(WavePlan.enemy_hp(40.0, 2, 0.35, 1.0, 1.0), 54.0, 0.001, "+35% HP per extra player")
	check_near(WavePlan.enemy_hp(40.0, 1, 0.35, 1.4, 1.6), 89.6, 0.001, "Doom and elite multiply")
