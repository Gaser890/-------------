extends CharacterBody2D

const GRAVITY := 1200.0
const MOVE_SPEED := 220.0
const RUN_SPEED := 360.0
const JUMP_VELOCITY := -470.0
const MAX_JUMPS := 2
const HEALTH_UNITS_PER_HEART := 2
const ATTACK_REACH := 48.0
const ATTACK_HIT_WINDUP := 0.08
const ATTACK_ACTIVE_DURATION := 0.36
const PLATFORM_IMMUNITY_HEIGHT := 16.0
const HURT_ANIMATION_DURATION := 0.25
const MOVE_DEADZONE := 0.55
const R2_TRIGGER_THRESHOLD := 0.5
const CONTROLLER_ACTIONS := [
	"move_left", "move_right", "move_up", "move_down", "jump", "run",
	"attack_1", "attack_2", "attack_3", "defend", "protect", "interact",
]

const ANIMATIONS := {
	"idle": {"sheet": "Idle", "frames": 4, "speed": 6.0, "loop": true},
	"walk": {"sheet": "Walk", "frames": 8, "speed": 9.0, "loop": true, "align_x": true},
	"run": {"sheet": "Run", "frames": 7, "speed": 12.0, "loop": true, "align_x": true},
	"run_attack": {"sheet": "Run+Attack", "frames": 6, "speed": 12.0, "loop": false},
	"attack_1": {"sheet": "Attack 1", "frames": 5, "speed": 10.0, "loop": false},
	"attack_2": {"sheet": "Attack 2", "frames": 5, "speed": 10.0, "loop": false},
	"attack_3": {"sheet": "Attack 3", "frames": 4, "speed": 10.0, "loop": false},
	"dead": {"sheet": "Dead", "frames": 6, "speed": 8.0, "loop": false},
	"defend": {"sheet": "Defend", "frames": 5, "speed": 8.0, "loop": true},
	"hurt": {"sheet": "Hurt", "frames": 2, "speed": 8.0, "loop": false},
	"jump": {"sheet": "Jump", "frames": 6, "speed": 9.0, "loop": false},
	"protect": {"sheet": "Protect", "frames": 1, "speed": 1.0, "loop": true},
}
const LIGHTNING_MAGE_ANIMATIONS := {
	"idle": {"sheet": "Idle", "frames": 7, "speed": 6.0, "loop": true, "frame_width": 128},
	"walk": {"sheet": "Walk", "frames": 7, "speed": 9.0, "loop": true, "frame_width": 128},
	"run": {"sheet": "Run", "frames": 8, "speed": 12.0, "loop": true, "frame_width": 128},
	"run_attack": {"sheet": "Attack_1", "frames": 10, "speed": 10.0, "loop": false, "frame_width": 128},
	"attack_1": {"sheet": "Attack_1", "frames": 10, "speed": 10.0, "loop": false, "frame_width": 128},
	"attack_2": {"sheet": "Attack_2", "frames": 4, "speed": 10.0, "loop": false, "frame_width": 128},
	"attack_3": {"sheet": "Attack_2", "frames": 4, "speed": 10.0, "loop": false, "frame_width": 128},
	"dead": {"sheet": "Dead", "frames": 5, "speed": 8.0, "loop": false, "frame_width": 128},
	"defend": {"sheet": "Idle", "frames": 7, "speed": 8.0, "loop": true, "frame_width": 128},
	"hurt": {"sheet": "Hurt", "frames": 3, "speed": 8.0, "loop": false, "frame_width": 128},
	"jump": {"sheet": "Jump", "frames": 8, "speed": 9.0, "loop": false, "frame_width": 128},
	"protect": {"sheet": "Idle", "frames": 7, "speed": 1.0, "loop": true, "frame_width": 128},
}

@export_range(0, 2, 1) var player_slot := 0
@export_range(0, 2, 1) var character_variant := 0
@export_range(1, 5, 0.5) var max_health := 5.0
@export_range(1, 5, 0.5) var starting_health := 3.0

