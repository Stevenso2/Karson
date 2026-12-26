
extends RigidBody3D

@export var speed: float = 200.0

# Health settings.
@export var max_health: float = 100.0
var health: float = 100.0

var is_dead: bool = false

@onready var stun = $Timer

var RESPAWN_POS: Vector3
var RESPAWN_ROT: Vector3

var player: Node3D

# Knockback settings.
@export var knockback_force: float = 24.0
@export var knockback_upward: float = 4.0

# Vision settings.
@export var vision_range: float = 25.0
@export var vision_angle: float = 180.0

var can_see_player_flag: bool = false

# Health bar settings.
@export var health_bar_height: float = 1.0
@export var health_bar_width: float = 1.4
@export var health_bar_thickness: float = 0.14

# Distance between the background and the colored fill.
@export var health_bar_depth_offset: float = 0.01

var health_bar: Node3D
var health_bar_fill: MeshInstance3D
var health_bar_background: MeshInstance3D
var health_bar_camera: Camera3D


func _ready():
	RESPAWN_POS = position
	RESPAWN_ROT = rotation

	health = max_health

	# Prevent the enemy from falling over while alive.
	axis_lock_angular_x = true
	axis_lock_angular_z = true

	# Find the player.
	var players = get_tree().get_nodes_in_group("Player")

	if players.size() > 0:
		player = players[0]
		health_bar_camera = player.get_node_or_null("Camera3D") as Camera3D
	else:
		print("No player found in the group")

	create_health_bar()
	update_health_bar()


func _process(_delta):
	if health_bar == null:
		return

	if health_bar_camera == null or not is_instance_valid(health_bar_camera):
		return

	# Make the entire health bar face the camera together.
	var bar_position = health_bar.global_position

	health_bar.global_transform = Transform3D(
		health_bar_camera.global_transform.basis,
		bar_position
	)


func _physics_process(delta):
	if global.pause or is_dead:
		return

	if player == null or not is_instance_valid(player):
		stop_movement()
		return

	# While stunned, don't overwrite knockback velocity.
	if stun.time_left > 0:
		return

	# Check player visibility.
	can_see_player_flag = is_player_visible()

	if not can_see_player_flag:
		stop_movement()
		return

	# Calculate direction towards player.
	var direction = player.global_position - global_position
	direction.y = 0

	if direction.length_squared() < 0.001:
		stop_movement()
		return

	direction = direction.normalized()

	# Rotate towards player.
	var target_pos = player.global_position
	target_pos.y = global_position.y

	look_at(target_pos, Vector3.UP)

	# Calculate distance.
	var dist = global_position.distance_to(player.global_position)

	if dist > 2.0:
		linear_velocity.x = direction.x * speed * delta
		linear_velocity.z = direction.z * speed * delta
	else:
		stop_movement()


# Create the floating health bar.
func create_health_bar():
	health_bar = Node3D.new()
	health_bar.name = "HealthBar"
	add_child(health_bar)

	health_bar.position = Vector3(0, health_bar_height, 0)

	# Background.
	health_bar_background = MeshInstance3D.new()

	var background_mesh = QuadMesh.new()
	background_mesh.size = Vector2(
		health_bar_width,
		health_bar_thickness
	)

	var background_material = StandardMaterial3D.new()
	background_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	background_material.albedo_color = Color(0.08, 0.08, 0.08, 1.0)
	background_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	background_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

	health_bar_background.mesh = background_mesh
	health_bar_background.material_override = background_material

	health_bar.add_child(health_bar_background)

	# Colored health fill.
	health_bar_fill = MeshInstance3D.new()

	var fill_mesh = QuadMesh.new()
	fill_mesh.size = Vector2(
		health_bar_width,
		health_bar_thickness
	)

	var fill_material = StandardMaterial3D.new()
	fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_material.albedo_color = Color.GREEN
	fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY

	health_bar_fill.mesh = fill_mesh
	health_bar_fill.material_override = fill_material

	health_bar.add_child(health_bar_fill)

	# Keep the background behind the colored fill.
	health_bar_background.position = Vector3.ZERO
	health_bar_fill.position = Vector3(
		0.0,
		0.0,
		health_bar_depth_offset
	)


