class_name AINPCResponseParser
extends RefCounted
## Turns what the model wrote into a line and a list of actions. Pure functions.
##
## Returns { reply, actions, parse_ok }. An empty reply means nothing usable was found. The actions are only what
## the model asked for: [AINPCActionRegistry] decides which of them are allowed.

const MAX_REPLY_CHARS := 1000
const ACTIONS_OPEN := "<<ACTIONS>>"
const ACTIONS_CLOSE := "<</ACTIONS>>"
const THINK_OPEN := "<think>"
const THINK_CLOSE := "</think>"


## An answer to the normal prompt, which asks for one JSON object.
static func parse(raw: String) -> Dictionary:
	var text := without_thinking(raw).strip_edges()
	var start := text.find("{")
	while start >= 0:
		var end := _object_end(text, start)
		if end < 0:
			break
		var data: Variant = _json(text.substr(start, end - start + 1))
		if data is Dictionary and data.get("reply") is String:
			var actions: Variant = data.get("actions")
			return _result(data.reply, actions if actions is Array else [], true)
		start = text.find("{", start + 1)
	return _repair(text)


## An answer to the streaming prompt: the line as plain text, then the actions in a block of their own.
static func parse_stream(raw: String) -> Dictionary:
	var text := without_thinking(raw).strip_edges()
	var at := text.find(ACTIONS_OPEN)
	if at < 0:
		# small models sometimes answer with JSON anyway
		return parse(text) if _looks_like_json(text) else _result(text, [], not text.is_empty())
	var block := text.substr(at + ACTIONS_OPEN.length()).get_slice(ACTIONS_CLOSE, 0).strip_edges()
	var reply := text.left(at)
	if _looks_like_json(reply):
		reply = parse(reply).reply
	var data: Variant = _json(block)
	if data is Array:
		return _result(reply, data, true)
	# also a single action, or several one after another without a list around them
	var actions := []
	var understood := false
	var start := block.find("{")
	while start >= 0:
		var end := _object_end(block, start)
		if end < 0:
			break
		var object: Variant = _json(block.substr(start, end - start + 1))
		if object is Dictionary and object.get("actions") is Array:
			actions.append_array(object.actions)
			understood = true
		elif object is Dictionary and object.has("type"):
			actions.append(object)
			understood = true
		start = block.find("{", end + 1)
	return _result(reply, actions, understood)


## The part of an unfinished stream that can already be shown: no thinking, no action block, and nothing that might
## be the beginning of one.
static func visible_part(raw: String, finished: bool) -> String:
	var text := without_thinking(raw).strip_edges(true, finished)
	if _looks_like_json(text):
		return parse_stream(raw).reply if finished else ""
	var at := text.find(ACTIONS_OPEN)
	if at >= 0:
		return text.left(at).strip_edges(false, true).left(MAX_REPLY_CHARS)
	if not finished:
		for mark: String in [ACTIONS_OPEN, THINK_OPEN]:
			for length in range(mini(mark.length() - 1, text.length()), 0, -1):
				if text.ends_with(mark.left(length)):
					text = text.left(-length)
					break
		# a line break before the block would otherwise be shown and then taken back
		text = text.strip_edges(false, true)
	return text.left(MAX_REPLY_CHARS)


## Reasoning models write their thoughts first. An unfinished thought hides everything after it.
static func without_thinking(text: String) -> String:
	while true:
		var start := text.find(THINK_OPEN)
		if start < 0:
			return text
		var end := text.find(THINK_CLOSE, start)
		if end < 0:
			return text.left(start)
		text = text.left(start) + text.substr(end + THINK_CLOSE.length())
	return text


static func _result(reply: String, actions: Array, parse_ok: bool) -> Dictionary:
	reply = reply.strip_edges().left(MAX_REPLY_CHARS)
	return {"reply": reply, "actions": actions, "parse_ok": parse_ok and not reply.is_empty()}


static func _json(text: String) -> Variant:
	# not JSON.parse_string: it prints an error for every broken answer
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


static func _looks_like_json(text: String) -> bool:
	return text.begins_with("{") or text.begins_with("```")


## The brace that closes the one at start, ignoring braces inside strings. -1 when it never closes.
static func _object_end(text: String, start: int) -> int:
	var depth := 0
	var quoted := false
	var i := start
	while i < text.length():
		match text[i]:
			"\\":
				i += 1 if quoted else 0
			"\"":
				quoted = not quoted
			"{":
				depth += 0 if quoted else 1
			"}":
				depth -= 0 if quoted else 1
				if depth == 0:
					return i
		i += 1
	return -1


## No complete object. The line is often still there, for example when the answer was cut off at max_tokens.
static func _repair(text: String) -> Dictionary:
	var found := RegEx.create_from_string("\"reply\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)").search(text)
	if found:
		var reply: Variant = _json("\"%s\"" % found.get_string(1).replace("\n", "\\n"))
		return _result(reply if reply is String else found.get_string(1), [], false)
	if _looks_like_json(text):
		return _result("", [], false)
	return _result(text, [], false)