signal health_changed(current_health: int, maximum_health: int)
signal player_game_over(player_slot: int)

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D
@onready var hit_sound: AudioStreamPlayer = $HitSound
@onready var sword_hit_sound: AudioStreamPlayer = $SwordHitSound
@onready var sword_clash_sound: AudioStreamPlayer = $SwordClashSound
@onready var run_sound: AudioStreamPlayer2D = $RunSound

var facing := 1.0
var health := 6
var _jumps_used := 0
var _action_locked := false
var _is_dead := false
var _attack_windup_left := 0.0
var _attack_time_left := 0.0
var _hurt_animation_time_left := 0.0
var _damage_cooldown := 0.0
var _joypad_device := -1
var _pending_joypad_just_pressed: Array[int] = []
var _joypad_just_pressed: Array[int] = []
var _controller_axis_was_pressed: Dictionary = {}
var _controller_axis_just_pressed: Dictionary = {}


func _ready() -> void:
	add_to_group("players")
	_configure_inputs()
	_build_animations()
	if character_variant == 2:
		sprite.position.y = -64.0
	health = int(mini(starting_health, max_health) * HEALTH_UNITS_PER_HEART)
	health_changed.emit(health, _maximum_health_units())
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_select_joypad()
	sprite.animation_finished.connect(_on_animation_finished)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)
	attack_hitbox.set_deferred("monitoring", true)
	var run_stream := run_sound.stream as AudioStreamMP3
	if run_stream != null:
		run_stream.loop = true
	_play_animation(&"idle")


func _physics_process(delta: float) -> void:
	_joypad_just_pressed = _pending_joypad_just_pressed.duplicate()
	_pending_joypad_just_pressed.clear()
	_update_controller_axis_just_pressed()
	_damage_cooldown = maxf(_damage_cooldown - delta, 0.0)
	_hurt_animation_time_left = maxf(_hurt_animation_time_left - delta, 0.0)

	if is_on_floor():
		_jumps_used = 0
	else:
		velocity.y += GRAVITY * delta
	if is_on_floor() and velocity.y > 0.0:
		velocity.y = 0.0

	if _attack_windup_left > 0.0:
		_attack_windup_left = maxf(_attack_windup_left - delta, 0.0)
		if _attack_windup_left == 0.0 and _action_locked and not _is_dead:
			_attack_time_left = ATTACK_ACTIVE_DURATION
			_set_attack_enabled(true)
	elif _attack_time_left > 0.0:
		_attack_time_left -= delta
		if _attack_time_left <= 0.0:
			_set_attack_enabled(false)

	if _is_dead:
		move_and_slide()
		_update_run_sound()
		return

	var move_direction := Input.get_axis(_action("move_left"), _action("move_right"))
	if is_zero_approx(move_direction):
		move_direction = _get_joystick_direction()
	if absf(move_direction) < MOVE_DEADZONE:
		move_direction = 0.0
	if move_direction != 0.0:
		facing = signf(move_direction)
		sprite.flip_h = facing < 0.0
		attack_hitbox.position.x = ATTACK_REACH * facing

	if not _action_locked:
		if _action_just_pressed("death_test"):
			die()
		elif _action_just_pressed("hurt_test"):
			take_damage(1)
		elif _action_just_pressed("attack_1"):
			_start_attack(&"attack_1")
		elif _action_just_pressed("attack_2"):
			_start_attack(&"attack_2")
		elif _action_just_pressed("attack_3"):
			_start_attack(&"attack_3")

	if _action_locked:
		if _is_dead:
			velocity.x = 0.0
		else:
			var attack_move_speed := RUN_SPEED if _action_pressed("run") else MOVE_SPEED
			velocity.x = move_direction * attack_move_speed
		move_and_slide()
		_update_run_sound()
		return

	var wants_run := _action_pressed("run")
	var speed := RUN_SPEED if wants_run else MOVE_SPEED
	velocity.x = move_direction * speed

	if _action_just_pressed("jump") and (
		is_on_floor() or _jumps_used == 1
	) and _jumps_used < MAX_JUMPS:
		_jumps_used += 1
		velocity.y = JUMP_VELOCITY
		_play_animation(&"jump", true)
	elif _action_pressed("defend"):
		velocity.x = 0.0
		_play_animation(&"defend")
	elif _action_pressed("protect"):
		velocity.x = 0.0
		_play_animation(&"protect")
	elif _hurt_animation_time_left > 0.0:
		pass
	elif not is_on_floor():
		if sprite.animation != &"jump":
			_play_animation(&"jump")
	elif move_direction == 0.0:
		_play_animation(&"idle")
	elif wants_run:
		_play_animation(&"run")
	else:
		_play_animation(&"walk")

	move_and_slide()
	_update_run_sound()


