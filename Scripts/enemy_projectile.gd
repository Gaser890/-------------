extends Area2D

const PROJECTILE_LIFETIME := 4.0

@onready var core: Polygon2D = $Core
@onready var trail: Line2D = $Trail
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _direction := Vector2.RIGHT
var _speed := 360.0
var _damage := 1
var _color := Color.WHITE
var _splash_radius := 0.0
var _lifetime := PROJECTILE_LIFETIME
var _source: Node2D


func configure(
	direction: Vector2,
	speed: float,
	damage: int,
	color: Color,
	splash_radius: float = 0.0,
	source: Node2D = null
) -> void:
	if direction.is_zero_approx():
		push_error("Enemy projectile requires a non-zero direction.")
		return
	_direction = direction.normalized()
	_speed = speed
	_damage = damage
	_color = color
	_splash_radius = splash_radius
	_source = source


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(_on_body_entered)
	core.color = _color
	trail.default_color = _color
	rotation = _direction.angle()
	collision_shape.shape = collision_shape.shape.duplicate()
	var circle := collision_shape.shape as CircleShape2D
	if circle == null:
		push_error("Enemy projectile requires a CircleShape2D.")
		return
	circle.radius = 11.0 if _splash_radius <= 0.0 else 15.0


func _physics_process(delta: float) -> void:
	global_position += _direction * _speed * delta
	_lifetime -= delta
	if _lifetime <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("players") or not body.has_method("take_damage"):
		return
	if _splash_radius <= 0.0:
		body.call("take_damage", _damage, _source)
	else:
		for node in get_tree().get_nodes_in_group("players"):
			if not (node is Node2D) or not node.has_method("take_damage"):
				continue
			var player := node as Node2D
			if global_position.distance_to(player.global_position) <= _splash_radius:
				player.call("take_damage", _damage, _source)
	queue_free()
