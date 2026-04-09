extends CharacterBody2D
@onready var selection_box = get_node_or_null("SelectionBox")

const SPEED := 80.00

var player_id := ""
var is_self := false
var curr_dir := "none"
var socket = null
var last_pos := Vector2.ZERO
var isMoving = false

# Follow system
var follow_target: CharacterBody2D = null
var follow_distance := 40.0
var is_following := false

# Group system
var in_group := false
var group_center := Vector2.ZERO
var group_radius := 80.0
var _walking_to_group := false  # Walking toward group center

# Remote interpolation — target position received from server
var _remote_target_pos := Vector2.ZERO
const REMOTE_INTERP_SPEED := 12.0

func _ready():
	if selection_box:
		selection_box.visible = false
	
	# Initialise remote target to spawn position so interpolation starts correctly
	_remote_target_pos = global_position
	
	# Set metadata for unified selector system
	set_meta("object_id", player_id)
	set_meta("object_type", "player")
	set_meta("selection_box", selection_box)

func _physics_process(delta: float):
	if is_self:
		if _walking_to_group:
			_walk_to_group(delta)
		elif in_group:
			# Frozen — no movement input, just idle
			velocity = Vector2.ZERO
			isMoving = false
			play_anim(0)
		elif is_following:
			follow_player(delta)
		else:
			player_movement(delta)
		send_state()
	else:
		# Smoothly interpolate remote players toward their server-reported position
		# instead of snapping, which eliminates jitter for anyone following them
		global_position = global_position.lerp(_remote_target_pos, REMOTE_INTERP_SPEED * delta)

func _input_event(_viewport, event, _shape_idx):
	if event is InputEventMouseButton and event.pressed:
		on_player_clicked()
		
func on_player_clicked():
	# Prevent selecting self
	if is_self:
		print("⛔ Cannot select yourself!")
		return
	
	print("👆 Player clicked:", player_id)
	
	# Get the world node and call unified selector
	var world = get_parent()
	if world and world.has_method("select_object"):
		world.select_object(self)
	else:
		print("   ⚠️ World not found or doesn't have select_object method")

func player_movement(_delta):
	if Input.is_action_pressed("ui_right"):
		curr_dir = "right"
		play_anim(1)
		velocity.x = SPEED
		velocity.y = 0
		isMoving = true
	elif Input.is_action_pressed("ui_left"):
		curr_dir = "left"
		play_anim(1)
		velocity.x = -SPEED
		velocity.y = 0
		isMoving = true
	elif Input.is_action_pressed("ui_down"):
		curr_dir = "down"
		play_anim(1)
		velocity.y = SPEED
		velocity.x = 0
		isMoving = true
	elif Input.is_action_pressed("ui_up"):
		curr_dir = "up"
		play_anim(1)
		velocity.y = -SPEED
		velocity.x = 0
		isMoving = true
	else:
		play_anim(0)
		velocity.x = 0
		velocity.y = 0
		isMoving = false
	
	move_and_slide()

func play_anim(movement):
	var dir = curr_dir
	var anim = $AnimatedSprite2D
	
	if dir  == "right":
		anim.flip_h = false
		if movement == 1:
			anim.play("side_walk")
		elif movement == 0:
			anim.play("side_idle")
	elif dir  == "left":
		anim.flip_h = true
		if movement == 1:
			anim.play("side_walk")
		elif movement == 0:
			anim.play("side_idle")
	if dir  == "down":
		anim.flip_h = true
		if movement == 1:
			anim.play("front_walk")
		elif movement == 0:
			anim.play("front_idle")
	if dir  == "up":
		anim.flip_h = true
		if movement == 1:
			anim.play("back_walk")
		elif movement == 0:
			anim.play("back_idle")
	
func follow_player(delta):
	if not follow_target or not is_instance_valid(follow_target):
		stop_follow()
		return

	var direction = follow_target.global_position - global_position
	var distance = direction.length()

	if distance <= follow_distance:
		velocity = velocity.lerp(Vector2.ZERO, 10.0 * delta)
		if velocity.length() < 1.0:
			velocity = Vector2.ZERO
			isMoving = false
			play_anim(0)
		move_and_slide()  # Must be called so deceleration is actually applied
		return

	var dir = direction.normalized()
	velocity = velocity.lerp(dir * SPEED, 10.0 * delta)
	isMoving = true

	# Set direction for animation based on dominant axis
	if abs(dir.x) > abs(dir.y):
		curr_dir = "right" if dir.x > 0 else "left"
	else:
		curr_dir = "down" if dir.y > 0 else "up"

	play_anim(1)
	move_and_slide()

func start_follow(target: CharacterBody2D):
	if not target:
		return
	follow_target = target
	is_following = true
	print("👣 Started following:", target.player_id)

func stop_follow():
	follow_target = null
	is_following = false
	print("🛑 Stopped following")

func send_state():
	if socket == null:
		return
	socket.send_player_movement(player_id, global_position, curr_dir, isMoving)

func apply_remote_state(pos, dir, is_moving: bool = false):
	if is_self:
		return
	# Store as interpolation target — _physics_process lerps toward this
	# so the player glides smoothly instead of snapping on each server tick
	if _remote_target_pos == Vector2.ZERO:
		# First update: snap directly so player doesn't fly in from the origin
		global_position = pos
	_remote_target_pos = pos
	last_pos = pos
	curr_dir = dir
	if is_moving:
		play_anim(1)
	else:
		play_anim(0)

# ─── Group System ────────────────────────────────────────────────────

func join_group(center: Vector2, radius: float):
	group_center = center
	group_radius = radius
	in_group = true
	is_following = false
	follow_target = null

	# Calculate a position near the group center within the radius
	var direction = global_position - center
	var distance = direction.length()

	if distance > radius * 0.7:
		# Walk to a spot within the radius
		_walking_to_group = true
	else:
		# Already close enough, just freeze
		_walking_to_group = false

	print("📍 Joining group at center (%.0f, %.0f)" % [center.x, center.y])

func leave_group():
	in_group = false
	_walking_to_group = false
	group_center = Vector2.ZERO
	print("🚶 Left group, free roam restored")

func _walk_to_group(delta: float):
	# Pick a random offset within the radius to walk to
	var target_pos = group_center + (global_position - group_center).normalized() * group_radius * 0.5
	# If too far, just head toward center
	var direction = target_pos - global_position
	var distance = direction.length()

	if distance <= 5.0:
		# Arrived — freeze
		_walking_to_group = false
		velocity = Vector2.ZERO
		isMoving = false
		play_anim(0)
		move_and_slide()
		return

	var dir = direction.normalized()
	velocity = velocity.lerp(dir * SPEED, 10.0 * delta)
	isMoving = true

	if abs(dir.x) > abs(dir.y):
		curr_dir = "right" if dir.x > 0 else "left"
	else:
		curr_dir = "down" if dir.y > 0 else "up"

	play_anim(1)
	move_and_slide()
	
