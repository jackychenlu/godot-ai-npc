extends "../test_case.gd"

const FakeServer := preload("../fake_server.gd")
const MESSAGES := [{"role": "user", "content": "你好"}]
const WHOLE := "{\"choices\": [{\"message\": {\"content\": \"嗯。\"}}], \"usage\": {\"total_tokens\": 7}}"

var server := FakeServer.new()
var client := LLMClient.new()
var config := LLMConfig.new()


func before() -> void:
	add_child(server)
	add_child(client)
	client.retry_delay_sec = 0.01
	config.base_url = "http://127.0.0.1:%d/v1/" % server.port
	config.timeout_sec = 5.0


func after() -> void:
	OS.unset_environment("AINPC_TEST_KEY")


func test_whole_answer() -> void:
	server.answers = [{"chunks": [WHOLE.left(20), WHOLE.substr(20)], "frames": 2}]
	var got := await client.complete(config, MESSAGES)
	ok(got.ok, str(got))
	eq(got.text, "嗯。")
	eq(got.usage, {"total_tokens": 7.0})
	var request := server.requests[0]
	ok(request.begins_with("POST /v1/chat/completions HTTP/1.1"), request)
	ok(not "Authorization" in request)
	var body: Dictionary = JSON.parse_string(request.get_slice("\r\n\r\n", 1))
	eq(body.keys(), ["max_tokens", "messages", "model", "stream", "temperature"])
	eq(body.stream, false)


func test_key_is_sent_but_never_logged() -> void:
	OS.set_environment("AINPC_TEST_KEY", "made-up-key")
	config.api_key_env = "AINPC_TEST_KEY"
	config.extra_headers = {"X-Title": "game", "X-Bad": "a\r\nEvil: 1"}
	server.answers = [{"status": 401, "chunks": ["{\"error\": \"bad key made-up-key\"}"]}]
	var got := await client.complete(config, MESSAGES)
	eq(got.error_code, "http_4xx")
	eq(got.http_status, 401)
	ok("Authorization: Bearer made-up-key" in server.requests[0] and "X-Title: game" in server.requests[0])
	ok(not "Evil" in server.requests[0])
	eq(server.requests.size(), 1)


func test_missing_key_sends_nothing() -> void:
	config.api_key_env = "AINPC_TEST_KEY"
	eq((await client.complete(config, MESSAGES)).error_code, "missing_api_key")
	eq(server.requests.size(), 0)


func test_retries() -> void:
	server.answers = [{"status": 503}, {"status": 429}, {"chunks": [WHOLE]}]
	ok((await client.complete(config, MESSAGES)).ok)
	eq(server.requests.size(), 3)
	for status: Array in [[500, "http_5xx"], [429, "rate_limited"]]:
		server.requests.clear()
		server.answers = [{"status": status[0]}, {"status": status[0]}, {"status": status[0]}, {"chunks": [WHOLE]}]
		eq((await client.complete(config, MESSAGES)).error_code, status[1])
		eq(server.requests.size(), 3)


func test_no_retry_for_wrong_requests() -> void:
	server.answers = [{"status": 404}, {"chunks": [WHOLE]}]
	eq((await client.complete(config, MESSAGES)).error_code, "http_4xx")
	eq(server.requests.size(), 1)
	server.answers = [{"status": 302, "headers": ["Location: http://example.com/"]}]
	eq((await client.complete(config, MESSAGES)).error_code, "invalid_response")


func test_answers_that_make_no_sense() -> void:
	for body: String in ["", "<html>", "{}", "[]", "{\"choices\": []}", "{\"choices\": [5]}", "{\"choices\": [{\"message\": {\"content\": null}}]}"]:
		server.answers = [{"chunks": [body] if body else []}]
		eq((await client.complete(config, MESSAGES)).error_code, "invalid_response", body)


func test_nobody_is_listening() -> void:
	config.max_retries = 1
	config.base_url = "http://127.0.0.1:9/v1"
	eq((await client.complete(config, MESSAGES)).error_code, "connection_failed")
	server.answers = [{"drop": true}, {"drop": true}]
	config.base_url = "http://127.0.0.1:%d/v1" % server.port
	eq((await client.complete(config, MESSAGES)).error_code, "connection_failed")


func test_timeouts() -> void:
	config.timeout_sec = 0.2
	config.stream_idle_timeout_sec = 0.2
	server.answers = [{"hang": true}]
	eq((await client.complete(config, MESSAGES)).error_code, "timeout")
	server.answers = [{"chunks": ["data: {\"choices\":[{\"delta\":{\"content\":\"鐵\"}}]}\n\n"], "hang": true}]
	var got := await client.complete_stream(config, MESSAGES)
	eq(got.error_code, "timeout")
	eq(got.text, "鐵")
	eq(server.requests.size(), 2)


