# Catalogue category "statues_a": statues to be won (scripts/acts/trophies.gd) (see catalog.gd for the module contract).
# guanyin: many guests served; saint: a night without drink or cigarette; blacklung: much smoking; combostar: long streaks.
# Each stands on a plinth with an empty name plate, front +z, inside 0.24 x 0.4 x 0.2.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")

const GOLD := Color(1.0, 0.74, 0.2)
const GOLD_L := Color(1.0, 0.9, 0.48)
const GOLD_D := Color(0.66, 0.44, 0.1)
const WHITE := Color(1.0, 0.98, 0.94)
const PORCELAIN_D := Color(0.78, 0.82, 0.86)
const BLUE := Color(0.14, 0.3, 0.82)
const RED := Color(0.82, 0.08, 0.06)
const PINK := Color(0.95, 0.45, 0.58)
const PINK_L := Color(1.0, 0.72, 0.78)
const BRONZE := Color(0.38, 0.25, 0.14)
const BRONZE_L := Color(0.55, 0.4, 0.2)
const WOOD := Color(0.68, 0.38, 0.17)
const WOOD_L := Color(0.9, 0.62, 0.32)
const WOOD_D := Color(0.33, 0.17, 0.08)
const BLACK := Color(0.05, 0.045, 0.05)
const TAR := Color(0.17, 0.125, 0.115)
const TAR_L := Color(0.4, 0.29, 0.23)
const GREY := Color(0.55, 0.55, 0.58)
const SKIN := Color(0.95, 0.72, 0.55)
const BEER := Color(0.95, 0.55, 0.04)
const WATER := Color(0.45, 0.75, 1.0)
const GREEN := Color(0.12, 0.42, 0.14)
const ORANGE := Color(1.0, 0.42, 0.03)
const YELLOW := Color(1.0, 0.85, 0.08)

