# Catalogue module "statues_d" (contract: catalog.gd): third round of the trophy statues, versions 4..6 of blacklung,
# combostar, pacifist (now a Roman laurel wreath), ironliver and diplomat. Smooth lofted shapes, one mesh per colour.
# Plinth with an empty name plate, front +z, inside 0.24 x 0.4 x 0.2.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")

const GOLD := Color(1.0, 0.74, 0.2)
const GOLD_L := Color(1.0, 0.88, 0.45)
const GOLD_D := Color(0.72, 0.48, 0.1)
const WHITE := Color(1.0, 0.98, 0.94)
const MARBLE := Color(0.94, 0.93, 0.9)
const BLACK := Color(0.07, 0.065, 0.075)
const TAR := Color(0.29, 0.2, 0.18)
const RED := Color(0.85, 0.09, 0.07)
const DARK_RED := Color(0.48, 0.04, 0.08)
const ORANGE := Color(1.0, 0.45, 0.03)
const YELLOW := Color(1.0, 0.86, 0.1)
const BEER := Color(0.95, 0.6, 0.05)
const WOOD := Color(0.66, 0.37, 0.17)
const WOOD_D := Color(0.34, 0.18, 0.09)
const IRON := Color(0.2, 0.22, 0.27)
const IRON_L := Color(0.36, 0.39, 0.46)
const STEEL := Color(0.9, 0.93, 0.98)
const STEEL_D := Color(0.55, 0.6, 0.68)
const COPPER := Color(0.93, 0.45, 0.32)
const GREEN := Color(0.2, 0.75, 0.18)
const TEAL := Color(0.08, 0.66, 0.66)

const _NAMES := {
	"blacklung": ["The Black Lung (cradle)", "The Black Lung (deep tar)", "The Black Lung (gilded pipes)"],
	"combostar": ["Combo Star (blazing)", "Combo Star (fire spiral)", "Combo Star (comet cup)"],
	"pacifist": ["Laurel (on a stand)", "Laurel (on a cushion)", "Laurel (on a column)"],
	"ironliver": ["Iron Liver (polished)", "Iron Liver (copper)", "Iron Liver (red outline)"],
	"diplomat": ["Kind Words (laurel)", "Kind Words (golden ring)", "Kind Words (speech frame)"],
}

static var ITEMS: Dictionary = _items()