func _update_run_sound() -> void:
	if velocity.x != 0.0 and is_on_floor():
		if not run_sound.playing:
			run_sound.play()
	else:
		run_sound.stop()


func take_damage(amount: int, source: Node2D = null) -> void:
	if amount <= 0:
		return
	_apply_damage(
		amount * HEALTH_UNITS_PER_HEART,
		source,
		amount >= max_health
	)


func take_half_heart_damage(source: Node2D = null) -> bool:
	return _apply_damage(1, source, true)


func _apply_damage(
	amount_units: int,
	source: Node2D = null,
	bypass_cooldown := false
) -> bool:
	if _is_dead or amount_units <= 0 or (_damage_cooldown > 0.0 and not bypass_cooldown):
		return false
	if is_instance_valid(source) and is_blocking():
		sword_clash_sound.play()
		return false
	if is_instance_valid(source) and _is_safely_above(source):
		return false
	if is_instance_valid(source) and source.is_in_group("players"):
		hit_sound.play()
	health = maxi(health - amount_units, 0)
	_damage_cooldown = 0.8
	health_changed.emit(health, _maximum_health_units())
	if health == 0:
		die()
	else:
		_action_locked = false
		_attack_windup_left = 0.0
		_attack_time_left = 0.0
		_set_attack_enabled(false)
		_hurt_animation_time_left = HURT_ANIMATION_DURATION
		_play_animation(&"hurt", true)
	return true


func heal_half_heart() -> bool:
	if _is_dead or health >= _maximum_health_units():
		return false
	health += 1
	health_changed.emit(health, _maximum_health_units())
	return true


func take_one_heart_damage() -> bool:
	if _is_dead:
		return false
	_apply_damage(HEALTH_UNITS_PER_HEART, null, true)
	return true


func _maximum_health_units() -> int:
	return int(max_health * HEALTH_UNITS_PER_HEART)


func is_blocking() -> bool:
	return _action_pressed("defend") or _action_pressed("protect")


func _is_safely_above(source: Node2D) -> bool:
	return (
		is_on_floor()
		and source.global_position.y - global_position.y >= PLATFORM_IMMUNITY_HEIGHT
	)


func die() -> void:
	if _is_dead:
		return
	_is_dead = true
	health = 0
	health_changed.emit(health, _maximum_health_units())
	player_game_over.emit(player_slot)
	_action_locked = true
	_attack_windup_left = 0.0
	_attack_time_left = 0.0
	_hurt_animation_time_left = 0.0
	_set_attack_enabled(false)
	velocity = Vector2.ZERO
	_play_animation(&"dead")


func _start_attack(animation_name: StringName) -> void:
	var move_direction := Input.get_axis(_action("move_left"), _action("move_right"))
	var wants_run := _action_pressed("run")
	var chosen_animation := &"run_attack" if animation_name == &"attack_1" and wants_run and move_direction != 0.0 else animation_name
	_action_locked = true
	_attack_windup_left = ATTACK_HIT_WINDUP
	_attack_time_left = 0.0
	_hurt_animation_time_left = 0.0
	attack_hitbox.position.x = ATTACK_REACH * facing
	_set_attack_enabled(false)
	_play_animation(chosen_animation, true)


func _play_animation(animation_name: StringName, restart: bool = false) -> void:
	if restart or sprite.animation != animation_name:
		sprite.play(animation_name)
	if animation_name == &"idle":
		sprite.frame = 0
		sprite.pause()


