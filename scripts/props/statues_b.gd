# Catalogue category "statues_b": statues to be won (scripts/acts/trophies.gd) (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"statue_pacifist_1": {"name": "The Peacemaker", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_pacifist_2": {"name": "Dove on the Glove", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_pacifist_3": {"name": "Two Fingers Up", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_dirtydancing_1": {"name": "The Big Lift", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_dirtydancing_2": {"name": "The Deep Dip", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_dirtydancing_3": {"name": "Music Box Spin", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_ironliver_1": {"name": "Flexing Liver", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_ironliver_2": {"name": "Liver on the Anvil", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_ironliver_3": {"name": "Bottle-Proof Liver", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_diplomat_1": {"name": "The Handshake", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_diplomat_2": {"name": "His Excellency", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
	"statue_diplomat_3": {"name": "Kind Words", "size": Vector3(0.24, 0.4, 0.2), "colorable": true, "color": Color(0.6, 0.6, 0.6), "solid": false},
}

const GOLD := Color(1.0, 0.76, 0.2)
const GOLD_DARK := Color(0.72, 0.48, 0.1)
const SILVER := Color(0.8, 0.83, 0.88)
const IRON := Color(0.42, 0.44, 0.5)
const IRON_DARK := Color(0.17, 0.18, 0.21)
const COPPER := Color(0.85, 0.47, 0.25)
const MARBLE := Color(0.96, 0.95, 0.92)
const BLACK := Color(0.12, 0.11, 0.13)
const RED := Color(0.85, 0.1, 0.1)
const BLUE := Color(0.12, 0.28, 0.75)
const PINK := Color(1.0, 0.35, 0.55)
const TEAL := Color(0.1, 0.65, 0.65)
const WOOD := Color(0.55, 0.32, 0.15)

static func build(type: String, p: Prop) -> void:
	var v := int(type.get_slice("_", 2))
	match type.get_slice("_", 1):
		"pacifist": _pacifist(p, v)
		"dirtydancing": _dancing(p, v)
		"ironliver": _liver(p, v)
		"diplomat": _diplomat(p, v)

# ---- shapes. Colours are sRGB here; "trim" is the near-white base texture.

static func _mesh(p: Prop, m: Mesh, c: Color, xf: Transform3D) -> void:
	p.mesh(m, "trim", c.srgb_to_linear(), xf)

static func _box(p: Prop, centre: Vector3, sz: Vector3, c: Color, rz := 0.0, ry := 0.0) -> void:
	var m := BoxMesh.new()
	m.size = sz
	_mesh(p, m, c, Transform3D(Basis.from_euler(Vector3(0, ry, rz)), centre))

# tapered rod from a to b
static func _rod(p: Prop, a: Vector3, b: Vector3, ra: float, rb: float, c: Color, sides := 5) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = ra
	m.top_radius = rb
	m.height = a.distance_to(b)
	m.radial_segments = sides
	m.rings = 0
	_mesh(p, m, c, Transform3D(Basis(Quaternion(Vector3.UP, (b - a).normalized())), (a + b) * 0.5))

static func _ball(p: Prop, at: Vector3, rad: Vector3, c: Color, segs := 6, rings := 2, rz := 0.0) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = segs
	m.rings = rings
	_mesh(p, m, c, Transform3D(Basis(Vector3.BACK, rz) * Basis.from_scale(rad), at))

# rods through the points, a knob on every inner joint
static func _chain(p: Prop, pts: Array, r: float, c: Color, taper := 0.8) -> void:
	for i in pts.size() - 1:
		_rod(p, pts[i], pts[i + 1], r, r * taper, c)
		if i > 0:
			_ball(p, pts[i], Vector3.ONE * r, c, 5, 1)

