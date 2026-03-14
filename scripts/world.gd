extends Node2D

var SceneRegistry := preload("res://scripts/scene_registry.gd").new()
var world_state_handler = preload("res://scripts/handlers/world_state_handler.gd").new()

@export var spawn_position := Vector2(100, 100)

@onready var socketClient := $socketClient

var players := {} # id -> player node
var current_world_scene = null
var connection_configured := false
var currently_selected_object: Node = null  # Track ANY selected object (player, treasure, etc.)

func _ready():
	print("🌍 World Ready (waiting for configuration via postMessage)")
	
	add_child(world_state_handler)
	
	socketClient.player_joined.connect(_on_player_joined)
	# Disabled: player_state updates handled by world_state_handler instead (tick-based)
	# socketClient.player_state.connect(_on_player_state)
	socketClient.player_left.connect(_on_player_left)
	socketClient.world_state_received.connect(_on_world_state_received)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		# Check if click was on a player by using get_tree().get_first_mouse_over_control()
		var space_state = get_world_2d().direct_space_state
		var query = PhysicsShapeQueryParameters2D.new()
		query.shape = CircleShape2D.new()
		query.shape.radius = 5.0  # Small radius to detect player click areas
		query.transform = Transform2D(0, get_global_mouse_position())
		
		var result = space_state.intersect_shape(query)
		
		# If no collision detected (clicked on empty area), deselect
		if result.is_empty():
			print("🖱️ Clicked on empty area - deselecting")
			deselect_current_object()
			get_tree().set_input_as_handled()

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
