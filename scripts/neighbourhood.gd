# Blocky night neighbourhood around the house: neighbours, back gardens, tree-lined avenue,
# street lamps, school across the street, Roonstrasse. Silhouette-level; mostly visual only.
# Called from house_builder.gd _build_outdoors(): build(h), h = the House node.
# x: west(-) -> east(+), z: north/back(-) -> south/street(+). Street z 24..36, sidewalks 21..24 / 36..39.
extends RefCounted

const Merge = preload("res://scripts/merge.gd")
const Pace = preload("res://scripts/pace.gd")
const L = preload("res://scripts/house_layout.gd")
const CELL := 3.0
# [x0, z0, x1, z1, floors, wall colour, roof]
const HOUSES := [
	# left neighbour villa, right neighbours (near the player's lot)
	[-32, -4, -14, 13, 2, "white", "slate"],
	[22, 1, 38, 14, 3, "white", "green"],
	[42, -2, 56, 13, 2, "cream", "red"],
	# north side of the avenue, further out
	[-46, -2, -35, 12, 2, "yellow", "red"], [-62, 0, -50, 14, 2, "cream", "red"], [-78, -2, -66, 12, 2, "white", "brown"],
	[-96, 0, -82, 13, 2, "brick", "red"], [-112, -2, -100, 12, 2, "cream", "red"],
	[60, -2, 72, 12, 2, "yellow", "red"], [76, 0, 90, 14, 2, "white", "slate"], [94, -2, 106, 12, 2, "cream", "red"],
	[110, 0, 120, 13, 2, "brick", "red"],
	# row of houses behind the gardens
	[-116, -46, -102, -32, 2, "cream", "red"], [-98, -46, -84, -33, 2, "white", "red"], [-80, -45, -66, -32, 3, "yellow", "red"],
	[-62, -46, -48, -32, 2, "cream", "slate"], [-44, -47, -30, -33, 2, "brick", "red"], [-26, -46, -12, -32, 2, "white", "red"],
	[-8, -46, 8, -33, 3, "cream", "red"], [12, -47, 26, -32, 2, "yellow", "red"], [30, -46, 44, -33, 2, "white", "brown"],
	[48, -46, 62, -32, 2, "cream", "red"], [66, -45, 80, -33, 2, "brick", "red"], [84, -46, 98, -32, 2, "white", "red"],
	# across the street: clinic (flat grey roof), St Raphael school, red-roof houses
	[-46, 46, -10, 64, 3, "white", "flat"],
	[-4, 52, 34, 70, 3, "brick", "brown"], [2, 70, 16, 90, 2, "brick", "brown"],
	[-30, 74, -14, 88, 2, "cream", "red"], [20, 74, 34, 90, 2, "cream", "red"],
	[38, 48, 46, 62, 2, "white", "red"], [36, 68, 46, 84, 2, "yellow", "red"],
	[-90, 50, -74, 66, 2, "cream", "red"], [-70, 50, -54, 64, 2, "white", "red"],
	[80, 46, 96, 60, 2, "yellow", "red"], [100, 48, 116, 62, 2, "cream", "red"],
	# Roonstrasse: long light building on its east side
	[62, 42, 76, 112, 3, "white", "flat"],
]
const GARDEN_OLD_END := -26.0   # back hedge before note 13
# back hedge z: the garden (house north edge to the hedge) is half its old length
static func garden_end() -> float:
	return L.N + (GARDEN_OLD_END - L.N) * 0.5
# window parts: lamp-lit panes (two warmths, one television), curtains in front of them, dark panes, frames, sills
const WIN_COLS := {"lit": Color(1.0, 0.76, 0.38), "lit2": Color(1.0, 0.86, 0.6), "tv": Color(0.42, 0.6, 0.85), "cloth": Color(0.72, 0.42, 0.18),
	"dark": Color(0.05, 0.065, 0.1), "sheen": Color(0.1, 0.13, 0.2), "bar": Color(0.2, 0.2, 0.22), "sill": Color(0.27, 0.29, 0.34)}
