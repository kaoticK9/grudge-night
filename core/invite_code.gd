extends RefCounted
## Turns a Steam lobby number + a secret into a code like K7QF-29XM-4RTB.
## The secret is never written into the lobby, so finding the lobby isn't enough to get in.
const ABC := "0123456789ABCDEFGHJKMNPQRSTVWXYZ" # no I, L, O or U
const PREFIX := 0x01860000 # the top half of every normal Steam lobby number
const SECRET_LEN := 5

static func new_secret() -> String:
	var bytes := Crypto.new().generate_random_bytes(SECRET_LEN)
	var s := ""
	for b in bytes: s += ABC[b & 31]
	return s

static func make(lobby: int, secret: String) -> String:
	var short := (lobby >> 32) == PREFIX
	var v := lobby & 0xFFFFFFFF if short else lobby
	var s := ""
	for i in (7 if short else 13):
		s = ABC[v & 31] + s
		v = v >> 5
	return _dashes(s + secret)

static func _dashes(s: String) -> String:
	var out := ""
	for i in s.length():
		if i > 0 and i % 4 == 0: out += "-"
		out += s[i]
	return out

## Returns {lobby, secret}, or {} if it can't be a code.
static func read(text: String) -> Dictionary:
	var s := ""
	for c in text.to_upper().replace("O", "0").replace("I", "1").replace("L", "1"):
		if c in ABC: s += c
		elif not c in " -\n\r\t": return {}
	if s.length() != 7 + SECRET_LEN and s.length() != 13 + SECRET_LEN: return {}
	var body := s.left(-SECRET_LEN)
	var v := 0
	for c in body: v = (v << 5) | ABC.find(c)
	if body.length() == 7: v = (PREFIX << 32) | (v & 0xFFFFFFFF)
	return {"lobby": v, "secret": s.right(SECRET_LEN)}