# outline in the x/y plane, `depth` thick, front and back rims pulled in by `bevel` (0 = straight sides)
static func _slab(p: Prop, outline: PackedVector2Array, z: float, depth: float, c: Color, bevel := 0.0) -> void:
	var mid := Vector2.ZERO
	for q in outline:
		mid += q / outline.size()
	var rings: Array = []
	var levels := [[-0.5, 1.0], [0.5, 1.0]] if bevel == 0.0 else [[-0.5, 1.0], [0.0, 0.0], [0.5, 1.0]]
	for l: Array in levels:
		var ring := PackedVector3Array()
		for q in outline:
			var at := q.move_toward(mid, bevel * float(l[1]))
			ring.append(Vector3(at.x, at.y, z + depth * float(l[0])))
		rings.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var flip := Geometry2D.is_polygon_clockwise(outline)
	var idx := Geometry2D.triangulate_polygon(outline)
	for i in range(0, idx.size(), 3):
		var t := [idx[i], idx[i + 1], idx[i + 2]]
		if (outline[t[1]] - outline[t[0]]).cross(outline[t[2]] - outline[t[0]]) > 0.0:
			t = [t[0], t[2], t[1]]   # now clockwise seen from +z = front face
		for j: int in t:
			st.add_vertex(rings[-1][j])
		for j: int in [t[0], t[2], t[1]]:
			st.add_vertex(rings[0][j])
	var n := outline.size()
	for k in rings.size() - 1:
		for i in n:
			var a := i if not flip else (i + 1) % n
			var b := (i + 1) % n if not flip else i
			# a -> b runs counter-clockwise seen from +z
			for v: Vector3 in [rings[k][a], rings[k + 1][b], rings[k][b], rings[k][a], rings[k + 1][a], rings[k + 1][b]]:
				st.add_vertex(v)
	st.generate_normals()
	_mesh(p, st.commit(), c, Transform3D.IDENTITY)