static func _items() -> Dictionary:
	var out := {}
	for n: String in _NAMES:
		for i in 3:
			out["statue_%s_%d" % [n, i + 4]] = {"name": _NAMES[n][i], "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false}
	return out

static func build(type: String, p: Prop) -> void:
	var s := Sculpt.new()
	var v := int(type.get_slice("_", 2))
	match type.get_slice("_", 1):
		"blacklung": _lung(s, v)
		"combostar": _star(s, v)
		"pacifist": _laurel(s, v)
		"ironliver": _liver(s, v)
		"diplomat": _diplomat(s, v)
	s.commit(p)

# ---------- shapes ----------

class Sculpt:
	const ROUND := [[0.0, -1.0], [0.55, -0.95], [0.86, -0.7], [1.0, 0.0], [0.86, 0.7], [0.55, 0.95], [0.0, 1.0]]
	var groups := {}   # colour -> Merge

	func _group(col: Color) -> Merge:
		if not groups.has(col):
			groups[col] = Merge.new()
		return groups[col]

	# Closed smooth skin over rings of equal length; the first and last ring are single points (poles).
	func loft(rings: Array, col: Color) -> void:
		var v := PackedVector3Array()
		var start: Array = []
		var count: Array = []
		for r: PackedVector3Array in rings:
			var pole := true
			for q in r:
				if not q.is_equal_approx(r[0]):
					pole = false
					break
			start.append(v.size())
			count.append(1 if pole else r.size())
			if pole:
				v.append(r[0])
			else:
				v.append_array(r)
		var n := (rings[0] as PackedVector3Array).size()
		var idx := PackedInt32Array()
		for i in rings.size() - 1:
			for k in n:
				var j := (k + 1) % n
				var a: int = start[i] + k % int(count[i])
				var b: int = start[i] + j % int(count[i])
				var c: int = start[i + 1] + j % int(count[i + 1])
				var d: int = start[i + 1] + k % int(count[i + 1])
				for t: Array in [[a, b, c], [a, c, d]]:
					if t[0] != t[1] and t[1] != t[2] and t[0] != t[2]:
						idx.append_array(PackedInt32Array(t))
		var nor := PackedVector3Array()
		nor.resize(v.size())
		var vol := 0.0
		for t in range(0, idx.size(), 3):
			var a := v[idx[t]]
			var b := v[idx[t + 1]]
			var c := v[idx[t + 2]]
			var f := (c - a).cross(b - a)
			vol += (a - v[0]).dot((c - v[0]).cross(b - v[0]))
			for k in 3:
				nor[idx[t + k]] += f
		var flip := vol < 0.0   # inside out
		for i in nor.size():
			nor[i] = nor[i].normalized() * (-1.0 if flip else 1.0)
		var g := _group(col)
		var base := g._v.size()
		g._v.append_array(v)
		g._n.append_array(nor)
		for t in range(0, idx.size(), 3):
			g._i.append_array(PackedInt32Array([base + idx[t], base + idx[t + (2 if flip else 1)], base + idx[t + (1 if flip else 2)]]))

	func ball(c: Vector3, r: Vector3, col: Color, segs := 10, rings := 5, basis := Basis()) -> void:
		var all: Array = []
		for i in rings + 1:
			var a := PI * i / rings - PI * 0.5
			var ring := PackedVector3Array()
			for k in segs:
				var b := TAU * k / segs
				var q := Vector3(cos(a) * cos(b) * r.x, sin(a) * r.y, cos(a) * sin(b) * r.z)
				if i == 0 or i == rings:
					q = Vector3(0, sin(a) * r.y, 0)
				ring.append(c + basis * q)
			all.append(ring)
		loft(all, col)

	# Round tube through the points, radius per point, rounded ends. `flat` squeezes it along `up`.
	func tube(pts: Array, radii: Array, col: Color, sides := 7, flat := 1.0, up := Vector3.BACK) -> void:
		var all: Array = []
		var n := pts.size()
		var x := Vector3.ZERO
		for i in n:
			var d: Vector3 = ((pts[mini(i + 1, n - 1)] as Vector3) - (pts[maxi(i - 1, 0)] as Vector3)).normalized()
			if i == 0:
				x = d.cross(up if absf(d.dot(up)) < 0.95 else Vector3.RIGHT).normalized()
			else:
				x = (x - d * x.dot(d)).normalized()
			var y := d.cross(x)
			var ring := PackedVector3Array()
			for k in sides:
				var a := TAU * k / sides
				var o := (x * cos(a) + y * sin(a)) * float(radii[i])
				o -= up * o.dot(up) * (1.0 - flat)
				ring.append((pts[i] as Vector3) + o)
			if i == 0:
				all.append(_point(pts[0] - d * float(radii[0]) * 0.6, sides))
			all.append(ring)
			if i == n - 1:
				all.append(_point(pts[i] + d * float(radii[i]) * 0.6, sides))
		loft(all, col)

	func _point(q: Vector3, n: int) -> PackedVector3Array:
		var r := PackedVector3Array()
		r.resize(n)
		r.fill(q)
		return r

	# Turned shape from [radius, height] pairs, bottom to top, closed at both ends.
	func lathe(at: Vector3, profile: Array, col: Color, sides := 16, basis := Basis(), sz := 1.0) -> void:
		var all: Array = []
		all.append(_point(at + basis * Vector3(0, profile[0][1], 0), sides))
		for l: Array in profile:
			var ring := PackedVector3Array()
			for k in sides:
				var a := TAU * k / sides
				ring.append(at + basis * Vector3(cos(a) * l[0], l[1], sin(a) * l[0] * sz))
			all.append(ring)
		all.append(_point(at + basis * Vector3(0, profile[-1][1], 0), sides))
		loft(all, col)

	# Block with rounded corners: levels [height, half width, half depth], bottom to top.
	func block(at: Vector3, levels: Array, col: Color, basis := Basis(), soft := 0.35, sides := 16) -> void:
		var all: Array = []
		all.append(_point(at + basis * Vector3(0, levels[0][0], 0), sides))
		for l: Array in levels:
			var ring := PackedVector3Array()
			for k in sides:
				var a := TAU * (k + 0.5) / sides
				var c := cos(a)
				var s := sin(a)
				ring.append(at + basis * Vector3(signf(c) * pow(absf(c), soft) * l[1], l[0], signf(s) * pow(absf(s), soft) * l[2]))
			all.append(ring)
		all.append(_point(at + basis * Vector3(0, levels[-1][0], 0), sides))
		loft(all, col)

	# Puffy plate from an outline in x/y that is visible all round from `mid`; `d` = half thickness.
	func puff(outline: PackedVector2Array, mid: Vector2, z: float, d: float, col: Color, basis := Basis(), origin := Vector3.ZERO, profile: Array = ROUND) -> void:
		var n := outline.size()
		var all: Array = []
		for l: Array in profile:
			var ring := PackedVector3Array()
			for k in n:
				var q: Vector2 = mid.lerp(outline[k], l[0])
				ring.append(origin + basis * Vector3(q.x, q.y, z + d * float(l[1])))
			all.append(ring)
		loft(all, col)

	# Pointed leaf from `at` along `dir`, its flat face towards `face`.
	func leaf(at: Vector3, dir: Vector3, face: Vector3, length: float, width: float, col: Color) -> void:
		dir = dir.normalized()
		face = (face - dir * face.dot(dir)).normalized()
		var side := dir.cross(face)
		var all: Array = []
		for l: Array in [[0.0, 0.0], [0.14, 0.55], [0.38, 1.0], [0.68, 0.74], [1.0, 0.0]]:
			var c := at + dir * length * float(l[0]) + face * sin(float(l[0]) * PI) * width * 0.25
			var w: float = width * 0.5 * l[1]
			var ring := PackedVector3Array()
			for k in 6:
				var a := TAU * k / 6.0
				ring.append(c + side * cos(a) * w + face * sin(a) * w * 0.34)
			all.append(ring)
		loft(all, col)

	func commit(p: Prop) -> void:
		for col: Color in groups:
			p.mesh((groups[col] as Merge).commit(), "trim", col.srgb_to_linear())

# Catmull-Rom round a closed outline.
static func _smooth(pts: Array, cuts := 2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	for i in n:
		for k in cuts:
			out.append((pts[i] as Vector2).cubic_interpolate(pts[(i + 1) % n], pts[(i - 1 + n) % n], pts[(i + 2) % n], float(k) / cuts))
	return out

static func _bez(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)

# tapering curved tube a -> c bent towards b
static func _curve(s: Sculpt, a: Vector3, b: Vector3, c: Vector3, radii: Array, col: Color, sides := 7, flat := 1.0) -> void:
	var pts: Array = []
	for i in radii.size():
		pts.append(_bez(a, b, c, float(i) / (radii.size() - 1)))
	s.tube(pts, radii, col, sides, flat)

# Two steps with rounded edges and an empty name plate; the top is at y = 0.06.
static func _plinth(s: Sculpt, col: Color, top: Color, plate := GOLD) -> void:
	s.block(Vector3.ZERO, [[0.0, 0.103, 0.08], [0.004, 0.107, 0.084], [0.03, 0.107, 0.084], [0.035, 0.102, 0.079]], col)
	s.block(Vector3.ZERO, [[0.032, 0.09, 0.07], [0.056, 0.09, 0.07], [0.06, 0.086, 0.066]], top)
	s.block(Vector3(0, 0, 0.0845), [[0.008, 0.046, 0.002], [0.01, 0.048, 0.003], [0.027, 0.048, 0.003], [0.029, 0.046, 0.002]], plate, Basis(), 0.15, 12)

static func _round_plinth(s: Sculpt, col: Color, top: Color, plate := GOLD) -> void:
	s.lathe(Vector3.ZERO, [[0.088, 0.0], [0.093, 0.005], [0.092, 0.03], [0.086, 0.035]], col, 20, Basis(), 0.95)
	s.lathe(Vector3.ZERO, [[0.075, 0.032], [0.077, 0.056], [0.072, 0.06]], top, 20, Basis(), 0.95)
	var pts: Array = []
	for i in 9:
		var a := deg_to_rad(lerpf(58.0, 122.0, i / 8.0))
		pts.append(Vector3(cos(a) * 0.092, 0.018, sin(a) * 0.0875))
	s.tube(pts, [0.011, 0.012, 0.012, 0.012, 0.012, 0.012, 0.012, 0.012, 0.011], plate, 6, 0.35)

# ---------- black lung ----------

# [height, inner x, outer x, half depth] of the right-hand lobe
const _LOBE := [[0.008, 0.042, 0.062, 0.014], [0.022, 0.022, 0.093, 0.032], [0.055, 0.012, 0.108, 0.043], [0.095, 0.01, 0.108, 0.046], [0.135, 0.012, 0.096, 0.042], [0.172, 0.018, 0.077, 0.033], [0.2, 0.025, 0.056, 0.022], [0.214, 0.032, 0.044, 0.01]]

static func _lobe_at(side: float, y: float, k: float) -> Array:
	var i := 0
	while i < _LOBE.size() - 2 and y > _LOBE[i + 1][0] * k:
		i += 1
	var t := clampf((y / k - _LOBE[i][0]) / (_LOBE[i + 1][0] - _LOBE[i][0]), 0.0, 1.0)
	var out: Array = []
	for j in [1, 2, 3]:
		out.append(lerpf(_LOBE[i][j], _LOBE[i + 1][j], t) * k)
	if side > 0.0:   # the heart's notch
		out[0] += 0.024 * k * exp(-pow((y / k - 0.06) / 0.035, 2.0))
	return out

# point on the front of a lobe, `u` from inner (0) to outer (1) edge
static func _on_lobe(side: float, y0: float, u: float, y: float, k: float, out := 0.0) -> Vector3:
	var l := _lobe_at(side, y, k)
	var c := u * 2.0 - 1.0
	return Vector3(side * lerpf(l[0], l[1], u), y0 + y, sqrt(maxf(0.0, 1.0 - c * c)) * l[2] + out)

static func _lobes(s: Sculpt, y0: float, col: Color, k := 1.0) -> void:
	for side: float in [-1.0, 1.0]:
		var all: Array = []
		var ys: Array = [0.008, 0.022, 0.038, 0.058, 0.076, 0.095, 0.115, 0.135, 0.155, 0.172, 0.188, 0.2, 0.214]
		for i in ys.size():
			var y: float = ys[i] * k
			var l := _lobe_at(side, y, k)
			var ring := PackedVector3Array()
			for j in 14:
				var a := TAU * j / 14.0
				var x: float = (l[0] + l[1]) * 0.5 + cos(a) * (l[1] - l[0]) * 0.5
				var lift := (1.0 - cos(a)) * 0.01 * clampf(1.0 - ys[i] / 0.06, 0.0, 1.0)   # hollow base
				ring.append(Vector3(side * x, y0 + y + lift, sin(a) * l[2]))
			if i == 0 or i == ys.size() - 1:
				var mid := Vector3.ZERO
				for q in ring:
					mid += q / 14.0
				ring.fill(mid)
			all.append(ring)
		s.loft(all, col)

static func _windpipe(s: Sculpt, y0: float, top: float, col: Color, band: Color, k := 1.0) -> void:
	var z := 0.004
	var foot := y0 + 0.165 * k
	s.tube([Vector3(0, foot, z), Vector3(0, y0 + top, z)], [0.014, 0.014], col, 10)
	var y := y0 + 0.217 * k
	while y < y0 + top - 0.008:
		s.lathe(Vector3(0, y, z), [[0.013, -0.006], [0.0175, -0.0045], [0.019, 0.0], [0.0175, 0.0045], [0.013, 0.006]], band, 10)
		y += 0.019
	for x: float in [-1.0, 1.0]:
		_curve(s, Vector3(0, foot + 0.022, z), Vector3(x * 0.022, foot + 0.014, 0.022), Vector3(x * 0.04 * k, y0 + 0.14 * k, 0.038 * k), [0.0125, 0.0115, 0.0105, 0.009], col, 8)

# branching airways lying on the front of the lobes
static func _airways(s: Sculpt, y0: float, col: Color, k := 1.0, thick := 1.0) -> void:
	for side: float in [-1.0, 1.0]:
		var paths: Array = [
			[[0.36, 0.148], [0.44, 0.128], [0.55, 0.108], [0.64, 0.082], [0.66, 0.052]],
			[[0.44, 0.128], [0.62, 0.135], [0.77, 0.127], [0.85, 0.107]],
			[[0.55, 0.108], [0.42, 0.088], [0.39, 0.064]],
			[[0.64, 0.082], [0.77, 0.069], [0.83, 0.05]]]
		for i in paths.size():
			var pts: Array = []
			var radii: Array = []
			var r0: float = [0.0085, 0.0058, 0.0048, 0.0042][i] * thick
			var path: Array = paths[i]
			for j in path.size():
				pts.append(_on_lobe(side, y0, path[j][0], path[j][1] * k, k, 0.001))
				radii.append(r0 * (1.0 - 0.6 * j / (path.size() - 1)))
			s.tube(pts, radii, col, 6)

# a drop of tar hanging from `top`, `length` long
static func _drip(s: Sculpt, top: Vector3, length: float, col: Color, r := 0.007) -> void:
	var down := Vector3.DOWN * length
	s.tube([top, top + down * 0.3, top + down * 0.65, top + down * 0.85, top + down], [r, r * 0.6, r * 0.5, r * 1.15, r * 0.7], col, 8)

static func _puddle(s: Sculpt, at: Vector3, rx: float, rz: float, col: Color) -> void:
	var o: Array = []
	for i in 9:
		var a := TAU * i / 9.0
		var w := 1.0 if i % 2 == 0 else 0.76
		o.append(Vector2(cos(a) * rx * w, sin(a) * rz * w))
	s.puff(_smooth(o, 3), Vector2.ZERO, 0.0, 0.004, col, Basis(Vector3.RIGHT, -PI * 0.5), at)

static func _cigarette(s: Sculpt, a: Vector3, b: Vector3) -> void:
	var m := a.lerp(b, 0.62)
	s.tube([a, m], [0.0075, 0.0075], WHITE, 9)
	s.tube([m, b], [0.0078, 0.0078], ORANGE, 9)

# A stem that forks into the undersides of both lobes.
static func _cradle(s: Sculpt, y: float, col: Color, k := 1.0) -> void:
	s.lathe(Vector3.ZERO, [[0.028, 0.058], [0.022, 0.068], [0.011, 0.076], [0.009, maxf(0.08, y - 0.028)]], col, 14)
	for x: float in [-1.0, 1.0]:
		_curve(s, Vector3(0, y - 0.034, 0), Vector3(x * 0.028 * k, y - 0.026, 0), Vector3(x * 0.048 * k, y + 0.03, 0), [0.009, 0.0085, 0.008, 0.007], col, 8)

static func _lung(s: Sculpt, v: int) -> void:
	if v == 4:   # version 1, clean: wooden block, smooth lobes, clear windpipe, drips
		_plinth(s, WOOD, Color(0.88, 0.6, 0.3))
		var y := 0.11
		_cradle(s, y, WOOD_D)
		_lobes(s, y, TAR)
		_windpipe(s, y, 0.275, Color(0.72, 0.42, 0.38), Color(0.95, 0.74, 0.66))
		_airways(s, y, Color(0.74, 0.4, 0.34))
		for d: Array in [[-1.0, 0.75, 0.04], [-1.0, 0.3, 0.052], [1.0, 0.72, 0.034]]:
			var at := _on_lobe(d[0], y, d[1], 0.028, 1.0, -0.004)
			_drip(s, at, d[2], BLACK)
		_puddle(s, Vector3(-0.038, 0.061, 0.022), 0.04, 0.03, BLACK)
		_puddle(s, Vector3(0.05, 0.061, 0.026), 0.022, 0.018, BLACK)
		_cigarette(s, Vector3(0.028, 0.068, 0.058), Vector3(0.078, 0.068, 0.04))
	elif v == 5:   # plumper, wetter: round black stone, long drips into one big pool
		_round_plinth(s, Color(0.2, 0.2, 0.24), Color(0.42, 0.42, 0.48))
		var y := 0.108
		_cradle(s, y, BLACK, 1.05)
		var col := Color(0.36, 0.18, 0.22)
		_lobes(s, y, col, 1.07)
		_windpipe(s, y, 0.28, Color(0.66, 0.34, 0.36), Color(0.93, 0.66, 0.62), 1.07)
		_airways(s, y, Color(0.86, 0.48, 0.44), 1.07, 1.1)
		for d: Array in [[-1.0, 0.8, 0.045], [-1.0, 0.5, 0.062], [-1.0, 0.2, 0.038], [1.0, 0.45, 0.03], [1.0, 0.75, 0.055]]:
			_drip(s, _on_lobe(d[0], y, d[1], 0.03, 1.07, -0.004), d[2], BLACK, 0.0085)
		_puddle(s, Vector3(-0.012, 0.061, 0.014), 0.074, 0.056, BLACK)
		_cigarette(s, Vector3(0.022, 0.07, 0.052), Vector3(0.06, 0.092, 0.05))
	else:   # black lacquer, golden windpipe and airways
		_plinth(s, BLACK, Color(0.16, 0.15, 0.18))
		var y := 0.112
		_cradle(s, y, GOLD_D)
		_lobes(s, y, Color(0.34, 0.28, 0.28), 1.02)
		_windpipe(s, y, 0.28, GOLD_D, GOLD_L, 1.02)
		_airways(s, y, GOLD, 1.02, 1.05)
		for d: Array in [[-1.0, 0.72, 0.045], [-1.0, 0.32, 0.032], [1.0, 0.7, 0.04], [1.0, 0.88, 0.022]]:
			_drip(s, _on_lobe(d[0], y, d[1], 0.03, 1.02, -0.004), d[2], BLACK)
		_puddle(s, Vector3(-0.045, 0.061, 0.018), 0.033, 0.028, Color(0.02, 0.02, 0.025))
		_puddle(s, Vector3(0.048, 0.061, 0.018), 0.03, 0.026, Color(0.02, 0.02, 0.025))

# ---------- combo star ----------

# A party cup standing on the origin of `basis` at `at`, h high.
static func _cup(s: Sculpt, at: Vector3, h: float, col: Color, basis := Basis(), rim := WHITE, foam := false) -> void:
	var r := h * 0.39
	s.lathe(at, [[r * 0.64, 0.0], [r * 0.68, h * 0.04], [r * 0.77, h * 0.36], [r * 0.82, h * 0.38], [r * 0.8, h * 0.42], [r * 0.94, h * 0.88], [r, h * 0.94]], col, 16, basis)
	s.lathe(at, [[r * 0.99, h * 0.93], [r * 1.12, h * 0.955], [r * 1.12, h * 0.99], [r, h]], rim, 16, basis)
	s.lathe(at, [[r * 0.93, h * 0.985], [r * 0.9, h * 1.015]], BEER, 16, basis)
	if foam:
		for i in 6:
			var a := TAU * i / 6.0 + 0.4
			s.ball(at + basis * Vector3(cos(a) * r * 0.82, h * 1.01, sin(a) * r * 0.82), Vector3.ONE * r * (0.3 if i % 2 == 0 else 0.22), WHITE, 8, 4)

static func _gold_star(s: Sculpt, c: Vector3, ro: float, tilt: float, col: Color, core: Color) -> void:
	var o := PackedVector2Array()
	for i in 10:
		var a := PI * 0.5 + i * PI / 5.0
		var a1 := a + PI / 5.0
		var p0 := Vector2(cos(a), sin(a)) * (ro if i % 2 == 0 else ro * 0.48)
		var p1 := Vector2(cos(a1), sin(a1)) * (ro if i % 2 == 1 else ro * 0.48)
		for k in 3:
			o.append(p0.lerp(p1, k / 3.0))
	var b := Basis(Vector3.BACK, tilt)
	s.puff(o, Vector2.ZERO, 0.0, ro * 0.3, col, b, c)
	var inner := PackedVector2Array()
	for q in o:
		inner.append(q * 0.52)
	for z: float in [1.0, -1.0]:   # a brighter star on both faces
		s.puff(inner, Vector2.ZERO, z * ro * 0.27, ro * 0.08, core, b, c)

# a flame tongue a -> d, S-shaped over b and c: thick near the root, flicking to a point
static func _flame(s: Sculpt, a: Vector3, b: Vector3, c: Vector3, d: Vector3, r: float, col: Color) -> void:
	var pts: Array = []
	var radii: Array = [0.7, 1.0, 0.92, 0.72, 0.52, 0.34, 0.18, 0.02]
	for i in radii.size():
		var t := float(i) / (radii.size() - 1)
		pts.append(a.bezier_interpolate(b, c, d, t))
		radii[i] *= r
	s.tube(pts, radii, col, 7, 0.55)

static func _ball_tee(s: Sculpt, at: Vector3) -> void:
	s.lathe(at, [[0.014, 0.0], [0.006, 0.006], [0.005, 0.016], [0.01, 0.024]], GOLD_D, 12)
	s.ball(at + Vector3(0, 0.04, 0), Vector3.ONE * 0.019, WHITE, 14, 8)

static func _star(s: Sculpt, v: int) -> void:
	_plinth(s, BLACK, RED if v < 6 else DARK_RED)
	if v == 4:   # version 2, clean: cup, column of fire, tongues streaming back from the star
		var cup := Vector3(-0.042, 0.06, 0)
		_cup(s, cup, 0.09, RED)
		var c := Vector3(0.018, 0.283, 0.006)
		var from := cup + Vector3(0, 0.082, 0)
		_curve(s, from, Vector3(-0.038, 0.21, 0), c + Vector3(0, -0.008, -0.012), [0.022, 0.018, 0.019, 0.024, 0.028], ORANGE, 10)
		var k := c + Vector3(0, 0, -0.018)
		var m := from + Vector3(0, -0.004, 0)
		# the tail: long tongues torn back from the star
		_flame(s, k + Vector3(-0.02, 0.01, 0), Vector3(-0.09, 0.3, -0.02), Vector3(-0.05, 0.21, -0.02), Vector3(-0.11, 0.17, -0.015), 0.022, RED)
		_flame(s, k + Vector3(0.02, -0.02, 0), Vector3(0.055, 0.2, -0.02), Vector3(-0.005, 0.18, -0.02), Vector3(0.03, 0.11, -0.012), 0.022, RED)
		_flame(s, k + Vector3(0.025, 0.0, -0.006), Vector3(0.1, 0.25, -0.022), Vector3(0.055, 0.19, -0.022), Vector3(0.104, 0.142, -0.015), 0.019, ORANGE)
		# licks rising out of the cup
		_flame(s, m + Vector3(-0.016, 0, 0.006), Vector3(-0.092, 0.16, 0.012), Vector3(-0.05, 0.195, 0.012), Vector3(-0.092, 0.235, 0.012), 0.014, YELLOW)
		_flame(s, m + Vector3(0.012, 0, 0.012), Vector3(0.026, 0.175, 0.03), Vector3(-0.022, 0.185, 0.03), Vector3(0.008, 0.232, 0.028), 0.014, YELLOW)
		_flame(s, m + Vector3(0.018, 0, -0.004), Vector3(0.052, 0.155, 0.004), Vector3(0.028, 0.175, 0.004), Vector3(0.056, 0.2, 0.004), 0.011, RED)
		_gold_star(s, c, 0.096, -0.38, YELLOW, GOLD)
		_ball_tee(s, Vector3(0.058, 0.06, 0.035))
	elif v == 5:   # the fire spirals up out of the cup to an upright star
		var cup := Vector3(0, 0.06, 0)
		_cup(s, cup, 0.088, RED)
		for i in 3:
			var pts: Array = []
			var radii: Array = []
			for k in 11:
				var t := k / 10.0
				var a := TAU * i / 3.0 + t * 4.2
				var w := 0.012 + sin(t * PI) * 0.034
				pts.append(Vector3(cos(a) * w, lerpf(0.142, 0.268, t), sin(a) * w * 0.8 - t * 0.018))
				radii.append(0.004 + sin(minf(t * 1.25, 1.0) * PI) * 0.015)
			s.tube(pts, radii, [RED, ORANGE, YELLOW][i], 9)
		for x: float in [-1.0, 1.0]:
			_flame(s, Vector3(x * 0.015, 0.26, -0.018), Vector3(x * 0.085, 0.26, -0.022), Vector3(x * 0.045, 0.19, -0.022), Vector3(x * 0.098, 0.158, -0.018), 0.017, ORANGE)
			_flame(s, Vector3(x * 0.022, 0.142, -0.006), Vector3(x * 0.07, 0.165, -0.008), Vector3(x * 0.035, 0.19, -0.008), Vector3(x * 0.062, 0.218, -0.008), 0.01, YELLOW)
		_gold_star(s, Vector3(0, 0.3, 0), 0.096, 0.0, GOLD, YELLOW)
	else:   # tipped cup foaming over, a broad comet tail of three plumes
		var tip := Basis(Vector3.BACK, -0.42)
		var foot := Vector3(-0.058, 0.074, 0)
		s.lathe(Vector3(-0.045, 0.06, 0), [[0.03, 0.0], [0.024, 0.014], [0.012, 0.022]], GOLD, 14)
		_cup(s, foot, 0.092, Color(0.1, 0.3, 0.85), tip, GOLD_L, true)
		var mouth := foot + tip * Vector3(0, 0.092, 0)
		var c := Vector3(0.028, 0.282, 0.004)
		_flame(s, c + Vector3(-0.022, 0.0, -0.018), Vector3(-0.11, 0.3, -0.016), Vector3(-0.045, 0.2, -0.014), Vector3(-0.108, 0.175, -0.012), 0.027, RED)
		_flame(s, c + Vector3(0.012, -0.028, -0.018), Vector3(0.07, 0.19, -0.016), Vector3(-0.01, 0.19, -0.014), Vector3(0.05, 0.115, -0.01), 0.027, RED)
		_curve(s, mouth + Vector3(0, -0.006, 0), Vector3(-0.03, 0.21, 0), c + Vector3(0, -0.006, -0.012), [0.022, 0.022, 0.025, 0.03, 0.032], ORANGE, 10)
		_flame(s, mouth + Vector3(-0.012, -0.004, 0.012), Vector3(-0.08, 0.2, 0.022), Vector3(-0.02, 0.215, 0.026), Vector3(-0.07, 0.255, 0.022), 0.015, YELLOW)
		_flame(s, mouth + Vector3(0.014, -0.004, 0.012), Vector3(0.05, 0.19, 0.03), Vector3(-0.008, 0.195, 0.036), Vector3(0.028, 0.232, 0.032), 0.015, YELLOW)
		_gold_star(s, c, 0.092, -0.46, YELLOW, GOLD)
		_ball_tee(s, Vector3(0.056, 0.06, 0.028))

# ---------- laurel ----------

# A Roman wreath: two branches from the back (angle 0) round to the open front, `xf` lays the circle (x/z plane, y up).
static func _wreath(s: Sculpt, xf: Transform3D, rad: float, gap: float, size := 1.0) -> void:
	var up := xf.basis.y.normalized()
	for side: float in [-1.0, 1.0]:
		var at := func(t: float) -> Vector3:
			var a := side * t * (PI - gap)
			return xf * Vector3(sin(a) * rad, 0, -cos(a) * rad)
		var pts: Array = []
		var radii: Array = []
		for i in 11:
			pts.append(at.call(i / 10.0))
			radii.append(0.0042 - i * 0.00022)
		s.tube(pts, radii, GOLD_D, 6)
		for i in 7:
			var t := 0.04 + i * 0.138
			var q: Vector3 = at.call(t)
			var d: Vector3 = ((at.call(t + 0.02) as Vector3) - q).normalized()
			var out := (q - xf.origin).normalized()
			var k := size * (1.0 - i * 0.035)
			s.leaf(q, d * 0.8 + out * 0.6 + up * 0.08, up, 0.047 * k, 0.022 * k, GOLD)
			s.leaf(q, d * 0.85 - out * 0.52 - up * 0.04, up, 0.04 * k, 0.019 * k, GOLD_L)
		var end: Vector3 = at.call(1.0)
		s.leaf(end, end - (at.call(0.96) as Vector3), up, 0.038 * size, 0.018 * size, GOLD)
	# the tie at the back with two ribbon tails
	var knot := xf * Vector3(0, 0, -rad)
	var x := xf.basis.x.normalized()
	var out_b := (knot - xf.origin).normalized()
	s.ball(knot, Vector3.ONE * 0.011, RED, 10, 6)
	for side: float in [-1.0, 1.0]:
		var pts: Array = [knot, knot + x * side * 0.016 + out_b * 0.012 - up * 0.006, knot + x * side * 0.024 + out_b * 0.024 - up * 0.014, knot + x * side * 0.038 + out_b * 0.028 - up * 0.022]
		s.tube(pts, [0.005, 0.007, 0.007, 0.004], RED, 6, 0.4, up)

static func _laurel(s: Sculpt, v: int) -> void:
	if v == 4:   # upright on a small golden stand, open at the top
		_plinth(s, DARK_RED.darkened(0.25), DARK_RED)
		s.lathe(Vector3.ZERO, [[0.036, 0.059], [0.03, 0.07], [0.012, 0.079], [0.008, 0.098], [0.013, 0.106], [0.008, 0.114]], GOLD_D, 16)
		# circle stands in x/y: local -z (the tie) points down, local y points to the viewer
		var xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.205, 0))
		_wreath(s, xf, 0.086, 0.42, 1.05)
	elif v == 5:   # lying on a dark red cushion, tipped towards the viewer
		_plinth(s, BLACK, Color(0.18, 0.16, 0.2))
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(38.0))
		var c := Vector3(0, 0.138, -0.004)
		s.block(c, [[-0.028, 0.05, 0.04], [-0.022, 0.085, 0.068], [-0.006, 0.102, 0.083], [0.006, 0.1, 0.081], [0.018, 0.08, 0.064], [0.022, 0.03, 0.024]], DARK_RED, tilt, 0.45, 28)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:   # tassels
				var q := c + tilt * Vector3(x * 0.093, 0, z * 0.075)
				s.ball(q, Vector3.ONE * 0.009, GOLD, 8, 5)
		s.block(Vector3(0, 0, -0.012), [[0.058, 0.055, 0.04], [0.108, 0.04, 0.025], [0.122, 0.02, 0.012]], BLACK)
		_wreath(s, Transform3D(tilt, c + tilt * Vector3(0, 0.03, 0.002)), 0.066, 0.45, 0.92)
	else:   # on a short fluted marble column
		_plinth(s, Color(0.14, 0.2, 0.4), Color(0.2, 0.3, 0.55))
		s.block(Vector3.ZERO, [[0.058, 0.05, 0.05], [0.074, 0.05, 0.05], [0.078, 0.044, 0.044]], MARBLE, Basis(), 0.2)
		var flutes: Array = []
		for l: Array in [[0.076, 0.0], [0.076, 0.037], [0.18, 0.033], [0.18, 0.0]]:
			var ring := PackedVector3Array()
			for k in 40:
				var a := TAU * k / 40.0
				var r: float = l[1] * (1.0 if k % 4 != 0 else 0.84)
				ring.append(Vector3(cos(a) * r, l[0], sin(a) * r))
			flutes.append(ring)
		s.loft(flutes, MARBLE)
		s.lathe(Vector3.ZERO, [[0.036, 0.176], [0.047, 0.188], [0.045, 0.194]], MARBLE, 20)
		s.block(Vector3.ZERO, [[0.193, 0.048, 0.048], [0.207, 0.051, 0.051], [0.21, 0.047, 0.047]], MARBLE, Basis(), 0.2)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(30.0))
		var c := Vector3(0, 0.248, 0)
		var wedge: Array = []
		for l: Array in [[0.0, 0.0, false], [0.046, 0.0, false], [0.07, -0.012, true], [0.071, -0.005, true], [0.0, -0.005, true]]:
			var ring := PackedVector3Array()
			for k in 24:
				var a := TAU * k / 24.0
				var q := Vector3(cos(a) * l[0], l[1], sin(a) * l[0])
				ring.append(c + tilt * q if l[2] else Vector3(q.x, 0.207, q.z))
			wedge.append(ring)
		s.loft(wedge, MARBLE)
		s.lathe(c, [[0.061, -0.006], [0.061, -0.0035], [0.056, -0.0025]], Color(0.1, 0.17, 0.42), 24, tilt)
		_wreath(s, Transform3D(tilt, c + tilt * Vector3(0, 0.001, 0)), 0.068, 0.45, 0.94)