func _on_animation_finished() -> void:
	if sprite.animation == &"dead":
		return
	if _action_locked:
		_action_locked = false
		_attack_windup_left = 0.0
		_attack_time_left = 0.0
		_set_attack_enabled(false)


func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	if body == self or body.is_in_group("players"):
		return
	if body.has_method("is_blocking") and bool(body.call("is_blocking")):
		sword_clash_sound.play()
		return
	if body.has_method("take_damage"):
		if body.take_damage(1):
			sword_hit_sound.play()


func _set_attack_enabled(enabled: bool) -> void:
	attack_shape.set_deferred("disabled", not enabled)


func _action(action_name: String) -> StringName:
	return StringName("p%d_%s" % [player_slot + 1, action_name])


func _get_joystick_direction() -> float:
	if _joypad_device < 0:
		return 0.0
	var axis_value := (
		_controller_action_axis_value("move_right")
		- _controller_action_axis_value("move_left")
	)
	return clampf(axis_value, -1.0, 1.0) if absf(axis_value) >= MOVE_DEADZONE else 0.0


func _select_joypad() -> void:
	var available_joypads: Array[int] = []
	for device in Input.get_connected_joypads():
		if Input.get_joy_name(device).strip_edges().is_empty():
			push_warning("Ignoring gamepad device %d because it has no available name." % device)
			continue
		available_joypads.append(device)

	if player_slot >= available_joypads.size():
		_joypad_device = -1
		return
	_joypad_device = available_joypads[player_slot]


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_select_joypad()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.device == _joypad_device and event.pressed:
		if not _pending_joypad_just_pressed.has(event.button_index):
			_pending_joypad_just_pressed.append(event.button_index)


func _action_just_pressed(action_name: String) -> bool:
	if Input.is_action_just_pressed(_action(action_name)):
		return true
	var controller_action := StringName(action_name)
	if (
		_joypad_device < 0
		or not SettingsManager.has_controller_binding(controller_action)
	):
		return false
	if _controller_axis_just_pressed.has(controller_action):
		return true
	var binding := SettingsManager.get_controller_binding(controller_action)
	return (
		binding is InputEventJoypadButton
		and _joypad_just_pressed.has((binding as InputEventJoypadButton).button_index)
	)


func _update_controller_axis_just_pressed() -> void:
	_controller_axis_just_pressed.clear()
	for action_name in CONTROLLER_ACTIONS:
		var action := StringName(action_name)
		var binding := SettingsManager.get_controller_binding(action)
		var is_pressed := (
			binding is InputEventJoypadMotion
			and _controller_action_pressed(action_name)
		)
		if is_pressed and not bool(_controller_axis_was_pressed.get(action, false)):
			_controller_axis_just_pressed[action] = true
		_controller_axis_was_pressed[action] = is_pressed


func _action_pressed(action_name: String) -> bool:
	if Input.is_action_pressed(_action(action_name)):
		return true
	return _controller_action_pressed(action_name)


func _controller_action_pressed(action_name: String) -> bool:
	return _controller_action_axis_value(action_name) > 0.0


func _controller_action_axis_value(action_name: String) -> float:
	if (
		_joypad_device < 0
		or not SettingsManager.has_controller_binding(StringName(action_name))
	):
		return 0.0
	var binding := SettingsManager.get_controller_binding(StringName(action_name))
	if binding is InputEventJoypadButton:
		return (
			1.0
			if Input.is_joy_button_pressed(
				_joypad_device, (binding as InputEventJoypadButton).button_index
			)
			else 0.0
		)
	if binding is InputEventJoypadMotion:
		var motion_binding := binding as InputEventJoypadMotion
		var axis_value := Input.get_joy_axis(_joypad_device, motion_binding.axis) * signf(
			motion_binding.axis_value
		)
		var threshold := (
			R2_TRIGGER_THRESHOLD
			if motion_binding.axis == JOY_AXIS_TRIGGER_LEFT
			or motion_binding.axis == JOY_AXIS_TRIGGER_RIGHT
			else MOVE_DEADZONE
		)
		return axis_value if axis_value >= threshold else 0.0
	return 0.0


