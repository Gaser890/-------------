extends Area2D

const HEART_TEXTURE: Texture2D = preload("res://Assets/Hearts/PNG/basic/heart.png")

@onready var sprite: Sprite2D = $Sprite2D


func _ready() -> void:
	add_to_group("health_pickups")
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)
	var half_heart := AtlasTexture.new()
	half_heart.atlas = HEART_TEXTURE
	half_heart.region = Rect2(0.0, 0.0, HEART_TEXTURE.get_width() * 0.5, HEART_TEXTURE.get_height())
	half_heart.filter_clip = true
	sprite.texture = half_heart
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(2.0, 2.0)


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("players") or not body.has_method("heal_half_heart"):
		return
	if body.call("heal_half_heart"):
		queue_free()
