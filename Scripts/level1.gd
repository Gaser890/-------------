extends Node2D

const PLAYER_SCENE := preload("res://Scenes/knight_player.tscn")
const HEALTH_BY_DIFFICULTY: Array[int] = [150, 100, 70]

@export_range(1, 3, 1) var player_count := 1
@export_enum("Easy", "Normal", "Hard") var difficulty := 1

@onready var map_layer: TileMapLayer = $TileMapLayer


func _ready() -> void:
	_add_map_collisions()
	_spawn_players()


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
