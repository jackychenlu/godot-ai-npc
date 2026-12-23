extends RefCounted
## One prefix for every message, so they can be filtered.

const PREFIX := "[godot-ai-npc] "

## Prints requests, token usage and rejected actions. Never keys, prompts or what the player typed.
static var debug := false


static func info(text: String) -> void:
	if debug:
		print(PREFIX + text)


static func warn(text: String) -> void:
	push_warning(PREFIX + text)


static func error(text: String) -> void:
	push_error(PREFIX + text)
