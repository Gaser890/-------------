extends CharacterBody2D

enum EnemyKind { WOLVRINE, WIZARD }
enum Action { NONE, MELEE, DASH, CAST }

signal died(world_position: Vector2)

const GRAVITY := 1200.0
const FACING_DEADZONE := 12.0
const PROJECTILE_SCENE: PackedScene = preload("res://Scenes/enemy_projectile.tscn")
const WOLVRINE_FOLDERS: Array[String] = [
	"Wolvrine/Black_Werewolf",
	"Wolvrine/Red_Werewolf",
	"Wolvrine/White_Werewolf",
]
const WIZARD_FOLDERS: Array[String] = [
	"Wizard/Fire vizard",
	"Wizard/Lightning Mage",
	"Wizard/Wanderer Magican",
]
const DIFFICULTY_SETTINGS: Array[Dictionary] = [
	{
		"health": 3,
		"detection_range": 500.0,
		"wolf_speed": 105.0,
		"wolf_damage": 1,
		"wolf_attack_cooldown": 2.8,
		"wolf_dash_speed": 360.0,
		"wolf_dash_range": 190.0,
		"wolf_dash_cooldown": 8.0,
		"wizard_speed": 65.0,
		"wizard_attack_cooldown": 3.0,
		"wizard_special_cooldown": 9.0,
		"wizard_preferred_range": 340.0,
		"wizard_retreat_range": 105.0,
		"spell_range": 440.0,
		"projectile_speed": 260.0,
		"projectile_damage": 1,
		"special_damage": 1,
		"accuracy_spread": 22.0,
		"aim_lead": 0.0,
		"cast_windup": 0.5,
		"special_splash_radius": 54.0,
	},
	{
		"health": 3,
		"detection_range": 700.0,
		"wolf_speed": 145.0,
		"wolf_damage": 1,
		"wolf_attack_cooldown": 2.2,
		"wolf_dash_speed": 470.0,
		"wolf_dash_range": 270.0,
		"wolf_dash_cooldown": 6.0,
		"wizard_speed": 85.0,
		"wizard_attack_cooldown": 2.45,
		"wizard_special_cooldown": 7.5,
		"wizard_preferred_range": 430.0,
		"wizard_retreat_range": 150.0,
		"spell_range": 600.0,
		"projectile_speed": 340.0,
		"projectile_damage": 1,
		"special_damage": 1,
		"accuracy_spread": 14.0,
		"aim_lead": 0.06,
		"cast_windup": 0.4,
		"special_splash_radius": 68.0,
	},
	{
		"health": 3,
		"detection_range": 900.0,
		"wolf_speed": 185.0,
		"wolf_damage": 1,
		"wolf_attack_cooldown": 1.65,
		"wolf_dash_speed": 590.0,
		"wolf_dash_range": 360.0,
		"wolf_dash_cooldown": 4.8,
		"wizard_speed": 105.0,
		"wizard_attack_cooldown": 1.9,
		"wizard_special_cooldown": 6.0,
		"wizard_preferred_range": 500.0,
		"wizard_retreat_range": 200.0,
		"spell_range": 760.0,
		"projectile_speed": 430.0,
		"projectile_damage": 1,
		"special_damage": 2,
		"accuracy_spread": 8.0,
		"aim_lead": 0.14,
		"cast_windup": 0.32,
		"special_splash_radius": 82.0,
	},
]

@export_enum("Wolvrine", "Wizard") var enemy_kind: int = EnemyKind.WOLVRINE
@export_range(0, 2, 1) var variant := 0
@export_range(0, 2, 1) var difficulty := 1

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var charge_effect: AnimatedSprite2D = $ChargeEffect
@onready var attack_area: Area2D = $AttackArea
@onready var attack_shape: CollisionShape2D = $AttackArea/CollisionShape2D
@onready var body_shape: CollisionShape2D = $BodyCollision
@onready var hit_sound: AudioStreamPlayer = $HitSound

