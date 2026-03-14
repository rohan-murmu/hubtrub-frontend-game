extends Node
class_name WorldStateHandler

# This handler processes world state updates from the server
# It's designed to be extensible for handling different types of world data

func _ready():
	pass

# Main handler for world state updates
# Processes the world state payload and delegates to specific handlers
func handle_world_state(world_data: Dictionary, world_node: Node) -> void:
	if world_data.is_empty():
		push_warning("Received empty world state")
		return
	
	# Process players - this is the primary update for now
	if world_data.has("players"):
		handle_players_update(world_data["players"], world_node)
	
	# Future: Add handlers for other world data
	# if world_data.has("world_objects"):
	#     handle_world_objects_update(world_data["world_objects"], world_node)
	# if world_data.has("environmental_changes"):
	#     handle_environmental_changes(world_data["environmental_changes"], world_node)

# Handle player state updates
# Updates positions and states for all players in the world
func handle_players_update(players_data: Array, world_node: Node) -> void:
	if players_data.is_empty():
		return
	
	# Create a dictionary to track active player IDs from the server
	var active_player_ids = {}

	for player_state in players_data:
		var pid = player_state.get("clientId", "")
		var x = player_state.get("x", 0)
		var y = player_state.get("y", 0)
		var dir = player_state.get("dir", "down")
		var is_moving = player_state.get("is_moving", false)
		
		if pid.is_empty():
			continue
		
		active_player_ids[pid] = true
		
		# Update or create player
		if world_node.players.has(pid):
			# Player exists - update their state
			var player = world_node.players[pid]
			player.apply_remote_state(Vector2(x, y), dir, is_moving)
		else:
			# New player - this shouldn't normally happen in world state
			# but handle it gracefully by creating the player
			print("⚠️  Player %s not found in world, creating..." % pid)
			world_node._on_player_joined(pid, Vector2(x, y), false)

# Extensible handler for future world object updates
func handle_world_objects_update(objects_data: Array, _world_node: Node) -> void:
	print("🔮 World objects update: %d objects" % objects_data.size())
	# TODO: Implement when needed

# Extensible handler for environmental changes
func handle_environmental_changes(_changes_data: Dictionary, _world_node: Node) -> void:
	print("🌦️  Environmental changes received")
	# TODO: Implement when needed
