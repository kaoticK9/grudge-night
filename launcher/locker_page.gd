extends VBoxContainer
## Your hammers and your numbers.
const Kit = preload("res://launcher/skin.gd")
const Locker = preload("res://core/locker.gd")

func _ready() -> void:
	add_theme_constant_override("separation", 16); _show()

func _show() -> void:
	for c in get_children(): remove_child(c); c.queue_free()
	add_child(Kit.label("Hammers", 36, Kit.CREAM, true))
	var s: Dictionary = Locker.stats
	var r := Kit.row(12); add_child(r)
	for q in [["Matches", "matches"], ["Wins", "wins"], ["Bonks", "bonks"], ["Best bonk", "best"], ["Missions", "missions"], ["Innocents", "oops"]]:
		var p := Kit.panel(Kit.box(Kit.INK2, 10, 14)); r.add_child(Kit.grow(p)); var v := Kit.col(-2); p.add_child(v); v.add_child(Kit.label(str(s.get(q[1], 0)), 32, Kit.YELLOW, true)); v.add_child(Kit.label(q[0], 16, Kit.DIM, false, true))
	add_child(Kit.label("What you swing in Hitlist and King Thief. Everyone sees it.", 20, Kit.DIM))
	var sc := ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; add_child(sc)
	var g := GridContainer.new(); g.columns = 4; g.add_theme_constant_override("h_separation", 14); g.add_theme_constant_override("v_separation", 14); sc.add_child(Kit.grow(g))
	for i in Locker.HAMMERS.size(): g.add_child(_card(i))

func _card(i: int) -> Control:
	var h: Array = Locker.HAMMERS[i]; var ok := Locker.unlocked(i); var on := Locker.chosen == i
	var b := Button.new(); b.custom_minimum_size = Vector2(0, 250); b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.disabled = not ok
	for st in ["normal", "hover", "pressed", "focus", "disabled"]: b.add_theme_stylebox_override(st, Kit.box(Color("24406e") if on else Kit.INK2, 12, 0, Kit.YELLOW, 3 if on or st == "hover" else 0))
	b.pressed.connect(func(): Locker.chosen = i; Locker.save(); Net.wear(i); Sfx.play("bonk", -8); _show())
	var v := Kit.col(4); b.add_child(v); Kit.fill(v, 10); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := SubViewportContainer.new(); box.stretch = true; box.size_flags_vertical = Control.SIZE_EXPAND_FILL; box.mouse_filter = Control.MOUSE_FILTER_IGNORE; v.add_child(box)
	var view := SubViewport.new(); view.own_world_3d = true; view.transparent_bg = true; view.msaa_3d = Viewport.MSAA_4X; box.add_child(view)
	var cam := Camera3D.new(); cam.fov = 32; view.add_child(cam); cam.look_at_from_position(Vector3(0, -1.05, -3.1), Vector3(0, -1.05, 0))
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-35, 150, 0); sun.light_energy = 0.9; view.add_child(sun)
	var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; we.environment.ambient_light_color = Color.WHITE; we.environment.ambient_light_energy = 0.55; view.add_child(we)
	var m := MeshInstance3D.new(); m.mesh = Locker.mesh(i); m.rotation = Vector3(0, 0.6, 0); view.add_child(m)
	if not ok:
		var dark := StandardMaterial3D.new(); dark.albedo_color = Color("120e1a"); dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.material_override = dark
	var n := Kit.label(h[1], 18, Kit.CREAM if ok else Kit.DIM, true); n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(n)
	var t := Kit.label("In your hands" if on else ("" if ok else "%d of %d %s" % [Locker.stats.get(h[2], 0), h[3], Locker.WORDS[h[2]]]), 15, Kit.YELLOW if on else Kit.DIM, false, true); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; v.add_child(t)
	return b
