extends Node2D

const PLAYER_SCENE := preload("res://Scenes/knight_player.tscn")
const HEALTH_BY_DIFFICULTY: Array[int] = [150, 100, 70]

@export_range(1, 3, 1) var player_count := 1
@export_enum("Easy", "Normal", "Hard") var difficulty := 1

@onready var map_layer: TileMapLayer = $TileMapLayer
@onready var floor_collision: CollisionShape2D = $WorldFloor/CollisionShape2D
@onready var background_a: Sprite2D = $"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector"
@onready var background_b: Sprite2D = $"8BitPixelGraphicBlueSkyBackgroundWithCloudsVector2"

var game_camera: Camera2D
var camera_bounds: Rect2
var camera_vertical_position := 0.0


func _ready() -> void:
	_add_map_collisions()
	_spawn_players()
	_setup_camera()


func _process(delta: float) -> void:
	_update_camera(delta)


func _spawn_players() -> void:
	var selected_difficulty := clampi(difficulty, 0, HEALTH_BY_DIFFICULTY.size() - 1)
	var selected_player_count := clampi(player_count, 1, 3)
	var controls_by_player := [
		"Player 1: WASD move | Space jump | Z/X/C attack | Q/E defend",
		"Player 2: Arrows move | Num0 jump | Num1/2/3 attack | Num7/9 defend",
		"Player 3: I/J/K/L move | B jump | U/O/P attack | ;/' defend",
	]
	var instructions: Label = $HUD/Instructions
	instructions.text = "\n".join(controls_by_player.slice(0, selected_player_count))
	instructions.text += "\nRun: Shift / Num5 / N / controller stick | Double jump: jump again in air"
	instructions.text += "\nEach connected controller is assigned to one player in player order."

	for slot in range(selected_player_count):
		var player := PLAYER_SCENE.instantiate()
		player.set("player_slot", slot)
		player.set("character_variant", slot)
		player.set("max_health", HEALTH_BY_DIFFICULTY[selected_difficulty])
		player.position = Vector2(273.0 + slot * 68.0, 584.0)
		add_child(player)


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
