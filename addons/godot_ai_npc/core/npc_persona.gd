class_name NPCPersona
extends Resource
## Who an NPC is, what it knows, and what it says when the model cannot answer.

@export_group("Identity")
## Unique, only a-z, 0-9 and _. The memory file is named after it, so do not change it later.
@export var npc_id: StringName = &""
@export var display_name: String = ""
## For example "village blacksmith".
@export var role: String = ""
@export_multiline var personality: String = ""
@export_multiline var speech_style: String = ""
@export_multiline var background: String = ""

@export_group("Knowledge")
## Things the NPC tells anyone who asks.
@export var knowledge: PackedStringArray = []
## Things told only under a condition. Write the condition into the text.
## The model decides whether it is met; for anything that must not leak, see [member locked_secrets].
@export var secrets: PackedStringArray = []
## Affinity (0-100) as key, an array of texts as value. The model does not see a text before the affinity is reached,
## so no trick can make it tell.
@export var locked_secrets: Dictionary[int, PackedStringArray] = {}
@export var forbidden_topics: PackedStringArray = []

@export_group("Relationship")
@export_range(0, 100) var initial_affinity: int = 20
## The actions this NPC may use. Empty: every registered action. It can only narrow the list, never add to it.
@export var allowed_actions: PackedStringArray = []
## Which ids to use and when, for example "start_quest with find_hammer when the player offers to help".
## Without this the model cannot know the ids of your quests, items and shops.
@export var action_notes: PackedStringArray = []

@export_group("Lines without a model")
@export var greeting_lines: PackedStringArray = []
## Used when the NPC is busy or the player said nothing.
@export var idle_lines: PackedStringArray = []
@export var farewell_lines: PackedStringArray = []
## Used when the model cannot be reached or its answer cannot be used.
@export var error_lines: PackedStringArray = []


static func is_valid_id(id: String) -> bool:
	return RegEx.create_from_string("\\A[a-z0-9_]{1,64}\\z").search(id) != null