static func _pts(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out

# two steps with an empty name plate; the top is at y = 0.07
static func _plinth(p: Prop, c: Color, plate := GOLD) -> void:
	_box(p, Vector3(0, 0.017, 0), Vector3(0.23, 0.034, 0.18), c)
	_box(p, Vector3(0, 0.049, 0), Vector3(0.2, 0.042, 0.15), c.lightened(0.08))
	_box(p, Vector3(0, 0.044, 0.076), Vector3(0.1, 0.026, 0.006), plate)

# ---- pacifist

static func _pacifist(p: Prop, v: int) -> void:
	if v == 1:   # a tall golden peacemaker holding two hotheads apart
		_plinth(p, BLACK)
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(s * 0.028, 0.07, 0), Vector3(s * 0.016, 0.17, 0)], 0.014, GOLD)
		_rod(p, Vector3(0, 0.165, 0), Vector3(0, 0.29, 0), 0.022, 0.038, GOLD, 6)
		_ball(p, Vector3(0, 0.335, 0), Vector3.ONE * 0.032, GOLD, 8, 3)
		for s: float in [-1.0, 1.0]:
			var shirt := RED if s < 0.0 else BLUE
			_chain(p, [Vector3(s * 0.03, 0.275, 0), Vector3(s * 0.06, 0.245, 0.012), Vector3(s * 0.075, 0.235, 0.012)], 0.015, GOLD)
			_ball(p, Vector3(s * 0.076, 0.235, 0.012), Vector3(0.012, 0.022, 0.018), GOLD_DARK)   # flat palm on the chest
			var hip := Vector3(s * 0.085, 0.14, 0)
			var neck := Vector3(s * 0.08, 0.225, 0)
			_chain(p, [Vector3(s * 0.11, 0.07, 0.02), hip], 0.012, IRON_DARK)
			_chain(p, [Vector3(s * 0.065, 0.07, -0.025), hip], 0.012, IRON_DARK)
			_rod(p, hip, neck, 0.018, 0.026, shirt, 6)
			_ball(p, neck + Vector3(s * 0.008, 0.033, 0), Vector3.ONE * 0.025, COPPER)
			# fist swung high over the peacemaker's arm
			_chain(p, [neck + Vector3(0, -0.015, 0.02), Vector3(s * 0.108, 0.25, 0.038), Vector3(s * 0.075, 0.305, 0.04)], 0.009, shirt)
			_ball(p, Vector3(s * 0.069, 0.312, 0.04), Vector3.ONE * 0.017, COPPER)
	elif v == 2:   # white dove with an olive sprig on a big red boxing glove
		_plinth(p, MARBLE.darkened(0.12))
		_rod(p, Vector3(0, 0.07, 0), Vector3(0, 0.115, 0), 0.045, 0.048, MARBLE, 8)   # laced cuff
		_box(p, Vector3(0, 0.092, 0.047), Vector3(0.014, 0.04, 0.006), BLACK)
		_ball(p, Vector3(-0.004, 0.165, 0), Vector3(0.076, 0.064, 0.064), RED, 10, 5)
		_ball(p, Vector3(0.062, 0.148, 0.024), Vector3(0.027, 0.047, 0.03), RED.darkened(0.12), 7, 3, -0.35)
		var body := Vector3(0.0, 0.272, 0)
		_ball(p, body, Vector3(0.062, 0.037, 0.035), MARBLE, 8, 4, 0.25)
		_ball(p, body + Vector3(0.052, 0.038, 0), Vector3.ONE * 0.027, MARBLE, 8, 3)
		for s: float in [-1.0, 1.0]:
			_rod(p, Vector3(s * 0.016, 0.22, 0), body + Vector3(s * 0.016, -0.02, 0), 0.005, 0.005, COPPER)
		_rod(p, body + Vector3(0.074, 0.038, 0), body + Vector3(0.102, 0.03, 0), 0.01, 0.0, GOLD)
		_ball(p, body + Vector3(0.062, 0.047, 0.022), Vector3.ONE * 0.006, BLACK, 5, 1)
		# wings raised, tail fanned
		_slab(p, _pts([0.026, 0.285, 0.0, 0.398, -0.014, 0.368, -0.036, 0.385, -0.042, 0.345, -0.066, 0.348, -0.032, 0.278]), 0.03, 0.008, MARBLE)
		_slab(p, _pts([0.036, 0.29, 0.042, 0.39, 0.024, 0.37, 0.004, 0.385, -0.004, 0.29]), -0.03, 0.008, MARBLE.darkened(0.1))
		_slab(p, _pts([-0.045, 0.272, -0.115, 0.285, -0.102, 0.262, -0.115, 0.238, -0.045, 0.25]), 0.0, 0.012, MARBLE)
		_rod(p, body + Vector3(0.09, 0.03, 0.006), body + Vector3(0.108, -0.035, 0.012), 0.003, 0.003, Color(0.2, 0.45, 0.12))
		for i in 4:
			var at := body + Vector3(0.093 + i * 0.004 + (0.012 if i % 2 == 0 else -0.01), 0.012 - i * 0.015, 0.012)
			_ball(p, at, Vector3(0.015, 0.007, 0.005), Color(0.3, 0.68, 0.15), 6, 1, 0.6 if i % 2 == 0 else -0.6)
	else:   # carved wooden hand giving the V, on a log slice
		_rod(p, Vector3(0, 0, 0), Vector3(0, 0.06, 0), 0.098, 0.092, WOOD.darkened(0.4), 10)
		_rod(p, Vector3(0, 0.058, 0), Vector3(0, 0.072, 0), 0.084, 0.082, Color(0.85, 0.66, 0.4), 10)
		_box(p, Vector3(0, 0.032, 0.095), Vector3(0.09, 0.026, 0.008), GOLD)
		_rod(p, Vector3(0, 0.07, 0), Vector3(0, 0.15, 0), 0.034, 0.042, WOOD, 8)
		_rod(p, Vector3(0, 0.105, 0), Vector3(0, 0.125, 0), 0.043, 0.045, TEAL, 8)
		_rod(p, Vector3(0, 0.113, 0), Vector3(0, 0.119, 0), 0.047, 0.047, PINK, 8)
		_ball(p, Vector3(0, 0.183, 0), Vector3(0.062, 0.055, 0.038), WOOD, 8, 4)
		for s: float in [-1.0, 1.0]:
			var a := Vector3(s * 0.027, 0.2, 0)
			var b := Vector3(s * 0.077, 0.378, 0)
			_rod(p, a, b, 0.023, 0.019, WOOD.lightened(0.08), 7)
			_ball(p, b, Vector3.ONE * 0.019, WOOD.lightened(0.08), 7, 3)
			_ball(p, b + Vector3(-s * 0.003, -0.008, 0.015), Vector3(0.011, 0.017, 0.007), Color(0.95, 0.75, 0.55), 6, 2, -s * 0.27)   # nail
		for i in 2:   # the two folded fingers
			_ball(p, Vector3(0.006 + i * 0.032, 0.21 - i * 0.014, 0.032), Vector3(0.018, 0.026, 0.02), WOOD.lightened(0.04 + i * 0.05), 7, 3)
		_chain(p, [Vector3(-0.052, 0.165, 0.012), Vector3(-0.034, 0.19, 0.048), Vector3(0.022, 0.183, 0.052)], 0.018, WOOD.darkened(0.12))

# ---- dance couples

