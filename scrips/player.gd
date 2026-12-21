extends CharacterBody3D

@onready var camera_3d: Camera3D = $Camera3D
@onready var hud: Control = $Hud

@onready var obj = $"Camera3D/pOBJ Pickup"

@onready var shotgun_view: RigidBody3D = $Camera3D/Shotgun_View
@onready var sg_anim_player: AnimationPlayer = $Camera3D/SGAnimPlayer


@onready var grapple_view: RigidBody3D = $Camera3D/Grapple_View
@onready var gg_anim_player: AnimationPlayer = $Camera3D/GGAnimPlayer
@onready var grapple_rope: MeshInstance3D = $"Camera3D/Grapple Rope"
@onready var grapple_muzzle: Marker3D = $"Camera3D/Grapple_View/Grapple Muzzle"

@onready var grapple_ray: RayCast3D = $Camera3D/GrappleRay
@onready var shotgun_ray: RayCast3D = $Camera3D/ShotgunRay

@onready var ReadyTimer = $Camera3D/ReadySateTimer
@onready var slomo_timer: Timer = $"Slomo Timer"
@onready var wall_jump_timer: Timer = $"WallJump Timer"

var held_object: RigidBody3D = null

# To make sliding work better
@onready var collision_shape: CollisionShape3D = $CollisionShape3D
@onready var sliding_collision: CollisionShape3D = $Sliding_Collision
@onready var body_anim_player: AnimationPlayer = $Karlson/BodyAnimationPlayer

@export var accelaration = 10
@export var decelaration = 0.02

# Grappling gun position while shooting.
@export var grapple_shoot_position: Vector3 = Vector3(0.25, -0.2, -0.6)

var grapple_original_transform: Transform3D
var is_grappling: bool = false

const SGJUMP = 950.0
const SPEED = 500.0
const JUMP_VELOCITY = 300.0
const SLIDE_SPEED = 750.0
const SLIDE_HEIGHT = 0.5
const NORMAL_HEIGHT = 1.66
const SWING_SPEED = 600.0

var RESPAWN_POS: Vector3
var RESPAWN_ROT: Vector3

var accel = accelaration
var HasSG = false
var HasGG = false
var GGcontact: Vector3
var GGSeenObj: Node3D
var AllowInteractions = true

var sensitivity = 0.35 # 0.55 for school mouse, 0,35 for my own mouse -Pizzi
const CONTsensitivity = 1.35

var rot_x = 0
var rot_y = 0

var devPos: Vector3
var devspeed = 0.1

var grav = Vector3(0,-1,0)

var move_speed = SPEED
#var direction:int = 0
var is_sliding: bool = false
var is_crouching: bool = false


func _ready():
	global.transition = $Karlson/BodyAnimationPlayer # used for making the sliding now work properly
	global.Player = self
	sensitivity = global.sensitivity
	RESPAWN_POS = position
	RESPAWN_ROT = rotation

	# Save the original grappling gun transform.
	grapple_original_transform = grapple_view.transform

	# Hide the mouse cursor and keep it centered.
	set_process_input(true)
	ReadyTimer.timeout.connect(SGChill)
	ReadyTimer.timeout.connect(GGChill)
	slomo_timer.timeout.connect(slomoReset)
	sg_anim_player.play("SG Chill")
	gg_anim_player.play("GG Chill")


func _input(event):
	# Check if the event is a mouse motion event.
	if not global.pause:
		if event is InputEventMouseMotion:
			# Adjust the rotation based on the mouse movement.
			rot_x -= event.relative.y * sensitivity
			rot_y -= event.relative.x * sensitivity

			# Clamp the x rotation to prevent flipping.
			rot_x = clamp(rot_x, -90, 90)

			# Apply the rotation to the camera.
			if global.DEV:
				camera_3d.rotation_degrees.x = rot_x
				camera_3d.rotation_degrees.y = rot_y
			else:
				camera_3d.rotation_degrees.x = rot_x
				rotation_degrees.y = rot_y


