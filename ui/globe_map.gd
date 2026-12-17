extends Control
## The globe map between cities (M6), on the plane's map table (M6A).
## Cards for the next stops are always shown on the plane (closed ones say
## why); the globe itself opens when you stand at the map table. Each
## player votes with 1-3 (or clicks a card). Most votes wins
## when everyone has voted or the timer runs out (ties: the first card).
## Drawn with lines and dots only: a turning globe with a lat/long grid.

const GameData := preload("res://core/game_data.gd")
const SEA: Color = Color(0.12, 0.16, 0.3)
const GRID: Color = Color(0.35, 0.45, 0.7, 0.5)
const PIN: Color = Color(1.0, 0.8, 0.35)
const DONE: Color = Color(0.4, 0.95, 0.6)

var _m: Node
var _title: Label
var _cards: VBoxContainer
var _spin: float = 0.0
var _shown_options: Array = []
var _full: bool = false  # standing at the map table
var _orders: Label  # Emergency Orders on the table (M6C), keys 4-6


func _ready() -> void:
	_m = get_parent().get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = Label.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 50  # under the HUD top bar
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 26)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 8)
	add_child(_title)
	_cards = VBoxContainer.new()
	_cards.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_cards.offset_left = -400
	_cards.offset_right = -30
	_cards.offset_top = -140
	_cards.add_theme_constant_override("separation", 12)
	add_child(_cards)
	_orders = Label.new()
	_orders.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)  # left: the cards take the right
	_orders.offset_left = 30
	_orders.offset_right = 560
	_orders.offset_top = -120
	_orders.offset_bottom = 120
	_orders.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_orders.add_theme_font_size_override("font_size", 17)
	_orders.add_theme_color_override("font_outline_color", Color.BLACK)
	_orders.add_theme_constant_override("outline_size", 6)
	add_child(_orders)
	visible = false


func _process(delta: float) -> void:
	_m.run.plane.tv.text = _m.run.story.news
	var on: bool = _m.session.phase == "globe"
	visible = on
	if not on:
		return
	_spin += delta * 0.15
	var run: Node = _m.run
	var ids: Array = run.legs.map(func(l: Dictionary) -> String: return l["id"])
	if ids != _shown_options:
		_build_cards(ids)
	var me: Node3D = _m.players.get_node_or_null(str(_m.multiplayer.get_unique_id()))
	_full = me != null and me.global_position.distance_to(run.plane.spot("map_table")) < 4.0
	var mine: String = str(run.votes.get(_m.multiplayer.get_unique_id(), ""))
	for i: int in _cards.get_child_count():
		var b: Button = _cards.get_child(i)
		var leg: Dictionary = run.legs[i]
		var id: String = leg["id"]
		var info: Dictionary = run.city_info(id)
		b.disabled = not leg["open"]
		var ally: String = str(run.rules.alliances.get(id, ""))
		b.text = "[%d] %s  %d km%s\n%s, \"%s\"%s\n%s" % [i + 1, str(info.get("name", id)).to_upper(), int(leg["km"]), "  (your vote)" if mine == id else "",
			info.get("ruler", ""), info.get("title", ""), ("  + ALLY " + str(run.city_info(ally).get("ruler", ""))) if ally != "" else "", ("CLOSED: " + str(leg["why"])) if not leg["open"] else "Weather: %s    Votes: %d%s" % [info.get("weather", {}).get("name", "clear"), run.votes.values().count(id), ("   (" + str(leg["why"]) + ")") if leg["why"] != "" else ""]]
	_title.text = "WHERE NEXT?  City %d of %d   Doom %d%%\nHull %d%%   Vote with 1-%d.  Take-off in %d" % [run.route.size() + 1, int(run.cfg.get("cities_per_run", 3)),
		int(_m.session.doom.value), int(run.plane.hull), run.legs.size(), ceili(maxf(_m.session.timer, 0.0))]
	_orders.text = _order_text(run)
	queue_redraw()


func _build_cards(options: Array) -> void:
	_shown_options = options.duplicate()
	for c: Node in _cards.get_children():
		c.queue_free()
		_cards.remove_child(c)
	for i: int in options.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(370, 92)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 17)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: vote(options[i]))
		_cards.add_child(b)


