extends Control
## Supply-drop scanner: a strip of item tags scrolls, slows and locks on the
## item the host already rolled. Military styling, no casino imagery. The
## strip is filled by the real odds (no rigged near-misses). Local only:
## never pauses teammates. Space or the button skips. Cursed offers ask.

const TAG_W: float = 150.0
const SPIN_TIME: float = 3.2
const HOLD_TIME: float = 2.2
const LAND_INDEX: int = 20

var _match: Node
var _economy: Node
var _queue: Array = []
var _result: Dictionary = {}
var _t: float = 0.0
var _strip: HBoxContainer
var _window: Control
var _caption: Label
var _skip: Button
var _cursed: VBoxContainer
var _cursed_label: Label


func _ready() -> void:
	_match = get_parent().get_parent()
	_economy = _match.get_node("Economy")
	_economy.crate_opened.connect(func(r: Dictionary) -> void: _queue.append(r))
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	offset_left = -380
	offset_right = 380
	offset_top = -350
	offset_bottom = -150
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.07, 0.94)
	style.border_color = Color(0.45, 0.5, 0.3)
	style.set_border_width_all(3)
	bg.add_theme_stylebox_override("panel", style)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var title := Label.new()
	title.text = "SUPPLY DROP SCANNER"
	title.position = Vector2(14, 8)
	title.add_theme_color_override("font_color", Color(0.6, 0.85, 0.5))
	add_child(title)
	_window = Control.new()
	_window.clip_contents = true
	_window.position = Vector2(10, 40)
	_window.size = Vector2(740, 70)
	add_child(_window)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 0)
	_window.add_child(_strip)
	var marker := ColorRect.new()
	marker.color = Color(0.6, 0.95, 0.5)
	marker.size = Vector2(4, 86)
	marker.position = Vector2(378, 32)
	add_child(marker)
	_caption = Label.new()
	_caption.position = Vector2(14, 118)
	_caption.add_theme_font_size_override("font_size", 22)
	add_child(_caption)
	_skip = Button.new()
	_skip.text = "Skip (Space)"
	_skip.position = Vector2(620, 6)
	_skip.pressed.connect(_finish_spin)
	add_child(_skip)
	_cursed = VBoxContainer.new()
	_cursed.position = Vector2(14, 118)
	_cursed_label = Label.new()
	_cursed_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_cursed.add_child(_cursed_label)
	var row := HBoxContainer.new()
	for accept: bool in [true, false]:
		var b := Button.new()
		b.text = "Take it" if accept else "Leave it"
		b.pressed.connect(func() -> void: _answer_cursed(accept))
		row.add_child(b)
	_cursed.add_child(row)
	add_child(_cursed)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and _t < SPIN_TIME and event.is_action_pressed("skip"):
		_finish_spin()


func _process(delta: float) -> void:
	if not visible:
		if _queue.is_empty():
			return
		_start(_queue.pop_front())
	_t += delta
	var land: float = LAND_INDEX * TAG_W - _window.size.x * 0.5 + TAG_W * 0.5
	var k: float = clampf(_t / SPIN_TIME, 0.0, 1.0)
	_strip.position.x = -land * (1.0 - pow(1.0 - k, 3.0))
	if k >= 1.0 and _caption.text == "":
		_reveal()
	if _t > SPIN_TIME + HOLD_TIME and not _cursed.visible:
		visible = false


func _start(r: Dictionary) -> void:
	_result = r
	_t = 0.0
	for c: Node in _strip.get_children():
		c.queue_free()
	var ids: Array = (r.get("strip", []) as Array).duplicate()
	ids.resize(maxi(ids.size(), LAND_INDEX + 4))
	ids[LAND_INDEX] = r["item"]
	for id: Variant in ids:
		_strip.add_child(_tag(str(id) if id != null else ""))
	_caption.text = ""
	_cursed.visible = false
	_skip.visible = true
	visible = true


func _tag(id: String) -> Control:
	var it: Dictionary = _economy.item(id)
	var r: Dictionary = _economy.loot.rarity(str(it.get("rarity", "scrap")))
	var tag := PanelContainer.new()
	tag.custom_minimum_size = Vector2(TAG_W, 70)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(r.get("color", "#777777")).darkened(0.55)
	style.border_color = Color(r.get("color", "#777777"))
	style.set_border_width_all(2)
	tag.add_theme_stylebox_override("panel", style)
	var l := Label.new()
	l.text = str(it.get("name", "?"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	tag.add_child(l)
	return tag


func _finish_spin() -> void:
	_t = maxf(_t, SPIN_TIME)


func _reveal() -> void:
	_skip.visible = false
	var it: Dictionary = _economy.item(_result["item"])
	var r: Dictionary = _economy.loot.rarity(_result["rarity"])
	_caption.text = "%s: %s. %s" % [r.get("name", ""), it.get("name", ""), it.get("desc", "")]
	_caption.add_theme_color_override("font_color", Color(r.get("color", "#ffffff")))
	_caption.add_theme_font_size_override("font_size", 18 + 3 * _economy.loot.rarity_rank(_result["rarity"]))
	var cursed: String = _result.get("cursed", "")
	if cursed != "":
		var c: Dictionary = _economy.item(cursed)
		_cursed_label.text = "The crate also holds %s. %s" % [c.get("name", ""), c.get("desc", "")]
		_caption.position.y = 118
		_cursed.position.y = 146
		_cursed.visible = true
		_match.camera.ui_open = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _answer_cursed(accept: bool) -> void:
	_economy.request_cursed.rpc_id(1, accept)
	_cursed.visible = false
	_match.camera.ui_open = _match.get_node("HUD/Shop").visible
	visible = false