func _process(_delta):
	if global.isMP and not multiplayer.is_server():
		var posmsg = str(position.x) + "-" + str(position.y) + "-" + str(position.z)
		var rotmsg = str(rotation.x) + "-" + str(rotation.y) + "-" + str(rotation.z)
		var MSG = "Transf:" + name + ":" + posmsg + ":" + rotmsg
		#print("cleient sent: " + MSG)
		multiplayer.multiplayer_peer.put_packet(MSG.to_ascii_buffer())

	grav = get_gravity()

	if is_sliding:
		move_speed = SLIDE_SPEED

	if HasSG:
		hud.shot_gun.show()
	else:
		hud.shot_gun.hide()

	if HasGG:
		hud.grappling_gun.show()
	else:
		hud.grappling_gun.hide()

	if HasSG and global.current_Block == global.INV.ShotGun:
		shotgun_view.show()
	else:
		shotgun_view.hide()

	if HasGG and global.current_Block == global.INV.GraplingGun:
		grapple_view.show()
	else:
		grapple_view.hide()
		

	# If the escape key is pressed, release the mouse.
	if Input.is_action_just_pressed("Esc"):
		if global.pause:
			global.pause = false
		else:
			global.pause = true

	if Input.is_action_just_pressed("Slomo"):
		if not global.pause && slomo_timer.time_left == 0:
			if not global.slow:
				global.slow = true
				# take time / slomo ammount to get real time
				slomo_timer.start(5.0 / 4.0)

	if Input.is_action_just_pressed("intercat") and not global.DEV:
		#print("intercat test")
		var interact = shotgun_ray.get_collider()

		if interact and interact.is_class("Area3D"):
			if interact.get_parent().has_method("Intercat"):
				#print("intercat")
				interact.get_parent().Intercat()

		# Complete rework of how the group "Pickable" works and How picking up Billy works
		if interact and interact.is_class("RigidBody3D") and interact.is_in_group("Pickable"):
			held_object = interact
			held_object.freeze = false
			held_object.sleeping = false

			if held_object.has_method("set_being_held"):
				held_object.set_being_held(true)

	if held_object:
		var target = obj.global_position
		var direction = target - held_object.global_position
		held_object.linear_velocity = direction * 20.0 # how strong The PObj follows the Player while holding "e"

		# Drop cube and cause it not to freeze midair + Resume Billys movement
	if Input.is_action_just_released("intercat"):
		if held_object:
			# Tell the object that it is no longer being held
			if held_object.has_method("set_being_held"):
				held_object.set_being_held(false)

			held_object.linear_velocity = Vector3.ZERO
			held_object.angular_velocity = Vector3.ZERO
			held_object.sleeping = false

			held_object = null

		# Drop cube and cause it not to freeze midair
	if Input.is_action_just_released("intercat"):
		if held_object:
			held_object.linear_velocity = Vector3.ZERO
			held_object.angular_velocity = Vector3.ZERO
		held_object = null

	# Character slide test VERY WIP

	if Input.is_action_pressed("sliding test") and is_on_floor() and not is_sliding and not global.DEV:
		is_sliding = true
		camera_3d.position.y = SLIDE_HEIGHT # Lower camera position to simulate crouch < del if animation works

		# animation play
		body_anim_player.play("slide")

		# switch collisionshapes
		sliding_collision.disabled = false
		collision_shape.disabled = true

		if sg_anim_player.assigned_animation == "SG Ready":
			sg_anim_player.play("SG Chill")
			AllowInteractions = true

		if gg_anim_player.assigned_animation == "GG Ready" and not is_grappling:
			gg_anim_player.play("GG Chill")
			AllowInteractions = true

	# Stop sliding when the Ctrl key is released.
	elif not Input.is_action_pressed("sliding test") and is_sliding and is_on_floor():
		# reset collision shapes
		sliding_collision.disabled = true
		collision_shape.disabled = false
		is_sliding = false
		camera_3d.position.y = NORMAL_HEIGHT # Reset camera position < del if animation works

		# reset animation
		body_anim_player.play("Walk")


