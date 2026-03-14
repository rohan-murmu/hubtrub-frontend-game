extends CharacterBody2D
@onready var selection_box = get_node_or_null("SelectionBox")

const SPEED := 80.00

var player_id := ""
var is_self := false
var curr_dir := "none"
var socket = null
var last_pos := Vector2.ZERO
var isMoving = false

func _ready():
	if selection_box:
		selection_box.visible = false
	
	# Set metadata for unified selector system
	set_meta("object_id", player_id)
	set_meta("object_type", "player")
	set_meta("selection_box", selection_box)

func _physics_process(delta: float):
	if is_self:
		player_movement(delta)
		send_state()
	# Note: Remote player state is updated via apply_remote_state() from world_state_handler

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
	
func send_state():
	if socket == null:
		return
	socket.send_player_movement(player_id, global_position, curr_dir, isMoving)

func apply_remote_state(pos, dir, is_moving: bool = false):
	if is_self:
		return
	global_position = pos
	last_pos = pos  # Update last_pos for next comparison
	curr_dir = dir
	if is_moving:
		play_anim(1)
	else:
		play_anim(0)
	
