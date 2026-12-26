# Catalogue category "plants": chunky low-poly trees, bushes and grass (see catalog.gd for the module contract). mesh(name) also
# gives the garden (scripts/garden/garden.gd) its street and background trees; every plant is one mesh used many times.
# y = 0 is the ground, trees have a crown radius of about 2.6 m, bushes are 1 m wide.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const T = preload("res://scripts/psx_textures.gd")
const Shape = preload("res://scripts/garden/shape.gd")
const SHADER = preload("res://shaders/plant.gdshader")
const DARK := Color(0.4, 0.54, 0.52)      # leaves: a face below ... a face on top (x the texture)
const LIGHT := Color(1.8, 1.68, 1.15)
const SHORT := 0.32                       # x 40 m: that far away grass is gone

const ITEMS := {
	"tree": {"name": "Tree", "size": Vector3(5.6, 8.2, 5.1), "colorable": false, "color": Color.WHITE, "solid": true},
	"tree_2": {"name": "Tree, round crown", "size": Vector3(5.2, 7.6, 5.4), "colorable": false, "color": Color.WHITE, "solid": true},
	"bush": {"name": "Bush", "size": Vector3(1.1, 0.87, 1.1), "colorable": false, "color": Color.WHITE, "solid": true},
	"bush_tall": {"name": "Bush, tall", "size": Vector3(1.2, 0.92, 1.1), "colorable": false, "color": Color.WHITE, "solid": true},
	"bush_low": {"name": "Bush, low", "size": Vector3(1.1, 0.53, 1.1), "colorable": false, "color": Color.WHITE, "solid": true},
	"grass_tuft": {"name": "Tuft of grass", "size": Vector3(0.35, 0.31, 0.42), "colorable": false, "color": Color.WHITE, "solid": false},
}

static var _mats := {}
static var _shapes := {}
static var _meshes := {}

static func build(type: String, p: Prop) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh(type)
	mi.scale = p.size / (ITEMS[type].size as Vector3)
	p.root.add_child(mi)
	if type.begins_with("tree"):
		p.add_collider(Vector3(0, 1.5, 0), Vector3(0.5, 3.0, 0.5))
	else:
		p.add_collider(Vector3(0, p.size.y * 0.5, 0), p.size * Vector3(0.8, 1.0, 0.8))

# surface -> material; the house gives them its baked light (house_builder.gd light_up)
static func mats() -> Dictionary:
	if _mats.is_empty():
		for k: String in ["leaf", "trunk"]:
			var m := ShaderMaterial.new()
			m.shader = SHADER
			m.set_shader_parameter("tex", T.make(k))
			m.set_shader_parameter("density", T.DENSITY[k])
			_mats[k] = m
	return _mats

static func mesh(name: String) -> ArrayMesh:
	if not _meshes.has(name):
		_meshes[name] = shape(name).mesh(mats())
	return _meshes[name]

static func shape(name: String) -> Shape:
	if not _shapes.has(name):
		var s := Shape.new()
		match name:
			"tree": _tree(s, 0)
			"tree_2": _tree(s, 1)
			"street_tree": _tree(s, 4)
			"street_far": _far(s, 7)   # seen from far away only
			"far": _far(s, 0)
			"far_2": _far(s, 1)
			"bush": _bush(s, 0)
			"bush_tall": _bush(s, 1)
			"bush_low": _bush(s, 2)
			"grass_tuft": _tuft(s, 0)
			"grass_tuft_2": _tuft(s, 1)
			"grass_tuft_3": _tuft(s, 2)
		_shapes[name] = s
	return _shapes[name]

static func _on(a: float, r: float, y: float) -> Vector3:   # r metres out in direction a
	return Vector3(cos(a) * r, y, sin(a) * r)