var health := 1
var _target: CharacterBody2D
var _action := Action.NONE
var _action_elapsed := 0.0
var _action_duration := 0.0
var _active_start := 0.0
var _active_end := 0.0
var _current_damage := 1
var _current_attack_range := 90.0
var _attack_active := false
var _hit_players: Dictionary = {}
var _attack_cooldown := 0.0
var _dash_cooldown := 0.0
var _jump_cooldown := 0.0
var _special_cooldown := 0.0
var _dodge_cooldown := 0.0
var _damage_cooldown := 0.0
var _hit_reaction_timer := 0.0
var _death_timer := 0.0
var _attack_index := 0
var _cast_sequence := 0
var _cast_launch_time := 0.0
var _cast_launched := false
var _cast_is_special := false
var _cast_animation: StringName
var _basic_spell_animation: StringName
var _special_spell_animation: StringName
var _basic_charge_animation: StringName
var _special_charge_animation: StringName
var _spell_color := Color("#ff782e")
var _facing := 1.0
var _activation_range := -1.0
var _awakened := true
var _dead := false


func configure(
	kind: int,
	variant_index: int,
	difficulty_index: int,
	activation_range: float = -1.0
) -> void:
	enemy_kind = clampi(kind, EnemyKind.WOLVRINE, EnemyKind.WIZARD)
	variant = clampi(variant_index, 0, 2)
	difficulty = clampi(difficulty_index, 0, DIFFICULTY_SETTINGS.size() - 1)
	_activation_range = activation_range
	_awakened = activation_range < 0.0


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 5
	attack_area.collision_layer = 0
	attack_area.collision_mask = 2
	attack_shape.shape = attack_shape.shape.duplicate()
	attack_shape.set_deferred("disabled", true)
	attack_area.body_entered.connect(_on_attack_body_entered)
	charge_effect.hide()
	_configure_spell_animations()
	var frames := _build_animations()
	sprite.sprite_frames = frames
	charge_effect.sprite_frames = frames
	health = int(_settings()["health"])
	_play(&"idle", true)


func _physics_process(delta: float) -> void:
	if _dead:
		_death_timer -= delta
		if _death_timer <= 0.0:
			queue_free()
		return

	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	_dash_cooldown = maxf(_dash_cooldown - delta, 0.0)
	_jump_cooldown = maxf(_jump_cooldown - delta, 0.0)
	_special_cooldown = maxf(_special_cooldown - delta, 0.0)
	_dodge_cooldown = maxf(_dodge_cooldown - delta, 0.0)
	_damage_cooldown = maxf(_damage_cooldown - delta, 0.0)
	_hit_reaction_timer = maxf(_hit_reaction_timer - delta, 0.0)

	if is_on_floor():
		if velocity.y > 0.0:
			velocity.y = 0.0
	else:
		velocity.y += GRAVITY * delta

	_target = _find_target()
	var level := get_parent()
	if (
		_target != null
		and level.has_method("is_position_over_lava")
		and bool(level.call("is_position_over_lava", _target.global_position))
	):
		_end_action()
		velocity.x = 0.0
		_play(&"idle")
		_move_and_slide_avoiding_lava()
		return

	if _hit_reaction_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
		_move_and_slide_avoiding_lava()
		return

	if _action != Action.NONE:
		_update_action(delta)
		_move_and_slide_avoiding_lava()
		return

	if _target == null:
		velocity.x = 0.0
		_play(&"idle")
		_move_and_slide_avoiding_lava()
		return

	_update_facing(_target)
	var distance := global_position.distance_to(_target.global_position)
	if _should_jump_to_target(_target):
		velocity.y = -390.0
		_jump_cooldown = 2.2
		velocity.x = -_facing * float(_settings()["wizard_speed"]) if enemy_kind == EnemyKind.WIZARD else _facing * float(_settings()["wolf_speed"])
		_play(&"jump", true)
		_move_and_slide_avoiding_lava()
		return

	if enemy_kind == EnemyKind.WOLVRINE:
		_update_wolvrine(distance)
	else:
		_update_wizard(distance)
	_move_and_slide_avoiding_lava()


