extends CanvasLayer
## Placeholder HUD: crosshair, HP, level, wave, Doom, banners, controls.

const STAGE_COLORS: Array[Color] = [Color(0.95, 0.85, 0.55), Color(0.95, 0.6, 0.35), Color(0.95, 0.35, 0.25), Color(1.0, 0.15, 0.15)]
const TOAST_TIME: float = 1.5

var _info: Label
var _crosshair: Control  # ui/crosshair.gd
var _wave: Label
var _banner: Label
var _doom_bar: ProgressBar
var _doom_label: Label
var _toast: Label
var _toast_t: float = 0.0
var _boss_label: Label
var _boss_bar: ProgressBar
var _taunt: Label  # ruler taunt subtitle (M6B)
var _news: Label  # plane news ticker, one line at a time (M6B layout fix)


func _ready() -> void:
	_crosshair = preload("res://ui/crosshair.gd").new()
	_crosshair.name = "Crosshair"
	add_child(_crosshair)
	var markers: Control = preload("res://ui/enemy_markers.gd").new()
	markers.name = "EnemyMarkers"
	add_child(markers)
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
	_taunt = _label("", 20, Control.PRESET_BOTTOM_WIDE)
	_taunt.offset_top = -150
	_taunt.offset_bottom = -110
	_taunt.add_theme_color_override("font_color", Color(1.0, 0.82, 0.55))
	_news = _label("", 18, Control.PRESET_BOTTOM_WIDE)
	_news.offset_top = -190
	_news.offset_bottom = -160
	_news.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	_boss_label = _label("", 18, Control.PRESET_TOP_WIDE)
	_boss_label.offset_top = 70
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_bar.offset_left = -260
	_boss_bar.offset_right = 260
	_boss_bar.offset_top = 122
	_boss_bar.offset_bottom = 138
	_boss_bar.modulate = Color(1.0, 0.35, 0.25)
	add_child(_boss_bar)
	_info = _label("", 16, Control.PRESET_BOTTOM_WIDE)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_info.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_info.offset_left = 16
	_info.offset_top = -145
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
	var photo: bool = s.phase == "photocard"
	for c: Control in [_info, _crosshair, _wave, _doom_bar, _doom_label, _boss_label, _boss_bar]:
		c.visible = not photo
	if photo:
		_banner.visible = false
		return
	_boss_hud(m.city)
	var me: Node = players.get_node_or_null(str(mp.get_unique_id()))
	var me_text: String = "-"
	if me != null:
		me_text = "HP %d / %d   Level %d   XP %d / %d   Cash $%d%s" % [ceili(minf(me.hp, me.max_hp)), ceili(me.max_hp), me.level, int(me.xp), int(me.xp_next), me.cash, ("   OUTRAGE -15% damage" if me.outrage > 0.0 else "") + ("   GUN JAMMED (heatwave)" if me.jam > 0.0 else ("   Heat %d%%" % int(me.heat) if me.heat > 1.0 else ""))]
	me_text += _kit_line(me)
	_info.text = "%s  |  players %d  |  %s\n%s\nWASD move  Mouse aim  LMB fire  Space jump  Shift sprint (tap: stays on)  C crouch (sprint+C slide)  E revive / shop  Q item  RMB secondary  F special  V dodge  R ultimate  G ready\nF3 pixels  F4/F5 pixel size  Esc free mouse%s" % [
		"HOST" if mp.is_server() else "CLIENT", players.get_child_count(), me_text, _status_line(me, s),
		("  F8 +Doom  F9 clear wave (host, debug)" if mp.is_server() and OS.is_debug_build() else "") + ("  F6 invite (Steam)" if Net.steam.lobby_id != 0 else "")]
	var on_plane: bool = s.phase in ["globe", "flight"]
	_wave.text = ("ON THE PLANE   |   Hull %d%%   |   City %d of %d next" % [int(m.run.plane.hull), m.run.route.size() + 1, int(m.run.cfg.get("cities_per_run", 3))]) if on_plane else "%s  |  %s of %d   |   Enemies left %d   |   Second Winds %d%s" % [m.city.data.get("name", ""), s.wave_name(), s.wave_count(), s.enemies_left, s.second_winds, _civilian_text(m.city)]
	_taunt.text = m.run.story.taunt
	var news: PackedStringArray = m.run.story.news.split("\n", false)
	_news.text = ("NEWS  " + news[int(Time.get_ticks_msec() / 5000) % news.size()]) if on_plane and not news.is_empty() else ""
	_banner.text = _banner_text(s)
	_banner.visible = not get_node("Shop").visible and not get_node("Globe")._full
	var stage: int = s.doom.stage_index()
	_doom_label.text = "DOOM %d%%  %s" % [int(s.doom.value), s.doom.stage_name().to_upper()]
	_doom_label.add_theme_color_override("font_color", STAGE_COLORS[stage % STAGE_COLORS.size()])
	_doom_bar.value = s.doom.value
	_doom_bar.modulate = STAGE_COLORS[stage % STAGE_COLORS.size()]