# ---------- iron liver ----------

# front view: big round right lobe (our left), thin pointed left lobe, a notch in the lower edge
const _LIVER := [Vector2(-0.113, 0.058), Vector2(-0.108, 0.108), Vector2(-0.087, 0.142), Vector2(-0.052, 0.159), Vector2(-0.014, 0.154), Vector2(0.014, 0.136),
	Vector2(0.05, 0.137), Vector2(0.09, 0.126), Vector2(0.113, 0.104), Vector2(0.108, 0.082), Vector2(0.082, 0.07), Vector2(0.048, 0.064), Vector2(0.024, 0.048), Vector2(0.012, 0.072),
	Vector2(-0.004, 0.04), Vector2(-0.038, 0.015), Vector2(-0.074, 0.0), Vector2(-0.102, 0.018)]
const _LIVER_MID := Vector2(-0.045, 0.078)
# flat faces, rounded edge: the outline is what reads
const _FLAT := [[0.0, -1.0], [0.72, -0.97], [0.9, -0.84], [0.98, -0.55], [1.0, 0.0], [0.98, 0.55], [0.9, 0.84], [0.72, 0.97], [0.0, 1.0]]

static func _anvil(s: Sculpt, col: Color, face: Color) -> void:
	s.block(Vector3.ZERO, [[0.058, 0.066, 0.046], [0.07, 0.066, 0.046], [0.078, 0.044, 0.031], [0.092, 0.03, 0.025], [0.112, 0.034, 0.028], [0.126, 0.062, 0.04], [0.136, 0.066, 0.043]], col, Basis(), 0.3)
	s.block(Vector3(0.004, 0, 0), [[0.134, 0.07, 0.044], [0.137, 0.074, 0.047], [0.155, 0.074, 0.047], [0.158, 0.07, 0.043]], face, Basis(), 0.2)
	s.tube([Vector3(-0.064, 0.145, 0), Vector3(-0.09, 0.147, 0), Vector3(-0.112, 0.152, 0)], [0.015, 0.01, 0.003], face, 12)

