
extends Control

@onready var selector: Sprite2D = $Selector
@onready var menu: Sprite2D = $Menu
@onready var quit: Button = $Menu/Quit
@onready var mute_music: CheckButton = $Menu/MuteMusic
@onready var music_player: AudioStreamPlayer = $AudioStreamPlayer
@onready var speed_overlay: ColorRect = $SpeedOverlay

@onready var shot_gun: RichTextLabel = $ShotGun
@onready var grappling_gun: RichTextLabel = $GrapplingGun

# Speed effect settings
const SPEED_EFFECT_START := 22.0
const SPEED_EFFECT_FULL := 55.0

const MAX_STREAKS := 25
const STREAK_SPAWN_RATE := 25.0

var speed_effect := 0.0
var streaks: Array[Dictionary] = []
var streak_spawn_timer := 0.0

# Inventory settings
var offset = 817.5
var jump_by = 101


func _ready() -> void:
	# Make the speed overlay cover the entire HUD.
	speed_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed_overlay.offset_left = 0.0
	speed_overlay.offset_top = 0.0
	speed_overlay.offset_right = 0.0
	speed_overlay.offset_bottom = 0.0

	# Keep the overlay behind the other HUD elements.
	speed_overlay.show_behind_parent = true

	# Set the mute button to the current music setting.
	mute_music.button_pressed = !global.music_enabled
	mute_music.toggled.connect(_on_mute_music_toggled)

	# Apply the current music setting.
	update_music()


func _process(delta: float) -> void:

	# Inventory selection
	if Input.is_action_just_pressed("1"):
		global.current_Block = 0 as global.INV

	if Input.is_action_just_pressed("2"):
		global.current_Block = 1 as global.INV

	if Input.is_action_just_pressed("3"):
		global.current_Block = 2 as global.INV

	# Scroll through inventory slots.
	if Input.is_action_just_pressed("SD"):
		global.current_Block = (global.current_Block as int + 1) as global.INV

		if global.current_Block > 2:
			global.current_Block = 0 as global.INV

	if Input.is_action_just_pressed("SU"):
		global.current_Block = (global.current_Block as int - 1) as global.INV

		if global.current_Block < 0:
			global.current_Block = 2 as global.INV

	# Pause menu
	if global.pause:
		menu.show()

		if quit.button_pressed || Input.is_action_just_pressed("Enter"):
			global.ingame = false
			global.Server.set("Name", "")
			global.PlayerCount = 1
			global.Players = []
			global.isMP = false
			multiplayer.multiplayer_peer = null
			global.is_server = false

			get_tree().change_scene_to_file("res://main_menu.tscn")
	else:
		menu.hide()

	# Update the inventory selector position.
	selector.position.y = offset + global.current_Block * jump_by

	# Update speed effects.
	update_speed_effect(delta)
	update_streaks(delta)


func update_speed_effect(delta: float) -> void:
	# Get the player's horizontal movement speed.
	var player = get_parent()
	var horizontal_speed := 0.0

	if player is CharacterBody3D:
		horizontal_speed = Vector2(
			player.velocity.x,
			player.velocity.z
		).length()

	# Calculate the effect intensity based on player speed.
	var target_effect := clampf(
		(horizontal_speed - SPEED_EFFECT_START) /
		(SPEED_EFFECT_FULL - SPEED_EFFECT_START),
		0.0,
		1.0
	)

	# Smoothly fade the effect in and out.
	speed_effect = move_toward(
		speed_effect,
		target_effect,
		delta * 2.8
	)

	# Send the intensity to the screen shader.
	if speed_overlay.material is ShaderMaterial:
		speed_overlay.material.set_shader_parameter(
			"intensity",
			speed_effect
		)


func spawn_streak() -> void:
	# Spawn a streak around the center of the screen.
	var center := Vector2(0.5, 0.5)
	var angle := randf_range(0.0, TAU)

	var direction := Vector2(
		cos(angle),
		sin(angle)
	)

	var distance := randf_range(0.12, 0.38)
	var position := center + direction * distance

	# Give the streak a random speed, length and lifetime.
	var streak := {
		"pos": position,
		"dir": direction,
		"speed": randf_range(0.7, 1.5),
		"length": randf_range(20.0, 85.0),
		"life": 1.0
	}

	streaks.append(streak)


func update_streaks(delta: float) -> void:
	# Remove streaks when the player slows down.
	if speed_effect < 0.05:
		streaks.clear()
		streak_spawn_timer = 0.0
		queue_redraw()
		return

	# Spawn new streaks depending on the player's speed.
	streak_spawn_timer += delta * STREAK_SPAWN_RATE * speed_effect

	while streak_spawn_timer >= 1.0:
		streak_spawn_timer -= 1.0

		if streaks.size() < MAX_STREAKS:
			spawn_streak()

	# Move existing streaks across the screen.
	for i in range(streaks.size() - 1, -1, -1):
		var streak = streaks[i]
		var direction: Vector2 = streak["dir"]

		# Increase streak movement speed when moving faster.
		var movement_speed: float = streak["speed"] * (
			0.5 + speed_effect * 2.5
		)

		streak["pos"] += direction * movement_speed * delta

		# Reduce the streak's lifetime.
		streak["life"] -= delta * 1.5

		var pos: Vector2 = streak["pos"]

		# Remove streaks when they leave the screen or expire.
		if (
			streak["life"] <= 0.0
			or pos.x < -0.15
			or pos.x > 1.15
			or pos.y < -0.15
			or pos.y > 1.15
		):
			streaks.remove_at(i)
		else:
			streaks[i] = streak

	# Redraw the speed lines.
	queue_redraw()


func _draw() -> void:
	# Only draw streaks when the speed effect is active.
	if speed_effect < 0.05:
		return

	var screen_size := get_viewport_rect().size

	# Draw every active speed streak.
	for streak in streaks:
		var pos: Vector2 = streak["pos"] * screen_size
		var direction: Vector2 = streak["dir"]

		# Make streaks longer at higher speeds.
		var length: float = streak["length"] * (
			0.5 + speed_effect
		)

		# Fade streaks as their lifetime decreases.
		# Calculate distance from the screen centre.
		var distance_from_center := pos.distance_to(screen_size * 0.5) / screen_size.length()
		
		# Set different opacity levels for middle and outer streaks.
		var middle_alpha := 0.15
		var outer_alpha := 0.25
		
		# Blend between the two opacity levels.
		var opacity := lerpf(middle_alpha, outer_alpha, clampf(distance_from_center * 3.0, 0.0, 1.0))

		var alpha: float = speed_effect * float(streak["life"]) * opacity

		var line_color := Color(
			0.75,
			0.88,
			1.0,
			alpha
		)

		# Calculate the start and end positions.
		var start := pos
		var finish := pos - direction * length

		# Draw the main streak.
		draw_line(
			start,
			finish,
			line_color,
			1.5 + speed_effect * 2.0,
			true
		)

		# Draw a smaller, brighter line inside the streak.
		draw_line(
			start,
			finish,
			Color(1.0, 1.0, 1.0, alpha * 0.35),
			0.8,
			true
		)


# Handle the music mute button.
func _on_mute_music_toggled(button_pressed: bool) -> void:
	global.music_enabled = !button_pressed
	update_music()


# Update music playback based on the mute setting.
func update_music() -> void:
	music_player.stream_paused = !global.music_enabled


# Restart the music when the audio player finishes.
func _on_audio_stream_player_finished() -> void:
	if global.music_enabled:
		music_player.play()
