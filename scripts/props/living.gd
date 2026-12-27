# Catalogue category "living": the attic living room before the party (acts 1 and 3) (see catalog.gd for the module contract).
# Three sets (1, 2, 3) that go together: sofa_a + sofa_b (an L), living_table, living_chair, tv_board.
# The L: sofa_b stands at the +x end of sofa_a, offset (1.575, 0, 0.25) in sofa_a's frame, same yaw.
# Set 1 is the one in use: its sofa_b is longer (0.95 x 0.85 x 2.1), offset (1.575, 0, 0.575), back along +x.
# Furniture keeps its built size (the requested size is not stretched to).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Storage = preload("res://scripts/props/storage.gd")

const ITEMS := {
	"sofa_a1": {"name": "Corner sofa, long part", "size": Vector3(2.2, 0.85, 0.95), "colorable": true, "color": Color(0.42, 0.27, 0.16), "solid": true},
	"sofa_b1": {"name": "Corner sofa, short part", "size": Vector3(0.95, 0.85, 2.1), "colorable": true, "color": Color(0.42, 0.27, 0.16), "solid": true},
	"living_table1": {"name": "Oak dining table", "size": Vector3(1.8, 0.75, 0.85), "colorable": true, "color": Color(0.95, 0.72, 0.48), "solid": true},
	"living_chair1": {"name": "Oak chair", "size": Vector3(0.45, 0.9, 0.48), "colorable": true, "color": Color(0.95, 0.72, 0.48), "solid": true},
	"tv_board1": {"name": "Flat TV on a wooden sideboard", "size": Vector3(1.5, 1.2, 0.45), "colorable": true, "color": Color(0.75, 0.5, 0.3), "solid": true},
	"sofa_a2": {"name": "Leather sofa, long part", "size": Vector3(2.2, 0.85, 0.95), "colorable": true, "color": Color(0.13, 0.12, 0.12), "solid": true},
	"sofa_b2": {"name": "Leather sofa, short part", "size": Vector3(0.95, 0.85, 1.45), "colorable": true, "color": Color(0.13, 0.12, 0.12), "solid": true},
	"living_table2": {"name": "White trestle table", "size": Vector3(1.8, 0.75, 0.85), "colorable": true, "color": Color(0.93, 0.93, 0.9), "solid": true},
	"living_chair2": {"name": "White shell chair", "size": Vector3(0.45, 0.9, 0.48), "colorable": true, "color": Color(0.93, 0.93, 0.9), "solid": true},
	"tv_board2": {"name": "Flat TV on a lowboard", "size": Vector3(1.5, 1.2, 0.45), "colorable": true, "color": Color(0.95, 0.95, 0.93), "solid": true},
	"sofa_a3": {"name": "Second-hand sofa, long part", "size": Vector3(2.2, 0.85, 0.95), "colorable": true, "color": Color(0.62, 0.24, 0.17), "solid": true},
	"sofa_b3": {"name": "Second-hand sofa, short part", "size": Vector3(0.95, 0.85, 1.45), "colorable": true, "color": Color(0.62, 0.24, 0.17), "solid": true},
	"living_table3": {"name": "Door on beer crates", "size": Vector3(1.8, 0.75, 0.85), "colorable": true, "color": Color(0.35, 0.55, 0.6), "solid": true},
	"living_chair3": {"name": "Painted kitchen chair", "size": Vector3(0.45, 0.9, 0.48), "colorable": true, "color": Color(0.3, 0.55, 0.52), "solid": true},
	"tv_board3": {"name": "Flat TV on beer crates", "size": Vector3(1.5, 1.2, 0.45), "colorable": true, "color": Color(0.85, 0.68, 0.45), "solid": true},
}

const CHROME := Color(4.5, 4.7, 5.0)   # on "metal"
const BLACK := Color(0.7, 0.7, 0.75)   # on "dark"
const WOOD := Color(0.8, 0.62, 0.45)   # on "oak"

static func build(type: String, p: Prop) -> void:
	var v := int(type.right(1))
	if type.begins_with("sofa_"):
		if type.begins_with("sofa_a"):
			_sofa_a(p, v)
		elif v == 1:
			_sofa_b1(p)
		else:
			_sofa_b(p, v)
	elif type.begins_with("living_table"):
		_table(p, v)
	elif type.begins_with("living_chair"):
		_chair(p, v)
	else:
		_tv(p, v)

