extends Node
## Uploads to GitHub with GitHub's own command-line tool (gh). The launcher never sees a password or token:
## you sign in on github.com in your browser, and gh keeps the sign-in in Windows' own credential store.
const Lib = preload("res://core/library.gd")
const VERSION := "2.108.0"
const URL := "https://github.com/cli/cli/releases/download/v%s/gh_%s_windows_amd64.zip"
const SHA := "fbf16c540c4c167fd0b55da15e52cd62ee47a36bdb54e3092583699eff301ef7"
var login := ""
var _proc := {}

func _exe() -> String:
	var t := OS.get_environment("KF_GH_TEST")
	return t if t != "" else Lib.root().get_base_dir().path_join("Tools/gh-%s/gh.exe" % VERSION)

## Gets the tool the first time it's needed (15 MB). "" when ready, otherwise what went wrong.
func ready_tool() -> String:
	OS.set_environment("GH_PROMPT_DISABLED", "1"); OS.set_environment("GH_NO_UPDATE_NOTIFIER", "1"); OS.set_environment("NO_COLOR", "1")
	if FileAccess.file_exists(_exe()): return ""
	if not OS.has_feature("windows"): return "Uploading works on Windows only."
	var dir := _exe().get_base_dir(); DirAccess.make_dir_recursive_absolute(dir); var zip := dir.path_join("gh.zip")
	var h := HTTPRequest.new(); h.use_threads = true; h.download_file = zip; h.timeout = 300.0; add_child(h)
	if h.request(URL % [VERSION, VERSION]) != OK: h.queue_free(); return "Couldn't get GitHub's upload tool. Check your connection."
	var r: Array = await h.request_completed; h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200 or FileAccess.get_sha256(zip) != SHA: Lib._erase(zip); return "Couldn't get GitHub's upload tool. Check your connection."
	var z := ZIPReader.new()
	if z.open(zip) != OK or not z.file_exists("bin/gh.exe"): return "GitHub's upload tool didn't unpack."
	var f := FileAccess.open(_exe(), FileAccess.WRITE)
	if f == null: z.close(); return "Couldn't save GitHub's upload tool."
	f.store_buffer(z.read_file("bin/gh.exe")); f.close(); z.close(); Lib._erase(zip)
	return ""

## Runs gh off the main thread. Returns {ok, out}.
func run(args: Array) -> Dictionary:
	var box := {"ok": false, "out": ""}; var exe := _exe()
	var job := WorkerThreadPool.add_task(func(): var o := []; box.ok = OS.execute(exe, PackedStringArray(args), o, true) == 0; box.out = "".join(o).strip_edges())
	while not WorkerThreadPool.is_task_completed(job): await get_tree().create_timer(0.1).timeout
	WorkerThreadPool.wait_for_task_completion(job)
	return box

func check_login() -> bool:
	var r := await run(["api", "user", "--jq", ".login"])
	login = r.out if r.ok and not " " in r.out and r.out != "" else ""
	return login != ""

## Starts a browser sign-in. on_code gets the short code to type on github.com.
func sign_in(on_code: Callable) -> bool:
	_proc = OS.execute_with_pipe(_exe(), ["auth", "login", "--hostname", "github.com", "--git-protocol", "https", "--web"], false)
	if _proc.is_empty(): return false
	var mine: int = _proc.pid; var text := ""; var told := false; var rx := RegEx.create_from_string("\\b[A-Z0-9]{4}-[A-Z0-9]{4}\\b"); var waited := 0.0
	while OS.is_process_running(mine) and waited < 900.0:
		for s in ["stderr", "stdio"]: text += _proc[s].get_buffer(4096).get_string_from_utf8()
		var m := rx.search(text)
		if m and not told: told = true; on_code.call(m.get_string())
		await get_tree().create_timer(0.25).timeout; waited += 0.25
		if _proc.is_empty() or _proc.pid != mine: return false # cancelled
	if OS.is_process_running(mine): OS.kill(mine)
	_proc = {}
	return await check_login()

func cancel_sign_in() -> void:
	if not _proc.is_empty():
		var p: int = _proc.pid; _proc = {}; OS.kill(p)

## Makes the repo if it isn't there, and checks we can write to it. "" when fine.
func ready_repo(repo: String) -> String:
	var r := await run(["api", "repos/" + repo, "--jq", "[.permissions.push, .private] | @csv"])
	if not r.ok:
		if repo.get_slice("/", 0).to_lower() != login.to_lower(): return "You're signed in to GitHub as %s, but your games live in %s." % [login, repo]
		r = await run(["repo", "create", repo, "--public", "--add-readme", "--description", "My games for KFLauncher"])
		return "" if r.ok else "Couldn't make the repo %s. %s" % [repo, _short(r.out)]
	if r.out.begins_with("false"): return "You're signed in to GitHub as %s, who can't upload to %s." % [login, repo]
	if r.out.ends_with("true"): return "%s is private. Make it public on GitHub, or nobody can download your game." % repo
	return ""

func release(repo: String, tag: String, title: String, notes: String, files: Array) -> String:
	# gh keeps it as a hidden draft until every file is up, so nobody can get half a game
	var r := await run(["release", "create", tag, "--repo", repo, "--title", title, "--notes", notes if notes != "" else title, "--latest"] + files)
	if not r.ok and "already exists" in r.out: r = await run(["release", "upload", tag, "--repo", repo, "--clobber"] + files)
	return "" if r.ok else "The upload didn't finish. %s" % _short(r.out)

## Asks the launcher's owner to approve this maker, by opening an issue with their card on it.
func ask_approval(name: String, card: String) -> String:
	var r := await run(["api", "-X", "GET", "repos/%s/issues" % Lib.HOME_REPO, "-f", "state=open", "-f", "creator=" + login, "--jq", ".[].body"])
	if r.ok and card in r.out: return "" # already asked
	r = await run(["issue", "create", "--repo", Lib.HOME_REPO, "--title", "New maker: %s" % name, "--body", "Please add me to KFLauncher.\n\n" + card])
	return "" if r.ok else _short(r.out)

## Owner only: adds a new file to the download branch.
func put_file(path: String, bytes: PackedByteArray, why: String) -> String:
	var f := ProjectSettings.globalize_path("user://publisher/owner/put-file.json"); DirAccess.make_dir_recursive_absolute(f.get_base_dir())
	Lib._write(f, JSON.stringify({"message": why, "branch": "download", "content": Marshalls.raw_to_base64(bytes)}))
	var r := await run(["api", "-X", "PUT", "repos/%s/contents/%s" % [Lib.HOME_REPO, path], "--input", f, "--jq", ".commit.sha"]); Lib._erase(f)
	return "" if r.ok else _short(r.out)

## Owner only: puts the signed list on the download branch.
func put_catalog(text: String) -> String:
	var at := "repos/%s/contents/catalog.json" % Lib.HOME_REPO
	var r := await run(["api", at + "?ref=download", "--jq", ".sha"])
	if not r.ok: return _short(r.out)
	var f := ProjectSettings.globalize_path("user://publisher/owner/put.json"); DirAccess.make_dir_recursive_absolute(f.get_base_dir())
	Lib._write(f, JSON.stringify({"message": "Update approved makers", "branch": "download", "sha": r.out, "content": Marshalls.utf8_to_base64(text)}))
	r = await run(["api", "-X", "PUT", at, "--input", f, "--jq", ".commit.sha"]); Lib._erase(f)
	return "" if r.ok else _short(r.out)

func _short(t: String) -> String: return t.get_slice("\n", 0).left(200)
func _exit_tree() -> void: cancel_sign_in()
