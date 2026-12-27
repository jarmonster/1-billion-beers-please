# Catalogue module "game_tables" (contract: catalog.gd): the two tables of the three acts.
#   pong_living1..3: the flat's living room table, beer pong is played on it (turned oak, farmhouse planks, worn paint).
#   cage_garage1..3: the table in the garage, rage cage (workbench, plywood on sawhorses, folding beer garden table).
# Measures, colliders and "Cup<i>" nodes as in games.gd; hiding the cups leaves a clean table. Patterns, seams and stains
# are triangles of the top itself (one grid, shared points), nothing lies on it.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Games = preload("res://scripts/props/games.gd")

const ITEMS := {
	"pong_living1": {"name": "Oak table, turned legs", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.95, 0.72, 0.48), "solid": true},
	"pong_living2": {"name": "Farmhouse table", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.82, 0.6, 0.42), "solid": true},
	"pong_living3": {"name": "Painted table", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.42, 0.6, 0.55), "solid": true},
	"cage_garage1": {"name": "Workbench", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.62, 0.5, 0.38), "solid": true},
	"cage_garage2": {"name": "Board on sawhorses", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(1.05, 0.92, 0.68), "solid": true},
	"cage_garage3": {"name": "Folding beer garden table", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(1.15, 0.66, 0.22), "solid": true},
}

const STEEL := Color(0.45, 0.45, 0.5)   # on "metal"

static func build(type: String, p: Prop) -> void:
	var c := p.color
	match type:
		"pong_living1": _oak(p, c)
		"pong_living2": _farm(p, c)
		"pong_living3": _painted(p, c)
		"cage_garage1": _bench(p, c)
		"cage_garage2": _horses(p, c)
		"cage_garage3": _folding(p, c)
	p.add_collider(Vector3(0, p.size.y - Games.TABLE_TOP / 2, 0), Vector3(p.size.x, Games.TABLE_TOP, p.size.z))
	p.add_collider(Vector3(0, (p.size.y - Games.TABLE_TOP) / 2, 0), Vector3(p.size.x - 0.3, p.size.y - Games.TABLE_TOP, p.size.z - 0.1))
	Games.cups("beer_pong" if type.begins_with("pong") else "rage_cage", p)

# ---- living room ----

# Oiled oak: round corners, broad boards, turned legs.
static func _oak(p: Prop, c: Color) -> void:
	var zs := _rows(4, 0.006)
	_top(p, [-1.2, -1.17, -1.09, -0.4, 0.4, 1.09, 1.17, 1.2], zs, 0.715, 0.11,
		[["oak", c * 1.12], ["oak", c * 0.98], ["oak", c * 0.7]],
		func(m: Vector2) -> int:
			var u := fposmod(m.y + 0.6, 0.3)
			return 2 if u < 0.006 or u > 0.294 else int((m.y + 0.6) / 0.3) % 2)
	_apron(p, 1.05, 0.47, 0.625, 0.72, "oak", c * 0.82)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var x := sx * 1.05
			var z := sz * 0.47
			_bx(p, Vector3(x - 0.05, 0.57, z - 0.05), Vector3(x + 0.05, 0.722, z + 0.05), "oak", c * 0.95)
			_lathe(p, x, z, [[0.0, 0.022], [0.07, 0.036], [0.1, 0.024], [0.17, 0.032], [0.42, 0.054], [0.51, 0.026], [0.575, 0.047]], 8, "oak", c * 0.95)

# Long farmhouse table: five thick planks between two cross boards, square legs, a low stretcher.
static func _farm(p: Prop, c: Color) -> void:
	_top(p, [-1.2, -1.07, -1.062, -0.36, 0.36, 1.062, 1.07, 1.2], _rows(5, 0.008), 0.7, 0.012,
		[["pine", c * 1.05], ["pine", c * 0.86], ["pine", c * 0.95], ["pine", c * 0.42]],
		func(m: Vector2) -> int:
			if absf(m.x) > 1.07:
				return 2
			var u := fposmod(m.y + 0.6, 0.24)
			if u < 0.008 or u > 0.232 or absf(m.x) > 1.062:
				return 3
			return [0, 1, 2, 0, 1][clampi(int((m.y + 0.6) / 0.24), 0, 4)])
	_apron(p, 1.06, 0.46, 0.61, 0.71, "pine", c * 0.7)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 1.06
		for sz: float in [-1.0, 1.0]:
			_bx(p, Vector3(x - 0.055, 0, sz * 0.46 - 0.055), Vector3(x + 0.055, 0.71, sz * 0.46 + 0.055), "beam", c * 1.3)
		_bx(p, Vector3(x - 0.03, 0.12, -0.45), Vector3(x + 0.03, 0.19, 0.45), "pine", c * 0.7)
	_bx(p, Vector3(-1.05, 0.13, -0.035), Vector3(1.05, 0.18, 0.035), "pine", c * 0.75)

