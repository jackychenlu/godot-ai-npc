class_name AINPCDialogueManager
extends Node
## Runs one turn of a conversation from the player's words to the executed actions.
##
## Whatever goes wrong, the caller gets a result with a line to show. Only a turn the player cancelled has none.

signal action_executed(npc_id: StringName, action: Dictionary)
signal action_rejected(npc_id: StringName, action: Dictionary, reason: String)
signal fallback_used(npc_id: StringName, reason: String)
signal dialogue_started(npc_id: StringName)
signal dialogue_finished(npc_id: StringName, result: Dictionary)

const Log := preload("log.gd")
const GENERIC_LINES: Array[String] = ["……（對方一時沒有回應）", "……（對方好像在想別的事）", "……（對方搖搖頭，沒有說話）"]
const SUMMARY_TEMPERATURE := 0.3
const SUMMARY_MAX_TOKENS := 300

var config: LLMConfig
var memory := AINPCMemoryStore.new()
var affinity := AINPCAffinitySystem.new(memory)
var actions := AINPCActionRegistry.new()
var cache := AINPCResponseCache.new()

## Turns kept word for word. One turn is one line of the player and one of the NPC.
var short_term_turns := 12
## When this many more turns have piled up, they are summarised together. Doing it on every turn would double the cost.
var summary_batch_turns := 6
var max_player_input_chars := 500
## Requests at the same time over all NPCs, not counting summaries.
var max_concurrent_requests := 2
## Makes the client of one request. Replace it to use another transport, or a fake one in tests.
var client_factory: Callable = func() -> LLMClient: return LLMClient.new()

var _personas := {}
# npc_id -> LLMClient of the running turn
var _active := {}
var _summarizing := {}
var _last_lines := {}


func register_persona(persona: NPCPersona) -> bool:
	if persona == null or not NPCPersona.is_valid_id(persona.npc_id):
		Log.error("npc_id 只能用英文小寫、數字和底線：%s" % ("" if persona == null else str(persona.npc_id)))
		return false
	if _personas.has(persona.npc_id):
		Log.error("npc_id 重複：%s" % persona.npc_id)
		return false
	_personas[persona.npc_id] = persona
	memory.state_of(persona.npc_id, persona.initial_affinity)
	return true


func persona_of(npc_id: StringName) -> NPCPersona:
	return _personas.get(npc_id)


func is_busy(npc_id: StringName) -> bool:
	return _active.has(npc_id)


func chat(npc_id: StringName, player_text: String) -> Dictionary:
	return await _turn(npc_id, player_text, null)


func chat_stream(npc_id: StringName, player_text: String) -> AINPCChatStream:
	var stream := AINPCChatStream.new()
	# the caller connects its signals before anything can happen
	_start_stream.call_deferred(npc_id, player_text, stream)
	return stream


func cancel(npc_id: StringName) -> void:
	if _active.has(npc_id):
		_active[npc_id].cancel()


## Writes the older turns into the long-term summary now. Returns whether that worked.
func summarize(npc_id: StringName) -> bool:
	var turns: int = memory.state_of(npc_id).recent_turns.size() if _personas.has(npc_id) else 0
	return await _summarize(npc_id, turns)


## A line that needs no model: "greeting", "idle", "farewell" or "error".
func line_for(npc_id: StringName, kind: String) -> String:
	var persona := persona_of(npc_id)
	var pool: Array[String] = []
	if persona:
		pool.assign(persona.get(kind + "_lines"))
	if pool.is_empty():
		pool = GENERIC_LINES
	var last: Variant = _last_lines.get(npc_id)
	var fresh := pool.filter(func(line: String) -> bool: return line != last)
	var line: String = (fresh if fresh else pool).pick_random()
	_last_lines[npc_id] = line
	return line


func _start_stream(npc_id: StringName, player_text: String, stream: AINPCChatStream) -> void:
	stream.result = await _turn(npc_id, player_text, stream)
	stream._on_cancel = Callable()
	stream.finished.emit(stream.result)


