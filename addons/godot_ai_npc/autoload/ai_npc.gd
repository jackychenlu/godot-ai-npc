extends Node
## The AINPC singleton: everything a game needs, put together.
##
## Only passes calls on. To run several independent sets of NPCs, or none globally, use
## [AINPCDialogueManager] directly.

signal action_executed(npc_id: StringName, action: Dictionary)
## For debugging. Reasons: unknown_type, not_allowed, invalid_parameters, too_many, duplicate, refused_by_handler.
signal action_rejected(npc_id: StringName, action: Dictionary, reason: String)
signal affinity_changed(npc_id: StringName, old_value: int, new_value: int)
signal affinity_level_changed(npc_id: StringName, old_level: String, new_level: String)
## The model could not answer and the NPC used a prepared line.
signal fallback_used(npc_id: StringName, reason: String)
signal dialogue_started(npc_id: StringName)
signal dialogue_finished(npc_id: StringName, result: Dictionary)

const Log := preload("../core/log.gd")

## Limits, cache and memory folder are settings of this object. See the API reference.
var dialogue := AINPCDialogueManager.new()

## Prints requests, token usage and rejected actions.
var debug_logging: bool:
	get:
		return Log.debug
	set(value):
		Log.debug = value


func _init() -> void:
	add_child(dialogue)
	dialogue.action_executed.connect(action_executed.emit)
	dialogue.action_rejected.connect(action_rejected.emit)
	dialogue.fallback_used.connect(fallback_used.emit)
	dialogue.dialogue_started.connect(dialogue_started.emit)
	dialogue.dialogue_finished.connect(dialogue_finished.emit)
	dialogue.affinity.affinity_changed.connect(affinity_changed.emit)
	dialogue.affinity.affinity_level_changed.connect(affinity_level_changed.emit)


## Call once before the first conversation.
func setup(config: LLMConfig, personas: Array[NPCPersona]) -> void:
	set_config(config)
	for persona in personas:
		register_persona(persona)


## Returns false when the npc_id is invalid or already in use.
func register_persona(persona: NPCPersona) -> bool:
	return dialogue.register_persona(persona)


## Switches to another model or server, also in the middle of a game.
func set_config(config: LLMConfig) -> void:
	dialogue.config = config
	dialogue.cache.clear()


## Says something to an NPC. Use with [code]await[/code].
## The result has: ok, reply, actions, rejected_actions, affinity, affinity_level, source, error, usage.
func chat(npc_id: StringName, player_text: String) -> Dictionary:
	return await dialogue.chat(npc_id, player_text)


## The same, but the line arrives piece by piece.
func chat_stream(npc_id: StringName, player_text: String) -> AINPCChatStream:
	return dialogue.chat_stream(npc_id, player_text)


## Stops the answer an NPC is working on.
func cancel(npc_id: StringName) -> void:
	dialogue.cancel(npc_id)


func is_busy(npc_id: StringName) -> bool:
	return dialogue.is_busy(npc_id)


## A prepared line, without asking the model. [param kind]: "greeting", "idle", "farewell" or "error".
func get_line(npc_id: StringName, kind := "greeting") -> String:
	return dialogue.line_for(npc_id, kind)


func get_affinity(npc_id: StringName) -> int:
	return dialogue.affinity.value_of(npc_id)


## For events in the game. Returns the new value. [param reason] only goes to the debug log.
func adjust_affinity(npc_id: StringName, delta: int, reason := "") -> int:
	if dialogue.persona_of(npc_id) == null:
		Log.error("沒有這個 NPC：%s" % npc_id)
		return 0
	var value := dialogue.affinity.adjust(npc_id, delta)
	Log.info("%s 好感度 %+d → %d %s" % [npc_id, delta, value, reason])
	dialogue.memory.save(npc_id)
	return value


## A copy: changing it does not change what the NPC remembers.
func get_memory(npc_id: StringName) -> Dictionary:
	return dialogue.memory.state_of(npc_id).duplicate(true)


## Forgets everything, including the affinity.
func clear_memory(npc_id: StringName) -> void:
	dialogue.memory.clear(npc_id)
	var persona := dialogue.persona_of(npc_id)
	if persona:
		dialogue.memory.state_of(npc_id, persona.initial_affinity)


## Lets an NPC know something that happened in the game. At most 120 characters.
func add_fact(npc_id: StringName, text: String) -> void:
	if dialogue.memory.add_fact(npc_id, text, "game"):
		dialogue.memory.save(npc_id)


## Turns the conversation so far into the long-term summary. Costs one request. Happens by itself after many turns.
func summarize_memory(npc_id: StringName) -> bool:
	return await dialogue.summarize(npc_id)


## Adds an action of your own, or returns false when the name is taken. See [method AINPCActionRegistry.register].
func register_action(type: String, validator: Callable, handler: Callable, hint := "") -> bool:
	if dialogue.actions.register(type, validator, handler, hint):
		return true
	Log.warn("動作「%s」沒有註冊：名稱重複或不合格" % type)
	return false