static func _head(p: Prop, at: Vector3, skin: Color, hair: Color, side := 0.0) -> void:
	_ball(p, at, Vector3.ONE * 0.025, skin, 8, 3)
	_ball(p, at + Vector3(side * 0.008, 0.01, -0.008), Vector3(0.028, 0.023, 0.026), hair, 7, 3)

static func _dancing(p: Prop, v: int) -> void:
	if v == 1:   # the overhead lift, all gold, her dress hot pink
		_plinth(p, BLACK)
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(s * 0.045, 0.07, 0), Vector3(s * 0.025, 0.155, 0)], 0.016, GOLD_DARK)
			_chain(p, [Vector3(s * 0.028, 0.225, 0.008), Vector3(s * 0.052, 0.262, 0.014), Vector3(s * 0.028, 0.305, 0.005)], 0.012, GOLD)
		_rod(p, Vector3(0, 0.148, 0), Vector3(0, 0.23, 0), 0.022, 0.038, GOLD, 6)
		_head(p, Vector3(0, 0.262, 0.008), GOLD, GOLD_DARK)
		# her: flat in the air, chest up, arms back like wings, legs trailing
		_rod(p, Vector3(-0.03, 0.313, 0), Vector3(0.05, 0.33, 0), 0.026, 0.025, PINK, 7)
		_slab(p, _pts([-0.005, 0.318, -0.075, 0.33, -0.095, 0.255, -0.052, 0.28, -0.035, 0.252, -0.005, 0.305]), 0.0, 0.04, PINK)
		_head(p, Vector3(0.076, 0.357, 0), GOLD, GOLD_DARK, -1.0)
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(0.042, 0.332, s * 0.02), Vector3(0.01, 0.352, s * 0.065), Vector3(-0.022, 0.375, s * 0.085)], 0.008, GOLD)
			_chain(p, [Vector3(-0.03, 0.312, s * 0.014), Vector3(-0.072, 0.316 + s * 0.008, s * 0.016), Vector3(-0.114, 0.34 + s * 0.016, s * 0.018)], 0.012, GOLD)
	elif v == 2:   # silver deep dip: him in black tails, her in red, a rose in his teeth
		_plinth(p, Color(0.42, 0.1, 0.12), SILVER)
		var suit := Color(0.14, 0.14, 0.19)
		var hip := Vector3(0.048, 0.2, -0.015)
		var neck := Vector3(0.0, 0.29, -0.015)
		_chain(p, [Vector3(-0.012, 0.07, -0.025), Vector3(-0.012, 0.15, -0.025), hip], 0.016, suit)   # bent front leg
		_chain(p, [Vector3(0.105, 0.07, -0.025), hip], 0.016, suit)
		_rod(p, hip, neck, 0.022, 0.036, suit, 6)
		_box(p, Vector3(0.008, 0.268, 0.018), Vector3(0.018, 0.04, 0.012), MARBLE, 0.5)   # shirt front
		_head(p, neck + Vector3(-0.026, 0.038, 0.004), SILVER, BLACK, 1.0)
		_ball(p, neck + Vector3(-0.048, 0.022, 0.024), Vector3.ONE * 0.013, RED)
		# her: bent right back over his arm
		var waist := Vector3(-0.012, 0.18, 0.025)
		var chest := Vector3(-0.072, 0.178, 0.025)
		_rod(p, waist, chest, 0.02, 0.027, RED, 7)
		_head(p, Vector3(-0.108, 0.153, 0.025), SILVER, COPPER, -1.0)
		_ball(p, Vector3(-0.12, 0.132, 0.022), Vector3(0.016, 0.032, 0.018), COPPER)   # hair falling
		_chain(p, [chest, Vector3(-0.11, 0.21, 0.055), Vector3(-0.112, 0.27, 0.055)], 0.008, SILVER)   # free arm flung up
		_chain(p, [chest + Vector3(0.012, 0.012, 0), Vector3(-0.045, 0.245, 0.03), neck], 0.009, SILVER)
		_chain(p, [neck, Vector3(-0.062, 0.232, 0.0), Vector3(-0.05, 0.185, 0.008)], 0.011, suit)   # his arm under her back
		_slab(p, _pts([-0.035, 0.198, 0.012, 0.202, 0.058, 0.15, 0.045, 0.105, 0.008, 0.128, -0.042, 0.163]), 0.028, 0.045, RED, 0.008)
		_chain(p, [Vector3(0.02, 0.155, 0.045), Vector3(0.072, 0.165, 0.065), Vector3(0.115, 0.245, 0.07)], 0.012, SILVER)   # kick
		_chain(p, [Vector3(0.0, 0.16, 0.045), Vector3(0.03, 0.076, 0.06)], 0.012, SILVER)
		_rod(p, neck, neck + Vector3(-0.022, 0.03, 0.003), 0.011, 0.011, SILVER)   # neck
	else:   # porcelain music-box spin on a record
		_rod(p, Vector3(0, 0, 0), Vector3(0, 0.045, 0), 0.1, 0.1, WOOD, 10)
		_box(p, Vector3(0, 0.022, 0.101), Vector3(0.08, 0.024, 0.008), GOLD)
		_rod(p, Vector3(0, 0.043, 0), Vector3(0, 0.058, 0), 0.112, 0.112, BLACK, 16)
		_rod(p, Vector3(0, 0.056, 0), Vector3(0, 0.062, 0), 0.044, 0.044, RED, 12)
		# him
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(-0.055 + s * 0.022, 0.06, -0.015), Vector3(-0.052 + s * 0.008, 0.18, -0.015)], 0.013, BLACK)
		_rod(p, Vector3(-0.052, 0.175, -0.015), Vector3(-0.05, 0.27, -0.015), 0.019, 0.032, TEAL, 6)
		_head(p, Vector3(-0.052, 0.3, -0.015), MARBLE, BLACK)
		var hands := Vector3(0.01, 0.392, 0)
		_chain(p, [Vector3(-0.036, 0.262, -0.01), Vector3(-0.022, 0.325, 0.0), hands], 0.01, TEAL)
		_ball(p, hands, Vector3.ONE * 0.012, MARBLE)
		# her: huge flared skirt
		_rod(p, Vector3(0.035, 0.14, 0.01), Vector3(0.035, 0.215, 0.01), 0.082, 0.016, PINK, 12)
		_rod(p, Vector3(0.035, 0.132, 0.01), Vector3(0.035, 0.141, 0.01), 0.078, 0.083, MARBLE, 12)
		for i in 7:
			var a := TAU * i / 7.0
			_ball(p, Vector3(0.035 + sin(a) * 0.053, 0.168, 0.01 + cos(a) * 0.053), Vector3.ONE * 0.009, MARBLE, 5, 1)
		_chain(p, [Vector3(0.03, 0.06, 0.01), Vector3(0.032, 0.15, 0.01)], 0.009, MARBLE)
		_chain(p, [Vector3(0.04, 0.145, 0.01), Vector3(0.078, 0.115, 0.02), Vector3(0.055, 0.082, 0.02)], 0.009, MARBLE)
		_rod(p, Vector3(0.035, 0.21, 0.01), Vector3(0.035, 0.278, 0.01), 0.016, 0.023, PINK, 7)
		_head(p, Vector3(0.04, 0.308, 0.01), MARBLE, GOLD, 1.0)
		_ball(p, Vector3(0.072, 0.31, 0.0), Vector3(0.028, 0.014, 0.014), GOLD, 6, 2, -0.3)   # flying ponytail
		_chain(p, [Vector3(0.025, 0.267, 0.012), Vector3(0.022, 0.34, 0.01), hands], 0.008, MARBLE)
		_chain(p, [Vector3(0.048, 0.262, 0.012), Vector3(0.085, 0.245, 0.02), Vector3(0.11, 0.275, 0.02)], 0.008, MARBLE)