func _build_animations() -> void:
	var sprite_frames := SpriteFrames.new()
	sprite_frames.remove_animation(&"default")

	for animation_name in ANIMATIONS:
		var definition: Dictionary = _animation_definition(animation_name)
		var sheet_path := "res://%s/%s.png" % [_character_folder(), definition["sheet"]]
		var sheet := load(sheet_path) as Texture2D
		if sheet == null:
			push_error("Missing player animation sheet: %s" % sheet_path)
			continue

		sprite_frames.add_animation(StringName(animation_name))
		sprite_frames.set_animation_speed(StringName(animation_name), definition["speed"])
		sprite_frames.set_animation_loop(StringName(animation_name), definition["loop"])
		var frame_count: int = definition["frames"]
		var sheet_image := sheet.get_image()
		if sheet_image == null:
			push_error("Could not read player animation sheet: %s" % sheet_path)
			continue
		var frame_boundaries: Array[int]
		var fixed_frame_width: int = definition.get("frame_width", 0)
		if fixed_frame_width > 0:
			if sheet.get_width() % fixed_frame_width != 0:
				push_error("Player animation width is not divisible by its frame width: %s" % sheet_path)
				continue
			frame_count = int(float(sheet.get_width()) / float(fixed_frame_width))
			frame_boundaries.resize(frame_count + 1)
			for frame_index in range(frame_count + 1):
				frame_boundaries[frame_index] = frame_index * fixed_frame_width
		else:
			frame_boundaries = _get_frame_boundaries(sheet_image, frame_count, sheet_path)
		for frame_index in range(frame_count):
			var frame_left := frame_boundaries[frame_index]
			var frame_right := frame_boundaries[frame_index + 1]
			var frame_region := Rect2i(frame_left, 0, frame_right - frame_left, sheet.get_height())
			if definition.get("align_x", false):
				var used_bounds := sheet_image.get_region(frame_region).get_used_rect()
				if used_bounds.size.x <= 0 or used_bounds.size.y <= 0:
					push_error("Empty frame in knight animation: %s/%d" % [animation_name, frame_index])
					continue
				frame_region = Rect2i(
					frame_left + used_bounds.position.x,
					0,
					used_bounds.size.x,
					sheet.get_height()
				)

			var atlas_frame := AtlasTexture.new()
			atlas_frame.atlas = sheet
			atlas_frame.region = Rect2(frame_region)
			atlas_frame.filter_clip = true
			sprite_frames.add_frame(StringName(animation_name), atlas_frame)

	sprite.sprite_frames = sprite_frames


func _animation_definition(animation_name: StringName) -> Dictionary:
	if character_variant == 2:
		return LIGHTNING_MAGE_ANIMATIONS[animation_name]
	return ANIMATIONS[animation_name]


func _character_folder() -> String:
	if character_variant == 2:
		return "Wizard/Lightning Mage"
	return "The knight/Knight_%d" % [character_variant + 1]


func _get_frame_boundaries(image: Image, frame_count: int, sheet_path: String) -> Array[int]:
	var boundaries: Array[int] = [0]
	var search_radius := ceili(image.get_width() / float(frame_count) * 0.3)
	for boundary_index in range(1, frame_count):
		var nominal := roundi(boundary_index * image.get_width() / float(frame_count))
		var selected := nominal
		var found_transparent_column := false
		for distance in range(search_radius + 1):
			for candidate in [nominal - distance, nominal + distance]:
				if candidate <= 0 or candidate >= image.get_width():
					continue
				if _is_transparent_column(image, candidate):
					selected = candidate
					found_transparent_column = true
					break
			if found_transparent_column:
				break
		if not found_transparent_column:
			push_error(
				"No transparent frame separator near column %d in %s." % [nominal, sheet_path]
			)
		boundaries.append(selected)
	boundaries.append(image.get_width())
	return boundaries


func _is_transparent_column(image: Image, x: int) -> bool:
	for y in range(image.get_height()):
		if image.get_pixel(x, y).a > 0.0:
			return false
	return true


