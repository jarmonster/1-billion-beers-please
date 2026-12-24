# Hairstyles and headgear for character.gd: a shell grown from the head's own surface with a free lower edge
# (hairline, fringe, sideburns, nape), plus spikes, ponytail, bun, peak and brim. `b` is a Character.Buf.
# Half tables run from the front (0 deg) to the back (180 deg) in 8 steps; both sides mirror unless "tilt" is given.
extends RefCounted

const SIDES := 14
const HAIR := 1    # part ids of character.gd
const HAT := 11
const CROWN := 1.862
const LEVELS := [0.0, 0.2, 0.42, 0.63, 0.82, 0.95]
# low = lower edge (y), th = thickness, up = extra height on top, two = also draw the inside (hanging hair),
# tilt = the fringe drops to one side, lump = uneven surface
const STYLES := {
	0: {"low": [1.772, 1.780, 1.770, 1.700, 1.742, 1.668, 1.645, 1.640], "th": [0.016, 0.013, 0.009, 0.008, 0.008, 0.010, 0.012, 0.012], "up": 0.014, "tilt": 0.010},
	2: {"low": [1.822, 1.795, 1.640, 1.490, 1.450, 1.425, 1.410, 1.405], "th": [0.008, 0.016, 0.021, 0.022, 0.022, 0.024, 0.030, 0.032], "up": 0.010, "two": true},
	4: {"low": [1.800, 1.796, 1.780, 1.715, 1.742, 1.690, 1.665, 1.655], "th": [0.007, 0.007, 0.007, 0.006, 0.006, 0.007, 0.010, 0.012], "up": 0.008},
	5: {"low": [1.790, 1.786, 1.772, 1.705, 1.745, 1.680, 1.655, 1.650], "th": [0.010, 0.009, 0.007, 0.006, 0.006, 0.007, 0.008, 0.008], "up": 0.008},
	6: {"low": [1.822, 1.765, 1.700, 1.690, 1.690, 1.650, 1.630, 1.625], "th": [0.010, 0.022, 0.024, 0.018, 0.016, 0.016, 0.018, 0.018], "up": 0.012},
	7: {"low": [1.752, 1.752, 1.640, 1.590, 1.590, 1.592, 1.600, 1.602], "th": [0.014, 0.015, 0.026, 0.030, 0.028, 0.026, 0.026, 0.026], "up": 0.012, "two": true},
	8: {"low": [1.785, 1.780, 1.755, 1.690, 1.700, 1.655, 1.635, 1.630], "th": [0.030, 0.034, 0.036, 0.034, 0.034, 0.036, 0.036, 0.036], "up": 0.040, "lump": 0.009},
	9: {"low": [1.785, 1.765, 1.665, 1.580, 1.550, 1.530, 1.520, 1.515], "th": [0.016, 0.022, 0.026, 0.028, 0.028, 0.030, 0.032, 0.032], "up": 0.014, "two": true, "tilt": 0.022, "lump": 0.005},
	10: {"low": [1.800, 1.796, 1.780, 1.715, 1.742, 1.690, 1.665, 1.655], "th": [0.007, 0.007, 0.007, 0.006, 0.006, 0.007, 0.009, 0.010], "up": 0.008},
	11: {"low": [1.790, 1.786, 1.775, 1.720, 1.765, 1.720, 1.670, 1.650], "th": [0.008, 0.006, 0.004, 0.004, 0.004, 0.004, 0.006, 0.008], "up": 0.010},
}
const TAIL := [[1.795, -0.092, 0.024, 0.020], [1.780, -0.116, 0.017, 0.016], [1.765, -0.132, 0.031, 0.026],
	[1.690, -0.150, 0.034, 0.028], [1.600, -0.152, 0.026, 0.021], [1.490, -0.144, 0.007, 0.007]]
const HATS := {   # shells over flat hair; bucket and bandana get their extra pieces in build()
	1: {"low": [1.795, 1.794, 1.788, 1.776, 1.764, 1.752, 1.745, 1.742], "th": [0.021], "up": 0.028},
	3: {"low": [1.786, 1.785, 1.782, 1.778, 1.772, 1.768, 1.765, 1.764], "th": [0.024], "up": 0.022},
	4: {"low": [1.775, 1.772, 1.762, 1.745, 1.728, 1.712, 1.705, 1.702], "th": [0.020], "up": 0.040},
	5: {"low": [1.780, 1.779, 1.772, 1.764, 1.750, 1.730, 1.715, 1.708], "th": [0.015], "up": 0.012},
	6: {"low": [1.795, 1.794, 1.788, 1.776, 1.764, 1.752, 1.745, 1.742], "th": [0.017], "up": 0.012},
}