## Cut into single bytes, so also in the middle of characters.
func test_stream() -> void:
	var tokens := record(client.stream_token)
	var finished := record(client.stream_finished)
	var chunks := []
	for byte in fixture("sse_streams/normal.txt").to_utf8_buffer():
		chunks.append(PackedByteArray([byte]))
	server.answers = [{"chunks": chunks}]
	var got := await client.complete_stream(config, MESSAGES)
	eq(got.text, "鐵鎚不見了。")
	eq(tokens, [["鐵鎚"], ["不見了。"]])
	eq(got.usage.total_tokens, 15.0)
	eq(finished.size(), 1)
	ok("\"stream\":true" in server.requests[0] and "include_usage" in server.requests[0])
	config.stream_usage = false
	server.answers = [{"chunks": [fixture("sse_streams/normal.txt")]}]
	await client.complete_stream(config, MESSAGES)
	ok(not "stream_options" in server.requests[1])


func test_stream_that_breaks_is_not_repeated() -> void:
	var failed := record(client.stream_failed)
	server.answers = [{"chunks": [fixture("sse_streams/broken_off.txt")]}, {"chunks": [WHOLE]}]
	var got := await client.complete_stream(config, MESSAGES)
	eq(got.error_code, "connection_failed")
	eq(got.text, "鐵鎚在")
	eq(server.requests.size(), 1)
	eq(failed.size(), 1)
	server.answers = [{"chunks": [fixture("sse_streams/server_error.txt")]}]
	eq((await client.complete_stream(config, MESSAGES)).error_code, "invalid_response")


func test_server_that_does_not_stream() -> void:
	var tokens := record(client.stream_token)
	server.answers = [{"chunks": [WHOLE]}]
	eq((await client.complete_stream(config, MESSAGES)).text, "嗯。")
	eq(tokens, [["嗯。"]])


func test_cancel() -> void:
	var tokens := record(client.stream_token)
	server.answers = [{"chunks": ["data: {\"choices\":[{\"delta\":{\"content\":\"鐵\"}}]}\n\n"], "hang": true}, {"chunks": [WHOLE]}]
	client.stream_token.connect(func(_t: String) -> void: client.cancel(), CONNECT_ONE_SHOT)
	eq((await client.complete_stream(config, MESSAGES)).error_code, "cancelled")
	eq(tokens.size(), 1)
	ok((await client.complete(config, MESSAGES)).ok, "usable again")


func test_one_request_at_a_time() -> void:
	server.answers = [{"chunks": [WHOLE], "frames": 5}]
	var first := [null]
	var run := func() -> void: first[0] = await client.complete(config, MESSAGES)
	run.call()
	eq((await client.complete(config, MESSAGES)).error_code, "busy")
	while first[0] == null:
		await get_tree().process_frame
	ok(first[0].ok)


func test_addresses() -> void:
	var expected := {
		"http://127.0.0.1:11434/v1": ["127.0.0.1", 11434, "/v1/chat/completions", false],
		"https://api.example.com/v1/": ["api.example.com", 443, "/v1/chat/completions", true],
		" http://[::1]:1234 ": ["::1", 1234, "/chat/completions", false],
		"http://host": ["host", 80, "/chat/completions", false],
	}
	for url: String in expected:
		config.base_url = url
		var to := config.endpoint()
		eq([to.host, to.port, to.path, to.tls], expected[url], url)
	for url: String in ["", "127.0.0.1", "ftp://a", "http://", "http://a:99999", "http://user:pw@host/v1", "http://a b"]:
		config.base_url = url
		eq((await client.complete(config, MESSAGES)).error_code, "not_configured", url)
	config.base_url = "http://192.168.0.2:1234"
	ok(config.is_exposed())
	config.base_url = "http://localhost:1234"
	ok(not config.is_exposed())
	for preset: String in ["ollama", "lm_studio", "cloud_example"]:
		ok(not (load("res://addons/godot_ai_npc/presets/%s.tres" % preset) as LLMConfig).is_exposed(), preset)


func test_warning_about_plain_http() -> void:
	config.base_url = "http://192.168.0.2:1234"
	client._warn_when_exposed(config, false)
	eq(client._warned_url, config.base_url)
	config.base_url = "http://127.0.0.1:1234"
	client._warn_when_exposed(config, true)
	eq(client._warned_url, "http://192.168.0.2:1234")


func test_settings() -> void:
	config.temperature = 9.0
	config.max_tokens = 0
	eq([config.temperature, config.max_tokens], [2.0, 1])
	config.model = " "
	ok("model" in config.problem())


func test_presets() -> void:
	for name in DirAccess.get_files_at("res://addons/godot_ai_npc/presets"):
		var preset: LLMConfig = load("res://addons/godot_ai_npc/presets/" + name)
		eq(preset.problem(), "", name)