const NEAR := 3   # the first N houses get colliders + shadows

static func build(h) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	h.mats["lampglow"] = _unshaded(Color(1.0, 0.82, 0.5))
	_ground(h)
	h.solid = true   # the property hedges are the game boundary
	_boundaries(h)
	if Pace.due(): await Pace.rest(h)
	h.solid = false
	var wins := {}
	for k: String in WIN_COLS:
		wins[k] = PackedVector3Array()
		h.mats["nbwin_" + k] = _unshaded(WIN_COLS[k])
	var rects: Array[Rect2] = []
	for i in HOUSES.size():
		var b: Array = HOUSES[i]
		_house(h, wins, b, i < NEAR, rng)
		if Pace.due(): await Pace.rest(h)
		rects.append(Rect2(Vector2(b[0], b[1]) - Vector2(2, 2), Vector2(b[2] - b[0] + 4, b[3] - b[1] + 4)))
	for k: String in wins:
		h._tri_mesh(wins[k], "nbwin_" + k, false)
	_terrace(h)
	if Pace.due(): await Pace.rest(h)
	_sheds(h)
	if Pace.due(): await Pace.rest(h)
	_avenue(h)
	if Pace.due(): await Pace.rest(h)
	_lamps(h)
	if Pace.due(): await Pace.rest(h)
	_gardens(h, rng, rects)

# ---------- helpers ----------

static func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# Visual box, cell-subdivided, no collider; shadows only when asked.
static func _v(h, a: Vector3, b: Vector3, mat: String, shadow := false, cell := CELL) -> void:
	var size := (b - a).abs()
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = int(size.x / cell)
	bm.subdivide_height = int(size.y / cell)
	bm.subdivide_depth = int(size.z / cell)
	h.add_mesh(Merge.of(bm), mat, Transform3D(Basis(), (a + b) * 0.5), shadow)

static func _col(h, a: Vector3, b: Vector3) -> void:
	if not h.solid:   # inside-only game: the outdoors have no collision
		return
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = (b - a).abs()
	cs.shape = sh
	cs.position = (a + b) * 0.5
	h.body.add_child(cs)

# Visual + collider.
static func _g(h, a: Vector3, b: Vector3, mat: String, cell := 8.0) -> void:
	_v(h, a, b, mat, false, cell)
	_col(h, a, b)

static func _tint_of(name: String) -> Color:
	match name:
		"white": return Color(0.9, 0.92, 0.95)
		"cream": return Color(1.0, 0.93, 0.78)
		"yellow": return Color(1.0, 0.88, 0.55)
		"brick": return Color(0.85, 0.6, 0.5)
	return Color.WHITE

# ---------- ground beyond the original 105 x 66 m patch ----------

static func _ground(h) -> void:
	var xs := [[-125.0, -44.0], [59.0, 125.0]]
	for r in xs:   # outer strips: lawn / sidewalk / street / sidewalk / lawn (same heights as the originals)
		var a: float = r[0]
		var b: float = r[1]
		_g(h, Vector3(a, -0.3, -125.0), Vector3(b, -0.02, 21.0), "grass")
		_g(h, Vector3(a, -0.3, 21.0), Vector3(b, -0.01, 24.0), "concrete", 1.2)   # walkable: small cells (affine warp)
		_g(h, Vector3(a, -0.4, 24.0), Vector3(b, -0.08, 36.0), "asphalt", 1.2)
		_g(h, Vector3(a, -0.3, 36.0), Vector3(b, -0.01, 39.0), "concrete", 1.2)
		_g(h, Vector3(a, -0.3, 39.0), Vector3(b, -0.02, 125.0), "grass")
	_g(h, Vector3(-45.0, -0.3, -125.0), Vector3(60.0, -0.02, -44.0), "grass")
	_g(h, Vector3(-45.0, -0.3, 66.0), Vector3(60.0, -0.02, 125.0), "grass")
	# Roonstrasse: south off the avenue, east of the school (x 50..58), 5 mm above lawn / pavement
	_g(h, Vector3(47.0, -0.3, 39.0), Vector3(50.1, -0.012, 112.0), "concrete", 1.2)
	_g(h, Vector3(57.9, -0.3, 39.0), Vector3(61.0, -0.012, 112.0), "concrete", 1.2)
	_g(h, Vector3(50.0, -0.4, 36.0), Vector3(58.0, -0.006, 112.0), "asphalt", 1.2)