# ---- shapes ----

# Box with rounded plan corners (radius r) and bevelled top and bottom edges; `dip` sinks the middle of the top (< 0: bulge).
static func _soft(p: Prop, a: Vector3, b: Vector3, kind: String, tint: Color, r := 0.05, dip := 0.0) -> MeshInstance3D:
	var c := (a + b) * 0.5
	var hx := (b.x - a.x) * 0.5
	var hz := (b.z - a.z) * 0.5
	r = minf(r, minf(hx, hz) - 0.001)
	var e := minf(r * 0.6, (b.y - a.y) * 0.3)
	var rings: Array = []
	for level: Array in [[a.y, e], [a.y + e, 0.0], [b.y - e, 0.0], [b.y, e]]:
		var ring := PackedVector3Array()
		var inset: float = level[1]
		for q in 4:
			var sx := 1.0 if q == 0 or q == 3 else -1.0
			var sz := 1.0 if q < 2 else -1.0
			for i in 3:
				var an := (q + i * 0.5) * PI * 0.5
				ring.append(Vector3(c.x + sx * (hx - r) + cos(an) * maxf(r - inset, 0.005), level[0], c.z + sz * (hz - r) + sin(an) * maxf(r - inset, 0.005)))
		rings.append(ring)
	var out := PackedVector3Array()
	var n := 12
	for i in n:
		var j := (i + 1) % n
		for k in 3:
			var lo: PackedVector3Array = rings[k]
			var hi: PackedVector3Array = rings[k + 1]
			_tri(out, lo[i], lo[j], hi[j], c)
			_tri(out, lo[i], hi[j], hi[i], c)
		_tri(out, rings[3][i], rings[3][j], Vector3(c.x, b.y - dip, c.z), c)
		_tri(out, rings[0][i], rings[0][j], Vector3(c.x, a.y, c.z), c)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for vert in out:
		st.add_vertex(vert)
	st.generate_normals()
	var mi := p.mesh(st.commit(), kind, tint)
	if kind == "curtain":
		mi.material_override = _cord(tint)
	return mi

# Corduroy: the curtain's folds drawn four times as fine.
static var _cords := {}
static func _cord(tint: Color) -> Material:
	if not _cords.has(tint):
		var m := ShaderMaterial.new()
		m.shader = Prop.SHADER
		m.set_shader_parameter("tex", Prop.T.make("curtain"))
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("exact_depth", false)
		m.set_shader_parameter("density", 4.5)
		_cords[tint] = m
	return _cords[tint]

# Adds a triangle facing away from `centre` (front faces are clockwise).
static func _tri(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, centre: Vector3) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - centre) > 0.0:
		out.append_array(PackedVector3Array([a, c, b]))
	else:
		out.append_array(PackedVector3Array([a, b, c]))

# Cylinder / cone from a to b.
static func _rod(p: Prop, a: Vector3, b: Vector3, r0: float, r1: float, kind: String, tint: Color, sides := 6) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 1
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var mi := p.mesh(cm, kind, tint, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))
	if kind == "curtain":
		mi.material_override = _cord(tint)

static func _bx(p: Prop, a: Vector3, b: Vector3, kind: String, tint: Color) -> void:
	p.box(a, b, kind, tint, false)

# ---- sofas ----

# Fabric tint for colour c in style v (1 corduroy, 2 leather, 3 woven second-hand).
static func _fab(v: int, c: Color) -> Array:
	match v:
		1: return ["curtain", c * 1.25]
		2: return ["plaster", c * Color(0.33, 0.36, 0.42)]
	return ["carpet", c * 1.9]

static func _cushion(p: Prop, v: int, c: Color, a: Vector3, b: Vector3, dip := 0.0) -> void:
	var f := _fab(v, c)
	_soft(p, a, b, f[0], f[1], [0.0, 0.08, 0.035, 0.11][v], dip)

