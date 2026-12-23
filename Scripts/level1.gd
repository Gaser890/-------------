extends Node2D

const PLAYER_SCENE := preload("res://Scenes/knight_player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://Scenes/enemy.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://Scenes/pause_menu.tscn")
const HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/heart.png")
const EMPTY_HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/background.png")
const HEART_LOSS_SHEET := preload("res://Assets/Hearts/PNG/animated/border/heart_animated_1.png")
const HEART_LOSS_FRAME_COUNT := 5
const HEART_LOSS_FRAME_DURATION := 0.1
const HEALTH_UNITS_PER_HEART := 2
const SPIKE_DAMAGE := 1
const LAVA_DAMAGE := 1
const SPIKE_DAMAGE_INTERVAL_BY_DIFFICULTY: Array[float] = [1.2, 0.9, 0.6]
const SPIKE_TILE_SOURCE_ID := 1
const SPIKE_TILE_ATLAS_COORDS: Array[Vector2i] = [Vector2i(2, 19), Vector2i(3, 19)]
const LAVA_TILE_SOURCE_ID := 3
const LAVA_TILE_ATLAS_MIN := Vector2i(0, 74)
const LAVA_TILE_ATLAS_MAX := Vector2i(15, 79)
const LEVEL_2_BANNER_DURATION := 1.0
const ROCK_TILE_COORDS := Vector2i(208, 34)
const WOLVRINE_ENEMY := 0
const WIZARD_ENEMY := 1
const INITIAL_ENEMY: Dictionary = {
	"kind": WOLVRINE_ENEMY, "variant": 0, "x": 520.0, "wake_range": 145.0
}
const ENEMY_ENCOUNTERS: Array[Dictionary] = [
	{
		"trigger_x": 430.0,
		"kind": WOLVRINE_ENEMY,
		"variant": 1,
		"x": 1050.0,
	},
	{
		"trigger_x": 1050.0,
		"kind": WIZARD_ENEMY,
		"variant": 0,
		"x": 1780.0,
	},
	{
		"trigger_x": 1650.0,
		"kind": WOLVRINE_ENEMY,
		"variant": 2,
		"x": 2400.0,
	},
	{
		"trigger_x": 2300.0,
		"kind": WIZARD_ENEMY,
		"variant": 2,
		"x": 3100.0,
	},
	{
		"trigger_x": 2800.0,
		"kind": WOLVRINE_ENEMY,
		"variant": 1,
		"x": 3500.0,
	},
]
const MIN_PLAYER_SPAWN_GAP := 170.0
const MIN_ENEMY_SPAWN_GAP := 112.0
const MIN_SPIKE_SPAWN_GAP := 32.0
const TOTAL_ENEMY_COUNT := 6

@export_range(1, 3, 1) var player_count := 1
@export_enum("Easy", "Normal", "Hard") var difficulty := 1
@export_range(1, 2, 1) var level_number := 1
@export_range(0.0, 4000.0, 1.0) var initial_enemy_spawn_x := 520.0

@onready var map_layer: TileMapLayer = $TileMapLayer
@onready var floor_collision := get_node_or_null("WorldFloor/CollisionShape2D") as CollisionShape2D
@onready var background_a := get_node_or_null(
	"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector"
) as Sprite2D
@onready var background_b := get_node_or_null(
	"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector2"
) as Sprite2D

var game_camera: Camera2D
var camera_bounds: Rect2
var camera_vertical_position := 0.0
var _heart_loss_tweens: Dictionary = {}
var _full_heart_halves: Array[Texture2D] = []
var _empty_heart_halves: Array[Texture2D] = []
var _spike_tile_bounds: Array[Rect2] = []
var _next_enemy_encounter := 0
var _defeated_enemy_count := 0
var _spawned_enemy_count := 0
var _final_boss_activated := false
var _win_message_shown := false
var is_dead := false
var _game_over_player_slots: Dictionary = {}
var level_cleared := false
var _victory_sequence_finished := false
var _victory_fallback_timer: Timer