# Fences, hedges around the player's lot and invisible walls at the ends of the street.
static func _boundaries(h) -> void:
	var hedge: String = h.tint("leaves", Color(0.6, 0.78, 0.55))
	var ze := garden_end()
	var hx0: float = L.X0 - 9.5
	var hx1: float = L.W + 2.5
	h._box(Vector3(hx0, 0, ze - 0.5), Vector3(hx0 + 1.0, 2.2, 20.7), hedge)
	h._box(Vector3(hx1 - 1.0, 0, ze - 0.5), Vector3(hx1, 2.2, 20.7), hedge)
	h._box(Vector3(hx0, 0, ze - 0.5), Vector3(hx1, 2.2, ze + 0.5), hedge)
	# street fences continue past the original patch; school fence across the street (gap: Roonstrasse)
	h._box(Vector3(-125, -0.02, 20.7), Vector3(-45, 1.4, 20.79), "fence")
	h._box(Vector3(60, -0.02, 20.7), Vector3(125, 1.4, 20.79), "fence")
	h._box(Vector3(-125, -0.02, 39.3), Vector3(46.9, 1.4, 39.39), "fence")
	h._box(Vector3(61.1, -0.02, 39.3), Vector3(125, 1.4, 39.39), "fence")
	h._box(Vector3(46.8, -0.02, 39.3), Vector3(46.89, 1.4, 112), "fence")
	h._box(Vector3(61.1, -0.02, 39.3), Vector3(61.19, 1.4, 112), "fence")
	# invisible walls: street ends, Roonstrasse end, and a safety box around everything
	for w in [[-101, 20, -100, 40], [100, 20, 101, 40], [46, 111, 62, 112]]:
		_col(h, Vector3(w[0], 0, w[1]), Vector3(w[2], 8, w[3]))
	_col(h, Vector3(-125, 0, -60), Vector3(125, 8, -59))

# ---------- buildings ----------

static func _house(h, wins: Dictionary, b: Array, near: bool, rng: RandomNumberGenerator) -> void:
	var x0: float = b[0]
	var z0: float = b[1]
	var x1: float = b[2]
	var z1: float = b[3]
	var fl: int = b[4]
	var wall := String(h.tint("stucco", _tint_of(b[5])))
	var top := fl * 3.0
	_v(h, Vector3(x0, 0, z0), Vector3(x1, top, z1), wall, near)
	if near:
		_col(h, Vector3(x0, 0, z0), Vector3(x1, top, z1))
	match String(b[6]):
		"red": _hip(h, x0, z0, x1, z1, top - 0.1, 3.6, h.tint("rooftile", Color(2.0, 0.8, 0.52)), near)
		"brown": _hip(h, x0, z0, x1, z1, top - 0.1, 4.0, h.tint("rooftile", Color(1.5, 0.95, 0.75)), near)
		"slate": _hip(h, x0, z0, x1, z1, top - 0.1, 4.2, h.tint("slate", Color(0.75, 0.8, 0.9)), near)
		"flat":
			_v(h, Vector3(x0 - 0.2, top - 0.1, z0 - 0.2), Vector3(x1 + 0.2, top + 0.35, z1 + 0.2), h.tint("concrete", Color(0.6, 0.62, 0.66)), near)
		"green":
			var par := String(h.tint("stucco", Color(0.8, 0.82, 0.85)))
			var py := top + 0.7
			_v(h, Vector3(x0 - 0.1, top - 0.1, z0 - 0.1), Vector3(x1 + 0.1, py, z0 + 0.3), par, near)
			_v(h, Vector3(x0 - 0.1, top - 0.1, z1 - 0.3), Vector3(x1 + 0.1, py, z1 + 0.1), par, near)
			_v(h, Vector3(x0 - 0.1, top - 0.1, z0), Vector3(x0 + 0.3, py, z1), par, near)
			_v(h, Vector3(x1 - 0.3, top - 0.1, z0), Vector3(x1 + 0.1, py, z1), par, near)
			_v(h, Vector3(x0 + 0.2, top - 0.2, z0 + 0.2), Vector3(x1 - 0.2, top + 0.35, z1 - 0.2), h.tint("grass", Color(0.55, 0.9, 0.5)), near)
	_windows(wins, x0, z0, x1, z1, fl, rng)

