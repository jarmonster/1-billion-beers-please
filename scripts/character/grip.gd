# The right hand of a Character round a thing (character.gd): the fist is built to the thing's own radius, so the fingers lie on
# the glass and never in it. Hand space, metres of a man's hand of size 1: origin = wrist, -y = out along the hand, +x = out of the
# palm, +z = the thumb's side. The thing's axis is parallel to z and goes through axis().
# The vertices are moved by AT, where the wrist is in the rest pose: the shader paints the gaps between the fingers from there.
extends RefCounted

# [height, radius] from the base up
const BOTTLE := [[0.0, 0.029], [0.004, 0.0335], [0.126, 0.0335], [0.142, 0.029], [0.160, 0.0175], [0.180, 0.0145], [0.219, 0.0125], [0.2195, 0.0150],
	[0.235, 0.0145]]
# h = palm height above the base; low = when it stands on the floor; give / take = the two hands of a hand-over on one thing;
# mouth = what meets the lower lip (its own axes); touch = [height, radius] that knocks against another one
const THINGS := {
	"beer": {"h": 0.080, "low": 0.150, "give": 0.043, "take": 0.133, "mouth": Vector3(0, 0.235, -0.002), "shape": BOTTLE},
	"long_drink": {"h": 0.072, "low": 0.105, "give": 0.043, "take": 0.112, "mouth": Vector3(0.012, 0.220, 0), "shape": [[0.0, 0.030], [0.16, 0.037]]},
	"cup": {"h": 0.052, "low": 0.055, "give": 0.040, "take": 0.060, "mouth": Vector3(0, 0.1, -0.044), "shape": [[0.0, 0.032], [0.1, 0.045]]},
	"shot": {"h": 0.018, "low": 0.020, "give": 0.016, "take": 0.022, "mouth": Vector3(0, 0.065, -0.024), "shape": [[0.0, 0.019], [0.065, 0.025]]},
}
const AT := Vector3(-0.225, 0.86, 0.008)
const PALM := 0.0195           # half the palm's thickness
const OUT := 0.060             # from the wrist to the axis
const MID := -0.0006           # ... and along it
const PITCH := 0.0222          # from finger to finger (the shader's stripes)
const LONG := [0.090, 0.099, 0.094, 0.078]   # index .. little finger
const THICK := 0.0098
const MAX_BEND := 1.05         # the wrist gives this much, then the thing leans

static var _made := {}
static var _glass: ArrayMesh

static func radius(shape: Array, h: float) -> float:
	for i in shape.size() - 1:
		if h <= (shape[i + 1][0] as float):
			return lerpf(shape[i][1], shape[i + 1][1], clampf(inverse_lerp(shape[i][0], shape[i + 1][0], h), 0.0, 1.0))
	return shape[-1][1]

# Hand space: the thing's axis at palm height; k = size of the hand (thing metres per hand metre).
static func axis(kind: String, h: float, k: float) -> Vector3:
	return Vector3(PALM + radius(THINGS[kind]["shape"], h) / k, -OUT, MID)

# Closed (or half open, about to take it) round `kind`, held at height h. `Buf`: the class of character.gd, `part` = HAND.
static func fist(Buf: GDScript, part: int, kind: String, h: float, k: float, closed: bool) -> ArrayMesh:
	h = snappedf(h, 0.005)
	k = snappedf(k, 0.02)
	var id := [kind, h, k, closed]
	if _made.has(id):
		return _made[id]
	var buf: RefCounted = Buf.new()
	var shape: Array = THINGS[kind]["shape"]
	var c := axis(kind, h, k)
	var wide := 0.0 if closed else 0.020
	# palm and knuckles
	_tube(buf, part, [[Vector3(0, 0.010, 0), 0.021, 0.028], [Vector3(-0.001, -0.026, 0), 0.0205, 0.037], [Vector3(-0.002, -0.066, 0), 0.0185, 0.044],
		[Vector3(-0.004, -0.086, 0), 0.0125, 0.043]], Vector3.BACK, 8)
	var above := INF
	for i in 4:
		var z := MID + PITCH * (1.5 - i)
		var at := h + (z - MID) * k
		if at < THICK * k + 0.002 and at > -THICK * k:   # no room for it on the glass: it goes under it
			z = MID + (-THICK * k - 0.003 - h) / k
			at = -1.0
		z = minf(z, above - PITCH * 0.92)
		above = z
		var r := (radius(shape, at) / k if at > 0.0 and at < (shape[-1][0] as float) + 0.004 else 0.012) + THICK + wide
		_finger(buf, part, c, r, Vector3(-0.005, -0.080, z), z, LONG[i], 1.0, THICK, 0.0102)
	var tz := MID + 0.034
	var tr := radius(shape, clampf(h + 0.034 * k, 0.0, shape[-1][0])) / k + 0.0108 + wide
	_finger(buf, part, c, tr, Vector3(0.003, -0.012, 0.018), tz, 0.108, -1.0, 0.0118, 0.0125)
	var m: ArrayMesh = buf.call("mesh")
	_made[id] = m
	return m

