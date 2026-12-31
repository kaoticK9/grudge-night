extends SceneTree
## Renders the launcher picture and icon from the real game. Needs a display.
const Plaza = preload("res://games/hitlist/plaza.gd")
const Rig = preload("res://games/hitlist/rig.gd")
func rig(o, sk, p: Vector2, face: Vector2, st):
	var r = Rig.new(); root.add_child(r); r.dress(o, sk); r.position = Vector3(p.x, 0, p.y)
	r.rotation.y = atan2(-(face - p).x, -(face - p).y); r.set_state(st); r._t = 1.0; return r
func _initialize(): go()
func go():
	var w = Node3D.new(); root.add_child(w); Plaza.build(w, false)
	var cam = Camera3D.new(); root.add_child(cam); cam.fov = 42
	cam.look_at_from_position(Vector3(-1.0, 1.75, 14.2), Vector3(-1.5, 1.35, 6)); cam.current = true
	var rs = []
	# a hunter creeping up on a fisherman, among other fishermen
	rs.append(rig(1, 0, Vector2(-1.1, 9.2), Vector2(0.4, 15), Rig.IDLE))
	var h = rig(3, 1, Vector2(-2.15, 8.7), Vector2(-1.1, 9.4), Rig.SWING); rs.append(h)
	seed(4)
	for i in 34:
		var p = Vector2(randf_range(-10, 8), randf_range(-10, 7.6))
		if not Plaza.is_open(p, 0.6): continue
		rs.append(rig([1, 0, 5, 6, 2, 7, 8, 10, 11, 4, 1, 9][i % 12], i % 4, p, p + Vector2.from_angle(randf() * TAU), [0, 0, 1, 2][i % 4]))
	rs.append(rig(6, 2, Vector2(1.5, 8.6), Vector2(0.4, 14), Rig.LOOK)); rs.append(rig(1, 3, Vector2(-4.4, 7.4), Vector2(-2, 14), Rig.WAVE)); rs.append(rig(7, 2, Vector2(3.4, 7.6), Vector2(2, 14), Rig.DANCE))
	for i in 20:
		await process_frame
		for r in rs: r.animate(0.01)
	root.get_texture().get_image().save_png("res://art/hitlist.png")
	# icon: the hammer-swinging banker, close up
	for r in rs: if r != h: r.visible = false
	w.visible = false
	h.rotation.y = PI + 0.5; h.position = Vector3(0, 0, 0)
	cam.look_at_from_position(Vector3(-0.1, 1.9, 2.9), Vector3(-0.1, 1.62, 0))
	var bg = Environment.new(); bg.background_mode = Environment.BG_COLOR; bg.background_color = Color("f0442e"); bg.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; bg.ambient_light_color = Color.WHITE; bg.ambient_light_energy = 0.7
	cam.environment = bg
	var sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-30, 25, 0); root.add_child(sun)
	h.state = Rig.IDLE; h._since = 0.0; h.set_state(Rig.SWING)
	for i in 6: await process_frame; h.animate(0.012)
	var im = root.get_texture().get_image(); var s = im.get_height()
	im = im.get_region(Rect2i((im.get_width() - s) / 2, 0, s, s)); im.resize(256, 256, Image.INTERPOLATE_LANCZOS); im.save_png("res://art/icon.png")
	quit()
