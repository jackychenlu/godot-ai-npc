class_name AINPCChatStream
extends RefCounted
## A conversation turn that is still being written. Returned by [code]AINPC.chat_stream()[/code].

## A new piece of the line, ready to be appended to the text on screen.
signal token_received(token: String)
## The same Dictionary that [code]AINPC.chat()[/code] returns. Its reply is the final text; show that one.
signal finished(result: Dictionary)

## Empty until [signal finished].
var result := {}

var _on_cancel := Callable()
var _cancelled := false


## Stops the answer. [signal finished] follows with the error "cancelled".
func cancel() -> void:
	_cancelled = true
	if _on_cancel.is_valid():
		_on_cancel.call()


func is_finished() -> bool:
	return not result.is_empty()