# Hip roof (or pyramid) over a footprint, cut into ~CELL quads. Double-sided triangle mesh.
static func _hip(h, x0: float, z0: float, x1: float, z1: float, y: float, rise: float, mat: String, shadow: bool, o := 0.5) -> void:
	var ex0 := x0 - o
	var ex1 := x1 + o
	var ez0 := z0 - o
	var ez1 := z1 + o
	var dx := ex1 - ex0
	var dz := ez1 - ez0
	var ry := y + rise
	var a := Vector3(ex0, y, ez0)
	var b := Vector3(ex1, y, ez0)
	var c := Vector3(ex1, y, ez1)
	var d := Vector3(ex0, y, ez1)
	var tris := PackedVector3Array()
	var cx := (ex0 + ex1) * 0.5
	var cz := (ez0 + ez1) * 0.5
	if dx >= dz:
		var ra := Vector3(ex0 + dz * 0.5, ry, cz)
		var rb := Vector3(ex1 - dz * 0.5, ry, cz)
		_slope(tris, a, b, rb, ra)
		_slope(tris, d, c, rb, ra)
		_slope(tris, a, d, ra, ra)
		_slope(tris, b, c, rb, rb)
	else:
		var ra := Vector3(cx, ry, ez0 + dx * 0.5)
		var rb := Vector3(cx, ry, ez1 - dx * 0.5)
		_slope(tris, a, d, rb, ra)
		_slope(tris, b, c, rb, ra)
		_slope(tris, a, b, ra, ra)
		_slope(tris, d, c, rb, rb)
	h._tri_mesh(tris, mat, false)

# Bilinear grid over quad p00 p10 p11 p01 (p11 == p01 makes a triangle fan).
static func _slope(tris: PackedVector3Array, p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3) -> void:
	var n := maxi(1, ceili(maxf(p00.distance_to(p10), p01.distance_to(p11)) / CELL))
	var m := maxi(1, ceili(maxf(p00.distance_to(p01), p10.distance_to(p11)) / CELL))
	for i in n:
		for j in m:
			var q := [_bil(p00, p10, p11, p01, float(i) / n, float(j) / m), _bil(p00, p10, p11, p01, float(i + 1) / n, float(j) / m),
				_bil(p00, p10, p11, p01, float(i + 1) / n, float(j + 1) / m), _bil(p00, p10, p11, p01, float(i) / n, float(j + 1) / m)]
			for t in [[0, 1, 2], [0, 2, 3]]:
				var u: Vector3 = q[t[0]]
				var v: Vector3 = q[t[1]]
				var w: Vector3 = q[t[2]]
				if (v - u).cross(w - u).length() > 1e-4:
					tris.append_array([u, v, w])

static func _bil(p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3, s: float, t: float) -> Vector3:
	return p00.lerp(p10, s).lerp(p01.lerp(p11, s), t)

