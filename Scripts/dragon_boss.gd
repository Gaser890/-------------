extends CharacterBody2D

signal died(world_position: Vector2)
signal health_changed(current_health: int, maximum_health: int)

const FLIGHT_SHEET := preload(
	"res://Final boss/dragon_attack_Godot_big_cells_6x3_fixed (1).png"
)
const HIT_SHEET := preload("res://Final boss/dragon_boss_hit_get_death_Godot_6x3.png")
const HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/heart.png")
const EMPTY_HEART_TEXTURE := preload("res://Assets/Hearts/PNG/basic/background.png")
const HEALTH_UNITS_PER_HEART := 2
const HEART_COUNT := 10
const MAX_HEALTH := HEART_COUNT * HEALTH_UNITS_PER_HEART
const ARMOR_RESISTANCE := 0.5
const PATROL_DISTANCE := 350.0
const MIN_FACING_FLIP_INTERVAL := 3.0
const ATTACK_BREATH := 0
const ATTACK_WING_BURST := 1
const ATTACK_EMBER_STRIKE := 2

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var body_collision: CollisionShape2D = $BodyCollision
@onready var attack_area: Area2D = $AttackArea
@onready var breath_shape: CollisionShape2D = $AttackArea/BreathShape
@onready var burst_shape: CollisionShape2D = $AttackArea/BurstShape
@onready var ember_shape: CollisionShape2D = $AttackArea/EmberShape

var health := MAX_HEALTH
var _origin := Vector2.ZERO
var _elapsed := 0.0
var _damage_cooldown := 0.0
var _facing_flip_cooldown := 0.0
var _hurt_animation_time := 0.0
var _attack_cooldown := 3.0
var _attack_windup := 0.0
var _attack_active_time := 0.0
var _attack_damage := 1
var _attack_active := false
var _attack_index := 0
var _attack_hits: Dictionary = {}
var _active_shape: CollisionShape2D
var _dead := false
var _encounter_active := false
var _facing := 1.0
var _boss_hud: CanvasLayer
var _heart_slots: Array[HBoxContainer] = []
var _full_heart_halves: Array[Texture2D] = []
var _empty_heart_halves: Array[Texture2D] = []
var _boss_title: Label


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	attack_area.collision_layer = 0
	attack_area.collision_mask = 2
	attack_area.body_entered.connect(_on_attack_body_entered)
	_origin = position
	_build_animations()
	_build_boss_hud()
	_update_boss_hud()
	sprite.play(&"hover")
	deactivate()


func activate() -> void:
	if _dead or _encounter_active:
		return
	_encounter_active = true
	sprite.show()
	_boss_hud.show()
	collision_layer = 4
	body_collision.set_deferred("disabled", false)
	attack_area.monitoring = true
	_attack_cooldown = 3.0


func deactivate() -> void:
	_encounter_active = false
	sprite.hide()
	if is_instance_valid(_boss_hud):
		_boss_hud.hide()
	collision_layer = 0
	body_collision.set_deferred("disabled", true)
	attack_area.monitoring = false
	_disable_attack_shapes()


func _physics_process(delta: float) -> void:
	if _dead or not _encounter_active:
		return

	_elapsed += delta
	_damage_cooldown = maxf(_damage_cooldown - delta, 0.0)
	_facing_flip_cooldown = maxf(_facing_flip_cooldown - delta, 0.0)
	var phase := _get_phase()
	var patrol_speed := 0.75 if phase == 1 else (0.95 if phase == 2 else 1.15)

	var target := _find_target()
	if target != null:
		var horizontal_offset := target.global_position.x - global_position.x
		var target_facing := signf(horizontal_offset)
		if (
			not is_zero_approx(horizontal_offset)
			and target_facing != _facing
			and _facing_flip_cooldown == 0.0
		):
			_facing = target_facing
			sprite.flip_h = _facing < 0.0
			_facing_flip_cooldown = MIN_FACING_FLIP_INTERVAL

	var patrol_target_x := _origin.x + sin(_elapsed * patrol_speed) * PATROL_DISTANCE
	if target != null:
		var strafe_target_x := clampf(
			target.position.x + _facing * 220.0,
			_origin.x - PATROL_DISTANCE,
			_origin.x + PATROL_DISTANCE
		)
		patrol_target_x = lerpf(patrol_target_x, strafe_target_x, 0.35)
	var glide_speed := 400.0 if phase == 1 else (520.0 if phase == 2 else 640.0)
	position.x = move_toward(position.x, patrol_target_x, glide_speed * delta)
	var bob_target_y := _origin.y + sin(_elapsed * 1.5) * 20.0
	position.y = move_toward(position.y, bob_target_y, 80.0 * delta)

	if _hurt_animation_time > 0.0:
		_hurt_animation_time = maxf(_hurt_animation_time - delta, 0.0)
		if _hurt_animation_time == 0.0:
			sprite.play(&"hover")
		else:
			return

	if _attack_windup > 0.0:
		_attack_windup = maxf(_attack_windup - delta, 0.0)
		if _attack_windup == 0.0:
			_attack_active = true
			_active_shape.set_deferred("disabled", false)
			_attack_active_time = 0.32 if phase == 1 else 0.36
		return

	if _attack_active_time > 0.0:
		_attack_active_time = maxf(_attack_active_time - delta, 0.0)
		if _attack_active_time == 0.0:
			_end_attack()
		return

	if target == null:
		return
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _attack_cooldown == 0.0:
		_begin_attack(target, phase)


