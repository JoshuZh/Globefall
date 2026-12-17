extends Node
## Luggage beyond the bag itself (M6E, docs/items.md): the full-bag choice
## (swap one out or sell the new item), the plane's luggage carousel for
## trading, a 3-item locker per player, and city souvenirs. Child "Luggage"
## of Economy. The host moves every copy in one step, so an item is always
## in exactly one place: a bag, the carousel, a locker or sold for cash.

const LOCKER_SIZE: int = 3
const REACH: float = 2.6
const PENDING_SECONDS: float = 20.0
const Inventory := preload("res://run/inventory.gd")

var economy: Node
var carousel: Array = []  # [item id, owner peer] per copy, in order
var lockers: Dictionary = {}  # peer -> Array of item ids
var pending: Dictionary = {}  # peer -> [item id, seconds left] (bag was full)
var souvenirs: Array = []  # [city id, S photocard?] per freed city
var _data: Dictionary = {}


func setup(p_economy: Node) -> void:
	economy = p_economy
	_data = preload("res://core/game_data.gd").load_json("souvenirs.json")


func reset() -> void:
	carousel.clear()
	lockers.clear()
	pending.clear()
	souvenirs.clear()


## Host: the bag is full. Hold the item until the player picks, then sell.
func on_full(peer: int, id: String) -> void:
	if pending.has(peer):
		_sell(peer, str(pending[peer][0]))
	pending[peer] = [id, PENDING_SECONDS]
	economy._notify(peer, "Luggage full: L, then 1-%d swaps one out, 0 sells %s" % [economy.inventory(peer).slots, economy.item(id).get("name", id)])


func step(delta: float) -> void:
	for peer: int in pending.keys():
		pending[peer][1] -= delta
		if pending[peer][1] <= 0.0:
			_sell(peer, str(pending[peer][0]))
			pending.erase(peer)


func _sell(peer: int, id: String) -> void:
	var p: Node = economy.players.get_node_or_null(str(peer))
	var refund: int = int(economy.loot.price(id) * float(economy.items_data.get("sell_fraction", 0.5)))
	if p != null:
		p.cash += refund
	economy._notify(peer, "Sold %s for $%d" % [economy.item(id).get("name", id), refund])


## Total effects of the team's souvenirs (added to every player's items).
func souvenir_effects() -> Dictionary:
	var out: Dictionary = {}
	for s: Array in souvenirs:
		var d: Dictionary = _data.get(str(s[0]), {})
		var fx: Dictionary = d.get("s_effects" if s[1] else "effects", {})
		for k: String in fx:
			out[k] = float(out.get(k, 0.0)) + float(fx[k])
	return out


func souvenir_info(city_id: String) -> Dictionary:
	return _data.get(city_id, {})


## Host, at a liberation: every player gets the city's souvenir.
func add_souvenir(city_id: String, grade: String) -> void:
	if not _data.has(city_id) or souvenirs.any(func(s: Array) -> bool: return s[0] == city_id):
		return
	souvenirs.append([city_id, grade == "S"])
	for p: Node in economy.players.get_children():
		economy._notify(p.peer_id, "Souvenir: %s (%s)%s" % [_data[city_id]["name"], _data[city_id]["text"], "  S photocard: stronger!" if grade == "S" else ""])
		economy._apply(p)
		economy._broadcast(p.peer_id)


func _near(peer: int, spot: String) -> bool:
	var p: Node3D = economy.players.get_node_or_null(str(peer))
	var plane: Node = economy.get_parent().run.plane
	return p != null and p.is_standing() and economy.session.phase in ["globe", "flight"] and p.global_position.distance_to(plane.spot(spot)) <= REACH


func _slot_id(peer: int, slot: int) -> String:
	var ids: Array = economy.inventory(peer).counts.keys()
	return str(ids[slot]) if slot >= 0 and slot < ids.size() else ""


## Removes one copy from a bag. Returns false if it is not there.
func _take_from_bag(peer: int, id: String) -> bool:
	var inv: RefCounted = economy.inventory(peer)
	if id == "" or not inv.counts.has(id):
		return false
	inv.counts[id] -= 1
	if inv.counts[id] <= 0:
		inv.counts.erase(id)
	return true