static func build(b: RefCounted, head: Array, hf: float, style: int, hat: int, loft: Callable) -> void:
	if STYLES.has(style):
		var s: Dictionary = STYLES[style]
		if hat != 0:   # pressed flat under the hat
			s = s.duplicate()
			s["up"] = 0.0
			s["flat"] = true
		_shell(b, head, hf, s, HAIR, false)
	match style:
		4:
			var rings := []
			for r: Array in TAIL:
				rings.append([Vector3(0, r[0], r[1] * hf), r[2], r[3]])
			loft.call(b, rings, HAIR, 7)
		10:
			if hat == 0:   # bun high on the back of the head
				var rings := []
				for r: Array in [[1.822, 0.018], [1.838, 0.040], [1.868, 0.048], [1.898, 0.038], [1.914, 0.014]]:
					rings.append([Vector3(0, r[0], -0.078 * hf), r[1], r[1]])
				loft.call(b, rings, HAIR, 7)
		5:
			if hat == 0:   # gelled spikes: rows over the whole top, leaning forward at the front
				for row: Array in [[1.800, 9, 0.022, 0.0], [1.832, 8, 0.024, 0.5], [1.852, 5, 0.026, 0.25]]:
					var n: int = row[1]
					for k in n:
						var a: float = TAU * (k + row[3]) / n
						_spike(b, head, hf, a, row[0], row[2] * (1.0 if cos(a) > -0.3 else 0.7), 0.6 if cos(a) > 0.5 else 0.1)
		11:
			if hat == 0:   # faux hawk: a ridge of spikes along the middle
				for e: Array in [[0.0, 1.800, 0.036], [0.35, 1.822, 0.044], [-0.35, 1.822, 0.044], [0.0, 1.842, 0.056], [0.5, 1.853, 0.058],
						[-0.5, 1.853, 0.058], [PI + 0.4, 1.853, 0.054], [PI - 0.4, 1.853, 0.054], [PI, 1.838, 0.046], [PI, 1.812, 0.036]]:
					_spike(b, head, hf, e[0], e[1], e[2], 0.35)
	if hat == 0:
		return
	_shell(b, head, hf, HATS[1 if hat == 2 else hat], HAT, hat == 2)
	match hat:
		1: _peak(b, hf, 1.0)
		2: _peak(b, hf, -1.0)
		3: _brim(b, head, hf)
		6:   # police cap: a flat crown wider than the band, and a peak
			var rings := []
			for r: Array in [[1.808, 0.092, 0.112], [1.838, 0.094, 0.114], [1.872, 0.113, 0.134], [1.894, 0.106, 0.126], [1.902, 0.070, 0.084]]:
				rings.append([Vector3(0, r[0], -0.010), r[1] * hf, r[2] * hf])
			loft.call(b, rings, HAT, 10, false, PackedVector2Array(), Vector2i(0, 1))
			_peak(b, hf, 1.0)
		5:   # knot and two loose ends at the nape
			for s: float in [-1.0, 1.0]:
				_quad(b, Vector3(0.0, 1.735, -0.112), Vector3(s * 0.012, 1.715, -0.118), Vector3(s * 0.040, 1.640, -0.130), Vector3(s * 0.014, 1.650, -0.134), HAT)

# Head surface at angle a (0 = front, + = character's left) and height y; hanging hair falls straight from the ears.
static func _head(head: Array, hf: float, a: float, y: float) -> Vector3:
	var yy := clampf(y, 1.700, 1.857)
	var i := 0
	while i < head.size() - 2 and yy > float(head[i + 1][0]):
		i += 1
	var u := clampf((yy - float(head[i][0])) / (float(head[i + 1][0]) - float(head[i][0])), 0.0, 1.0)
	var rx: float = lerpf(head[i][1], head[i + 1][1], u)
	var rz: float = lerpf(head[i][2], head[i + 1][2], u)
	if y < 1.700 and cos(a) < 0.0:   # the nape curves in under short hair
		rz -= clampf((1.700 - y) * 0.12, 0.0, 0.008)
	return Vector3(sin(a) * rx * hf, y, cos(a) * rz * hf + lerpf(head[i][3], head[i + 1][3], u))

