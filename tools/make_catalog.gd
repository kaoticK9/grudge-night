extends SceneTree
## make_catalog.gd -- <private key> <current catalog.json or -> <out>. Updates the house games, keeps approved makers.
const Sign = preload("res://core/signing.gd")
func _init():
	var a := OS.get_cmdline_user_args(); var k := CryptoKey.new(); assert(k.load(a[0]) == OK)
	var c: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/catalog.json"))
	var old := Sign.open(FileAccess.get_file_as_string(a[1]), k.save_to_string(true), "catalog") if a[1] != "-" else {}
	c.makers = old.get("makers", []); c.covers = old.get("covers", {}); c.hide = old.get("hide", []); c.keep = old.get("keep", []); c.seq = int(Time.get_unix_time_from_system())
	FileAccess.open(a[2], FileAccess.WRITE).store_string(Sign.seal(c, k, "catalog")); print("catalog: ", c.games.size(), " house games, ", c.makers.size(), " makers"); quit()
