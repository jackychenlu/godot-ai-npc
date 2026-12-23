class_name DialogueUI
extends PanelContainer
## The conversation window. Shows the line while it is being written.

signal closed

var npc_id: StringName
var _stream: AINPCChatStream

@onready var _name: Label = %Name
@onready var _affinity: ProgressBar = %Affinity
@onready var _level: Label = %Level
@onready var _line: RichTextLabel = %Line
@onready var _hint: Label = %Hint
@onready var _input: LineEdit = %Input
@onready var _send: Button = %Send
@onready var _stop: Button = %Stop


func _ready() -> void:
	hide()
	_send.pressed.connect(_say)
	_input.text_submitted.connect(func(_text: String) -> void: _say())
	_stop.pressed.connect(func() -> void: AINPC.cancel(npc_id))
	(%Close as Button).pressed.connect(close)
	AINPC.fallback_used.connect(_on_fallback)
	AINPC.affinity_changed.connect(func(id: StringName, _old: int, _new: int) -> void:
		if id == npc_id:
			_show_affinity())


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open(id: StringName) -> void:
	npc_id = id
	_name.text = AINPC.dialogue.persona_of(id).display_name
	_line.text = AINPC.get_line(id, "greeting")
	_hint.text = ""
	_show_affinity()
	_set_waiting(false)
	show()


func close() -> void:
	AINPC.cancel(npc_id)
	hide()
	closed.emit()


func note(text: String) -> void:
	_hint.text = text


func _say() -> void:
	var text := _input.text.strip_edges()
	if text.is_empty() or _stream != null:
		return
	_input.clear()
	_hint.text = ""
	_line.text = "……"
	_set_waiting(true)
	var stream := AINPC.chat_stream(npc_id, text)
	_stream = stream
	var fresh := [true]
	stream.token_received.connect(func(token: String) -> void:
		if fresh[0]:
			_line.text = ""
			fresh[0] = false
		_line.text += token)
	var result: Dictionary = await stream.finished
	_stream = null
	if result.error == "cancelled":
		_line.text += "（被打斷了）"
	else:
		_line.text = result.reply
	_set_waiting(false)


func _set_waiting(waiting: bool) -> void:
	_send.disabled = waiting
	_stop.visible = waiting
	_input.editable = not waiting
	if not waiting:
		_input.grab_focus.call_deferred()


func _show_affinity() -> void:
	var value := AINPC.get_affinity(npc_id)
	_affinity.value = value
	_level.text = "%s %d" % [AINPCAffinitySystem.level_name(value), value]


func _on_fallback(id: StringName, reason: String) -> void:
	if id != npc_id:
		return
	match reason:
		"connection_failed", "timeout":
			_hint.text = "連不上模型。請先啟動 Ollama 或 LM Studio，再試一次。"
		"http_4xx":
			_hint.text = "模型伺服器拒絕了請求。請檢查模型名稱和 API key。"
		"missing_api_key":
			_hint.text = "沒有設定 API key 的環境變數。"
		"busy", "empty_input":
			pass
		_:
			_hint.text = "模型沒有給出可用的回答（%s）。" % reason
