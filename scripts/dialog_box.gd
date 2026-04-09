extends Control

@onready var panel = $Panel
@onready var label = $Panel/Label

# Group data
var group_id := ""
var group_name := ""
var group_members := []
var group_x := 0.0
var group_y := 0.0

signal dialog_clicked(dialog)

func _ready():
	# ✅ Make Panel clickable
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	
	# ✅ Let clicks pass through label
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# ✅ Listen for clicks on Panel (NOT Control)
	panel.gui_input.connect(_on_gui_input)

func show_dialog(text: String, world_position: Vector2):
	label.text = text
	global_position = world_position
	visible = true

func hide_dialog():
	visible = false

func set_group_data(data: Dictionary):
	group_id = data.get("groupId", "")
	group_name = data.get("groupName", "")
	group_members = data.get("members", [])
	group_x = data.get("x", 0.0)
	group_y = data.get("y", 0.0)
	label.text = "..."

func update_member_count(members: Array):
	group_members = members

# ✅ CLICK HANDLER (comes from Panel)
func _on_gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.pressed:
		print("✅ Dialog clicked!")
		dialog_clicked.emit(self)
		get_viewport().set_input_as_handled()