# Window quads (4 faces) merged into the lit / dark window meshes.
static func _windows(wins: Dictionary, x0: float, z0: float, x1: float, z1: float, floors: int, rng: RandomNumberGenerator) -> void:
	var faces := [
		[Vector3(x0, 0, z1), Vector3(1, 0, 0), Vector3(0, 0, 1), x1 - x0],
		[Vector3(x0, 0, z0), Vector3(1, 0, 0), Vector3(0, 0, -1), x1 - x0],
		[Vector3(x1, 0, z0), Vector3(0, 0, 1), Vector3(1, 0, 0), z1 - z0],
		[Vector3(x0, 0, z0), Vector3(0, 0, 1), Vector3(-1, 0, 0), z1 - z0],
	]
	for f in faces:
		var st: Vector3 = f[0]
		var dr: Vector3 = f[1]
		var nm: Vector3 = f[2]
		var len: float = f[3]
		var n := maxi(1, int((len - 1.0) / 3.0))
		for i in n:
			var t := (i + 0.5) * len / n
			for fl in floors:
				var c: Vector3 = st + dr * t + nm * 0.05 + Vector3(0, fl * 3.0 + 1.7, 0)
				var lit := rng.randf() < 0.24
				var key: String = "dark" if not lit else (["lit", "lit", "lit2", "tv"][rng.randi() % 4])
				var hw := dr * 0.55
				var hh := Vector3(0, 0.65, 0)
				var arr: PackedVector3Array = wins[key]
				arr.append_array([c - hw - hh, c + hw - hh, c + hw + hh, c - hw - hh, c + hw + hh, c - hw + hh])
				wins[key] = arr
				if lit and key != "tv":   # curtains drawn aside
					for e: float in [-1.0, 1.0]:
						_wq(wins, "cloth", c + nm * 0.02 + dr * e * 0.43, dr * 0.12, hh)
				elif not lit:             # night sky glinting in the pane
					_wq(wins, "sheen", c + nm * 0.02 - dr * 0.27 + hh * 0.35, dr * 0.2, hh * 0.45)
				_wq(wins, "bar", c + nm * 0.04, dr * 0.035, hh)
				_wq(wins, "bar", c + nm * 0.04 + hh, dr * 0.6, hh * 0.07)
				for e: float in [-1.0, 1.0]:
					_wq(wins, "bar", c + nm * 0.04 + hw * e, dr * 0.045, hh)
				_wq(wins, "sill", c + nm * 0.08 - hh * 1.06, dr * 0.66, hh * 0.09)

# Quad centred at c with half extents u, v.
static func _wq(wins: Dictionary, key: String, c: Vector3, u: Vector3, v: Vector3) -> void:
	var arr: PackedVector3Array = wins[key]
	arr.append_array([c - u - v, c + u - v, c + u + v, c - u - v, c + u + v, c - u + v])
	wins[key] = arr

static func _terrace(h) -> void:   # raised terrace behind the green-roof building, low rail
	# 5 cm inside the building's side walls (x 22 / 38): no coplanar faces of different materials
	_v(h, Vector3(22.05, 0, -9), Vector3(37.95, 0.45, 1.2), "concrete", true)
	_col(h, Vector3(22.05, 0, -9), Vector3(37.95, 0.45, 1.2))
	_v(h, Vector3(22.05, 0.45, -9), Vector3(37.95, 1.4, -8.9), "metal")
	_v(h, Vector3(22.05, 0.45, -9), Vector3(22.15, 1.4, 0), "metal")
	_v(h, Vector3(37.85, 0.45, -9), Vector3(37.95, 1.4, 0), "metal")

static func _sheds(h) -> void:
	# [x0, z0, x1, z1, collide]
	var ze := garden_end()   # back sheds sit just inside the back hedge
	for s in [[-7.5, ze + 1.0, -5.0, ze + 3.5, true], [16.5, ze + 1.0, 19.0, ze + 3.5, true], [-22.0, -14.0, -19.0, -11.5, false],
			[40.0, -9.0, 43.0, -6.0, false], [26.0, -15.0, 29.0, -12.5, false], [-42.0, -16.0, -39.0, -13.0, false]]:
		var a := Vector3(s[0], 0, s[1])
		var b := Vector3(s[2], 2.3, s[3])
		_v(h, a, b, "wood", true, 1.5)
		_v(h, a + Vector3(-0.25, 2.2, -0.25), b + Vector3(0.25, 0.2, 0.25), h.tint("slate", Color(0.7, 0.7, 0.75)), true, 1.5)
		if s[4]:   # inside the property: solid, roof included
			h.solid = true
			_col(h, a, b)
			_col(h, a + Vector3(-0.3, 2.15, -0.3), b + Vector3(0.3, 0.2, 0.3))
			h.solid = false

