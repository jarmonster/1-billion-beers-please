# Low-poly shapes for the plants (scripts/props/plants.gd): flat faces with a colour each, one part per material.
extends RefCounted

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

var parts := {}   # material -> Part
var alpha := 1.0  # COLOR.a (plant.gdshader)

# A number in [0, 1) that is always the same for the same i and s.
static func h1(i: float, s: float) -> float:
	return fposmod(sin(i * 12.9898 + s * 78.233) * 43758.5453, 1.0)

func _p(mat: String) -> Part:
	if not parts.has(mat):
		parts[mat] = Part.new()
	return parts[mat]

# Flat triangle turned away from `from`.
func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, from: Vector3, col: Color) -> void:
	var nn := (c - a).cross(b - a)
	if nn.length() < 1e-7:
		return
	var p := _p(mat)
	if nn.dot((a + b + c) / 3.0 - from) < 0.0:
		nn = -nn
		p.v.append_array([a, c, b])
	else:
		p.v.append_array([a, b, c])
	nn = nn.normalized()
	p.n.append_array([nn, nn, nn])
	var q := Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, alpha)
	p.c.append_array([q, q, q])

func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, from: Vector3, col: Color) -> void:
	tri(mat, a, b, c, from, col)
	tri(mat, a, c, d, from, col)

