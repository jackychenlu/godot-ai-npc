extends Node2D
## A village with three NPCs. Walk with the arrow keys or WASD, talk with E or a click.

const SPEED := 220.0
const GROUND := Rect2(30, 70, 1092, 540)
const HAMMER_AT := Vector2(930, 520)

## Change this to use another model. See addons/godot_ai_npc/presets.
@export var config: LLMConfig

var quest := QuestStub.new()

var _near: Villager
var _hammer_taken := false

@onready var _player: Node2D = %Player
@onready var _villagers: Array[Node] = %Villagers.get_children()
@onready var _ui: DialogueUI = %DialogueUI
@onready var _prompt: Label = %Prompt
@onready var _log: Label = %Log


func _ready() -> void:
	var personas: Array[NPCPersona] = []
	for villager: Villager in _villagers:
		personas.append(villager.persona)
	AINPC.setup(config, personas)
	AINPC.debug_logging = OS.is_debug_build()
	AINPC.action_executed.connect(_on_action)
	quest.changed.connect(_show_log)
	_player.draw.connect(_draw_player)
	_show_log()


func _process(delta: float) -> void:
	if _ui.visible:
		return
	var step := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	step += Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))
	)
	_player.position = (_player.position + step.limit_length() * SPEED * delta).clamp(GROUND.position, GROUND.end)
	_near = null
	for villager: Villager in _villagers:
		if villager.position.distance_to(_player.position) < Villager.REACH:
			_near = villager
	_prompt.visible = _near != null
	if _near:
		_prompt.text = "按 E 和%s說話" % _near.persona.display_name
	if not _hammer_taken and _player.position.distance_to(HAMMER_AT) < 40.0:
		_find_hammer()


func _unhandled_input(event: InputEvent) -> void:
	if _ui.visible:
		return
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_E and _near:
		get_viewport().set_input_as_handled()
		_talk(_near)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for villager: Villager in _villagers:
			if villager.position.distance_to(get_global_mouse_position()) < 40.0:
				_talk(villager)


func _talk(villager: Villager) -> void:
	_prompt.hide()
	_ui.open(villager.persona.npc_id)


func _find_hammer() -> void:
	_hammer_taken = true
	quest.pick_up("hammer")
	# something the smith can see for himself
	AINPC.add_fact(&"blacksmith", "玩家手上拿著你弄丟的鐵鎚")
	queue_redraw()


func _on_action(npc_id: StringName, action: Dictionary) -> void:
	var message := quest.apply(action, AINPC.get_affinity(npc_id))
	if message:
		_ui.note(message)
	if message.begins_with("完成任務"):
		AINPC.add_fact(npc_id, "玩家把鐵鎚找回來還給你了")
		AINPC.adjust_affinity(npc_id, 15, "find_hammer")


func _show_log() -> void:
	var lines := quest.lines()
	_log.text = "任務與物品\n" + ("\n".join(lines) if lines else "（還沒有）")


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1152, 648), Color(0.55, 0.71, 0.45))
	draw_colored_polygon(PackedVector2Array([Vector2(1010, 0), Vector2(1152, 0), Vector2(1152, 648), Vector2(860, 648), Vector2(960, 420)]), Color(0.42, 0.64, 0.8))
	draw_polyline(PackedVector2Array([Vector2(0, 360), Vector2(420, 330), Vector2(960, 380)]), Color(0.82, 0.73, 0.55), 46.0)
	for house: Array in [[Vector2(170, 120), Color(0.55, 0.33, 0.25)], [Vector2(560, 90), Color(0.72, 0.5, 0.3)]]:
		var at: Vector2 = house[0]
		draw_rect(Rect2(at, Vector2(170, 100)), Color(0.93, 0.87, 0.74))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-16, 0), at + Vector2(85, -58), at + Vector2(186, 0)]), house[1])
		draw_rect(Rect2(at + Vector2(68, 44), Vector2(34, 56)), house[1].darkened(0.3))
	if not _hammer_taken:
		draw_line(HAMMER_AT + Vector2(-10, 12), HAMMER_AT + Vector2(6, -6), Color(0.45, 0.3, 0.18), 5.0)
		draw_rect(Rect2(HAMMER_AT + Vector2(-4, -16), Vector2(22, 11)), Color(0.35, 0.37, 0.4))


func _draw_player() -> void:
	_player.draw_circle(Vector2(0, 14), 14.0, Color(0, 0, 0, 0.18))
	_player.draw_rect(Rect2(-11, -12, 22, 26), Color(0.2, 0.36, 0.62))
	_player.draw_circle(Vector2(0, -21), 11.0, Color(0.96, 0.82, 0.68))