func _ready() -> void:
	_configure_game_over_ui()
	_configure_victory_audio()
	_configure_transition_portal()
	_configure_level_music()
	_prepare_heart_textures()
	_add_map_collisions()
	_create_spike_hazard()
	if level_number >= 2:
		var root := get_tree().root
		if root.has_meta("level1_player_count"):
			player_count = int(root.get_meta("level1_player_count"))
	_spawn_players()
	if level_number >= 2:
		_create_lava_hazard()
		map_layer.erase_cell(ROCK_TILE_COORDS)
	_setup_camera()
	if level_number >= 4:
		_connect_final_boss()
	var initial_enemy := INITIAL_ENEMY.duplicate()
	initial_enemy["x"] = initial_enemy_spawn_x
	_spawn_enemy(initial_enemy)
	if level_number >= 2:
		_show_level_banner()
	var pause_menu := PAUSE_MENU_SCENE.instantiate()
	add_child(pause_menu)


func _process(delta: float) -> void:
	_update_camera(delta)
	_keep_players_in_stage_bounds()
	if level_number >= 2:
		_damage_players_on_lava()
	_update_enemy_encounters(delta)


func _update_enemy_encounters(_delta: float) -> void:
	if _next_enemy_encounter >= ENEMY_ENCOUNTERS.size():
		return
	var leading_player_x := -INF
	for player in _get_players():
		leading_player_x = maxf(leading_player_x, player.global_position.x)
	var encounter: Dictionary = ENEMY_ENCOUNTERS[_next_enemy_encounter]
	if leading_player_x < float(encounter["trigger_x"]):
		return
	_spawn_enemy(encounter)
	_next_enemy_encounter += 1
	_activate_final_boss_if_ready()


func _spawn_enemy(enemy_data: Dictionary) -> void:
	var requested_x := float(enemy_data["x"])
	var spawn_x := _find_safe_enemy_spawn_x(requested_x)
	if not is_finite(spawn_x):
		push_warning("No clear spawn position found for enemy near x=%.1f." % requested_x)
		return

	var enemy := ENEMY_SCENE.instantiate() as CharacterBody2D
	if enemy == null:
		push_error("Enemy scene root must be a CharacterBody2D.")
		return
	enemy.call(
		"configure",
		int(enemy_data["kind"]),
		int(enemy_data["variant"]),
		clampi(difficulty + (level_number - 1), 0, 2),
		float(enemy_data.get("wake_range", -1.0))
	)
	enemy.connect("died", _on_enemy_died)
	enemy.position = Vector2(spawn_x, 576.0)
	add_child(enemy)
	_spawned_enemy_count += 1


func _connect_final_boss() -> void:
	var final_boss := get_node_or_null("FinalBoss")
	if final_boss == null:
		push_error("FinalBoss instance is missing from this stage.")
		return
	if not final_boss.has_signal("died"):
		push_error("FinalBoss scene must provide a died signal.")
		return
	if not final_boss.has_method("activate"):
		push_error("FinalBoss scene must provide an activate method.")
		return
	final_boss.connect("died", _on_final_boss_died)


func _on_enemy_died(_world_position: Vector2) -> void:
	_defeated_enemy_count += 1
	_heal_players_after_enemy_death()
	if level_number >= 4:
		_activate_final_boss_if_ready()
		return
	if _defeated_enemy_count >= TOTAL_ENEMY_COUNT:
		_handle_level_cleared()


func _activate_final_boss_if_ready() -> void:
	if (
		level_number < 4
		or _final_boss_activated
		or _next_enemy_encounter < ENEMY_ENCOUNTERS.size()
		or _defeated_enemy_count < _spawned_enemy_count
	):
		return
	var final_boss := get_node_or_null("FinalBoss")
	if final_boss == null:
		push_error("FinalBoss instance is missing from this stage.")
		return
	_final_boss_activated = true
	final_boss.call("activate")


func _on_final_boss_died(_world_position: Vector2) -> void:
	_handle_level_cleared()


func _heal_players_after_enemy_death() -> void:
	for player in _get_players():
		if player.has_method("heal_half_heart"):
			player.call("heal_half_heart")


func _show_win_message() -> void:
	if _win_message_shown:
		return
	_win_message_shown = true

	var center := CenterContainer.new()
	center.name = "WinMessage"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Level 4 →" if level_number == 3 else "You win"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 56)
	label.add_theme_color_override("font_color", Color("#f4c95d"))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	center.add_child(label)
	_get_or_create_hud().add_child(center)


