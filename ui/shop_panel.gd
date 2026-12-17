extends PanelContainer
const Modifiers := preload("res://run/modifiers.gd")
## The Quartermaster's shop. Opens with E next to the Quartermaster between
## waves; the host checks every purchase. Crate odds are always shown.

var _match: Node
var _economy: Node
var _title: Label
var _offers: VBoxContainer
var _crate: Button
var _odds: Label
var _luggage: Label


func _ready() -> void:
	_match = get_parent().get_parent()
	_economy = _match.get_node("Economy")
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	offset_left = 24
	offset_top = -230
	offset_right = 560
	offset_bottom = 230
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.09, 0.92)
	style.border_color = Color(0.42, 0.44, 0.28)
	style.set_border_width_all(3)
	style.set_content_margin_all(14)
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_title = _text(box, 22)
	_offers = VBoxContainer.new()
	box.add_child(_offers)
	_crate = Button.new()
	_crate.pressed.connect(func() -> void: _economy.request_crate.rpc_id(1))
	box.add_child(_crate)
	_odds = _text(box, 13)
	_odds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_luggage = _text(box, 14)
	_luggage.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hint := _text(box, 13)
	hint.text = "E or Esc: close    G: ready for next wave"
	_economy.changed.connect(_refresh)
	visible = false


func _text(parent: Node, size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not event.is_echo():
		if visible:
			_close()
		elif _can_open():
			_open()
	elif visible and event.is_action_pressed("release_mouse"):
		_close()


func _process(_delta: float) -> void:
	if visible:
		if not _can_open():
			_close()
		else:
			_refresh()


func _me() -> Node3D:
	return _match.players.get_node_or_null(str(_match.multiplayer.get_unique_id()))


func _can_open() -> bool:
	var me: Node3D = _me()
	return me != null and me.is_standing() and _match.session.phase == "intermission" and _economy.near_shop(me)


func _open() -> void:
	visible = true
	_odds.text = _odds_text()
	_match.camera.ui_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()


func _close() -> void:
	visible = false
	_match.camera.ui_open = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _refresh() -> void:
	var me: Node3D = _me()
	if me == null or not visible:
		return
	_title.text = "QUARTERMASTER        Cash $%d" % me.cash
	var loot: RefCounted = _economy.loot
	while _offers.get_child_count() < _economy.offers.size():
		var b := Button.new()
		var index: int = _offers.get_child_count()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: _economy.request_buy.rpc_id(1, index))
		_offers.add_child(b)
	for i: int in _offers.get_child_count():
		var b: Button = _offers.get_child(i)
		var id: String = _economy.offers[i] if i < _economy.offers.size() else ""
		if id == "":
			b.text = "  (sold)"
			b.disabled = true
			continue
		var it: Dictionary = _economy.item(id)
		var r: Dictionary = loot.rarity(it["rarity"])
		b.text = "  %s  [%s]  $%d\n  %s" % [it["name"], r["name"], _economy.price_of(id), it["desc"]]
		b.add_theme_color_override("font_color", Color(r["color"]))
		b.disabled = me.cash < _economy.price_of(id)
	var crate_price: int = int(round(float(_economy.items_data.get("crate_price", 60)) * Modifiers.get_fx("price_mult")))
	_crate.text = "Supply Crate  $%d  (paid with cash earned this run)" % crate_price
	_crate.disabled = me.cash < crate_price
	var inv: RefCounted = _economy.inventory(me.peer_id)
	var names: PackedStringArray = []
	for id: String in inv.counts:
		names.append("%s x%d" % [_economy.item(id).get("name", id), inv.counts[id]])
	_luggage.text = "Luggage %d/%d: %s" % [inv.counts.size(), inv.slots, ", ".join(names) if not names.is_empty() else "empty"]


func _odds_text() -> String:
	var parts: PackedStringArray = []
	for r: Dictionary in _economy.items_data.get("rarities", []):
		parts.append("%s %s%%" % [r["name"], str(r["weight"])])
	return "Crate odds: %s. Classified or better at least every %d crates. %d%% of crates also offer a cursed item you may refuse." % [
		", ".join(parts), int(_economy.items_data.get("pity_every", 8)), int(float(_economy.items_data.get("cursed_chance", 0.08)) * 100)]
