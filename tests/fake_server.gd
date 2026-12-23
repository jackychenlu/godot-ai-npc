extends Node
## A small HTTP server on this computer. Each request takes the next answer from the list.

## Dictionaries with: status, headers, chunks (Array of PackedByteArray or String), frames (pause between chunks),
## hang (never finishes), drop (closes without an answer).
var answers: Array[Dictionary] = []
var requests: Array[String] = []
var port := 0

var _server := TCPServer.new()


func _ready() -> void:
	_server.listen(0, "127.0.0.1")
	port = _server.get_local_port()


func _exit_tree() -> void:
	_server.stop()


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		_serve(_server.take_connection())


func _serve(peer: StreamPeerTCP) -> void:
	var received := PackedByteArray()
	while true:
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
		if peer.get_available_bytes() > 0:
			received.append_array(peer.get_data(peer.get_available_bytes())[1])
		var text := received.get_string_from_utf8()
		var at := text.find("\r\n\r\n")
		if at >= 0:
			var length := RegEx.create_from_string("(?i)content-length: (\\d+)").search(text)
			if length and text.substr(at + 4).to_utf8_buffer().size() >= length.get_string(1).to_int():
				requests.append(text)
				break
		await get_tree().process_frame
	var answer: Dictionary = answers.pop_front() if answers else {"status": 500}
	if answer.get("drop"):
		peer.disconnect_from_host()
		return
	var head := "HTTP/1.1 %d X\r\nTransfer-Encoding: chunked\r\nConnection: close\r\n" % answer.get("status", 200)
	for line: String in answer.get("headers", []):
		head += line + "\r\n"
	peer.put_data((head + "\r\n").to_utf8_buffer())
	for chunk: Variant in answer.get("chunks", []):
		var bytes: PackedByteArray = chunk if chunk is PackedByteArray else chunk.to_utf8_buffer()
		peer.put_data(("%x\r\n" % bytes.size()).to_utf8_buffer() + bytes + "\r\n".to_utf8_buffer())
		for i in int(answer.get("frames", 0)):
			await get_tree().process_frame
	while answer.get("hang"):
		await get_tree().process_frame
		peer.poll()
		if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return
	peer.put_data("0\r\n\r\n".to_utf8_buffer())
	await get_tree().process_frame
	peer.disconnect_from_host()
