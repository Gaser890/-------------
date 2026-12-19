extends CharacterBody2D

const GRAVITY := 1200.0
const MOVE_SPEED := 220.0
const RUN_SPEED := 360.0
const JUMP_VELOCITY := -470.0
const MAX_JUMPS := 2
const ATTACK_REACH := 48.0
const MOVE_DEADZONE := 0.55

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

@export_range(0, 2, 1) var player_slot := 0
@export_range(0, 2, 1) var character_variant := 0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var attack_hitbox: Area2D = $AttackHitbox
@onready var attack_shape: CollisionShape2D = $AttackHitbox/CollisionShape2D

var facing := 1.0
var health := 100
var _jumps_used := 0
var _action_locked := false
var _is_dead := false
var _attack_time_left := 0.0
var _joypad_device := -1
var _joypad_center := 0.0


func _ready() -> void:
	add_to_group("players")
	_configure_inputs()
	_build_animations()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_select_joypad()
	sprite.animation_finished.connect(_on_animation_finished)
	attack_hitbox.body_entered.connect(_on_attack_hitbox_body_entered)
	attack_hitbox.set_deferred("monitoring", true)
	_play_animation(&"idle")


func _physics_process(delta: float) -> void:
	if is_on_floor():
		_jumps_used = 0
	else:
		velocity.y += GRAVITY * delta
	if is_on_floor() and velocity.y > 0.0:
		velocity.y = 0.0

	if _attack_time_left > 0.0:
		_attack_time_left -= delta
		if _attack_time_left <= 0.0:
			_set_attack_enabled(false)

	if Input.is_action_just_pressed(_action("revive")) and _is_dead:
		revive()
		return

	if _is_dead:
		move_and_slide()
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
		if Input.is_action_just_pressed(_action("death_test")):
			die()
		elif Input.is_action_just_pressed(_action("hurt_test")):
			_play_locked_animation(&"hurt")
		elif Input.is_action_just_pressed(_action("attack_1")):
			_start_attack(&"attack_1")
		elif Input.is_action_just_pressed(_action("attack_2")):
			_start_attack(&"attack_2")
		elif Input.is_action_just_pressed(_action("attack_3")):
			_start_attack(&"attack_3")

	if _action_locked:
		velocity.x = move_toward(velocity.x, 0.0, RUN_SPEED * 8.0 * delta)
		move_and_slide()
		return

	var wants_run := Input.is_action_pressed(_action("run"))
	var speed := RUN_SPEED if wants_run else MOVE_SPEED
	velocity.x = move_direction * speed

	if Input.is_action_just_pressed(_action("jump")) and (
		is_on_floor() or _jumps_used == 1
	) and _jumps_used < MAX_JUMPS:
		_jumps_used += 1
		velocity.y = JUMP_VELOCITY
		_play_animation(&"jump", true)
	elif Input.is_action_pressed(_action("defend")):
		velocity.x = 0.0
		_play_animation(&"defend")
	elif Input.is_action_pressed(_action("protect")):
		velocity.x = 0.0
		_play_animation(&"protect")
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


func take_damage(amount: int) -> void:
	if _is_dead or amount <= 0:
		return
	health = maxi(health - amount, 0)
	if health == 0:
		die()
	else:
		_play_locked_animation(&"hurt")


func die() -> void:
	if _is_dead:
		return
	_is_dead = true
	_action_locked = true
	_set_attack_enabled(false)
	velocity = Vector2.ZERO
	_play_animation(&"dead")


func revive() -> void:
	_is_dead = false
	_action_locked = false
	health = 100
	velocity = Vector2.ZERO
	_play_animation(&"idle")


func _start_attack(animation_name: StringName) -> void:
	var move_direction := Input.get_axis(_action("move_left"), _action("move_right"))
	var wants_run := Input.is_action_pressed(_action("run"))
	var chosen_animation := &"run_attack" if animation_name == &"attack_1" and wants_run and move_direction != 0.0 else animation_name
	_action_locked = true
	_attack_time_left = 0.22
	attack_hitbox.position.x = ATTACK_REACH * facing
	_set_attack_enabled(true)
	_play_animation(chosen_animation)


func _play_locked_animation(animation_name: StringName) -> void:
	_action_locked = true
	_set_attack_enabled(false)
	_play_animation(animation_name)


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
		_set_attack_enabled(false)


func _on_attack_hitbox_body_entered(body: Node2D) -> void:
	if body == self or body.is_in_group("players"):
		return
	if body.has_method("take_damage"):
		body.take_damage(10)


func _set_attack_enabled(enabled: bool) -> void:
	attack_shape.set_deferred("disabled", not enabled)


func _action(action_name: String) -> StringName:
	return StringName("p%d_%s" % [player_slot + 1, action_name])


