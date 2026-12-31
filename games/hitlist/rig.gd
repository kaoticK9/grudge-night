extends Node3D
## One cartoon person. Players and crowd use exactly this, so nothing gives a player away.
const Outfits = preload("res://games/hitlist/outfits.gd")
const Bag = preload("res://core/mesh_bag.gd")
enum { IDLE, WAVE, DANCE, SWING, STUNNED, DEAD, HIDDEN, LOOK }

var outfit := 0
var skin := 0
var state := IDLE
var speed := 0.0
var _phase := randf() * TAU
var _t := randf() * 10.0
var _since := 0.0
var _holder := Node3D.new()
var _body := MeshInstance3D.new()
var _legs: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _hammer: MeshInstance3D
var _stars: MeshInstance3D
static var _hammer_mesh: ArrayMesh
static var _star_mesh: ArrayMesh

func _init() -> void:
	add_child(_holder)
	_holder.add_child(_body)
	for s in [-1, 1]:
		var l := MeshInstance3D.new(); l.position = Vector3(s * 0.15, 0.5, 0); _holder.add_child(l); _legs.append(l)
	for s in [-1, 1]:
		var a := MeshInstance3D.new(); a.position = Vector3(s * 0.29, 1.08, 0); _holder.add_child(a); _arms.append(a)

func dress(o: int, sk: int) -> void:
	outfit = o; skin = sk
	_body.mesh = Outfits.body(o, sk)
	var person := o < Outfits.PROP
	for q in _legs + _arms: q.visible = person
	if not person: return
	for l in _legs: l.mesh = Outfits.leg(o)
	for a in _arms: a.mesh = Outfits.arm(o, sk)

func set_shown(on: bool) -> void: _holder.visible = on

func tint(m: Material) -> void:
	for q in [_body] + _legs + _arms: q.material_override = m

func set_state(s: int) -> void:
	if s == state: return
	state = s
	_since = 0.0
	if s == SWING and _hammer == null:
		if _hammer_mesh == null:
			var b := Bag.new()
			b.cyl(Vector3(0, -0.75, 0), 0.04, 0.04, 0.8, Color("f2d49b"), 8)
			b.cyl(Vector3(0, -1.2, 0), 0.24, 0.24, 0.62, Color("e8392c"), 14, Vector3(PI / 2, 0, 0))
			for z in [-0.31, 0.31]: b.cyl(Vector3(0, -1.2, z), 0.27, 0.27, 0.09, Color("ffd23f"), 14, Vector3(PI / 2, 0, 0))
			_hammer_mesh = b.commit()
		_hammer = MeshInstance3D.new(); _hammer.mesh = _hammer_mesh; _arms[1].add_child(_hammer)
	if _hammer: _hammer.visible = s == SWING
	if s == STUNNED and _stars == null:
		if _star_mesh == null:
			var b := Bag.new()
			for i in 4: b.ball(Vector3(cos(i * PI / 2) * 0.42, 0, sin(i * PI / 2) * 0.42), 0.075, Color("ffe14d"), Vector3.ONE, 6)
			_star_mesh = b.commit()
		_stars = MeshInstance3D.new(); _stars.mesh = _star_mesh; _stars.position.y = 2.0; add_child(_stars)
	if _stars: _stars.visible = s == STUNNED

func animate(dt: float) -> void:
	if outfit >= Outfits.PROP and state != DEAD: # objects don't breathe
		_holder.position.y = 0.0; _holder.rotation = Vector3.ZERO; _holder.scale = Vector3.ONE
		return
	_t += dt; _since += dt
	var hop := 0.0; var lean := Vector3.ZERO; var scl := Vector3.ONE
	var al := Vector3(0, 0, -0.16); var ar := Vector3(0, 0, 0.16)
	var ll := 0.0; var lr := 0.0
	if state == DEAD:
		var k := clampf(_since / 0.09, 0, 1)
		var wob := exp(-_since * 7.0) * sin(_since * 34.0) * 0.12
		scl = Vector3(lerpf(1, 1.75 + wob, k), lerpf(1, 0.07, k), lerpf(1, 1.75 - wob, k))
	elif state == STUNNED:
		lean = Vector3(sin(_t * 5.0) * 0.16, 0, cos(_t * 4.1) * 0.2)
		al = Vector3(0.3, 0, -0.5); ar = Vector3(0.3, 0, 0.5)
		if _stars: _stars.rotation.y += dt * 5.0
	elif speed > 0.25:
		var run := clampf((speed - 2.4) / 2.2, 0, 1)
		_phase += dt * lerpf(9.0, 15.0, run) * clampf(speed / 2.0, 0.5, 1.4)
		var s := sin(_phase); var amp := lerpf(0.55, 1.0, run) * clampf(speed / 1.6, 0.3, 1.0)
		ll = s * amp; lr = -s * amp
		al.x = -s * amp * 0.8; ar.x = s * amp * 0.8
		hop = absf(cos(_phase)) * lerpf(0.045, 0.11, run)
		lean = Vector3(-0.05 - run * 0.2, 0, s * 0.04)
	else:
		scl.y = 1.0 + sin(_t * 2.1) * 0.012
		match state:
			WAVE: ar = Vector3(0, 0, 2.6 + sin(_t * 11.0) * 0.35); lean.z = 0.05
			DANCE:
				var b := _t * 7.4
				hop = absf(sin(b)) * 0.13
				lean = Vector3(0, sin(b * 0.5) * 0.5, sin(b) * 0.12)
				al = Vector3(0, 0, -1.7 - sin(b) * 0.9); ar = Vector3(0, 0, 1.7 - sin(b) * 0.9)
			LOOK: lean = Vector3(0, sin(_t * 3.0) * 0.35, 0); al = Vector3(1.9, 0, 0.35); ar = Vector3(1.9, 0, -0.35)
	if state == SWING:
		var k := clampf(_since / 0.3, 0, 1)
		ar = Vector3(lerpf(3.3, 0.5, ease(k, 3.5)), 0, 0)
		lean.x = lerpf(0.15, -0.35, ease(k, 3.5))
	var f := 1.0 - exp(-dt * 22.0)
	_holder.position.y = lerpf(_holder.position.y, hop, f)
	_holder.rotation = _holder.rotation.lerp(lean, f)
	_holder.scale = scl if state == DEAD else _holder.scale.lerp(scl, f)
	_legs[0].rotation.x = ll; _legs[1].rotation.x = lr
	_arms[0].rotation = _arms[0].rotation.lerp(al, f)
	_arms[1].rotation = ar if state == SWING else _arms[1].rotation.lerp(ar, f)
