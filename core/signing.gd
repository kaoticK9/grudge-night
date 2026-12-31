extends RefCounted
## Signed envelopes: {"body": "<json text>", "sig": "<base64>"}.
static func _digest(what: String, body: String) -> PackedByteArray: return ("grudge-%s:" % what + body).sha256_buffer()

static func seal(body: Dictionary, key: CryptoKey, what: String) -> String:
	var t := JSON.stringify(body)
	return JSON.stringify({"body": t, "sig": Marshalls.raw_to_base64(Crypto.new().sign(HashingContext.HASH_SHA256, _digest(what, t), key))}, "  ")

## The contents, or {} if the signature doesn't match this public key.
static func open(text: String, public_pem: String, what: String) -> Dictionary:
	var j := JSON.new()
	if text == "" or j.parse(text) != OK or not j.data is Dictionary or not j.data.get("body") is String: return {}
	var k := CryptoKey.new()
	if public_pem == "" or k.load_from_string(public_pem, true) != OK: return {}
	if not Crypto.new().verify(HashingContext.HASH_SHA256, _digest(what, j.data.body), Marshalls.base64_to_raw(str(j.data.get("sig", ""))), k): return {}
	var b := JSON.new()
	return b.data if b.parse(j.data.body) == OK and b.data is Dictionary else {}