func _move_and_slide_avoiding_lava() -> void:
	if not is_zero_approx(velocity.x):
		var level := get_parent()
		var next_position := global_position + Vector2(signf(velocity.x) * 24.0, 0.0)
		var currently_over_lava := (
			level.has_method("is_position_over_lava")
			and bool(level.call("is_position_over_lava", global_position))
		)
		if (
			not currently_over_lava
			and level.has_method("is_position_over_lava")
			and bool(level.call("is_position_over_lava", next_position))
		):
			velocity.x = 0.0
	move_and_slide()


func take_damage(amount: int) -> bool:
	if _dead or amount <= 0 or _damage_cooldown > 0.0:
		return false
	hit_sound.play()
	health = maxi(health - amount, 0)
	_damage_cooldown = 0.12
	if health == 0:
		_die()
		return true
	_end_action()
	_hit_reaction_timer = 0.28
	velocity.x = 0.0
	_play(&"hurt", true)
	return true


func _settings() -> Dictionary:
	return DIFFICULTY_SETTINGS[clampi(difficulty, 0, DIFFICULTY_SETTINGS.size() - 1)]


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
		var distance := global_position.distance_to(player.global_position)
		if distance < nearest_distance:
			nearest = player
			nearest_distance = distance
	return nearest


func _should_jump_to_target(target: CharacterBody2D) -> bool:
	return (
		(enemy_kind == EnemyKind.WOLVRINE or difficulty >= 1)
		and (
			_awakened
			or _activation_range < 0.0
			or global_position.distance_to(target.global_position) <= _activation_range
		)
		and _jump_cooldown <= 0.0
		and is_on_floor()
		and target.global_position.y < global_position.y - 72.0
	)


func _update_facing(target: Node2D) -> void:
	var horizontal_delta := target.global_position.x - global_position.x
	if absf(horizontal_delta) <= FACING_DEADZONE:
		return
	var direction := signf(horizontal_delta)
	if direction == _facing:
		return
	_facing = direction
	sprite.flip_h = _facing < 0.0
	charge_effect.flip_h = _facing < 0.0
	attack_area.position.x = _facing * (_current_attack_range * 0.5 + 16.0)


func _update_wolvrine(distance: float) -> void:
	var stats := _settings()
	if not _awakened:
		if distance > _activation_range:
			velocity.x = 0.0
			_play(&"idle")
			return
		_awakened = true
	if distance > float(stats["detection_range"]):
		velocity.x = 0.0
		_play(&"idle")
		return

	if (
		distance <= 88.0
		and _attack_cooldown <= 0.0
		and not _another_enemy_is_acting()
	):
		_start_wolvrine_attack()
		return
	if (
		_dash_cooldown <= 0.0
		and distance > 88.0
		and distance <= float(stats["wolf_dash_range"])
	):
		_start_dash()
		return

	if distance > 76.0:
		var speed := float(stats["wolf_speed"])
		if distance > 260.0:
			speed *= 1.15
		velocity.x = _facing * speed
		_play(&"run" if speed >= 170.0 else &"walk")
	else:
		velocity.x = 0.0
		_play(&"idle")


func _update_wizard(distance: float) -> void:
	var stats := _settings()
	if distance > float(stats["detection_range"]):
		velocity.x = 0.0
		_play(&"idle")
		return

	var spell_range := float(stats["spell_range"])
	var preferred_range := float(stats["wizard_preferred_range"])
	var retreat_range := float(stats["wizard_retreat_range"])

	if distance > spell_range:
		velocity.x = _facing * float(stats["wizard_speed"])
		_play(&"walk")
		return

	if distance < retreat_range:
		velocity.x = -_facing * float(stats["wizard_speed"]) * 1.25
		_play(&"run")
		return

	if (
		difficulty >= 2
		and _dodge_cooldown <= 0.0
		and distance < preferred_range
		and _target_is_approaching()
	):
		velocity.x = -_facing * float(stats["wizard_speed"]) * 1.4
		_dodge_cooldown = 2.4
		_play(&"run", true)
		return

	if distance > preferred_range and _attack_cooldown > 0.0:
		velocity.x = _facing * float(stats["wizard_speed"]) * 0.35
		_play(&"walk")
	elif distance < preferred_range * 0.72 and _attack_cooldown > 0.0:
		velocity.x = -_facing * float(stats["wizard_speed"]) * 0.55
		_play(&"walk")
	else:
		velocity.x = 0.0
		_play(&"idle")

	if _attack_cooldown <= 0.0 and not _another_enemy_is_acting():
		_start_wizard_cast(_should_use_special(distance))


