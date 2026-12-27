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

# ---------- split-screen copies: the house in pieces (house_builder.gd _commit) ----------

const L = preload("res://scripts/house_layout.gd")

const WHOLE := 600     # a batch with fewer triangles stays one mesh
const LEAST := 250     # a smaller piece joins the batch's rest: a draw call costs more than it saves
const BLOCK := 13.0    # m: the house (floor by floor) and what is round it, coarse far away
const FAR_BLOCK := 60.0
const REST := 0

# The pieces of one batch ([verts, normals, indices, box or null], add_mesh) -> [[verts, normals, indices], ...], the same
# triangles in blocks, so that what is out of view is not drawn. (By room, for room_sight.gd, was tried: too few faces
# per room and material to pay for the draw calls.) Most pieces go as a whole, without a look at each triangle.
static func cut(pieces: Array) -> Array:
	var count := 0
	for c: Array in pieces:
		count += (c[2] as PackedInt32Array).size() / 3
	var out := {}   # block -> [verts, normals, indices]
	for c: Array in pieces:
		if count < WHOLE:
			_add(out, REST, c[0], c[1], c[2])
		else:
			_sort(out, c[0], c[1], c[2], c[3])
	for key: int in out.keys():
		if key != REST and out[key][2].size() < LEAST * 3:
			var p: Array = out[key]
			out.erase(key)
			_add(out, REST, p[0], p[1], p[2])
	return out.values()

# Into the block of its middle; a wide mesh (long wall, ground, all the windows of the street) triangle by triangle.
static func _sort(out: Dictionary, v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, box: Variant) -> void:
	if idx.is_empty():
		return
	if box == null:
		box = AABB(v[0], Vector3.ZERO)
		for p: Vector3 in v:
			box = (box as AABB).expand(p)
	if (box as AABB).get_longest_axis_size() <= BLOCK * 1.5:
		_add(out, _block((box as AABB).get_center()), v, n, idx)
		return
	var tris := {}   # block -> PackedInt32Array of first indices
	for t in range(0, idx.size(), 3):
		var key := _block((v[idx[t]] + v[idx[t + 1]] + v[idx[t + 2]]) / 3.0)
		if not tris.has(key):
			tris[key] = PackedInt32Array()
		tris[key].append(t)
	var at := PackedInt32Array()   # old vertex -> new one
	at.resize(v.size())
	for key: int in tris:
		at.fill(-1)
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var pi := PackedInt32Array()
		for t: int in tris[key]:
			for k in 3:
				var i := idx[t + k]
				if at[i] < 0:
					at[i] = pv.size()
					pv.append(v[i])
					pn.append(n[i])
				pi.append(at[i])
		_add(out, key, pv, pn, pi)

# A piece of add_mesh into the shadow shell: a box as its 12 triangles, anything else as it is. In blocks, so that each of
# the moon's two passes only draws what is near; a box that spans many stays in the rest. out: block -> arrays.
static func shell(out: Dictionary, c: Array) -> void:
	if c[3] == null:
		_sort(out, c[0], c[1], c[2], null)
		return
	var bb: AABB = c[3]
	var a := box(bb.size)
	var v: PackedVector3Array = Transform3D(Basis(), bb.get_center()) * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	_add(out, _block(bb.get_center()) if bb.get_longest_axis_size() <= BLOCK * 1.5 else REST, v, a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_INDEX])

static func _block(p: Vector3) -> int:
	var near := p.x > -39.0 and p.x < 52.0 and p.z > -39.0 and p.z < 52.0
	var s := BLOCK if near else FAR_BLOCK
	var floor_ := 0
	if p.x > L.X0 and p.x < L.W and p.z > L.N and p.z < L.D:
		floor_ = 1 + L.level_at(p.y)
	return (1000 if near else 100000) + floor_ * 10000 + (floori((p.x + 2.0) / s) + 20) * 100 + floori((p.z + 3.0) / s) + 20

static func _add(out: Dictionary, key: int, v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array) -> void:
	if idx.is_empty():
		return
	if not out.has(key):
		out[key] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	var p: Array = out[key]
	var base: int = p[0].size()
	p[0].append_array(v)
	p[1].append_array(n)
	for i: int in idx:
		p[2].append(i + base)

# The parts of one piece of furniture that share a material become one mesh each. Only plain meshes side by side under
# the same node: what has a name, a script, children, a group or a mark stays as it is. boxes: parts inside one of these
# (in the piece's space) are kept apart from the others, so that a click box still lights up what is in it (highlight.gd).
static func piece(root: Node3D, boxes: Array) -> void:
	for p: Node in [root] + root.find_children("*", "Node3D", true, false).filter(func(c: Node) -> bool: return not c is MeshInstance3D):
		if p.get_script() != null and p != root:
			continue
		var groups := {}
		for c: Node in p.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.mesh == null or mi.get_child_count() > 0 or mi.get_script() != null or not mi.visible \
					or not mi.get_meta_list().is_empty() or not mi.get_groups().is_empty() or not String(mi.name).begins_with("@"):
				continue
			var m := mi.material_override as ShaderMaterial
			if m == null or m.get_shader_parameter("decal") != null:
				continue
			var bb: AABB = (mi.transform if p == root else (p as Node3D).transform * mi.transform) * mi.mesh.get_aabb()
			bb = bb.grow(0.005)
			var within := 0
			for i in boxes.size():
				if (boxes[i] as AABB).grow(0.06).intersection(bb).get_volume() >= 0.7 * bb.get_volume():
					within = i + 1
					break
			var key := [m, mi.cast_shadow, within]
			if not groups.has(key):
				groups[key] = []
			groups[key].append(mi)
		for key: Array in groups:
			var list: Array = groups[key]
			if list.size() < 2:
				continue
			var all: RefCounted = new()
			for mi: MeshInstance3D in list:
				all.add(mi.mesh, mi.transform)
			var one := MeshInstance3D.new()
			one.mesh = all.commit()
			one.material_override = key[0]
			one.cast_shadow = key[1]
			p.add_child(one)
			for mi: MeshInstance3D in list:
				p.remove_child(mi)
				mi.free()
