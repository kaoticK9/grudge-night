extends SceneTree
## Owner only: approve.gd -- <private key> <catalog.json, changed in place> <file holding a maker card>
func _initialize():
	await create_timer(0.3).timeout
	var a := OS.get_cmdline_user_args(); var Pub = load("res://core/publisher.gd"); var Sign = load("res://core/signing.gd"); var Lib = load("res://core/library.gd")
	var pem := FileAccess.get_file_as_string("res://core/update_public.pem"); var old: Dictionary = Sign.open(FileAccess.get_file_as_string(a[1]), pem, "catalog"); var c: Dictionary = Pub.read_card(FileAccess.get_file_as_string(a[2]))
	var why := ""
	if old.is_empty(): why = "the current catalog can't be read"
	elif c.is_empty(): why = "that isn't a complete maker card"
	elif old.makers.any(func(m): return Lib.clean_id(m.name) == Lib.clean_id(c.name) and m.key != c.key): why = "someone else already uses the name %s" % c.name
	var t: String = Pub.new_catalog(old, old.makers.filter(func(m): return m.key != c.key) + [c], a[0]) if why == "" else ""
	if why == "" and t == "": why = "that key doesn't belong to this launcher"
	if why != "": print("RESULT stopped: ", why); quit(1); return
	FileAccess.open(a[1], FileAccess.WRITE).store_string(t); var n: Dictionary = Sign.open(t, pem, "catalog")
	print("RESULT makers ", n.makers.map(func(m): return [m.name, m.repo]), " games ", n.games.map(func(g): return g.name), " news ", n.news.size()); quit()
