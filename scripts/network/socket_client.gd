extends Node

signal player_joined(id, pos, is_self)
signal player_state(id, x, y, dir, is_moving)
signal player_left(id)
signal world_state_received(world_data)
signal group_updated(group_data)
signal group_deleted(group_id)
signal group_leave_received(group_id, client_id)

var ws := WebSocketPeer.new()
var connected := false

# Initialize WebSocket connection with dynamic parameters
func connect_with_config(room_id: String, client_id: String) -> void:
	var ws_url = "ws://127.0.0.1:9000/ws?roomId=%s&clientId=%s&type=%s" % [
		room_id,
		client_id,
		"game"
	]
	
	var err = ws.connect_to_url(ws_url)
	if err == OK:
		connected = true
		print("✅ Connected to WebSocket: %s" % ws_url)
	else:
		print("❌ Connect error:", err)

func _process(_delta):
	ws.poll()

	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		connected = true

	while ws.get_available_packet_count() > 0:
		var pkt := ws.get_packet().get_string_from_utf8()
		var data: Dictionary = JSON.parse_string(pkt)
		
		if data.is_empty():
			continue

		var msg_type: String = data.get("type", "")
		var payload: Dictionary = data.get("payload", {})
		match msg_type:

			Message.PLAYER_JOIN:
				emit_signal(
					"player_joined",
					payload["pid"],
					Vector2(payload["x"], payload["y"]),
					payload["is_self"]
				)

			Message.PLAYER_MOVEMENT:
				emit_signal(
					"player_state",
					payload["pid"],
					payload["x"],
					payload["y"],
					payload["dir"],
					payload["is_moving"]
				)

			Message.PLAYER_LEAVE:
				emit_signal("player_left", payload["pid"])

			Message.WORLD_STATE:
				emit_signal("world_state_received", payload)

			Message.GROUP_UPDATE:
				emit_signal("group_updated", payload)

			Message.GROUP_DELETE:
				var group_id = payload.get("groupId", "")
				emit_signal("group_deleted", group_id)

			Message.GROUP_LEAVE:
				var group_id = payload.get("groupId", "")
				var client_id = payload.get("clientId", "")
				emit_signal("group_leave_received", group_id, client_id)

			Message.TYPE_ERROR:
				push_error(payload.get("message", "Unknown error"))

func send_player_movement(pid: String, pos: Vector2, dir: String, is_moving: bool = false):
	if not connected:
		return
	var msg := Message.player_movement(
		pid,
		int(pos.x),
		int(pos.y),
		dir,
		is_moving
	)

	ws.send_text(JSON.stringify(msg))