static func _tree(s: Shape, sd: int) -> void:
	var wood := Color(1.05, 1.0, 0.95)
	s.tube("trunk", [Vector3(0, -0.1, 0), Vector3(0.02, 0.35, 0), Vector3(-0.04, 1.4, 0.02), Vector3(0.03, 2.5, 0)], [0.46, 0.3, 0.25, 0.29], 6, wood)
	var fork := Vector3(0.03, 2.35, 0)
	# the masses of leaves, each on its branch: angle, out, height, radius
	var masses := [[0.3, 1.75, 4.45, 1.12], [2.3, 1.7, 5.15, 1.22], [4.3, 1.55, 4.15, 1.0], [5.4, 1.05, 6.0, 1.1], [1.3, 0.35, 7.1, 1.3]]
	if sd % 2 == 1:
		masses = [[0.9, 1.8, 5.0, 1.2], [3.1, 1.6, 4.2, 1.05], [4.9, 1.75, 4.75, 1.18], [2.1, 0.8, 6.55, 1.3]]
	for k in masses.size():
		var m: Array = masses[k]
		var a: float = m[0] + sd * 0.9
		var r: float = m[3]
		var at := _on(a, m[1], m[2])
		s.tube("trunk", [fork + _on(a, 0.06, -0.12), fork.lerp(at, 0.5) + _on(a, 0.22, -0.18), at], [0.2, 0.14, 0.1], 5, wood)
		s.blob("leaf", at, Vector3(r * 1.12, r * 0.8, r * 1.06), 1, 0.17, sd * 7 + k, DARK, LIGHT, 0.42, a)

static func _far(s: Shape, sd: int) -> void:
	s.tube("trunk", [Vector3.ZERO, Vector3(0, 3.0, 0)], [0.32, 0.24], 4, Color.WHITE)
	for k in 4:
		var a := sd * 1.7 + k * TAU / 3.0
		var at := _on(a, 1.35, 4.2 + 0.55 * ((k + sd) % 3)) if k < 3 else _on(sd, 0.3, 6.5)
		if k < 3:
			s.tube("trunk", [Vector3(0, 2.8, 0), at], [0.17, 0.1], 3, Color.WHITE)
		s.blob("leaf", at, Vector3(1.35, 1.0, 1.3) * (1.0 if k < 3 else 1.12), 0, 0.1, sd * 3 + k, DARK, LIGHT, 0.5, a)

static func _bush(s: Shape, i: int) -> void:   # lobes stacked on each other: angle, out, height, radius
	var lobes: Array = [[[0.0, 0.26, 0.2, 0.36], [2.2, 0.24, 0.24, 0.34], [4.2, 0.24, 0.16, 0.33], [1.0, 0.06, 0.52, 0.37]],
		[[0.5, 0.24, 0.17, 0.35], [2.6, 0.26, 0.24, 0.38], [4.6, 0.2, 0.2, 0.33], [3.4, 0.1, 0.55, 0.34], [0.2, 0.13, 0.72, 0.29]],
		[[0.2, 0.3, 0.12, 0.3], [2.4, 0.26, 0.2, 0.36], [4.4, 0.3, 0.13, 0.28]]][i]
	for k in lobes.size():
		var q: Array = lobes[k]
		s.blob("leaf", _on(q[0], q[1], q[2]), Vector3(1.05, 0.88, 1.0) * float(q[3]), 0 if q[3] < 0.3 else 1, 0.12, i * 9 + k, DARK, LIGHT, 0.6, q[0])

static func _tuft(s: Shape, i: int) -> void:   # solid blades, a bent wedge each, seen from both sides
	s.alpha = SHORT
	var n: int = [6, 5, 7][i]
	for k in n:
		var a := k * TAU / n + lerpf(-0.4, 0.4, Shape.h1(k, i))
		var h := lerpf(0.17, 0.33, Shape.h1(k, i + 7))
		var p := _on(a, 0.045, 0.0)
		var side := _on(a + PI * 0.5, 0.034, 0.0)
		var knee := p + _on(a, h * 0.22, h * 0.6)
		var tip := p + _on(a, h * 0.62, h)
		var c := Color(1.05, 1.08, 0.9).lerp(Color(1.75, 1.6, 1.05), Shape.h1(k, i + 3))
		for from: Vector3 in [p + _on(a, -3.0, -1.0), p + _on(a, 3.0, 0.4)]:
			s.quad("leaf", p - side, p + side, knee + side * 0.8, knee - side * 0.8, from, c * 0.85)
			s.tri("leaf", knee - side * 0.8, knee + side * 0.8, tip, from, c * 1.15)
	s.lit_from_above()
