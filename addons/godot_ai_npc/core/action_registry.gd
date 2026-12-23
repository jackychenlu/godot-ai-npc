class_name AINPCActionRegistry
extends RefCounted
## The whitelist. Whatever a model writes, only registered actions with valid parameters get through.

const MAX_ACTIONS := 4
const MAX_DELTA := 10
const MAX_COUNT := 99
const MAX_TEXT := 200
const MAX_FACT := 120
## Repeating one of these in one reply only gains the player something, so the first one counts.
const ONCE_PER_REPLY: Array[String] = ["adjust_affinity", "start_quest"]

# type -> { validator: Callable, handler: Callable, hint: String }
var _actions := {}


func _init() -> void:
	var id := "英文小寫、數字、底線"
	_define("adjust_affinity", _check_affinity, "{\"type\": \"adjust_affinity\", \"delta\": 整數 -10 到 10，不能是 0}：玩家的話讓你更喜歡或更討厭他")
	_define("start_quest", _check_ids.bind(["quest_id"]), "{\"type\": \"start_quest\", \"quest_id\": \"%s\"}：玩家答應接下任務" % id)
	_define("complete_quest_step", _check_ids.bind(["quest_id", "step_id"]), "{\"type\": \"complete_quest_step\", \"quest_id\": \"%s\", \"step_id\": \"%s\"}：玩家完成任務的一步" % [id, id])
	_define("give_item", _check_item, "{\"type\": \"give_item\", \"item_id\": \"%s\", \"count\": 整數 1 到 99}：你把物品交給玩家" % id)
	_define("take_item", _check_item, "{\"type\": \"take_item\", \"item_id\": \"%s\", \"count\": 整數 1 到 99}：你從玩家收下物品" % id)
	_define("open_shop", _check_ids.bind(["shop_id"]), "{\"type\": \"open_shop\", \"shop_id\": \"%s\"}：玩家想看你賣的東西" % id)
	_define("set_flag", _check_flag, "{\"type\": \"set_flag\", \"key\": \"%s\", \"value\": true、false、數字或短文字}：記下一個狀態" % id)
	_define("remember_fact", _check_fact, "{\"type\": \"remember_fact\", \"text\": \"120 字以內\"}：玩家說了值得記住的事，例如名字")


## Adds an action of your own.
## [param validator] gets the Dictionary the model wrote and returns whether it is acceptable.
## [param handler] gets the same Dictionary after that. If it returns false, the action counts as rejected.
## [param hint] is how the model learns that the action exists: its JSON form and when to use it.
## Returns false when the name is taken or invalid.
func register(type: String, validator: Callable, handler: Callable, hint := "") -> bool:
	if _actions.has(type) or not _is_id(type) or not validator.is_valid() or not handler.is_valid():
		return false
	_actions[type] = {"validator": validator, "handler": handler, "hint": hint if hint else "{\"type\": \"%s\"}" % type}
	return true


func has(type: String) -> bool:
	return _actions.has(type)


func handler_of(type: String) -> Callable:
	return _actions[type].handler


## The actions a persona may use. Names that are not registered are left out.
func allowed_for(persona: NPCPersona) -> Array[String]:
	var allowed: Array[String] = []
	for type: String in _actions:
		if persona.allowed_actions.is_empty() or type in persona.allowed_actions:
			allowed.append(type)
	return allowed


## One line per action for the prompt.
func describe(types: Array[String]) -> PackedStringArray:
	var lines := PackedStringArray()
	for type in types:
		lines.append("- " + str(_actions[type].hint))
	return lines


## Sorts what the model asked for into { accepted: Array, rejected: Array of { action, reason } }.
## Accepted actions hold only the known parameters, with whole numbers as int.
func check(requested: Array, allowed: Array[String]) -> Dictionary:
	var accepted: Array[Dictionary] = []
	var rejected: Array[Dictionary] = []
	var seen := {}
	for item: Variant in requested:
		var action: Dictionary = item if item is Dictionary else {"not_an_action": str(item).left(50)}
		var type := str(action.get("type", ""))
		var reason := ""
		var clean := {}
		if not _actions.has(type):
			reason = "unknown_type"
		elif not type in allowed:
			reason = "not_allowed"
		elif accepted.size() >= MAX_ACTIONS:
			reason = "too_many"
		else:
			clean = _validated(type, action)
			var once := type + str(clean.get("quest_id", ""))
			if clean.is_empty():
				reason = "invalid_parameters"
			elif type in ONCE_PER_REPLY and seen.has(once):
				reason = "duplicate"
			else:
				seen[once] = true
		if reason:
			rejected.append({"action": action, "reason": reason})
		else:
			accepted.append(clean)
	return {"accepted": accepted, "rejected": rejected}


## The cleaned action, or an empty Dictionary.
func _validated(type: String, action: Dictionary) -> Dictionary:
	var answer: Variant = _actions[type].validator.call(action)
	if answer is Dictionary:
		if not answer.is_empty():
			answer["type"] = type
		return answer
	return action.duplicate(true) if answer is bool and answer else {}


func _define(type: String, validator: Callable, hint: String) -> void:
	_actions[type] = {"validator": validator, "handler": Callable(), "hint": hint}


# The checks of the built-in actions return the cleaned parameters, or {} to refuse.

static func _check_affinity(a: Dictionary) -> Dictionary:
	var delta: Variant = _whole(a.get("delta"))
	return {"delta": delta} if delta != null and delta != 0 and absi(delta) <= MAX_DELTA else {}


static func _check_ids(a: Dictionary, names: Array) -> Dictionary:
	var clean := {}
	for name: String in names:
		if not a.get(name) is String or not _is_id(a[name]):
			return {}
		clean[name] = a[name]
	return clean


static func _check_item(a: Dictionary) -> Dictionary:
	var clean := _check_ids(a, ["item_id"])
	var count: Variant = _whole(a.get("count"))
	if clean.is_empty() or count == null or count < 1 or count > MAX_COUNT:
		return {}
	clean["count"] = count
	return clean


static func _check_flag(a: Dictionary) -> Dictionary:
	var clean := _check_ids(a, ["key"])
	var value: Variant = a.get("value")
	if clean.is_empty() or not is_flag_value(value):
		return {}
	clean["value"] = value if _whole(value) == null else _whole(value)
	return clean


static func _check_fact(a: Dictionary) -> Dictionary:
	var text: Variant = a.get("text")
	if not text is String:
		return {}
	text = AINPCMemoryStore.one_line(text)
	return {"text": text} if text.length() >= 1 and text.length() <= MAX_FACT else {}


static func is_flag_value(value: Variant) -> bool:
	if value is String:
		return value.length() <= MAX_TEXT
	return value is bool or value is int or (value is float and is_finite(value))


## JSON has only floats, so 5.0 is a whole number and "5" is not.
static func _whole(value: Variant) -> Variant:
	if value is int:
		return value
	return int(value) if value is float and is_finite(value) and value == floorf(value) and absf(value) < 1e15 else null


static func _is_id(text: String) -> bool:
	return RegEx.create_from_string("\\A[a-z0-9_]{1,64}\\z").search(text) != null
