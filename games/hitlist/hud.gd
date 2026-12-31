extends CanvasLayer
const Kit = preload("res://ui/kit.gd")
const Outfits = preload("res://games/hitlist/outfits.gd")
const Rig = preload("res://games/hitlist/rig.gd")
const Mods = preload("res://games/hitlist/modifiers.gd")

class Radar extends Control:
	## Heat bar + a wide arrow that only tells you roughly which way.
	var warm := -1.0
	var dir: Variant = null
	var facing := 0.0
	var shown := 0.0
	func _process(dt: float) -> void:
		shown = lerpf(shown, maxf(0, warm), 1.0 - exp(-dt * 6)); queue_redraw()
	func _draw() -> void:
		var c := size / 2; var r := 58.0
		var hot := Color("4aa8ff").lerp(Color("ffc21a"), clampf(shown * 2, 0, 1)).lerp(Color("f0442e"), clampf(shown * 2 - 1, 0, 1))
		draw_circle(c, r + 12, Color(0.09, 0.075, 0.12, 0.82))
		draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.12), 9, true)
		if warm < 0: return
		draw_arc(c, r, -PI / 2, -PI / 2 + TAU * maxf(0.02, shown), 64, hot, 9, true)
		if dir != null:
			var a: float = dir - facing - PI / 2
			var pts := PackedVector2Array([c])
			for i in 9: pts.append(c + Vector2.from_angle(a + lerpf(-0.5, 0.5, i / 8.0)) * (r - 12))
			draw_colored_polygon(pts, Color(hot, 0.55))

class Pulse extends Control:
	## Red edges that beat faster the closer your hunter is.
	var level := 0.0
	var beat := 0.0
	func _draw() -> void:
		if level * beat < 0.01: return
		var a := level * beat * 0.75; var w := 150.0; var red := Color(0.94, 0.16, 0.12)
		var on := Color(red, a); var off := Color(red, 0); var s := size
		draw_polygon([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x - w, w), Vector2(w, w)], [on, on, off, off])
		draw_polygon([Vector2(0, s.y), s, Vector2(s.x - w, s.y - w), Vector2(w, s.y - w)], [on, on, off, off])
		draw_polygon([Vector2.ZERO, Vector2(0, s.y), Vector2(w, s.y - w), Vector2(w, w)], [on, on, off, off])
		draw_polygon([Vector2(s.x, 0), s, Vector2(s.x - w, s.y - w), Vector2(s.x - w, w)], [on, on, off, off])

var radar := Radar.new()
var pulse := Pulse.new()
var _root := Control.new()
var _timer: Label
var _round: Label
var _scores := Kit.col(6)
var _feed := Kit.col(6)
var _big: Label
var _small: Label
var _card: PanelContainer
var _t_name: Label
var _t_outfit: Label
var _style_bar := ProgressBar.new()
var _style_lbl: Label
var _prompt: Label
var _view: SubViewport
var _doll: Node3D
var _dark := ColorRect.new()
var _toast_id := 0
var _task: PanelContainer
var _task_lbl: Label
var _task_bar := ProgressBar.new()
var _mods := Kit.col(8)
var _vote_row: HBoxContainer
var _vote_cards: Array = []
var mine := -1
var _slot: PanelContainer
var _slot_name: Label
var _slot_help: Label
var _over: Control
var _beat_t := 0.0
var _doll_box: SubViewportContainer
var menu: Control
var top: Control

