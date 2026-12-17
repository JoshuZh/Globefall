extends RefCounted
## Loot rolls (docs/items.md section 6). Pure and seeded: the host rolls the
## result before any animation. Crates use the rarity odds with a pity rule
## (Classified or better at least every N crates); One-of-Ones drop once per run.

const Modifiers := preload("res://run/modifiers.gd")

const SeededRng := preload("res://core/rng.gd")

var data: Dictionary
var rarity_ids: Array[String] = []
var weights: Array[float] = []


func _init(items_data: Dictionary) -> void:
	data = items_data
	for r: Dictionary in data.get("rarities", []):
		rarity_ids.append(str(r["id"]))
		weights.append(float(r["weight"]))


func rarity_rank(id: String) -> int:
	return rarity_ids.find(id)


func rarity(id: String) -> Dictionary:
	for r: Dictionary in data.get("rarities", []):
		if r["id"] == id:
			return r
	return {}


func item(id: String) -> Dictionary:
	return data.get("items", {}).get(id, {})


## Plain rarity roll by the published odds.
func roll_rarity(rng: SeededRng, min_rank: int = 0) -> String:
	var w: Array[float] = []
	for i: int in weights.size():
		w.append(weights[i] if i >= min_rank else 0.0)
	return rarity_ids[rng.pick_weighted(w)]


## Items of a rarity a player can get. `taken` holds One-of-Ones already
## found this run; cursed items only come from cursed offers.
func pool(rarity_id: String, class_id: String, taken: Dictionary, cursed: bool = false) -> Array[String]:
	var out: Array[String] = []
	var items: Dictionary = data.get("items", {})
	var ids: Array = items.keys()
	ids.sort()
	for id: String in ids:
		var it: Dictionary = items[id]
		if it.get("rarity") != rarity_id or bool(it.get("cursed", false)) != cursed:
			continue
		if it.has("class") and it["class"] != class_id:
			continue
		if it.get("unique", false) and taken.has(id):
			continue
		out.append(id)
	return out


## An item of the given rarity, stepping down a rarity if its pool is empty
## (for example both One-of-Ones already found).
func roll_item(rng: SeededRng, rarity_id: String, class_id: String, taken: Dictionary) -> String:
	var rank: int = rarity_rank(rarity_id)
	while rank >= 0:
		var p: Array[String] = pool(rarity_ids[rank], class_id, taken)
		if not p.is_empty():
			return rng.pick(p)
		rank -= 1
	return ""


## One crate. `since_good` = crates opened since the last Classified+.
## Returns {item, rarity, cursed (item id or ""), since_good (new value)}.
func open_crate(rng: SeededRng, since_good: int, class_id: String, taken: Dictionary) -> Dictionary:
	var good: int = rarity_rank(str(data.get("pity_min_rarity", "classified")))
	var forced: bool = since_good + 1 >= maxi(2, int(data.get("pity_every", 8)) + int(Modifiers.get_fx("pity_add")))
	var r: String = roll_rarity(rng, good if forced else 0)
	var id: String = roll_item(rng, r, class_id, taken)
	var got: String = str(item(id).get("rarity", r))
	var cursed: String = ""
	if rng.chance(float(data.get("cursed_chance", 0.08))):
		var all: Array[String] = []
		for rid: String in rarity_ids:
			all.append_array(pool(rid, class_id, taken, true))
		cursed = rng.pick(all) if not all.is_empty() else ""
	return {"item": id, "rarity": got, "cursed": cursed,
		"since_good": 0 if rarity_rank(got) >= good else since_good + 1}


## Shop offers: N items by the normal odds, no One-of-Ones, no duplicates.
func shop_offers(rng: SeededRng, class_id: String, taken: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var top: int = rarity_rank("legendary")
	var count: int = maxi(1, int(data.get("shop_offers", 3)) + int(Modifiers.get_fx("offers_add")))
	for i: int in count * 4:
		if out.size() >= count:
			break
		var r: String = roll_rarity(rng)
		if rarity_rank(r) > top:
			r = rarity_ids[top]
		var id: String = roll_item(rng, r, class_id, taken)
		if id != "" and not out.has(id):
			out.append(id)
	return out


func price(id: String) -> int:
	return int(rarity(str(item(id).get("rarity", "scrap"))).get("price", 0))


## Icons for the scanner strip: random picks by the same real odds.
func strip(rng: SeededRng, count: int, class_id: String) -> Array[String]:
	var out: Array[String] = []
	for i: int in count:
		out.append(roll_item(rng, roll_rarity(rng), class_id, {}))
	return out
