extends SceneTree
## Runs every test_* method of the scripts in tests/unit. See tests/README.md.

const DIR := "res://tests/unit/"


func _initialize() -> void:
	var only := OS.get_cmdline_user_args()
	var watcher := Watcher.new()
	OS.add_logger(watcher)
	await process_frame
	var passed := 0
	var failed := 0
	for file in DirAccess.get_files_at(DIR):
		if not file.begins_with("test_") or not file.ends_with(".gd"):
			continue
		if only and not Array(only).any(func(word: String) -> bool: return file.contains(word)):
			continue
		var script: GDScript = load(DIR + file)
		if script == null or not script.can_instantiate():
			print("FAIL  %s does not load" % file)
			failed += 1
			continue
		for method in script.get_script_method_list():
			if not method.name.begins_with("test_"):
				continue
			var test: Node = script.new()
			root.add_child(test)
			watcher.start()
			await test.before()
			await test.call(method.name)
			await test.after()
			test.log = watcher.lines()
			var problems: Array = test.failures + watcher.script_errors()
			if test.checks == 0:
				problems.append("nothing was checked")
			test.queue_free()
			if problems.is_empty():
				passed += 1
			else:
				failed += 1
				print("FAIL  %s %s" % [file, method.name])
				for problem: String in problems:
					print("      " + problem)
	print("%d passed, %d failed" % [passed, failed])
	OS.remove_logger(watcher)
	quit(1 if failed > 0 or passed == 0 else 0)


## GDScript has no exceptions: a method that hits an error simply ends. Without this it would count as passed.
class Watcher extends Logger:
	var _lock := Mutex.new()
	var _lines: Array[String] = []
	var _errors: Array[String] = []

	func start() -> void:
		_lock.lock()
		_lines.clear()
		_errors.clear()
		_lock.unlock()

	func lines() -> Array[String]:
		_lock.lock()
		var copy := _lines.duplicate()
		_lock.unlock()
		return copy

	func script_errors() -> Array[String]:
		_lock.lock()
		var copy := _errors.duplicate()
		_lock.unlock()
		return copy

	func _log_message(message: String, _error: bool) -> void:
		_lock.lock()
		_lines.append(message)
		_lock.unlock()

	func _log_error(
		_function: String, file: String, line: int, code: String, rationale: String, _notify: bool,
		error_type: int, _backtraces: Array[ScriptBacktrace]
	) -> void:
		var text := rationale if rationale else code
		_lock.lock()
		_lines.append(text)
		# errors and warnings the addon reports on purpose carry its prefix
		if error_type == ERROR_TYPE_SCRIPT or (error_type == ERROR_TYPE_ERROR and not text.begins_with("[godot-ai-npc]")):
			_errors.append("%s:%d %s" % [file, line, text])
		_lock.unlock()