# Tapered tube along points; faces of neighbouring pieces share their corners.
func tube(mat: String, pts: Array, rad: Array, sides: int, col: Color) -> void:
	var rings := []
	var side := Vector3.RIGHT
	for i in pts.size():
		var d: Vector3 = ((pts[mini(i + 1, pts.size() - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
		side = (side - d * side.dot(d))
		if side.length() < 0.05:
			side = Vector3.BACK - d * d.z
		side = side.normalized()
		var up := d.cross(side)
		var ring := []
		for k in sides:
			var a := TAU * k / sides
			ring.append((pts[i] as Vector3) + (side * cos(a) + up * sin(a)) * float(rad[i]))
		rings.append(ring)
	for i in pts.size() - 1:
		var mid: Vector3 = ((pts[i] as Vector3) + (pts[i + 1] as Vector3)) * 0.5
		for k in sides:
			var j := (k + 1) % sides
			quad(mat, rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k], mid, col)

# grass: lit like the lawn it stands on
func lit_from_above() -> void:
	for p: Part in parts.values():
		p.n.fill(Vector3.UP)

static var _ico := {}

# unit ball of 20 (sub 0) or 80 (sub 1) faces
static func ico(sub: int) -> PackedVector3Array:
	if _ico.has(sub):
		return _ico[sub]
	var out := PackedVector3Array()
	if sub == 0:
		var g := (1.0 + sqrt(5.0)) * 0.5
		var p := [Vector3(-1, g, 0), Vector3(1, g, 0), Vector3(-1, -g, 0), Vector3(1, -g, 0), Vector3(0, -1, g), Vector3(0, 1, g),
			Vector3(0, -1, -g), Vector3(0, 1, -g), Vector3(g, 0, -1), Vector3(g, 0, 1), Vector3(-g, 0, -1), Vector3(-g, 0, 1)]
		for f: Array in [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
				[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]:
			for k: int in f:
				out.append((p[k] as Vector3).normalized())
	else:
		var src := ico(sub - 1)
		for i in range(0, src.size(), 3):
			var a := src[i]
			var b := src[i + 1]
			var c := src[i + 2]
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			out.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
	_ico[sub] = out
	return out

# Faceted mass of leaves: a ball pushed about, flat below; faces dark at the bottom and light on top.
func blob(mat: String, at: Vector3, r: Vector3, sub: int, jit: float, sd: float, dark: Color, light: Color, flat := 0.5, turn := 0.0) -> void:
	var src := ico(sub)
	var pts := PackedVector3Array()
	for p in src:
		var q := (p * 50.0).round()
		var k := 1.0 + jit * (2.0 * fposmod(sin(q.x * 12.9 + q.y * 78.2 + q.z * 37.7 + sd * 5.3) * 437.58, 1.0) - 1.0)
		var w := p.rotated(Vector3.UP, turn) * k
		w.y = maxf(w.y, -flat)
		pts.append(at + w * r)
	for i in range(0, pts.size(), 3):
		var nn := (src[i] + src[i + 1] + src[i + 2]).normalized()
		var t := clampf(nn.y * 0.5 + 0.42 + 0.42 * (fposmod(sin(i * 3.17 + sd) * 91.7, 1.0) - 0.5), 0.0, 1.0)
		tri(mat, pts[i], pts[i + 1], pts[i + 2], at, dark.lerp(light, t))

# A long body over the rectangle r ([x0, z0, x1, z1]) from cross-sections: sect(i) -> [Vector2(sideways, height) ..] from the
# left foot over the top to the right foot.
func run(mat: String, r: Array, step: float, sect: Callable, dark: Color, light: Color) -> void:
	var lx: float = float(r[2]) - float(r[0])
	var lz: float = float(r[3]) - float(r[1])
	var along := Vector3(1, 0, 0) if lx >= lz else Vector3(0, 0, 1)
	var side := Vector3(0, 0, 1) if lx >= lz else Vector3(1, 0, 0)
	var len := maxf(lx, lz)
	var o := Vector3(r[0], 0, r[1]) + side * minf(lx, lz) * 0.5
	var n := maxi(1, roundi(len / step))
	var rows := []
	for i in n + 1:
		var row := []
		for q: Vector2 in sect.call(i):
			row.append(o + along * (len * i / n) + side * q.x + Vector3(0, q.y, 0))
		rows.append(row)
	for i in n:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var mid := Vector3.ZERO
		for q: Vector3 in a + b:
			mid += q / (a.size() * 2.0)
		for k in a.size() - 1:
			var j := k + 1
			var nn := ((b[k] as Vector3) - (a[k] as Vector3)).cross((a[j] as Vector3) - (a[k] as Vector3)).normalized()
			var up := absf(nn.y) if ((a[k] as Vector3).y + (a[j] as Vector3).y) * 0.5 > mid.y else -absf(nn.y)
			for e in 2:
				var t := clampf(up * 0.55 + 0.32 + 0.25 * (h1(i * 13 + k * 3 + e, 2) - 0.5), 0.0, 1.0)
				tri(mat, a[k], b[k] if e == 0 else b[j], b[j] if e == 0 else a[j], mid, dark.lerp(light, t))
	for e: Array in [[rows[0], along], [rows[n], -along]]:   # ends
		var m := Vector3.ZERO
		for q: Vector3 in e[0]:
			m += q / float((e[0] as Array).size())
		for k in (e[0] as Array).size():
			tri(mat, m, e[0][k], e[0][(k + 1) % (e[0] as Array).size()], m + (e[1] as Vector3), dark.lerp(light, 0.25 + 0.2 * h1(k, 9)))

# Everything of another shape, placed by `xf` and tinted.
func add(o: RefCounted, xf: Transform3D, tint: Color) -> void:
	var turn := Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO)
	for mat: String in o.parts:
		var from: Part = o.parts[mat]
		var p := _p(mat)
		p.v.append_array(xf * from.v)
		for nn in turn * from.n:
			p.n.append(nn.normalized())
		if tint == Color.WHITE:
			p.c.append_array(from.c)
		else:
			for c in from.c:
				p.c.append(c * tint)

func mesh(mats: Dictionary) -> ArrayMesh:
	var out := ArrayMesh.new()
	for mat: String in parts:
		var p: Part = parts[mat]
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p.v
		a[Mesh.ARRAY_NORMAL] = p.n
		a[Mesh.ARRAY_COLOR] = p.c
		var st := SurfaceTool.new()   # corners that are alike only once: grass has 7 instead of 18 a blade
		st.create_from_arrays(a)
		st.index()
		st.commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mats[mat])
	return out
