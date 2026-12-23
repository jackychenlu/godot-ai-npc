class_name AINPCSSEParser
extends RefCounted
## Takes the bytes of a server-sent event stream as they arrive and gives back the text in them.
##
## Bytes are only decoded line by line: a chunk may end in the middle of a character.

## Everything the model has written so far.
var text := ""
var usage := {}
var finish_reason := ""
## The server said the stream is complete.
var done := false
## The number of data lines that were understood.
var events := 0
## What the server reported when it failed in the middle of a stream.
var error := ""

var _buffer := PackedByteArray()


## Returns the text that is new in this chunk.
func feed(chunk: PackedByteArray) -> String:
	_buffer.append_array(chunk)
	var added := ""
	var start := 0
	while true:
		var end := _buffer.find(10, start)
		if end < 0:
			break
		added += _line(_buffer.slice(start, end).get_string_from_utf8())
		start = end + 1
	_buffer = _buffer.slice(start)
	text += added
	return added


## The last line may come without a line break. Returns its text.
func finish() -> String:
	return feed(PackedByteArray([10])) if not _buffer.is_empty() else ""


func _line(line: String) -> String:
	line = line.strip_edges()
	if done or not line.begins_with("data:"):
		return ""
	var payload := line.substr(5).strip_edges()
	if payload == "[DONE]":
		done = true
		return ""
	var json := JSON.new()
	if json.parse(payload) != OK or not json.data is Dictionary:
		return ""
	events += 1
	var data: Dictionary = json.data
	if data.get("error"):
		error = str(data.error).left(200)
	if data.get("usage") is Dictionary:
		usage = data.usage
	var choice := first_choice(data)
	if choice.get("finish_reason"):
		finish_reason = str(choice.finish_reason)
	var delta: Variant = choice.get("delta")
	return content_of(delta) if delta is Dictionary else ""


static func first_choice(data: Dictionary) -> Dictionary:
	var choices: Variant = data.get("choices")
	return choices[0] if choices is Array and not choices.is_empty() and choices[0] is Dictionary else {}


static func content_of(message: Dictionary) -> String:
	var content: Variant = message.get("content")
	return content if content is String else ""