func _ready() -> void:
	add_child(_root); Kit.fill(_root); _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark.color = Color(Kit.INK, 0.0); _dark.mouse_filter = Control.MOUSE_FILTER_IGNORE; _root.add_child(_dark); Kit.fill(_dark)
	_root.add_child(pulse); Kit.fill(pulse); pulse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# clock
	top = Kit.panel(Kit.box(Color(Kit.INK, 0.82), 10, 10)); _root.add_child(top)
	var tc := Kit.col(-4); top.add_child(tc)
	_timer = Kit.label("", 40, Kit.CREAM, true); _timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _timer.custom_minimum_size.x = 170
	_round = Kit.label("", 17, Kit.YELLOW, false, true); _round.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tc.add_child(_timer); tc.add_child(_round)
	_pin(top, Vector2(0.5, 0), Vector2(0, 20))
	_pin(_wrap(_scores), Vector2(1, 0), Vector2(-24, 20))
	_feed.alignment = BoxContainer.ALIGNMENT_BEGIN; _root.add_child(_feed); _pin(_feed, Vector2(0, 0), Vector2(24, 20))
	# target card
	_card = Kit.panel(Kit.box(Kit.CREAM, 10, 14)); _root.add_child(_card)
	var r := Kit.row(16); _card.add_child(r)
	_doll_box = SubViewportContainer.new(); _doll_box.custom_minimum_size = Vector2(120, 150); _doll_box.stretch = true; r.add_child(_doll_box)
	_view = SubViewport.new(); _view.own_world_3d = true; _view.transparent_bg = true; _view.msaa_3d = Viewport.MSAA_4X; _doll_box.add_child(_view)
	var cam := Camera3D.new(); cam.fov = 28; _view.add_child(cam); cam.look_at_from_position(Vector3(0, 1.45, -4.6), Vector3(0, 1.12, 0))
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 150, 0); sun.light_energy = 1.1; _view.add_child(sun)
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color.WHITE; we.environment.ambient_light_energy = 0.6; _view.add_child(we)
	var tc2 := Kit.col(2); tc2.alignment = BoxContainer.ALIGNMENT_CENTER; tc2.custom_minimum_size.x = 215; r.add_child(tc2)
	tc2.add_child(Kit.label("Your target", 17, Color("8a5a48"), false, true))
	_t_name = Kit.label("", 28, Kit.INK, true); _t_name.clip_text = true; tc2.add_child(_t_name)
	_t_outfit = Kit.label("", 19, Kit.INK, false, true); tc2.add_child(_t_outfit)
	var gap := Control.new(); gap.custom_minimum_size.y = 6; tc2.add_child(gap)
	_style_lbl = Kit.label("", 16, Color("5c4a50"), false, true); tc2.add_child(_style_lbl)
	_style_bar.show_percentage = false; _style_bar.custom_minimum_size = Vector2(0, 12)
	_style_bar.add_theme_stylebox_override("background", Kit.box(Color("e3cfb0"), 6, 0)); _style_bar.add_theme_stylebox_override("fill", Kit.box(Kit.RED, 6, 0)); tc2.add_child(_style_bar)
	_pin(_card, Vector2(0, 1), Vector2(24, -24)); _card.visible = false
	radar.custom_minimum_size = Vector2(150, 150); radar.mouse_filter = Control.MOUSE_FILTER_IGNORE; _root.add_child(radar); _pin(radar, Vector2(1, 1), Vector2(-24, -24))
	_root.add_child(_mods); _pin(_mods, Vector2(0.5, 0), Vector2(0, 330)); _mods.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_task = Kit.panel(Kit.box(Color(Kit.INK, 0.86), 10, 12)); _root.add_child(_task); _pin(_task, Vector2(0, 1), Vector2(24, -222)); _task.visible = false
	var tv := Kit.col(4); tv.custom_minimum_size.x = 330; _task.add_child(tv)
	tv.add_child(Kit.label("Secret mission, 75 points", 15, Kit.YELLOW, false, true)); _task_lbl = Kit.label("", 19, Kit.CREAM, false, true); tv.add_child(_task_lbl)
	_task_bar.show_percentage = false; _task_bar.max_value = 1.0; _task_bar.step = 0.001; _task_bar.custom_minimum_size.y = 8; tv.add_child(_task_bar)
	_task_bar.add_theme_stylebox_override("background", Kit.box(Color("463a5c"), 4, 0)); _task_bar.add_theme_stylebox_override("fill", Kit.box(Kit.YELLOW, 4, 0))
	# gadget
	_slot = Kit.panel(Kit.box(Color(Kit.INK, 0.86), 10, 12)); _root.add_child(_slot); _pin(_slot, Vector2(1, 1), Vector2(-24, -186)); _slot.visible = false
	var sr := Kit.row(12); _slot.add_child(sr)
	var k := Kit.panel(Kit.box(Kit.YELLOW, 6, 8)); k.size_flags_vertical = Control.SIZE_SHRINK_CENTER; sr.add_child(k); k.add_child(Kit.label(" E ", 22, Kit.INK, true))
	var sv := Kit.col(-2); sr.add_child(sv)
	_slot_name = Kit.label("", 22, Kit.CREAM, true); sv.add_child(_slot_name)
	_slot_help = Kit.label("", 16, Kit.DIM, false, true); sv.add_child(_slot_help)
	# messages
	_big = Kit.outline(Kit.label("", 64, Kit.CREAM, true), 16); _small = Kit.outline(Kit.label("", 25, Kit.CREAM, false, true), 8)
	for l in [_big, _small]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _root.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_big.offset_top = 170; _big.offset_bottom = 260; _small.offset_top = 262; _small.offset_bottom = 300
	_prompt = Kit.outline(Kit.label("", 23, Kit.CREAM, false, true), 8); _prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _root.add_child(_prompt)
	_pin(_prompt, Vector2(0.5, 1), Vector2(0, -90))