func _turn(npc_id: StringName, player_text: String, stream: AINPCChatStream) -> Dictionary:
	dialogue_started.emit(npc_id)
	var result := await _answer(npc_id, player_text, stream)
	dialogue_finished.emit(npc_id, result)
	return result


func _answer(npc_id: StringName, player_text: String, stream: AINPCChatStream) -> Dictionary:
	var persona := persona_of(npc_id)
	if config == null:
		Log.error("還沒有呼叫 setup()")
		return _fallback(npc_id, "not_configured")
	if persona == null:
		Log.error("沒有這個 NPC：%s" % npc_id)
		return _fallback(npc_id, "unknown_npc")
	var said := AINPCPromptBuilder.clean_input(player_text, max_player_input_chars)
	if said.is_empty():
		return _fallback(npc_id, "empty_input", "idle")
	if is_busy(npc_id):
		return _fallback(npc_id, "busy", "idle")

	var key := AINPCResponseCache.key_for(npc_id, said, affinity.level_of(npc_id), memory.revision_of(npc_id))
	var known := cache.find(key)
	if known:
		if stream:
			stream.token_received.emit(known.reply)
		return _accept(persona, said, known.reply, known.actions, "cache")
	if _active.size() >= max_concurrent_requests:
		return _fallback(npc_id, "busy", "idle")

	var allowed := actions.allowed_for(persona)
	var messages := AINPCPromptBuilder.build(
		persona, memory.state_of(npc_id), actions.describe(allowed), said, stream != null
	)
	var client: LLMClient = client_factory.call()
	add_child(client)
	_active[npc_id] = client
	var answer := {}
	if stream:
		if stream._cancelled:
			answer = {"ok": false, "text": "", "usage": {}, "error_code": "cancelled"}
		else:
			stream._on_cancel = client.cancel
			client.stream_token.connect(_show_token.bind(stream, {"raw": "", "shown": ""}))
			answer = await client.complete_stream(config, messages)
	else:
		answer = await client.complete(config, messages)
	_active.erase(npc_id)
	client.queue_free()

	if answer.error_code == "cancelled":
		return _result(npc_id, false, "", "", "cancelled")
	if not answer.ok:
		# what the player has already read stays; it is not a complete answer, so it changes nothing
		var partial := AINPCResponseParser.visible_part(answer.text, true)
		if stream and partial:
			return _result(npc_id, true, partial, "llm", answer.error_code)
		return _fallback(npc_id, answer.error_code)
	var parsed := AINPCResponseParser.parse_stream(answer.text) if stream else AINPCResponseParser.parse(answer.text)
	if parsed.reply.is_empty():
		return _fallback(npc_id, "invalid_response")
	if not parsed.parse_ok:
		Log.warn("%s 的回覆不符合格式，只顯示台詞，不執行動作" % npc_id)
	var result := _accept(persona, said, parsed.reply, parsed.actions, "llm")
	result.usage = answer.usage
	if parsed.parse_ok:
		cache.store(key, parsed.reply, result.actions)
	return result


## Emits what is new and may be shown. [param so_far] keeps its content between the calls.
func _show_token(token: String, stream: AINPCChatStream, so_far: Dictionary) -> void:
	so_far.raw += token
	var visible := AINPCResponseParser.visible_part(so_far.raw, false)
	if visible.length() > so_far.shown.length():
		stream.token_received.emit(visible.substr(so_far.shown.length()))
		so_far.shown = visible


