extends Control

const GAME_SCENE := preload("res://Scenes/level1.tscn")
const LOAD_COMPLETE_SOUND := preload(
	"res://Sounds Effects/vadim_makes_sound-game-ui-confirm-selection-sound-2-547852.mp3"
)

var player_count_option: OptionButton
var difficulty_option: OptionButton
var _menu_controls: Array[Control] = []
var _focused_menu_index := 0
var _vertical_stick_engaged := false
var _horizontal_stick_engaged := false


func _ready() -> void:
	_build_menu()


func _build_menu() -> void:
	var background := ColorRect.new()
	background.color = Color("#101827")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 520.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#1c2b42")
	panel_style.border_color = Color("#55708f")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(14)
	panel_style.content_margin_left = 36.0
	panel_style.content_margin_right = 36.0
	panel_style.content_margin_top = 30.0
	panel_style.content_margin_bottom = 30.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	panel.add_child(layout)

	var title := Label.new()
	title.text = "KNIGHT FIGHT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color("#f4c95d"))
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Choose your game"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color("#d5dfeb"))
	layout.add_child(subtitle)

	var divider := HSeparator.new()
	layout.add_child(divider)

	var player_label := Label.new()
	player_label.text = "Number of players"
	player_label.add_theme_font_size_override("font_size", 16)
	layout.add_child(player_label)

	player_count_option = OptionButton.new()
	player_count_option.add_item("1 Player", 1)
	player_count_option.add_item("2 Players", 2)
	player_count_option.add_item("3 Players", 3)
	player_count_option.selected = 0
	player_count_option.focus_mode = Control.FOCUS_ALL
	layout.add_child(player_count_option)

	var difficulty_label := Label.new()
	difficulty_label.text = "Difficulty"
	difficulty_label.add_theme_font_size_override("font_size", 16)
	layout.add_child(difficulty_label)

	difficulty_option = OptionButton.new()
	difficulty_option.add_item("Easy", 0)
	difficulty_option.add_item("Normal", 1)
	difficulty_option.add_item("Hard", 2)
	difficulty_option.selected = 1
	difficulty_option.focus_mode = Control.FOCUS_ALL
	layout.add_child(difficulty_option)

	var start_button := Button.new()
	start_button.text = "START GAME"
	start_button.custom_minimum_size = Vector2(0.0, 54.0)
	start_button.add_theme_font_size_override("font_size", 20)
	start_button.focus_mode = Control.FOCUS_ALL
	start_button.pressed.connect(_start_game)
	layout.add_child(start_button)

	var controller_hint := Label.new()
	controller_hint.text = "Controller: D-pad / left stick moves, left/right changes choices, A confirms"
	controller_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controller_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controller_hint.add_theme_font_size_override("font_size", 14)
	controller_hint.add_theme_color_override("font_color", Color("#d5dfeb"))
	layout.add_child(controller_hint)

	_menu_controls = [player_count_option, difficulty_option, start_button]
	for control_index in range(_menu_controls.size()):
		_menu_controls[control_index].focus_entered.connect(
			_on_menu_control_focus_entered.bind(control_index)
		)
	player_count_option.grab_focus()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP:
				_move_menu_focus(-1)
			JOY_BUTTON_DPAD_DOWN:
				_move_menu_focus(1)
			JOY_BUTTON_DPAD_LEFT:
				_adjust_focused_option(-1)
			JOY_BUTTON_DPAD_RIGHT:
				_adjust_focused_option(1)
			JOY_BUTTON_A:
				_activate_focused_control()
			JOY_BUTTON_B:
				_move_menu_focus(-1)
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if motion.axis == JOY_AXIS_LEFT_Y:
			var vertical_value := motion.axis_value
			if absf(vertical_value) < 0.35:
				_vertical_stick_engaged = false
			elif absf(vertical_value) >= 0.65 and not _vertical_stick_engaged:
				_vertical_stick_engaged = true
				_move_menu_focus(-1 if vertical_value < 0.0 else 1)
				get_viewport().set_input_as_handled()
		elif motion.axis == JOY_AXIS_LEFT_X:
			var horizontal_value := motion.axis_value
			if absf(horizontal_value) < 0.35:
				_horizontal_stick_engaged = false
			elif absf(horizontal_value) >= 0.65 and not _horizontal_stick_engaged:
				_horizontal_stick_engaged = true
				_adjust_focused_option(-1 if horizontal_value < 0.0 else 1)
				get_viewport().set_input_as_handled()


func _on_menu_control_focus_entered(control_index: int) -> void:
	_focused_menu_index = control_index


func _move_menu_focus(step: int) -> void:
	if _menu_controls.is_empty():
		return
	_focused_menu_index = posmod(_focused_menu_index + step, _menu_controls.size())
	_menu_controls[_focused_menu_index].grab_focus()


func _adjust_focused_option(step: int) -> void:
	var focused_control := _menu_controls[_focused_menu_index]
	if not (focused_control is OptionButton):
		return
	var option := focused_control as OptionButton
	option.select(posmod(option.get_selected() + step, option.get_item_count()))


func _activate_focused_control() -> void:
	var focused_control := _menu_controls[_focused_menu_index]
	if focused_control is OptionButton:
		_adjust_focused_option(1)
	elif focused_control is Button:
		(focused_control as Button).emit_signal("pressed")


func _start_game() -> void:
	var game := GAME_SCENE.instantiate()
	game.set("player_count", player_count_option.get_selected_id())
	game.set("difficulty", difficulty_option.get_selected_id())

	var previous_scene := get_tree().current_scene
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	if previous_scene != null:
		previous_scene.queue_free()

	_play_load_complete_sound()


func _play_load_complete_sound() -> void:
	var sound := AudioStreamPlayer.new()
	sound.stream = LOAD_COMPLETE_SOUND
	sound.finished.connect(sound.queue_free)
	get_tree().root.add_child(sound)
	sound.play()
