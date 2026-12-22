extends Node

const SETTINGS_PATH := "user://settings.cfg"

var master_volume := 1.0
var _settings := ConfigFile.new()
var _default_bindings: Dictionary = {}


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


func save_binding(action: StringName, event: InputEvent) -> void:
	if not InputMap.has_action(action):
		push_error("Cannot save binding for missing action: %s" % action)
		return
	var saved_event := event.duplicate() as InputEvent
	InputMap.action_erase_events(action)
	InputMap.action_add_event(action, saved_event)
	_settings.set_value("bindings", String(action), _event_to_data(saved_event))
	_save_settings()


func reset_to_defaults() -> void:
	_settings.erase_section("bindings")
	for action in _default_bindings:
		if not InputMap.has_action(action):
			continue
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action, _default_bindings[action].duplicate())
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
	push_warning("Ignoring a saved input binding with an unknown event type.")
	return null
