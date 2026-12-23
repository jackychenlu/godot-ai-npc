class_name QuestStub
extends RefCounted
## The smallest possible quest log and bag, to show where a real game takes over.
##
## The addon only guarantees that an action is well formed. Whether it makes sense now is up to the game,
## so everything is checked again here.

signal changed

const QUESTS := {"find_hammer": {"name": "找回鐵鎚", "steps": {"return_hammer": "hammer"}}}
const ITEMS := {"hammer": "老陳的鐵鎚", "iron_sword": "鐵劍"}
const SHOPS := {"blacksmith_shop": {"name": "打鐵鋪", "affinity": 40}}

# quest_id -> "open" or "done"
var quests := {}
# item_id -> count
var items := {}


## Does what an NPC decided and returns a message for the player, or an empty text when nothing happened.
func apply(action: Dictionary, affinity: int) -> String:
	var message := ""
	match action.type:
		"start_quest":
			if QUESTS.has(action.quest_id) and not quests.has(action.quest_id):
				quests[action.quest_id] = "open"
				message = "接下任務：" + QUESTS[action.quest_id].name
		"complete_quest_step":
			message = _complete(action.quest_id, action.step_id)
		"open_shop":
			if SHOPS.has(action.shop_id) and affinity >= SHOPS[action.shop_id].affinity:
				message = "%s開張：鐵劍 90 元（熟客價）" % SHOPS[action.shop_id].name
	if message:
		changed.emit()
	return message


func pick_up(item_id: String) -> void:
	items[item_id] = items.get(item_id, 0) + 1
	changed.emit()


## Only with the quest taken and the item in the bag, whatever the NPC believes.
func _complete(quest_id: String, step_id: String) -> String:
	if quests.get(quest_id) != "open" or not QUESTS[quest_id].steps.has(step_id):
		return ""
	var needed: String = QUESTS[quest_id].steps[step_id]
	if items.get(needed, 0) < 1:
		return ""
	items.erase(needed)
	quests[quest_id] = "done"
	return "完成任務：" + QUESTS[quest_id].name


func lines() -> PackedStringArray:
	var out := PackedStringArray()
	for id: String in quests:
		out.append(("✓ " if quests[id] == "done" else "• ") + QUESTS[id].name)
	for id: String in items:
		out.append("%s × %d" % [ITEMS.get(id, id), items[id]])
	return out
