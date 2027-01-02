extends Node
## Settings, and moving everyone between the lobby and a game.
const Registry = preload("res://games/registry.gd")
const Locker = preload("res://core/locker.gd")
const Library = preload("res://core/library.gd")
var library: Node
var friends: Node
var github: Node
const FILE := "user://settings.cfg"
var player_name := ""
var look_speed := 1.0
var volume := 0.8
var fullscreen := false
var minutes := 2.5
var mods := "vote"
var map := "mix"
var recent: Array = []   # game ids, newest first
var game: Node = null
var args := {}

func _ready() -> void:
	# Developer switches, e.g. --lan-host --lan-join=127.0.0.1 --autoplay --shots=/tmp/x
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var c := ConfigFile.new()
	if not args.has("name") and c.load(FILE) == OK:
		player_name = c.get_value("me", "name", "")
		look_speed = c.get_value("me", "look", 1.0)
		volume = c.get_value("me", "volume", 0.8)
		fullscreen = c.get_value("me", "fullscreen", false)
		minutes = c.get_value("me", "minutes", 2.5)
		mods = c.get_value("me", "mods", "vote")
		map = c.get_value("me", "map", "mix")
		recent = c.get_value("me", "recent", [])
	if args.has("name"): player_name = args.name
	Locker.load_all(); Net.my_hammer = Locker.chosen
	library = Library.new(); add_child(library)
	friends = preload("res://core/friends.gd").new(); add_child(friends)
	github = preload("res://core/github.gd").new(); add_child(github)
	apply()
	if args.has("shots"): _shoot()
	Net.launch.connect(_launch)
	Net.back_to_lobby.connect(_back)
	Net.party_closed.connect(func(_w): _back())

func played(id: String) -> void:
	recent.erase(id); recent.push_front(id); recent = recent.slice(0, 12); save()

func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.001, volume)))
	Net.my_name = player_name if player_name != "" else "Player"
	if DisplayServer.get_name() != "headless" and not args.has("shots"):
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		var is_full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		if is_full != fullscreen: DisplayServer.window_set_mode(want)

## After a match: saves your numbers and says so if they unlocked a hammer.
func record(d: Dictionary, hud: Node) -> void:
	if args.has("autoplay"): return
	for n in Locker.record(d): hud.feed("Unlocked: %s. It's in your locker." % n, Color("ffc21a"))

func save() -> void:
	apply()
	var c := ConfigFile.new()
	for k in [["name", player_name], ["look", look_speed], ["volume", volume], ["fullscreen", fullscreen], ["minutes", minutes], ["mods", mods], ["map", map], ["recent", recent]]: c.set_value("me", k[0], k[1])
	c.save(FILE)

func _launch(id: String, options: Dictionary) -> void:
	_back()
	var g := Registry.find(id)
	if g.is_empty() or g.script == "": return
	played(id)
	game = load(g.script).new()
	get_tree().current_scene.visible = false
	get_tree().root.add_child(game)
	game.begin(options)

func _back() -> void:
	if game != null:
		game.queue_free()
		game = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.music(false); Sfx.crowd(false)
	if get_tree().current_scene: get_tree().current_scene.visible = true

## Test screenshots. Drawing is off between shots; needs --fixed-fps 60, and must change if the game gets GPU particles.
func _shoot() -> void:
	var i := 0
	while true:
		RenderingServer.render_loop_enabled = false
		for f in int(float(args.get("every", "3")) * 60): await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for f in 5: await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s_%02d.png" % [args.shots, i])
		print("shot ", i, " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)); i += 1
		if i >= int(args.get("count", "12")): get_tree().quit(); return
