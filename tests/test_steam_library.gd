extends SceneTree
const S = preload("res://core/steam_library.gd")
var bad := 0
func check(w, ok): print(("  ok   " if ok else "  FAIL ") + w); bad += 0 if ok else 1
func put(p, t): DirAccess.make_dir_recursive_absolute(p.get_base_dir()); FileAccess.open(p, FileAccess.WRITE).store_string(t)
func _init():
	var r = OS.get_environment("KF_STEAM_TEST"); var two = r + "-two"
	put(r + "/steamapps/libraryfolders.vdf", "\"libraryfolders\"\n{\n\t\"0\"\n\t{\n\t\t\"path\"\t\t\"%s\"\n\t}\n\t\"1\"\n\t{\n\t\t\"path\"\t\t\"%s\"\n\t\t\"apps\" { \"440\" \"1\" }\n\t}\n}\n" % [r, two])
	var acf = func(id, name, flags = 4): return "\"AppState\"\n{\n\t\"appid\"\t\t\"%d\"\n\t\"name\"\t\t\"%s\"\n\t\"StateFlags\"\t\t\"%d\"\n}\n" % [id, name, flags]
	put(r + "/steamapps/appmanifest_620.acf", acf.call(620, "Portal \\\"Quoted\\\" 2")); put(r + "/steamapps/appmanifest_228980.acf", acf.call(228980, "Steamworks Common Redistributables")); put(r + "/steamapps/appmanifest_10.acf", acf.call(10, "Half Downloaded", 1026)); put(r + "/steamapps/appmanifest_9.acf", "broken {{{ \"")
	put(two + "/steamapps/appmanifest_440.acf", acf.call(440, "Team Game"))
	put(r + "/userdata/77/config/localconfig.vdf", "\"UserLocalConfigStore\"\n{ \"Software\" { \"Valve\" { \"Steam\" { \"apps\" { \"440\" { \"LastPlayed\" \"1700000000\" \"Playtime\" \"150\" } \"620\" { \"Playtime\" \"5\" } } } } } }")
	put(r + "/appcache/librarycache/620/abc123/library_600x900.jpg", "x")
	var g = S.read(); print("  ", g.map(func(x): return [x.name, x.minutes]))
	check("finds both drives, skips tools and half-finished downloads", g.size() == 2); check("last played comes first, with playtime", g[0].name == "Team Game" and g[0].minutes == 150)
	check("odd names survive", g[1].name == "Portal \"Quoted\" 2"); check("finds the cover", g[1].file.ends_with("620/abc123/library_600x900.jpg")); print("RESULT ", "PASS" if bad == 0 else "FAILED"); quit(bad)