func take_damage(amount: int) -> bool:
	if _dead or amount <= 0 or _damage_cooldown > 0.0:
		return false
	var damage_units := maxi(
		1,
		roundi(amount * HEALTH_UNITS_PER_HEART * (1.0 - ARMOR_RESISTANCE))
	)
	health = maxi(health - damage_units, 0)
	_damage_cooldown = 0.14
	_update_boss_hud()
	health_changed.emit(health, MAX_HEALTH)
	if health == 0:
		_die()
	elif _attack_windup <= 0.0 and _attack_active_time <= 0.0:
		_hurt_animation_time = 0.35
		sprite.play(&"hurt")
	return true


func _begin_attack(target: CharacterBody2D, phase: int) -> void:
	var pattern_count := 2 if phase == 1 else 3
	var pattern := _attack_index % pattern_count
	_attack_index += 1
	_attack_hits.clear()
	_disable_attack_shapes()

	match pattern:
		ATTACK_BREATH:
			_active_shape = breath_shape
			breath_shape.position = Vector2(_facing * 190.0, 112.0)
			breath_shape.rotation = PI * 0.5
			_attack_damage = 1
			sprite.play(&"fire_breath")
		ATTACK_WING_BURST:
			_active_shape = burst_shape
			burst_shape.position = Vector2(0.0, 112.0)
			_attack_damage = 1
			sprite.play(&"ember_burst")
		ATTACK_EMBER_STRIKE:
			_active_shape = ember_shape
			ember_shape.position = Vector2(
				clampf(target.global_position.x - global_position.x, -360.0, 360.0),
				clampf(target.global_position.y - global_position.y, 90.0, 250.0)
			)
			_attack_damage = 1
			sprite.play(&"ember_burst")

	_attack_windup = 1.1 if phase == 1 else (1.0 if phase == 2 else 0.85)


func _end_attack() -> void:
	_attack_active = false
	if is_instance_valid(_active_shape):
		_active_shape.set_deferred("disabled", true)
	_active_shape = null
	_attack_cooldown = 3.0 if _get_phase() == 1 else (2.7 if _get_phase() == 2 else 2.4)
	if not _dead:
		sprite.play(&"hover")


func _disable_attack_shapes() -> void:
	_attack_active = false
	breath_shape.set_deferred("disabled", true)
	burst_shape.set_deferred("disabled", true)
	ember_shape.set_deferred("disabled", true)


func _on_attack_body_entered(body: Node2D) -> void:
	if not _attack_active or not body.is_in_group("players") or not body.has_method("take_damage"):
		return
	var body_id := body.get_instance_id()
	if _attack_hits.has(body_id):
		return
	_attack_hits[body_id] = true
	body.call("take_damage", _attack_damage, self)


func _find_target() -> CharacterBody2D:
	var nearest: CharacterBody2D
	var nearest_distance := INF
	for node in get_tree().get_nodes_in_group("players"):
		if not (node is CharacterBody2D) or not node.has_method("take_damage"):
			continue
		var player := node as CharacterBody2D
		var player_health: Variant = player.get("health")
		if player_health != null and int(player_health) <= 0:
			continue
		var distance := global_position.distance_squared_to(player.global_position)
		if distance < nearest_distance:
			nearest = player
			nearest_distance = distance
	return nearest


func _get_phase() -> int:
	if health <= MAX_HEALTH * 0.3:
		return 3
	if health <= MAX_HEALTH * 0.65:
		return 2
	return 1


func _die() -> void:
	_dead = true
	collision_layer = 0
	collision_mask = 0
	body_collision.set_deferred("disabled", true)
	_disable_attack_shapes()
	sprite.play(&"death")
	var animation_speed := sprite.sprite_frames.get_animation_speed(&"death")
	var animation_duration := (
		float(sprite.sprite_frames.get_frame_count(&"death")) / maxf(animation_speed, 1.0)
	)
	await get_tree().create_timer(animation_duration).timeout
	died.emit(global_position)
	queue_free()