# Painted kitchen-style table: the paint of the top is rubbed through to the wood, a drawer, tapered legs with bare feet.
static func _painted(p: Prop, c: Color) -> void:
	var wear := [Vector3(-0.62, 0.55, 0.19), Vector3(0.62, -0.57, 0.17), Vector3(0.55, 0.57, 0.12), Vector3(-1.19, -0.3, 0.2),
		Vector3(1.19, 0.56, 0.16), Vector3(-0.35, -0.24, 0.09), Vector3(0.3, 0.2, 0.11), Vector3(-1.1, 0.57, 0.1)]
	_top(p, _steps(-1.2, 1.2, 18), _steps(-0.6, 0.6, 9), 0.715, 0.05,
		[["trim", c], ["oak", Color(0.8, 0.62, 0.42)], ["trim", c * 1.18]],
		func(m: Vector2) -> int:
			for s: Vector3 in wear:
				var d := m.distance_to(Vector2(s.x, s.y))
				if d < s.z * 0.85:
					return 1
				if d < s.z * 1.35:
					return 2
			return 0, 0.022)
	_apron(p, 1.07, 0.49, 0.61, 0.72, "trim", c * 0.86)
	_bx(p, Vector3(-0.3, 0.628, 0.49), Vector3(0.3, 0.705, 0.515), "trim", c * 1.1)
	p.ball(Vector3(0, 0.667, 0.528), Vector3(0.022, 0.022, 0.018), "ceramic", Color(1.0, 0.95, 0.82), 6, 3)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var x := sx * 1.07
			var z := sz * 0.49
			_lathe(p, x, z, [[0.0, 0.035], [0.09, 0.04]], 4, "oak", Color(0.75, 0.58, 0.4))
			_lathe(p, x, z, [[0.09, 0.04], [0.6, 0.066], [0.61, 0.08], [0.72, 0.08]], 4, "trim", c * 0.95)

# ---- garage ----