func _show_level_banner() -> void:
	var center := CenterContainer.new()
	center.name = "Level2Banner"
	center.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	center.offset_top = 54.0
	center.offset_bottom = 112.0
	var label := Label.new()
	label.text = "Level %d" % level_number
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 44)
	label.add_theme_color_override("font_color", Color("#ffd06a"))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	center.add_child(label)
	_get_or_create_hud().add_child(center)
	get_tree().create_timer(LEVEL_2_BANNER_DURATION).timeout.connect(center.queue_free)


func _find_safe_enemy_spawn_x(requested_x: float) -> float:
	var minimum_x := camera_bounds.position.x + 80.0
	var maximum_x := camera_bounds.end.x - 80.0
	for step in range(18):
		var offset := float(step) * MIN_PLAYER_SPAWN_GAP
		for candidate in [requested_x + offset, requested_x - offset]:
			if candidate < minimum_x or candidate > maximum_x:
				continue
			if _is_enemy_spawn_position_clear(candidate):
				return candidate
	return INF


func _is_enemy_spawn_position_clear(candidate_x: float) -> bool:
	for player in _get_players():
		if absf(player.global_position.x - candidate_x) < MIN_PLAYER_SPAWN_GAP:
			return false
	if is_position_over_lava(Vector2(candidate_x, 576.0)):
		return false
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is Node2D and absf(enemy.global_position.x - candidate_x) < MIN_ENEMY_SPAWN_GAP:
			return false
	for spike_bounds in _spike_tile_bounds:
		if (
			candidate_x >= spike_bounds.position.x - MIN_SPIKE_SPAWN_GAP
			and candidate_x <= spike_bounds.end.x + MIN_SPIKE_SPAWN_GAP
		):
			return false
	return true


func is_position_over_lava(world_position: Vector2) -> bool:
	for x_offset in [-18.0, 0.0, 18.0]:
		for y_offset in [-12.0, -30.0, -48.0, -66.0]:
			var sample_position := world_position + Vector2(x_offset, y_offset)
			var cell := map_layer.local_to_map(map_layer.to_local(sample_position))
			if map_layer.get_cell_source_id(cell) != LAVA_TILE_SOURCE_ID:
				continue
			var atlas_coords := map_layer.get_cell_atlas_coords(cell)
			if (
				atlas_coords.x >= LAVA_TILE_ATLAS_MIN.x
				and atlas_coords.x <= LAVA_TILE_ATLAS_MAX.x
				and atlas_coords.y >= LAVA_TILE_ATLAS_MIN.y
				and atlas_coords.y <= LAVA_TILE_ATLAS_MAX.y
			):
				return true
	return false


func _spawn_players() -> void:
	var selected_player_count := clampi(player_count, 1, 3)
	for slot in range(selected_player_count):
		var player := PLAYER_SCENE.instantiate()
		player.set("player_slot", slot)
		player.set("character_variant", slot)
		player.set("max_health", 5.0)
		player.set("starting_health", 3.0)
		player.position = Vector2(273.0 + slot * 68.0, 576.0)
		player.connect("player_game_over", _show_game_over_prompt)
		add_child(player)
		_add_player_health_bar(player, slot, selected_player_count)


func _show_game_over_prompt(player_slot: int) -> void:
	if is_dead:
		return
	_game_over_player_slots[player_slot] = true
	if _game_over_player_slots.size() < _get_players().size():
		return
	is_dead = true

	for music_name in ["Level1Music", "Level2Music", "Level3Music", "Level4Music", "Level5Music"]:
		var music := get_node_or_null(music_name) as AudioStreamPlayer
		if music != null:
			music.stop()

	var game_over_sound := get_node_or_null("GameOverSound") as AudioStreamPlayer
	if game_over_sound == null:
		push_error("GameOverSound node is missing.")
	else:
		var game_over_stream := game_over_sound.stream as AudioStreamMP3
		if game_over_stream != null:
			game_over_stream.loop = false
		game_over_sound.play()

	var game_over_ui := get_node_or_null("GameOverUI") as CanvasLayer
	if game_over_ui == null:
		push_error("GameOverUI node is missing.")
	else:
		game_over_ui.visible = true

	for player in _get_players():
		player.process_mode = Node.PROCESS_MODE_DISABLED