# ---- iron liver

# the organ, front view: big right lobe (our left), thin pointed left lobe, gall bladder under it. `at` = middle, k = scale.
static func _organ(p: Prop, at: Vector3, k: float, c: Color, rivet: Color) -> void:
	var o := _pts([-0.11, -0.02, -0.108, 0.025, -0.088, 0.058, -0.05, 0.072, -0.008, 0.064, 0.012, 0.05, 0.03, 0.058,
		0.075, 0.048, 0.118, 0.022, 0.07, 0.004, 0.035, -0.012, -0.002, -0.03, -0.04, -0.058, -0.082, -0.062, -0.105, -0.046])
	for i in o.size():
		o[i] = o[i] * k + Vector2(at.x, at.y)
	_slab(p, o, at.z, 0.065 * k, c, 0.014 * k)
	var front := at.z + 0.0325 * k
	var mid := Vector2(at.x, at.y)
	for i in o.size():
		var q := o[i].move_toward(mid, 0.022 * k)
		_ball(p, Vector3(q.x, q.y, front), Vector3.ONE * 0.0065 * k, rivet, 5, 1)
	# seam between the lobes
	_rod(p, at + Vector3(0.012, 0.046, 0.034) * k, at + Vector3(-0.004, -0.028, 0.034) * k, 0.004 * k, 0.004 * k, IRON_DARK)
	_ball(p, at + Vector3(-0.012, -0.043, 0.022) * k, Vector3(0.015, 0.025, 0.015) * k, Color(0.3, 0.62, 0.2), 7, 3, -0.45)