# the organ, standing with its lowest point at `at`
static func _organ(s: Sculpt, at: Vector3, col: Color, line: Color, rim := Color(0, 0, 0, 0)) -> void:
	var o := _smooth(_LIVER, 2)
	var d := 0.027
	s.puff(o, _LIVER_MID, 0.0, d, col, Basis(), at, _FLAT)
	if rim.a > 0.0:
		var pts: Array = []
		var radii: Array = []
		for i in o.size() + 1:
			var q := o[i % o.size()]
			pts.append(at + Vector3(q.x, q.y, 0))
			radii.append(0.009)
		s.tube(pts, radii, rim, 6)
	# the ligament between the lobes, lying on both faces
	for z: float in [1.0, -1.0]:
		var pts: Array = []
		for q: Array in [[0.014, 0.133, 0.82], [0.011, 0.12, 0.99], [0.008, 0.096, 1.02], [0.012, 0.075, 0.86]]:
			pts.append(at + Vector3(q[0], q[1], z * d * q[2]))
		s.tube(pts, [0.0035, 0.005, 0.005, 0.0035], line, 7)

static func _gall(s: Sculpt, at: Vector3) -> void:   # pear hanging below the right lobe's edge
	var b := Basis(Vector3.BACK, -0.5)
	s.lathe(at, [[0.008, -0.031], [0.017, -0.024], [0.02, -0.012], [0.016, 0.004], [0.008, 0.018], [0.005, 0.03]], GREEN, 14, b)
	s.ball(at + b * Vector3(-0.007, -0.01, 0.017), Vector3(0.0045, 0.008, 0.003), Color(0.75, 1.0, 0.6), 8, 4, b)