# Workbench: thick stained boards on a steel tube frame, a shelf with paint tins and a box, a vice under the front edge.
static func _bench(p: Prop, c: Color) -> void:
	var blobs := [[Vector2(-0.82, -0.3), 0.08, 1], [Vector2(-0.66, -0.4), 0.06, 1], [Vector2(0.72, 0.33), 0.08, 2], [Vector2(0.92, 0.22), 0.05, 2],
		[Vector2(0.28, -0.42), 0.06, 3], [Vector2(-0.45, 0.38), 0.07, 4], [Vector2(0.55, -0.12), 0.16, 5], [Vector2(-1.05, 0.25), 0.13, 5]]
	_top(p, _steps(-1.2, 1.2, 16), _steps(-0.6, 0.6, 8), 0.695, 0.0,
		[["oak", c], ["trim", Color(0.24, 0.34, 0.48)], ["trim", Color(0.66, 0.63, 0.55)], ["trim", Color(0.58, 0.43, 0.14)],
			["trim", Color(0.24, 0.35, 0.2)], ["oak", c * 0.6], ["oak", c * 0.84]],
		func(m: Vector2) -> int:
			for b: Array in blobs:
				if m.distance_to(b[0]) < b[1]:
					return b[2]
			return 6 if fposmod(m.y + 0.6, 0.4) < 0.12 else 0, 0.025)
	var blue := Color(0.22, 0.3, 0.42)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 1.07
		for sz: float in [-1.0, 1.0]:
			_bx(p, Vector3(x - 0.035, 0, sz * 0.49 - 0.035), Vector3(x + 0.035, 0.7, sz * 0.49 + 0.035), "trim", blue)
		_bx(p, Vector3(x - 0.025, 0.2, -0.47), Vector3(x + 0.025, 0.24, 0.47), "trim", blue * 0.8)
	_apron(p, 1.07, 0.49, 0.64, 0.7, "trim", blue * 0.9)
	_bx(p, Vector3(-1.08, 0.235, -0.48), Vector3(1.08, 0.265, 0.48), "oak", c * 0.75)
	for t: Array in [[-0.7, 0.1, 0.11, 0.2, Color(0.85, 0.83, 0.75)], [-0.46, -0.08, 0.09, 0.16, Color(0.28, 0.42, 0.62)], [-0.3, 0.22, 0.07, 0.12, Color(0.6, 0.2, 0.15)]]:
		p.cyl(Vector3(t[0], 0.262, t[1]), t[2], t[2], t[3], "metal", Color(1.6, 1.6, 1.7), 6, false)
		p.cyl(Vector3(t[0], 0.3, t[1]), float(t[2]) + 0.004, float(t[2]) + 0.004, float(t[3]) * 0.5, "trim", t[4], 6, false)
	_bx(p, Vector3(0.3, 0.262, -0.28), Vector3(0.85, 0.46, 0.2), "pine", Color(0.75, 0.55, 0.35))
	_bx(p, Vector3(0.52, 0.458, -0.285), Vector3(0.63, 0.464, 0.205), "trim", Color(0.45, 0.36, 0.25))
	# vice: bolted under the top, nothing above it or past its edge
	var iron := Color(0.2, 0.45, 0.3)
	_bx(p, Vector3(-0.83, 0.61, 0.4), Vector3(-0.67, 0.705, 0.52), "trim", iron * 0.8)
	for z: float in [0.515, 0.558]:
		_bx(p, Vector3(-0.86, 0.57, z), Vector3(-0.64, 0.692, z + 0.028), "trim", iron)
		_bx(p, Vector3(-0.858, 0.665, z + (0.026 if z < 0.53 else -0.008)), Vector3(-0.642, 0.69, z + (0.036 if z < 0.53 else 0.002)), "metal", STEEL * 2.5)
	_beam(p, Vector3(-0.75, 0.605, 0.5), Vector3(-0.75, 0.605, 0.595), 0.04, 0.04, "metal", STEEL * 2.0)
	_beam(p, Vector3(-0.8, 0.53, 0.592), Vector3(-0.7, 0.66, 0.592), 0.014, 0.014, "metal", STEEL * 3.0)

# A sheet of plywood (its layers show at the edge) on two splayed sawhorses.
static func _horses(p: Prop, c: Color) -> void:
	var marks := [[Vector2(-0.62, 0.2), 0.09, 2], [Vector2(0.8, -0.34), 0.12, 3], [Vector2(0.95, -0.22), 0.07, 3], [Vector2(0.15, 0.4), 0.06, 2]]
	_top(p, _steps(-1.2, 1.2, 18), _steps(-0.6, 0.6, 9), 0.72, 0.0,
		[["pine", c], ["pine", c * 0.86], ["pine", c * 0.62], ["pine", c * 1.25]],
		func(m: Vector2) -> int:
			for b: Array in marks:
				if m.distance_to(b[0]) < b[1]:
					return b[2]
			return 1 if sin(m.x * 3.1 + sin(m.y * 7.0) * 1.6) > 0.72 else 0, 0.03)
	for y: float in [0.73, 0.745]:   # glue lines
		_apron(p, 1.1965, 0.5965, y, y + 0.005, "pine", c * 0.45, 0.01)
	var wood := Color(0.72, 0.52, 0.34)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 0.75
		_bx(p, Vector3(x - 0.045, 0.63, -0.55), Vector3(x + 0.045, 0.722, 0.55), "pine", wood)
		for sz: float in [-1.0, 1.0]:
			for dx: float in [-1.0, 1.0]:
				_beam(p, Vector3(x + dx * 0.22, 0.005, sz * 0.52), Vector3(x + dx * 0.035, 0.68, sz * 0.43), 0.04, 0.065, "pine", wood * 0.9)
			_bx(p, Vector3(x - 0.11, 0.42, sz * 0.47 - 0.012), Vector3(x + 0.11, 0.52, sz * 0.47 + 0.012), "pine", wood * 0.75)
		_bx(p, Vector3(x + sx * 0.12 - 0.012, 0.27, -0.49), Vector3(x + sx * 0.12 + 0.012, 0.33, 0.49), "pine", wood * 0.8)

