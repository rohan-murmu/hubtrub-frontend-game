extends Node2D

var SceneRegistry := preload("res://scripts/scene_registry.gd").new()
var world_state_handler = preload("res://scripts/handlers/world_state_handler.gd").new()

@export var spawn_position := Vector2(100, 100)

@onready var socketClient := $socketClient

var players := {} # id -> player node
var current_world_scene = null
var connection_configured := false
var currently_selected_object: Node = null  # Track ANY selected object (player, treasure, etc.)

# Group system
var group_dialogs := {} # group_id -> DialogBox node
var DialogBoxScene = preload("res://scenes/dialog_box.tscn")
const GROUP_RADIUS := 80.0  # Radius around group center for members

func _ready():
	print("🌍 World Ready (waiting for configuration via postMessage)")
	
	add_child(world_state_handler)
	
	socketClient.player_joined.connect(_on_player_joined)
	# Disabled: player_state updates handled by world_state_handler instead (tick-based)
	# socketClient.player_state.connect(_on_player_state)
	socketClient.player_left.connect(_on_player_left)
	socketClient.world_state_received.connect(_on_world_state_received)
	
	# Group signals
	socketClient.group_updated.connect(_on_group_updated)
	socketClient.group_deleted.connect(_on_group_deleted)
	socketClient.group_leave_received.connect(_on_group_leave_received)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		print("🌍 World handling click AFTER UI")

		var space_state = get_world_2d().direct_space_state
		var query = PhysicsShapeQueryParameters2D.new()
		query.shape = CircleShape2D.new()
		query.shape.radius = 5.0
		query.transform = Transform2D(0, get_global_mouse_position())
		
		var result = space_state.intersect_shape(query)

		if result.is_empty():
			deselect_current_object()

# Called from JavaScript when a postMessage with SET_CONNECTION_CONFIG is received
func handle_connection_config(config: Dictionary) -> void:
	if connection_configured:
		print("⚠️ Connection already configured, skipping")
		return
	
	connection_configured = true
	
	var room_id = config.get("roomId", "")
	var client_id = config.get("clientId", "")
	var world_key = config.get("worldKey", "")
	var player_key = config.get("playerKey", "")
	
	print("🔧 Configuring connection via postMessage:")
	print("  - roomId: %s" % room_id)
	print("  - clientId: %s" % client_id)
	print("  - worldKey: %s" % world_key)
	print("  - playerKey: %s" % player_key)
	
	# Load the world scene based on the provided key
	load_world_scene(world_key)
	
	# Connect to WebSocket with the dynamic configuration
	socketClient.connect_with_config(room_id, client_id)
	
	# Send acknowledgment back to parent
	send_message_to_parent("CONNECTION_ACKNOWLEDGED", {
		"roomId": room_id,
		"clientId": client_id,
		"status": "connected"
	})

# Send a message to the parent iframe (React)
func send_message_to_parent(message_type: String, payload: Dictionary = {}) -> void:
	if not OS.has_feature("web"):
		return
	
	var message = {
		"type": message_type,
		"payload": payload
	}
	
	JavaScriptBridge.eval("window.parent.postMessage(%s, '*')" % JSON.stringify(message))
	print("📤 Sent message to parent: %s" % message_type)

# Loads and adds the world scene based on a key
func load_world_scene(key: String):
	if current_world_scene:
		current_world_scene.queue_free()
		current_world_scene = null
	if not SceneRegistry.WORLD_SCENES.has(key):
		push_error("World scene key not found: %s" % key)
		return
	var scene_path = SceneRegistry.WORLD_SCENES[key]
	current_world_scene = load(scene_path).instantiate()
	add_child(current_world_scene)

func _on_player_joined(id, pos: Vector2, is_self: bool, player_key: String = "knight"):
	print("👤 Player Joined:", id)

	if players.has(id):
		print("Already exists:", id)
		return

	var player_scene_path = SceneRegistry.PLAYER_AVATARS.get(player_key, "res://scenes/player.tscn")
	var p = load(player_scene_path).instantiate()
	p.player_id = id  # Set player_id for ALL players (self and remote)
	p.socket = socketClient
	p.is_self = is_self
	print("Is self:", p.is_self)
	print("Player ID set to:", p.player_id)
	p.global_position = pos
	add_child(p)
	
	# Update metadata after adding to scene tree
	p.set_meta("object_id", id)
	p.set_meta("object_type", "player")
	p.set_meta("selection_box", p.get_node_or_null("SelectionBox"))
	
	players[id] = p

	print("Player spawned at:", p.global_position)
	print("Current players in world:", players.keys())

func _on_player_state(id, x, y, dir):
	if not players.has(id):
		_on_player_joined(id, Vector2(x, y), false)

	players[id].apply_remote_state(Vector2(x, y), dir)

func _on_player_left(id):
	print("Player left recieved:", id)
	print("Players keys:", players.keys())

	if not players.has(id):
		print("Id not found, skipping")
		return

	players[id].queue_free()
	players.erase(id)

func _on_world_state_received(world_data: Dictionary) -> void:
	world_state_handler.handle_world_state(world_data, self)

# Returns the local player node (is_self == true)
func get_self_player():
	for p in players.values():
		if p.is_self:
			return p
	return null

# Start following a remote player by id
func follow_player(target_id: String):
	if not players.has(target_id):
		print("❌ Follow target not found:", target_id)
		return
	var self_player = get_self_player()
	if not self_player:
		return
	self_player.start_follow(players[target_id])

# Stop the local player from following
func stop_follow():
	var self_player = get_self_player()
	if self_player:
		self_player.stop_follow()

