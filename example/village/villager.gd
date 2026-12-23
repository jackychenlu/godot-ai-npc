class_name Villager
extends Node2D
## An NPC on the map: a coloured figure with a name.

const REACH := 90.0

@export var persona: NPCPersona
@export var color := Color.SADDLE_BROWN


func _ready() -> void:
	($Label as Label).text = persona.display_name


func _draw() -> void:
	draw_circle(Vector2(0, 14), 16.0, Color(0, 0, 0, 0.18))
	draw_rect(Rect2(-13, -14, 26, 28), color)
	draw_circle(Vector2(0, -24), 12.0, Color(0.96, 0.82, 0.68))
