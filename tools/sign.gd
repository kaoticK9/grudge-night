extends SceneTree
## sign.gd -- <private key> <pack> <build> <notes> <where to write update.json>
const Boot = preload("res://core/boot.gd")
func _init():
	var a := OS.get_cmdline_user_args()
	var key := CryptoKey.new(); assert(key.load(a[0]) == OK)
	var sha := FileAccess.get_sha256(a[1])
	var sig := Crypto.new().sign(HashingContext.HASH_SHA256, Boot.message(int(a[2]), sha), key)
	var f := FileAccess.open(a[4], FileAccess.WRITE)
	f.store_string(JSON.stringify({"build": int(a[2]), "file": a[1].get_file(), "sha256": sha, "sig": Marshalls.raw_to_base64(sig), "engine": Boot._engine(), "notes": a[3]}, "  "))
	print("signed build ", a[2]); quit()
