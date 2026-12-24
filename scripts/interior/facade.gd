# Outside of the house and its plot: chimney, aerial and dish, gutters and downpipes, roller shutters, front door
# lantern + house number, fence posts, planted beds, stepping stones, garden lanterns, kerbs and road markings.
# Visual only (h.solid is false while this runs), tight against walls or underfoot, so nothing blocks the way.
# Called once from house_builder._build_outdoors(): build(h).
extends RefCounted

const Merge = preload("res://scripts/merge.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Bake = preload("res://scripts/interior/bake.gd")
const Trim = preload("res://scripts/interior/trim.gd")

const ZINC := Color(3.0, 3.1, 3.2)   # x "metal" (dark): weathered zinc

static func build(h) -> void:
	h.mats["lantern"] = h.unshaded(Color(1.0, 0.8, 0.45))
	_roof_bits(h)
	_gutters(h)
	_shutters(h)
	_entrance(h)
	_fence(h)
	_beds(h)
	_street(h)

static func _roof_bits(h) -> void:
	var ridge: Array = L.ROOF[2]
	var x: float = ridge[0] - 1.1
	var z := 4.2
	var yr: float = h._roof_y(x)
	var top: float = ridge[1] + 1.0
	for i in 2:   # stands in the roof along its slope (nothing pokes into the attic)
		var ya: float = maxf(h._roof_y(x - 0.42), h._roof_y(x + 0.42)) + 0.05 if i == 1 else 0.0
		h._slab(x - 0.42, x + 0.42, ya if i == 1 else h._roof_y(x - 0.42) - 0.06, ya if i == 1 else h._roof_y(x + 0.42) - 0.06,
			top if i == 1 else yr + 0.5, top if i == 1 else yr + 0.5, z - 0.55, z + 0.55, false, "brick")
	h._box(Vector3(x - 0.52, ridge[1] + 0.93, z - 0.65), Vector3(x + 0.52, ridge[1] + 1.05, z + 0.65), h.tint("concrete", Color(0.7, 0.7, 0.7)), false)
	for dz: float in [-0.25, 0.25]:   # pots
		h._box(Vector3(x - 0.12, ridge[1] + 1.0, z + dz - 0.12), Vector3(x + 0.12, ridge[1] + 1.35, z + dz + 0.12), h.tint("tiles", Color(0.8, 0.7, 0.7)), false)
	# TV aerial on the chimney, satellite dish on the south gable end (photo Aerial_backyard_view)
	var m: String = h.tint("metal", ZINC)
	var ax := x + 0.36
	h._box(Vector3(ax - 0.025, ridge[1], z - 0.6), Vector3(ax + 0.025, ridge[1] + 3.0, z - 0.55), m, false)
	for i in 5:
		var w := 0.75 - i * 0.1
		var y: float = ridge[1] + 2.95 - 0.0
		var zz := z - 1.2 + i * 0.3
		h._box(Vector3(ax - w, y - 0.02, zz - 0.02), Vector3(ax + w, y + 0.02, zz + 0.02), m, false)
	h._box(Vector3(ax - 0.02, ridge[1] + 2.93, z - 1.3), Vector3(ax + 0.02, ridge[1] + 2.97, z + 0.15), m, false)
	var dish := CylinderMesh.new()
	dish.top_radius = 0.42
	dish.bottom_radius = 0.12
	dish.height = 0.14
	dish.radial_segments = 10
	dish.rings = 1
	var dx := L.W - 4.6
	var dz: float = L.D + 0.95
	h.add_mesh(dish.get_mesh_arrays(), h.tint("trim", Color(0.95, 0.95, 0.95)), Transform3D(Basis(Vector3.RIGHT, deg_to_rad(68)), Vector3(dx, 7.0, dz)), false)
	h._box(Vector3(dx - 0.03, 6.8, L.D + 0.4), Vector3(dx + 0.03, 6.86, dz), m, false)
	h._box(Vector3(dx - 0.02, 6.82, dz - 0.02), Vector3(dx + 0.02, 6.86, dz + 0.4), m, false)

static func _gutters(h) -> void:
	var m: String = h.tint("metal", ZINC)
	var p: Array = L.ROOF
	var zf := 0.125 + 0.4
	for side: float in [-1.0, 1.0]:
		var e: Array = p[0] if side < 0.0 else p[p.size() - 1]
		var x: float = e[0]
		var y: float = e[1]
		h._box(Vector3(minf(x - side * 0.04, x + side * 0.12), y - 0.17, L.N - zf), Vector3(maxf(x - side * 0.04, x + side * 0.12), y - 0.03, L.D + zf), m, false)
		# downpipes: a swan neck from the gutter back to the wall, then down
		var wx: float = L.X0 - 0.125 if side < 0.0 else L.W + 0.125
		var stops := [[L.D - 0.35, 0.0]]
		if side > 0.0:
			stops.append([float(L.BALCONY[3]) + 0.35, 0.0])
		else:
			stops.append([6.35, 0.0])
		for s: Array in stops:
			var z: float = s[0]
			var a := Vector3(x + side * 0.04, y - 0.12, z)
			var b := Vector3(wx + side * 0.05, y - 0.62, z)
			var bm := BoxMesh.new()
			bm.size = Vector3(0.09, a.distance_to(b) + 0.08, 0.09)
			var up := (a - b).normalized()
			h.add_mesh(Merge.of(bm), m, Transform3D(Basis(up.cross(Vector3.BACK), up, Vector3.BACK), (a + b) * 0.5), false)
			h._box(Vector3(b.x - 0.05, s[1] - 0.05, z - 0.05), Vector3(b.x + 0.05, b.y + 0.05, z + 0.05), m, false)
			for yb: float in [1.2, 3.2, 4.9]:   # brackets
				h._box(Vector3(b.x - 0.07, yb, z - 0.065), Vector3(b.x + 0.065, yb + 0.05, z + 0.065), "metal", false)

# Roller-shutter boxes over the wide windows; the locked rooms have theirs part-way down.
static func _shutters(h) -> void:
	var n := 0
	for lvl in mini(2, L.LEVELS.size()):
		for w: Array in L.LEVELS[lvl].walls:
			if w[4] != "stucco":
				continue
			for o: Array in w[5]:
				if o[2] != "window":
					continue
				n += 1
				var ins := Trim.inside_of(lvl, w, o)
				var s: float = -float(ins[0])   # outwards
				var r: Array = L.OPEN[o[2]]
				var y := L.base(lvl)
				var t0: float = o[0] - o[1] * 0.5
				var t1: float = o[0] + o[1] * 0.5
				Trim.wbox(h, w, t0 - 0.1, t1 + 0.1, s * 0.1, s * 0.21, y + r[1] - 0.04, y + r[1] + 0.2, h.tint("roller", Color(0.62, 0.52, 0.45)))
				for t: float in [t0 - 0.06, t1 + 0.01]:   # guide rails
					Trim.wbox(h, w, t, t + 0.05, s * 0.1, s * 0.15, y + r[0] - 0.03, y + r[1], h.tint("door", Color(0.62, 0.55, 0.55)))
				if Rooms.is_locked(ins[1]):
					var drop: float = [0.45, 0.8, 0.28, 0.62, 0.4][n % 5]
					Trim.wbox(h, w, t0 - 0.02, t1 + 0.02, s * 0.105, s * 0.13, y + r[1] - (r[1] - r[0]) * drop, y + r[1], "roller")

static func _lantern(h, at: Vector3, size: float) -> void:
	h._box(at + Vector3(-0.5, -0.6, -0.5) * size, at + Vector3(0.5, 0.6, 0.5) * size, "lantern", false)
	h._box(at + Vector3(-0.65, 0.55, -0.65) * size, at + Vector3(0.65, 0.8, 0.65) * size, "metal", false)
	h._box(at + Vector3(-0.6, -0.75, -0.6) * size, at + Vector3(0.6, -0.55, 0.6) * size, "metal", false)
	h.halo(at, size * 9.0, Color(0.7, 0.42, 0.18))

static func _entrance(h) -> void:
	var x: float = L.X0 - 0.125
	# wall lantern and enamel number between the door and the south corner
	_lantern(h, Vector3(x - 0.16, 1.95, 11.95), 0.16)
	h._box(Vector3(x - 0.17, 2.05, 11.93), Vector3(x + 0.02, 2.09, 11.97), "metal", false)
	var q := BoxMesh.new()
	q.size = Vector3(0.26, 0.26, 0.02)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = h.decal_mat("number", Vector2(0.26, 0.26))
	mi.position = Vector3(x - 0.012, 1.62, 11.95)
	mi.rotation.y = -PI * 0.5
	h.add_child(mi)
	# doormat, step edge, letter box
	h._box(Vector3(x - 0.75, -0.01, 10.35), Vector3(x - 0.12, 0.02, 11.4), h.tint("rug", Color(4.2, 3.0, 1.9)), false)
	h._box(Vector3(x - 0.14, 1.05, 9.55), Vector3(x + 0.02, 1.4, 9.9), h.tint("metal", Color(1.6, 3.4, 2.4)), false)
	h._box(Vector3(x - 0.155, 1.31, 9.59), Vector3(x - 0.13, 1.34, 9.86), "dark", false)

static func _fence(h) -> void:
	# photo outside_view: dark sheet panels on a low concrete base, posts every 3 m; gap for the driveway
	for r: Array in [[-24.0, -6.1], [0.3, 36.0]]:
		h._box(Vector3(r[0], -0.05, 20.64), Vector3(r[1], 0.22, 20.85), "concrete", false)
		h._box(Vector3(r[0], 1.36, 20.66), Vector3(r[1], 1.44, 20.83), "metal", false)
		var n := ceili((r[1] - r[0]) / 3.0)
		for i in n + 1:
			var x: float = lerpf(r[0], r[1], float(i) / n)
			h._box(Vector3(x - 0.06, -0.05, 20.65), Vector3(x + 0.06, 1.52, 20.84), "metal", false)

# A shrub: squashed low-poly ball.
static func _shrub(h, x: float, z: float, r: float, hgt: float, mat: String) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = hgt * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	h.add_mesh(sm.get_mesh_arrays(), mat, Transform3D(Basis(Vector3.UP, x * 3.7 + z), Vector3(x, hgt * 0.45, z)), false)

static func _beds(h) -> void:
	var soil: String = h.tint("bark", Color(0.6, 0.5, 0.45))
	var bush: String = h.tint("leaves", Color(0.8, 1.0, 0.75))
	var bush2: String = h.tint("leaves", Color(1.15, 1.1, 0.7))
	var edge: String = h.tint("concrete", Color(0.8, 0.78, 0.72))
	# [x0, x1, z wall, direction away from the wall]
	var runs := [[0.4, 12.0, L.D + 0.15, 1.0], [0.4, 13.6, L.N - 0.15, -1.0]]
	for r: Array in runs:
		var z0: float = r[2]
		var z1: float = z0 + r[3] * 0.62
		h._box(Vector3(r[0], -0.05, minf(z0, z1)), Vector3(r[1], 0.035, maxf(z0, z1)), soil, false)
		h._box(Vector3(r[0] - 0.08, -0.05, minf(z1, z1 + r[3] * 0.09)), Vector3(r[1] + 0.08, 0.075, maxf(z1, z1 + r[3] * 0.09)), edge, false)
		var n := int((r[1] - r[0]) / 0.72)
		for i in n:
			var x: float = r[0] + (i + 0.5) * (r[1] - r[0]) / n
			var k := fposmod(sin(i * 12.9 + z0) * 437.5, 1.0)
			_shrub(h, x, z0 + r[3] * 0.32, 0.26 + 0.1 * k, 0.24 + 0.24 * k, "flowers" if i % 3 == 1 else (bush if i % 2 == 0 else bush2))
	# stepping stones from the driveway round the north side to the garden, and across the front lawn
	for i in 9:
		var k := fposmod(sin(i * 7.7) * 91.3, 1.0)
		_stone(h, 1.2 + i * 1.35, L.D + 1.35 + 0.25 * k, 0.3 + 0.07 * k)
	for i in 10:
		var k := fposmod(sin(i * 5.1) * 57.3, 1.0)
		_stone(h, 13.2 - i * 1.2, L.N - 1.5 - 0.3 * k, 0.3 + 0.07 * k)

static func _stone(h, x: float, z: float, r: float) -> void:
	h._box(Vector3(x - r, -0.05, z - r * 0.8), Vector3(x + r, 0.004, z + r * 0.8), h.tint("concrete", Color(0.95, 0.92, 0.85)), false)

static func _street(h) -> void:
	var kerb: String = h.tint("concrete", Color(1.25, 1.25, 1.22))
	var white: String = h.tint("trim", Color(0.85, 0.85, 0.82))
	for r: Array in [[-45.0, -6.0], [0.2, 50.0]]:   # dropped kerb at the driveway
		h._box(Vector3(r[0], -0.3, 23.88), Vector3(r[1], 0.03, 24.06), kerb, false)
	h._box(Vector3(-45, -0.3, 35.94), Vector3(47, 0.03, 36.12), kerb, false)
	var x := -44.0
	while x < 58.0:
		h._box(Vector3(x, -0.2, 29.93), Vector3(x + 2.0, -0.07, 30.07), white, false)
		x += 5.0
	h._box(Vector3(9.6, -0.2, 26.6), Vector3(10.3, -0.068, 27.3), h.tint("metal", Color(1.3, 1.3, 1.3)), false)   # manhole cover
