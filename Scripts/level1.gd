extends Node2D

@onready var map_layer: TileMapLayer = $TileMapLayer


func _ready() -> void:
	_add_map_collisions()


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
