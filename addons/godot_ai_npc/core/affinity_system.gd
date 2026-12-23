class_name AINPCAffinitySystem
extends RefCounted
## How much an NPC likes the player, 0 to 100. The number itself is kept in the memory of the NPC.

signal affinity_changed(npc_id: StringName, old_value: int, new_value: int)
signal affinity_level_changed(npc_id: StringName, old_level: String, new_level: String)

## The lowest affinity of each level, highest first.
const LEVELS: Array[Dictionary] = [
	{"id": "close", "from": 80, "name": "摯友"},
	{"id": "trusted", "from": 60, "name": "信任"},
	{"id": "friendly", "from": 40, "name": "友善"},
	{"id": "acquaintance", "from": 20, "name": "認識"},
	{"id": "stranger", "from": 0, "name": "陌生"},
]

var _memory: AINPCMemoryStore


func _init(memory: AINPCMemoryStore) -> void:
	_memory = memory


func value_of(npc_id: StringName) -> int:
	return _memory.state_of(npc_id).affinity


func level_of(npc_id: StringName) -> String:
	return level_for(value_of(npc_id))


## Returns the new affinity. Stays between 0 and 100.
func adjust(npc_id: StringName, delta: int) -> int:
	var state := _memory.state_of(npc_id)
	var old: int = state.affinity
	var new := clampi(old + clampi(delta, -100, 100), 0, 100)
	if new != old:
		state.affinity = new
		affinity_changed.emit(npc_id, old, new)
		if level_for(old) != level_for(new):
			affinity_level_changed.emit(npc_id, level_for(old), level_for(new))
	return new


static func level_for(value: int) -> String:
	return _level(value).id


## The name to show, for example 友善.
static func level_name(value: int) -> String:
	return _level(value).name


static func _level(value: int) -> Dictionary:
	for level in LEVELS:
		if value >= level.from:
			return level
	return LEVELS[-1]
