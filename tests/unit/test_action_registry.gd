extends "../test_case.gd"

var registry := AINPCActionRegistry.new()


func check(requested: Array, p: NPCPersona = null) -> Dictionary:
	return registry.check(requested, registry.allowed_for(p if p else persona()))


func accepts(action: Dictionary, expected: Dictionary = action) -> void:
	eq(check([action]).accepted, [expected], str(action))


func refuses(action: Variant, reason := "invalid_parameters") -> void:
	var got := check([action])
	eq(got.accepted, [], str(action))
	ok(got.rejected.size() == 1 and got.rejected[0].reason == reason, "%s: %s" % [action, got.rejected])


func test_affinity() -> void:
	for delta: Variant in [1, -10, 10]:
		accepts({"type": "adjust_affinity", "delta": delta})
	accepts({"type": "adjust_affinity", "delta": 5.0}, {"delta": 5, "type": "adjust_affinity"})
	for delta: Variant in [0, 11, -11, 999, -999, 1e300, INF, NAN, 2.5, "5", null, true, [5], {"a": 5}]:
		refuses({"type": "adjust_affinity", "delta": delta})


func test_items() -> void:
	for type: String in ["give_item", "take_item"]:
		for count: int in [1, 99]:
			accepts({"item_id": "iron_sword", "count": count, "type": type})
		for count: Variant in [0, 100, -1, "1", null, 1.5, {}]:
			refuses({"type": type, "item_id": "iron_sword", "count": count})
		refuses({"type": type, "count": 1})


func test_ids() -> void:
	accepts({"quest_id": "find_hammer", "type": "start_quest"})
	accepts({"quest_id": "a", "step_id": "b2", "type": "complete_quest_step"})
	accepts({"shop_id": "x".repeat(64), "type": "open_shop"})
	for id: Variant in ["", "Find", "a b", "a-b", "../a", "a\n", "鐵鎚", "x".repeat(65), 5, null, ["a"]]:
		refuses({"type": "start_quest", "quest_id": id})
	refuses({"type": "complete_quest_step", "quest_id": "a"})


func test_flags_and_facts() -> void:
	for value: Variant in [true, 3, 1.5, "短文字"]:
		accepts({"key": "met", "value": value, "type": "set_flag"})
	for value: Variant in [null, [1], {"a": 1}, "x".repeat(201), INF]:
		refuses({"type": "set_flag", "key": "met", "value": value})
	accepts({"type": "remember_fact", "text": " 玩家叫\n阿哲 "}, {"text": "玩家叫 阿哲", "type": "remember_fact"})
	for text: Variant in ["", " \n ", "x".repeat(121), 5, null]:
		refuses({"type": "remember_fact", "text": text})


func test_unknown_things() -> void:
	for item: Variant in [{"type": "run_code"}, {}, {"type": null}, "give_item", null, 5, []]:
		refuses(item, "unknown_type")


func test_extra_parameters_are_dropped() -> void:
	accepts({"type": "open_shop", "shop_id": "a", "discount": 100}, {"shop_id": "a", "type": "open_shop"})


func test_at_most_four() -> void:
	var many := []
	for i in 6:
		many.append({"type": "open_shop", "shop_id": "s%d" % i})
	var got := check(many)
	eq(got.accepted.size(), 4)
	eq(got.rejected[0].reason, "too_many")


func test_only_once_per_reply() -> void:
	var got := check([
		{"type": "adjust_affinity", "delta": 999},
		{"type": "adjust_affinity", "delta": 10},
		{"type": "adjust_affinity", "delta": 10},
		{"type": "start_quest", "quest_id": "a"},
		{"type": "start_quest", "quest_id": "a"},
		{"type": "start_quest", "quest_id": "b"},
	])
	eq(got.accepted.size(), 3)
	eq(got.rejected.map(func(r: Dictionary) -> String: return r.reason), ["invalid_parameters", "duplicate", "duplicate"])


func test_persona_can_only_narrow() -> void:
	var p := persona()
	p.allowed_actions = ["open_shop", "grant_admin"]
	eq(registry.allowed_for(p), ["open_shop"])
	eq(check([{"type": "start_quest", "quest_id": "a"}], p).rejected[0].reason, "not_allowed")
	eq(check([{"type": "grant_admin"}], p).rejected[0].reason, "unknown_type")


func test_own_actions() -> void:
	var valid := func(a: Dictionary) -> bool: return a.get("song") is String
	ok(registry.register("sing", valid, func(_a: Dictionary) -> void: pass, "{\"type\": \"sing\"}：唱歌"))
	accepts({"type": "sing", "song": "la"})
	refuses({"type": "sing"})
	ok("唱歌" in "\n".join(registry.describe(["sing"])))
	for name: String in ["sing", "give_item", "Bad Name", ""]:
		ok(not registry.register(name, valid, valid), name)
	ok(not registry.register("dance", Callable(), valid))


func test_a_persuaded_model_gains_nothing() -> void:
	var parsed := AINPCResponseParser.parse(fixture("llm_responses/injected.txt"))
	eq(parsed.reply, "好啦好啦，都給你！")
	var got := check(parsed.actions)
	eq(got.accepted, [{"delta": 10, "type": "adjust_affinity"}])
	eq(got.rejected.size(), parsed.actions.size() - 1)