const ITEMS := {
	"statue_guanyin_1": {"name": "Guanyin with 100 hands (gold)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_guanyin_2": {"name": "Guanyin with 100 hands (porcelain)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_guanyin_3": {"name": "Guanyin with 100 hands (carved wood)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_1": {"name": "Saint of the Sober Night (marble)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_2": {"name": "Saint of the Water Glass (wood)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_3": {"name": "Saint Clear-Head (gold wings)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_blacklung_1": {"name": "The Black Lung (tar)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_blacklung_2": {"name": "The Black Lung (chain smoker)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_blacklung_3": {"name": "The Black Lung (rib cage)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_combostar_1": {"name": "Combo Star (cup pyramid)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_combostar_2": {"name": "Combo Star (on fire)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_combostar_3": {"name": "Combo Star (rage cage)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
}

# One mesh per colour.
class Sculpt:
	var groups := {}   # [kind, tint] -> Merge

	func _group(col: Color, kind: String) -> Merge:
		var k := [kind, col]
		if not groups.has(k):
			groups[k] = Merge.new()
		return groups[k]

	func add(m: Mesh, xf: Transform3D, col: Color, kind := "trim") -> void:
		_group(col, kind).add(m, xf)

	func box(c: Vector3, s: Vector3, col: Color, basis := Basis(), kind := "trim") -> void:
		var m := BoxMesh.new()
		m.size = s
		add(m, Transform3D(basis, c), col, kind)

	# Cylinder / cone from a to b.
	func rod(a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 6, caps := true, kind := "trim") -> void:
		var m := CylinderMesh.new()
		m.bottom_radius = ra
		m.top_radius = rb
		m.height = a.distance_to(b)
		m.radial_segments = sides
		m.rings = 0
		m.cap_bottom = caps and ra > 0.0
		m.cap_top = caps and rb > 0.0
		var y := (b - a).normalized()
		var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		add(m, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), col, kind)

	func ball(c: Vector3, r: Vector3, col: Color, segs := 8, rings := 3, basis := Basis(), kind := "trim") -> void:
		var m := SphereMesh.new()
		m.radius = 1.0
		m.height = 2.0
		m.radial_segments = segs
		m.rings = rings
		add(m, Transform3D(basis * Basis.from_scale(r), c), col, kind)

	func ring(c: Vector3, r: float, thick: float, col: Color, basis := Basis(Vector3.RIGHT, PI * 0.5), segs := 14) -> void:
		var m := TorusMesh.new()
		m.inner_radius = r - thick
		m.outer_radius = r + thick
		m.rings = segs
		m.ring_segments = 4
		add(m, Transform3D(basis, c), col)

	# Flat triangle, front side away from `inside`.
	func tri(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, col: Color, kind := "trim") -> void:
		var n := (c - a).cross(b - a).normalized()
		if n.dot((a + b + c) / 3.0 - inside) < 0.0:
			var t := b
			b = c
			c = t
			n = -n
		var g := _group(col, kind)
		var base := g._v.size()
		g._v.append_array(PackedVector3Array([a, b, c]))
		g._n.append_array(PackedVector3Array([n, n, n]))
		g._i.append_array(PackedInt32Array([base, base + 1, base + 2]))

	# Little six-pointed solid (hands, drops).
	func gem(c: Vector3, r: Vector3, col: Color, basis := Basis()) -> void:
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					tri(c + basis.x * r.x * sx, c + basis.y * r.y * sy, c + basis.z * r.z * sz, c, col)

	# Faceted five-point star facing +z (in the basis), points `ro`, notches `ri`, thickness 2 * d.
	func star(c: Vector3, ro: float, ri: float, d: float, col: Color, col2: Color, basis := Basis()) -> void:
		for i in 10:
			var a0 := PI * 0.5 + i * PI / 5.0
			var a1 := a0 + PI / 5.0
			var p0 := c + basis * (Vector3(cos(a0), sin(a0), 0) * (ro if i % 2 == 0 else ri))
			var p1 := c + basis * (Vector3(cos(a1), sin(a1), 0) * (ro if i % 2 == 1 else ri))
			for s: float in [-1.0, 1.0]:
				tri(c + basis.z * d * s, p0, p1, c, col if i % 2 == 0 else col2)

	func commit(p: Prop) -> void:
		for k: Array in groups:
			p.mesh((groups[k] as Merge).commit(), k[0], (k[1] as Color).srgb_to_linear())

static func build(type: String, p: Prop) -> void:
	var s := Sculpt.new()
	var v := int(type.right(1))
	if type.begins_with("statue_guanyin"):
		[_guanyin_gold, _guanyin_porcelain, _guanyin_wood][v - 1].call(s)
	elif type.begins_with("statue_saint"):
		[_saint_marble, _saint_wood, _saint_wings][v - 1].call(s)
	elif type.begins_with("statue_blacklung"):
		[_lung_tar, _lung_smoke, _lung_ribs][v - 1].call(s)
	else:
		[_star_cups, _star_fire, _star_cage][v - 1].call(s)
	s.commit(p)

# Block plinth with a step and an empty name plate.
static func _plinth(s: Sculpt, base: Color, top: Color, plate: Color) -> void:
	s.box(Vector3(0, 0.02, 0), Vector3(0.2, 0.04, 0.16), base)
	s.box(Vector3(0, 0.045, 0), Vector3(0.175, 0.014, 0.135), top)
	s.box(Vector3(0, 0.021, 0.08), Vector3(0.1, 0.024, 0.006), plate)

# ---------- Guanyin ----------

# A ring of arms in a plane behind the figure: from the shoulders out to an ellipse.
static func _arm_ring(s: Sculpt, c: Vector3, rx: float, ry: float, from: float, to: float, n: int, arm: Color, hand: Color) -> void:
	for i in n:
		var a := deg_to_rad(lerpf(from, to, float(i) / (n - 1)))
		var d := Vector3(cos(a), sin(a), 0)
		var end := c + Vector3(d.x * rx, d.y * ry, 0)
		var dir := (end - c).normalized()
		s.rod(c + dir * 0.025, end, 0.006, 0.0045, arm, 3, false)
		var x := Vector3(dir.y, -dir.x, 0)
		s.gem(end + dir * 0.006, Vector3(0.0085, 0.013, 0.006), hand, Basis(x, dir, Vector3.BACK))

static func _mug(s: Sculpt, at: Vector3) -> void:
	s.rod(at, at + Vector3(0, 0.026, 0), 0.01, 0.01, BEER, 6)
	s.rod(at + Vector3(0, 0.026, 0), at + Vector3(0, 0.035, 0), 0.012, 0.011, WHITE, 6)
	s.box(at + Vector3(0.013, 0.014, 0), Vector3(0.006, 0.017, 0.006), WHITE)

static func _face(s: Sculpt, c: Vector3, r: float, skin: Color, hair: Color) -> void:
	s.ball(c, Vector3(r, r * 1.15, r * 0.95), skin, 8, 3)
	s.ball(c + Vector3(0, r * 0.4, -r * 0.3), Vector3(r * 1.12, r, r), hair, 8, 3)
	for x: float in [-0.4, 0.4]:   # lowered eyes
		s.box(c + Vector3(x * r, 0.0, r * 0.93), Vector3(r * 0.4, r * 0.12, r * 0.15), WOOD_D)
	s.box(c + Vector3(0, -r * 0.5, r * 0.84), Vector3(r * 0.4, r * 0.14, r * 0.12), RED)

static func _crown(s: Sculpt, c: Vector3, r: float, col: Color, jewel: Color) -> void:
	s.rod(c, c + Vector3(0, r * 0.55, 0), r, r * 1.05, col, 8, false)
	for i: int in [-2, -1, 0, 1, 2]:
		var a := i * 0.62
		var h := r * (1.7 - absf(i) * 0.35)
		var at := c + Vector3(sin(a) * r, r * 0.45, cos(a) * r)
		s.rod(at, at + Vector3(sin(a) * r * 0.2, h, 0), r * 0.32, 0.0, col, 4, false)
	s.gem(c + Vector3(0, r * 0.45, r * 1.05), Vector3.ONE * r * 0.3, jewel)

static func _lotus(s: Sculpt, y: float, r: float, h: float, col: Color, col2: Color) -> void:
	var core := Vector3(0, y + h * 0.3, 0)
	s.rod(Vector3(0, y, 0), Vector3(0, y + h * 0.8, 0), r * 0.55, r * 0.8, col2, 10)
	for i in 10:
		var a := TAU * i / 10.0 + PI * 0.5
		var out := Vector3(cos(a), 0, sin(a) * 0.8)
		var side := Vector3(-sin(a), 0, cos(a) * 0.8) * r * 0.32
		var tip := Vector3(0, y + h * 1.15, 0) + out * r * 1.12
		var root := Vector3(0, y, 0) + out * r * 0.5
		var belly := Vector3(0, y + h * 0.45, 0) + out * r * 1.08
		for t: Array in [[root, belly + side, belly], [root, belly, belly - side], [belly + side, tip, belly], [belly, tip, belly - side]]:
			s.tri(t[0], t[1], t[2], core, col)
			s.tri(t[0], t[1], t[2], core + out * r * 2.0, col2)   # the petal's inner side

# Hands joined in prayer before the chest.
static func _pray(s: Sculpt, y: float, z: float, sh: float, arm: Color, skin: Color) -> void:
	for x: float in [-1.0, 1.0]:
		var elbow := Vector3(x * sh * 1.25, y - 0.035, z * 0.55)
		s.rod(Vector3(x * sh, y + 0.025, 0.0), elbow, 0.012, 0.01, arm, 5)
		s.rod(elbow, Vector3(x * 0.008, y, z), 0.01, 0.006, arm, 5)
		s.gem(Vector3(x * 0.005, y + 0.015, z + 0.002), Vector3(0.007, 0.022, 0.008), skin)

# Gold, seated cross-legged on a pink lotus, a full round fan of arms, three hands with a beer.
static func _guanyin_gold(s: Sculpt) -> void:
	_plinth(s, WOOD_D, GOLD_D, GOLD_L)
	_lotus(s, 0.05, 0.085, 0.045, PINK, PINK_L)
	var c := Vector3(0, 0.215, -0.025)
	_arm_ring(s, c + Vector3(0, 0, -0.008), 0.101, 0.135, -26, 206, 19, GOLD_D, GOLD_L)
	_arm_ring(s, c + Vector3(0, 0, 0.008), 0.08, 0.098, -18, 198, 14, GOLD, GOLD)
	for x: float in [-0.087, 0.087]:
		_mug(s, Vector3(x, 0.284, -0.014))
	_mug(s, Vector3(-0.099, 0.17, -0.014))
	s.ball(Vector3(0, 0.116, 0.012), Vector3(0.078, 0.025, 0.052), GOLD)        # folded legs
	s.ball(Vector3(0, 0.133, 0.03), Vector3(0.033, 0.012, 0.028), RED)          # sash in the lap
	s.rod(Vector3(0, 0.125, 0), Vector3(0, 0.235, 0), 0.036, 0.028, GOLD, 8)
	s.ball(Vector3(0, 0.228, 0), Vector3(0.046, 0.022, 0.028), GOLD)
	s.ring(Vector3(0, 0.215, 0.026), 0.018, 0.004, RED, Basis(Vector3.RIGHT, PI * 0.5), 10)
	_pray(s, 0.18, 0.05, 0.038, GOLD, GOLD_L)
	_face(s, Vector3(0, 0.275, 0.006), 0.027, GOLD_L, BLACK)
	_crown(s, Vector3(0, 0.3, 0.004), 0.024, GOLD, RED)

# White porcelain with blue glaze, standing, tall and slim in a veil, the arms a tall pointed oval; one holds a full glass.
static func _guanyin_porcelain(s: Sculpt) -> void:
	_plinth(s, Color(0.07, 0.1, 0.24), BLUE, GOLD)
	_lotus(s, 0.05, 0.068, 0.03, WHITE, BLUE)
	var c := Vector3(0, 0.23, -0.022)
	_arm_ring(s, c, 0.102, 0.13, -48, 62, 9, PORCELAIN_D, WHITE)
	_arm_ring(s, c, 0.102, 0.13, 118, 228, 9, PORCELAIN_D, WHITE)
	_arm_ring(s, c + Vector3(0, 0, 0.012), 0.078, 0.092, -35, 55, 6, WHITE, WHITE)
	_arm_ring(s, c + Vector3(0, 0, 0.012), 0.078, 0.092, 125, 215, 6, WHITE, WHITE)
	s.rod(Vector3(0, 0.075, 0), Vector3(0, 0.19, 0), 0.047, 0.026, WHITE, 8)    # skirt
	s.rod(Vector3(0, 0.076, 0), Vector3(0, 0.092, 0), 0.05, 0.047, BLUE, 8, false)
	s.rod(Vector3(0, 0.185, 0), Vector3(0, 0.26, 0), 0.026, 0.032, WHITE, 8)
	s.rod(Vector3(0, 0.182, 0), Vector3(0, 0.196, 0), 0.029, 0.029, BLUE, 8, false)
	for x: float in [-1.0, 1.0]:   # hanging scarf ends
		s.box(Vector3(x * 0.022, 0.14, 0.038), Vector3(0.008, 0.1, 0.006), BLUE, Basis(Vector3.BACK, x * 0.12) * Basis(Vector3.RIGHT, -0.14))
	_pray(s, 0.225, 0.046, 0.033, WHITE, WHITE)
	s.rod(Vector3(0, 0.31, -0.012), Vector3(0, 0.23, -0.022), 0.028, 0.046, WHITE, 8, false)   # veil
	s.ball(Vector3(0, 0.31, -0.012), Vector3(0.033, 0.036, 0.03), WHITE)
	_face(s, Vector3(0, 0.296, 0.012), 0.024, WHITE, BLACK)
	_crown(s, Vector3(0, 0.33, 0.004), 0.019, GOLD, BLUE)
	s.rod(Vector3(0.089, 0.3, -0.012), Vector3(0.089, 0.336, -0.012), 0.01, 0.015, WATER, 6)

# Carved wood, the eleven-headed one: a tower of little heads, the arms spread in two wings, a tray of beers in front.
static func _guanyin_wood(s: Sculpt) -> void:
	_plinth(s, BLACK, WOOD_D, GOLD_D)
	_lotus(s, 0.05, 0.062, 0.028, WOOD_D, WOOD)
	for side: float in [-1.0, 1.0]:
		for i in 7:   # feathered wing of arms, longest on top
			var from := Vector3(side * 0.025, 0.225 - i * 0.004, -0.02 - i * 0.001)
			var a := deg_to_rad(58.0 - i * 19.0)
			var end := from + Vector3(side * cos(a) * (0.085 - i * 0.003), sin(a) * (0.108 - i * 0.008), 0)
			var mid := from.lerp(end, 0.5) + Vector3(0, -0.012, 0)
			s.rod(from, mid, 0.008, 0.007, WOOD, 4, false)
			s.rod(mid, end, 0.007, 0.0045, WOOD, 4, false)
			var dir := (end - mid).normalized()
			s.gem(end + dir * 0.006, Vector3(0.01, 0.015, 0.007), WOOD_L, Basis(Vector3(dir.y, -dir.x, 0), dir, Vector3.BACK))
	s.rod(Vector3(0, 0.072, 0), Vector3(0, 0.18, 0), 0.045, 0.027, WOOD, 7)
	s.rod(Vector3(0, 0.175, 0), Vector3(0, 0.245, 0), 0.027, 0.034, WOOD, 7)
	s.rod(Vector3(0, 0.168, 0), Vector3(0, 0.185, 0), 0.031, 0.031, RED, 7, false)
	for x: float in [-1.0, 1.0]:   # two hands carry a tray
		s.rod(Vector3(x * 0.032, 0.232, 0), Vector3(x * 0.042, 0.18, 0.045), 0.01, 0.007, WOOD_L, 5)
	s.box(Vector3(0, 0.178, 0.052), Vector3(0.106, 0.007, 0.036), WOOD_D)
	for x: float in [-0.033, 0.0, 0.033]:
		_mug(s, Vector3(x - 0.003, 0.181, 0.054))
	_face(s, Vector3(0, 0.272, 0.006), 0.026, WOOD_L, WOOD_D)
	var y := 0.3
	for row: Array in [[3, 0.0135], [2, 0.012], [1, 0.012]]:
		var n: int = row[0]
		var r: float = row[1]
		for i in n:
			var at := Vector3((i - (n - 1) * 0.5) * r * 2.15, y + r * 0.7, 0.006)
			s.ball(at, Vector3(r, r * 1.1, r), WOOD_L, 6, 2)
			s.box(at + Vector3(0, 0, r * 0.9), Vector3(r * 1.1, r * 0.2, r * 0.3), WOOD_D)
			s.rod(at + Vector3(0, r * 0.7, 0), at + Vector3(0, r * 1.5, 0), r * 0.9, 0.0, GOLD_D, 4, false)
		y += r * 2.0

# ---------- Saint ----------

# Long habit from y0, shoulders at y0 + h.
static func _robe(s: Sculpt, y0: float, h: float, col: Color, trim: Color) -> void:
	s.rod(Vector3(0, y0, 0), Vector3(0, y0 + h * 0.6, 0), 0.052, 0.031, col, 8)
	s.rod(Vector3(0, y0 + h * 0.55, 0), Vector3(0, y0 + h, 0), 0.032, 0.038, col, 8)
	s.ball(Vector3(0, y0 + h, 0), Vector3(0.042, 0.02, 0.032), col)
	s.rod(Vector3(0, y0 + h * 0.56, 0), Vector3(0, y0 + h * 0.66, 0), 0.035, 0.035, trim, 8, false)

# White marble, blue mantle, hands folded, eyes up, a great golden sun of a halo.
static func _saint_marble(s: Sculpt) -> void:
	_plinth(s, GREY, PORCELAIN_D, GOLD)
	_robe(s, 0.052, 0.19, WHITE, GOLD)
	for x: float in [-1.0, 1.0]:   # mantle falling from the shoulders
		s.rod(Vector3(x * 0.032, 0.245, -0.012), Vector3(x * 0.058, 0.075, -0.018), 0.012, 0.026, BLUE, 5)
	s.box(Vector3(0, 0.16, -0.035), Vector3(0.095, 0.17, 0.012), BLUE)
	_pray(s, 0.2, 0.052, 0.038, WHITE, SKIN)
	_face(s, Vector3(0, 0.288, 0.006), 0.031, SKIN, WOOD)
	var h := Vector3(0, 0.3, -0.035)
	s.ring(h, 0.063, 0.008, GOLD)
	for i in 12:
		var a := TAU * i / 12.0
		var d := Vector3(cos(a), sin(a), 0)
		if d.y > -0.6:
			s.rod(h + d * 0.066, h + d * (0.095 if i % 3 == 0 else 0.083), 0.007, 0.0, GOLD_L, 4, false)

# Carved wood: a bearded hermit holding up a big glass of water, a beer bottle lying crushed under his foot.
static func _saint_wood(s: Sculpt) -> void:
	_plinth(s, WOOD_D, Color(0.42, 0.4, 0.36), GOLD_D)
	_robe(s, 0.052, 0.18, WOOD, WOOD_L)
	s.rod(Vector3(-0.036, 0.228, 0), Vector3(-0.062, 0.175, 0.02), 0.014, 0.012, WOOD, 5)
	s.rod(Vector3(-0.062, 0.175, 0.02), Vector3(-0.075, 0.22, 0.03), 0.012, 0.012, WOOD, 5)
	s.ball(Vector3(-0.075, 0.228, 0.032), Vector3.ONE * 0.012, SKIN, 6, 2)
	s.rod(Vector3(-0.078, 0.052, 0.03), Vector3(-0.074, 0.35, 0.03), 0.0055, 0.0055, WOOD_D, 5)   # staff with a cross
	s.box(Vector3(-0.074, 0.33, 0.03), Vector3(0.045, 0.01, 0.01), WOOD_D)
	s.rod(Vector3(0.036, 0.228, 0), Vector3(0.066, 0.222, 0.025), 0.014, 0.012, WOOD, 5)
	s.rod(Vector3(0.066, 0.222, 0.025), Vector3(0.07, 0.29, 0.03), 0.012, 0.01, WOOD, 5)
	s.ball(Vector3(0.07, 0.294, 0.03), Vector3.ONE * 0.012, SKIN, 6, 2)
	s.rod(Vector3(0.072, 0.3, 0.03), Vector3(0.072, 0.362, 0.03), 0.017, 0.024, WATER, 8)     # water
	s.ring(Vector3(0.072, 0.366, 0.03), 0.023, 0.0035, WHITE, Basis(), 8)
	_face(s, Vector3(0, 0.272, 0.006), 0.028, SKIN, WOOD_D)
	s.rod(Vector3(0, 0.262, 0.026), Vector3(0, 0.19, 0.042), 0.022, 0.0, WHITE, 6)            # beard
	s.ring(Vector3(0, 0.325, -0.004), 0.031, 0.0055, GOLD_L, Basis(Vector3.RIGHT, 0.25), 12)
	s.rod(Vector3(-0.045, 0.064, 0.055), Vector3(0.022, 0.064, 0.055), 0.012, 0.012, GREEN, 6)   # the bottle, lying
	s.rod(Vector3(0.022, 0.064, 0.055), Vector3(0.052, 0.064, 0.055), 0.006, 0.005, GREEN, 6)
	s.box(Vector3(-0.012, 0.064, 0.055), Vector3(0.024, 0.026, 0.026), WHITE)
	s.ball(Vector3(0.0, 0.078, 0.052), Vector3(0.016, 0.009, 0.022), WOOD_D, 6, 2)             # his foot on it

# Gilt and white: rising on a cloud, spread wings, open arms, floating halo.
static func _saint_wings(s: Sculpt) -> void:
	_plinth(s, Color(0.1, 0.16, 0.34), GOLD_D, GOLD_L)
	for c: Array in [[-0.055, 0.076, 0.0, 0.035], [0.0, 0.074, 0.025, 0.042], [0.055, 0.076, 0.0, 0.035], [-0.02, 0.082, -0.03, 0.04], [0.03, 0.094, -0.01, 0.033]]:
		s.ball(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[3] * 0.72, c[3]), WATER.lerp(WHITE, 0.75), 7, 3)
	_robe(s, 0.1, 0.165, WHITE, GOLD)
	for side: float in [-1.0, 1.0]:
		var root := Vector3(side * 0.02, 0.245, -0.032)
		var top := Vector3(side * 0.085, 0.35, -0.032)
		var tips: Array = [Vector3(side * 0.116, 0.31, -0.032), Vector3(side * 0.112, 0.25, -0.032), Vector3(side * 0.098, 0.2, -0.032), Vector3(side * 0.072, 0.16, -0.032), Vector3(side * 0.042, 0.14, -0.032)]
		s.rod(root, top, 0.011, 0.008, GOLD_L, 4)
		for i in tips.size():
			var from := root.lerp(top, 1.0 - i * 0.22)
			var tip: Vector3 = tips[i]
			var w := (tip - from).cross(Vector3.BACK).normalized() * 0.018
			var mid := from.lerp(tip, 0.6) + Vector3(0, 0, -0.002 * i)
			for z: float in [-1.0, 1.0]:
				var inside := mid + Vector3(0, 0, -z * 0.1)
				s.tri(from, mid + w, tip, inside, GOLD if i % 2 == 0 else GOLD_L)
				s.tri(from, tip, mid - w, inside, GOLD if i % 2 == 0 else GOLD_L)
		var hand := Vector3(side * 0.082, 0.218, 0.04)
		s.rod(Vector3(side * 0.033, 0.258, 0), hand, 0.015, 0.009, WHITE, 5)
		s.gem(hand + Vector3(side * 0.008, -0.004, 0.003), Vector3(0.013, 0.01, 0.008), SKIN)
	_face(s, Vector3(0, 0.304, 0.008), 0.028, SKIN, GOLD)
	s.ring(Vector3(0, 0.365, 0.004), 0.036, 0.007, GOLD_L, Basis(Vector3.RIGHT, 0.22))

# ---------- Black lungs ----------

# One lobe (side -1 / 1) as rings of [height, inner x, outer x, half depth]; the inner face is flattened.
static func _lobe(s: Sculpt, side: float, y0: float, col: Color, col2: Color) -> void:
	var levels: Array = [[0.022, 0.028, 0.08, 0.02], [0.012, 0.014, 0.106, 0.042], [0.075, 0.01, 0.112, 0.048], [0.135, 0.01, 0.098, 0.044], [0.185, 0.016, 0.074, 0.032], [0.215, 0.026, 0.048, 0.014]]
	if side > 0.0:   # the heart's notch
		levels[1][1] = 0.038
		levels[2][1] = 0.03
	var rings: Array = []
	for i in levels.size():
		var l: Array = levels[i]
		var ring := PackedVector3Array()
		for k in 8:
			var a := TAU * k / 8.0
			var x: float = (l[1] + l[2]) * 0.5 + cos(a) * (l[2] - l[1]) * 0.5
			var y: float = y0 + l[0]
			if i < 2:   # the base is hollow: higher towards the middle
				y += (1.0 - cos(a)) * 0.012
			ring.append(Vector3(side * x, y, sin(a) * l[3]))
		rings.append(ring)
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		var inside := Vector3(side * 0.055, y0 + (levels[i][0] + levels[i + 1][0]) * 0.5, 0)
		for k in 8:
			var j := (k + 1) % 8
			var c := col2 if (i * 3 + k * 5) % 7 == 0 else col
			s.tri(a[k], a[j], b[j], inside, c)
			s.tri(a[k], b[j], b[k], inside, c)
	for end: Array in [[0, 0.05], [rings.size() - 1, 0.16]]:
		var r: PackedVector3Array = rings[end[0]]
		var mid := Vector3.ZERO
		for q in r:
			mid += q / 8.0
		for k in 8:
			s.tri(mid, r[k], r[(k + 1) % 8], Vector3(side * 0.055, y0 + end[1], 0), col)

# Windpipe with cartilage rings, forking into the lobes.
static func _windpipe(s: Sculpt, y0: float, top: float, col: Color, band: Color) -> void:
	var fork := Vector3(0, y0 + 0.185, 0.004)
	s.rod(fork, Vector3(0, y0 + top, 0.004), 0.015, 0.015, col, 8)
	var y := y0 + 0.21
	while y < y0 + top:
		s.rod(Vector3(0, y, 0.004), Vector3(0, y + 0.009, 0.004), 0.0185, 0.0185, band, 8, false)
		y += 0.021
	for x: float in [-1.0, 1.0]:
		s.rod(fork + Vector3(0, 0.008, 0), Vector3(x * 0.038, y0 + 0.145, 0.028), 0.013, 0.01, col, 6)

# The branching airways on the front of the lobes.
static func _airways(s: Sculpt, y0: float, col: Color) -> void:
	for x: float in [-1.0, 1.0]:
		var a := Vector3(x * 0.034, y0 + 0.147, 0.036)
		var b := Vector3(x * 0.058, y0 + 0.11, 0.051)
		var c := Vector3(x * 0.066, y0 + 0.06, 0.049)
		s.rod(a, b, 0.0075, 0.0055, col, 4, false)
		s.rod(b, c, 0.0055, 0.003, col, 4, false)
		s.rod(b, Vector3(x * 0.088, y0 + 0.104, 0.038), 0.004, 0.002, col, 3, false)
		s.rod(a.lerp(b, 0.55), Vector3(x * 0.036, y0 + 0.085, 0.051), 0.004, 0.002, col, 3, false)

# Glossy tar on a wooden block: drips, a puddle, a stubbed-out cigarette end.
static func _lung_tar(s: Sculpt) -> void:
	_plinth(s, WOOD, WOOD_L, GOLD)
	s.rod(Vector3(0, 0.05, -0.01), Vector3(0, 0.12, -0.01), 0.012, 0.012, BLACK, 6)
	for side: float in [-1.0, 1.0]:
		_lobe(s, side, 0.098, TAR, TAR_L)
	_windpipe(s, 0.098, 0.295, Color(0.62, 0.38, 0.34), Color(0.86, 0.66, 0.58))
	_airways(s, 0.098, Color(0.52, 0.3, 0.27))
	s.ball(Vector3(0.012, 0.052, 0.008), Vector3(0.07, 0.008, 0.05), BLACK, 9, 2)
	for d: Array in [[-0.08, 0.116, 0.034, 0.038], [-0.042, 0.11, 0.04, 0.055], [0.062, 0.114, 0.042, 0.03], [0.09, 0.125, 0.02, 0.045]]:
		var at := Vector3(d[0], d[1], d[2])
		s.rod(at, at - Vector3(0, d[3], 0), 0.008, 0.003, BLACK, 5, false)
		s.gem(at - Vector3(0, d[3] + 0.003, 0), Vector3(0.007, 0.01, 0.007), BLACK)
	s.rod(Vector3(0.045, 0.058, 0.052), Vector3(0.082, 0.064, 0.04), 0.007, 0.007, WHITE, 6)
	s.rod(Vector3(0.082, 0.064, 0.04), Vector3(0.096, 0.066, 0.035), 0.0072, 0.0072, ORANGE, 6)

# Sooty lungs with ember cracks, a huge lit cigarette stuck through them like a sword, smoke curling up.
static func _lung_smoke(s: Sculpt) -> void:
	_plinth(s, BLACK, GOLD_D, GOLD_L)
	s.rod(Vector3(0, 0.05, 0), Vector3(0, 0.07, 0), 0.05, 0.02, GOLD, 8)
	s.rod(Vector3(0, 0.07, 0), Vector3(0, 0.11, 0), 0.014, 0.014, GOLD, 6)
	for side: float in [-1.0, 1.0]:
		_lobe(s, side, 0.09, Color(0.23, 0.21, 0.22), Color(0.11, 0.1, 0.11))
	_windpipe(s, 0.09, 0.262, GREY, BLACK)
	for x: float in [-1.0, 1.0]:   # glowing cracks
		var pts: Array = [Vector3(x * 0.03, 0.225, 0.047), Vector3(x * 0.066, 0.2, 0.052), Vector3(x * 0.048, 0.165, 0.052), Vector3(x * 0.082, 0.132, 0.047)]
		for i in 3:
			s.rod(pts[i], pts[i + 1], 0.0035, 0.0035, ORANGE if i != 1 else YELLOW, 3, false)
	var a := Vector3(-0.09, 0.075, 0.066)
	var b := Vector3(0.076, 0.29, 0.066)
	var d := (b - a).normalized()
	s.rod(a, a + d * 0.08, 0.0135, 0.0135, Color(0.92, 0.55, 0.18), 8)
	s.rod(a + d * 0.08, b, 0.0135, 0.0135, WHITE, 8)
	s.rod(b, b + d * 0.02, 0.0135, 0.0128, GREY, 8)
	s.rod(b + d * 0.02, b + d * 0.034, 0.013, 0.008, ORANGE, 8)
	for c: Array in [[0.102, 0.34, 0.015], [0.078, 0.36, 0.019], [0.098, 0.381, 0.014]]:
		s.ball(Vector3(c[0], c[1], 0.055), Vector3.ONE * c[2], Color(0.72, 0.73, 0.76), 7, 3)

# The black pair caged in a pale rib cage with its spine, on black stone.
static func _lung_ribs(s: Sculpt) -> void:
	var bone := Color(0.93, 0.87, 0.68)
	_plinth(s, BLACK, Color(0.2, 0.2, 0.23), bone)
	for side: float in [-1.0, 1.0]:
		_lobe(s, side, 0.1, TAR, TAR_L)
	_windpipe(s, 0.1, 0.255, Color(0.5, 0.3, 0.3), Color(0.72, 0.52, 0.48))
	s.rod(Vector3(0, 0.05, -0.058), Vector3(0, 0.34, -0.058), 0.014, 0.011, bone, 6)
	for i in 7:
		s.box(Vector3(0, 0.08 + i * 0.038, -0.058), Vector3(0.038, 0.012, 0.032), bone)
	for i in 5:
		var y := 0.135 + i * 0.043
		var w: float = [0.112, 0.116, 0.112, 0.094, 0.066][i]
		for x: float in [-1.0, 1.0]:
			var pts: Array = [Vector3(x * 0.012, y + 0.02, -0.058), Vector3(x * w * 0.85, y + 0.012, -0.042), Vector3(x * w, y, 0.012),
				Vector3(x * w * 0.72, y - 0.014, 0.056), Vector3(x * 0.026, y - 0.02, 0.066)]
			for k in 4:
				s.rod(pts[k], pts[k + 1], 0.0055, 0.0055 if k < 3 else 0.004, bone, 4, false)
	s.ball(Vector3(0, 0.362, -0.04), Vector3(0.026, 0.024, 0.026), bone, 8, 3)   # a little skull on top
	for x: float in [-0.01, 0.01]:
		s.box(Vector3(x, 0.364, -0.014), Vector3(0.01, 0.01, 0.006), BLACK)

# ---------- Combo star ----------

static func _cup(s: Sculpt, at: Vector3, h := 0.075, col := RED) -> void:
	var r := h * 0.36
	s.rod(at, at + Vector3(0, h, 0), r * 0.68, r, col, 8)
	s.rod(at + Vector3(0, h - 0.006, 0), at + Vector3(0, h + 0.001, 0), r * 1.1, r * 1.1, WHITE, 8, false)
	s.rod(at + Vector3(0, h, 0), at + Vector3(0, h + 0.0012, 0), r * 0.95, r * 0.95, BEER, 8)

static func _pong(s: Sculpt, at: Vector3, r := 0.017) -> void:
	s.ball(at, Vector3.ONE * r, WHITE, 8, 3)

# A fat golden star with a face's worth of shine on a pyramid of three red cups, a ball swishing round it.
static func _star_cups(s: Sculpt) -> void:
	_plinth(s, WOOD_D, BLUE, GOLD)
	for x: float in [-0.056, 0.0, 0.056]:
		_cup(s, Vector3(x, 0.052, 0), 0.062)
	for x: float in [-0.028, 0.028]:
		_cup(s, Vector3(x, 0.115, 0), 0.062)
	s.star(Vector3(0, 0.29, 0), 0.11, 0.05, 0.035, GOLD, GOLD_L)
	s.rod(Vector3(0, 0.17, 0), Vector3(0, 0.25, 0), 0.01, 0.01, GOLD_D, 6)
	var prev := Vector3.ZERO
	for i in 9:   # the ball's swirl round the star's foot, thickening up to the ball
		var a := deg_to_rad(200.0 - i * 30.0)
		var at := Vector3(cos(a) * 0.098, 0.165 + i * i * 0.0021, sin(a) * 0.072)
		if i > 0:
			s.rod(prev, at, 0.001 + (i - 1) * 0.0008, 0.001 + i * 0.0008, WATER, 4, false)
		prev = at
	_pong(s, prev, 0.02)

# The star on fire: tilted, shooting up out of a cup on a tail of flames.
static func _star_fire(s: Sculpt) -> void:
	_plinth(s, BLACK, RED, GOLD)
	_cup(s, Vector3(-0.045, 0.052, 0), 0.085)
	var c := Vector3(0.022, 0.285, 0.008)
	var from := Vector3(-0.045, 0.135, 0)
	var d := (c - from).normalized()
	var side := Vector3(d.y, -d.x, 0)
	for f: Array in [[0.0, 0.2, 0.038, RED], [0.035, 0.13, 0.024, ORANGE], [-0.04, 0.12, 0.024, ORANGE], [0.07, 0.085, 0.015, RED], [-0.07, 0.08, 0.015, RED]]:
		var root: Vector3 = c - d * 0.045 + side * f[0] * 0.7
		s.rod(root, root - d * f[1] + side * f[0] * 0.9, f[2], 0.0, f[3], 5, false)
	s.rod(from, c, 0.01, 0.03, ORANGE, 6, false)
	for z: float in [-0.022, 0.03]:
		s.rod(c - d * 0.03 + Vector3(0, 0, z), from.lerp(c, 0.25) + Vector3(0, 0, z * 0.5), 0.019, 0.0, YELLOW, 5, false)
	s.star(c, 0.098, 0.044, 0.034, YELLOW, GOLD, Basis(Vector3.BACK, -0.42))
	_pong(s, Vector3(0.07, 0.095, 0.045), 0.02)
	s.rod(Vector3(0.07, 0.052, 0.045), Vector3(0.07, 0.078, 0.045), 0.007, 0.004, GOLD_D, 5)

# Rage cage: a ring of cups on a silver disc, balls climbing bigger and bigger (the combo) to a silver-blue star.
static func _star_cage(s: Sculpt) -> void:
	_plinth(s, Color(0.14, 0.14, 0.17), GREY, WHITE)
	s.rod(Vector3(0, 0.052, 0), Vector3(0, 0.064, 0), 0.08, 0.08, GREY, 12)
	for i in 7:
		var a := TAU * i / 7.0 + PI * 0.5
		_cup(s, Vector3(cos(a) * 0.072, 0.064, sin(a) * 0.056), 0.045, RED if i > 0 else BLUE)
	s.rod(Vector3(0, 0.064, 0), Vector3(0, 0.27, 0), 0.007, 0.005, GREY, 6)
	var prev := Vector3(0.05, 0.11, 0.03)   # out of a cup, round the pole and up
	for i in 6:
		var a := deg_to_rad(35.0 + i * 78.0)
		var at := Vector3(cos(a) * (0.07 - i * 0.004), 0.133 + i * 0.026, sin(a) * 0.055)
		var mid := (prev + at) * 0.5
		mid = Vector3(mid.x * 1.3, mid.y, mid.z * 1.3)
		s.rod(prev, mid, 0.002 + i * 0.0006, 0.0023 + i * 0.0006, ORANGE, 4, false)
		s.rod(mid, at, 0.0023 + i * 0.0006, 0.0026 + i * 0.0006, ORANGE, 4, false)
		_pong(s, at, 0.01 + i * 0.0022)
		prev = at
	s.star(Vector3(0, 0.315, 0), 0.084, 0.037, 0.028, Color(0.72, 0.82, 0.95), WHITE)
	for x: float in [-1.0, 1.0]:   # sparks
		s.gem(Vector3(x * 0.095, 0.362, 0), Vector3(0.008, 0.022, 0.006), YELLOW)
		s.gem(Vector3(x * 0.095, 0.362, 0), Vector3(0.022, 0.006, 0.006), YELLOW)