static func _hammer(s: Sculpt, head: Vector3, end: Vector3) -> void:
	var d := (head - end).normalized()
	var x := d.cross(Vector3.BACK).normalized()
	s.tube([end, end.lerp(head, 0.35), head], [0.009, 0.0075, 0.007], WOOD, 9)
	s.tube([head - x * 0.025, head - x * 0.019, head + x * 0.019, head + x * 0.025], [0.012, 0.017, 0.017, 0.012], IRON_L, 10)

static func _spark(s: Sculpt, c: Vector3, r: float) -> void:
	var o := PackedVector2Array()
	for i in 8:
		var a := TAU * i / 8.0
		o.append(Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.28))
	s.puff(o, Vector2.ZERO, 0.0, r * 0.22, YELLOW, Basis(), c)

static func _liver(s: Sculpt, v: int) -> void:
	_plinth(s, WOOD_D, WOOD_D.lightened(0.12))
	var at := Vector3(-0.001, 0.174, 0)
	s.block(Vector3(-0.055, 0, 0), [[0.154, 0.018, 0.018], [0.184, 0.012, 0.012]], IRON)   # prop under the big lobe
	var gall := Vector3(-0.004, 0.014, 0.034)
	if v == 4:   # polished white steel on a near-black anvil, the hammer at its side
		_anvil(s, IRON.darkened(0.45), IRON)
		_organ(s, at, STEEL, IRON_L)
		_gall(s, at + gall)
		_hammer(s, Vector3(0.09, 0.17, 0.046), Vector3(0.1, 0.068, 0.056))
		for q: Array in [[0.036, 0.35, 0.028], [0.085, 0.366, 0.018], [0.092, 0.328, 0.014]]:
			_spark(s, Vector3(q[0], q[1], 0), q[2])
	elif v == 5:   # red copper steel, liver-coloured, a light line between the lobes
		_anvil(s, IRON.darkened(0.3), IRON_L)
		_organ(s, at, COPPER, Color(1.0, 0.86, 0.72))
		_gall(s, at + gall)
		_hammer(s, Vector3(0.096, 0.082, 0.05), Vector3(0.03, 0.071, 0.064))
		for q: Array in [[-0.092, 0.352, 0.017], [0.038, 0.352, 0.028], [0.092, 0.33, 0.015]]:
			_spark(s, Vector3(q[0], q[1], 0), q[2])
	else:   # steel inside a thick red outline, like a sign
		_anvil(s, IRON_L.darkened(0.2), IRON_L)
		var k := at + Vector3(0, 0.006, 0)
		_organ(s, k, STEEL, RED, RED)
		_gall(s, k + gall)
		_hammer(s, Vector3(-0.092, 0.082, 0.052), Vector3(-0.03, 0.071, 0.066))
		for q: Array in [[0.045, 0.357, 0.028], [0.09, 0.338, 0.017]]:
			_spark(s, Vector3(q[0], q[1], 0), q[2])

