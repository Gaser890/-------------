extends Node2D

const PLAYER_SCENE := preload("res://Scenes/knight_player.tscn")
const HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/heart.png")
const EMPTY_HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/background.png")
const HEART_LOSS_SHEET := preload("res://Assets/Hearts/PNG/animated/border/heart_animated_1.png")
const HEART_LOSS_FRAME_COUNT := 5
const HEART_LOSS_FRAME_DURATION := 0.1
const SPIKE_DAMAGE := 1
const SPIKE_DAMAGE_INTERVAL_BY_DIFFICULTY: Array[float] = [1.2, 0.9, 0.6]
const SPIKE_TILE_SOURCE_ID := 1
const SPIKE_TILE_ATLAS_COORDS: Array[Vector2i] = [Vector2i(2, 19), Vector2i(3, 19)]

@export_range(1, 3, 1) var player_count := 1
@export_enum("Easy", "Normal", "Hard") var difficulty := 1

@onready var map_layer: TileMapLayer = $TileMapLayer
@onready var floor_collision: CollisionShape2D = $WorldFloor/CollisionShape2D
@onready var background_a: Sprite2D = $"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector"
@onready var background_b: Sprite2D = $"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector2"

var game_camera: Camera2D
var camera_bounds: Rect2
var camera_vertical_position := 0.0
var _heart_loss_tweens: Dictionary = {}
var _spike_tile_bounds: Array[Rect2] = []


func _ready() -> void:
	_add_map_collisions()
	_create_spike_hazard()
	_spawn_players()
	_setup_camera()


func _process(delta: float) -> void:
	_update_camera(delta)


func _spawn_players() -> void:
	var selected_player_count := clampi(player_count, 1, 3)
	var controls_by_player := [
		"Player 1: WASD move | Space jump | Z/X/C attack | Q/E defend",
		"Player 2: Arrows move | Num0 jump | Num1/2/3 attack | Num7/9 defend",
		"Player 3: I/J/K/L move | B jump | U/O/P attack | ;/' defend",
	]
	var hud := _get_or_create_hud()
	var instructions := hud.get_node_or_null("Instructions") as Label
	if instructions == null:
		instructions = Label.new()
		instructions.name = "Instructions"
		hud.add_child(instructions)
	instructions.offset_left = 20.0
	instructions.offset_top = 72.0
	instructions.offset_right = 1120.0
	instructions.offset_bottom = 204.0
	instructions.add_theme_font_size_override("font_size", 16)
	instructions.text = "\n".join(controls_by_player.slice(0, selected_player_count))
	instructions.text += "\nRun: Shift / Num5 / N / controller stick | Double jump: jump again in air"
	instructions.text += "\nEach connected controller is assigned to one player in player order."

	for slot in range(selected_player_count):
		var player := PLAYER_SCENE.instantiate()
		player.set("player_slot", slot)
		player.set("character_variant", slot)
		player.set("max_health", 3)
		player.position = Vector2(273.0 + slot * 68.0, 584.0)
		add_child(player)
		_add_player_health_bar(player, slot, selected_player_count)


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

	var hearts: Array[TextureRect] = []
	for heart_index in range(int(player.get("max_health"))):
		var heart_icon := TextureRect.new()
		heart_icon.name = "Heart%d" % (heart_index + 1)
		heart_icon.texture = HEART_TEXTURE
		heart_icon.custom_minimum_size = Vector2(44.0, 44.0)
		heart_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		heart_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		heart_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.add_child(heart_icon)
		hearts.append(heart_icon)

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
	hearts: Array[TextureRect],
	previous_health: Array[int]
) -> void:
	var old_health := previous_health[0]
	previous_health[0] = current_health

	if current_health > old_health:
		for heart_index in range(hearts.size()):
			var heart_icon := hearts[heart_index]
			_cancel_heart_animation(heart_icon)
			heart_icon.texture = HEART_TEXTURE if heart_index < current_health else EMPTY_HEART_TEXTURE
		return

	for heart_index in range(current_health, old_health):
		if heart_index >= 0 and heart_index < hearts.size():
			_animate_heart_loss(hearts[heart_index])


func _animate_heart_loss(heart_icon: TextureRect) -> void:
	_cancel_heart_animation(heart_icon)
	var frames: Array[Texture2D] = []
	for frame_index in range(HEART_LOSS_FRAME_COUNT):
		var frame := AtlasTexture.new()
		frame.atlas = HEART_LOSS_SHEET
		frame.region = Rect2(frame_index * 17, 0, 17, 17)
		frame.filter_clip = true
		frames.append(frame)

	heart_icon.texture = frames[0]
	var tween := create_tween()
	var heart_id := heart_icon.get_instance_id()
	for frame_index in range(1, frames.size()):
		tween.tween_interval(HEART_LOSS_FRAME_DURATION)
		tween.tween_callback(_set_heart_texture.bind(heart_icon, frames[frame_index]))
	tween.tween_interval(HEART_LOSS_FRAME_DURATION)
	tween.tween_callback(_finish_heart_loss.bind(heart_icon, heart_id))
	_heart_loss_tweens[heart_id] = tween


func _set_heart_texture(heart_icon: TextureRect, texture: Texture2D) -> void:
	if is_instance_valid(heart_icon):
		heart_icon.texture = texture


func _finish_heart_loss(heart_icon: TextureRect, heart_id: int) -> void:
	if is_instance_valid(heart_icon):
		heart_icon.texture = EMPTY_HEART_TEXTURE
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
		push_warning("No spike tiles were found in the level TileMapLayer.")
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

	var players_center := _get_players_bounds(players).get_center()
	game_camera.position = Vector2(players_center.x, camera_vertical_position)


func _set_camera_limits() -> void:
	game_camera.limit_left = floori(camera_bounds.position.x)
	game_camera.limit_top = floori(camera_bounds.position.y)
	game_camera.limit_right = ceili(camera_bounds.end.x)
	game_camera.limit_bottom = ceili(camera_bounds.end.y)
	game_camera.limit_enabled = true


func _get_stage_bounds() -> Rect2:
	var bounds := _get_node_bounds(background_a, background_a.get_rect())
	bounds = bounds.merge(_get_node_bounds(background_b, background_b.get_rect()))

	var floor_rectangle := floor_collision.shape as RectangleShape2D
	var floor_local_bounds := Rect2(-floor_rectangle.size * 0.5, floor_rectangle.size)
	var floor_bounds := _get_node_bounds(floor_collision, floor_local_bounds)
	bounds.position.x = maxf(bounds.position.x, floor_bounds.position.x)
	bounds.end.x = minf(bounds.end.x, floor_bounds.end.x)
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


func _get_players_bounds(players: Array[Node2D]) -> Rect2:
	var bounds := Rect2(players[0].position, Vector2.ZERO)
	for player in players:
		bounds = bounds.expand(player.position)
	return bounds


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
		var collision_shape := CollisionShape2D.new()
		collision_shape.name = "Tile_%d_%d" % [cell.x, cell.y]
		collision_shape.position = map_layer.map_to_local(cell)
		collision_shape.shape = tile_shape
		map_body.add_child(collision_shape)

	add_child(map_body)
