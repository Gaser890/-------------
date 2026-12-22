extends Area2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node2D) -> void:
	if (
		not body.is_in_group("players")
		or not body.has_method("take_half_heart_damage")
	):
		return
	if body.call("take_half_heart_damage"):
		queue_free()
