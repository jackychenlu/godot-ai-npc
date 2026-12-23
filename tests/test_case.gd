extends Node
## Base of all tests.

var checks := 0
var failures: Array[String] = []
var log: Array[String] = []


func before() -> void:
	pass


func after() -> void:
	pass


func eq(got: Variant, expected: Variant, about := "") -> void:
	# Dictionaries from JSON hold floats where the expected value has whole numbers
	ok((typeof(got) == typeof(expected) and got == expected) or str(got) == str(expected) and (typeof(got) == typeof(expected) or typeof(got) in [TYPE_STRING, TYPE_STRING_NAME]),
		"%s: got %s, expected %s" % [about, got, expected])


func ok(condition: bool, about := "") -> void:
	checks += 1
	if not condition:
		var at: Dictionary = {}
		for frame: Dictionary in get_stack():
			if not frame.source.ends_with("test_case.gd"):
				at = frame
				break
		failures.append("%s (line %s)" % [about, at.get("line", "?")])


func fixture(path: String) -> String:
	var text := FileAccess.get_file_as_string("res://tests/fixtures/" + path)
	ok(not text.is_empty(), "missing fixture " + path)
	return text


## Everything a signal sends, one Array of arguments per emission.
func record(source: Signal) -> Array:
	var seen := []
	source.connect(func(...args: Array) -> void: seen.append(args))
	return seen


func persona(id := "smith") -> NPCPersona:
	var p := NPCPersona.new()
	p.npc_id = id
	p.display_name = "老陳"
	p.role = "村莊鐵匠"
	p.error_lines = ["爐火太吵了", "你說什麼？"]
	p.idle_lines = ["忙著呢"]
	return p


## A folder of its own for every test.
func scratch() -> String:
	return "user://tests/%d_%d" % [OS.get_process_id(), get_instance_id()]


func remove_scratch() -> void:
	if not DirAccess.dir_exists_absolute(scratch()):
		return
	for file in DirAccess.get_files_at(scratch()):
		DirAccess.remove_absolute(scratch().path_join(file))
	DirAccess.remove_absolute(scratch())
