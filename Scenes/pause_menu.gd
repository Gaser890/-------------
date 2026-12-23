extends CanvasLayer

const ACTIONS := [
	{"label": "Move Left", "action": &"p1_move_left", "controller_action": &"move_left"},
	{"label": "Move Right", "action": &"p1_move_right", "controller_action": &"move_right"},
	{"label": "Move Up", "action": &"p1_move_up", "controller_action": &"move_up"},
	{"label": "Move Down", "action": &"p1_move_down", "controller_action": &"move_down"},
	{"label": "Jump", "action": &"p1_jump", "controller_action": &"jump"},
	{"label": "Run / Sprint", "action": &"p1_run", "controller_action": &"run"},
	{"label": "Attack / Combo 1", "action": &"p1_attack_1", "controller_action": &"attack_1"},
	{"label": "Attack / Combo 2", "action": &"p1_attack_2", "controller_action": &"attack_2"},
	{"label": "Special Attack / Combo 3", "action": &"p1_attack_3", "controller_action": &"attack_3"},
	{"label": "Shield / Parry (Protect)", "action": &"p1_protect", "controller_action": &"protect"},
]

var _is_open := false
var _waiting_action: StringName = &""
var _waiting_controller_action: StringName = &""
var _waiting_controller := false
var _input_event_counter := 0
var _ignore_through_input_event := 0
var _binding_buttons: Dictionary = {}
var _controller_buttons: Dictionary = {}
var _status_label: Label
var _master_slider: HSlider


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_menu()
	visible = false


func _input(event: InputEvent) -> void:
	_input_event_counter += 1
	if not _waiting_action.is_empty():
		if _input_event_counter <= _ignore_through_input_event:
			return
		if _waiting_controller:
			if event is InputEventJoypadButton and event.pressed:
				_finish_controller_rebinding(event)
				get_viewport().set_input_as_handled()
			elif (
				event is InputEventJoypadMotion
				and absf((event as InputEventJoypadMotion).axis_value) >= 0.7
			):
				_finish_controller_rebinding(event)
				get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			_finish_rebinding(event)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed:
			_finish_rebinding(event)
			get_viewport().set_input_as_handled()
		return

	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and (
			(event as InputEventKey).keycode == KEY_ESCAPE
			or (event as InputEventKey).physical_keycode == KEY_ESCAPE
		)
	):
		if _is_open:
			_set_open(false)
			get_viewport().set_input_as_handled()
		elif not get_tree().paused:
			_set_open(true)
			get_viewport().set_input_as_handled()