func _physics_process(delta: float) -> void:
	delta += 0.000001
	var AppliedDelta = ((delta * 4.0) if global.slow else delta)

	# Only Remove "global.DEV" when it is not needed anymore [finally this is fixed god]
	if not global.DEV:
		if not is_sliding and not global.DEV and not is_crouching:
			camera_3d.position = Vector3(0,1.69,-0.19)
			camera_3d.rotation.y = 0

		var StickLook := Input.get_vector("LU", "LD", "LL", "LR", 0.2).normalized()

		if StickLook:
			rot_x -= StickLook.x * CONTsensitivity
			rot_y -= StickLook.y * CONTsensitivity

			# Clamp the x rotation to prevent flipping.
			rot_x = clamp(rot_x, -90, 90)
			camera_3d.rotation_degrees.x = rot_x
			rotation_degrees.y = rot_y

		# Still Sliding test
		# Adjust camera height based on sliding state
		if is_sliding and not global.DEV:
			Vector3(0,SLIDE_HEIGHT,0)
		else:
			Vector3(0,NORMAL_HEIGHT,0)

		# Add the gravity.
		if not is_on_floor():
			velocity += grav * delta

		# Handle jump.
		if Input.is_action_just_pressed("U") and is_on_floor():
			velocity.y += JUMP_VELOCITY * AppliedDelta

		# Get the input direction and handle the movement/deceleration.
		var direction := Input.get_vector("L", "R", "F", "B", 0.2).normalized()

		# Slide test thing 3 xD
		# If the player is sliding, increase the speed.
		move_speed = SPEED

		if is_sliding:
			move_speed = SLIDE_SPEED

		if is_on_wall_only() and Input.is_action_pressed("U") and wall_jump_timer.time_left <= 0 and get_slide_collision(0).get_collider().is_in_group("WallJumpable"):
			#grav *= 1.25
			#print("help")
			var bounce_angle: Vector3 = get_slide_collision(0).get_normal()
			var DeltaAngle = abs(int(rad_to_deg(Vector2(bounce_angle.x, bounce_angle.z).angle_to(Vector2.UP)) - rad_to_deg(rotation.y)) % 180)

			if is_sliding and 110 > DeltaAngle and DeltaAngle > 70:
				#print("end help")
				velocity.y += (JUMP_VELOCITY / 30)
				velocity += bounce_angle * 15
				wall_jump_timer.start(0.5)
			else:
				#print("start help")
				velocity.y += JUMP_VELOCITY/30
				wall_jump_timer.start(0.65) # before: 1

		if direction:
			if is_on_floor():
				if velocity.length() < 9:
					var ground_vel = Vector2(direction.x, direction.y).rotated(-rotation.y) * move_speed * delta
					velocity = Vector3(ground_vel.x, velocity.y, ground_vel.y) / accel

					if accel > 1:
						accel -= 1
				else:
					var normVel = Vector2(velocity.x, velocity.z).normalized()
					var VelAngle = normVel.angle_to(Vector2.UP)
					var newVel = Vector2(velocity.x, velocity.z).rotated(VelAngle)
					var ground_vel = Vector2(direction.x, direction.y).rotated(-rotation.y + VelAngle) * move_speed * delta
					newVel.x = (newVel.x + ground_vel.x/10)
					newVel.y = (newVel.y + ground_vel.y/100)
					newVel = newVel.rotated(-VelAngle)
					velocity.z = move_toward(newVel.y, 0, decelaration*7)
					velocity.x = move_toward(newVel.x, 0, decelaration*7)
			else:
				var normVel = Vector2(velocity.x, velocity.z).normalized()
				var VelAngle = normVel.angle_to(Vector2.UP)
				var newVel = Vector2(velocity.x, velocity.z).rotated(VelAngle)
				var ground_vel = Vector2(direction.x, direction.y).rotated(-rotation.y + VelAngle) * move_speed * delta
				newVel.x = (newVel.x + ground_vel.x/10)
				newVel.y = (newVel.y + ground_vel.y/100)
				newVel = newVel.rotated(-VelAngle)
				velocity = Vector3(newVel.x, velocity.y, newVel.y)
		else:
			if is_on_floor():
				accel = accelaration
				velocity.z = move_toward(velocity.z, 0, decelaration*10)
				velocity.x = move_toward(velocity.x, 0, decelaration*10)
			else:
				accel = accelaration
				velocity.z = move_toward(velocity.z, 0, decelaration)
				velocity.x = move_toward(velocity.x, 0, decelaration)

		if Input.is_action_just_pressed("Shoot"):
			# Start with no active grapple.
			is_grappling = false
			GGcontact = Vector3.ZERO
			GGSeenObj = null
			grapple_rope.hide()

			if HasGG and global.current_Block == global.INV.GraplingGun:
				var hit_object = grapple_ray.get_collider()

				# Only accept actual grapple targets.
				if hit_object and not hit_object.is_in_group("Pickable"):
					if hit_object.is_in_group("GG-Pull") or hit_object.is_in_group("PObj"):
						GGSeenObj = hit_object
						GGcontact = grapple_ray.get_collision_point()
						is_grappling = true

						ReadyTimer.start(5)
						AllowInteractions = false

						if gg_anim_player.current_animation != "GG Ready":
							gg_anim_player.play("GG Ready")

						grapple_rope.show()
					else:
						# Invalid target: return to the normal gun animation.
						if gg_anim_player.current_animation != "GG Chill":
							gg_anim_player.play("GG Chill")

			if HasSG and global.current_Block == global.INV.ShotGun:
				ReadyTimer.start(5)
				AllowInteractions = false

				if sg_anim_player.assigned_animation == "SG Chill":
					sg_anim_player.play("SG Ready")

			var SGSeenObj = shotgun_ray.get_collider()

			if SGSeenObj and HasSG and global.current_Block == global.INV.ShotGun:
				nudge_object(SGSeenObj, shotgun_ray.get_collision_point())

				if SGSeenObj.is_in_group("SG-Jump"):
					velocity = -(shotgun_ray.get_collision_point() - shotgun_ray.global_position).normalized() * SGJUMP * AppliedDelta

				if SGSeenObj.is_in_group("Stunable"):
					if SGSeenObj.has_method("take_damage"):
						SGSeenObj.take_damage(25.0)
					elif SGSeenObj.has_node("Timer"):
						SGSeenObj.get_node("Timer").start()

		if Input.is_action_just_released("Shoot"):
			grapple_rope.hide()
			GGcontact = Vector3.ZERO
			GGSeenObj = null
			is_grappling = false

			# Return to the normal animation.
			if gg_anim_player.current_animation != "GG Chill":
				gg_anim_player.play("GG Chill")

		if Input.is_action_pressed("Shoot") and is_grappling:
			if is_instance_valid(GGSeenObj):
				var contact = Vector3.ZERO

				if GGSeenObj.is_in_group("GG-Pull"):
					contact = GGcontact
					GGSwing(GGcontact, AppliedDelta)

				elif GGSeenObj.is_in_group("PObj"):
					contact = GGSeenObj.global_position
					GGSwing(GGSeenObj.global_position, AppliedDelta)

				if contact != Vector3.ZERO:
					# Move the grappling gun forward while shooting.
					grapple_view.position = grapple_shoot_position

					# Wait until the Ready animation finishes before controlling rotation.
					if not gg_anim_player.is_playing() or gg_anim_player.current_animation != "GG Ready":
						grapple_view.look_at(contact, Vector3.UP)

					# Get the muzzle position after rotating the gun.
					var rope_start = grapple_muzzle.global_position

					# Calculate the rope direction.
					var dir = (contact - rope_start).normalized()

					# Position and rotate the rope.
					var newbasis = Basis()
					newbasis.z = dir
					newbasis.x = Vector3.UP.cross(dir).normalized()
					newbasis.y = dir.cross(newbasis.x).normalized()

					grapple_rope.global_transform.basis = newbasis
					grapple_rope.rotate_object_local(Vector3.RIGHT, deg_to_rad(-90))

					# Set rope length and position.
					grapple_rope.scale = Vector3(
						0.025,
						rope_start.distance_to(contact),
						0.025
					)

					grapple_rope.global_position = (rope_start + contact) / 2

		global.current_speed = Vector2(velocity.x,velocity.z).length() # used for debug info
		move_and_slide()

	if global.DEV:
		if Input.is_action_pressed("U") and is_on_floor() and not is_crouching and not is_sliding:
			devPos.y += delta

		# Get the input direction and handle the movement/deceleration.
		var dir = Input.get_vector("L", "R", "F", "B", 0).normalized()
		var zdir = Vector2(dir.y, 0).rotated(-camera_3d.rotation.x-90)
		dir = Vector2(dir.x, dir.y).rotated(-camera_3d.rotation.y)
		devPos.x += dir.x * devspeed
		devPos.z += dir.y * devspeed
		devPos.y += zdir.x * devspeed
		camera_3d.position = devPos


