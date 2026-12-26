# The plants round the house: neighbourhood.gd and interior/facade.gd say where a tree, a hedge or a bush of the beds stands,
# commit() adds the free bushes and the grass and puts everything into the scene: what is seen from close by grown together
# (hedges; trees and bushes north and south of the house), grass and far trees as a MultiMesh per kind and part of the garden.
# Only looks: hedges and garden trees collide where neighbourhood.gd says so. Bushes do not: keep them out of the guests' ways.
# The models are in scripts/props/plants.gd.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const Plants = preload("res://scripts/props/plants.gd")
const Shape = preload("res://scripts/garden/shape.gd")
const Pace = preload("res://scripts/pace.gd")
const RING := Vector2(5.0, -8.4)   # the fight's lawn (punchout.gd RING): hardly any grass
# free bushes at the foot of the hedges and the fence: x, z, width, height
const BUSHES := [[-2.6, -13.2, 1.05, 1.1], [4.6, -13.2, 1.0, 1.25], [5.5, -13.2, 0.8, 0.8], [11.4, -13.2, 1.1, 1.15],
	[-8.3, -7.4, 0.95, 1.1], [-8.4, 2.0, 0.95, 1.2], [-8.3, 14.2, 1.0, 1.15], [-8.2, 19.9, 1.0, 1.0],
	[18.4, -5.2, 0.95, 1.2], [18.6, 4.4, 0.6, 0.8], [18.3, 18.0, 1.0, 1.2],
	[2.0, 20.1, 1.0, 1.05], [9.4, 20.1, 1.05, 1.2], [10.3, 20.2, 0.8, 0.75], [16.6, 20.1, 1.0, 1.1]]
const TREES := ["tree", "tree_2"]
const SHRUBS := ["bush", "bush_tall"]
const TUFTS := ["grass_tuft", "grass_tuft_2", "grass_tuft_3"]

static var _shapes := {}                 # name -> Shape: hedges and what stands close by
static var _puts := {}                   # "mesh|part of the garden" -> [[Transform3D, Color]]
static var _trunks: Array[Vector2] = []
static var _stones: Array[Vector2] = []

static func begin(h) -> void:
	_shapes.clear()
	_puts.clear()
	_trunks.clear()
	_stones.clear()
	for m: Material in Plants.mats().values():
		h.light_up(m)

static func _put(mesh: String, part: String, x: float, z: float, yaw: float, s: Vector3, tint := Color.WHITE) -> void:
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(s), Vector3(x, -0.03, z))
	if part == "near":
		_shape(("bushes_" if mesh.begins_with("bush") else "trees_") + _half(z)).add(Plants.shape(mesh), xf, tint)
		return
	var key := mesh + "|" + part
	if not _puts.has(key):
		_puts[key] = []
	_puts[key].append([xf, tint])

static func _shape(name: String) -> Shape:
	if not _shapes.has(name):
		_shapes[name] = Shape.new()
	return _shapes[name]

# ---------- what stands where (r = radius of the crown) ----------

static func tree(x: float, z: float, r: float) -> void:   # the player's garden
	var i := _trunks.size()
	_trunks.append(Vector2(x, z))
	var s := r / 2.6
	_put(TREES[i % 2], "near", x, z, x * 1.7 + z, Vector3(s, s * lerpf(0.96, 1.06, Shape.h1(i, 1)), s))

static func street_tree(x: float, z: float, r: float) -> void:
	if z < 30.0 and absf(x - 5.0) < 25.0:   # the player's pavement: seen from close by
		_far_tree("street_tree", "near", x, z, r)
	else:
		_far_tree("street_far", _half(z), x, z, r)

static func far_tree(x: float, z: float, r: float) -> void:
	_far_tree("far" if int(absf(x * 7.3 + z * 3.1)) % 2 == 0 else "far_2", _half(z), x, z, r)

static func _half(z: float) -> String:
	return "n" if z < 15.0 else "s"

static func _far_tree(mesh: String, part: String, x: float, z: float, r: float) -> void:
	var s := r / 2.6
	_put(mesh, part, x, z, x * 1.7 + z, Vector3(s, s * (0.94 + 0.14 * Shape.h1(z, x)), s), Color(0.84, 0.92, 0.84).lerp(Color(1.08, 1.04, 0.9), Shape.h1(x, z)))

# A row of grown-together shrubs over the rectangle [x0, z0, x1, z1]; near = round the player's lot, else 1.8 m high and coarse.
static func hedge(r: Array, near: bool) -> void:
	var steps: Array = [0.0, 0.8, 1.0, 0.8] if near else [0.0, 1.0]   # how full a shrub is on its way
	var m := steps.size()
	var length := maxf(float(r[2]) - float(r[0]), float(r[3]) - float(r[1]))
	var seed_: float = r[0] * 3.1 + r[1]
	_shape("hedges" if near else "far_hedges").run("leaf", r, length / (roundi(length / (1.7 if near else 3.4)) * m), func(i: int) -> Array:
		var full: float = steps[i % m]
		var y := (1.88 if near else 1.48) + (0.36 + 0.16 * Shape.h1(i / m, seed_)) * full
		var w := (0.37 + 0.17 * full) * (1.0 if near else 0.95)
		return [Vector2(-w * 0.9, -0.05), Vector2(-w * 1.04, y * 0.42), Vector2(-w * 0.93, y * 0.8), Vector2(-w * 0.5, y), Vector2(w * 0.5, y * 0.99),
			Vector2(w * 0.95, y * 0.78), Vector2(w * 1.04, y * 0.4), Vector2(w * 0.9, -0.05)], Plants.DARK, Plants.LIGHT)