static func _feet(p: Prop, v: int, x0: float, x1: float, z0: float, z1: float) -> void:
	for x: float in [x0 + 0.08, x1 - 0.08]:
		for z: float in [z0 + 0.08, z1 - 0.08]:
			match v:
				1: _bx(p, Vector3(x - 0.05, 0, z - 0.05), Vector3(x + 0.05, 0.09, z + 0.05), "oak", WOOD * 0.6)
				2: _rod(p, Vector3(x, 0, z), Vector3(x, 0.09, z), 0.022, 0.022, "metal", CHROME)
				3: _rod(p, Vector3(x + signf(x - (x0 + x1) / 2) * 0.03, 0, z), Vector3(x, 0.09, z), 0.018, 0.035, "oak", WOOD * 0.8)

# Arm between x0..x1 and z0..z1; `along_x`: the arm runs along x (short part's end).
static func _arm(p: Prop, v: int, c: Color, x0: float, x1: float, z0: float, z1: float) -> void:
	var f := _fab(v, c)
	var along_x := x1 - x0 > z1 - z0
	var mid := Vector3((x0 + x1) / 2, 0, (z0 + z1) / 2)
	var run := Vector3((x1 - x0) / 2, 0, 0) if along_x else Vector3(0, 0, (z1 - z0) / 2)
	match v:
		1:   # fat bolster roll
			_soft(p, Vector3(x0 + 0.02, 0.08, z0), Vector3(x1 - 0.02, 0.56, z1), f[0], f[1], 0.04)
			var up := Vector3(0, 0.54, 0)
			_rod(p, mid - run * 0.99 + up, mid + run * 1.03 + up, 0.115, 0.115, f[0], f[1], 8)
			_rod(p, mid + run * 1.03 + up, mid + run * 1.07 + up, 0.07, 0.05, f[0], f[1] * 0.65, 8)
		2:   # thin squared slab, rubbed to brown-grey on top
			_soft(p, Vector3(x0, 0.08, z0), Vector3(x1, 0.6, z1), f[0], f[1], 0.035)
			var worn := Vector3(0.05, 0, 0.14)
			_soft(p, mid + run * 0.4 - worn + Vector3(0, 0.585, 0), mid + run * 0.4 + worn + Vector3(0, 0.604, 0), "plaster", Color(0.26, 0.17, 0.11), 0.04)
		3:   # upholstered arm with a wooden board to put the mug on
			_soft(p, Vector3(x0 + 0.02, 0.08, z0), Vector3(x1 - 0.02, 0.57, z1), f[0], f[1], 0.07)
			_soft(p, Vector3(x0, 0.565, z0 - 0.01), Vector3(x1, 0.61, z1 + 0.015), "oak", WOOD * 1.15, 0.04)
	p.add_collider(Vector3(mid.x, 0.31, mid.z), Vector3(x1 - x0, 0.62, z1 - z0))

static func _sofa_a(p: Prop, v: int) -> void:
	var c := p.color
	var f := _fab(v, c)
	_feet(p, v, -1.1, 1.14, -0.475, 0.475)
	_soft(p, Vector3(-1.08, 0.08, -0.47), Vector3(1.1, 0.29, 0.455), f[0], f[1] * 0.75, 0.03)
	_soft(p, Vector3(-1.08, 0.08, -0.475), Vector3(1.1, 0.68, -0.34), f[0], f[1] * 0.85, 0.04)
	_arm(p, v, c, -1.1, -0.88, -0.475, 0.475)
	var alt := [c, c]
	var back := [c, c]
	if v == 3:
		alt = [c, Color(0.72, 0.52, 0.12)]
		back = [Color(0.16, 0.42, 0.4), c]
	for i in 2:
		var x := -0.89 + i * 0.995
		var sag := 0.05 if v == 1 and i == 0 else 0.015
		_cushion(p, v, alt[i], Vector3(x, 0.27, -0.27), Vector3(x + 0.995, 0.46 - (0.025 if v == 1 and i == 0 else 0.0), 0.475), sag)
		_cushion(p, v, back[i], Vector3(x + 0.01, 0.43, -0.42), Vector3(x + 0.985, 0.85 - (0.04 if v == 1 and i == 1 else 0.0), -0.17), 0.02 if v != 2 else 0.0)
		if v == 2:   # buttons and a scuffed front edge
			for bx: float in [0.25, 0.5, 0.75]:
				_bx(p, Vector3(x + bx - 0.015, 0.63, -0.175), Vector3(x + bx + 0.015, 0.66, -0.158), "metal", CHROME * 0.6)
			_soft(p, Vector3(x + 0.2 + i * 0.25, 0.405, 0.455), Vector3(x + 0.55 + i * 0.25, 0.44, 0.482), "plaster", Color(0.22, 0.15, 0.1), 0.01)
	if v == 1:   # the one orange cushion
		_soft(p, Vector3(-0.87, 0.43, -0.2), Vector3(-0.48, 0.75, -0.04), "carpet", Color(1.7, 0.8, 0.2), 0.07)
	if v == 3:
		_blanket(p)
	p.add_collider(Vector3(0.11, 0.22, 0.0), Vector3(1.98, 0.44, 0.95))
	p.add_collider(Vector3(0.11, 0.64, -0.325), Vector3(1.98, 0.42, 0.3))