func _wrap(c: Control) -> Control:
	_root.add_child(c); return c

func _pin(c: Control, a: Vector2, off: Vector2) -> void:
	c.anchor_left = a.x; c.anchor_right = a.x; c.anchor_top = a.y; c.anchor_bottom = a.y
	c.grow_horizontal = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(a.x * 2)]
	c.grow_vertical = [Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN][int(a.y * 2)]
	c.offset_left = off.x; c.offset_right = off.x; c.offset_top = off.y; c.offset_bottom = off.y

func round_info(t: String) -> void: _round.text = t

func clock(secs: float) -> void:
	var s := maxi(0, ceili(secs)); var was := _timer.text
	_timer.text = "%d:%02d" % [s / 60, s % 60]
	_timer.add_theme_color_override("font_color", Kit.RED if s <= 10 else Kit.CREAM)
	if s <= 10 and s > 0 and was != _timer.text: Sfx.play("tick")

func scores(list: Array, me: int, names: Dictionary) -> void:
	for c in _scores.get_children(): c.queue_free()
	var l := list.duplicate(); l.sort_custom(func(a, b): return a[1] > b[1])
	for s in l:
		var st := Kit.box(Color(Kit.INK, 0.82), 8, 8); st.border_color = Kit.SEATS[s[0]]; st.border_width_right = 8; st.content_margin_right = 18; st.content_margin_left = 14
		var p := Kit.panel(st); var r := Kit.row(18); p.add_child(r)
		var n := Kit.label(names.get(s[0], "?") + (" (you)" if s[0] == me else ""), 19, Kit.CREAM, false, true); n.custom_minimum_size.x = 170; n.clip_text = true; r.add_child(n)
		var v := Kit.label(str(s[1]), 21, Kit.CREAM, true); v.custom_minimum_size.x = 70; v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; r.add_child(v)
		_scores.add_child(p)

func feed(text: String, color := Kit.CREAM) -> void:
	var p := Kit.panel(Kit.box(Color(Kit.INK, 0.82), 8, 8)); p.add_child(Kit.label(text, 18, color, false, true)); _feed.add_child(p)
	if _feed.get_child_count() > 5: _feed.get_child(0).queue_free()
	var t := p.create_tween(); t.tween_interval(6.0); t.tween_property(p, "modulate:a", 0.0, 0.5); t.tween_callback(p.queue_free)