static func _shell(b: RefCounted, head: Array, hf: float, s: Dictionary, part: int, flip: bool) -> void:
	var low: Array = s.low
	var th: Array = s.th
	var up: float = s.up
	var tilt: float = s.get("tilt", 0.0)
	var lump: float = s.get("lump", 0.0)
	var two: bool = s.get("two", false)
	var P: Array[PackedVector3Array] = []
	for i in LEVELS.size() + 1:
		var row := PackedVector3Array()
		row.resize(SIDES)
		P.append(row)
	for j in SIDES:
		var a := TAU * j / SIDES
		var h := mini(j, SIDES - j)
		if flip:
			h = SIDES / 2 - h
		var lo: float = low[h]
		if tilt > 0.0 and h < 3:
			lo += tilt * sin(a) * 2.0
		var t: float = th[h] if th.size() > 1 else th[0]
		var rad := Vector3(sin(a), 0.0, cos(a))
		for i in LEVELS.size():
			var y: float = lerpf(lo, 1.857, LEVELS[i])
			var k := smoothstep(1.79, 1.86, y)
			var tt := t
			if s.has("flat"):
				tt = lerpf(t, 0.007, smoothstep(1.66, 1.76, y))
			if lump > 0.0:
				tt += lump * (1.0 if (i + j) % 2 == 0 else -1.0)
			P[i + 1][j] = _head(head, hf, a, y) + rad * tt * (1.0 - 0.35 * k) + Vector3(0, up * k, 0)
		var inner := minf(t + 0.004, 0.024)
		P[0][j] = P[1][j] - rad * inner + Vector3(0, 0.006, 0)   # the edge folds back to the head
	var apex := Vector3(0.0, CROWN + up, float(head[head.size() - 1][3]))
	var N: Array[PackedVector3Array] = []
	for i in P.size():
		var nr := PackedVector3Array()
		nr.resize(SIDES)
		for j in SIDES:
			var hi: Vector3 = P[i + 1][j] if i + 1 < P.size() else apex
			var along: Vector3 = hi - P[maxi(i - 1, 1)][j] if i > 0 else Vector3.UP
			var around: Vector3 = P[i][(j + 1) % SIDES] - P[i][(j + SIDES - 1) % SIDES]
			var n := along.cross(around).normalized()
			if n.dot(P[i][j] - Vector3(0, 1.74, -0.01)) < 0.0:
				n = -n
			nr[j] = n if i > 0 else Vector3.DOWN
		N.append(nr)
	for i in P.size() - 1:
		for j in SIDES:
			var k := (j + 1) % SIDES
			b.tri(P[i][j], P[i + 1][j], P[i + 1][k], N[i][j], N[i + 1][j], N[i + 1][k], part)
			b.tri(P[i][j], P[i + 1][k], P[i][k], N[i][j], N[i + 1][k], N[i][k], part)
			if two and i > 0 and i < 4 and minf(P[1][j].y, P[1][k].y) < 1.70:
				b.tri(P[i][j], P[i + 1][j], P[i + 1][k], -N[i][j], -N[i + 1][j], -N[i + 1][k], part)
				b.tri(P[i][j], P[i + 1][k], P[i][k], -N[i][j], -N[i + 1][k], -N[i][k], part)
	var last := P.size() - 1
	for j in SIDES:
		var k := (j + 1) % SIDES
		b.tri(P[last][j], apex, P[last][k], N[last][j], Vector3.UP, N[last][k], part)

static func _spike(b: RefCounted, head: Array, hf: float, a: float, y: float, length: float, lean: float) -> void:
	var p := _head(head, hf, a, y)
	var rad := Vector3(sin(a), 0.0, cos(a))
	var d := (p - Vector3(0, 1.755, -0.01)).normalized()
	d = (d + Vector3(0, 0.35, lean)).normalized()
	var side := Vector3.UP.cross(rad).normalized()
	var fwd := side.cross(d).normalized()
	side = d.cross(fwd).normalized()
	var tip := p + d * (length + 0.012)
	var c: Array[Vector3] = [p + side * 0.027 - d * 0.006, p - side * 0.013 + fwd * 0.023 - d * 0.006, p - side * 0.013 - fwd * 0.023 - d * 0.006]
	for k in 3:
		var q := c[(k + 1) % 3]
		var n := (q - c[k]).cross(tip - c[k]).normalized()
		if n.dot((c[k] + q) * 0.5 - p) < 0.0:
			n = -n
		b.tri(c[k], q, tip, n, n, (n + Vector3.UP * 0.5).normalized(), HAIR)

# A thin sheet, visible from both sides.
static func _quad(b: RefCounted, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, part: int) -> void:
	var n := (p1 - p0).cross(p2 - p0).normalized()
	if n.y < 0.0:
		n = -n
	for s: float in [1.0, -1.0]:
		b.tri(p0, p1, p2, n * s, n * s, n * s, part)
		b.tri(p0, p2, p3, n * s, n * s, n * s, part)

static func _peak(b: RefCounted, hf: float, dir: float) -> void:
	var prev_i := Vector3.ZERO
	var prev_o := Vector3.ZERO
	var y0 := 1.804 if dir > 0.0 else 1.762
	for k in 7:
		var a := deg_to_rad(-66.0 + 22.0 * k)
		var x := sin(a) * 0.094 * hf
		var drop := 0.020 * sin(a) * sin(a)
		var i := Vector3(x, y0 - drop, dir * (cos(a) * 0.108 * hf) - 0.008)
		var o := Vector3(x * 0.98, y0 - drop - 0.016, dir * (cos(a) * 0.108 * hf + 0.074 * pow(cos(a), 0.6)) - 0.008)
		if k > 0:
			_quad(b, prev_i, i, o, prev_o, HAT)
		prev_i = i
		prev_o = o

static func _brim(b: RefCounted, head: Array, hf: float) -> void:
	for j in SIDES:
		var q: Array[Vector3] = []
		for k: int in [j, j + 1]:
			var a := TAU * k / SIDES
			var rad := Vector3(sin(a), 0.0, cos(a))
			var p := _head(head, hf, a, 1.792 - 0.012 * (1.0 - cos(a)))
			q.append(p + rad * 0.021)
			q.append(p + rad * 0.064 + Vector3(0, -0.036, 0))
		_quad(b, q[0], q[2], q[3], q[1], HAT)
