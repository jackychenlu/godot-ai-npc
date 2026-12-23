class_name AINPCResponseCache
extends RefCounted
## Answers given before, kept in memory only. Off by default.
##
## The key contains the affinity level and the revision of the NPC's memory, so an NPC that has learned something
## does not repeat an old answer. The recent conversation is not part of it.

## Replies with other actions are not kept: a cached one would hand out the item again, or not at all.
const REPEATABLE: Array[String] = ["adjust_affinity", "open_shop"]

var enabled := false
var ttl_sec := 600.0
var max_entries := 128
## Seconds, replaceable in tests.
var clock: Callable = func() -> float: return Time.get_ticks_msec() / 1000.0

# Dictionaries keep their order, so the first entry is the one not used for the longest time
var _entries := {}


static func key_for(npc_id: StringName, player_text: String, level: String, revision: int) -> String:
	return JSON.stringify([npc_id, player_text.to_lower().replace(" ", ""), level, revision])


## { reply, actions } or an empty Dictionary.
func find(key: String) -> Dictionary:
	if not enabled or not _entries.has(key):
		return {}
	var entry: Dictionary = _entries[key]
	_entries.erase(key)
	if clock.call() - entry.at > ttl_sec:
		return {}
	_entries[key] = entry
	return {"reply": entry.reply, "actions": entry.actions.duplicate(true)}


func store(key: String, reply: String, actions: Array) -> void:
	if not enabled or max_entries < 1:
		return
	if actions.any(func(a: Dictionary) -> bool: return not a.type in REPEATABLE):
		return
	_entries.erase(key)
	while _entries.size() >= max_entries:
		_entries.erase(_entries.keys()[0])
	_entries[key] = {"reply": reply, "actions": actions.duplicate(true), "at": clock.call()}


func clear() -> void:
	_entries.clear()


func size() -> int:
	return _entries.size()