# The beds along the house: i = place in the row, k = 0 .. 1 how big, low = under a window (stays below the sill)
static func bed_bush(x: float, z: float, i: int, k: float, low: bool) -> void:
	var w := 0.7 + 0.14 * k
	var y := (0.55 if i % 2 == 1 else 0.68) + 0.1 * k if low else 0.9 + 0.3 * k
	_put("bush_low" if low and i % 2 == 0 else SHRUBS[i % 2], "near", x, z, x * 3.7 + z, Vector3(w, y, w), Color(0.92, 0.95, 0.92).lerp(Color(1.1, 1.06, 0.95), k))

static func stepping_stone(x: float, z: float) -> void:   # no grass there
	_stones.append(Vector2(x, z))

# ---------- the lawn ----------

# Metres to the next hedge, fence, shed, garage wall or trunk; negative = no lawn.
static func _lawn(x: float, z: float, ze: float) -> float:
	var p := Vector2(x, z)
	if x < L.X0 - 8.45 or x > L.W + 1.45 or z < ze + 0.55 or z > 20.55:
		return -1.0
	var d := minf(minf(x - L.X0 + 8.5, L.W + 1.5 - x), z - ze - 0.5)
	if x > 0.4 or x < -6.2:
		d = minf(d, 20.6 - z)
	for shed: Rect2 in [Rect2(-7.55, ze + 0.95, 2.6, 2.6), Rect2(16.45, ze + 0.95, 2.6, 2.6)]:
		if shed.has_point(p):
			return -1.0
		d = minf(d, p.distance_to(p.clamp(shed.position, shed.end)))
	if Rect2(L.X0 - 0.2, L.N - 0.75, L.W + 0.4, L.D - L.N + 1.55).has_point(p) or Rect2(-5.85, -4.55, 5.85, 25.6).has_point(p):   # house and beds, garage and drive
		return -1.0
	for s in _stones:
		if s.distance_to(p) < 0.42:
			return -1.0
	if x < -5.8 and z > -4.6 and z < 5.5:
		d = minf(d, -5.8 - x)
	for t in _trunks:
		d = minf(d, t.distance_to(p) * 1.5 - 0.1)
	return maxf(d, 0.0)

# Clumps of grass, thicker where nobody walks.
static func _grass(ze: float) -> void:
	for ix in 54:
		for iz in 68:
			var id := ix * 211 + iz
			var x := -8.4 + (ix + Shape.h1(id, 1)) * 0.5
			var z := -13.3 + (iz + Shape.h1(id, 2)) * 0.5
			var p := Shape.h1(id, 3)
			if p > 0.75:
				continue
			var d := _lawn(x, z, ze)
			var ring := Vector2(x, z).distance_to(RING) < 3.3
			var clump := sin(x * 0.9 + 1.3) * sin(z * 1.1 + x * 0.35) + 0.5 * sin(x * 2.3 - z * 1.9)   # -1.5 .. 1.5
			if d < 0.0 or p > (0.2 if ring else (0.75 if clump > 0.3 or d < 0.5 else 0.22)):
				continue
			var w := lerpf(0.85, 1.3, Shape.h1(id, 6))
			_put(TUFTS[id % 3], "n" if z < -2.0 else ("s" if z > 15.0 and x > -1.0 else ("w" if x < 0.0 else "e")), x, z, Shape.h1(id, 4) * TAU,
				Vector3(w, w * (0.55 if ring else 0.95), w), Color(0.85, 0.92, 0.85).lerp(Color(1.12, 1.06, 0.92), Shape.h1(id, 5)))

# ---------- into the scene ----------

static func commit(h, ze: float) -> void:   # ze: the back hedge
	for i in BUSHES.size():
		var b: Array = BUSHES[i]
		_put(SHRUBS[i % 2], "near", b[0], b[1], i * 1.9, Vector3(b[2], b[3], b[2]))
	_grass(ze)
	if Pace.due(): await Pace.rest(h)
	for name: String in _shapes:
		if Pace.due(): await Pace.rest(h)
		var mi := MeshInstance3D.new()
		mi.mesh = (_shapes[name] as Shape).mesh(Plants.mats())
		_add(h, mi, name, name != "far_hedges")
	for key: String in _puts:
		if Pace.due(): await Pace.rest(h)
		var list: Array = _puts[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Plants.mesh(key.get_slice("|", 0))
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		_add(h, mi, key.replace("|", "_"), false)
	_shapes.clear()
	_puts.clear()

static func _add(h, mi: GeometryInstance3D, name: String, shadow: bool) -> void:
	mi.name = "Garden_" + name
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(mi)