func _another_enemy_is_acting() -> bool:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not (enemy is CharacterBody2D):
			continue
		if int(enemy.get("_action")) != Action.NONE:
			return true
	return false


func _target_is_approaching() -> bool:
	if _target == null:
		return false
	var target_body := _target as CharacterBody2D
	return signf(target_body.velocity.x) == -_facing


func _should_use_special(distance: float) -> bool:
	if _special_cooldown > 0.0:
		return false
	if difficulty >= 2:
		return true
	if _other_players_are_clustered():
		return true
	if difficulty == 1:
		return _cast_sequence % 3 == 2 and distance < 620.0
	return _cast_sequence % 5 == 4 and distance < 500.0


func _other_players_are_clustered() -> bool:
	if _target == null:
		return false
	for node in get_tree().get_nodes_in_group("players"):
		if node == _target or not (node is Node2D):
			continue
		if _target.global_position.distance_to((node as Node2D).global_position) < 112.0:
			return true
	return false


func _start_wolvrine_attack() -> void:
	var attack_animations: Array[StringName] = [&"attack_1", &"attack_2", &"attack_3"]
	var animation_name := attack_animations[_attack_index % attack_animations.size()]
	_attack_index += 1
	_action = Action.MELEE
	_action_elapsed = 0.0
	_action_duration = _animation_duration(animation_name)
	_active_start = _action_duration * 0.38
	_active_end = _action_duration * 0.82
	_current_damage = int(_settings()["wolf_damage"])
	_current_attack_range = 96.0
	_hit_players.clear()
	attack_area.position.x = _facing * (_current_attack_range * 0.5 + 16.0)
	_set_attack_shape(_current_attack_range)
	_set_attack_active(false)
	_attack_cooldown = float(_settings()["wolf_attack_cooldown"])
	_play(animation_name, true)


func _start_dash() -> void:
	_action = Action.DASH
	_action_elapsed = 0.0
	_action_duration = _animation_duration(&"run_attack")
	_active_start = 0.12
	_active_end = _action_duration * 0.78
	_current_damage = int(_settings()["wolf_damage"])
	_current_attack_range = 132.0
	_hit_players.clear()
	attack_area.position.x = _facing * (_current_attack_range * 0.5 + 28.0)
	_set_attack_shape(_current_attack_range)
	_set_attack_active(false)
	_dash_cooldown = float(_settings()["wolf_dash_cooldown"])
	_attack_cooldown = maxf(_attack_cooldown, 0.65)
	_play(&"run_attack", true)


func _start_wizard_cast(use_special: bool) -> void:
	var stats := _settings()
	_action = Action.CAST
	_action_elapsed = 0.0
	_cast_launch_time = float(stats["cast_windup"])
	_cast_is_special = use_special
	_cast_animation = _special_spell_animation if use_special else _basic_spell_animation
	_cast_launched = false
	_action_duration = _cast_launch_time + _animation_duration(_cast_animation) * 0.8
	_current_damage = int(stats["special_damage"] if use_special else stats["projectile_damage"])
	_attack_cooldown = float(stats["wizard_attack_cooldown"])
	if use_special:
		_special_cooldown = float(stats["wizard_special_cooldown"])
	_cast_sequence += 1
	var charge_name := _special_charge_animation if use_special else _basic_charge_animation
	charge_effect.position.x = _facing * 36.0
	charge_effect.play(charge_name, true)
	charge_effect.show()
	var charge_pose: StringName = &"attack_2" if use_special else &"attack_1"
	_play(charge_pose, true)


