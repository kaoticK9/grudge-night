extends Node
## Loaded before everything else. Applies the newest downloaded update, then looks for a newer one.
## Updates are .pck files signed with a private key that is NOT part of the game.
## This file and project.godot can only change with a full download, so keep them small.

signal changed()
enum { IDLE, CHECKING, DOWNLOADING, READY, NEEDS_FULL }

const DIR := "user://update/"
const PUBLIC_KEY := "res://core/update_public.pem"
const MAX_SIZE := 300 * 1024 * 1024

var state := IDLE
var notes := ""
var base_build := 0
var build := 0
var problem := "" # for the log, players don't need to see it

func _init() -> void:
	base_build = _read_build()
	build = base_build
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	if OS.has_feature("editor"): return
	# "trying" counts launches that never reached the menu. Two in a row means the update is broken.
	var tries := FileAccess.get_file_as_string(DIR + "trying").to_int() if _has("trying") else 0
	if tries >= 2:
		_write(DIR + "bad_build", str(int(_manifest(DIR + "current.json").get("build", -1))))
		_drop("trying")
		_move("previous", "current")
		tries = 0
	if _has("next.json") and _has("next.pck"):
		_move("current", "previous")
		if _move("next", "current"): _drop("trying"); tries = 0
	var m := _manifest(DIR + "current.json")
	if m.is_empty(): return
	if int(m.build) <= base_build or not _genuine(m, DIR + "current.pck"):
		for f in ["current.json", "current.pck", "trying"]: _drop(f)
		return
	_write(DIR + "trying", str(tries + 1))
	if ProjectSettings.load_resource_pack(ProjectSettings.globalize_path(DIR + "current.pck"), true): build = _read_build()

func _has(f: String) -> bool: return FileAccess.file_exists(DIR + f)
func _drop(f: String) -> void:
	if _has(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR + f))

## Moves a downloaded version (its .pck and .json) from one slot to another.
func _move(from: String, to: String) -> bool:
	_drop(to + ".json"); _drop(to + ".pck")
	if not _has(from + ".json"): return false
	for ext in [".pck", ".json"]: # .json last: a version without one doesn't count
		var ok := false
		for i in 20: # the copy that just closed may hold the file for a moment on Windows
			ok = DirAccess.rename_absolute(ProjectSettings.globalize_path(DIR + from + ext), ProjectSettings.globalize_path(DIR + to + ext)) == OK
			if ok: break
			OS.delay_msec(100)
		if not ok: return false
	return true

## The menu calls this once it's on screen: the update works.
func confirm() -> void:
	_drop("trying")

static func _read_build() -> int:
	return FileAccess.get_file_as_string("res://build.txt").strip_edges().to_int()

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(text)

func _manifest(path: String) -> Dictionary:
	return _parse(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}

func _parse(text: String) -> Dictionary:
	var j := JSON.new()
	if j.parse(text) != OK or not (j.data is Dictionary): return {}
	for k in ["build", "sha256", "sig", "file"]:
		if not j.data.has(k): return {}
	return j.data

## Right signature, for exactly this file and exactly this build number.
func _genuine(m: Dictionary, pack: String) -> bool:
	if FileAccess.get_sha256(pack) != str(m.sha256): return false
	var key := CryptoKey.new()
	if key.load_from_string(FileAccess.get_file_as_string(PUBLIC_KEY), true) != OK: return false
	return Crypto.new().verify(HashingContext.HASH_SHA256, message(int(m.build), str(m.sha256)), Marshalls.base64_to_raw(str(m.sig)), key)

static func message(number: int, sha: String) -> PackedByteArray:
	return ("grudge-night:%d:%s" % [number, sha]).sha256_buffer()

func _address() -> String:
	# updates.cfg sits next to the game, so the address can change without a rebuild.
	var c := ConfigFile.new()
	if c.load(OS.get_executable_path().get_base_dir().path_join("updates.cfg")) != OK: return ""
	var url: String = str(c.get_value("updates", "url", "")).strip_edges()
	return url if url.begins_with("https://") or url.begins_with("http://127.0.0.1:") else ""

func _ready() -> void:
	if OS.has_feature("editor"): return
	var url := _address()
	if url == "": return
	_to(CHECKING)
	var got := await _get_url(url, "", 20.0)
	var m := _parse(got.get_string_from_utf8())
	var bad := FileAccess.get_file_as_string(DIR + "bad_build").to_int() if FileAccess.file_exists(DIR + "bad_build") else -1
	if m.is_empty() or int(m.build) <= build or int(m.build) == bad: _to(IDLE); return
	notes = str(m.get("notes", "")).left(200)
	if str(m.get("engine", "")) != _engine(): _to(NEEDS_FULL); return
	_to(DOWNLOADING)
	var tmp := DIR + "next.pck"
	await _get_url(url.get_base_dir().path_join(str(m.file).get_file()), tmp, 600.0)
	if not FileAccess.file_exists(tmp) or not _genuine(m, tmp):
		problem = "The update didn't pass its signature check, so it was thrown away."
		print(problem)
		if FileAccess.file_exists(tmp): DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		_to(IDLE)
		return
	_write(DIR + "next.json", JSON.stringify(m))
	_to(READY)

static func _engine() -> String:
	var v := Engine.get_version_info()
	return "%d.%d.%d" % [v.major, v.minor, v.patch]

func _get_url(url: String, to_file: String, limit: float) -> PackedByteArray:
	var h := HTTPRequest.new()
	h.timeout = limit; h.use_threads = true; h.body_size_limit = MAX_SIZE
	if to_file != "": h.download_file = to_file
	add_child(h)
	if h.request(url) != OK: h.queue_free(); return PackedByteArray()
	var r: Array = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		if to_file != "" and FileAccess.file_exists(to_file): DirAccess.remove_absolute(ProjectSettings.globalize_path(to_file))
		return PackedByteArray()
	return r[3]

func _to(s: int) -> void:
	state = s
	changed.emit()

## Closes and reopens the game, which applies the downloaded update.
func restart() -> void:
	if state != READY: return
	# The new version waits in the "next" slot and is swapped in as the game opens again.
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()