# Unified selector for ANY selectable object (players, treasures, etc.)
func select_object(selectable_object: Node) -> void:
	if not selectable_object:
		print("⚠️ Invalid object passed to select_object")
		return
	
	var object_id = selectable_object.get_meta("object_id", "")
	print("🔘 select_object called for:", object_id)
	
	# If clicking the same object again, deselect
	if currently_selected_object == selectable_object:
		print("   → Same object clicked, deselecting")
		deselect_current_object()
		return
	
	# Deselect the previous object
	if currently_selected_object:
		print("   → Deselecting previous object")
		deselect_current_object()
	
	# Select the new object
	currently_selected_object = selectable_object
	if selectable_object.has_meta("selection_box"):
		var selection_box = selectable_object.get_meta("selection_box")
		if selection_box:
			selection_box.visible = true
	
	print("   ✅ Object selected:", object_id)
	
	# Send the selection to React with object type
	var object_type = selectable_object.get_meta("object_type", "unknown")
	send_message_to_parent("OBJECT_SELECTED", {
		"objectId": object_id,
		"objectType": object_type
	})

# Unified deselector for ANY selectable object
func deselect_current_object() -> void:
	if not currently_selected_object:
		return
	
	var object_id = currently_selected_object.get_meta("object_id", "")
	print("🔘 deselect_current_object:", object_id)
	
	if currently_selected_object.has_meta("selection_box"):
		var selection_box = currently_selected_object.get_meta("selection_box")
		if selection_box:
			selection_box.visible = false
	
	print("   ✓ Object deselected:", object_id)

	currently_selected_object = null

	# Send deselection to React
	send_message_to_parent("OBJECT_DESELECTED", {
		"objectId": ""
	})

# ─── Group System ────────────────────────────────────────────────────────

# Called when the server sends a group:update message (create or update)
func _on_group_updated(group_data: Dictionary):
	var group_id = group_data.get("groupId", "")
	var group_name = group_data.get("groupName", "")
	var members = group_data.get("members", [])
	var gx = float(group_data.get("x", 0))
	var gy = float(group_data.get("y", 0))

	if group_id.is_empty():
		return

	if group_dialogs.has(group_id):
		# Update existing dialog
		var dialog = group_dialogs[group_id]
		dialog.update_member_count(members)
	else:
		# Create new dialog at the group position
		var dialog = DialogBoxScene.instantiate()
		add_child(dialog)
		dialog.set_group_data(group_data)
		# Position dialog above the group center
		dialog.show_dialog("...", Vector2(gx - 50, gy - 50))
		dialog.dialog_clicked.connect(_on_group_dialog_clicked)
		group_dialogs[group_id] = dialog
		print("🗨️ Group dialog created for '%s' at (%.0f, %.0f)" % [group_name, gx, gy])

	# Trigger radius redraw
	queue_redraw()

# Called when a group is deleted
func _on_group_deleted(group_id: String):
	if group_dialogs.has(group_id):
		group_dialogs[group_id].queue_free()
		group_dialogs.erase(group_id)
		print("🗑️ Group dialog removed: %s" % group_id)
		queue_redraw()

# Called when a member leaves a group (game connection gets this)
func _on_group_leave_received(group_id: String, client_id: String):
	# Restore free roam for the leaving player
	if players.has(client_id):
		var player = players[client_id]
		if player.is_self:
			player.leave_group()

# Called when a group dialog box is clicked
func _on_group_dialog_clicked(dialog):
	var self_player = get_self_player()
	if not self_player:
		return

	# Check if local player is already in a group
	if self_player.in_group:
		print("⛔ Already in a group")
		return

	# Send group info to React to show the join card
	send_message_to_parent("GROUP_DIALOG_CLICKED", {
		"groupId": dialog.group_id,
		"groupName": dialog.group_name,
		"members": dialog.group_members,
		"x": dialog.group_x,
		"y": dialog.group_y,
	})

# Called from React via postMessage when player joins a group
func join_group(group_id: String, group_x: float, group_y: float):
	var self_player = get_self_player()
	if not self_player:
		return
	self_player.join_group(Vector2(group_x, group_y), GROUP_RADIUS)
	print("🎉 Local player joined group %s" % group_id)

# Called from React via postMessage when player leaves a group
func leave_group():
	var self_player = get_self_player()
	if not self_player:
		return
	self_player.leave_group()
	# Deselect any group dialog
	send_message_to_parent("GROUP_DIALOG_DESELECTED", {})
	print("👋 Local player left group")

# Draw dotted circle radius for each active group
func _draw():
	for group_id in group_dialogs:
		var dialog = group_dialogs[group_id]
		var center = Vector2(dialog.group_x, dialog.group_y)
		_draw_dotted_circle(center, GROUP_RADIUS, Color(0.2, 0.2, 0.2, 0.5), 2.0, 6.0, 4.0)

func _draw_dotted_circle(center: Vector2, radius: float, color: Color, width: float, dash_length: float, gap_length: float):
	var circumference = 2.0 * PI * radius
	var total_segment = dash_length + gap_length
	var segments = int(circumference / total_segment)
	if segments < 8:
		segments = 8

	for i in range(segments):
		var angle_start = (float(i) / float(segments)) * 2.0 * PI
		var angle_end = angle_start + (dash_length / circumference) * 2.0 * PI
		var from = center + Vector2(cos(angle_start), sin(angle_start)) * radius
		var to = center + Vector2(cos(angle_end), sin(angle_end)) * radius
		draw_line(from, to, color, width)
