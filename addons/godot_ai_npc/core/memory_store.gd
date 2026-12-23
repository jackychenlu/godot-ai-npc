class_name AINPCMemoryStore
extends RefCounted
## What each NPC remembers, one JSON file per NPC. Does not use the network: summaries are written by
## [AINPCDialogueManager] and handed in.
##
## The Dictionary from [method state_of] is the only copy of an NPC's state; affinity lives in it too.

const Log := preload("log.gd")
const VERSION := 1
const MAX_FACTS := 50
const MAX_FACT_CHARS := 120
const MAX_SUMMARY_CHARS := 800
const MAX_TURN_CHARS := 1000

## Where the files are. Change it before the first conversation, for example per save slot.
var directory := "user://godot_ai_npc/memory":
	set(value):
		directory = value.rstrip("/")
		_states.clear()
		_revisions.clear()

var _states := {}
# goes up when something the NPC knows changes; part of the cache key
var _revisions := {}


## The state of an NPC, loaded on first use.
func state_of(npc_id: StringName, initial_affinity := 20) -> Dictionary:
	if not _states.has(npc_id):
		_states[npc_id] = _load(npc_id, initial_affinity)
	return _states[npc_id]


func revision_of(npc_id: StringName) -> int:
	return _revisions.get(npc_id, 0)


func add_turn(npc_id: StringName, player_text: String, npc_text: String) -> void:
	var state := state_of(npc_id)
	for turn: Array in [["player", player_text], ["npc", npc_text]]:
		state.recent_turns.append({"role": turn[0], "text": str(turn[1]).left(MAX_TURN_CHARS), "at": _time()})


## Returns false for an empty text and for a fact that is already known.
func add_fact(npc_id: StringName, text: String, source := "dialogue") -> bool:
	text = one_line(text).left(MAX_FACT_CHARS)
	var facts: Array = state_of(npc_id).facts
	if text.is_empty() or facts.any(func(f: Dictionary) -> bool: return f.text == text):
		return false
	facts.append({"text": text, "learned_at": _time(), "source": source})
	while facts.size() > MAX_FACTS:
		facts.pop_front()
	_changed(npc_id)
	return true


func set_flag(npc_id: StringName, key: String, value: Variant) -> void:
	var flags: Dictionary = state_of(npc_id).flags
	if not flags.has(key) or typeof(flags[key]) != typeof(value) or flags[key] != value:
		flags[key] = value
		_changed(npc_id)


## Replaces the oldest [param used_messages] messages with a new summary.
func apply_summary(npc_id: StringName, summary: String, new_facts: Array, used_messages: int) -> void:
	var state := state_of(npc_id)
	state.summary = one_line(summary).left(MAX_SUMMARY_CHARS)
	state.recent_turns = state.recent_turns.slice(used_messages)
	for fact: Variant in new_facts.slice(0, 10):
		if fact is String:
			add_fact(npc_id, fact, "summary")
	_changed(npc_id)


func save(npc_id: StringName) -> bool:
	var state := state_of(npc_id)
	state.updated_at = _time()
	var path := path_of(npc_id)
	DirAccess.make_dir_recursive_absolute(directory)
	# written beside the real file first: a crash in the middle leaves the old memory intact
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		Log.error("無法寫入 %s：%s" % [path, error_string(FileAccess.get_open_error())])
		return false
	var written := file.store_string(JSON.stringify(state, "  "))
	file.close()
	if not written or DirAccess.rename_absolute(path + ".tmp", path) != OK:
		Log.error("無法儲存 %s" % path)
		return false
	return true


## Forgets everything, on disk too.
func clear(npc_id: StringName) -> void:
	_states.erase(npc_id)
	_changed(npc_id)
	if FileAccess.file_exists(path_of(npc_id)):
		DirAccess.remove_absolute(path_of(npc_id))


func path_of(npc_id: StringName) -> String:
	return "%s/%s.json" % [directory, npc_id]


## Text from players and models goes into the prompt later, so it must not bring its own lines or control characters.
static func one_line(text: String) -> String:
	var out := ""
	for c in text:
		out += " " if c.unicode_at(0) < 32 or c.unicode_at(0) == 127 else c
	return RegEx.create_from_string("\\s+").sub(out, " ", true).strip_edges()


func _changed(npc_id: StringName) -> void:
	_revisions[npc_id] = revision_of(npc_id) + 1


static func _time() -> String:
	return Time.get_datetime_string_from_system()


static func _blank(npc_id: StringName, initial_affinity: int) -> Dictionary:
	return {
		"version": VERSION,
		"npc_id": str(npc_id),
		"affinity": clampi(initial_affinity, 0, 100),
		"summary": "",
		"facts": [],
		"recent_turns": [],
		"flags": {},
		"updated_at": _time(),
	}


func _load(npc_id: StringName, initial_affinity: int) -> Dictionary:
	var blank := _blank(npc_id, initial_affinity)
	var path := path_of(npc_id)
	if not NPCPersona.is_valid_id(npc_id) or not FileAccess.file_exists(path):
		return blank
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return _set_aside(path, blank, "內容損毀")
	var stored: Dictionary = json.data
	if stored.get("version") is float and stored.version > VERSION:
		return _set_aside(path, blank, "由較新的版本寫成")
	return _sound(stored, blank)


func _set_aside(path: String, blank: Dictionary, why: String) -> Dictionary:
	var backup := path + ".bak"
	var count := 1
	# an earlier backup may be the better one
	while FileAccess.file_exists(backup):
		count += 1
		backup = "%s.bak%d" % [path, count]
	DirAccess.rename_absolute(path, backup)
	Log.warn("%s %s，已改名為 %s，從空白記憶開始" % [path, why, backup.get_file()])
	return blank


## The stored state with every field present and of the right type. The file can be edited by hand, and older
## versions may lack fields.
static func _sound(stored: Dictionary, blank: Dictionary) -> Dictionary:
	var state := blank
	if stored.get("affinity") is float:
		state.affinity = clampi(int(stored.affinity), 0, 100)
	if stored.get("summary") is String:
		state.summary = one_line(stored.summary).left(MAX_SUMMARY_CHARS)
	if stored.get("facts") is Array:
		for fact: Variant in stored.facts.slice(-MAX_FACTS):
			if fact is Dictionary and fact.get("text") is String:
				state.facts.append({
					"text": one_line(fact.text).left(MAX_FACT_CHARS),
					"learned_at": str(fact.get("learned_at", "")),
					"source": str(fact.get("source", "")),
				})
	if stored.get("recent_turns") is Array:
		for turn: Variant in stored.recent_turns:
			if turn is Dictionary and turn.get("text") is String and turn.get("role") in ["player", "npc"]:
				state.recent_turns.append({
					"role": turn.role, "text": turn.text.left(MAX_TURN_CHARS), "at": str(turn.get("at", "")),
				})
	if stored.get("flags") is Dictionary:
		for key: String in stored.flags:
			if AINPCActionRegistry.is_flag_value(stored.flags[key]):
				state.flags[key] = stored.flags[key]
	return state
