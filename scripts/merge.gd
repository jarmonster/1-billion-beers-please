# Many primitive meshes -> one (positions and normals; the psx shader textures by position). SurfaceTool.append_from fetches
# every part back from the graphics card, which costs milliseconds each; and so does get_mesh_arrays(). Here every
# shape is fetched once and kept: box() stretches one unit box, of() keeps the others by their measurements.
extends RefCounted

static var _shapes := {}

# Mesh arrays (positions, normals, indices) of a box with so many extra cuts per side.
static func box(size: Vector3, w := 0, h := 0, d := 0) -> Array:
	var key := Vector3i(w, h, d)
	if not _shapes.has(key):
		var m := BoxMesh.new()
		m.size = Vector3.ONE
		m.subdivide_width = w
		m.subdivide_height = h
		m.subdivide_depth = d
		_shapes[key] = m.get_mesh_arrays()
	var a: Array = _shapes[key].duplicate()
	a[Mesh.ARRAY_VERTEX] = Transform3D(Basis.from_scale(size), Vector3.ZERO) * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	return a

static func of(m: PrimitiveMesh) -> Array:
	if m is BoxMesh:
		return box(m.size, m.subdivide_width, m.subdivide_height, m.subdivide_depth)
	if not m is CylinderMesh:
		return m.get_mesh_arrays()
	var key := [m.bottom_radius, m.top_radius, m.height, m.radial_segments, m.rings, m.cap_top, m.cap_bottom]
	if not _shapes.has(key):
		_shapes[key] = m.get_mesh_arrays()
	return _shapes[key]

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _i := PackedInt32Array()

func add(m: Mesh, xf := Transform3D.IDENTITY) -> void:
	var a: Array = of(m) if m is PrimitiveMesh else m.surface_get_arrays(0)
	var base := _v.size()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	_v.append_array(xf * v)
	var n: PackedVector3Array = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	if not xf.basis.is_equal_approx(xf.basis.orthonormalized()):
		for k in n.size():
			n[k] = n[k].normalized()
	_n.append_array(n)
	if a[Mesh.ARRAY_INDEX] != null:
		for k: int in a[Mesh.ARRAY_INDEX]:
			_i.append(base + k)
	else:
		for k in v.size():
			_i.append(base + k)

func commit() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_INDEX] = _i
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out