func _build_animations() -> void:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	_add_animation(frames, &"hover", 8.0, true)
	_add_animation(frames, &"fire_breath", 10.0, false)
	_add_animation(frames, &"ember_burst", 9.0, false)
	_add_animation(frames, &"hurt", 12.0, false)
	_add_animation(frames, &"death", 8.0, false)
	_add_sheet_frames(frames, &"hover", FLIGHT_SHEET, 0, [0, 1, 2, 3, 4])
	_add_sheet_frames(frames, &"fire_breath", FLIGHT_SHEET, 0, [4, 5])
	_add_sheet_frames(frames, &"fire_breath", FLIGHT_SHEET, 1, [0, 1, 2])
	_add_sheet_frames(frames, &"ember_burst", FLIGHT_SHEET, 2, [0, 1, 2, 3, 4])
	_add_sheet_frames(frames, &"hurt", HIT_SHEET, 0, [0, 1, 2, 3, 4, 5])
	_add_sheet_frames(frames, &"death", HIT_SHEET, 1, [0, 1, 2, 3, 4, 5])
	_add_sheet_frames(frames, &"death", HIT_SHEET, 2, [0, 1, 2, 3, 4, 5])
	sprite.sprite_frames = frames
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.scale = Vector2(0.88, 0.88)


func _add_animation(
	frames: SpriteFrames, animation_name: StringName, speed: float, loop: bool
) -> void:
	frames.add_animation(animation_name)
	frames.set_animation_speed(animation_name, speed)
	frames.set_animation_loop(animation_name, loop)


func _add_sheet_frames(
	frames: SpriteFrames,
	animation_name: StringName,
	sheet: Texture2D,
	row: int,
	columns: Array[int]
) -> void:
	for column in columns:
		var frame := AtlasTexture.new()
		frame.atlas = sheet
		frame.region = Rect2(column * 768, row * 768, 768, 768)
		frame.filter_clip = true
		frames.add_frame(animation_name, frame)


func _build_boss_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "BossHUD"
	layer.layer = 20
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_boss_hud = layer
	add_child(layer)

	var layout := VBoxContainer.new()
	layout.anchor_left = 0.5
	layout.anchor_right = 0.5
	layout.offset_left = -220.0
	layout.offset_right = 220.0
	layout.offset_top = 18.0
	layout.offset_bottom = 100.0
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 4)
	layer.add_child(layout)

	_boss_title = Label.new()
	_boss_title.text = "Final Dragon"
	_boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_title.add_theme_font_size_override("font_size", 22)
	_boss_title.add_theme_color_override("font_color", Color("#ffe28a"))
	_boss_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_boss_title.add_theme_constant_override("outline_size", 3)
	layout.add_child(_boss_title)

	_full_heart_halves = [
		_create_heart_half(HEART_TEXTURE, false),
		_create_heart_half(HEART_TEXTURE, true),
	]
	_empty_heart_halves = [
		_create_heart_half(EMPTY_HEART_TEXTURE, false),
		_create_heart_half(EMPTY_HEART_TEXTURE, true),
	]
	var hearts := HBoxContainer.new()
	hearts.alignment = BoxContainer.ALIGNMENT_CENTER
	hearts.add_theme_constant_override("separation", 3)
	layout.add_child(hearts)
	for heart_index in range(HEART_COUNT):
		var heart_slot := HBoxContainer.new()
		heart_slot.custom_minimum_size = Vector2(36.0, 36.0)
		heart_slot.add_theme_constant_override("separation", 0)
		hearts.add_child(heart_slot)
		for half_index in range(HEALTH_UNITS_PER_HEART):
			var half_icon := TextureRect.new()
			half_icon.texture = _full_heart_halves[half_index]
			half_icon.custom_minimum_size = Vector2(18.0, 36.0)
			half_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			half_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			half_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			heart_slot.add_child(half_icon)
		_heart_slots.append(heart_slot)


func _create_heart_half(texture: Texture2D, right_half: bool) -> AtlasTexture:
	var half_texture := AtlasTexture.new()
	half_texture.atlas = texture
	var half_width := float(texture.get_width()) * 0.5
	var x_position := half_width if right_half else 0.0
	half_texture.region = Rect2(x_position, 0.0, half_width, texture.get_height())
	half_texture.filter_clip = true
	return half_texture


func _update_boss_hud() -> void:
	if _boss_title == null:
		return
	for heart_index in range(_heart_slots.size()):
		var current_units := clampi(
			health - heart_index * HEALTH_UNITS_PER_HEART,
			0,
			HEALTH_UNITS_PER_HEART
		)
		var left_half := _heart_slots[heart_index].get_child(0) as TextureRect
		var right_half := _heart_slots[heart_index].get_child(1) as TextureRect
		left_half.texture = (
			_full_heart_halves[0] if current_units >= 1 else _empty_heart_halves[0]
		)
		right_half.texture = (
			_full_heart_halves[1] if current_units >= 2 else _empty_heart_halves[1]
		)
