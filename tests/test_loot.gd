extends "res://tests/test_case.gd"
## Drop odds and stacking (docs/items.md). Odds are checked over 100,000 rolls.

const Loot := preload("res://run/loot.gd")
const Inventory := preload("res://run/inventory.gd")
const SeededRng := preload("res://core/rng.gd")
const GameData := preload("res://core/game_data.gd")
const ROLLS: int = 100000
const TOLERANCE: float = 0.005  # +/- 0.5 percentage points


func _loot() -> RefCounted:
	return Loot.new(GameData.load_json("items.json"))


func _shares(counts: Dictionary, total: int) -> Dictionary:
	var out: Dictionary = {}
	for k: String in counts:
		out[k] = float(counts[k]) / total
	return out


func test_rarity_odds_over_100k_rolls() -> void:
	var loot: RefCounted = _loot()
	var rng := SeededRng.new(2026)
	var counts: Dictionary = {}
	for i: int in ROLLS:
		var r: String = loot.roll_rarity(rng)
		counts[r] = int(counts.get(r, 0)) + 1
	var shares: Dictionary = _shares(counts, ROLLS)
	for r: Dictionary in loot.data["rarities"]:
		check_near(float(shares.get(r["id"], 0.0)), float(r["weight"]) / 100.0, TOLERANCE, "%s share" % r["id"])


func test_scanner_strip_follows_real_odds() -> void:
	var loot: RefCounted = _loot()
	var rng := SeededRng.new(77)
	var counts: Dictionary = {}
	for id: String in loot.strip(rng, ROLLS, "courier"):
		var r: String = loot.item(id)["rarity"]
		counts[r] = int(counts.get(r, 0)) + 1
	var shares: Dictionary = _shares(counts, ROLLS)
	for r: Dictionary in loot.data["rarities"]:
		check_near(float(shares.get(r["id"], 0.0)), float(r["weight"]) / 100.0, TOLERANCE, "strip %s share" % r["id"])


func test_crates_pity_cursed_and_unique_over_100k() -> void:
	var loot: RefCounted = _loot()
	var rng := SeededRng.new(9)
	var taken: Dictionary = {}
	var since: int = 0
	var worst: int = 0
	var cursed: int = 0
	var uniques: int = 0
	var good: int = 0
	for i: int in ROLLS:
		var r: Dictionary = loot.open_crate(rng, since, "courier", taken)
		since = r["since_good"]
		worst = maxi(worst, since)
		check(r["item"] != "", "crate %d gave nothing" % i)
		if loot.item(r["item"]).get("unique", false):
			check(not taken.has(r["item"]), "One-of-One %s dropped twice" % r["item"])
			taken[r["item"]] = true
			uniques += 1
		if r["cursed"] != "":
			cursed += 1
			check(loot.item(r["cursed"]).get("cursed", false), "cursed offer is not cursed")
		if loot.rarity_rank(r["rarity"]) >= loot.rarity_rank("classified"):
			good += 1
		if failures.size() > 5:
			return
	check(worst <= 7, "went %d crates without Classified+ (pity is 8)" % worst)
	check_near(float(cursed) / ROLLS, 0.08, TOLERANCE, "cursed offer share")
	check(uniques <= 2, "%d One-of-Ones in one run" % uniques)
	check(float(good) / ROLLS >= 0.18, "pity raises Classified+ above the base 18%")


func test_seeded_crates_repeat() -> void:
	var loot: RefCounted = _loot()
	var a: Array = []
	var b: Array = []
	for list: Array in [a, b]:
		var rng := SeededRng.new(31)
		for i: int in 50:
			list.append(loot.open_crate(rng, 0, "courier", {})["item"])
	check_eq(a, b, "same seed, same crates")


func test_shop_offers() -> void:
	var loot: RefCounted = _loot()
	var rng := SeededRng.new(4)
	for i: int in 500:
		var offers: Array[String] = loot.shop_offers(rng, "boxer", {})
		check_eq(offers.size(), 3, "three offers")
		for id: String in offers:
			check(loot.item(id)["rarity"] != "one_of_one", "One-of-One in shop")
			check(not loot.item(id).has("class"), "courier item offered to boxer")
			check(not loot.item(id).get("cursed", false), "cursed item in shop")
		if failures.size() > 3:
			return


func test_stacking_and_luggage() -> void:
	var items: Dictionary = GameData.load_json("items.json")["items"]
	var inv: RefCounted = Inventory.new(8)
	check_eq(inv.add("heavy_rounds"), Inventory.Add.NEW, "first copy")
	check_eq(inv.add("heavy_rounds"), Inventory.Add.STACKED, "second copy stacks")
	inv.add("tuned_barrel")
	inv.add("glass_crown")
	inv.add("glass_crown")
	var t: Dictionary = inv.totals(items)
	check_near(t["damage_pct"], 0.1 * 2 + 0.3 + 0.8 * 2, 0.0001, "damage adds per copy")
	check_near(t["max_hp_mult"], 0.25, 0.0001, "HP multipliers multiply")
	check_near(t["fire_rate_pct"], 0.2, 0.0001, "fire rate")
	for id: String in ["ration_tin", "bandage_roll", "worn_sneakers", "strong_coffee", "flare_rounds"]:
		inv.add(id)
	check_eq(inv.counts.size(), 8, "eight types")
	check_eq(inv.add("bank_shot"), Inventory.Add.FULL, "ninth type refused")
	check_eq(inv.add("ration_tin"), Inventory.Add.STACKED, "stacking still allowed when full")
	var copy: RefCounted = Inventory.new(8)
	copy.from_array(inv.to_array())
	check_eq(copy.counts, inv.counts, "inventory round trip")
