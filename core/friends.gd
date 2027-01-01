extends Node
## Your Steam friends who are online, with pictures. Read-only: the launcher never messages or invites anyone.
signal changed()
var list: Array = []   # {id, name, state, game, appid}
var faces := {}        # steam id -> ImageTexture
var _asked := {}
var _t := 99.0
var _wired := false

func _process(dt: float) -> void:
	if not Net.steam_ready() or not Net.steam.has_method("getPlayerAvatar"): return
	if not _wired: _wired = true; Net.steam.avatar_loaded.connect(_face)
	_t += dt
	if _t > 10.0: _t = 0.0; _read()

func _read() -> void:
	var s: Object = Net.steam; var out := []
	for i in s.getFriendCount(4): # 4: people you've both added
		var id: int = s.getFriendByIndex(i, 4); var st: int = s.getFriendPersonaState(id)
		if st == 0: continue
		var g: Dictionary = s.getFriendGamePlayed(id); var app := 0
		for k in ["id", "game_id", "app_id", "appid"]: if g.has(k) and app == 0: app = int(str(g[k])) & 0xFFFFFF
		out.append({"id": id, "name": s.getFriendPersonaName(id), "state": st, "appid": app, "game": _game(app)})
		_ask(id)
	_ask(s.getSteamID())
	out.sort_custom(func(a, b):
		if (a.appid > 0) != (b.appid > 0): return a.appid > 0
		if (a.state == 1) != (b.state == 1): return a.state == 1
		return a.name.naturalnocasecmp_to(b.name) < 0)
	if out != list: list = out; changed.emit()

func _game(app: int) -> String:
	if app == 0: return ""
	if app == 480: return "Spacewar" # us, or anyone else testing on Steam
	for g in App.library.steam_games: if g.appid == app: return g.name
	return "In a game"

func _ask(id: int) -> void:
	if not _asked.has(id): _asked[id] = true; Net.steam.getPlayerAvatar(2, id)

func _face(id: int, size: int, data: Array) -> void:
	if size <= 0 or data.size() < size * size * 4: return
	var im := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, PackedByteArray(data)); im.resize(96, 96, Image.INTERPOLATE_LANCZOS)
	for x in 96: for y in 96:
		var a := clampf(48.5 - Vector2(x - 47.5, y - 47.5).length(), 0, 1)
		if a < 1.0: var c := im.get_pixel(x, y); c.a *= a; im.set_pixel(x, y, c)
	im.generate_mipmaps(); faces[id] = ImageTexture.create_from_image(im); changed.emit()