func _get_joystick_direction() -> float:
	var connected_joypads := Input.get_connected_joypads()
	if connected_joypads.is_empty():
		_joypad_device = -1
		return 0.0
	if not connected_joypads.has(_joypad_device):
		_select_joypad()
	var axis_value := Input.get_joy_axis(_joypad_device, JOY_AXIS_LEFT_X) - _joypad_center
	return axis_value if absf(axis_value) >= MOVE_DEADZONE else 0.0


func _select_joypad() -> void:
	var connected_joypads := Input.get_connected_joypads()
	if connected_joypads.is_empty():
		_joypad_device = -1
		_joypad_center = 0.0
		return
	_joypad_device = connected_joypads[0]
	_joypad_center = Input.get_joy_axis(_joypad_device, JOY_AXIS_LEFT_X)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_select_joypad()


func _build_animations() -> void:
	var sprite_frames := SpriteFrames.new()
	sprite_frames.remove_animation(&"default")

	for animation_name in ANIMATIONS:
		var definition: Dictionary = ANIMATIONS[animation_name]
		var sheet_path := "res://The knight/Knight_%d/%s.png" % [character_variant + 1, definition["sheet"]]
		var sheet := load(sheet_path) as Texture2D
		if sheet == null:
			push_error("Missing knight animation sheet: %s" % sheet_path)
			continue

		sprite_frames.add_animation(StringName(animation_name))
		sprite_frames.set_animation_speed(StringName(animation_name), definition["speed"])
		sprite_frames.set_animation_loop(StringName(animation_name), definition["loop"])
		var frame_count: int = definition["frames"]
		var sheet_image := sheet.get_image()
		if sheet_image == null:
			push_error("Could not read knight animation sheet: %s" % sheet_path)
			continue
		var frame_boundaries := _get_frame_boundaries(sheet_image, frame_count, sheet_path)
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
			"attack_3": [KEY_C], "defend": [KEY_Q], "protect": [KEY_E], "hurt_test": [KEY_H],
			"death_test": [KEY_T], "revive": [KEY_R],
		},
		{
			"move_left": [KEY_LEFT], "move_right": [KEY_RIGHT], "move_up": [KEY_UP], "move_down": [KEY_DOWN],
			"jump": [KEY_KP_0], "run": [KEY_KP_5], "attack_1": [KEY_KP_1], "attack_2": [KEY_KP_2],
			"attack_3": [KEY_KP_3], "defend": [KEY_KP_7], "protect": [KEY_KP_9],
			"hurt_test": [KEY_KP_MULTIPLY], "death_test": [KEY_KP_SUBTRACT], "revive": [KEY_KP_PERIOD],
		},
		{
			"move_left": [KEY_J], "move_right": [KEY_L], "move_up": [KEY_I], "move_down": [KEY_K],
			"jump": [KEY_B], "run": [KEY_N], "attack_1": [KEY_U], "attack_2": [KEY_O],
			"attack_3": [KEY_P], "defend": [KEY_SEMICOLON], "protect": [KEY_APOSTROPHE],
			"hurt_test": [KEY_Y], "death_test": [KEY_M], "revive": [KEY_COMMA],
		},
	]
	var layout: Dictionary = keyboard_layouts[player_slot]
	var actions: Array[String] = [
		"move_left", "move_right", "move_up", "move_down", "jump", "run",
		"attack_1", "attack_2", "attack_3", "defend", "protect",
		"hurt_test", "death_test", "revive",
	]
	for action_name in actions:
		var action := _action(action_name)
		if not InputMap.has_action(action):
			InputMap.add_action(action, MOVE_DEADZONE)
		else:
			InputMap.action_set_deadzone(action, MOVE_DEADZONE)
		for keycode in layout.get(action_name, []):
			var key_event := InputEventKey.new()
			key_event.keycode = keycode
			_add_event_once(action, key_event)

	_add_joypad_button(_action("move_left"), JOY_BUTTON_DPAD_LEFT)
	_add_joypad_button(_action("move_right"), JOY_BUTTON_DPAD_RIGHT)
	_add_joypad_button(_action("move_up"), JOY_BUTTON_DPAD_UP)
	_add_joypad_button(_action("move_down"), JOY_BUTTON_DPAD_DOWN)
	_add_joypad_button(_action("jump"), JOY_BUTTON_A)
	_add_joypad_button(_action("run"), JOY_BUTTON_LEFT_STICK)
	_add_joypad_button(_action("attack_1"), JOY_BUTTON_X)
	_add_joypad_button(_action("attack_2"), JOY_BUTTON_Y)
	_add_joypad_button(_action("attack_3"), JOY_BUTTON_B)
	_add_joypad_button(_action("defend"), JOY_BUTTON_LEFT_SHOULDER)
	_add_joypad_button(_action("protect"), JOY_BUTTON_RIGHT_SHOULDER)


func _add_joypad_button(action: StringName, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	_add_event_once(action, event)


func _add_event_once(action: StringName, event: InputEvent) -> void:
	if not InputMap.action_has_event(action, event):
		InputMap.action_add_event(action, event)
