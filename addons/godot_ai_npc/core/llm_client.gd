class_name LLMClient
extends Node
## Sends one chat request at a time and reads the answer, whole or as a stream.
##
## Knows nothing about NPCs. Must be inside the scene tree. For parallel requests use several clients.

signal stream_token(token: String)
signal stream_finished(full_text: String, usage: Dictionary)
signal stream_failed(error_code: String, detail: String)

const Log := preload("log.gd")
const RETRYABLE: Array[String] = ["connection_failed", "rate_limited", "http_5xx"]
const MAX_BODY_BYTES := 4 * 1024 * 1024

## Seconds before the first retry; doubles each time.
var retry_delay_sec := 0.5

var _busy := false
var _cancelled := false
var _warned_url := ""


## Returns { ok, text, usage, error_code, http_status, detail }.
func complete(config: LLMConfig, messages: Array) -> Dictionary:
	return await _run(config, messages, false)


## The same, and emits [signal stream_token] for every new piece of text, then [signal stream_finished] or
## [signal stream_failed]. When it fails half way, [code]text[/code] holds what had arrived.
func complete_stream(config: LLMConfig, messages: Array) -> Dictionary:
	var result := await _run(config, messages, true)
	if result.ok:
		stream_finished.emit(result.text, result.usage)
	else:
		stream_failed.emit(result.error_code, result.detail)
	return result


## Closes the connection. The running call returns with the error code "cancelled" and no more text arrives.
func cancel() -> void:
	_cancelled = _busy


func _exit_tree() -> void:
	cancel()


func _run(config: LLMConfig, messages: Array, stream: bool) -> Dictionary:
	if _busy:
		return _failed("busy", "this client already has a request")
	var problem := config.problem()
	if problem:
		Log.error("LLMConfig: " + problem)
		return _failed("not_configured", problem)
	var key := ""
	if config.api_key_env:
		key = OS.get_environment(config.api_key_env).strip_edges()
		if key.is_empty():
			Log.error("環境變數 %s 沒有設定，無法呼叫模型" % config.api_key_env)
			return _failed("missing_api_key", config.api_key_env)
	_warn_when_exposed(config, not key.is_empty())

	_busy = true
	_cancelled = false
	var request := {
		"model": config.model,
		"messages": messages,
		"temperature": config.temperature,
		"max_tokens": config.max_tokens,
		"stream": stream,
	}
	if stream and config.stream_usage:
		request["stream_options"] = {"include_usage": true}
	var body := JSON.stringify(request)
	var result := {}
	for attempt in config.max_retries + 1:
		result = await _attempt(config, key, body, stream)
		# text the player has already seen must not come a second time
		if result.ok or result.text or not result.error_code in RETRYABLE or attempt == config.max_retries:
			break
		Log.info("%s，重試第 %d 次" % [result.error_code, attempt + 1])
		var pause := retry_delay_sec * pow(2.0, attempt) * randf_range(1.0, 1.25)
		if not await _wait(pause):
			result = _failed("cancelled")
			break
	_busy = false
	if result.ok:
		Log.info("%s 回覆完成，用量 %s" % [config.model, result.usage if result.usage else "未提供"])
	elif result.error_code != "cancelled":
		var detail: String = result.detail
		Log.warn("%s（HTTP %d）%s" % [result.error_code, result.http_status, detail.replace(key, "***") if key else detail])
	return result


## Once for each address, because a conversation is many requests.
func _warn_when_exposed(config: LLMConfig, has_key: bool) -> void:
	if not config.is_exposed() or config.base_url == _warned_url:
		return
	_warned_url = config.base_url
	Log.warn("%s 沒有加密，%s會以明文傳送。請改用 https" % [config.base_url, "API key 和對話內容" if has_key else "對話內容"])


func _wait(seconds: float) -> bool:
	var end := _now() + seconds
	while _now() < end:
		if not await _frame():
			return false
	return true


## False when the request was cancelled or this node has left the tree.
func _frame() -> bool:
	if _cancelled or not is_inside_tree():
		return false
	await get_tree().process_frame
	return not _cancelled


func _attempt(config: LLMConfig, key: String, body: String, stream: bool) -> Dictionary:
	var to := config.endpoint()
	var http := HTTPClient.new()
	http.blocking_mode_enabled = false
	var result := await _exchange(http, to, config, key, body, stream)
	http.close()
	return result