func _configure_inputs() -> void:
	var keyboard_layouts := [
		{
			"move_left": [KEY_A], "move_right": [KEY_D], "move_up": [KEY_W], "move_down": [KEY_S],
			"jump": [KEY_SPACE], "run": [KEY_SHIFT], "attack_1": [KEY_Z], "attack_2": [KEY_X],
			"attack_3": [KEY_C], "defend": [KEY_Q], "protect": [KEY_E], "interact": [KEY_F],
			"hurt_test": [KEY_H],
			"death_test": [KEY_T],
		},
		{
			"move_left": [KEY_LEFT], "move_right": [KEY_RIGHT], "move_up": [KEY_UP], "move_down": [KEY_DOWN],
			"jump": [KEY_KP_0], "run": [KEY_KP_5], "attack_1": [KEY_KP_1], "attack_2": [KEY_KP_2],
			"attack_3": [KEY_KP_3], "defend": [KEY_KP_7], "protect": [KEY_KP_9], "interact": [KEY_KP_ENTER],
			"hurt_test": [KEY_KP_MULTIPLY], "death_test": [KEY_KP_SUBTRACT],
		},
		{
			"move_left": [KEY_J], "move_right": [KEY_L], "move_up": [KEY_I], "move_down": [KEY_K],
			"jump": [KEY_B], "run": [KEY_N], "attack_1": [KEY_U], "attack_2": [KEY_O],
			"attack_3": [KEY_P], "defend": [KEY_SEMICOLON], "protect": [KEY_APOSTROPHE], "interact": [KEY_H],
			"hurt_test": [KEY_Y], "death_test": [KEY_M],
		},
	]
	var layout: Dictionary = keyboard_layouts[player_slot]
	var actions: Array[String] = [
		"move_left", "move_right", "move_up", "move_down", "jump", "run",
		"attack_1", "attack_2", "attack_3", "defend", "protect", "interact",
		"hurt_test", "death_test",
	]
	for action_name in CONTROLLER_ACTIONS:
		SettingsManager.configure_controller_binding(
			StringName(action_name), _default_controller_binding(action_name)
		)
	for action_name in actions:
		var action := _action(action_name)
		var keycodes: Array = layout.get(action_name, [])
		if keycodes.is_empty():
			continue
		var key_event := InputEventKey.new()
		key_event.keycode = keycodes[0]
		SettingsManager.configure_action(action, key_event, MOVE_DEADZONE)


func _default_controller_binding(action_name: String) -> InputEvent:
	match action_name:
		"move_left":
			return _joypad_motion_binding(JOY_AXIS_LEFT_X, -1.0)
		"move_right":
			return _joypad_motion_binding(JOY_AXIS_LEFT_X, 1.0)
		"move_up":
			return _joypad_motion_binding(JOY_AXIS_LEFT_Y, -1.0)
		"move_down":
			return _joypad_motion_binding(JOY_AXIS_LEFT_Y, 1.0)
		"jump":
			return _joypad_button_binding(JOY_BUTTON_A)
		"run":
			return _joypad_motion_binding(JOY_AXIS_TRIGGER_RIGHT, 1.0)
		"attack_1":
			return _joypad_button_binding(JOY_BUTTON_X)
		"attack_2":
			return _joypad_button_binding(JOY_BUTTON_Y)
		"attack_3":
			return _joypad_button_binding(JOY_BUTTON_B)
		"defend":
			return _joypad_button_binding(JOY_BUTTON_LEFT_SHOULDER)
		"protect":
			return _joypad_button_binding(JOY_BUTTON_RIGHT_SHOULDER)
		"interact":
			return _joypad_button_binding(JOY_BUTTON_START)
	push_error("No default controller binding for action: %s" % action_name)
	return InputEventJoypadButton.new()


func _joypad_motion_binding(axis: int, axis_value: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis as JoyAxis
	event.axis_value = axis_value
	return event


func _joypad_button_binding(button_index: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button_index as JoyButton
	return event