func _order_text(run: Node) -> String:
	if run.rules.offers.is_empty():
		return ""
	var mine: String = str(run.rules.votes.get(_m.multiplayer.get_unique_id(), ""))
	var lines: PackedStringArray = ["EMERGENCY ORDER (lasts the run). Vote with 4-6:"]
	for i: int in run.rules.offers.size():
		var o: Dictionary = run.rules.order_info(run.rules.offers[i])
		lines.append("[%d] %s: %s   votes %d%s" % [i + 4, o.get("name", ""), o.get("text", ""), run.rules.votes.values().count(run.rules.offers[i]), "  (yours)" if mine == run.rules.offers[i] else ""])
	if not run.rules.orders.is_empty():
		lines.append("In force: " + ", ".join(PackedStringArray(run.rules.orders.map(func(o: String) -> String: return str(run.rules.order_info(o).get("name", o))))))
	return "\n".join(lines)


func vote(city_id: String) -> void:
	_m.run.request_vote.rpc_id(1, city_id)


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	var n: int = (event as InputEventKey).keycode - KEY_1
	if n >= 3 and n - 3 < _m.run.rules.offers.size():
		_m.run.request_order.rpc_id(1, _m.run.rules.offers[n - 3])
		get_viewport().set_input_as_handled()
		return
	if n >= 0 and n < _m.run.legs.size() and _m.run.legs[n]["open"]:
		vote(_m.run.legs[n]["id"])
		get_viewport().set_input_as_handled()


func _draw() -> void:
	_title.visible = _full
	if not _full:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.08, 0.92))
	var c: Vector2 = Vector2(size.x * 0.36, size.y * 0.55)
	var r: float = minf(size.x, size.y) * 0.36
	draw_circle(c, r, SEA)
	for lat: int in range(-60, 90, 30):
		_line_lat(c, r, float(lat))
	for lon: int in range(0, 360, 30):
		_line_lon(c, r, float(lon))
	draw_arc(c, r, 0, TAU, 96, GRID, 2.0)
	var pins: Dictionary = _m.run.cfg.get("pins", {})
	var route: Array = _m.run.route
	for i: int in range(1, route.size()):
		_arc(c, r, pins.get(route[i - 1], [0, 0]), pins.get(route[i], [0, 0]), DONE)
	for id: String in pins:
		var p: Variant = _project(c, r, pins[id][0], pins[id][1])
		if p == null:
			continue
		var col: Color = DONE if route.has(id) else (PIN if _m.run.options.has(id) else Color(0.6, 0.6, 0.7))
		draw_circle(p, 7.0, col)
		draw_string(get_theme_default_font(), p + Vector2(10, 5), str(_m.run.city_info(id).get("name", id)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)


## Orthographic projection; null on the far side.
func _project(c: Vector2, r: float, lat: float, lon: float) -> Variant:
	var la: float = deg_to_rad(lat)
	var lo: float = deg_to_rad(lon) + _spin
	var v := Vector3(cos(la) * sin(lo), sin(la), cos(la) * cos(lo))
	v = v.rotated(Vector3.RIGHT, -0.3)
	if v.z < 0.0:
		return null
	return c + Vector2(v.x, -v.y) * r


func _line_lat(c: Vector2, r: float, lat: float) -> void:
	var prev: Variant = null
	for i: int in 49:
		var p: Variant = _project(c, r, lat, i * 7.5)
		if p != null and prev != null:
			draw_line(prev, p, GRID, 1.0)
		prev = p


func _line_lon(c: Vector2, r: float, lon: float) -> void:
	var prev: Variant = null
	for i: int in 25:
		var p: Variant = _project(c, r, -90.0 + i * 7.5, lon)
		if p != null and prev != null:
			draw_line(prev, p, GRID, 1.0)
		prev = p


func _arc(c: Vector2, r: float, a: Array, b: Array, col: Color) -> void:
	var prev: Variant = null
	for i: int in 33:
		var t: float = i / 32.0
		var p: Variant = _project(c, r, lerpf(a[0], b[0], t), lerp_angle_deg(a[1], b[1], t))
		if p != null and prev != null:
			draw_line(prev, p, col, 3.0)
		prev = p


static func lerp_angle_deg(a: float, b: float, t: float) -> float:
	return rad_to_deg(lerp_angle(deg_to_rad(a), deg_to_rad(b), t))