# Crocheted squares thrown over the back of the long part.
static func _blanket(p: Prop) -> void:
	var cols := [Color(0.95, 0.78, 0.2), Color(0.2, 0.5, 0.75), Color(0.9, 0.88, 0.78), Color(0.35, 0.6, 0.25), Color(0.85, 0.35, 0.55)]
	for i in 4:
		var x := 0.08 + i * 0.2
		var k := func(j: int) -> Color: return (cols[(i * 2 + j * 3) % 5] as Color) * 1.7
		_bx(p, Vector3(x, 0.845, -0.49), Vector3(x + 0.2, 0.875, -0.15), "carpet", k.call(0))
		_bx(p, Vector3(x, 0.655, -0.165), Vector3(x + 0.2, 0.855, -0.135), "carpet", k.call(1))
		_bx(p, Vector3(x, 0.455 + (i % 2) * 0.03, -0.163), Vector3(x + 0.2, 0.655, -0.133), "carpet", k.call(2))
		_bx(p, Vector3(x, 0.56 + (i % 3) * 0.04, -0.505), Vector3(x + 0.2, 0.855, -0.478), "carpet", k.call(3))

static func _sofa_b(p: Prop, v: int) -> void:
	var c := p.color
	var f := _fab(v, c)
	_feet(p, v, -0.52, 0.475, -0.475, 0.725)
	_feet(p, v, -0.475, 0.475, -0.725, -0.4)
	_soft(p, Vector3(-0.475, 0.08, -0.72), Vector3(0.455, 0.29, 0.71), f[0], f[1] * 0.75, 0.03)
	_soft(p, Vector3(0.34, 0.08, -0.725), Vector3(0.475, 0.68, 0.72), f[0], f[1] * 0.85, 0.04)
	_soft(p, Vector3(-0.475, 0.08, -0.72), Vector3(0.45, 0.67, -0.585), f[0], f[1] * 0.85, 0.04)
	_arm(p, v, c, -0.475, 0.475, 0.505, 0.725)
	var two := Color(0.16, 0.42, 0.4) if v == 3 else c
	var gold := Color(0.72, 0.52, 0.12) if v == 3 else c
	# seat: the corner square and the part that sticks out
	_cushion(p, v, two, Vector3(-0.475, 0.27, -0.52), Vector3(0.24, 0.46, 0.215), 0.015)
	_cushion(p, v, c, Vector3(-0.475, 0.27, 0.205), Vector3(0.24, 0.455, 0.515), 0.015 if v != 1 else 0.035)
	# backs: along the corner end, then down the outer side
	_cushion(p, v, c, Vector3(-0.47, 0.43, -0.67), Vector3(0.24, 0.84, -0.42), 0.015)
	_cushion(p, v, gold, Vector3(0.17, 0.43, -0.67), Vector3(0.42, 0.85, 0.06), 0.0)
	_cushion(p, v, two, Vector3(0.17, 0.43, 0.05), Vector3(0.42, 0.83, 0.53), 0.0)
	if v == 3:
		_soft(p, Vector3(-0.05, 0.44, 0.34), Vector3(0.2, 0.72, 0.5), "carpet", Color(1.7, 0.7, 1.0), 0.07)
	p.add_collider(Vector3(0, 0.22, 0), Vector3(0.95, 0.44, 1.45))
	p.add_collider(Vector3(0.32, 0.64, 0), Vector3(0.3, 0.42, 1.45))
	p.add_collider(Vector3(-0.1, 0.64, -0.575), Vector3(0.75, 0.42, 0.3))