# Old folding beer garden table: orange lacquered slats in a green steel rim, fold-out steel legs with their stays.
static func _folding(p: Prop, c: Color) -> void:
	var chips := [[Vector2(-1.17, 0.45), 0.13], [Vector2(0.85, 0.57), 0.1], [Vector2(0.4, -0.3), 0.07], [Vector2(-0.6, -0.57), 0.09]]
	_top(p, _steps(-1.2, 1.2, 12), _rows(6, 0.012), 0.725, 0.03,
		[["pine", c], ["pine", c * 0.9], ["pine", c * 0.3], ["pine", Color(0.62, 0.55, 0.45)]],
		func(m: Vector2) -> int:
			var u := fposmod(m.y + 0.6, 0.2)
			if u < 0.012 or u > 0.188:
				return 2
			for b: Array in chips:
				if m.distance_to(b[0]) < b[1]:
					return 3
			return int((m.y + 0.6) / 0.2) % 2)
	var green := Color(0.16, 0.34, 0.2)
	_apron(p, 1.165, 0.565, 0.69, 0.732, "trim", green, 0.03)
	for sx: float in [-1.0, 1.0]:
		var x := sx * 0.86
		_bx(p, Vector3(x - 0.04, 0.695, -0.55), Vector3(x + 0.04, 0.73, 0.55), "trim", green * 0.8)
		for sz: float in [-1.0, 1.0]:
			_beam(p, Vector3(x + sx * 0.06, 0.02, sz * 0.49), Vector3(x, 0.71, sz * 0.4), 0.035, 0.035, "trim", green)
			_bx(p, Vector3(x + sx * 0.06 - 0.035, 0, sz * 0.49 - 0.03), Vector3(x + sx * 0.06 + 0.035, 0.03, sz * 0.49 + 0.03), "dark", Color(0.7, 0.7, 0.75))
		_beam(p, Vector3(x + sx * 0.046, 0.18, -0.47), Vector3(x + sx * 0.046, 0.18, 0.47), 0.025, 0.025, "trim", green)
		_beam(p, Vector3(x + sx * 0.022, 0.45, -0.44), Vector3(x + sx * 0.022, 0.45, 0.44), 0.02, 0.02, "trim", green)
		_beam(p, Vector3(x + sx * 0.022, 0.45, 0), Vector3(sx * 0.3, 0.71, 0), 0.022, 0.022, "metal", STEEL * 1.6)

# ---- shapes ----

static func _bx(p: Prop, a: Vector3, b: Vector3, kind: String, tint: Color) -> void:
	p.box(a, b, kind, tint, false)

# Evenly spaced grid lines from a to b.
static func _steps(a: float, b: float, n: int) -> Array:
	var out: Array = []
	for i in n + 1:
		out.append(lerpf(a, b, float(i) / n))
	return out

# Grid lines across the depth for n planks with seams of width s between them.
static func _rows(n: int, s: float) -> Array:
	var out: Array = [-0.6]
	for i in range(1, n):
		var z := -0.6 + 1.2 * i / n
		out.append_array([z - s, z + s])
	out.append(0.6)
	return out