static func _liver(p: Prop, v: int) -> void:
	if v == 1:   # flexing: both arms up, little legs, shades
		_plinth(p, WOOD.darkened(0.35))
		var at := Vector3(0, 0.196, 0)
		_organ(p, at, 0.92, IRON, SILVER)
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(s * 0.038, 0.072, 0), Vector3(s * 0.045 - 0.012, 0.165, 0)], 0.013, IRON_DARK)
			_ball(p, Vector3(s * 0.042, 0.078, 0.012), Vector3(0.024, 0.012, 0.03), IRON_DARK)
			var shoulder := at + Vector3(s * 0.078, 0.012, 0)
			var elbow := Vector3(s * 0.112, 0.245, 0)
			var fist := Vector3(s * 0.085, 0.32, 0)
			_rod(p, shoulder, elbow, 0.014, 0.014, IRON, 6)
			_ball(p, shoulder.lerp(elbow, 0.6) + Vector3(-s * 0.008, 0.016, 0), Vector3(0.028, 0.026, 0.024), IRON, 8, 3)   # biceps
			_chain(p, [elbow, fist], 0.016, IRON)
			_ball(p, elbow, Vector3.ONE * 0.016, IRON)
			_ball(p, fist, Vector3(0.026, 0.028, 0.024), SILVER, 8, 3)
		for s: float in [-1.0, 1.0]:
			_box(p, at + Vector3(-0.036 + s * 0.022, 0.022, 0.036), Vector3(0.036, 0.022, 0.01), BLACK)
		_box(p, at + Vector3(-0.036, 0.03, 0.036), Vector3(0.02, 0.006, 0.008), BLACK)
		_box(p, at + Vector3(-0.036, -0.018, 0.033), Vector3(0.04, 0.01, 0.008), MARBLE, 0.12)
	elif v == 2:   # polished steel on a black anvil, hammer leaning, sparks
		_plinth(p, COPPER.darkened(0.45))
		_slab(p, _pts([-0.065, 0.07, 0.065, 0.07, 0.048, 0.092, 0.025, 0.105, 0.028, 0.128, 0.062, 0.14, 0.062, 0.166, -0.05, 0.166, -0.115, 0.158, -0.05, 0.135, -0.028, 0.128, -0.025, 0.105, -0.048, 0.092]), 0.0, 0.075, IRON_DARK)
		_organ(p, Vector3(0.002, 0.236, 0), 1.06, SILVER, COPPER)
		_rod(p, Vector3(0.108, 0.075, 0.055), Vector3(0.082, 0.165, 0.055), 0.008, 0.008, WOOD)
		_box(p, Vector3(0.08, 0.172, 0.055), Vector3(0.05, 0.028, 0.03), IRON, 0.28)
		for s: Array in [[-0.085, 0.34, 0.7], [-0.04, 0.36, 0.2], [0.045, 0.345, -0.5], [0.09, 0.315, -0.9]]:
			_ball(p, Vector3(s[0], s[1], 0.01), Vector3(0.006, 0.024, 0.006), GOLD.lightened(0.2), 4, 1, s[2])
	else:   # gold liver, a bottle shattering off its flank
		_plinth(p, BLACK)
		_rod(p, Vector3(-0.035, 0.07, 0), Vector3(-0.035, 0.14, 0), 0.02, 0.012, IRON_DARK, 8)
		_organ(p, Vector3(-0.018, 0.182, 0), 0.95, GOLD, IRON_DARK)
		var hit := Vector3(0.042, 0.232, 0.02)
		var star := PackedVector2Array()
		for i in 14:
			var a := TAU * i / 14.0
			star.append(Vector2(hit.x, hit.y) + Vector2(cos(a), sin(a)) * (0.042 if i % 2 == 0 else 0.018))
		_slab(p, star, 0.038, 0.006, Color(1.0, 0.95, 0.55))
		var green := Color(0.08, 0.5, 0.22)
		var a := Vector3(0.052, 0.262, 0.035)
		var d := Vector3(0.5, 0.85, 0).normalized()
		_rod(p, a + d * 0.012, a + d * 0.085, 0.027, 0.027, green, 8)
		_rod(p, a + d * 0.085, a + d * 0.105, 0.027, 0.01, green, 8)
		_rod(p, a + d * 0.105, a + d * 0.14, 0.01, 0.01, green, 8)
		_rod(p, a + d * 0.138, a + d * 0.15, 0.012, 0.012, RED, 8)
		_rod(p, a + d * 0.035, a + d * 0.07, 0.029, 0.029, MARBLE, 8)
		for s: Array in [[0.098, 0.215, -0.9], [0.09, 0.175, -2.2], [0.035, 0.29, 0.8]]:
			_ball(p, Vector3(s[0], s[1], 0.04), Vector3(0.007, 0.018, 0.005), green.lightened(0.3), 4, 1, s[2])