# Set 1's long short part. In sofa_a's frame it spans x 1.1..2.05, z -0.475..1.625: its -z end carries on sofa_a's
# back (same planes and heights), its own back runs along +x, the arm closes the +z end.
static func _sofa_b1(p: Prop) -> void:
	var c := p.color
	var f := _fab(1, c)
	_feet(p, 1, -0.475, 0.475, -1.05, 1.05)
	_soft(p, Vector3(-0.475, 0.08, -1.045), Vector3(0.455, 0.29, 1.035), f[0], f[1] * 0.75, 0.03)
	_soft(p, Vector3(0.34, 0.08, -1.05), Vector3(0.475, 0.68, 1.045), f[0], f[1] * 0.85, 0.04)
	_soft(p, Vector3(-0.475, 0.08, -1.049), Vector3(0.37, 0.678, -0.915), f[0], f[1] * 0.85, 0.04)
	_arm(p, 1, c, -0.475, 0.475, 0.83, 1.05)
	# seat: the corner square (level with sofa_a's cushions) and the long part that sticks out
	_cushion(p, 1, c, Vector3(-0.475, 0.27, -0.845), Vector3(0.24, 0.46, -0.1), 0.015)
	_cushion(p, 1, c, Vector3(-0.475, 0.27, -0.11), Vector3(0.24, 0.455, 0.835), 0.03)
	# backs: the corner one carries on sofa_a's row, two along the outer side
	_cushion(p, 1, c, Vector3(-0.485, 0.43, -0.995), Vector3(0.24, 0.845, -0.745), 0.015)
	_cushion(p, 1, c, Vector3(0.17, 0.43, -0.985), Vector3(0.42, 0.85, -0.07), 0.0)
	_cushion(p, 1, c, Vector3(0.17, 0.43, -0.08), Vector3(0.42, 0.83, 0.84), 0.015)
	p.add_collider(Vector3(0, 0.22, 0), Vector3(0.95, 0.44, 2.1))
	p.add_collider(Vector3(0.32, 0.64, 0), Vector3(0.3, 0.42, 2.1))
	p.add_collider(Vector3(-0.1, 0.64, -0.9), Vector3(0.75, 0.42, 0.3))

# ---- tables ----

static func _table(p: Prop, v: int) -> void:
	var c := p.color
	match v:
		1:   # oak with round corners and splayed tapered legs
			_soft(p, Vector3(-0.9, 0.695, -0.425), Vector3(0.9, 0.75, 0.425), "oak", c * 1.1, 0.24)
			_soft(p, Vector3(-0.72, 0.62, -0.29), Vector3(0.72, 0.7, 0.29), "oak", c * 0.75, 0.05)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_rod(p, Vector3(sx * 0.75, 0, sz * 0.34), Vector3(sx * 0.66, 0.66, sz * 0.26), 0.025, 0.045, "oak", c * 0.9, 8)
		2:   # white board on two black trestles
			_bx(p, Vector3(-0.9, 0.712, -0.425), Vector3(0.9, 0.75, 0.425), "trim", c * 1.05)
			for x: float in [-0.6, 0.6]:
				_bx(p, Vector3(x - 0.035, 0.655, -0.36), Vector3(x + 0.035, 0.715, 0.36), "dark", BLACK)
				for sz: float in [-1.0, 1.0]:
					for sx: float in [-1.0, 1.0]:
						_rod(p, Vector3(x + sx * 0.14, 0, sz * 0.36), Vector3(x, 0.68, sz * 0.3), 0.022, 0.022, "dark", BLACK, 4)
				_bx(p, Vector3(x - 0.02, 0.25, -0.33), Vector3(x + 0.02, 0.29, 0.33), "dark", BLACK)
			_bx(p, Vector3(-0.6, 0.255, -0.015), Vector3(0.6, 0.285, 0.015), "dark", BLACK)
		3:   # an old panelled door on stacked beer crates
			var b := Storage.Batch.new()
			for x: float in [-0.6, 0.6]:
				for i in 2:
					var yaw := (0.06 if i == 1 else -0.03) * signf(x)
					Storage.crate(b, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1, 1.25, 1)), Vector3(x, i * 0.35, 0)), Color(0.9, 0.7, 0.35) if i == 0 else Color(1.0, 0.55, 0.3))
			b.commit(p)
			_bx(p, Vector3(-0.9, 0.7, -0.425), Vector3(0.9, 0.745, 0.425), "trim", c)
			for x: float in [-0.78, 0.08]:   # raised panel frames
				for z: float in [-0.29, 0.26]:
					_bx(p, Vector3(x, 0.74, z), Vector3(x + 0.7, 0.752, z + 0.03), "trim", c * 1.3)
				for dx: float in [0.0, 0.67]:
					_bx(p, Vector3(x + dx, 0.74, -0.26), Vector3(x + dx + 0.03, 0.753, 0.26), "trim", c * 1.3)
			p.cyl(Vector3(0.01, 0.744, 0.33), 0.028, 0.028, 0.012, "ceramic", Color(1.0, 1.0, 0.8), 8, false)   # where the handle was
			for x: float in [-0.66, -0.5]:
				_bx(p, Vector3(x, 0.744, -0.385), Vector3(x + 0.06, 0.748, -0.345), "dark", BLACK)
	p.add_collider(Vector3(0, 0.72, 0), Vector3(1.8, 0.06, 0.85))
	p.add_collider(Vector3(0, 0.345, 0), Vector3(1.5, 0.69, 0.55))

