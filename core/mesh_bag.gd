extends RefCounted
## Glues lots of simple shapes into one vertex-coloured mesh, so a whole plaza is one draw call.
var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var idx := PackedInt32Array()
static var _mat: StandardMaterial3D

static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
	return _mat

func add(m: PrimitiveMesh, at: Transform3D, col: Color) -> void:
	var a := m.get_mesh_arrays()
	var base := v.size()
	var b := at.basis.inverse().transposed()
	for p in a[Mesh.ARRAY_VERTEX]: v.append(at * p)
	for q in a[Mesh.ARRAY_NORMAL]:
		n.append((b * q).normalized())
		c.append(col)
	for i in a[Mesh.ARRAY_INDEX]: idx.append(base + i)

func box(p: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var m := BoxMesh.new(); m.size = size
	add(m, Transform3D(Basis.from_euler(rot), p), col)

func cyl(p: Vector3, r_top: float, r_bot: float, h: float, col: Color, sides := 12, rot := Vector3.ZERO) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r_top; m.bottom_radius = r_bot; m.height = h; m.radial_segments = sides; m.rings = 1
	add(m, Transform3D(Basis.from_euler(rot), p), col)

func ball(p: Vector3, r: float, col: Color, squash := Vector3.ONE, seg := 12) -> void:
	var m := SphereMesh.new()
	m.radius = r; m.height = r * 2.0; m.radial_segments = seg; m.rings = maxi(4, seg / 2)
	add(m, Transform3D(Basis.from_scale(squash), p), col)

func pill(p: Vector3, r: float, h: float, col: Color, rot := Vector3.ZERO) -> void:
	var m := CapsuleMesh.new()
	m.radius = r; m.height = h; m.radial_segments = 10; m.rings = 3
	add(m, Transform3D(Basis.from_euler(rot), p), col)

func commit() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, material())
	return m