func _configure_game_over_ui() -> void:
	var game_over_ui := get_node_or_null("GameOverUI") as CanvasLayer
	if game_over_ui != null:
		game_over_ui.visible = false

	var game_over_sound := get_node_or_null("GameOverSound") as AudioStreamPlayer
	if game_over_sound != null:
		var game_over_stream := game_over_sound.stream as AudioStreamMP3
		if game_over_stream != null:
			game_over_stream.loop = false
		game_over_sound.autoplay = false

	var restart_button := get_node_or_null(
		"GameOverUI/GameOverControl/RestartButton"
	) as Button
	if restart_button != null:
		restart_button.pressed.connect(_restart_level)


func _restart_level() -> void:
	get_tree().change_scene_to_file("res://Scenes/level1.tscn")


func _configure_victory_audio() -> void:
	var victory_sound := get_node_or_null("VictorySound") as AudioStreamPlayer
	if victory_sound == null:
		push_error("VictorySound node is missing.")
		return
	victory_sound.process_mode = Node.PROCESS_MODE_ALWAYS
	victory_sound.autoplay = false
	var victory_stream := victory_sound.stream as AudioStreamMP3
	if victory_stream != null:
		victory_stream.loop = false


func _configure_level_music() -> void:
	var level_music := _get_level_music()
	for music_name in ["Level1Music", "Level2Music", "Level3Music", "Level4Music", "Level5Music"]:
		var music := get_node_or_null(music_name) as AudioStreamPlayer
		if music != null:
			music.stop()
	if level_music == null:
		return
	level_music.bus = "Master"
	level_music.volume_db = -8.0
	if level_music.name == "Level5Music":
		var music_stream := level_music.stream as AudioStreamMP3
		if music_stream == null:
			push_error("Level5Music stream must be an MP3.")
			return
		music_stream.loop = true
	level_music.play()


func _configure_transition_portal() -> void:
	var portal_name := ""
	if level_number == 1:
		portal_name = "Level1ToLevel2"
	elif level_number == 2:
		portal_name = "Level2ToLevel3"
	elif level_number == 3:
		portal_name = "Level4Portal"

	if portal_name.is_empty():
		return
	var portal := get_node_or_null(portal_name) as Area2D
	if portal == null:
		return
	portal.visible = false
	portal.monitoring = false
	portal.collision_mask = 0
	portal.process_mode = Node.PROCESS_MODE_DISABLED


func _handle_level_cleared() -> void:
	if level_cleared:
		return
	level_cleared = true
	get_tree().paused = true

	var level_music := _get_level_music()
	if level_music != null:
		level_music.stop()

	var victory_sound := get_node_or_null("VictorySound") as AudioStreamPlayer
	if victory_sound == null:
		push_error("VictorySound node is missing.")
		_finish_victory_sequence()
		return

	_victory_fallback_timer = Timer.new()
	_victory_fallback_timer.name = "VictoryFallbackTimer"
	_victory_fallback_timer.wait_time = 4.0
	_victory_fallback_timer.one_shot = true
	_victory_fallback_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_victory_fallback_timer.timeout.connect(_finish_victory_sequence)
	add_child(_victory_fallback_timer)

	victory_sound.finished.connect(_finish_victory_sequence, CONNECT_ONE_SHOT)
	if victory_sound.stream == null:
		push_error("VictorySound stream failed to load.")
		_victory_fallback_timer.start()
		return
	victory_sound.play()
	_victory_fallback_timer.start()


func _finish_victory_sequence() -> void:
	if _victory_sequence_finished:
		return
	_victory_sequence_finished = true
	if is_instance_valid(_victory_fallback_timer):
		_victory_fallback_timer.stop()
	get_tree().paused = false
	if level_number >= 3:
		_show_win_message()
	_enable_transition_portal()


func _enable_transition_portal() -> void:
	var portal_name := ""
	if level_number == 1:
		portal_name = "Level1ToLevel2"
	elif level_number == 2:
		portal_name = "Level2ToLevel3"
	elif level_number == 3:
		portal_name = "Level4Portal"

	if portal_name.is_empty():
		return
	var portal := get_node_or_null(portal_name) as Area2D
	if portal == null:
		return
	portal.process_mode = Node.PROCESS_MODE_INHERIT
	portal.collision_mask = 2
	portal.monitoring = true
	portal.visible = true