# ---- diplomat

static func _diplomat(p: Prop, v: int) -> void:
	if v == 1:   # marble handshake, navy and burgundy sleeves
		_plinth(p, BLACK)
		_rod(p, Vector3(0, 0.07, -0.015), Vector3(0, 0.23, -0.015), 0.018, 0.012, GOLD, 8)
		var light := Color(0.98, 0.72, 0.5)
		var brown := Color(0.62, 0.38, 0.22)
		for s: float in [-1.0, 1.0]:
			var sleeve := BLUE if s < 0.0 else Color(0.72, 0.08, 0.14)
			var skin := light if s < 0.0 else brown
			var cuff := Vector3(s * 0.066, 0.232, 0)
			_rod(p, Vector3(s * 0.098, 0.176, 0), cuff, 0.037, 0.032, sleeve, 8)
			_rod(p, cuff + Vector3(s * 0.008, -0.008, 0), cuff + Vector3(-s * 0.014, 0.014, 0), 0.033, 0.031, MARBLE, 8)
			_rod(p, cuff, Vector3(s * 0.02, 0.262, s * 0.012), 0.025, 0.036, skin, 8)
			# thumb standing up
			_chain(p, [Vector3(s * 0.036, 0.285, s * 0.012), Vector3(s * 0.018, 0.338, s * 0.012), Vector3(-s * 0.022, 0.346, s * 0.014)], 0.016, skin)
		_ball(p, Vector3(-0.008, 0.268, -0.008), Vector3(0.052, 0.042, 0.03), light, 8, 4)
		_ball(p, Vector3(0.012, 0.26, 0.008), Vector3(0.05, 0.04, 0.03), brown, 8, 4)
		for i in 4:   # each hand's fingers wrapping round the other
			var y := 0.294 - i * 0.021
			_rod(p, Vector3(-0.054, y - 0.008, 0.028), Vector3(-0.002, y + 0.004, 0.041), 0.01, 0.01, brown, 6)
			_ball(p, Vector3(-0.002, y + 0.004, 0.041), Vector3.ONE * 0.01, brown, 6, 2)
	elif v == 2:   # His Excellency: giant top hat, tail coat, red sash, medal
		_plinth(p, MARBLE.darkened(0.1))
		var coat := Color(0.16, 0.17, 0.3)
		for s: float in [-1.0, 1.0]:
			_chain(p, [Vector3(s * 0.025, 0.07, 0), Vector3(s * 0.017, 0.13, 0)], 0.012, BLACK)
			_ball(p, Vector3(s * 0.03, 0.076, 0.012), Vector3(0.018, 0.01, 0.028), BLACK)
		_rod(p, Vector3(0, 0.12, 0), Vector3(0, 0.215, 0), 0.06, 0.035, coat, 10)
		_ball(p, Vector3(0, 0.21, 0), Vector3(0.042, 0.022, 0.033), coat, 8, 3)
		_rod(p, Vector3(-0.038, 0.217, 0.033), Vector3(0.035, 0.14, 0.052), 0.012, 0.012, RED, 6)
		_ball(p, Vector3(0.022, 0.19, 0.047), Vector3(0.016, 0.016, 0.007), GOLD, 8, 3)
		_ball(p, Vector3(0, 0.262, 0.004), Vector3.ONE * 0.042, Color(0.98, 0.74, 0.55), 10, 4)
		_ball(p, Vector3(0, 0.254, 0.047), Vector3(0.01, 0.011, 0.01), COPPER)
		for s: float in [-1.0, 1.0]:
			_ball(p, Vector3(s * 0.016, 0.273, 0.042), Vector3.ONE * 0.0055, BLACK, 5, 1)
			_ball(p, Vector3(s * 0.017, 0.242, 0.042), Vector3(0.02, 0.007, 0.007), Color(0.5, 0.5, 0.52), 6, 1, s * 0.35)   # moustache
		_rod(p, Vector3(0, 0.29, 0), Vector3(0, 0.298, 0), 0.062, 0.062, BLACK, 12)
		_rod(p, Vector3(0, 0.295, 0), Vector3(0, 0.398, 0), 0.037, 0.042, BLACK, 12)
		_rod(p, Vector3(0, 0.298, 0), Vector3(0, 0.318, 0), 0.0405, 0.0415, RED, 12)
		# one hand holds out an olive-green treaty scroll, the other rests on the hip
		_chain(p, [Vector3(0.035, 0.208, 0), Vector3(0.072, 0.175, 0.01), Vector3(0.082, 0.215, 0.035)], 0.011, coat)
		_rod(p, Vector3(0.088, 0.19, 0.045), Vector3(0.088, 0.285, 0.045), 0.015, 0.015, Color(0.97, 0.9, 0.68), 8)
		_rod(p, Vector3(0.088, 0.232, 0.045), Vector3(0.088, 0.244, 0.045), 0.0165, 0.0165, RED, 8)
		_ball(p, Vector3(0.084, 0.215, 0.048), Vector3.ONE * 0.015, MARBLE)
		_chain(p, [Vector3(-0.035, 0.208, 0), Vector3(-0.085, 0.175, 0), Vector3(-0.048, 0.145, 0.02)], 0.011, coat)
		_ball(p, Vector3(-0.048, 0.145, 0.022), Vector3.ONE * 0.014, MARBLE)
	else:   # two friendly speech bubbles inside a golden laurel
		_plinth(p, Color(0.1, 0.3, 0.2))
		var mid := Vector2(0, 0.232)
		_rod(p, Vector3(0, 0.07, -0.015), Vector3(0, 0.12, -0.015), 0.012, 0.008, GOLD)
		for s: float in [-1.0, 1.0]:
			var last := Vector3(0, 0.116, -0.015)
			for i in 9:
				var t := 0.2 + i * 0.3   # angle up from the bottom
				var at := Vector3(s * sin(t) * 0.105, mid.y - cos(t) * 0.128, -0.015)
				_rod(p, last, at, 0.004, 0.004, GOLD_DARK)
				last = at
				for o: float in [-1.0, 1.0]:
					_ball(p, at + Vector3(s * cos(t), sin(t), 0) * o * 0.009, Vector3(0.009, 0.02, 0.007), GOLD, 4, 1, s * t - o * s * 0.55)
		_bubble(p, Vector2(0.018, 0.272), 0.0, MARBLE, 1.0)
		_bubble(p, Vector2(-0.016, 0.196), 0.022, TEAL, -1.0)
		for i in 3:
			_ball(p, Vector3(-0.016 + (i - 1) * 0.026, 0.198, 0.038), Vector3.ONE * 0.009, MARBLE, 6, 2)
		var heart := _pts([0, -0.026, 0.026, 0.002, 0.027, 0.015, 0.017, 0.023, 0.007, 0.021, 0, 0.012, -0.007, 0.021, -0.017, 0.023, -0.027, 0.015, -0.026, 0.002])
		for i in heart.size():
			heart[i] += Vector2(0.018, 0.276)
		_slab(p, heart, 0.016, 0.008, RED)

# round speech bubble; side = which way the tail points
static func _bubble(p: Prop, at: Vector2, z: float, c: Color, side: float) -> void:
	var o := PackedVector2Array()
	for i in 12:
		var a := TAU * i / 12.0
		o.append(at + Vector2(cos(a) * 0.062, sin(a) * 0.042))
	_slab(p, o, z, 0.022, c, 0.006)
	_slab(p, _pts([at.x + side * 0.02, at.y - 0.025, at.x + side * 0.066, at.y - 0.058, at.x + side * 0.048, at.y - 0.012]), z, 0.016, c)