func _boss_hud(city: Node) -> void:
	var on: bool = city.boss != null and city.boss.active
	_boss_label.visible = on
	_boss_bar.visible = on
	if not on:
		return
	_boss_bar.max_value = city.boss.max_hp
	_boss_bar.value = city.boss.hp
	var hint: String = "VENTS OPEN: shoot the glowing vents on its back!" if city.boss.vents_open() else "Armoured. Dodge the red strip, then shoot the vents that open after a slam"
	var rules: RefCounted = get_parent().run.rules
	var ally: String = ("   + ALLY %s (%d left)" % [str(get_parent().run.city_info(rules.ally).get("ruler", "")).to_upper(), rules.ally_uses]) if rules.ally != "" else ""
	_boss_label.text = "%s%s\n%s" % [city.display_name().to_upper(), ally, hint]
	_boss_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3) if city.boss.vents_open() else Color(1, 1, 1))


func _civilian_text(city: Node) -> String:
	var people: Array = city.civilians._people.values()
	if people.is_empty():
		return ""
	var safe: int = people.filter(func(c: Node) -> bool: return c.get_meta("hp") > 0.0).size()
	return "   |   Civilians safe %d/%d" % [safe, people.size()]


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
		"liberation":
			return "%s LIBERATED!\n%s is finished. Doom -5%%, a free crate each" % [str(get_parent().city.data.get("name", "")).to_upper(), get_parent().city.data.get("ruler", "")]
		"victory":
			var run: Node = get_parent().run
			if run.grades.size() > 0:
				var lines: PackedStringArray = []
				for a: Array in run.story.awards:
					lines.append("%s %s: %s" % ["You" if a[0] == get_parent().multiplayer.get_unique_id() else "P%d" % (_seat(a[0]) + 1), a[1].to_upper(), a[2]])
				return "RUN COMPLETE! %d cities freed (%s). New run in %d\n%s" % [run.grades.size(), " ".join(PackedStringArray(run.grades)), ceili(maxf(s.timer, 0.0)), "\n".join(lines)]
			return "CITY HELD! All waves cleared\nRestarting in %d" % ceili(maxf(s.timer, 0.0))
		"active":
			return get_parent().city.field_weather.status()
		"globe":
			return "Vote at the map table (keys 1-3). Hold E at the back to repair"
		"flight":
			var r: Node = get_parent().run
			var ev: String = r.events.status(get_parent().players.get_child_count())
			return ev if ev != "" else "Flying to %s...   Hull %d%%" % [str(r.city_info(r.chosen).get("name", r.chosen)), int(r.plane.hull)]
		"run_over":
			return "RUN OVER: no Second Winds left\nRestarting in %d" % ceili(maxf(s.timer, 0.0))
	return ""


## Class ability cooldowns (M8): "RMB Parcel bomb ready", etc.
func _kit_line(me: Node) -> String:
	if me == null or me._stats.is_empty():
		return ""
	var s: Dictionary = get_parent().kit.st(me.peer_id)
	var parts: PackedStringArray = []
	for e: Array in [["RMB", "secondary", "sec"], ["F", "special", "spec"], ["V", "dodge", "dodge"], ["R", "ult", "ult"]]:
		if me._stats.has(e[1]):
			var t: float = float(s[e[2]])
			parts.append("%s %s %s" % [e[0], me._stats[e[1]].get("name", "Dodge"), "ready" if t <= 0.0 else "%ds" % ceili(t)])
	return "\n" + "   ".join(parts)


func _seat(peer: int) -> int:
	var p: Node = get_parent().players.get_node_or_null(str(peer))
	return p.get_index() if p != null else 0
