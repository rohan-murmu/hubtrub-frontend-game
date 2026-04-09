extends Node

func _ready():
	print("🎮 Main Bridge initialized")

	if OS.has_feature("web"):
		setup_listener()
		notify_parent_ready()

func setup_listener():
	JavaScriptBridge.eval("""
		window._godot_pending_config = null;
		window._godot_command_queue = [];

		window.addEventListener('message', function(event) {
			const data = event.data;
			if (!data || !data.type) return;

			if (data.type === 'SET_CONNECTION_CONFIG') {
				window._godot_pending_config = data.payload;
			}

			if (data.type === 'FOLLOW_PLAYER' || data.type === 'STOP_FOLLOW' || data.type === 'GROUP_JOINED' || data.type === 'GROUP_LEFT') {
				window._godot_command_queue.push({ type: data.type, payload: data.payload || {} });
			}
		});

		console.log('✓ PostMessage listener registered');
	""")

func notify_parent_ready():
	JavaScriptBridge.eval("""
		window.parent.postMessage({ type: 'GODOT_READY' }, '*');
	""")

func _process(_delta):
	if not OS.has_feature("web"):
		return

	var result = JavaScriptBridge.eval("""
		(function() {
			if (window._godot_pending_config) {
				const data = window._godot_pending_config;
				window._godot_pending_config = null;
				return JSON.stringify(data);
			}
			return null;
		})()
	""")

	if result:
		var parsed = JSON.parse_string(result)
		if parsed:
			var world = get_tree().root.find_child("world", true, false)
			if world:
				world.handle_connection_config(parsed)
			else:
				print("❌ World node not found")

	# Process follow/stop commands from React
	var cmd_result = JavaScriptBridge.eval("""
		(function() {
			if (window._godot_command_queue && window._godot_command_queue.length > 0) {
				var cmds = window._godot_command_queue.slice();
				window._godot_command_queue = [];
				return JSON.stringify(cmds);
			}
			return null;
		})()
	""")

	if cmd_result:
		var commands = JSON.parse_string(cmd_result)
		if commands is Array:
			var world = get_tree().root.find_child("world", true, false)
			if world:
				for cmd in commands:
					_handle_command(world, cmd)

func _handle_command(world: Node, cmd: Dictionary):
	match cmd.get("type", ""):
		"FOLLOW_PLAYER":
			var target_id = cmd.get("payload", {}).get("clientId", "")
			if target_id:
				world.follow_player(target_id)
		"STOP_FOLLOW":
			world.stop_follow()
		"GROUP_JOINED":
			var payload = cmd.get("payload", {})
			var group_id = payload.get("groupId", "")
			var gx = float(payload.get("x", 0))
			var gy = float(payload.get("y", 0))
			if group_id:
				world.join_group(group_id, gx, gy)
		"GROUP_LEFT":
			world.leave_group()