func _get_level_music() -> AudioStreamPlayer:
	for music_name in ["Level1Music", "Level2Music", "Level3Music", "Level4Music", "Level5Music"]:
		var music := get_node_or_null(music_name) as AudioStreamPlayer
		if music != null:
			return music
	return null


func _add_player_health_bar(player: Node, slot: int, selected_player_count: int) -> void:
	var hud := _get_or_create_hud()
	var health_panel := hud.get_node_or_null("HealthBars") as VBoxContainer
	if health_panel == null:
		health_panel = VBoxContainer.new()
		health_panel.name = "HealthBars"
		health_panel.anchor_left = 0.0
		health_panel.anchor_right = 0.0
		health_panel.offset_left = 20.0
		health_panel.offset_right = 260.0
		health_panel.offset_top = 18.0
		health_panel.offset_bottom = 18.0 + selected_player_count * 52.0
		health_panel.add_theme_constant_override("separation", 5)
		hud.add_child(health_panel)

	var row := HBoxContainer.new()
	row.name = "Player%dHealth" % (slot + 1)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 8)
	health_panel.add_child(row)

	var player_label := Label.new()
	player_label.text = "P%d" % (slot + 1)
	player_label.add_theme_font_size_override("font_size", 18)
	player_label.add_theme_color_override("font_color", Color.WHITE)
	player_label.add_theme_color_override("font_outline_color", Color.BLACK)
	player_label.add_theme_constant_override("outline_size", 3)
	row.add_child(player_label)

	var hearts: Array[HBoxContainer] = []
	for heart_index in range(int(player.get("max_health"))):
		var heart_cell := HBoxContainer.new()
		heart_cell.name = "Heart%d" % (heart_index + 1)
		heart_cell.custom_minimum_size = Vector2(44.0, 44.0)
		heart_cell.add_theme_constant_override("separation", 0)
		row.add_child(heart_cell)
		for half_index in range(HEALTH_UNITS_PER_HEART):
			var half_icon := TextureRect.new()
			half_icon.name = "Half%d" % (half_index + 1)
			half_icon.texture = _full_heart_halves[half_index]
			half_icon.custom_minimum_size = Vector2(22.0, 44.0)
			half_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			half_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			half_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			heart_cell.add_child(half_icon)
		hearts.append(heart_cell)

	var previous_health: Array[int] = [int(player.get("health"))]
	player.connect("health_changed", _animate_hearts.bind(hearts, previous_health))


func _get_or_create_hud() -> CanvasLayer:
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud == null:
		hud = CanvasLayer.new()
		hud.name = "HUD"
		add_child(hud)
	return hud


func _animate_hearts(
	current_health: int,
	_maximum_health: int,
	hearts: Array[HBoxContainer],
	previous_health: Array[int]
) -> void:
	var old_health := previous_health[0]
	previous_health[0] = current_health

	for heart_index in range(hearts.size()):
		var old_units := clampi(
			old_health - heart_index * HEALTH_UNITS_PER_HEART, 0, HEALTH_UNITS_PER_HEART
		)
		var current_units := clampi(
			current_health - heart_index * HEALTH_UNITS_PER_HEART, 0, HEALTH_UNITS_PER_HEART
		)
		var left_half := hearts[heart_index].get_child(0) as TextureRect
		var right_half := hearts[heart_index].get_child(1) as TextureRect
		_cancel_heart_animation(left_half)
		_cancel_heart_animation(right_half)
		left_half.texture = (
			_full_heart_halves[0] if current_units >= 1 else _empty_heart_halves[0]
		)
		right_half.texture = (
			_full_heart_halves[1] if current_units >= 2 else _empty_heart_halves[1]
		)
		if current_units < old_units:
			if old_units >= 2 and current_units < 2:
				_animate_heart_loss(right_half, 1, _empty_heart_halves[1])
			if old_units >= 1 and current_units < 1:
				_animate_heart_loss(left_half, 0, _empty_heart_halves[0])


