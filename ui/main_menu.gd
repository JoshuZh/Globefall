extends Node
## Entry point. Host / Join menu (placeholder UI). Shortcuts after `--`:
##   --host          host straight away
##   --join <ip>     join straight away
##   --continue      host the saved run (user://run.json)
##   --bot           debug: auto-move, shoot and print SYNC lines

const ArenaScene := preload("res://levels/arena.tscn")
const InputSetup := preload("res://core/input_setup.gd")
const SaveGame := preload("res://core/save_game.gd")

var _menu: Control
var _address: LineEdit
var _status: Label
var _bot: bool = false
var _resume: Dictionary = {}


func _ready() -> void:
	InputSetup.ensure_actions()
	_build_menu()
	Net.connected.connect(_start_match)
	Net.connection_failed.connect(func() -> void: _status.text = "Could not connect.")
	Net.disconnected.connect(func() -> void: _end_match("Host left the game."))
	Net.steam.lobby_ready.connect(func(_id: int) -> void:
		_set_title("Host (Steam)")
		_start_match())
	Net.steam.failed.connect(func(reason: String) -> void: _status.text = reason)
	Net.steam.start()  # so invites accepted from the friends list reach us
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_bot = args.has("--bot")
	var lobby: int = Net.steam.lobby_from_args(OS.get_cmdline_args() + args)
	if lobby != 0:
		_set_title("Client (Steam)")
		Net.steam.join_lobby(lobby)
		_status.text = Net.steam.status
	elif args.has("--steam-host"):
		_on_steam_host()
	elif args.has("--continue"):
		_on_continue()
	elif args.has("--host"):
		_on_host()
	elif args.has("--join"):
		var i: int = args.find("--join")
		if i + 1 < args.size():
			_address.text = args[i + 1]
		_on_join()


func _on_host() -> void:
	var err: Error = Net.host()
	if err != OK:
		_status.text = "Could not host (error %d). Is the port in use?" % err
		return
	_set_title("Host")
	_start_match()


func _on_steam_host() -> void:
	if not Net.steam.host_lobby():
		_status.text = Net.steam.status
		return
	_status.text = Net.steam.status


## Host a saved run (written on the globe map between cities).
func _on_continue() -> void:
	_resume = SaveGame.load_run(SaveGame.RUN_PATH)
	_on_host()


func _on_join() -> void:
	var err: Error = Net.join(_address.text.strip_edges())
	if err != OK:
		_status.text = "Could not start joining (error %d)." % err
		return
	_set_title("Client")
	_status.text = "Connecting to %s..." % _address.text


func _start_match() -> void:
	if has_node("Match"):
		return
	var arena: Node = ArenaScene.instantiate()
	arena.name = "Match"
	arena.set("bot", _bot)
	arena.set("resume", _resume)
	arena.set("stamps", SaveGame.load_profile().get("stamps", []))
	arena.set("my_class", _class_choice())
	_resume = {}
	add_child(arena)
	_menu.hide()


func _end_match(reason: String) -> void:
	var arena: Node = get_node_or_null("Match")
	if arena != null:
		arena.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu.show()
	_status.text = reason


func _set_title(role: String) -> void:
	DisplayServer.window_set_title("Globefall - %s" % role)


