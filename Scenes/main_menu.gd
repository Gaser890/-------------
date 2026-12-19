extends Control

const GAME_SCENE := preload("res://Scenes/level1.tscn")

var player_count_option: OptionButton
var difficulty_option: OptionButton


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
	panel.custom_minimum_size = Vector2(440.0, 460.0)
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
	layout.add_child(difficulty_option)

	var start_button := Button.new()
	start_button.text = "START GAME"
	start_button.custom_minimum_size = Vector2(0.0, 54.0)
	start_button.add_theme_font_size_override("font_size", 20)
	start_button.pressed.connect(_start_game)
	layout.add_child(start_button)


func _start_game() -> void:
	var game := GAME_SCENE.instantiate()
	game.set("player_count", player_count_option.get_selected_id())
	game.set("difficulty", difficulty_option.get_selected_id())

	var previous_scene := get_tree().current_scene
	get_tree().root.add_child(game)
	get_tree().current_scene = game
	if previous_scene != null:
		previous_scene.queue_free()