## A usable answer: remember it, then do what the NPC decided.
func _accept(persona: NPCPersona, said: String, reply: String, requested: Array, source: String) -> Dictionary:
	var npc_id := persona.npc_id
	memory.add_turn(npc_id, said, reply)
	var checked := actions.check(requested, actions.allowed_for(persona))
	var done: Array[Dictionary] = []
	var refused: Array[Dictionary] = checked.rejected
	for action: Dictionary in checked.accepted:
		# asking the same question again must not raise the affinity again
		if source == "cache" and action.type == "adjust_affinity":
			continue
		if _execute(npc_id, action):
			done.append(action)
			action_executed.emit(npc_id, action)
		else:
			refused.append({"action": action, "reason": "refused_by_handler"})
	for item in refused:
		Log.info("%s 的動作被拒絕（%s）" % [npc_id, item.reason])
		action_rejected.emit(npc_id, item.action, item.reason)
	memory.save(npc_id)
	if memory.state_of(npc_id).recent_turns.size() >= (short_term_turns + summary_batch_turns) * 2:
		_summarize(npc_id, summary_batch_turns * 2)
	var result := _result(npc_id, true, reply, source, "")
	result.actions = done
	result.rejected_actions = refused
	return result


func _execute(npc_id: StringName, action: Dictionary) -> bool:
	match action.type:
		"adjust_affinity":
			affinity.adjust(npc_id, action.delta)
		"remember_fact":
			memory.add_fact(npc_id, action.text)
		"set_flag":
			memory.set_flag(npc_id, action.key, action.value)
		_:
			var handler := actions.handler_of(action.type)
			if handler.is_valid():
				var answer: Variant = handler.call(action)
				return not (answer is bool and not answer)
	return true


func _summarize(npc_id: StringName, message_count: int) -> bool:
	var persona := persona_of(npc_id)
	if config == null or persona == null or message_count == 0 or _summarizing.has(npc_id):
		return false
	var state := memory.state_of(npc_id)
	var cooler: LLMConfig = config.duplicate()
	cooler.temperature = SUMMARY_TEMPERATURE
	cooler.max_tokens = SUMMARY_MAX_TOKENS
	var client: LLMClient = client_factory.call()
	add_child(client)
	_summarizing[npc_id] = client
	var turns: Array = state.recent_turns.slice(0, message_count)
	var answer := await client.complete(cooler, AINPCPromptBuilder.build_summary(persona, state.summary, turns))
	_summarizing.erase(npc_id)
	client.queue_free()

	var data := _summary_in(answer.text) if answer.ok else {}
	# the memory may have been cleared in the meantime
	var current := is_same(memory.state_of(npc_id), state)
	if data and current:
		memory.apply_summary(npc_id, data.summary, data.facts, message_count)
	elif current:
		Log.warn("%s 的記憶摘要沒有更新，下次再試" % npc_id)
		# without a summary for a long time the oldest turns are dropped, or the prompt would grow without end
		var most := (short_term_turns + summary_batch_turns * 3) * 2
		if state.recent_turns.size() > most:
			state.recent_turns = state.recent_turns.slice(-most)
	if current:
		memory.save(npc_id)
	return current and not data.is_empty()


static func _summary_in(text: String) -> Dictionary:
	text = AINPCResponseParser.without_thinking(text)
	var json := JSON.new()
	if json.parse(text.substr(text.find("{"), text.rfind("}") - text.find("{") + 1)) != OK or not json.data is Dictionary:
		return {}
	if not json.data.get("summary") is String or json.data.summary.strip_edges().is_empty():
		return {}
	var facts: Variant = json.data.get("new_facts")
	return {"summary": json.data.summary, "facts": facts if facts is Array else []}


func _fallback(npc_id: StringName, reason: String, kind := "error") -> Dictionary:
	fallback_used.emit(npc_id, reason)
	return _result(npc_id, true, line_for(npc_id, kind), "fallback", reason)


func _result(npc_id: StringName, ok: bool, reply: String, source: String, error: String) -> Dictionary:
	var value := affinity.value_of(npc_id) if _personas.has(npc_id) else 0
	return {
		"ok": ok,
		"reply": reply,
		"actions": [],
		"rejected_actions": [],
		"affinity": value,
		"affinity_level": AINPCAffinitySystem.level_for(value),
		"source": source,
		"error": error,
		"usage": {},
	}
