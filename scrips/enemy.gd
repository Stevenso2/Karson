
extends RigidBody3D

@export var speed: float = 200.0

@onready var stun = $Timer

var RESPAWN_POS: Vector3
var RESPAWN_ROT: Vector3

var player: Node3D

# Vision settings.
@export var vision_range: float = 25.0
@export var vision_angle: float = 180.0

var can_see_player_flag: bool = false


func _ready():
	RESPAWN_POS = position
	RESPAWN_ROT = rotation

	# Prevent the enemy from falling over.
	axis_lock_angular_x = true
	axis_lock_angular_z = true

	# Find the player.
	var players = get_tree().get_nodes_in_group("Player")

	if players.size() > 0:
		player = players[0]
	else:
		print("No player found in the group")


func _physics_process(delta):
	if global.pause:
		return

	if player == null or not is_instance_valid(player):
		stop_movement()
		return

	# Stun timer runs independently of visibility.
	if stun.time_left > 0:
		stop_movement()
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


# Stop without triggering ragdoll or stun.
func stop_movement():
	linear_velocity.x = 0.0
	linear_velocity.z = 0.0

	angular_velocity.x = 0.0
	angular_velocity.z = 0.0


# Check if player is visible.
func is_player_visible() -> bool:
	if player == null:
		return false

	var to_player = player.global_position - global_position
	to_player.y = 0

	var dist = to_player.length()

	# Check vision range.
	if dist > vision_range:
		return false

	if dist < 0.001:
		return true

	# Godot's standard forward direction is -Z.
	var facing = -global_transform.basis.z
	facing.y = 0
	facing = facing.normalized()

	# Calculate field of view.
	var dot = facing.dot(to_player.normalized())
	var angle = rad_to_deg(acos(clampf(dot, -1.0, 1.0)))

	if angle > vision_angle / 2.0:
		return false

	# Raycast from enemy chest height to player chest height.
	var origin = global_position + Vector3.UP * 1.0
	var end = player.global_position + Vector3.UP * 0.9

	var query = PhysicsRayQueryParameters3D.create(origin, end)
	query.exclude = [get_rid()]

	var hit = get_world_3d().direct_space_state.intersect_ray(query)

	if hit.is_empty():
		return false

	# Accept the player or one of its collision children.
	var collider = hit.collider

	if collider == player:
		return true

	if collider is Node and player.is_ancestor_of(collider):
		return true

	return false


# Respawn.
func Respawn():
	position = RESPAWN_POS
	rotation = RESPAWN_ROT

	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
