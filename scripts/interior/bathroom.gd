# 1st-floor bathroom shell: 70s brown wall tiles + dark tile floor. Fixtures are catalogue items
# (scripts/props/bathroom.gd, data/furniture_bathroom.json). Called from house_builder.gd: build(h).
# Everything is derived from the room rect and wall openings in the layout.
extends RefCounted

const Merge = preload("res://scripts/merge.gd")
const L = preload("res://scripts/house_layout.gd")

const LEVEL := 1
const T := 0.01   # tile half-thickness: faces 1 cm proud of the wall face, backs buried in it

static func build(h) -> void:
	if not h.shows(LEVEL):
		return
	var r: Array = L.room(LEVEL, "Bathroom")
	var y0 := L.base(LEVEL)
	h._box(Vector3(r[0], y0, r[1]), Vector3(r[2], y0 + 0.01, r[3]), "bath_floor", false)
	for sd in 4:
		side(h, LEVEL, r, sd, y0, y0 + L.wall_h(LEVEL) + 0.01, "bath_wall", T)   # top pokes 1 cm into the slab above

# Tiles one wall of room rect r between heights ya and yb, leaving the openings free; faces stand `t` proud.
# sd 0 west, 1 east, 2 north, 3 south. Also used by trim.gd for the other bathrooms.
static func side(h, lvl: int, r: Array, sd: int, ya: float, yb: float, mat: String, t: float) -> void:
	var vert := sd < 2   # wall runs along z
	var c: float = [r[0], r[2], r[1], r[3]][sd]
	var inward := 1.0 if sd == 0 or sd == 2 else -1.0
	var lo: float = r[1] if vert else r[0]
	var hi: float = r[3] if vert else r[2]
	var th := 0.0
	var base := L.base(lvl)
	var ops := []   # [from, to, bottom, top, kind] along the wall
	for w: Array in L.LEVELS[lvl].walls:
		var fixed_a: float = w[0] if vert else w[1]
		var fixed_b: float = w[2] if vert else w[3]
		var s0: float = w[1] if vert else w[0]
		var s1: float = w[3] if vert else w[2]
		if absf(fixed_a - c) > 0.001 or absf(fixed_b - c) > 0.001 or maxf(s0, s1) <= lo or minf(s0, s1) >= hi:
			continue
		th = maxf(th, 0.25 if w[4] == "stucco" else 0.12)
		for o: Array in w[5]:
			var kind: String = o[2]
			var o0: float = s0 + float(o[0]) - float(o[1]) * 0.5
			var o1: float = o0 + float(o[1])
			if o1 <= lo or o0 >= hi:
				continue
			var bt: Array = L.OPEN[kind]
			ops.append([o0, o1, base + float(bt[0]), base + float(bt[1]), kind])
	if lvl == 2 and not vert and th == 0.0:   # gable end: plaster stands 10 cm inside the edge (house_builder._gable)
		th = 0.2
	ops.sort_custom(func(a, b): return a[0] < b[0])
	var face := c + inward * th * 0.5   # no wall on this edge (solid block): face = the rect edge
	var cur := lo - 0.05
	for o: Array in ops:
		_slab(h, vert, face, cur, o[0] + 0.01, ya, yb, mat, t)   # lap 1 cm into the opening
		_slab(h, vert, face, o[0], o[1], ya, minf(yb, o[2] + 0.01), mat, t)
		_slab(h, vert, face, o[0], o[1], maxf(ya, o[3] - 0.01), yb, mat, t)
		cur = o[1] - 0.01
	_slab(h, vert, face, cur, hi + 0.01, ya, yb, mat, t)

static func _slab(h, vert: bool, n: float, a0: float, a1: float, ya: float, yb: float, mat: String, t: float) -> void:
	if a1 <= a0 or yb - ya < 0.004:
		return
	var lo := Vector3(n - t, ya, a0) if vert else Vector3(a0, ya, n - t)
	var hi := Vector3(n + t, yb, a1) if vert else Vector3(a1, yb, n + t)
	var sz := hi - lo
	var bm := BoxMesh.new()   # 40 cm cells: close up the affine warp on 1 m cells smears the tiles
	bm.size = sz
	bm.subdivide_width = int(sz.x / 0.4)
	bm.subdivide_height = int(sz.y / 0.4)
	bm.subdivide_depth = int(sz.z / 0.4)
	h.add_mesh(Merge.of(bm), mat, Transform3D(Basis(), (lo + hi) * 0.5))