func _update_action(delta: float) -> void:
	_action_elapsed += delta
	match _action:
		Action.MELEE:
			velocity.x = 0.0
			_set_attack_active(_action_elapsed >= _active_start and _action_elapsed <= _active_end)
		Action.DASH:
			velocity.x = _facing * float(_settings()["wolf_dash_speed"])
			_set_attack_active(_action_elapsed >= _active_start and _action_elapsed <= _active_end)
		Action.CAST:
			velocity.x = 0.0
			if not _cast_launched and _action_elapsed >= _cast_launch_time:
				_cast_launched = true
				charge_effect.hide()
				_play(_cast_animation, true)
				_launch_spell()

	if _action_elapsed >= _action_duration:
		_end_action()


func _launch_spell() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	var stats := _settings()
	var origin := global_position + Vector2(_facing * 38.0, -58.0)
	var target_position := _target.global_position
	var target_body := _target as CharacterBody2D
	target_position += target_body.velocity * float(stats["aim_lead"])
	var direction := (target_position - origin).normalized()
	direction = direction.normalized()

	var damage := int(stats["projectile_damage"])
	var splash_radius := 0.0
	var projectile_speed := float(stats["projectile_speed"])
	if _cast_is_special:
		damage = int(stats["special_damage"])
		splash_radius = float(stats["special_splash_radius"])
		projectile_speed *= 0.82

	var projectile := PROJECTILE_SCENE.instantiate() as Area2D
	if projectile == null:
		push_error("Enemy projectile scene root must be an Area2D.")
		return
	projectile.call(
		"configure", direction, projectile_speed, damage, _spell_color, splash_radius, self
	)
	get_parent().add_child(projectile)
	projectile.global_position = origin


func _end_action() -> void:
	_set_attack_active(false)
	charge_effect.hide()
	_action = Action.NONE
	_action_elapsed = 0.0
	_action_duration = 0.0
	velocity.x = 0.0


func _set_attack_shape(width: float) -> void:
	var rectangle := attack_shape.shape as RectangleShape2D
	if rectangle == null:
		push_error("Enemy attack area requires a RectangleShape2D.")
		return
	rectangle.size = Vector2(width, 44.0)


func _set_attack_active(enabled: bool) -> void:
	if _attack_active == enabled:
		return
	_attack_active = enabled
	attack_shape.set_deferred("disabled", not enabled)


func _on_attack_body_entered(body: Node2D) -> void:
	if not _attack_active or not body.is_in_group("players") or not body.has_method("take_damage"):
		return
	var body_id := body.get_instance_id()
	if _hit_players.has(body_id):
		return
	_hit_players[body_id] = true
	body.call("take_damage", _current_damage, self)


func _die() -> void:
	_dead = true
	died.emit(global_position)
	_end_action()
	velocity = Vector2.ZERO
	collision_layer = 0
	collision_mask = 0
	body_shape.set_deferred("disabled", true)
	_death_timer = maxf(_animation_duration(&"dead"), 0.75)
	_play(&"dead", true)


func _configure_spell_animations() -> void:
	if enemy_kind != EnemyKind.WIZARD:
		return
	match variant:
		0:
			_basic_spell_animation = &"fireball"
			_special_spell_animation = &"flame_jet"
			_basic_charge_animation = &"charge_basic"
			_special_charge_animation = &"charge_special"
			_spell_color = Color("#ff782e")
		1:
			_basic_spell_animation = &"light_ball"
			_special_spell_animation = &"light_charge"
			_basic_charge_animation = &"charge_basic"
			_special_charge_animation = &"charge_special"
			_spell_color = Color("#75ddff")
		2:
			_basic_spell_animation = &"magic_arrow"
			_special_spell_animation = &"magic_sphere"
			_basic_charge_animation = &"charge_basic"
			_special_charge_animation = &"charge_special"
			_spell_color = Color("#a477ff")


