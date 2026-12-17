extends RefCounted
## Run rules (M6C): Passport Stamps (host's, before the run), Emergency
## Orders (voted after each city) and ruler alliances (a skipped ruler
## lends the next ruler a gimmick at half strength). Effects are combined
## in run/modifiers.gd; the host's copy is Modifiers.fx.

const GameData := preload("res://core/game_data.gd")
const Modifiers := preload("res://run/modifiers.gd")
const SaveGame := preload("res://core/save_game.gd")

var stamps: Array = []  # equipped stamp ids
var orders: Array = []  # taken order ids, in order
var offers: Array = []  # order ids on the table this leg
var votes: Dictionary = {}  # peer -> order id
var skipped: Array = []  # rulers (city ids) passed by
var alliances: Dictionary = {}  # next city -> the skipped ruler who helps it
var ally: String = ""  # the ally helping the ruler of this city
var ally_uses: int = 0  # the borrowed gimmick's counter
var skip_crate: int = 0  # Evacuation: no ruler crate at the next city
var _orders: Dictionary = {}
var _stamps: Dictionary = {}
var _fx_key: Array = [0, 0]


func _init() -> void:
	_orders = GameData.load_json("orders.json")
	_stamps = GameData.load_json("stamps.json")


func reset(p_stamps: Array) -> void:
	stamps = p_stamps.filter(func(s: String) -> bool: return _stamps.has(s)).slice(0, int(_stamps.get("max_equipped", 5)))
	orders.clear()
	offers.clear()
	votes.clear()
	skipped.clear()
	alliances.clear()
	ally = ""
	ally_uses = 0
	skip_crate = 0
	refresh()


func refresh() -> void:
	var src: Array = []
	for s: String in stamps:
		src.append(_stamps[s])
	for o: String in orders:
		src.append(_orders[o])
	Modifiers.fx = Modifiers.combine(src)


func order_info(id: String) -> Dictionary:
	return _orders.get(id, {})


func stamp_info(id: String) -> Dictionary:
	return _stamps.get(id, {})


## Stamps the profile has unlocked.
func unlocked(profile: Dictionary) -> Array:
	var out: Array = []
	for id: String in _stamps:
		if _stamps[id] is Dictionary:
			var u: Dictionary = _stamps[id].get("unlock", {})
			if int(profile.get(str(u.get("stat", "")), 0)) >= int(u.get("at", 0)):
				out.append(id)
	return out


func offer_orders(rng: RefCounted) -> void:
	var left: Array = _orders.keys().filter(func(k: String) -> bool: return not k.begins_with("_") and not orders.has(k))
	offers.clear()
	votes.clear()
	while offers.size() < 3 and not left.is_empty():
		offers.append(left.pop_at(rng.randi_range(0, left.size() - 1)))


## Host at take-off: the most-voted order (ties and no votes: the first).
func take_order(session: Node) -> String:
	if offers.is_empty():
		return ""
	var best: String = offers[0]
	for o: String in offers:
		if votes.values().count(o) > votes.values().count(best):
			best = o
	orders.append(best)
	var fx: Dictionary = _orders[best].get("effects", {})
	session.doom.add(float(fx.get("doom_now", 0.0)))
	if fx.get("no_ruler_crate", false):
		skip_crate += 1
	offers.clear()
	votes.clear()
	refresh()
	return best


## Host, when the legs are known: which next stops get an allied ruler.
## From the second city on 50%, from the third guaranteed (docs/cities.md).
func plan_alliances(open_ids: Array, route: Array, rng: RefCounted) -> void:
	alliances.clear()
	for id: String in open_ids:
		var pool: Array = skipped.filter(func(c: String) -> bool: return c != id and not route.has(c))
		var nth: int = route.size() + 1
		if pool.is_empty() or nth < 2:
			continue
		if nth >= 3 or rng.randf() < 0.5:
			alliances[id] = pool[rng.randi_range(0, pool.size() - 1)]


## Host at take-off: open legs not taken are skipped (storm closures are not).
func on_take_off(chosen: String, legs: Array, lend_uses: int) -> void:
	for l: Dictionary in legs:
		if l["open"] and l["id"] != chosen and not skipped.has(l["id"]):
			skipped.append(l["id"])
	skipped.erase(chosen)
	ally = str(alliances.get(chosen, ""))
	ally_uses = lend_uses if ally != "" else 0


## Host, at a liberation: crates each for the ruler (+1 if an alliance was beaten, -1 after Evacuation).
func ruler_crates() -> int:
	var n: int = 1 + (1 if ally != "" else 0)
	if skip_crate > 0:
		skip_crate -= 1
		n -= 1
	return n


func encode() -> Array:
	var v: Array = []
	for peer: int in votes:
		v.append_array([peer, votes[peer]])
	var al: Array = []
	for k: String in alliances:
		al.append_array([k, alliances[k]])
	return [stamps, orders, offers, v, ally, ally_uses, al]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 7:
		return
	stamps = s[0]
	orders = s[1]
	offers = s[2]
	votes.clear()
	for i: int in range(0, (s[3] as Array).size() - 1, 2):
		votes[int(s[3][i])] = str(s[3][i + 1])
	ally = str(s[4])
	ally_uses = int(s[5])
	alliances.clear()
	for i: int in range(0, (s[6] as Array).size() - 1, 2):
		alliances[str(s[6][i])] = str(s[6][i + 1])
	if _orders.has("_note") and (stamps.hash() != _fx_key[0] or orders.hash() != _fx_key[1]):
		_fx_key = [stamps.hash(), orders.hash()]
		refresh()  # clients show the same prices