func _prepare_heart_textures() -> void:
	_full_heart_halves = [
		_create_heart_half(HEART_TEXTURE, false),
		_create_heart_half(HEART_TEXTURE, true),
	]
	_empty_heart_halves = [
		_create_heart_half(EMPTY_HEART_TEXTURE, false),
		_create_heart_half(EMPTY_HEART_TEXTURE, true),
	]


func _create_heart_half(texture: Texture2D, right_half: bool) -> AtlasTexture:
	var half_texture := AtlasTexture.new()
	half_texture.atlas = texture
	var half_width := float(texture.get_width()) * 0.5
	var x_position := half_width if right_half else 0.0
	half_texture.region = Rect2(x_position, 0.0, half_width, texture.get_height())
	half_texture.filter_clip = true
	return half_texture


func _animate_heart_loss(
	heart_icon: TextureRect,
	half_index: int,
	empty_texture: Texture2D
) -> void:
	_cancel_heart_animation(heart_icon)
	var frames: Array[Texture2D] = []
	var half_frame_width := 8.5
	for frame_index in range(HEART_LOSS_FRAME_COUNT):
		var frame := AtlasTexture.new()
		frame.atlas = HEART_LOSS_SHEET
		frame.region = Rect2(
			frame_index * 17 + half_index * half_frame_width, 0, half_frame_width, 17
		)
		frame.filter_clip = true
		frames.append(frame)

	heart_icon.texture = frames[0]
	var tween := create_tween()
	var heart_id := heart_icon.get_instance_id()
	for frame_index in range(1, frames.size()):
		tween.tween_interval(HEART_LOSS_FRAME_DURATION)
		tween.tween_callback(_set_heart_texture.bind(heart_icon, frames[frame_index]))
	tween.tween_interval(HEART_LOSS_FRAME_DURATION)
	tween.tween_callback(_finish_heart_loss.bind(heart_icon, heart_id, empty_texture))
	_heart_loss_tweens[heart_id] = tween


func _set_heart_texture(heart_icon: TextureRect, texture: Texture2D) -> void:
	if is_instance_valid(heart_icon):
		heart_icon.texture = texture


func _finish_heart_loss(
	heart_icon: TextureRect,
	heart_id: int,
	empty_texture: Texture2D
) -> void:
	if is_instance_valid(heart_icon):
		heart_icon.texture = empty_texture
	_heart_loss_tweens.erase(heart_id)


func _cancel_heart_animation(heart_icon: TextureRect) -> void:
	var heart_id := heart_icon.get_instance_id()
	var tween := _heart_loss_tweens.get(heart_id) as Tween
	if tween != null and tween.is_running():
		tween.kill()
	_heart_loss_tweens.erase(heart_id)


func _create_spike_hazard() -> void:
	var tile_size := Vector2(map_layer.tile_set.tile_size)
	var hazard := Area2D.new()
	hazard.name = "SpikeTiles"
	hazard.collision_layer = 0
	hazard.collision_mask = 2
	hazard.add_to_group("hazards")

	for cell in map_layer.get_used_cells():
		if map_layer.get_cell_source_id(cell) != SPIKE_TILE_SOURCE_ID:
			continue
		if not SPIKE_TILE_ATLAS_COORDS.has(map_layer.get_cell_atlas_coords(cell)):
			continue
		var cell_center := map_layer.to_global(map_layer.map_to_local(cell))
		var cell_bounds := Rect2(cell_center - tile_size * 0.5, tile_size)
		_spike_tile_bounds.append(cell_bounds)

		var hazard_shape := CollisionShape2D.new()
		hazard_shape.position = to_local(cell_center)
		var rectangle := RectangleShape2D.new()
		rectangle.size = tile_size + Vector2(0.0, 4.0)
		hazard_shape.shape = rectangle
		hazard.add_child(hazard_shape)

	if _spike_tile_bounds.is_empty():
		return

	var damage_timer := Timer.new()
	var selected_difficulty := clampi(difficulty, 0, SPIKE_DAMAGE_INTERVAL_BY_DIFFICULTY.size() - 1)
	damage_timer.wait_time = SPIKE_DAMAGE_INTERVAL_BY_DIFFICULTY[selected_difficulty]
	damage_timer.autostart = true
	damage_timer.timeout.connect(_damage_players_in_spikes.bind(hazard))
	hazard.add_child(damage_timer)
	hazard.body_entered.connect(_damage_player_in_spikes)
	add_child(hazard)


