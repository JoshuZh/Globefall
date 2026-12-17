extends CanvasLayer
## Placeholder HUD: crosshair, role, HP and controls.

var _info: Label
var _crosshair: Label


func _ready() -> void:
	_crosshair = Label.new()
	_crosshair.text = "+"
	_crosshair.add_theme_font_size_override("font_size", 28)
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_crosshair)
	_info = Label.new()
	_info.position = Vector2(16, 12)
	add_child(_info)


func _process(_delta: float) -> void:
	var match_node: Node = get_parent()
	var mp: MultiplayerAPI = match_node.multiplayer
	var players: Node = match_node.get_node("Players")
	var me: Node = players.get_node_or_null(str(mp.get_unique_id()))
	var hp_text: String = "-" if me == null else "%d / %d" % [ceili(me.get("hp")), int(me.get("max_hp"))]
	_info.text = "%s  |  players %d  |  HP %s\nWASD move  Mouse aim  LMB fire  Space jump  Shift sprint  F3 pixels  Esc free mouse" % [
		"HOST" if mp.is_server() else "CLIENT", players.get_child_count(), hp_text]
