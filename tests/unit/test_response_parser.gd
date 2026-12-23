extends "../test_case.gd"

const P := preload("res://addons/godot_ai_npc/core/response_parser.gd")
const LINE := "鐵鎚？我找了三天了。"


func test_answers_that_can_be_read() -> void:
	for name: String in ["normal", "fenced", "surrounded", "thinking"]:
		var got := P.parse(fixture("llm_responses/%s.txt" % name))
		eq(got.reply, LINE, name)
		eq(got.actions, [{"type": "start_quest", "quest_id": "find_hammer"}], name)
		ok(got.parse_ok, name)


func test_braces_inside_the_line() -> void:
	var got := P.parse(fixture("llm_responses/braces_in_text.txt"))
	eq(got.reply, "他說「{別動}」和 \"}\"。")
	ok(got.parse_ok)


func test_cut_off_answer_keeps_the_line() -> void:
	var got := P.parse(fixture("llm_responses/cut_off.txt"))
	eq(got.reply, "這把劍要三天才打得好，你先\n去河邊")
	eq(got.actions, [])
	ok(not got.parse_ok)


func test_plain_text_is_shown_without_actions() -> void:
	var got := P.parse(fixture("llm_responses/plain_text.txt"))
	eq(got.reply, "今天爐火不錯，要打什麼？")
	ok(not got.parse_ok)


func test_nothing_to_show() -> void:
	for name: String in ["no_reply", "empty_reply"]:
		eq(P.parse(fixture("llm_responses/%s.txt" % name)).reply, "", name)
	for text: String in ["", "   ", "<think>還在想", "{", "```json\n```"]:
		eq(P.parse(text).reply, "", text)


func test_actions_of_the_wrong_type() -> void:
	var got := P.parse(fixture("llm_responses/actions_not_a_list.txt"))
	eq(got.reply, "好。")
	eq(got.actions, [])


func test_long_line_is_cut() -> void:
	eq(P.parse(JSON.stringify({"reply": "啊".repeat(3000)})).reply.length(), P.MAX_REPLY_CHARS)
	eq(P.parse_stream("啊".repeat(3000)).reply.length(), P.MAX_REPLY_CHARS)
	eq(P.visible_part("啊".repeat(3000), false).length(), P.MAX_REPLY_CHARS)


func test_stream_format() -> void:
	var block := "{\"actions\": [{\"type\": \"open_shop\", \"shop_id\": \"a\"}]}"
	var expected := [{"type": "open_shop", "shop_id": "a"}]
	for text: String in [
		"來看看。\n<<ACTIONS>>%s<</ACTIONS>>" % block,
		"來看看。<<ACTIONS>>\n%s" % block,
		"<think>嗯</think>來看看。<<ACTIONS>>[{\"type\": \"open_shop\", \"shop_id\": \"a\"}]<</ACTIONS>>多餘",
		"來看看。<<ACTIONS>>{\"type\": \"open_shop\", \"shop_id\": \"a\"}<</ACTIONS>>",
		"{\"reply\": \"來看看。\", \"actions\": [{\"type\": \"open_shop\", \"shop_id\": \"a\"}]}",
	]:
		var got := P.parse_stream(text)
		eq(got.reply, "來看看。", text)
		eq(got.actions, expected, text)
		ok(got.parse_ok, text)


func test_stream_with_loose_actions() -> void:
	for between: String in ["\n", ", ", ""]:
		var got := P.parse_stream("好。<<ACTIONS>>{\"type\": \"a\"}%s{\"type\": \"b\"}<</ACTIONS>>" % between)
		eq(got.actions, [{"type": "a"}, {"type": "b"}], between)
		ok(got.parse_ok, between)
	ok(not P.parse_stream("好。<<ACTIONS>>{\"other\": 1}<</ACTIONS>>").parse_ok)


func test_stream_without_or_with_a_broken_block() -> void:
	ok(P.parse_stream("你好。").parse_ok)
	var got := P.parse_stream("你好。<<ACTIONS>>{\"actions\": [")
	eq(got.reply, "你好。")
	eq(got.actions, [])
	ok(not got.parse_ok)
	eq(P.parse_stream("<<ACTIONS>>[]<</ACTIONS>>").reply, "")


## Whatever is shown must stay: the text on screen may only grow.
func test_visible_part_only_grows_and_hides_the_rest() -> void:
	for raw: String in [
		"你好，旅人。\n要看看嗎？\n<<ACTIONS>>{\"actions\": []}<</ACTIONS>>",
		"<think>他要買東西 <<ACTIONS>></think>\n\n三個銅板 < 五個 <<銅板。",
		"{\"reply\": \"你好\", \"actions\": []}",
	]:
		var shown := ""
		for length in range(1, raw.length() + 1):
			var now := P.visible_part(raw.left(length), false)
			ok(now.begins_with(shown), "%s then %s" % [shown, now])
			shown = now
		for hidden: String in ["ACTIONS", "think", "actions", "他要"]:
			ok(not shown.contains(hidden), shown)
		var final: String = P.parse_stream(raw).reply
		ok(final.begins_with(shown), final)
		eq(P.visible_part(raw, true), final)
