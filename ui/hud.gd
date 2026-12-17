extends CanvasLayer
## Placeholder HUD: crosshair, HP, level, wave, Doom, banners, controls.

const STAGE_COLORS: Array[Color] = [Color(0.95, 0.85, 0.55), Color(0.95, 0.6, 0.35), Color(0.95, 0.35, 0.25), Color(1.0, 0.15, 0.15)]
const TOAST_TIME: float = 1.5

var _info: Label
var _crosshair: Label
var _wave: Label
var _banner: Label
var _doom_bar: ProgressBar
var _doom_label: Label
var _toast: Label
var _toast_t: float = 0.0


func _ready() -> void:
	_crosshair = _label("+", 28, Control.PRESET_CENTER)
	_wave = _label("", 22, Control.PRESET_TOP_WIDE)
	_wave.offset_top = 10
	_banner = _label("", 28, Control.PRESET_HCENTER_WIDE)
	_banner.offset_top = -200
	_banner.offset_bottom = -110
	_toast = _label("", 20, Control.PRESET_HCENTER_WIDE)
	_toast.offset_top = 80
	_toast.offset_bottom = 110
	_doom_label = _label("", 18, Control.PRESET_TOP_RIGHT)
	_doom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_doom_label.offset_left = -300
	_doom_label.offset_right = -16
	_doom_label.offset_top = 44
	_doom_bar = ProgressBar.new()
	_doom_bar.show_percentage = false
	_doom_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_doom_bar.offset_left = -256
	_doom_bar.offset_right = -16
	_doom_bar.offset_top = 72
	_doom_bar.offset_bottom = 84
	add_child(_doom_bar)
	_info = _label("", 16, Control.PRESET_BOTTOM_WIDE)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_info.offset_left = 16
	_info.offset_top = -120
	_info.offset_bottom = -10
	var visual: Node = get_node_or_null("/root/Visual")
	if visual != null:
		visual.changed.connect(func() -> void: _show_toast(visual.describe()))
	get_parent().get_node("Economy").notice.connect(_show_toast)


func _label(text: String, size: int, preset: Control.LayoutPreset) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0.08, 0.06, 0.12))
	l.add_theme_constant_override("outline_size", 6)
	l.set_anchors_and_offsets_preset(preset)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(l)
	return l


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast_t = TOAST_TIME


func _process(delta: float) -> void:
	_toast_t -= delta
	_toast.visible = _toast_t > 0.0
	var m: Node = get_parent()
	var mp: MultiplayerAPI = m.multiplayer
	var players: Node = m.get_node("Players")
	var s: Node = m.get_node("Session")
	var me: Node = players.get_node_or_null(str(mp.get_unique_id()))
	var me_text: String = "-"
	if me != null:
		me_text = "HP %d / %d   Level %d   XP %d / %d   Cash $%d%s" % [ceili(me.hp), int(me.max_hp), me.level, int(me.xp), int(me.xp_next), me.cash, "   OUTRAGE -15% damage" if me.outrage > 0.0 else ""]
	_info.text = "%s  |  players %d  |  %s\n%s\nWASD move  Mouse aim  LMB fire  Space jump  Shift sprint  E revive (hold) / shop  Q item  G ready\nF3 pixels  F4/F5 pixel size  Esc free mouse%s" % [
		"HOST" if mp.is_server() else "CLIENT", players.get_child_count(), me_text, _status_line(me, s),
		"  F8 +Doom  F9 clear wave (host, debug)" if mp.is_server() and OS.is_debug_build() else ""]
	_wave.text = "%s of %d   |   Enemies left %d   |   Second Winds %d" % [s.wave_name(), s.wave_count(), s.enemies_left, s.second_winds]
	_banner.text = _banner_text(s)
	_banner.visible = not get_node("Shop").visible
	var stage: int = s.doom.stage_index()
	_doom_label.text = "DOOM %d%%  %s" % [int(s.doom.value), s.doom.stage_name().to_upper()]
	_doom_label.add_theme_color_override("font_color", STAGE_COLORS[stage % STAGE_COLORS.size()])
	_doom_bar.value = s.doom.value
	_doom_bar.modulate = STAGE_COLORS[stage % STAGE_COLORS.size()]


func _status_line(me: Node, s: Node) -> String:
	if me == null:
		return ""
	if me.dead:
		return "You bled out. Back next wave."
	if me.downed:
		return "DOWNED: a teammate can hold E near you to revive (%ds left)" % maxi(0, ceili(20.0 - me.bleed))
	for p: Node in me.get_parent().get_children():
		if p != me and p.downed and p.position.distance_to(me.position) <= 2.2:
			return "Hold E to revive %s" % p.name
	return ""


func _banner_text(s: Node) -> String:
	match s.phase:
		"intermission":
			return "%s in %d   (ready %d/%d, press G)\nShop: walk to the Quartermaster and press E" % [s.wave_name(), ceili(maxf(s.timer, 0.0)), s.ready_count, get_parent().players.get_child_count()]
		"victory":
			return "CITY HELD! All waves cleared\nRestarting in %d" % ceili(maxf(s.timer, 0.0))
		"run_over":
			return "RUN OVER: no Second Winds left\nRestarting in %d" % ceili(maxf(s.timer, 0.0))
	return ""