# ---- chairs ----

static func _chair(p: Prop, v: int) -> void:
	var c := p.color
	match v:
		1:   # bentwood-style oak: round seat, bowed top rail
			_soft(p, Vector3(-0.21, 0.43, -0.2), Vector3(0.21, 0.48, 0.23), "oak", c * 1.1, 0.16)
			for sx: float in [-1.0, 1.0]:
				_rod(p, Vector3(sx * 0.19, 0, 0.2), Vector3(sx * 0.15, 0.44, 0.15), 0.017, 0.026, "oak", c)
				_rod(p, Vector3(sx * 0.19, 0, -0.22), Vector3(sx * 0.15, 0.46, -0.17), 0.017, 0.026, "oak", c)
				_rod(p, Vector3(sx * 0.15, 0.45, -0.17), Vector3(sx * 0.18, 0.82, -0.215), 0.022, 0.018, "oak", c)
				_rod(p, Vector3(sx * 0.05, 0.47, -0.18), Vector3(sx * 0.065, 0.8, -0.22), 0.011, 0.011, "oak", c * 0.85)
			_soft(p, Vector3(-0.22, 0.78, -0.24), Vector3(0.22, 0.9, -0.2), "oak", c * 1.1, 0.019)
		2:   # white plastic shell on black wire legs
			_soft(p, Vector3(-0.22, 0.43, -0.2), Vector3(0.22, 0.48, 0.23), "trim", c * 1.05, 0.11, 0.015)
			_rod(p, Vector3(0, 0.46, -0.17), Vector3(0, 0.66, -0.215), 0.07, 0.05, "trim", c, 8)
			_soft(p, Vector3(-0.21, 0.62, -0.24), Vector3(0.21, 0.9, -0.19), "trim", c * 1.05, 0.024)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					_rod(p, Vector3(sx * 0.2, 0, sz * 0.21), Vector3(sx * 0.11, 0.44, sz * 0.11), 0.012, 0.012, "dark", BLACK, 4)
				_rod(p, Vector3(sx * 0.155, 0.22, -0.16), Vector3(sx * 0.155, 0.22, 0.16), 0.008, 0.008, "dark", BLACK, 4)
		3:   # painted kitchen chair, ladder back, a tied-on cushion
			_bx(p, Vector3(-0.205, 0.42, -0.215), Vector3(0.205, 0.46, 0.225), "trim", c)
			for sx: float in [-1.0, 1.0]:
				var x := sx * 0.19
				_bx(p, Vector3(x - 0.022, 0, 0.175), Vector3(x + 0.022, 0.43, 0.219), "trim", c)
				_bx(p, Vector3(x - 0.022, 0, -0.23), Vector3(x + 0.022, 0.9, -0.186), "trim", c)
				_bx(p, Vector3(x - 0.01, 0.17, -0.19), Vector3(x + 0.01, 0.2, 0.18), "trim", c * 0.8)
			for y: float in [0.6, 0.72, 0.82]:
				_bx(p, Vector3(-0.18, y, -0.225), Vector3(0.18, y + 0.06, -0.195), "trim", c)
			_soft(p, Vector3(-0.17, 0.455, -0.17), Vector3(0.17, 0.515, 0.2), "carpet", Color(1.8, 0.45, 0.3), 0.07)
	p.add_collider(Vector3(0, 0.24, 0), Vector3(0.45, 0.48, 0.46))
	p.add_collider(Vector3(0, 0.69, -0.21), Vector3(0.45, 0.42, 0.07))

