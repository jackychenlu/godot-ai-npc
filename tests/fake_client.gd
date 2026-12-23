extends LLMClient
## Answers from a list instead of the network, and keeps what it was asked.

## Shared by all clients of one test: { answers: Array, asked: Array, delay_frames: int }.
var script_: Dictionary


func complete(config: LLMConfig, messages: Array) -> Dictionary:
	return await _answer(config, messages, false)


func complete_stream(config: LLMConfig, messages: Array) -> Dictionary:
	return await _answer(config, messages, true)


func _answer(config: LLMConfig, messages: Array, stream: bool) -> Dictionary:
	script_.asked.append({"messages": messages, "temperature": config.temperature, "max_tokens": config.max_tokens, "stream": stream})
	_busy = true
	_cancelled = false
	var next: Variant = script_.answers.pop_front() if script_.answers else "{\"reply\": \"嗯。\", \"actions\": []}"
	for i in int(script_.get("delay_frames", 1)):
		if not await _frame():
			return _failed("cancelled")
	if next is Dictionary:
		if stream and next.get("text"):
			stream_token.emit(next.text)
		return _failed(next.error, "", 0, next.get("text", ""))
	if stream:
		for i in range(0, next.length(), 3):
			stream_token.emit(next.substr(i, 3))
			if not await _frame():
				return _failed("cancelled")
	return _succeeded(next, {"total_tokens": 42}, 200)