# ---------- trees ----------

static func _avenue(h) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var meshes := _tree_meshes()
	for i in 20:
		var x := -99.0 + 11.0 * i
		if absf(x + 3.0) > 4.5:   # keep the driveway exit free
			_street_tree(h, meshes, x, 22.5, rng.randf_range(2.9, 3.6))
		var xs := -93.5 + 11.0 * i
		if xs < 44.0 or xs > 64.0:   # Roonstrasse mouth
			_street_tree(h, meshes, xs, 37.5, rng.randf_range(2.9, 3.6))
	# trees along Roonstrasse
	for k in 5:
		_street_tree(h, meshes, 48.5, 45.0 + 12.0 * k, 2.6)
		_street_tree(h, meshes, 59.5, 51.0 + 12.0 * k, 2.6)
	# trees in the player's back garden (collide) and front yard
	var ze := garden_end()
	h.solid = true   # inside the property
	for t in [[-4.0, L.N - 4.8, 2.6], [2.5, L.N - 6.8, 2.8], [11.0, L.N - 4.8, 2.4], [14.0, ze + 2.2, 2.6], [8.0, ze + 2.2, 2.6],
			[-1.0, ze + 2.0, 2.4], [-7.5, 10.0, 1.8], [13.5, 17.25, 1.6], [6.0, 18.0, 1.5]]:
		h._tree(t[0], t[1], t[2])
	h.solid = false

static var _crown := []

# Tree crown of radius ~1: four lumpy flat-shaded balls grown into each other (mesh arrays, no index).
static func crown() -> Array:
	if not _crown.is_empty():
		return _crown
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for b: Array in [[Vector3(0, 0.18, 0), 0.8], [Vector3(0.48, -0.22, 0.2), 0.56], [Vector3(-0.42, -0.18, 0.34), 0.58], [Vector3(-0.08, -0.26, -0.5), 0.56]]:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 1.8
		sm.radial_segments = 6
		sm.rings = 3
		var a := sm.get_mesh_arrays()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in v.size():
			var q := (v[i] * 100.0).round()   # same bump for the vertices the seam shares
			v[i] = (b[0] as Vector3) + v[i] * float(b[1]) * (1.0 + 0.24 * sin(q.x * 0.071 + q.y * 0.113 + q.z * 0.057 + float(b[1]) * 40.0))
		for i in range(0, idx.size(), 3):
			var n := (v[idx[i + 2]] - v[idx[i]]).cross(v[idx[i + 1]] - v[idx[i]])
			if n.length() < 1e-5:
				continue
			n = n.normalized()
			for k in 3:
				vs.append(v[idx[i + k]])
				ns.append(n)
	_crown.resize(Mesh.ARRAY_MAX)
	_crown[Mesh.ARRAY_VERTEX] = vs
	_crown[Mesh.ARRAY_NORMAL] = ns
	return _crown

static func _tree_meshes() -> Dictionary:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.25
	trunk.height = 1.6
	trunk.radial_segments = 5
	trunk.rings = 1
	return {"trunk": Merge.of(trunk), "crown": crown()}   # arrays: batched via h.add_mesh

# Collides when within the original patch, otherwise visual only (cheap shared meshes).
static func _street_tree(h, meshes: Dictionary, x: float, z: float, r: float) -> void:
	_vtree(h, meshes, x, z, r)
	if h.solid and (absf(x) < 100.0 or z > 40.0):   # (outdoors are visual only now)
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.3
		sh.height = 4.0
		cs.shape = sh
		cs.position = Vector3(x, 2.0, z)
		h.body.add_child(cs)