# Update the health bar.
func update_health_bar():
	if health_bar_fill == null:
		return

	var health_percentage = 0.0

	if max_health > 0.0:
		health_percentage = clampf(health / max_health, 0.0, 1.0)

	var remaining_width = health_bar_width * health_percentage

	var fill_mesh = health_bar_fill.mesh as QuadMesh

	# Change width while keeping the full height.
	fill_mesh.size = Vector2(
		max(remaining_width, 0.001),
		health_bar_thickness
	)

	# Anchor the fill to the right side.
	# Health decreases from right to left.
	health_bar_fill.position = Vector3(
		health_bar_width / 2.0 - remaining_width / 2.0,
		0.0,
		health_bar_depth_offset
	)

	var fill_material = health_bar_fill.material_override as StandardMaterial3D

	if health_percentage > 0.6:
		fill_material.albedo_color = Color.GREEN
	elif health_percentage > 0.3:
		fill_material.albedo_color = Color.YELLOW
	else:
		fill_material.albedo_color = Color.RED

	health_bar_fill.visible = health_percentage > 0.0


# Stop without triggering stun.
func stop_movement():
	linear_velocity.x = 0.0
	linear_velocity.z = 0.0

	angular_velocity.x = 0.0
	angular_velocity.z = 0.0


# Apply damage and knockback.
func take_damage(amount: float):
	if is_dead:
		return

	health -= amount
	health = max(health, 0.0)

	print("Enemy HP: ", health, "/", max_health)

	update_health_bar()

	# Calculate knockback direction away from the player.
	if player != null and is_instance_valid(player):
		var knockback_direction = global_position - player.global_position
		knockback_direction.y = 0

		if knockback_direction.length_squared() > 0.001:
			knockback_direction = knockback_direction.normalized()

			# Push the enemy away and slightly upwards.
			apply_central_impulse(
				knockback_direction * knockback_force
				+ Vector3.UP * knockback_upward
			)

	# Final hit: make the enemy fall over.
	if health <= 0:
		die()
		return

	# Stun the enemy after a non-lethal hit.
	stun.start()


# Handle enemy death.
func die():
	if is_dead:
		return

	is_dead = true

	print("Enemy ded")

	# Stop AI permanently.
	set_physics_process(false)

	# Stop any movement logic.
	can_see_player_flag = false

	# Unlock rotation so the enemy can fall over.
	axis_lock_angular_x = false
	axis_lock_angular_y = false
	axis_lock_angular_z = false

	# Let physics take over.
	freeze = false
	sleeping = false

	# Keep the enemy in the world for 2 seconds.
	await get_tree().create_timer(2.0).timeout

	queue_free()


# Check if player is visible.
func is_player_visible() -> bool:
	if player == null:
		return false

	var to_player = player.global_position - global_position
	to_player.y = 0

	var dist = to_player.length()

	if dist > vision_range:
		return false

	if dist < 0.001:
		return true

	# Standard Godot forward direction.
	var facing = -global_transform.basis.z
	facing.y = 0
	facing = facing.normalized()

	var dot = facing.dot(to_player.normalized())
	var angle = rad_to_deg(acos(clampf(dot, -1.0, 1.0)))

	if angle > vision_angle / 2.0:
		return false

	# Raycast from chest height.
	var origin = global_position + Vector3.UP * 1.0
	var end = player.global_position + Vector3.UP * 0.9

	var query = PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]

	var hit = get_world_3d().direct_space_state.intersect_ray(query)

	if hit.is_empty():
		return false

	var collider = hit.collider

	if collider == player:
		return true

	if collider is Node and player.is_ancestor_of(collider):
		return true

	return false


# Respawn.
func Respawn():
	if is_dead:
		return

	position = RESPAWN_POS
	rotation = RESPAWN_ROT

	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