func _build_menu() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_menu = VBoxContainer.new()
	_menu.position = Vector2(40, 40)
	_menu.custom_minimum_size = Vector2(320, 0)
	layer.add_child(_menu)
	var title := Label.new()
	title.text = "GLOBEFALL  (M7 test build)"
	title.add_theme_font_size_override("font_size", 28)
	_menu.add_child(title)
	var host := Button.new()
	host.text = "Host game"
	host.pressed.connect(_on_host)
	_menu.add_child(host)
	var saved: Dictionary = SaveGame.load_run(SaveGame.RUN_PATH)
	if not saved.is_empty():
		var cont := Button.new()
		cont.text = "Continue run (%d cities freed)" % (saved.get("grades", []) as Array).size()
		cont.pressed.connect(_on_continue)
		_menu.add_child(cont)
	_address = LineEdit.new()
	_address.text = "127.0.0.1"
	_address.placeholder_text = "Host IP address"
	_menu.add_child(_address)
	var join := Button.new()
	join.text = "Join game"
	join.pressed.connect(_on_join)
	_menu.add_child(join)
	var steam_host := Button.new()
	steam_host.text = "Host on Steam (friends join from your invite)"
	steam_host.pressed.connect(_on_steam_host)
	_menu.add_child(steam_host)
	var steam_note := Label.new()
	steam_note.text = "To join a friend on Steam: accept their invite, or right-click them in your Steam friends list and pick Join Game."
	steam_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu.add_child(steam_note)
	_menu.add_child(_pixel_picker())
	_menu.add_child(_class_picker())
	_menu.add_child(_stamp_picker())
	_status = Label.new()
	_menu.add_child(_status)


## M8: pick a class (locked ones show how to unlock them). Saved in the profile.
func _class_picker() -> Control:
	var pick := OptionButton.new()
	var profile: Dictionary = SaveGame.load_profile()
	var all: Dictionary = preload("res://core/game_data.gd").load_json("classes.json")
	for c: Array in preload("res://core/unlocks.gd").classes(profile):
		var d: Dictionary = all[c[0]]
		pick.add_item("Class: %s (%d HP)%s" % [d.get("name", c[0]), int(d.get("max_hp", 100)), "" if c[1] else "   locked: %s" % d.get("unlock", {}).get("text", "")])
		pick.set_item_metadata(pick.item_count - 1, c[0])
		pick.set_item_disabled(pick.item_count - 1, not c[1])
		if c[0] == str(profile.get("class", "courier")) and c[1]:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i: int) -> void: SaveGame.save_profile_key("class", str(pick.get_item_metadata(i))))
	return pick


func _class_choice() -> String:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var i: int = args.find("--class")
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]  # debug and bots
	return str(SaveGame.load_profile().get("class", "courier"))


## Passport Stamps (M6C): unlocked ones can be ticked, up to 5.
func _stamp_picker() -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "Passport Stamps (up to 5)"
	box.add_child(title)
	var rules: RefCounted = preload("res://run/run_rules.gd").new()
	var profile: Dictionary = SaveGame.load_profile()
	var open: Array = rules.unlocked(profile)
	var on: Array = (profile.get("stamps", []) as Array).duplicate()
	for id: String in rules._stamps:
		if not rules._stamps[id] is Dictionary:
			continue
		var s: Dictionary = rules._stamps[id]
		var c := CheckBox.new()
		var u: Dictionary = s.get("unlock", {})
		c.text = "%s: %s" % [s["name"], s["text"]] if open.has(id) else "(locked: %s %d) %s" % [str(u.get("stat", "")).replace("_", " "), int(u.get("at", 0)), s["name"]]
		c.disabled = not open.has(id)
		c.button_pressed = on.has(id) and open.has(id)
		c.toggled.connect(func(pressed: bool) -> void:
			if pressed and not on.has(id) and on.size() < 5:
				on.append(id)
			elif not pressed:
				on.erase(id)
			c.set_pressed_no_signal(on.has(id))
			SaveGame.save_stamps(on))
		box.add_child(c)
	return box


func _pixel_picker() -> Control:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = "Pixel filter"
	row.add_child(label)
	var pick := OptionButton.new()
	pick.add_item("Off", 0)
	for s: int in range(Visual.MIN_STRENGTH, Visual.MAX_STRENGTH + 1):
		pick.add_item("%dx" % s, s)
	pick.select(pick.get_item_index(Visual.pixel_strength if Visual.pixel_filter else 0))
	pick.item_selected.connect(func(i: int) -> void:
		var id: int = pick.get_item_id(i)
		if id == 0:
			Visual.set_pixel_filter(false)
		else:
			Visual.set_pixel_strength(id))
	row.add_child(pick)
	return row
