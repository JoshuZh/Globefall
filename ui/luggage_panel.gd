extends PanelContainer
## Luggage panel (M6E). L opens it anywhere. Number keys act on a bag slot:
## bag full -> 1-8 swaps that item out (sold), 0 sells the new one;
## at the plane's carousel -> 1-8 puts a copy on it, Shift+1-8 takes one;
## at the locker -> 1-8 stores a copy, Shift+1-3 takes one back.

const REACH: float = 2.6

var _m: Node
var _text: Label


func _ready() -> void:
	_m = get_parent().get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	offset_left = -440
	offset_right = -20
	offset_top = -200
	offset_bottom = 200
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 15)
	add_child(_text)


func _where() -> String:
	var me: Node3D = _me()
	if me == null or not _m.session.phase in ["globe", "flight"]:
		return ""
	for spot: String in ["carousel", "locker"]:
		if me.global_position.distance_to(_m.run.plane.spot(spot)) <= REACH:
			return spot
	return ""


func _me() -> Node3D:
	return _m.players.get_node_or_null(str(_m.multiplayer.get_unique_id()))


func _process(_delta: float) -> void:
	var lug: Node = _m.economy.luggage
	var me_id: int = _m.multiplayer.get_unique_id()
	if lug.pending.has(me_id) and not visible:
		visible = true
	if not visible:
		return
	var inv: RefCounted = _m.economy.inventory(me_id)
	var lines: PackedStringArray = ["LUGGAGE  %d/%d types   (L closes)" % [inv.counts.size(), inv.slots]]
	var i: int = 1
	for id: String in inv.counts:
		lines.append("[%d] %s x%d" % [i, _m.economy.item(id).get("name", id), inv.counts[id]])
		i += 1
	if lug.pending.has(me_id):
		lines.append("\nFULL! New: %s.  1-%d swaps that item out (sold), 0 sells the new one" % [_m.economy.item(str(lug.pending[me_id][0])).get("name", ""), inv.slots])
	var where: String = _where()
	if where == "carousel":
		lines.append("\nCAROUSEL: 1-8 puts one on, Shift+number takes one")
		for k: int in lug.carousel.size():
			lines.append("  [Shift+%d] %s (from P%d)" % [k + 1, _m.economy.item(str(lug.carousel[k][0])).get("name", ""), int(lug.carousel[k][1])])
	elif where == "locker":
		var box: Array = lug.lockers.get(me_id, [])
		lines.append("\nLOCKER %d/3: 1-8 stores one, Shift+number takes one" % box.size())
		for k: int in box.size():
			lines.append("  [Shift+%d] %s" % [k + 1, _m.economy.item(str(box[k])).get("name", "")])
	if not lug.souvenirs.is_empty():
		lines.append("\nSOUVENIRS (no slot):")
		for s: Array in lug.souvenirs:
			var d: Dictionary = lug.souvenir_info(str(s[0]))
			lines.append("  %s%s: %s" % [d.get("name", ""), " (S)" if s[1] else "", d.get("text", "")])
	_text.text = "\n".join(lines)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: InputEventKey = event
	if key.keycode == KEY_L:
		visible = not visible
		get_viewport().set_input_as_handled()
		return
	if not visible or key.keycode < KEY_0 or key.keycode > KEY_9:
		return
	var n: int = key.keycode - KEY_1  # 0-based slot; KEY_0 gives -1
	var lug: Node = _m.economy.luggage
	if lug.pending.has(_m.multiplayer.get_unique_id()):
		lug.request_swap.rpc_id(1, n)
	elif _where() == "carousel":
		(lug.request_take if key.shift_pressed else lug.request_put).rpc_id(1, n)
	elif _where() == "locker":
		lug.request_locker.rpc_id(1, n, not key.shift_pressed)
	else:
		return
	get_viewport().set_input_as_handled()
