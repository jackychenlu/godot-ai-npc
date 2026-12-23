extends "../test_case.gd"

var memory := AINPCMemoryStore.new()


func before() -> void:
	memory.directory = scratch()


func after() -> void:
	remove_scratch()


## A store that has to read the files again.
func reopened() -> AINPCMemoryStore:
	var other := AINPCMemoryStore.new()
	other.directory = scratch()
	return other


func write(text: String) -> void:
	DirAccess.make_dir_recursive_absolute(scratch())
	var file := FileAccess.open(memory.path_of(&"smith"), FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_there_and_back() -> void:
	memory.state_of(&"smith", 35)
	memory.add_turn(&"smith", "你好", "嗯")
	memory.add_fact(&"smith", "玩家叫阿哲")
	memory.set_flag(&"smith", "met", true)
	memory.apply_summary(&"smith", "見過面", ["喜歡劍"], 0)
	ok(memory.save(&"smith"))
	var state := reopened().state_of(&"smith")
	eq(state.affinity, 35)
	eq(state.summary, "見過面")
	eq(state.facts.map(func(f: Dictionary) -> String: return f.text), ["玩家叫阿哲", "喜歡劍"])
	eq(state.recent_turns.map(func(t: Dictionary) -> String: return t.role + t.text), ["player你好", "npc嗯"])
	eq(state.flags, {"met": true})
	eq(Array(DirAccess.get_files_at(scratch())), ["smith.json"])


func test_broken_file_is_set_aside() -> void:
	write("{\"affinity\": 9")
	eq(memory.state_of(&"smith", 20).affinity, 20)
	ok(FileAccess.file_exists(memory.path_of(&"smith") + ".bak"))
	ok(memory.save(&"smith"))


func test_an_earlier_backup_is_kept() -> void:
	write("first")
	memory.state_of(&"smith")
	memory.directory = memory.directory
	write("second")
	memory.state_of(&"smith")
	eq(FileAccess.get_file_as_string(memory.path_of(&"smith") + ".bak"), "first")
	eq(FileAccess.get_file_as_string(memory.path_of(&"smith") + ".bak2"), "second")


func test_file_without_a_version_is_read() -> void:
	write("{\"affinity\": 55, \"summary\": \"認識玩家\"}")
	var state := memory.state_of(&"smith")
	eq([state.affinity, state.summary, state.version], [55, "認識玩家", 1])
	ok(not FileAccess.file_exists(memory.path_of(&"smith") + ".bak"))


func test_file_of_a_newer_version_is_set_aside() -> void:
	write("{\"version\": 99, \"affinity\": 90}")
	eq(memory.state_of(&"smith", 20).affinity, 20)
	ok(FileAccess.file_exists(memory.path_of(&"smith") + ".bak"))


func test_missing_and_wrong_fields() -> void:
	write("{\"affinity\": 500, \"facts\": [1, {\"text\": \"a\\nb\"}, {}], \"flags\": {\"a\": 1, \"b\": [1]}, \"recent_turns\": [{\"role\": \"system\", \"text\": \"x\"}, {\"role\": \"npc\", \"text\": \"y\"}]}")
	var state := memory.state_of(&"smith")
	eq(state.affinity, 100)
	eq(state.summary, "")
	eq(state.version, 1)
	eq(state.facts.map(func(f: Dictionary) -> String: return f.text), ["a b"])
	eq(state.flags.keys(), ["a"])
	eq(state.recent_turns.size(), 1)


func test_facts() -> void:
	ok(memory.add_fact(&"smith", "甲"))
	ok(not memory.add_fact(&"smith", " 甲 "))
	ok(not memory.add_fact(&"smith", ""))
	for i in 60:
		memory.add_fact(&"smith", "事實 %d" % i)
	var facts: Array = memory.state_of(&"smith").facts
	eq(facts.size(), 50)
	eq(facts[0].text, "事實 10")
	memory.add_fact(&"smith", "長".repeat(500))
	eq(facts[-1].text.length(), 120)


func test_summary_replaces_the_oldest_turns() -> void:
	for i in 3:
		memory.add_turn(&"smith", "問 %d" % i, "答 %d" % i)
	memory.apply_summary(&"smith", "摘".repeat(2000), [5, "新"], 4)
	var state := memory.state_of(&"smith")
	eq(state.recent_turns[0].text, "問 2")
	eq(state.summary.length(), 800)
	eq(state.facts.size(), 1)


func test_revision_follows_what_is_known() -> void:
	var seen := [memory.revision_of(&"smith")]
	for change: Callable in [
		memory.add_fact.bind(&"smith", "甲"), memory.set_flag.bind(&"smith", "a", 1),
		memory.apply_summary.bind(&"smith", "x", [], 0), memory.clear.bind(&"smith"),
	]:
		change.call()
		ok(not memory.revision_of(&"smith") in seen)
		seen.append(memory.revision_of(&"smith"))
	memory.add_fact(&"smith", "甲")
	var now := memory.revision_of(&"smith")
	memory.add_fact(&"smith", "甲")
	memory.add_turn(&"smith", "a", "b")
	eq(memory.revision_of(&"smith"), now)


func test_clear() -> void:
	memory.add_fact(&"smith", "甲")
	memory.save(&"smith")
	memory.clear(&"smith")
	eq(memory.state_of(&"smith").facts, [])
	ok(not FileAccess.file_exists(memory.path_of(&"smith")))


func test_ids_cannot_leave_the_folder() -> void:
	for id: String in ["../x", "a/b", "A", "", "a.b", "a\n"]:
		ok(not NPCPersona.is_valid_id(id), id)
	ok(NPCPersona.is_valid_id("village_chief2"))


func test_affinity_limits_and_levels() -> void:
	var affinity := AINPCAffinitySystem.new(memory)
	var changes := record(affinity.affinity_changed)
	var levels := record(affinity.affinity_level_changed)
	memory.state_of(&"smith", 19)
	eq(affinity.adjust(&"smith", 1), 20)
	eq(affinity.adjust(&"smith", 5), 25)
	eq(affinity.adjust(&"smith", 9999), 100)
	eq(affinity.adjust(&"smith", 1), 100)
	eq(affinity.adjust(&"smith", -9999), 0)
	eq(changes, [[&"smith", 19, 20], [&"smith", 20, 25], [&"smith", 25, 100], [&"smith", 100, 0]])
	eq(levels, [[&"smith", "stranger", "acquaintance"], [&"smith", "acquaintance", "close"], [&"smith", "close", "stranger"]])
	eq(memory.state_of(&"smith").affinity, 0)


func test_thresholds() -> void:
	var expected := {0: "stranger", 19: "stranger", 20: "acquaintance", 39: "acquaintance", 40: "friendly", 59: "friendly",
		60: "trusted", 79: "trusted", 80: "close", 100: "close"}
	for value: int in expected:
		eq(AINPCAffinitySystem.level_for(value), expected[value], str(value))
		ok(AINPCPromptBuilder.LEVEL_GUIDES.has(expected[value]))
	eq(AINPCAffinitySystem.level_name(60), "信任")
