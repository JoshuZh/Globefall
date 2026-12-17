extends RefCounted
## Registers input actions in code so bindings live in one readable place.
## Keyboard + mouse and gamepad. Rebinding arrives at M10.

const DEADZONE: float = 0.2


static func ensure_actions() -> void:
	_add("move_left", [_key(KEY_A), _axis(JOY_AXIS_LEFT_X, -1.0)])
	_add("move_right", [_key(KEY_D), _axis(JOY_AXIS_LEFT_X, 1.0)])
	_add("move_forward", [_key(KEY_W), _axis(JOY_AXIS_LEFT_Y, -1.0)])
	_add("move_back", [_key(KEY_S), _axis(JOY_AXIS_LEFT_Y, 1.0)])
	_add("jump", [_key(KEY_SPACE), _button(JOY_BUTTON_A)])
	_add("sprint", [_key(KEY_SHIFT), _button(JOY_BUTTON_LEFT_STICK)])
	_add("crouch", [_key(KEY_C), _key(KEY_CTRL), _button(JOY_BUTTON_RIGHT_STICK)])
	_add("fire", [_mouse(MOUSE_BUTTON_LEFT), _axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)])
	_add("interact", [_key(KEY_E), _button(JOY_BUTTON_X)])
	_add("use_item", [_key(KEY_Q), _button(JOY_BUTTON_Y)])
	_add("secondary", [_mouse(MOUSE_BUTTON_RIGHT), _button(JOY_BUTTON_LEFT_SHOULDER)])
	_add("special", [_key(KEY_F), _button(JOY_BUTTON_RIGHT_SHOULDER)])
	_add("dodge", [_key(KEY_V), _button(JOY_BUTTON_B)])
	_add("ult", [_key(KEY_R), _button(JOY_BUTTON_DPAD_UP)])
	_add("ready_up", [_key(KEY_G), _button(JOY_BUTTON_START)])
	_add("skip", [_key(KEY_SPACE), _button(JOY_BUTTON_B)])
	_add("debug_doom", [_key(KEY_F8)])
	_add("debug_clear_wave", [_key(KEY_F9)])
	_add("release_mouse", [_key(KEY_ESCAPE)])
	_add("toggle_pixel", [_key(KEY_F3), _button(JOY_BUTTON_BACK)])
	_add("pixel_weaker", [_key(KEY_F4)])
	_add("pixel_stronger", [_key(KEY_F5)])


static func _add(action: StringName, events: Array[InputEvent]) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action, DEADZONE)
	for e: InputEvent in events:
		InputMap.action_add_event(action, e)


static func _key(code: Key) -> InputEvent:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


static func _mouse(button: MouseButton) -> InputEvent:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


static func _button(button: JoyButton) -> InputEvent:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	return e


static func _axis(axis: JoyAxis, value: float) -> InputEvent:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	return e
