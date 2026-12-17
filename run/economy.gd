extends Node
## Cash, luggage, the Quartermaster's shop and Supply Crates (M4). The host
## owns every number; clients send requests and get results back.
## Crates are bought only with cash earned in the run: no real money, ever.

const Modifiers := preload("res://run/modifiers.gd")

signal changed  # local view (cash, inventory, offers) updated
signal crate_opened(result: Dictionary)  # for the scanner overlay (local player)
signal notice(text: String)  # short message for the local player

const GameData := preload("res://core/game_data.gd")
const SeededRng := preload("res://core/rng.gd")
const Loot := preload("res://run/loot.gd")
const Inventory := preload("res://run/inventory.gd")
const SHOP_RANGE: float = 3.5
const RED_BUTTON_RADIUS: float = 30.0
const WAVE_BONUS: int = 15

var loot: RefCounted
var items_data: Dictionary
var players: Node3D
var enemies: Node3D
var session: Node
var tally: Callable  # (peer, stat, n): run/story.gd counts spending and crates
var shop_pos: Vector3 = Vector3.ZERO
var ready_peers: Callable  # () -> Array[int]: clients whose arena exists (host)
var class_stats: Dictionary = {}
var inventories: Dictionary = {}  # peer -> Inventory (host: truth, client: mirror)
var offers: Array = []  # local player's shop offers: item ids ("" = sold)
var _state: Dictionary = {}  # host: peer -> {since_good, offers, cursed, red_used, rng}
var _taken: Dictionary = {}  # One-of-Ones found this run
var _seed: int = 1
var luggage: Node  # full-bag choice, carousel, lockers, souvenirs (run/luggage.gd)


func setup(p_players: Node3D, p_enemies: Node3D, p_session: Node, run_seed: int, stats: Dictionary) -> void:
	players = p_players
	enemies = p_enemies
	session = p_session
	class_stats = stats
	items_data = GameData.load_json("items.json")
	loot = Loot.new(items_data)
	_seed = run_seed
	if luggage == null:
		luggage = preload("res://run/luggage.gd").new()
		luggage.name = "Luggage"
		add_child(luggage)
		luggage.setup(self)


## The class a player plays (M8: each player picks their own).
func _class_id(peer: int) -> String:
	var p: Node = players.get_node_or_null(str(peer))
	return str(p._stats.get("id", "courier")) if p != null else "courier"


func item(id: String) -> Dictionary:
	return items_data.get("items", {}).get(id, {})


func inventory(peer: int) -> RefCounted:
	if not inventories.has(peer):
		inventories[peer] = Inventory.new(int(items_data.get("luggage_slots", 8)))
	inventories[peer].slots = int(items_data.get("luggage_slots", 8)) + int(Modifiers.get_fx("item_slots_add"))  # Light Packer
	return inventories[peer]


## Shop price after stamps and orders.
func price_of(id: String) -> int:
	return int(round(loot.price(id) * Modifiers.get_fx("price_mult"))) if id != "" else 0


func near_shop(p: Node3D) -> bool:
	return p != null and p.position.distance_to(shop_pos) <= SHOP_RANGE


# --- host -----------------------------------------------------------------

func reset_run() -> void:
	_taken.clear()
	luggage.reset()
	_state.clear()
	for p: Node in players.get_children():
		inventory(p.peer_id).counts.clear()
		p.cash = 0
		_apply(p)
		_broadcast(p.peer_id)


func add_player(peer: int) -> void:
	_host_state(peer)
	_broadcast(peer)


func remove_player(peer: int) -> void:
	_state.erase(peer)
	inventories.erase(peer)


func on_enemy_killed(type: String, _elite: String, killer: int) -> void:
	var p: Node = players.get_node_or_null(str(killer))
	if p == null:
		return
	var base: float = float(session.enemy_data.get(type, {}).get("cash", 1))
	var mult: float = 1.0 + float(p._stats.get("cash_bonus", 0.0)) + float(p.items.get("cash_pct", 0.0))
	p.cash += int(round(base * mult * Modifiers.get_fx("cash_mult")))


func on_phase(phase: String) -> void:
	if phase != "intermission":
		return
	for p: Node in players.get_children():
		if session.wave_index > 0 or p.cash > 0:
			p.cash += WAVE_BONUS
		var st: Dictionary = _host_state(p.peer_id)
		st["offers"] = loot.shop_offers(st["rng"], _class_id(p.peer_id), _taken)
		_send_offers(p.peer_id)


## Host: give one item (shop, crate, reward). Full luggage asks first (run/luggage.gd).
func grant(peer: int, id: String, announce: bool = true) -> void:
	var p: Node = players.get_node_or_null(str(peer))
	if p == null or id == "":
		return
	if item(id).get("unique", false):
		_taken[id] = true
	if inventory(peer).add(id) == Inventory.Add.FULL:
		luggage.on_full(peer, id)  # swap one out or sell it (run/luggage.gd)
	elif announce:
		_notify(peer, "Got %s" % item(id)["name"])
	session.doom.add(float(item(id).get("effects", {}).get("doom_now", 0.0)))
	_apply(p)
	_broadcast(peer)


## Host: a free crate (civilian rescue, ruler reward).
func give_crate(peer: int) -> void:
	_open_crate(peer)


func step(delta: float, time: float) -> void:
	luggage.step(delta)
	for p: Node3D in players.get_children():
		var blades: int = int(p.items.get("orbit", 0.0))
		if blades <= 0 or not p.is_standing():
			continue
		for k: int in blades:
			var a: float = time * 3.0 + TAU * k / blades
			var at: Vector3 = p.global_position + Vector3(cos(a) * 1.8, 1.0, sin(a) * 1.8)
			for e: Node3D in enemies.live_enemies():
				if e.global_position.distance_to(at - Vector3(0, 1.0, 0)) < 1.1:
					enemies.hit(e, 15.0 * delta * p.damage_mult(), p.peer_id)


