extends RefCounted
## Finds the Steam games installed on this PC by reading Steam's own files. Nothing is sent anywhere.
const SKIP := [228980] # Steamworks Common Redistributables

static func steam_folder() -> String:
	var test := OS.get_environment("KF_STEAM_TEST")
	if test != "": return test
	if not OS.has_feature("windows"): return ""
	var out := []
	for q in [["HKCU\\Software\\Valve\\Steam", "SteamPath"], ["HKLM\\SOFTWARE\\WOW6432Node\\Valve\\Steam", "InstallPath"]]:
		out.clear()
		if OS.execute("reg", ["query", q[0], "/v", q[1]], out) == 0 and not out.is_empty():
			for line in str(out[0]).split("\n"):
				var i: int = line.find("REG_SZ")
				if i >= 0:
					var p: String = line.substr(i + 6).strip_edges().replace("\\", "/")
					if DirAccess.dir_exists_absolute(p): return p
	for p in ["C:/Program Files (x86)/Steam", "C:/Program Files/Steam"]: if DirAccess.dir_exists_absolute(p): return p
	return ""

static func read() -> Array:
	var root := steam_folder(); var out := []
	if root == "": return out
	var libs := [root]; var lf := vdf(FileAccess.get_file_as_string(root + "/steamapps/libraryfolders.vdf"))
	for v in lf.get("libraryfolders", {}).values():
		var p := str(v.get("path", "") if v is Dictionary else v).replace("\\", "/")
		if p != "" and DirAccess.dir_exists_absolute(p) and not libs.any(func(x): return x.to_lower() == p.to_lower()): libs.append(p)
	var times := _times(root); var seen := {}
	for l in libs:
		if not DirAccess.dir_exists_absolute(l + "/steamapps"): continue
		for f in DirAccess.get_files_at(l + "/steamapps"):
			if not (f.begins_with("appmanifest_") and f.ends_with(".acf")): continue
			var a: Dictionary = vdf(FileAccess.get_file_as_string(l + "/steamapps/" + f)).get("appstate", {})
			var id := str(a.get("appid", "")).to_int(); var name := str(a.get("name", ""))
			if id <= 0 or name == "" or id in SKIP or seen.has(id) or name.begins_with("Proton ") or name.begins_with("Steam Linux Runtime"): continue
			if not str(a.get("stateflags", "4")).to_int() & 4: continue # still downloading
			seen[id] = true; var t: Dictionary = times.get(str(id), {})
			out.append({"id": "steam.%d" % id, "appid": id, "name": name, "kind": "steam", "maker": "Steam", "line": "", "players": "", "version": "", "art": "", "outside": true, "size": 0, "notes": "", "date": "",
				"minutes": str(t.get("playtime", "0")).to_int(), "last": str(t.get("lastplayed", "0")).to_int(), "file": _art(root, id)})
	out.sort_custom(func(x, y): return x.last > y.last if x.last != y.last else x.name.naturalnocasecmp_to(y.name) < 0)
	return out

static func _times(root: String) -> Dictionary:
	var best := ""; var when := 0
	if not DirAccess.dir_exists_absolute(root + "/userdata"): return {}
	for u in DirAccess.get_directories_at(root + "/userdata"):
		var f := root + "/userdata/" + u + "/config/localconfig.vdf"
		if FileAccess.file_exists(f) and FileAccess.get_modified_time(f) >= when: best = f; when = FileAccess.get_modified_time(f)
	if best == "": return {}
	var d: Variant = vdf(FileAccess.get_file_as_string(best)).get("userlocalconfigstore", {})
	for k in ["software", "valve", "steam", "apps"]:
		if not d is Dictionary: return {}
		d = d.get(k, {})
	return d if d is Dictionary else {}

## Steam keeps covers in one of three places, depending on how new it is.
static func _art(root: String, id: int) -> String:
	var c := root + "/appcache/librarycache/"; var n := "library_600x900.jpg"
	for p in [c + "%d_%s" % [id, n], c + "%d/%s" % [id, n]]: if FileAccess.file_exists(p): return p
	if not DirAccess.dir_exists_absolute(c + str(id)): return ""
	for s in DirAccess.get_directories_at(c + str(id)):
		for f in [n, "library_capsule.jpg"]: if FileAccess.file_exists(c + "%d/%s/%s" % [id, s, f]): return c + "%d/%s/%s" % [id, s, f]
	return ""

## Valve's text format: "key" "value" and "key" { ... }. Keys come back in lower case.
static func vdf(t: String) -> Dictionary:
	var root := {}; var stack := [root]; var key := ""; var have := false; var i := 0; var n := t.length()
	while i < n:
		var c := t[i]
		if c == "\"":
			var j := i + 1; var s := ""
			while j < n and t[j] != "\"":
				if t[j] == "\\" and j + 1 < n: s += {"n": "\n", "t": "\t"}.get(t[j + 1], t[j + 1]); j += 2; continue
				s += t[j]; j += 1
			i = j + 1
			if have: stack[-1][key] = s; have = false
			else: key = s.to_lower(); have = true
			continue
		if c == "{" and have: var d := {}; stack[-1][key] = d; stack.append(d); have = false
		elif c == "}" and stack.size() > 1: stack.pop_back(); have = false
		elif c == "/" and i + 1 < n and t[i + 1] == "/":
			while i < n and t[i] != "\n": i += 1
		i += 1
	return root