func nudge_object(collider, collision_point: Vector3):
	if collider is RigidBody3D:
		# Apply an impulse at the collision point
		var dir = (collision_point - shotgun_ray.global_transform.origin).normalized()
		collider.apply_impulse(collision_point - collider.global_transform.origin, dir * -20) # Adjust the force magnitude (10)
		var movement = (camera_3d.global_transform.origin - collider.global_transform.origin).normalized()
		collider.apply_central_impulse(Vector3(movement.x, 0.1, movement.z) * -20)


func slomoReset():
	if global.slow == true:
		global.slow = false
		slomo_timer.start(15)


func SGChill():
	if sg_anim_player.assigned_animation == "SG Ready":
		sg_anim_player.play("SG Chill")
		AllowInteractions = true


func GGChill():
	if not is_grappling and gg_anim_player.assigned_animation == "GG Ready":
		gg_anim_player.play("GG Chill")
		AllowInteractions = true


func GGSwing(ContactPos: Vector3, AppliedDelta):
	var radial_vector = (position - ContactPos).normalized()

	# Project the velocity onto the tangent plane of the sphere
	var tangential_velocity = velocity - radial_vector * radial_vector.dot(velocity)
	velocity = tangential_velocity.normalized() * velocity.length()

	# Apply gravity
	velocity += get_gravity() * AppliedDelta

	if Input.is_action_pressed("U"):
		position -= radial_vector * 10 * AppliedDelta


func Respawn():
	print("Player " + str(name) + " has respawned")
	position = RESPAWN_POS
	rotation = RESPAWN_ROT
	camera_3d.rotation_degrees.x = 0
	camera_3d.rotation_degrees.y = 0
	rotation_degrees.y = rot_y
