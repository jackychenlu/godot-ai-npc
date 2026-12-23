class_name LLMConfig
extends Resource
## Which model to talk to, and the limits of one request.
##
## Works with any server that has an OpenAI-compatible [code]/chat/completions[/code].

const LOCAL_HOSTS: Array[String] = ["localhost", "127.0.0.1", "::1"]

@export_group("Model")
## Up to and including [code]/v1[/code]. A slash at the end does not matter.
@export var base_url: String = "http://127.0.0.1:11434/v1"
@export var model: String = "qwen2.5:7b"
## The NAME of the environment variable that holds the key, never the key itself. Empty: no key is sent.
@export var api_key_env: String = ""

@export_group("Reply")
@export_range(0.0, 2.0, 0.05) var temperature: float = 0.7:
	set(value):
		temperature = clampf(value, 0.0, 2.0)
## Upper limit of tokens in one reply.
@export var max_tokens: int = 400:
	set(value):
		max_tokens = maxi(value, 1)

@export_group("Network")
## Seconds until the first part of the answer. A local model also needs this time to load.
@export var timeout_sec: float = 30.0
## Seconds without anything new while an answer is arriving.
@export var stream_idle_timeout_sec: float = 15.0
## How often to try again after a failed connection, HTTP 429 or HTTP 5xx.
@export_range(0, 5) var max_retries: int = 2
## Asks for the token usage of streamed answers. Turn it off if a server refuses the field stream_options.
@export var stream_usage: bool = true
## Extra HTTP headers some servers ask for. Not for keys: this file is part of your project.
@export var extra_headers: Dictionary = {}


## What is wrong with the settings, or an empty string.
func problem() -> String:
	if model.strip_edges().is_empty():
		return "model is empty"
	if endpoint().is_empty():
		return "base_url must start with http:// or https:// and name a host"
	return ""


## The address in the parts HTTPClient needs: tls, host, port, path. Empty when base_url cannot be used.
func endpoint() -> Dictionary:
	var pattern := RegEx.create_from_string("^(https?)://(\\[[0-9A-Fa-f:.]+\\]|[^/:?#@\\s]+)(?::(\\d{1,5}))?(/[^?#\\s]*)?$")
	var found := pattern.search(base_url.strip_edges())
	if found == null:
		return {}
	var tls := found.get_string(1) == "https"
	var port := found.get_string(3).to_int() if found.get_string(3) else (443 if tls else 80)
	if port < 1 or port > 65535:
		return {}
	return {
		"tls": tls,
		"host": found.get_string(2).trim_prefix("[").trim_suffix("]"),
		"port": port,
		"path": found.get_string(4).rstrip("/") + "/chat/completions",
	}


## True when requests would cross the network without encryption.
func is_exposed() -> bool:
	var to := endpoint()
	return not to.is_empty() and not to.tls and not to.host in LOCAL_HOSTS