# ---------- diplomat ----------

static func _oval(c: Vector2, rx: float, ry: float, n := 22) -> PackedVector2Array:
	var o := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		o.append(c + Vector2(signf(cos(a)) * pow(absf(cos(a)), 0.85) * rx, signf(sin(a)) * pow(absf(sin(a)), 0.85) * ry))
	return o

# speech bubble; side = which way the tail points
static func _bubble(s: Sculpt, c: Vector2, z: float, col: Color, side: float) -> void:
	s.puff(_oval(c, 0.06, 0.044), c, z, 0.011, col)
	var tail := PackedVector2Array([c + Vector2(side * 0.018, -0.03), c + Vector2(side * 0.062, -0.062), c + Vector2(side * 0.05, -0.014)])
	s.puff(tail, (tail[0] + tail[1] + tail[2]) / 3.0, z, 0.007, col)

static func _talk(s: Sculpt, mid: Vector2) -> void:
	var a := mid + Vector2(0.016, 0.038)
	var b := mid + Vector2(-0.016, -0.038)
	_bubble(s, a, 0.0, WHITE, 1.0)
	_bubble(s, b, 0.019, TEAL, -1.0)
	_curve(s, Vector3(0, mid.y - 0.135, -0.022), Vector3(0, mid.y - 0.095, -0.022), Vector3(b.x + 0.008, b.y - 0.032, 0.015), [0.006, 0.006, 0.0055, 0.0055, 0.005], GOLD_D, 7)
	for i in 3:
		s.ball(Vector3(b.x + (i - 1) * 0.027, b.y, 0.03), Vector3(0.0095, 0.0095, 0.005), WHITE, 10, 6)
	var o: Array = []
	for i in 16:   # the classic heart curve
		var t := TAU * i / 16.0
		o.append(Vector2(pow(sin(t), 3.0) * 16.0, 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) * 0.0018)
	var heart := _smooth(o, 1)
	s.puff(heart, Vector2(0, -0.002), 0.0145, 0.007, RED, Basis(), Vector3(a.x + 0.006, a.y + 0.004, 0))