# From the knuckle straight to the round of radius r about the axis c, then along it. way 1: by the finger tips' side, -1: the thumb's.
static func _finger(buf: RefCounted, part: int, c: Vector3, r: float, from: Vector3, z: float, long: float, way: float, thick: float, wide: float) -> void:
	var d := Vector2(from.x - c.x, (from.y - c.y) * -way)       # mirrored: angles run from the palm (-x) round the far side
	var dist := maxf(d.length(), r + 0.0005)
	var a0 := atan2(d.y, -d.x)
	var a1 := a0 + acos(clampf(r / dist, -1.0, 1.0))
	var straight := sqrt(maxf(dist * dist - r * r, 0.0))
	var end := a1 + maxf(long - straight, 0.012) / r
	end = minf(end, deg_to_rad(248.0))
	var pts: Array[Vector3] = [from]
	var n := maxi(int(ceil((end - a1) / deg_to_rad(38.0))), 1)
	for i in n + 1:
		var a := lerpf(a1, end, float(i) / n)
		pts.append(Vector3(c.x - cos(a) * r, c.y - way * sin(a) * r, 0.0))
	if straight > 0.02:   # the first joint
		pts.insert(1, from.lerp(pts[1], 0.55))
	var rings := []
	for i in pts.size():
		var u := float(i) / (pts.size() - 1)
		var p := pts[i]
		p.z = lerpf(from.z, z, minf(u * 2.0, 1.0))
		var t := lerpf(1.12, 0.86, u)
		rings.append([p, thick * minf(t, 1.0) if i > 0 else thick * t, wide * t])
	_tube(buf, part, rings, Vector3.BACK, 6)

# rings: [centre, half thickness, half width], the width along `side`.
static func _tube(buf: RefCounted, part: int, rings: Array, side: Vector3, sides: int) -> void:
	var last := rings.size() - 1
	var P := []
	var N := []
	for i in rings.size():
		var c: Vector3 = rings[i][0]
		var a: Vector3 = rings[maxi(i - 1, 0)][0]
		var b: Vector3 = rings[mini(i + 1, last)][0]
		var out := (b - a).slide(side).normalized().cross(side)
		var ps := PackedVector3Array()
		var ns := PackedVector3Array()
		for j in sides:
			var w := TAU * (j + 0.5) / sides
			ps.append(c + AT + out * cos(w) * (rings[i][1] as float) + side * sin(w) * (rings[i][2] as float))
			ns.append((out * cos(w) / (rings[i][1] as float) + side * sin(w) / (rings[i][2] as float)).normalized())
		P.append(ps)
		N.append(ns)
	for i in last:
		for j in sides:
			var k := (j + 1) % sides
			buf.call("tri", P[i][j], P[i + 1][j], P[i + 1][k], N[i][j], N[i + 1][j], N[i + 1][k], part)
			buf.call("tri", P[i][j], P[i + 1][k], P[i][k], N[i][j], N[i + 1][k], N[i][k], part)
	for e: int in [0, last]:
		var c: Vector3 = rings[e][0]
		var dir := (c - (rings[1 if e == 0 else last - 1][0] as Vector3)).normalized()
		var tip := c + AT + dir * (rings[e][1] as float) * 0.7
		for j in sides:
			buf.call("tri", tip, P[e][j], P[e][(j + 1) % sides], dir, N[e][j], N[e][(j + 1) % sides], part)

# How the hand sits (columns = its x, y, z): the thing's axis along `up`, the hand out along the forearm `arm` as far as that goes.
static func hold(arm: Vector3, up: Vector3, ahead: Vector3) -> Basis:
	var d := arm.slide(up)
	if d.length() < 0.35:   # in line with the arm: straight ahead
		d = ahead.slide(up).normalized().lerp(d.normalized(), d.length() / 0.35)
	d = d.normalized()
	var b := Basis(d.cross(up) * -1.0, -d, up)
	var bend := d.angle_to(arm)
	if bend > MAX_BEND:
		b = Basis(d.cross(arm).normalized(), bend - MAX_BEND) * b
	return b

# The beer bottle: brown glass, the lip a little lighter. One mesh for all of them.
static func bottle() -> ArrayMesh:
	if _glass != null:
		return _glass
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 8
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * (j + 0.5) / n
		return Vector3(cos(a) * (BOTTLE[i][1] as float), BOTTLE[i][0], sin(a) * (BOTTLE[i][1] as float))
	var nrm := func(i: int, j: int) -> Vector3:
		var a := TAU * (j + 0.5) / n
		var lo: Array = BOTTLE[maxi(i - 1, 0)]
		var hi: Array = BOTTLE[mini(i + 1, BOTTLE.size() - 1)]
		return Vector3(cos(a), clampf(((lo[1] as float) - (hi[1] as float)) / maxf((hi[0] as float) - (lo[0] as float), 0.004), -0.7, 0.7), sin(a)).normalized()
	for i in BOTTLE.size() - 1:
		for j in n:
			for q: Array in [[i, j], [i + 1, j + 1], [i + 1, j], [i, j], [i, j + 1], [i + 1, j + 1]]:
				st.set_uv(Vector2.ZERO)   # (extras.gd reads it)
				st.set_normal(nrm.call(q[0], q[1]))
				st.add_vertex(at.call(q[0], q[1]))
	for e: Array in [[0, Vector3.DOWN], [BOTTLE.size() - 1, Vector3.UP]]:
		for j in n:
			for q: Vector3 in ([Vector3(0, BOTTLE[e[0]][0], 0), at.call(e[0], j), at.call(e[0], j + 1)] if e[0] != 0 else
					[Vector3(0, BOTTLE[e[0]][0], 0), at.call(e[0], j + 1), at.call(e[0], j)]):
				st.set_uv(Vector2.ZERO)
				st.set_normal(e[1])
				st.add_vertex(q)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.47, 0.27, 0.08)
	m.roughness = 0.45
	st.set_material(m)
	_glass = st.commit()
	return _glass
