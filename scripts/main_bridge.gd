extends Node

func _ready():
	print("🎮 Main Bridge initialized")

	if OS.has_feature("web"):
		setup_listener()
		notify_parent_ready()

func setup_listener():
	JavaScriptBridge.eval("""
		window._godot_pending_config = null;

		window.addEventListener('message', function(event) {
			const data = event.data;
			if (!data || !data.type) return;

			if (data.type === 'SET_CONNECTION_CONFIG') {
				window._godot_pending_config = data.payload;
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
