extends Node2D

@export var size: Vector2 = Vector2(32, 32)
@export var color: Color = Color("#090319")
@export var border_width: float = 2.5
@export var corner_length: float = 8.0

func _ready():
	queue_redraw()

func _draw():
	# Draw corner brackets (black color)
	# Top-left corner
	draw_line(Vector2(-size.x/2, -size.y/2), Vector2(-size.x/2 + corner_length, -size.y/2), color, border_width)
	draw_line(Vector2(-size.x/2, -size.y/2), Vector2(-size.x/2, -size.y/2 + corner_length), color, border_width)
	
	# Top-right corner
	draw_line(Vector2(size.x/2, -size.y/2), Vector2(size.x/2 - corner_length, -size.y/2), color, border_width)
	draw_line(Vector2(size.x/2, -size.y/2), Vector2(size.x/2, -size.y/2 + corner_length), color, border_width)
	
	# Bottom-left corner
	draw_line(Vector2(-size.x/2, size.y/2), Vector2(-size.x/2 + corner_length, size.y/2), color, border_width)
	draw_line(Vector2(-size.x/2, size.y/2), Vector2(-size.x/2, size.y/2 - corner_length), color, border_width)
	
	# Bottom-right corner
	draw_line(Vector2(size.x/2, size.y/2), Vector2(size.x/2 - corner_length, size.y/2), color, border_width)
	draw_line(Vector2(size.x/2, size.y/2), Vector2(size.x/2, size.y/2 - corner_length), color, border_width)