static func _diplomat(s: Sculpt, v: int) -> void:
	var z := -0.022
	var mid := Vector2(0, 0.228)
	if v == 4:   # version 3, clean: gold laurel of real leaves
		_plinth(s, Color(0.08, 0.28, 0.2), Color(0.12, 0.4, 0.29))
		s.lathe(Vector3(0, 0, z), [[0.028, 0.058], [0.018, 0.07], [0.008, 0.078], [0.007, 0.104]], GOLD, 14)
		for side: float in [-1.0, 1.0]:
			var at := func(t: float) -> Vector3:
				var a := 0.06 + t * 2.62
				return Vector3(side * sin(a) * 0.09, mid.y - cos(a) * 0.125, z)
			var pts: Array = []
			var radii: Array = []
			for i in 11:
				pts.append(at.call(i / 10.0))
				radii.append(0.005 - i * 0.00025)
			s.tube(pts, radii, GOLD_D, 7)
			for i in 6:
				var t := 0.12 + i * 0.155
				var q: Vector3 = at.call(t)
				var d: Vector3 = ((at.call(t + 0.02) as Vector3) - q).normalized()
				var out := Vector3(q.x - 0.0, q.y - mid.y, 0).normalized()
				s.leaf(q, d * 0.82 + out * 0.57, Vector3.BACK, 0.04, 0.02, GOLD)
				s.leaf(q, d * 0.88 - out * 0.47, Vector3.BACK, 0.031, 0.017, GOLD_L)
			var end: Vector3 = at.call(1.0)
			s.leaf(end, end - (at.call(0.96) as Vector3), Vector3.BACK, 0.03, 0.015, GOLD)
		s.ball(Vector3(0, mid.y - 0.125, z), Vector3.ONE * 0.01, RED, 10, 6)
	elif v == 5:   # smooth golden ring with a bead on top
		_round_plinth(s, Color(0.1, 0.16, 0.4), Color(0.18, 0.28, 0.62))
		s.lathe(Vector3(0, 0, z), [[0.03, 0.058], [0.018, 0.07], [0.009, 0.08], [0.008, 0.104], [0.012, 0.112]], GOLD, 14)
		var pts: Array = []
		var radii: Array = []
		for i in 41:
			var a := TAU * i / 40.0
			pts.append(Vector3(sin(a) * 0.104, mid.y - cos(a) * 0.118, z))
			radii.append(0.0085)
		s.tube(pts, radii, GOLD, 10)
		s.ball(Vector3(0, mid.y + 0.132, z), Vector3.ONE * 0.012, GOLD_L, 12, 8)
	else:   # the frame is itself a big golden speech bubble
		_plinth(s, BLACK, Color(0.16, 0.15, 0.2))
		var up := mid + Vector2(0, 0.012)
		var o := _oval(Vector2(0, 0), 0.103, 0.108, 40)
		var pts: Array = []
		var radii: Array = []
		for i in 41:   # from the bottom left round to the bottom left, pulled out into the tail
			var q := o[(i + 24) % 40]
			if i == 10:
				q = Vector2(0.088, -0.132)
			pts.append(Vector3(q.x + up.x, q.y + up.y, z))
			radii.append(0.0085)
		s.tube(pts, radii, GOLD, 10)
		s.lathe(Vector3(0, 0, z), [[0.03, 0.058], [0.018, 0.07], [0.009, 0.08], [0.008, up.y - 0.11]], GOLD_D, 14)
	_talk(s, mid)