## Host: Q pressed. The Red Button wipes nearby normal enemies once per city.
func use_item(peer: int) -> void:
	var p: Node3D = players.get_node_or_null(str(peer))
	var st: Dictionary = _host_state(peer)
	if p == null or not p.is_standing() or float(p.items.get("red_button", 0.0)) <= 0.0 or st["red_used"]:
		return
	st["red_used"] = true
	for e: Node3D in enemies.live_enemies():
		if e.global_position.distance_to(p.global_position) <= RED_BUTTON_RADIUS:
			enemies.hit(e, 1e9, peer)
	_notify(peer, "THE RED BUTTON")


func new_city() -> void:
	for st: Dictionary in _state.values():
		st["red_used"] = false


func _host_state(peer: int) -> Dictionary:
	if not _state.has(peer):
		var rng: SeededRng = SeededRng.new(_seed).fork("loot%d" % peer)
		_state[peer] = {"since_good": 0, "offers": [], "cursed": "", "red_used": false, "rng": rng}
	return _state[peer]


func _apply(p: Node) -> void:
	var t: Dictionary = inventory(p.peer_id).totals(items_data.get("items", {}), Modifiers.get_fx("stack_mult"))
	var sv: Dictionary = luggage.souvenir_effects() if luggage != null else {}
	for k: String in sv:
		t[k] = float(t.get(k, 0.0)) + float(sv[k])  # souvenirs take no slot
	p.apply_items(t)


func _open_crate(peer: int) -> void:
	var st: Dictionary = _host_state(peer)
	var r: Dictionary = loot.open_crate(st["rng"], st["since_good"], _class_id(peer), _taken)
	if tally.is_valid():
		tally.call(peer, "crates", 1)
	st["since_good"] = r["since_good"]
	st["cursed"] = r["cursed"]
	r["strip"] = loot.strip(st["rng"], 24, _class_id(peer))
	grant(peer, r["item"], false)  # the scanner reveals it
	_send(peer, "_crate_result", [r])


# --- requests from players (validated on the host) ------------------------

@rpc("any_peer", "call_local", "reliable")
func request_buy(index: int) -> void:
	var peer: int = _sender()
	var p: Node3D = players.get_node_or_null(str(peer))
	var st: Dictionary = _host_state(peer)
	if p == null or not _shop_open(p) or index < 0 or index >= st["offers"].size():
		return
	var id: String = st["offers"][index]
	var cost: int = price_of(id)
	if id == "" or p.cash < cost:
		return
	if tally.is_valid():
		tally.call(peer, "spent", cost)
	p.cash -= cost
	st["offers"][index] = ""
	grant(peer, id)
	_send_offers(peer)


@rpc("any_peer", "call_local", "reliable")
func request_crate() -> void:
	var peer: int = _sender()
	var p: Node3D = players.get_node_or_null(str(peer))
	var price: int = int(round(float(items_data.get("crate_price", 60)) * Modifiers.get_fx("price_mult")))
	if p == null or not _shop_open(p) or p.cash < price:
		return
	p.cash -= price
	_open_crate(peer)


@rpc("any_peer", "call_local", "reliable")
func request_cursed(accept: bool) -> void:
	var peer: int = _sender()
	var st: Dictionary = _host_state(peer)
	var id: String = st["cursed"]
	st["cursed"] = ""
	if accept and id != "":
		grant(peer, id)


func _shop_open(p: Node3D) -> bool:
	return session.phase == "intermission" and p.is_standing() and near_shop(p)


func _sender() -> int:
	var id: int = multiplayer.get_remote_sender_id()
	return id if id != 0 else multiplayer.get_unique_id()


# --- host -> clients -------------------------------------------------------

func _broadcast(peer: int) -> void:
	var inv: Array = inventory(peer).to_array()
	for id: int in _ready_list():
		_sync_inventory.rpc_id(id, peer, inv)
	_sync_inventory(peer, inv)


func _ready_list() -> Array:
	return ready_peers.call() if ready_peers.is_valid() else []


## Host: a client just arrived; send everyone's luggage and its offers.
func welcome(peer: int) -> void:
	for owner: int in inventories:
		_sync_inventory.rpc_id(peer, owner, inventory(owner).to_array())
	_send_offers(peer)


func _send_offers(peer: int) -> void:
	_send(peer, "_receive_offers", [_host_state(peer)["offers"].duplicate()])


func _notify(peer: int, text: String) -> void:
	_send(peer, "_receive_notice", [text])


func _send(peer: int, method: String, args: Array) -> void:
	if peer == multiplayer.get_unique_id():
		callv(method, args)
	elif _ready_list().has(peer):
		var call_args: Array = [peer, method] + args
		rpc_id.callv(call_args)


@rpc("authority", "call_remote", "reliable")
func _sync_inventory(peer: int, inv: Array) -> void:
	inventory(peer).from_array(inv)
	var p: Node = players.get_node_or_null(str(peer))
	if p != null and multiplayer.is_server() == false:
		p.items = inventory(peer).totals(items_data.get("items", {}))
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _receive_offers(list: Array) -> void:
	offers = list
	changed.emit()


@rpc("authority", "call_remote", "reliable")
func _crate_result(r: Dictionary) -> void:
	crate_opened.emit(r)


@rpc("authority", "call_remote", "reliable")
func _receive_notice(text: String) -> void:
	notice.emit(text)