func shout(big: String, small := "", color := Kit.CREAM, secs := 2.6) -> void:
	_toast_id += 1
	var id := _toast_id
	_big.text = big; _small.text = small; _big.add_theme_color_override("font_color", color)
	_big.modulate.a = 1; _small.modulate.a = 1
	_big.pivot_offset = _big.size / 2; _big.scale = Vector2.ONE * 1.25
	create_tween().tween_property(_big, "scale", Vector2.ONE, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	await get_tree().create_timer(secs).timeout
	if id != _toast_id: return
	var t := create_tween().set_parallel(); t.tween_property(_big, "modulate:a", 0.0, 0.3); t.tween_property(_small, "modulate:a", 0.0, 0.3)

func target(d: Variant) -> void:
	_card.visible = d != null
	if d == null: return
	_t_name.text = d.name; _t_outfit.text = Outfits.title(d.outfit)
	if _doll == null: _doll = Rig.new(); _view.add_child(_doll); _doll.rotation.y = 0.35
	if d.outfit < Outfits.PROP: _doll.dress(d.outfit, d.skin)
	_doll.visible = d.outfit < Outfits.PROP
	_card.modulate = Color(2, 2, 2); create_tween().tween_property(_card, "modulate", Color.WHITE, 0.4)

func style(v: float) -> void:
	_style_bar.value = v
	_style_lbl.text = "Bonk now: %s" % ("Masterpiece" if v >= 95 else ("Smooth" if v >= 60 else ("Decent" if v >= 25 else "Sloppy")))

var lite := false # King Thief borrows this HUD without the hunting parts
var columns := [["Hits", "kills"], ["Stuns", "stuns"], ["Oops", "oops"]]
var GADGETS := [["Boombox", "Everyone nearby has to dance"], ["Smoke bomb", "Nobody can be hit inside it"], ["Decoys", "Three people dressed as you"], ["Quick change", "A new disguise, right now"], ["Banana peel", "For whoever's behind you"]]
func gadget(g: int) -> void:
	_slot.visible = g >= 0
	if g >= 0: _slot_name.text = GADGETS[g][0]; _slot_help.text = GADGETS[g][1]

## Big rule cards while everyone mingles; they go away when the hunt starts.
func modifiers(ids: Array) -> void:
	for c in _mods.get_children(): c.queue_free()
	for id in ids:
		var p := Kit.panel(Kit.box(Kit.CREAM, 10, 14)); _mods.add_child(p)
		var r := Kit.row(18); p.add_child(r)
		var t := Kit.label(Mods.title(id), 26, Kit.RED, true); t.custom_minimum_size.x = 260; r.add_child(t)
		r.add_child(Kit.wrap(Kit.label(Mods.rule(id), 20, Kit.INK, false, true), 430))

func ballot(ids: Array) -> void:
	_vote_cards.clear(); mine = -1
	if ids.is_empty() or _over == null: return
	var v: Control = _over.get_child(0).get_child(0)
	v.add_child(Kit.label("Vote for the next round: press 1, 2 or 3", 21, Kit.CREAM, false, true))
	_vote_row = Kit.row(12); v.add_child(_vote_row)
	for i in ids.size():
		var p := Kit.panel(Kit.box(Kit.INK2, 10, 14)); p.custom_minimum_size = Vector2(250, 150); _vote_row.add_child(p)
		var c := Kit.col(4); p.add_child(c)
		c.add_child(Kit.label("%d  %s" % [i + 1, Mods.title(ids[i])], 21, Kit.YELLOW, true))
		var why := Kit.wrap(Kit.label(Mods.rule(ids[i]), 16)); why.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.add_child(why)
		var n := Kit.label("", 17, Kit.CREAM, false, true); c.add_child(n)
		_vote_cards.append([p, n])

func votes(n: Array) -> void:
	for i in _vote_cards.size():
		if not is_instance_valid(_vote_cards[i][0]): return
		_vote_cards[i][1].text = "" if n[i] == 0 else ("1 vote" if n[i] == 1 else "%d votes" % n[i])
		_vote_cards[i][0].add_theme_stylebox_override("panel", Kit.box(Color("4a3a6b") if i == mine else Kit.INK2, 10, 14, Kit.YELLOW, 3 if i == mine else 0))

func mission(t: String) -> void: _task.visible = t != ""; _task_lbl.text = t; _task_bar.value = 0
func mission_progress(v: float) -> void: _task_bar.value = v

func hush() -> void:
	_toast_id += 1
	_big.modulate.a = 0; _small.modulate.a = 0

func prompt(t: String) -> void: _prompt.text = t
func dim(a: float) -> void: create_tween().tween_property(_dark, "color:a", a, 0.2)

func heart(level: float, dt: float) -> void:
	pulse.level = lerpf(pulse.level, level, 1.0 - exp(-dt * 5)); pulse.beat = maxf(0, pulse.beat - dt * 2.4)
	if pulse.level > 0.06:
		_beat_t -= dt
		if _beat_t <= 0:
			_beat_t = lerpf(1.25, 0.42, pulse.level); pulse.beat = 1.0; Sfx.play("heart", lerpf(-12, 2, pulse.level))
	pulse.queue_redraw()

func table(d: Array, title: String, sub: String, final: bool, buttons: Array = []) -> void:
	clear_table()
	_card.visible = false; radar.visible = false; _prompt.text = ""
	_over = CenterContainer.new(); _root.add_child(_over); Kit.fill(_over)
	if final: # keep the podium in view
		_over.anchor_left = 0.54
	var p := Kit.panel(Kit.box(Color(Kit.INK, 0.94), 14, 32)); _over.add_child(p)
	var v := Kit.col(14); p.add_child(v)
	v.add_child(Kit.label(title, 44, Kit.YELLOW, true)); v.add_child(Kit.label(sub, 20, Kit.DIM, false, true))
	var g := GridContainer.new(); g.columns = 6; g.add_theme_constant_override("h_separation", 26); g.add_theme_constant_override("v_separation", 12); v.add_child(g)
	for h in ["", "Player"] + columns.map(func(c): return c[0]) + ["Score"]: g.add_child(Kit.label(h, 17, Kit.DIM, false, true))
	for i in d.size():
		var r: Dictionary = d[i]
		g.add_child(Kit.label(str(i + 1), 28, Kit.SEATS[r.seat], true))
		var n := Kit.label(r.name, 24, Kit.CREAM, false, true); n.custom_minimum_size.x = 260; n.clip_text = true
		var nv := Kit.col(-3); nv.add_child(n); g.add_child(nv)
		if final: nv.add_child(Kit.label(r.award, 17, Kit.YELLOW, false, true))
		for k in columns.map(func(c): return c[1]): g.add_child(Kit.label(str(r[k]), 24))
		g.add_child(Kit.label(str(r.score), 28, Kit.CREAM, true))
	var b := Kit.row(); v.add_child(b)
	for x in buttons: b.add_child(x)

func clear_table() -> void:
	if _over: _over.queue_free(); _over = null
	radar.visible = not lite

func set_playing(on: bool) -> void:
	radar.visible = on and not lite; top.visible = on; _scores.visible = on; _feed.visible = on
	_feed.visible = true
	if not on: _card.visible = false; _slot.visible = false; _task.visible = false

func toggle_menu(resume: Callable, quit: Callable) -> void:
	if menu: menu.queue_free(); menu = null; return
	menu = ColorRect.new(); menu.color = Color(Kit.INK, 0.6); _root.add_child(menu); Kit.fill(menu)
	var c := CenterContainer.new(); menu.add_child(c); Kit.fill(c)
	var p := Kit.panel(Kit.box(Kit.INK, 14, 32)); c.add_child(p)
	var v := Kit.col(14); v.custom_minimum_size.x = 420; p.add_child(v)
	v.add_child(Kit.label("Paused for you only", 28, Kit.CREAM, true))
	v.add_child(Kit.label("The match is still running.", 18, Kit.DIM))
	v.add_child(Kit.label("Mouse speed", 18, Kit.CREAM, false, true))
	var s := HSlider.new(); s.min_value = 0.2; s.max_value = 3; s.step = 0.05; s.value = App.look_speed; s.value_changed.connect(func(x): App.look_speed = x); v.add_child(s)
	v.add_child(Kit.label("Volume", 18, Kit.CREAM, false, true))
	var o := HSlider.new(); o.max_value = 1; o.step = 0.05; o.value = App.volume; o.value_changed.connect(func(x): App.volume = x; App.apply()); v.add_child(o)
	v.add_child(Kit.button("Keep playing", resume, true)); v.add_child(Kit.button("End match for everyone" if Net.is_host else "Leave the party", quit))