func _damage_player_in_spikes(body: Node2D) -> void:
	if not body.is_in_group("players") or not body.has_method("take_damage"):
		return
	if not (body is CharacterBody2D) or not body.is_on_floor():
		return
	for spike_bounds in _spike_tile_bounds:
		if absf(body.global_position.y - spike_bounds.position.y) <= 2.0:
			if body.global_position.x >= spike_bounds.position.x and body.global_position.x <= spike_bounds.end.x:
				body.take_damage(SPIKE_DAMAGE)
				return


func _damage_players_in_spikes(hazard: Area2D) -> void:
	for body in hazard.get_overlapping_bodies():
		_damage_player_in_spikes(body)


func _create_lava_hazard() -> void:
	var hazard := Area2D.new()
	hazard.name = "LavaTiles"
	hazard.collision_layer = 0
	hazard.collision_mask = 2
	hazard.monitorable = false
	hazard.add_to_group("hazards")
	var tile_size := Vector2(map_layer.tile_set.tile_size)

	for cell in map_layer.get_used_cells():
		if map_layer.get_cell_source_id(cell) != LAVA_TILE_SOURCE_ID:
			continue
		var atlas_coords := map_layer.get_cell_atlas_coords(cell)
		if (
			atlas_coords.x < LAVA_TILE_ATLAS_MIN.x
			or atlas_coords.x > LAVA_TILE_ATLAS_MAX.x
			or atlas_coords.y < LAVA_TILE_ATLAS_MIN.y
			or atlas_coords.y > LAVA_TILE_ATLAS_MAX.y
		):
			continue
		var cell_center := map_layer.to_global(map_layer.map_to_local(cell))
		var hazard_shape := CollisionShape2D.new()
		hazard_shape.position = to_local(cell_center)
		var rectangle := RectangleShape2D.new()
		rectangle.size = tile_size
		hazard_shape.shape = rectangle
		hazard.add_child(hazard_shape)

	hazard.body_entered.connect(_on_lava_body_entered)
	add_child(hazard)


func _on_lava_body_entered(body: Node2D) -> void:
	if body.is_in_group("players") and body.has_method("take_damage"):
		body.take_damage(LAVA_DAMAGE)


func _damage_players_on_lava() -> void:
	for player in _get_players():
		var player_cell := map_layer.local_to_map(
			map_layer.to_local(player.global_position + Vector2(0.0, 8.0))
		)
		if map_layer.get_cell_source_id(player_cell) != LAVA_TILE_SOURCE_ID:
			continue
		var atlas_coords := map_layer.get_cell_atlas_coords(player_cell)
		if (
			atlas_coords.x < LAVA_TILE_ATLAS_MIN.x
			or atlas_coords.x > LAVA_TILE_ATLAS_MAX.x
			or atlas_coords.y < LAVA_TILE_ATLAS_MIN.y
			or atlas_coords.y > LAVA_TILE_ATLAS_MAX.y
		):
			continue
		if player.has_method("take_damage"):
			player.take_damage(LAVA_DAMAGE)


func _setup_camera() -> void:
	game_camera = Camera2D.new()
	game_camera.name = "PlayersCamera"
	game_camera.position_smoothing_enabled = true
	game_camera.position_smoothing_speed = 5.0
	camera_bounds = _get_stage_bounds()
	game_camera.zoom = Vector2.ONE
	camera_vertical_position = get_viewport_rect().size.y * 0.5
	_set_camera_limits()
	add_child(game_camera)

	game_camera.position = get_viewport_rect().size * 0.5
	game_camera.make_current()


func _update_camera(_delta: float) -> void:
	if game_camera == null:
		return

	var players := _get_players()
	if players.is_empty():
		return

	var leading_player_x := -INF
	for player in players:
		leading_player_x = maxf(leading_player_x, player.global_position.x)
	var _scene_name := str(get_tree().current_scene.name) if get_tree().current_scene else ""
	var _cam_y_offset := -180.0 if _scene_name.to_lower().contains("level3") else 0.0
	game_camera.position = Vector2(leading_player_x, camera_vertical_position + _cam_y_offset)
	

