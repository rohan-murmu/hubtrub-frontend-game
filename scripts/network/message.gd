extends Node
class_name MessageCreator

# =========================
# Message Types
# =========================
const PLAYER_JOIN      := "player:join"
const PLAYER_LEAVE     := "player:leave"
const PLAYER_MOVEMENT  := "player:movement"
const WORLD_STATE      := "world:state"
const TYPE_ERROR       := "error"

# Group lifecycle
const GROUP_CREATE     := "group:create"
const GROUP_JOIN       := "group:join"
const GROUP_LEAVE      := "group:leave"
const GROUP_DELETE     := "group:delete"
const GROUP_UPDATE     := "group:update"


# =========================
# Core Message Builder
# =========================
func _base_message(type: String, payload := {}) -> Dictionary:
	return {
		"ID": _uuid(),
		"TYPE": type,
		"PAYLOAD": payload
	}


# =========================
# Player Messages
# =========================
func player_join(pid: String, x: int, y: int, is_self: bool) -> Dictionary:
	return _base_message(PLAYER_JOIN, {
		"pid": pid,
		"x": x,
		"y": y,
		"is_self": is_self
	})


func player_leave(pid: String) -> Dictionary:
	return _base_message(PLAYER_LEAVE, {
		"pid": pid
	})


func player_movement(pid: String, x: int, y: int, dir: String, is_moving: bool = false) -> Dictionary:
	return _base_message(PLAYER_MOVEMENT, {
		"pid": pid,
		"x": x,
		"y": y,
		"dir": dir,
		"is_moving": is_moving
	})

# =========================
# Error Message
# =========================
func error(message: String) -> Dictionary:
	return _base_message(TYPE_ERROR, {
		"message": message
	})


# =========================
# UUID
# =========================
func _uuid() -> String:
	return Util.generate_uuid()
