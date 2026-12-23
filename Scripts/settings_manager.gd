extends Node

const SETTINGS_PATH := "user://settings.cfg"

var master_volume := 1.0
var _settings := ConfigFile.new()
var _default_bindings: Dictionary = {}
var _controller_bindings: Dictionary = {}
var _default_controller_bindings: Dictionary = {}


func _ready() -> void:
	var error := _settings.load(SETTINGS_PATH)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_error("Could not load settings from %s: %s" % [SETTINGS_PATH, error_string(error)])
	_apply_saved_audio()


func configure_action(action: StringName, default_event: InputEvent, deadzone: float) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, deadzone)
	else:
		InputMap.action_set_deadzone(action, deadzone)

	_default_bindings[action] = default_event.duplicate()
	InputMap.action_erase_events(action)
	var event := default_event.duplicate() as InputEvent
	if _settings.has_section_key("bindings", String(action)):
		var saved_binding: Variant = _settings.get_value("bindings", String(action))
		var saved_event := _event_from_data(saved_binding)
		if saved_event != null:
			event = saved_event
	InputMap.action_add_event(action, event)


func configure_controller_binding(action: StringName, default_event: InputEvent) -> void:
	if not default_event is InputEventJoypadButton and not default_event is InputEventJoypadMotion:
		push_error("Unsupported controller event type for action %s: %s" % [action, default_event])
		return
	_default_controller_bindings[action] = default_event.duplicate()
	var event := default_event.duplicate() as InputEvent
	if _settings.has_section_key("controller_bindings", String(action)):
		var saved_binding: Variant = _settings.get_value("controller_bindings", String(action))
		var saved_event := _event_from_data(saved_binding)
		if saved_event is InputEventJoypadButton or saved_event is InputEventJoypadMotion:
			event = saved_event
	_controller_bindings[action] = event


func get_controller_binding(action: StringName) -> InputEvent:
	return _controller_bindings.get(action) as InputEvent


func has_controller_binding(action: StringName) -> bool:
	return _controller_bindings.has(action)


func save_binding(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		push_error("Cannot save binding for missing action: %s" % action)
		return
	var saved_event := event.duplicate() as InputEvent
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, saved_event)
	_settings.set_value("bindings", String(action), _event_to_data(saved_event))
	_save_settings()


func save_controller_binding(action: StringName, event: InputEvent) -> void:
	if not _default_controller_bindings.has(action):
		push_error("Cannot save controller binding for unconfigured action: %s" % action)
		return
	var saved_event := event.duplicate() as InputEvent
	if saved_event is InputEventJoypadButton:
		(saved_event as InputEventJoypadButton).device = -1
	elif saved_event is InputEventJoypadMotion:
		var axis_event := saved_event as InputEventJoypadMotion
		axis_event.device = -1
		axis_event.axis_value = signf(axis_event.axis_value)
	else:
		push_error("Unsupported controller event type for settings: %s" % event)
		return
	_controller_bindings[action] = saved_event
	_settings.set_value("controller_bindings", String(action), _event_to_data(saved_event))
	_save_settings()


func reset_to_defaults() -> void:
	_settings.erase_section("bindings")
	_settings.erase_section("controller_bindings")
	for action in _default_bindings:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, _default_bindings[action].duplicate())
	for action in _default_controller_bindings:
		_controller_bindings[action] = _default_controller_bindings[action].duplicate()
	master_volume = 1.0
	_settings.set_value("audio", "master_volume", master_volume)
	_apply_saved_audio()
	_save_settings()


func set_master_volume(value: float) -> void:
	master_volume = clampf(value, 0.0, 1.0)
	_settings.set_value("audio", "master_volume", master_volume)
	_apply_saved_audio()
	_save_settings()


func _apply_saved_audio() -> void:
	var stored_value: Variant = _settings.get_value("audio", "master_volume", 1.0)
	if stored_value is float or stored_value is int:
		master_volume = clampf(float(stored_value), 0.0, 1.0)
	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus < 0:
		push_error("The Master audio bus is missing.")
		return
	AudioServer.set_bus_mute(master_bus, master_volume <= 0.0)
	AudioServer.set_bus_volume_db(master_bus, linear_to_db(maxf(master_volume, 0.001)))


func _save_settings() -> void:
	var error := _settings.save(SETTINGS_PATH)
	if error != OK:
		push_error("Could not save settings to %s: %s" % [SETTINGS_PATH, error_string(error)])


func _event_to_data(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		return {
			"type": "key",
			"keycode": key_event.keycode,
			"physical_keycode": key_event.physical_keycode,
			"unicode": key_event.unicode,
		}
	if event is InputEventMouseButton:
		return {
			"type": "mouse",
			"button_index": (event as InputEventMouseButton).button_index,
		}
	if event is InputEventJoypadButton:
		return {
			"type": "joypad_button",
			"button_index": (event as InputEventJoypadButton).button_index,
		}
	if event is InputEventJoypadMotion:
		var axis_event := event as InputEventJoypadMotion
		return {
			"type": "joypad_motion",
			"axis": axis_event.axis,
			"axis_value": signf(axis_event.axis_value),
		}
	push_error("Unsupported input event type for settings: %s" % event)
	return {}


func _event_from_data(data: Variant) -> InputEvent:
	if not data is Dictionary:
		push_warning("Ignoring invalid saved input binding.")
		return null
	match data.get("type", ""):
		"key":
			var key_event := InputEventKey.new()
			key_event.keycode = int(data.get("keycode", 0)) as Key
			key_event.physical_keycode = int(data.get("physical_keycode", 0)) as Key
			key_event.unicode = int(data.get("unicode", 0))
			if key_event.keycode == KEY_UNKNOWN and key_event.physical_keycode == KEY_UNKNOWN:
				push_warning("Ignoring a saved keyboard binding without a key code.")
				return null
			return key_event
		"mouse":
			var button_index := int(data.get("button_index", 0))
			if button_index <= 0:
				push_warning("Ignoring a saved mouse binding without a button.")
				return null
			var mouse_event := InputEventMouseButton.new()
			mouse_event.button_index = button_index as MouseButton
			return mouse_event
		"joypad_button":
			var button_index := int(data.get("button_index", -1))
			if button_index < 0:
				push_warning("Ignoring a saved controller binding without a button.")
				return null
			var button_event := InputEventJoypadButton.new()
			button_event.button_index = button_index as JoyButton
			return button_event
		"joypad_motion":
			var axis := int(data.get("axis", -1))
			var axis_value := signf(float(data.get("axis_value", 0.0)))
			if axis < 0 or is_zero_approx(axis_value):
				push_warning("Ignoring a saved controller binding without an axis direction.")
				return null
			var motion_event := InputEventJoypadMotion.new()
			motion_event.axis = axis as JoyAxis
			motion_event.axis_value = axis_value
			return motion_event
	push_warning("Ignoring a saved input binding with an unknown event type.")
	return null