func _keep_players_in_stage_bounds() -> void:
	if camera_bounds == Rect2():
		return

	var left := to_global(camera_bounds.position).x
	var right := to_global(camera_bounds.end).x
	var player_margin := 20.0
	for player in _get_players():
		var clamped_x := clampf(
			player.global_position.x,
			left + player_margin,
			right - player_margin
		)
		if not is_equal_approx(clamped_x, player.global_position.x):
			player.global_position.x = clamped_x
			if player is CharacterBody2D:
				player.velocity.x = 0.0


func _set_camera_limits() -> void:
	game_camera.limit_left = floori(camera_bounds.position.x)
	game_camera.limit_top = floori(camera_bounds.position.y)
	game_camera.limit_right = ceili(camera_bounds.end.x)
	var _scene_name := str(get_tree().current_scene.name) if get_tree().current_scene else ""
	var _bottom_limit := ceili(camera_bounds.end.y)
	if _scene_name.to_lower().contains("level3"):
		_bottom_limit -= 180
	game_camera.limit_bottom = _bottom_limit
	
	game_camera.limit_enabled = true


func _get_stage_bounds() -> Rect2:
	var bounds := Rect2()
	var has_bounds := false

	for background in [background_a, background_b]:
		if background == null or not background.visible:
			continue
		var background_bounds := _get_node_bounds(background, background.get_rect())
		bounds = background_bounds if not has_bounds else bounds.merge(background_bounds)
		has_bounds = true

	if floor_collision != null:
		var floor_rectangle := floor_collision.shape as RectangleShape2D
		if floor_rectangle != null:
			var floor_local_bounds := Rect2(
				-floor_rectangle.size * 0.5,
				floor_rectangle.size
			)
			var floor_bounds := _get_node_bounds(floor_collision, floor_local_bounds)
			if has_bounds:
				bounds.position.x = maxf(bounds.position.x, floor_bounds.position.x)
				bounds.end.x = minf(bounds.end.x, floor_bounds.end.x)
			else:
				bounds = floor_bounds
				has_bounds = true

	if not has_bounds:
		push_warning("Stage background and floor nodes are missing; using TileMapLayer bounds.")
		var used_rect := map_layer.get_used_rect()
		if used_rect.size == Vector2i.ZERO:
			return Rect2(Vector2.ZERO, get_viewport_rect().size)
		var tile_size := Vector2(map_layer.tile_set.tile_size)
		var map_local_bounds := Rect2(
			map_layer.map_to_local(used_rect.position) - tile_size * 0.5,
			Vector2(used_rect.size) * tile_size
		)
		bounds = _get_node_bounds(map_layer, map_local_bounds)
	return bounds


func _get_node_bounds(node: Node2D, local_bounds: Rect2) -> Rect2:
	var first_corner := to_local(node.to_global(local_bounds.position))
	var bounds := Rect2(first_corner, Vector2.ZERO)
	for corner in [
		Vector2(local_bounds.end.x, local_bounds.position.y),
		Vector2(local_bounds.position.x, local_bounds.end.y),
		local_bounds.end,
	]:
		bounds = bounds.expand(to_local(node.to_global(corner)))
	return bounds


func _get_players() -> Array[Node2D]:
	var players: Array[Node2D] = []
	for node in get_tree().get_nodes_in_group("players"):
		if node is Node2D:
			players.append(node)
	return players


func _add_map_collisions() -> void:
	var map_body := StaticBody2D.new()
	map_body.name = "MapObjectCollisions"
	map_body.collision_layer = 1
	map_body.collision_mask = 2
	map_body.transform = map_layer.transform
	map_body.add_to_group("map_colliders")

	var tile_shape := RectangleShape2D.new()
	tile_shape.size = Vector2(map_layer.tile_set.tile_size)
	for cell in map_layer.get_used_cells():
		if level_number >= 2 and cell == ROCK_TILE_COORDS:
			continue
		var collision_shape := CollisionShape2D.new()
		collision_shape.name = "Tile_%d_%d" % [cell.x, cell.y]
		collision_shape.position = map_layer.map_to_local(cell)
		collision_shape.shape = tile_shape
		map_body.add_child(collision_shape)

	add_child(map_body)