func _changed(peer: int) -> void:
	var p: Node = economy.players.get_node_or_null(str(peer))
	if p != null:
		economy._apply(p)
	economy._broadcast(peer)


# --- requests (host validates) --------------------------------------------

## Bag full: swap slot N out (sold) for the new item; -1 sells the new one.
@rpc("any_peer", "call_local", "reliable")
func request_swap(slot: int) -> void:
	var peer: int = economy._sender()
	if not multiplayer.is_server() or not pending.has(peer):
		return
	var new_id: String = str(pending[peer][0])
	var old: String = _slot_id(peer, slot)
	if slot < 0:
		_sell(peer, new_id)
	elif old != "" and _take_from_bag(peer, old):
		_sell(peer, old)
		if economy.inventory(peer).add(new_id) == Inventory.Add.FULL:
			economy.inventory(peer).counts[old] = int(economy.inventory(peer).counts.get(old, 0)) + 1
			return  # no room after all (the old item had more copies): undo
		_changed(peer)
	else:
		return
	pending.erase(peer)


## On the plane, at the carousel: put one copy of slot N on it.
@rpc("any_peer", "call_local", "reliable")
func request_put(slot: int) -> void:
	var peer: int = economy._sender()
	if multiplayer.is_server() and _near(peer, "carousel"):
		var id: String = _slot_id(peer, slot)
		if _take_from_bag(peer, id):
			carousel.append([id, peer])
			_changed(peer)


## At the carousel: take item N off it (only if the bag has room).
@rpc("any_peer", "call_local", "reliable")
func request_take(index: int) -> void:
	var peer: int = economy._sender()
	if not multiplayer.is_server() or not _near(peer, "carousel") or index < 0 or index >= carousel.size():
		return
	if economy.inventory(peer).add(str(carousel[index][0])) == Inventory.Add.FULL:
		economy._notify(peer, "No room in your luggage")
		return
	carousel.remove_at(index)
	_changed(peer)


## At the locker: store slot N (one copy), or take locker item N back.
@rpc("any_peer", "call_local", "reliable")
func request_locker(slot: int, store: bool) -> void:
	var peer: int = economy._sender()
	if not multiplayer.is_server() or not _near(peer, "locker"):
		return
	var box: Array = lockers.get(peer, [])
	lockers[peer] = box
	if store:
		var id: String = _slot_id(peer, slot)
		if box.size() < LOCKER_SIZE and _take_from_bag(peer, id):
			box.append(id)
			_changed(peer)
	elif slot >= 0 and slot < box.size():
		if economy.inventory(peer).add(str(box[slot])) == Inventory.Add.FULL:
			economy._notify(peer, "No room in your luggage")
			return
		box.remove_at(slot)
		_changed(peer)


func encode() -> Array:
	var c: Array = []
	for e: Array in carousel:
		c.append_array(e)
	var lk: Array = []
	for peer: int in lockers:
		lk.append([peer, lockers[peer]])
	var pd: Array = []
	for peer: int in pending:
		pd.append_array([peer, pending[peer][0]])
	var sv: Array = []
	for s: Array in souvenirs:
		sv.append_array(s)
	return [c, lk, pd, sv]


func apply_snapshot(s: Variant) -> void:
	if not s is Array or (s as Array).size() != 4:
		return
	carousel.clear()
	for i: int in range(0, (s[0] as Array).size() - 1, 2):
		carousel.append([str(s[0][i]), int(s[0][i + 1])])
	lockers.clear()
	for e: Variant in s[1]:
		lockers[int(e[0])] = e[1]
	pending.clear()
	for i: int in range(0, (s[2] as Array).size() - 1, 2):
		pending[int(s[2][i])] = [str(s[2][i + 1]), 0.0]
	souvenirs.clear()
	for i: int in range(0, (s[3] as Array).size() - 1, 2):
		souvenirs.append([str(s[3][i]), bool(s[3][i + 1])])