func _build_menu() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.02, 0.03, 0.08, 0.78)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(760.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#19243b")
	panel_style.border_color = Color("#e1b84c")
	panel_style.set_border_width_all(4)
	panel_style.set_corner_radius_all(0)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_top = 20.0
	panel_style.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	panel.add_child(layout)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color("#f4c95d"))
	layout.add_child(title)

	var controls_title := Label.new()
	controls_title.text = "CONTROLS  -  PLAYER 1"
	controls_title.add_theme_font_size_override("font_size", 17)
	layout.add_child(controls_title)

	var controls_scroll := ScrollContainer.new()
	controls_scroll.custom_minimum_size = Vector2(0.0, 260.0)
	controls_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	controls_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	layout.add_child(controls_scroll)

	var bindings_grid := GridContainer.new()
	bindings_grid.columns = 3
	bindings_grid.add_theme_constant_override("h_separation", 18)
	bindings_grid.add_theme_constant_override("v_separation", 6)
	controls_scroll.add_child(bindings_grid)

	for header_text in ["ACTION", "KEYBOARD / MOUSE", "CONTROLLER"]:
		var header := Label.new()
		header.text = header_text
		header.add_theme_font_size_override("font_size", 15)
		header.add_theme_color_override("font_color", Color("#f4c95d"))
		bindings_grid.add_child(header)

	for action_data in ACTIONS:
		var action: StringName = action_data["action"]
		var controller_action: StringName = action_data["controller_action"]
		var action_label := Label.new()
		action_label.text = action_data["label"]
		action_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		bindings_grid.add_child(action_label)

		var binding_button := Button.new()
		binding_button.custom_minimum_size = Vector2(190.0, 38.0)
		binding_button.focus_mode = Control.FOCUS_ALL
		binding_button.text = _current_binding_label(action)
		binding_button.pressed.connect(_begin_rebinding.bind(action))
		bindings_grid.add_child(binding_button)
		_binding_buttons[action] = binding_button

		var controller_button := Button.new()
		controller_button.custom_minimum_size = Vector2(190.0, 38.0)
		controller_button.focus_mode = Control.FOCUS_ALL
		controller_button.text = _controller_binding_label(controller_action)
		controller_button.pressed.connect(
			_begin_controller_rebinding.bind(action, controller_action)
		)
		bindings_grid.add_child(controller_button)
		_controller_buttons[action] = controller_button

	var audio_title := Label.new()
	audio_title.text = "MASTER VOLUME"
	audio_title.add_theme_font_size_override("font_size", 17)
	layout.add_child(audio_title)

	_master_slider = HSlider.new()
	_master_slider.min_value = 0.0
	_master_slider.max_value = 1.0
	_master_slider.step = 0.05
	_master_slider.value = SettingsManager.master_volume
	_master_slider.value_changed.connect(SettingsManager.set_master_volume)
	layout.add_child(_master_slider)

	_status_label = Label.new()
	_status_label.text = "Choose a keyboard or controller binding to change it."
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_color_override("font_color", Color("#c7d4e8"))
	layout.add_child(_status_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	layout.add_child(buttons)

	var reset_button := Button.new()
	reset_button.text = "RESET TO DEFAULTS"
	reset_button.custom_minimum_size = Vector2(220.0, 44.0)
	reset_button.pressed.connect(_reset_defaults)
	buttons.add_child(reset_button)

	var resume_button := Button.new()
	resume_button.text = "RESUME"
	resume_button.custom_minimum_size = Vector2(150.0, 44.0)
	resume_button.pressed.connect(_set_open.bind(false))
	buttons.add_child(resume_button)

	var main_menu_button := Button.new()
	main_menu_button.text = "RETURN TO MAIN MENU"
	main_menu_button.custom_minimum_size = Vector2(220.0, 44.0)
	main_menu_button.pressed.connect(_return_to_main_menu)
	buttons.add_child(main_menu_button)


func _set_open(open: bool) -> void:
	_is_open = open
	visible = open
	get_tree().paused = open
	if open:
		var first_button := _binding_buttons.values()[0] as Control
		first_button.grab_focus()


func _return_to_main_menu() -> void:
	_waiting_action = &""
	_waiting_controller_action = &""
	_waiting_controller = false
	get_tree().paused = false
	var error := get_tree().change_scene_to_file("res://Scenes/main_menu.tscn")
	if error != OK:
		push_error("Could not return to the main menu: %s" % error_string(error))


func _begin_rebinding(action: StringName) -> void:
	_waiting_action = action
	_waiting_controller_action = &""
	_waiting_controller = false
	_ignore_through_input_event = _input_event_counter
	_status_label.text = "Press a keyboard key or mouse button..."
	(_binding_buttons[action] as Button).text = "..."


func _begin_controller_rebinding(action: StringName, controller_action: StringName) -> void:
	_waiting_action = action
	_waiting_controller_action = controller_action
	_waiting_controller = true
	_ignore_through_input_event = _input_event_counter
	_status_label.text = "Press a controller button or move a stick..."
	(_controller_buttons[action] as Button).text = "..."


func _finish_rebinding(event: InputEvent) -> void:
	var action := _waiting_action
	_waiting_action = &""
	_waiting_controller = false
	SettingsManager.save_binding(action, event)
	(_binding_buttons[action] as Button).text = _binding_label(event)
	_status_label.text = "Binding saved. Press ESC to resume."


func _finish_controller_rebinding(event: InputEvent) -> void:
	var action := _waiting_action
	var controller_action := _waiting_controller_action
	_waiting_action = &""
	_waiting_controller_action = &""
	_waiting_controller = false
	SettingsManager.save_controller_binding(controller_action, event)
	(_controller_buttons[action] as Button).text = _controller_binding_label(controller_action)
	_status_label.text = "Controller binding saved. Press ESC to resume."


func _reset_defaults() -> void:
	_waiting_action = &""
	_waiting_controller_action = &""
	_waiting_controller = false
	SettingsManager.reset_to_defaults()
	for action_data in ACTIONS:
		var action: StringName = action_data["action"]
		var controller_action: StringName = action_data["controller_action"]
		(_binding_buttons[action] as Button).text = _current_binding_label(action)
		(_controller_buttons[action] as Button).text = _controller_binding_label(
			controller_action
		)
	_master_slider.value = SettingsManager.master_volume
	_status_label.text = "Controls and audio restored to defaults."


func _current_binding_label(action: StringName) -> String:
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return "UNBOUND"
	return _binding_label(events[0])


func _binding_label(event: InputEvent) -> String:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		match mouse_event.button_index:
			MOUSE_BUTTON_LEFT:
				return "LEFT CLICK (MOUSE 1)"
			MOUSE_BUTTON_RIGHT:
				return "RIGHT CLICK (MOUSE 2)"
			MOUSE_BUTTON_MIDDLE:
				return "MIDDLE CLICK (MOUSE 3)"
			_:
				return "MOUSE BUTTON %d" % mouse_event.button_index
	if event is InputEventKey:
		return (event as InputEventKey).as_text()
	return event.as_text()


func _controller_binding_label(action: StringName) -> String:
	var event := SettingsManager.get_controller_binding(action)
	if event == null:
		return "UNBOUND"
	if event is InputEventJoypadButton:
		return "BUTTON %d" % (event as InputEventJoypadButton).button_index
	if event is InputEventJoypadMotion:
		var motion_event := event as InputEventJoypadMotion
		match motion_event.axis:
			JOY_AXIS_LEFT_X:
				return "LEFT STICK LEFT" if motion_event.axis_value < 0.0 else "LEFT STICK RIGHT"
			JOY_AXIS_LEFT_Y:
				return "LEFT STICK UP" if motion_event.axis_value < 0.0 else "LEFT STICK DOWN"
			JOY_AXIS_TRIGGER_LEFT:
				return "LEFT TRIGGER"
			JOY_AXIS_TRIGGER_RIGHT:
				return "RIGHT TRIGGER"
			_:
				return "AXIS %d %s" % [
					motion_event.axis,
					"NEGATIVE" if motion_event.axis_value < 0.0 else "POSITIVE",
				]
	return "UNBOUND"