static func _vtree(h, meshes: Dictionary, x: float, z: float, r: float) -> void:
	h.add_mesh(meshes.trunk, "bark", Transform3D(Basis.from_scale(Vector3(1.0, r * 0.9, 1.0) * 1.2), Vector3(x, r * 0.8 * 0.9 * 1.2, z)), false)
	var shade := fmod(absf(x * 7.3 + z * 3.1), 3.0)
	var tints := [Color(0.75, 0.9, 0.7), Color(0.55, 0.75, 0.55), Color(0.9, 0.95, 0.75)]
	h.add_mesh(meshes.crown, h.tint("leaves", tints[int(shade)]), Transform3D(Basis(Vector3.UP, x * 1.7 + z).scaled(Vector3(r, r * 1.05, r)), Vector3(x, r * 2.3, z)), false)

# Back gardens / school grounds: many visual-only trees, rejecting building footprints and the player's lot.
static func _gardens(h, rng: RandomNumberGenerator, rects: Array[Rect2]) -> void:
	var meshes := _tree_meshes()
	var lot := Rect2(-12, garden_end() - 1.5, 35, 22 - garden_end() + 1.5)
	var spots := [[Rect2(-120, -58, 240, 12), 24], [Rect2(-70, -31, 135, 29), 22], [Rect2(-110, 3, 55, 15), 6], [Rect2(40, 40, 8, 4), 0],
		[Rect2(-90, 42, 135, 70), 24], [Rect2(64, 14, 50, 6), 4]]
	for s in spots:
		var area: Rect2 = s[0]
		var n: int = s[1]
		var placed := 0
		var tries := 0
		while placed < n and tries < 200:
			tries += 1
			var p := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
			var ok := not lot.has_point(p) and not (p.x > 44 and p.x < 63 and p.y > 30)
			for r in rects:
				if r.has_point(p):
					ok = false
					break
			if ok:
				_vtree(h, meshes, p.x, p.y, rng.randf_range(2.0, 3.4))
				placed += 1
	# hedge lines between neighbouring gardens (visual)
	var hedge: String = h.tint("leaves", Color(0.55, 0.72, 0.5))
	for hd in [[-34.5, -28.0, -33.5, 20.0], [39.5, -28.0, 40.5, 20.0], [-60.0, -28.0, -59.0, 20.0], [-45.0, -28.0, 62.0, -27.0],
			[-125.0, -28.0, -46.0, -27.0], [-45.0, 39.4, 46.0, 40.4]]:
		_v(h, Vector3(hd[0], 0, hd[1]), Vector3(hd[2], 1.8, hd[3]), hedge, false, 4.0)

# ---------- street lamps ----------

static func _lamps(h) -> void:
	for x in [-62.5, -37.5, -12.5, 12.5, 37.5, 62.5]:
		_lamp(h, x, 23.5, 1.0)
	for x in [-75.0, -50.0, -25.0, 0.0, 25.0, 75.0]:
		_lamp(h, x, 36.5, -1.0)

# Pole at z, arm reaching over the street by `dir` (+1: towards +z).
static func _lamp(h, x: float, z: float, dir: float) -> void:
	h._box(Vector3(x - 0.07, 0, z - 0.07), Vector3(x + 0.07, 5.0, z + 0.07), "metal")
	var zh := z + dir * 1.2
	h._box(Vector3(x - 0.05, 4.95, minf(z, zh)), Vector3(x + 0.05, 5.05, maxf(z, zh)), "metal", false)
	h._box(Vector3(x - 0.25, 4.82, zh - 0.3), Vector3(x + 0.25, 4.95, zh + 0.3), "lampglow", false)
	var l := OmniLight3D.new()
	l.position = Vector3(x, 4.6, zh)
	l.omni_range = 13.0
	l.light_energy = 1.6
	l.light_color = Color(1.0, 0.68, 0.32)
	l.shadow_enabled = false
	h.add_child(l)
	if absf(x) < 40.0:
		h.halo(Vector3(x, 4.78, zh), 2.6, Color(0.55, 0.34, 0.13))