# The 2.4 x 1.2 top with its surface at 0.76, from y0: a grid over the lines xs / zs (corners rounded to radius r),
# each triangle takes the material mats[pick(its middle)]. Sides and underside are mats[0]. `jitter` makes blots ragged.
static func _top(p: Prop, xs: Array, zs: Array, y0: float, r: float, mats: Array, pick: Callable, jitter := 0.0) -> void:
	const Y := 0.76
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var nx := xs.size()
	var nz := zs.size()
	var pts: Array = []
	for i in nx:
		var x: float = xs[i]
		var hz := 0.6
		var t := 1.2 - absf(x)   # distance from the end
		if t < r:
			hz = 0.6 - r + sqrt(maxf(r * r - (r - t) * (r - t), 0.0))
		var col := PackedVector3Array()
		for j in nz:
			var v := Vector3(x, Y, clampf(zs[j], -hz, hz))
			if jitter > 0.0 and i > 0 and i < nx - 1 and j > 0 and j < nz - 1:
				v += Vector3(rng.randf_range(-jitter, jitter), 0, rng.randf_range(-jitter, jitter))
			col.append(v)
		pts.append(col)
	var out: Array = []
	for m in mats.size():
		out.append(PackedVector3Array())
	var centre := Vector3(0, (y0 + Y) / 2, 0)
	for i in nx - 1:
		for j in nz - 1:
			var a: Vector3 = pts[i][j]
			var b: Vector3 = pts[i + 1][j]
			var cc: Vector3 = pts[i + 1][j + 1]
			var d: Vector3 = pts[i][j + 1]
			var tris := [[a, b, cc], [a, cc, d]] if (i + j) % 2 == 0 else [[a, b, d], [b, cc, d]]
			for tri: Array in tris:
				var m3: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				var k: int = pick.call(Vector2(m3.x, m3.z))
				var arr: PackedVector3Array = out[k]
				_tri(arr, tri[0], tri[1], tri[2], centre)
				out[k] = arr
	var rim := PackedVector3Array()
	for i in nx:
		rim.append(pts[i][0])
	for j in range(1, nz):
		rim.append(pts[nx - 1][j])
	for i in range(nx - 2, -1, -1):
		rim.append(pts[i][nz - 1])
	for j in range(nz - 2, 0, -1):
		rim.append(pts[0][j])
	var side: PackedVector3Array = out[0]
	var down := Vector3(0, y0 - Y, 0)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		if a.distance_to(b) < 0.001:
			continue
		_tri(side, a, b, b + down, centre)
		_tri(side, a, b + down, a + down, centre)
		_tri(side, a + down, b + down, Vector3(0, y0, 0), centre)
	out[0] = side
	for m in mats.size():
		if (out[m] as PackedVector3Array).is_empty():
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		for v: Vector3 in out[m]:
			st.add_vertex(v)
		st.generate_normals()
		p.mesh(st.commit(), mats[m][0], mats[m][1])

# Adds a triangle facing away from `centre` (front faces are clockwise).
static func _tri(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, centre: Vector3) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - centre) > 0.0:
		out.append_array(PackedVector3Array([a, c, b]))
	else:
		out.append_array(PackedVector3Array([a, b, c]))

# Four boards round the rectangle +-x, +-z (their centre lines), y0..y1; the long ones run through.
static func _apron(p: Prop, x: float, z: float, y0: float, y1: float, kind: String, tint: Color, t := 0.028) -> void:
	for s: float in [-1.0, 1.0]:
		_bx(p, Vector3(-x - t / 2, y0, s * z - t / 2), Vector3(x + t / 2, y1, s * z + t / 2), kind, tint)
		_bx(p, Vector3(s * x - t / 2, y0, -z + t / 2), Vector3(s * x + t / 2, y1, z - t / 2), kind, tint)

# Turned (or, with 4 sides, square tapered) leg: profile = [[height, radius], ...] from the floor up.
static func _lathe(p: Prop, x: float, z: float, profile: Array, sides: int, kind: String, tint: Color) -> void:
	var out := PackedVector3Array()
	for k in profile.size() - 1:
		var y0: float = profile[k][0]
		var y1: float = profile[k + 1][0]
		var centre := Vector3(x, (y0 + y1) / 2, z)
		for i in sides:
			var a := TAU * (i + 0.5) / sides
			var b := TAU * (i + 1.5) / sides
			var u := Vector3(cos(a), 0, sin(a))
			var v := Vector3(cos(b), 0, sin(b))
			var p0: Vector3 = Vector3(x, y0, z) + u * float(profile[k][1])
			var p1: Vector3 = Vector3(x, y0, z) + v * float(profile[k][1])
			var q0: Vector3 = Vector3(x, y1, z) + u * float(profile[k + 1][1])
			var q1: Vector3 = Vector3(x, y1, z) + v * float(profile[k + 1][1])
			_tri(out, p0, p1, q1, centre)
			_tri(out, p0, q1, q0, centre)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for vert in out:
		st.add_vertex(vert)
	st.generate_normals()
	p.mesh(st.commit(), kind, tint)

# Square bar from a to b (w across, d deep).
static func _beam(p: Prop, a: Vector3, b: Vector3, w: float, d: float, kind: String, tint: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(w, a.distance_to(b), d)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	p.mesh(bm, kind, tint, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))