func _exchange(
	http: HTTPClient, to: Dictionary, config: LLMConfig, key: String, body: String, stream: bool
) -> Dictionary:
	var deadline := _now() + config.timeout_sec
	if http.connect_to_host(to.host, to.port, TLSOptions.client() if to.tls else null) != OK:
		return _failed("connection_failed", "%s:%d" % [to.host, to.port])
	while http.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		http.poll()
		if not await _frame():
			return _failed("cancelled")
		if _now() > deadline:
			return _failed("timeout", "connecting")
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		return _failed("connection_failed", "%s:%d" % [to.host, to.port])

	if http.request(HTTPClient.METHOD_POST, to.path, _headers(config, key, stream), body) != OK:
		return _failed("connection_failed", "sending")
	while http.get_status() == HTTPClient.STATUS_REQUESTING:
		http.poll()
		if not await _frame():
			return _failed("cancelled")
		if _now() > deadline:
			return _failed("timeout", "waiting for the answer")
	if not http.has_response():
		return _failed("connection_failed", "closed without an answer")

	var status := http.get_response_code()
	var sse := AINPCSSEParser.new()
	var raw := PackedByteArray()
	while http.get_status() == HTTPClient.STATUS_BODY:
		http.poll()
		var chunk := http.read_response_body_chunk() if http.get_status() == HTTPClient.STATUS_BODY else PackedByteArray()
		if chunk.is_empty():
			if not await _frame():
				return _failed("cancelled")
			if _now() > deadline:
				return _failed("timeout", "the answer stopped", status, sse.text)
			continue
		deadline = _now() + config.stream_idle_timeout_sec
		raw.append_array(chunk)
		if raw.size() > MAX_BODY_BYTES:
			return _failed("invalid_response", "the answer is too long", status, sse.text)
		if stream and status == 200:
			var added := sse.feed(chunk)
			if added:
				stream_token.emit(added)
			if sse.done:
				break
			if _cancelled:
				return _failed("cancelled")
	if status < 200 or status > 299:
		return _failed(_code_for(status), raw.get_string_from_utf8().left(200), status)
	if stream:
		var last := sse.finish()
		if last:
			stream_token.emit(last)
		if sse.events > 0 or sse.done:
			return _streamed(sse, status)
	# a server that does not know streaming answers with the whole message
	return _whole(raw, stream)


func _streamed(sse: AINPCSSEParser, status: int) -> Dictionary:
	if sse.error:
		return _failed("invalid_response", sse.error, status, sse.text)
	if not sse.done and not sse.finish_reason:
		return _failed("connection_failed", "the stream broke off", status, sse.text)
	if sse.text.is_empty():
		return _failed("invalid_response", "the answer is empty", status)
	return _succeeded(sse.text, sse.usage, status)


func _whole(raw: PackedByteArray, stream: bool) -> Dictionary:
	var json := JSON.new()
	var text := ""
	if json.parse(raw.get_string_from_utf8()) == OK and json.data is Dictionary:
		var message: Variant = AINPCSSEParser.first_choice(json.data).get("message")
		if message is Dictionary:
			text = AINPCSSEParser.content_of(message)
	if text.is_empty():
		return _failed("invalid_response", "no choices[0].message.content", 200)
	if stream:
		stream_token.emit(text)
	return _succeeded(text, json.data.usage if json.data.get("usage") is Dictionary else {}, 200)


func _headers(config: LLMConfig, key: String, stream: bool) -> PackedStringArray:
	var headers := PackedStringArray([
		"Content-Type: application/json",
		"Accept: " + ("text/event-stream" if stream else "application/json"),
	])
	if key:
		headers.append("Authorization: Bearer " + key)
	for name: Variant in config.extra_headers:
		var line := "%s: %s" % [name, config.extra_headers[name]]
		if line.contains("\n") or line.contains("\r"):
			Log.warn("extra_headers 的 %s 含有換行，已略過" % str(name).c_escape())
		else:
			headers.append(line)
	return headers


static func _code_for(status: int) -> String:
	if status == 429:
		return "rate_limited"
	if status >= 500:
		return "http_5xx"
	return "http_4xx" if status >= 400 else "invalid_response"


static func _succeeded(text: String, usage: Dictionary, status: int) -> Dictionary:
	return {"ok": true, "text": text, "usage": usage, "error_code": "", "http_status": status, "detail": ""}


static func _failed(code: String, detail := "", status := 0, text := "") -> Dictionary:
	return {"ok": false, "text": text, "usage": {}, "error_code": code, "http_status": status, "detail": detail}


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