func _build_animations() -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	var specs := _animation_specs()
	var folder := _enemy_folder()
	for animation_key in specs:
		var animation_name := StringName(animation_key)
		var definition: Dictionary = specs[animation_key]
		var sheet_path := "res://%s/%s" % [folder, definition["file"]]
		var sheet := load(sheet_path) as Texture2D
		if sheet == null:
			push_error("Missing enemy animation sheet: %s" % sheet_path)
			continue
		var frame_width := int(definition["frame_width"])
		if sheet.get_width() % frame_width != 0:
			push_error("Enemy animation width is not divisible by its frame width: %s" % sheet_path)
			continue

		frames.add_animation(animation_name)
		frames.set_animation_speed(animation_name, float(definition["fps"]))
		frames.set_animation_loop(animation_name, bool(definition["loop"]))
		var frame_count := int(float(sheet.get_width()) / float(frame_width))
		for frame_index in range(frame_count):
			var texture := AtlasTexture.new()
			texture.atlas = sheet
			texture.region = Rect2(frame_index * frame_width, 0, frame_width, sheet.get_height())
			texture.filter_clip = true
			frames.add_frame(animation_name, texture)
	return frames


func _animation_specs() -> Dictionary:
	var specs := {
		"idle": {"file": "Idle.png", "frame_width": 128, "fps": 7.0, "loop": true},
		"walk": {"file": "Walk.png", "frame_width": 128, "fps": 9.0, "loop": true},
		"run": {"file": "Run.png", "frame_width": 128, "fps": 12.0, "loop": true},
		"jump": {"file": "Jump.png", "frame_width": 128, "fps": 9.0, "loop": false},
		"attack_1": {"file": "Attack_1.png", "frame_width": 128, "fps": 10.0, "loop": false},
		"attack_2": {"file": "Attack_2.png", "frame_width": 128, "fps": 10.0, "loop": false},
		"hurt": {"file": "Hurt.png", "frame_width": 128, "fps": 8.0, "loop": false},
		"dead": {"file": "Dead.png", "frame_width": 128, "fps": 8.0, "loop": false},
	}
	if enemy_kind == EnemyKind.WOLVRINE:
		var walk_file := "walk.png" if variant == 0 else "Walk.png"
		specs["walk"]["file"] = walk_file
		specs["attack_3"] = {
			"file": "Attack_3.png", "frame_width": 128, "fps": 10.0, "loop": false
		}
		specs["run_attack"] = {
			"file": "Run+Attack.png", "frame_width": 128, "fps": 12.0, "loop": false
		}
	else:
		var charge_file := "Charge.png"
		var special_charge_file := "Charge.png"
		var spell_file := "Fireball.png"
		var special_spell_file := "Flame_jet.png"
		match variant:
			1:
				spell_file = "Light_ball.png"
				special_spell_file = "Light_charge.png"
			2:
				charge_file = "Charge_1.png"
				special_charge_file = "Charge_2.png"
				spell_file = "Magic_arrow.png"
				special_spell_file = "Magic_sphere.png"
		specs["charge_basic"] = {
			"file": charge_file, "frame_width": 64, "fps": 12.0, "loop": false
		}
		specs["charge_special"] = {
			"file": special_charge_file, "frame_width": 64, "fps": 12.0, "loop": false
		}
		var basic_spell_name := "fireball"
		var special_spell_name := "flame_jet"
		if variant == 1:
			basic_spell_name = "light_ball"
			special_spell_name = "light_charge"
		elif variant == 2:
			basic_spell_name = "magic_arrow"
			special_spell_name = "magic_sphere"
		specs[basic_spell_name] = {
			"file": spell_file, "frame_width": 128, "fps": 12.0, "loop": false
		}
		specs[special_spell_name] = {
			"file": special_spell_file, "frame_width": 128, "fps": 12.0, "loop": false
		}
	return specs


func _enemy_folder() -> String:
	if enemy_kind == EnemyKind.WOLVRINE:
		return WOLVRINE_FOLDERS[variant]
	return WIZARD_FOLDERS[variant]


func _animation_duration(animation_name: StringName) -> float:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(animation_name):
		return 0.5
	var frame_count := sprite.sprite_frames.get_frame_count(animation_name)
	var speed := sprite.sprite_frames.get_animation_speed(animation_name)
	return float(frame_count) / maxf(speed, 1.0)


func _play(animation_name: StringName, restart: bool = false) -> void:
	if sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(animation_name):
		push_error("Enemy animation is unavailable: %s" % animation_name)
		return
	if restart or sprite.animation != animation_name:
		sprite.play(animation_name)