# ---- TVs ----

# Dark, slightly glossy screen on the plane z, with a pale reflection across one corner.
static func _screen(p: Prop, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	_bx(p, Vector3(x0, y0, z - 0.01), Vector3(x1, y1, z), "dark", Color(1.0, 1.25, 1.6))
	var w := x1 - x0
	var h := y1 - y0
	for s: Array in [[0.12, 0.13, 2.6], [0.3, 0.04, 2.2]]:
		var u: float = x0 + w * float(s[0])
		var du: float = w * float(s[1])
		var a := Vector3(u, y0 + h * 0.08, z + 0.002)
		var b := Vector3(u + du, y0 + h * 0.08, z + 0.002)
		var t := Vector3(u + w * 0.22, y1 - h * 0.08, z + 0.002)
		var t2 := t + Vector3(du, 0, 0)
		p.tris(PackedVector3Array([a, t, t2, a, t2, b]), "dark", Color(1.0, 1.2, 1.45) * float(s[2]))

static func _flat_tv(p: Prop, y: float, x: float) -> void:
	_bx(p, Vector3(x - 0.55, y, -0.04), Vector3(x + 0.55, y + 0.65, 0.01), "dark", BLACK)
	_screen(p, x - 0.525, x + 0.525, y + 0.035, y + 0.625, 0.016)
	_bx(p, Vector3(x + 0.45, y + 0.012, 0.008), Vector3(x + 0.47, y + 0.024, 0.014), "ceramic", Color(1.2, 0.15, 0.1))
	p.add_collider(Vector3(x, y + 0.33, -0.015), Vector3(1.1, 0.66, 0.06))

static func _tv(p: Prop, v: int) -> void:
	var c := p.color
	match v:
		1:   # 70s sideboard with sliding doors, the flat TV on its foot on top (top at 1.18)
			_soft(p, Vector3(-0.75, 0.12, -0.225), Vector3(0.75, 0.48, 0.21), "oak", c * 1.05, 0.03)
			for i in 3:
				var x := -0.71 + i * 0.475
				_bx(p, Vector3(x, 0.155, 0.19), Vector3(x + 0.47, 0.44, 0.212 + (i % 2) * 0.008), "oak", c * (1.35 if i == 1 else 0.8))
				_bx(p, Vector3(x + 0.4, 0.26, 0.21), Vector3(x + 0.43, 0.34, 0.228), "dark", BLACK)
			for x: float in [-0.66, 0.66]:
				for z: float in [-0.16, 0.15]:
					_rod(p, Vector3(x * 1.06, 0, z * 1.1), Vector3(x, 0.14, z), 0.015, 0.03, "oak", c * 0.6)
			_bx(p, Vector3(-0.22, 0.475, -0.13), Vector3(0.22, 0.497, 0.09), "dark", BLACK)
			_bx(p, Vector3(-0.04, 0.49, -0.06), Vector3(0.04, 0.55, -0.03), "dark", BLACK)
			_flat_tv(p, 0.53, 0.0)
			_bx(p, Vector3(0.44, 0.478, 0.02), Vector3(0.66, 0.5, 0.18), "carpet", Color(1.7, 1.2, 0.5))   # TV magazines
			_bx(p, Vector3(0.46, 0.498, 0.04), Vector3(0.65, 0.516, 0.17), "carpet", Color(0.6, 0.9, 1.5))
			p.add_collider(Vector3(0, 0.24, 0), Vector3(1.5, 0.48, 0.45))
		2:   # white lowboard, open middle shelf, flat TV on a foot
			_bx(p, Vector3(-0.75, 0.06, -0.225), Vector3(0.75, 0.1, 0.225), "trim", c)
			_bx(p, Vector3(-0.75, 0.42, -0.225), Vector3(0.75, 0.47, 0.225), "trim", c * 1.08)
			_bx(p, Vector3(-0.74, 0.09, -0.22), Vector3(0.74, 0.43, -0.19), "trim", c * 0.6)
			for sx: float in [-1.0, 1.0]:
				_bx(p, Vector3(sx * 0.74 - 0.008, 0.09, -0.215), Vector3(sx * 0.74 + 0.008, 0.43, 0.2), "trim", c)
				_bx(p, Vector3(minf(sx * 0.27, sx * 0.735), 0.095, 0.17), Vector3(maxf(sx * 0.27, sx * 0.735), 0.425, 0.215), "trim", c)
				_bx(p, Vector3(sx * 0.33 - 0.012, 0.22, 0.21), Vector3(sx * 0.33 + 0.012, 0.32, 0.228), "metal", CHROME)
				_bx(p, Vector3(sx * 0.68 - 0.02, 0, -0.18), Vector3(sx * 0.68 + 0.02, 0.07, 0.18), "dark", BLACK)
			_bx(p, Vector3(-0.2, 0.095, -0.15), Vector3(0.15, 0.17, 0.14), "dark", BLACK)   # receiver on the shelf
			_bx(p, Vector3(0.09, 0.12, 0.135), Vector3(0.12, 0.14, 0.146), "ceramic", Color(0.3, 1.3, 1.0))
			_bx(p, Vector3(-0.22, 0.465, -0.13), Vector3(0.22, 0.49, 0.09), "dark", BLACK)
			_bx(p, Vector3(-0.04, 0.48, -0.06), Vector3(0.04, 0.56, -0.03), "dark", BLACK)
			_flat_tv(p, 0.53, 0.0)
			p.add_collider(Vector3(0, 0.235, 0), Vector3(1.5, 0.47, 0.45))
		3:   # board across beer crates, flat TV, console and records
			var b := Storage.Batch.new()
			for x: float in [-0.53, 0.53]:
				Storage.crate(b, Transform3D(Basis(Vector3.UP, 0.04 * signf(x)) * Basis.from_scale(Vector3(1, 1, 0.85)), Vector3(x, 0, 0)), Color(0.9, 0.7, 0.35))
			b.commit(p)
			_bx(p, Vector3(-0.75, 0.275, -0.21), Vector3(0.75, 0.325, 0.21), "pine", c)
			for x: float in [-0.3, 0.3]:
				_bx(p, Vector3(x - 0.09, 0.32, -0.08), Vector3(x + 0.09, 0.345, 0.04), "dark", BLACK)
				_bx(p, Vector3(x - 0.025, 0.33, -0.04), Vector3(x + 0.025, 0.4, -0.015), "dark", BLACK)
			_flat_tv(p, 0.37, 0.0)
			_soft(p, Vector3(0.38, 0.32, 0.02), Vector3(0.68, 0.385, 0.19), "trim", Color(0.6, 0.62, 0.66), 0.025)   # console
			_bx(p, Vector3(-0.1, 0.323, 0.09), Vector3(0.06, 0.355, 0.18), "dark", BLACK)   # its pad
			_bx(p, Vector3(0.05, 0.325, 0.135), Vector3(0.39, 0.333, 0.147), "dark", BLACK)
			var spines := [Color(1.7, 0.4, 0.3), Color(0.4, 0.8, 1.6), Color(1.8, 1.5, 0.4), Color(0.6, 1.3, 0.6), Color(1.8, 1.8, 1.7), Color(1.4, 0.5, 1.2)]
			for i in 12:   # records under the board
				_bx(p, Vector3(-0.26 + i * 0.038, 0, -0.17), Vector3(-0.228 + i * 0.038, 0.25 - (i % 3) * 0.012, 0.14), "carpet", spines[i % 6])
			p.add_collider(Vector3(0, 0.165, 0), Vector3(1.5, 0.33, 0.45))
