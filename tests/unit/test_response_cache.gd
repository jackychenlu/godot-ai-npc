extends "../test_case.gd"

var cache := AINPCResponseCache.new()
var now := [0.0]


func before() -> void:
	cache.enabled = true
	cache.clock = func() -> float: return now[0]


func test_off_by_default() -> void:
	var other := AINPCResponseCache.new()
	other.store("a", "x", [])
	eq(other.find("a"), {})


func test_hit_and_copy() -> void:
	cache.store("a", "x", [{"type": "open_shop", "shop_id": "s"}])
	cache.find("a").actions[0].shop_id = "changed"
	eq(cache.find("a"), {"reply": "x", "actions": [{"type": "open_shop", "shop_id": "s"}]})
	eq(cache.find("b"), {})


func test_expires() -> void:
	cache.store("a", "x", [])
	now[0] = 600.0
	ok(not cache.find("a").is_empty())
	now[0] = 601.0
	eq(cache.find("a"), {})
	eq(cache.size(), 0)


func test_least_recently_used_goes_first() -> void:
	cache.max_entries = 2
	cache.store("a", "x", [])
	cache.store("b", "x", [])
	cache.find("a")
	cache.store("c", "x", [])
	ok(not cache.find("a").is_empty() and cache.find("b").is_empty() and not cache.find("c").is_empty())


func test_replies_that_give_something_are_not_kept() -> void:
	cache.store("a", "x", [{"type": "give_item"}])
	eq(cache.size(), 0)


func test_key() -> void:
	var key := AINPCResponseCache.key_for(&"a", "Hello there", "friendly", 1)
	eq(AINPCResponseCache.key_for(&"a", "hellothere", "friendly", 1), key)
	for other: String in [
		AINPCResponseCache.key_for(&"b", "Hello there", "friendly", 1),
		AINPCResponseCache.key_for(&"a", "Hello", "friendly", 1),
		AINPCResponseCache.key_for(&"a", "Hello there", "trusted", 1),
		AINPCResponseCache.key_for(&"a", "Hello there", "friendly", 2),
	]:
		ok(other != key)
