# Catalogue module "kitchen" (see catalog.gd): the ribbed black kitchen (pictures/Kitchen.PNG), its key, trash bags and
# the wheelie bin. Base units are 0.6 deep with the worktop at 0.9 m; wall items have their back at z = 0.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const ItemGet = preload("res://scripts/jobs/item_get.gd")
const KEY_LINES := ["It smells like garlic and responsibility.", "Whoever holds it does the dishes. Allegedly.",
	"Nico has been looking for this since August.", "It opens exactly one door. Still counts.",
	"Slightly sticky. Do not ask.", "With great snack access comes great responsibility."]
const SHADER = preload("res://shaders/psx.gdshader")
const WHITE := Color.WHITE

const ITEMS := {
	"kitchen_drawers": {"name": "Kitchen drawer unit", "size": Vector3(0.6, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_door_unit": {"name": "Kitchen base cupboard", "size": Vector3(0.45, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_sink": {"name": "Kitchen sink (trash bags)", "size": Vector3(1.0, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_dishwasher": {"name": "Dishwasher", "size": Vector3(0.6, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_oven": {"name": "Oven with glass hob", "size": Vector3(0.6, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_hob": {"name": "Hob over drawers", "size": Vector3(0.6, 0.9, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_tall": {"name": "Tall kitchen cupboard", "size": Vector3(0.6, 2.3, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_tall_oven": {"name": "Tall unit with oven", "size": Vector3(0.6, 2.3, 0.6), "colorable": false, "color": WHITE, "solid": true},
	"kitchen_wall_cupboard": {"name": "Kitchen wall cupboard", "size": Vector3(0.6, 0.77, 0.35), "colorable": false, "color": WHITE, "solid": true, "wall": true, "wall_y": 1.53},
	"kitchen_extractor": {"name": "Extractor panel", "size": Vector3(0.6, 0.16, 0.4), "colorable": false, "color": WHITE, "solid": false, "wall": true, "wall_y": 1.38},
	"kitchen_hood": {"name": "Slanted hood", "size": Vector3(0.6, 0.85, 0.45), "colorable": false, "color": WHITE, "solid": false, "wall": true, "wall_y": 1.45},
	"kitchen_pots": {"name": "Shelf with steel pots", "size": Vector3(0.9, 0.14, 0.1), "colorable": false, "color": WHITE, "solid": false, "wall": true, "wall_y": 0.8},
	"kitchen_knives": {"name": "Knife block", "size": Vector3(0.14, 0.34, 0.2), "colorable": false, "color": WHITE, "solid": false},
	"kitchen_key": {"name": "Kitchen key", "size": Vector3(0.1, 0.03, 0.1), "colorable": false, "color": WHITE, "solid": false},
	"trash_bag": {"name": "Trash bag (folded)", "size": Vector3(0.22, 0.04, 0.18), "colorable": false, "color": WHITE, "solid": false},
	"trash_bag_full": {"name": "Trash bag (full)", "size": Vector3(0.36, 0.45, 0.36), "colorable": false, "color": WHITE, "solid": false},
	"wheelie_bin": {"name": "Wheelie bin", "size": Vector3(0.6, 1.08, 0.74), "colorable": false, "color": WHITE, "solid": true},
}

# name -> [colour, noise]
const COLOURS := {
	"rib": [Color(0.105, 0.1, 0.105), 0.12], "gap": [Color(0.022, 0.02, 0.022), 0.0], "black": [Color(0.035, 0.035, 0.042), 0.05],
	"top": [Color(0.86, 0.86, 0.83), 0.025], "side": [Color(0.55, 0.55, 0.54), 0.03], "steel": [Color(0.66, 0.68, 0.7), 0.1],
	"steel_dark": [Color(0.36, 0.38, 0.4), 0.1], "plinth": [Color(0.62, 0.6, 0.54), 0.04], "inside": [Color(0.46, 0.4, 0.32), 0.08],
	"green": [Color(0.4, 0.82, 0.12), 0.15], "bag": [Color(0.07, 0.07, 0.085), 0.55], "bin": [Color(0.17, 0.19, 0.2), 0.08],
	"wood": [Color(0.78, 0.6, 0.34), 0.12], "red": [Color(0.85, 0.1, 0.08), 0.05], "brass": [Color(0.9, 0.72, 0.25), 0.1],
	"blue": [Color(0.15, 0.35, 0.75), 0.05],
}

static var _cache := {}

# Flat painted material; "rib" adds the horizontal grooves of the cupboard fronts (world space, one every 9 cm).
static func _m(name: String) -> ShaderMaterial:
	if not _cache.has(name):
		var c: Color = COLOURS[name][0]
		var noise: float = COLOURS[name][1]
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		for y in 64:
			for x in 64:
				var px := c * (1.0 + rng.randf_range(-noise, noise))
				if name == "rib" and y % 8 < 2:
					px = Color(0.012, 0.012, 0.012) if y % 8 == 0 else Color(0.21, 0.2, 0.2)
				px.a = 1.0
				img.set_pixel(x, y, px)
		img.generate_mipmaps()
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("tex", ImageTexture.create_from_image(img))
		m.set_shader_parameter("density", 1.4)
		m.set_shader_parameter("tint", Vector3.ONE)
		m.set_shader_parameter("exact_depth", true)
		_cache[name] = m
	return _cache[name]

static func _b(p: Prop, a: Vector3, b: Vector3, mat: String, parent: Node3D = null) -> MeshInstance3D:
	var mi := p.box(a, b, "dark", WHITE, false, parent)
	mi.material_override = _m(mat)
	return mi

# Cylinder from a to b.
static func _rod(p: Prop, a: Vector3, b: Vector3, r: float, mat: String, sides := 6, r_top := -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = a.distance_to(b)
	cm.radial_segments = sides
	cm.rings = 0
	var up := (b - a).normalized()
	var basis := Basis() if absf(up.y) > 0.999 else Basis(Vector3.UP.cross(up).normalized(), Vector3.UP.angle_to(up))
	var mi := p.mesh(cm, "dark", WHITE, Transform3D(basis, (a + b) * 0.5))
	mi.material_override = _m(mat)
	return mi

# Recessed cup handle with a metal lip, centred at (x, y) on a front whose face is at z.
static func _handle(p: Prop, x: float, y: float, z: float, parent: Node3D = null) -> void:
	_b(p, Vector3(x - 0.065, y - 0.026, z - 0.008), Vector3(x + 0.065, y + 0.026, z + 0.008), "black", parent)
	_b(p, Vector3(x - 0.045, y + 0.004, z + 0.004), Vector3(x + 0.045, y + 0.018, z + 0.014), "steel_dark", parent)

# Ribbed front panel (door or drawer) over x0..x1, y0..y1 with its handle.
static func _front(p: Prop, x0: float, x1: float, y0: float, y1: float, handle_y: float, parent: Node3D = null) -> void:
	_b(p, Vector3(x0 + 0.004, y0 + 0.004, 0.255), Vector3(x1 - 0.004, y1 - 0.004, 0.29), "rib", parent)
	_handle(p, (x0 + x1) * 0.5, handle_y, 0.29, parent)

static func _plinth(p: Prop, w: float) -> void:
	_b(p, Vector3(-w * 0.5 - 0.002, 0, -0.3), Vector3(w * 0.5 + 0.002, 0.1, 0.235), "plinth")

static func _worktop(p: Prop, w: float) -> void:   # laps 4 mm over its neighbours (same material: seamless)
	_b(p, Vector3(-w * 0.5 - 0.004, 0.86, -0.3), Vector3(w * 0.5 + 0.004, 0.9, 0.31), "top")

static func _base(p: Prop, w: float) -> void:
	_plinth(p, w)
	_b(p, Vector3(-w * 0.5, 0.09, -0.29), Vector3(w * 0.5, 0.87, 0.265), "gap")
	_worktop(p, w)
	p.add_collider(Vector3(0, 0.45, 0), Vector3(w, 0.9, 0.6))

static func _drawers(p: Prop, w: float) -> void:
	_base(p, w)
	var h := w * 0.5
	for d: Array in [[0.1, 0.4], [0.4, 0.57], [0.57, 0.715], [0.715, 0.86]]:
		_front(p, -h, h, d[0], d[1], d[1] - 0.07)

static func _hob(p: Prop) -> void:
	_b(p, Vector3(-0.28, 0.89, -0.23), Vector3(0.28, 0.908, 0.26), "black")
	for c: Array in [[-0.13, -0.09, 0.085], [0.14, -0.1, 0.07], [-0.13, 0.13, 0.07], [0.13, 0.12, 0.095]]:
		var r: float = c[2]
		_rod(p, Vector3(c[0], 0.903, c[1]), Vector3(c[0], 0.9095, c[1]), r, "steel_dark", 10)
		_rod(p, Vector3(c[0], 0.903, c[1]), Vector3(c[0], 0.9105, c[1]), r - 0.012, "black", 10)

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := w * 0.5
	match type:
		"kitchen_drawers":
			_drawers(p, w)
		"kitchen_hob":
			_drawers(p, w)
			_hob(p)
		"kitchen_door_unit":
			_base(p, w)
			_front(p, -h, h, 0.1, 0.715, 0.65)
			_front(p, -h, h, 0.715, 0.86, 0.79)
		"kitchen_sink":
			_sink(p)
		"kitchen_dishwasher":
			_base(p, w)
			_front(p, -h, h, 0.1, 0.72, 0.66)
			_b(p, Vector3(-h + 0.004, 0.724, 0.255), Vector3(h - 0.004, 0.856, 0.292), "black")
			for x: float in [-0.19, -0.1]:
				_rod(p, Vector3(x, 0.79, 0.29), Vector3(x, 0.79, 0.315), 0.024, "steel_dark", 8)
			_b(p, Vector3(0.0, 0.775, 0.288), Vector3(0.22, 0.805, 0.298), "steel_dark")
		"kitchen_oven":
			_base(p, w)
			_front(p, -h, h, 0.1, 0.27, 0.2)
			_b(p, Vector3(-h + 0.006, 0.27, 0.255), Vector3(h - 0.006, 0.7, 0.296), "black")
			_b(p, Vector3(-h + 0.006, 0.27, 0.262), Vector3(h - 0.006, 0.305, 0.3), "steel")
			_b(p, Vector3(-h + 0.006, 0.705, 0.255), Vector3(h - 0.006, 0.856, 0.298), "steel")
			_b(p, Vector3(-0.055, 0.75, 0.29), Vector3(0.055, 0.815, 0.301), "black")
			for x: float in [-0.21, -0.13, 0.13, 0.21]:
				_rod(p, Vector3(x, 0.78, 0.29), Vector3(x, 0.78, 0.322), 0.022, "steel_dark", 8)
			_rod(p, Vector3(-0.26, 0.655, 0.33), Vector3(0.26, 0.655, 0.33), 0.013, "steel")
			for x: float in [-0.23, 0.23]:
				_rod(p, Vector3(x, 0.655, 0.29), Vector3(x, 0.655, 0.33), 0.009, "steel")
			_b(p, Vector3(0.14, 0.46, 0.29), Vector3(0.23, 0.6, 0.299), "top")   # energy label
			_b(p, Vector3(0.155, 0.53, 0.297), Vector3(0.205, 0.545, 0.301), "green")
			_b(p, Vector3(0.155, 0.505, 0.297), Vector3(0.225, 0.52, 0.301), "brass")
			_hob(p)
		"kitchen_tall":
			_plinth(p, w)
			_b(p, Vector3(-h, 0.09, -0.29), Vector3(h, p.size.y, 0.265), "gap")
			_front(p, -h, h, 0.1, 1.24, 1.15)
			_front(p, -h, h, 1.24, p.size.y, 1.33)
			p.add_collider(Vector3(0, p.size.y * 0.5, 0), Vector3(w, p.size.y, 0.6))
		"kitchen_tall_oven":
			_tall_oven(p, w)
		"kitchen_wall_cupboard":
			_b(p, Vector3(-h, 0, 0), Vector3(h, p.size.y, 0.33), "gap")
			_b(p, Vector3(-h + 0.004, 0.004, 0.32), Vector3(h - 0.004, p.size.y - 0.004, 0.352), "rib")
			_handle(p, 0, 0.09, 0.352)
			_b(p, Vector3(h - 0.012, -0.004, 0), Vector3(h + 0.003, p.size.y + 0.004, 0.322), "side")
			p.add_collider(Vector3(0, p.size.y * 0.5, 0.175), Vector3(w, p.size.y, 0.35))
		"kitchen_extractor":
			_b(p, Vector3(-h, 0.035, 0), Vector3(h, p.size.y + 0.004, 0.36), "side")
			_b(p, Vector3(-h - 0.002, 0, 0), Vector3(h + 0.002, 0.04, 0.4), "black")
			_b(p, Vector3(-0.24, 0.055, 0.35), Vector3(0.24, 0.135, 0.372), "steel")
			for i in 5:
				var x := -0.06 + i * 0.055
				_b(p, Vector3(x, 0.075, 0.365), Vector3(x + 0.03, 0.115, 0.38), "black")
		"kitchen_hood":
			_hood(p)
		"kitchen_pots":
			_b(p, Vector3(-h, 0, 0), Vector3(h, 0.018, 0.1), "steel")
			for i in 4:
				var x := -0.33 + i * 0.22
				_rod(p, Vector3(x, 0.012, 0.055), Vector3(x, 0.115, 0.055), 0.036, "steel", 8)
				_rod(p, Vector3(x, 0.11, 0.055), Vector3(x, 0.125, 0.055), 0.041, "steel_dark", 8)
				_rod(p, Vector3(x, 0.12, 0.055), Vector3(x, 0.14, 0.055), 0.012, "black")
		"kitchen_knives":
			var block := _b(p, Vector3(-0.065, 0.0, -0.07), Vector3(0.065, 0.23, 0.06), "wood")
			block.rotation.x = -0.18
			block.position.y += 0.012
			for i in 6:
				var x := -0.045 + (i % 3) * 0.045
				var z := -0.055 + (i / 3) * 0.055
				_rod(p, Vector3(x, 0.21, z), Vector3(x, 0.33 - (i / 3) * 0.025, z - 0.035), 0.013, "black", 5)
		"kitchen_key":
			_key(p)
		"trash_bag":
			_b(p, Vector3(-0.11, 0, -0.09), Vector3(0.11, 0.022, 0.09), "bag")
			_b(p, Vector3(-0.1, 0.018, -0.08), Vector3(0.095, 0.035, 0.015), "bag").rotation.y = 0.07
			_b(p, Vector3(-0.09, 0.03, -0.06), Vector3(0.085, 0.042, -0.005), "bag").rotation.y = -0.05
		"trash_bag_full":
			_rod(p, Vector3(0, 0.0, 0), Vector3(0, 0.08, 0), 0.13, "bag", 7, 0.18)
			_rod(p, Vector3(0, 0.08, 0), Vector3(0, 0.23, 0), 0.18, "bag", 7, 0.165)
			_rod(p, Vector3(0, 0.23, 0), Vector3(0, 0.37, 0), 0.165, "bag", 7, 0.035)
			_rod(p, Vector3(0, 0.355, 0), Vector3(0, 0.4, 0), 0.04, "black", 7)   # the knot
			for s: float in [-1.0, 1.0]:
				_rod(p, Vector3(0, 0.39, 0), Vector3(s * 0.085, 0.45, 0.02 * s), 0.028, "bag", 4, 0.006)
		"wheelie_bin":
			_bin(p)

static func _sink(p: Prop) -> void:
	_plinth(p, 1.0)
	_worktop(p, 1.0)
	p.add_collider(Vector3(0, 0.45, 0), Vector3(1.0, 0.9, 0.6))
	# closed half
	_b(p, Vector3(-0.5, 0.09, -0.29), Vector3(0.0, 0.87, 0.265), "gap")
	_front(p, -0.5, 0.0, 0.1, 0.86, 0.79)
	# open half: a real hollow cabinet with the trash bags
	_b(p, Vector3(-0.01, 0.09, -0.29), Vector3(0.5, 0.115, 0.265), "inside")   # floor
	_b(p, Vector3(-0.01, 0.1, -0.29), Vector3(0.5, 0.87, -0.265), "inside")    # back
	_b(p, Vector3(0.478, 0.1, -0.28), Vector3(0.5, 0.87, 0.255), "inside")     # end wall
	_b(p, Vector3(-0.005, 0.1, -0.28), Vector3(0.018, 0.87, 0.26), "inside")   # divider
	_b(p, Vector3(0.0, 0.45, -0.28), Vector3(0.49, 0.47, 0.12), "inside")      # shelf
	_rod(p, Vector3(0.07, 0.51, 0.04), Vector3(0.3, 0.51, 0.04), 0.045, "bag", 8)   # roll of bags
	_rod(p, Vector3(0.062, 0.51, 0.04), Vector3(0.308, 0.51, 0.04), 0.016, "top", 6)
	_b(p, Vector3(0.33, 0.465, -0.06), Vector3(0.45, 0.58, 0.09), "blue")           # box of bags
	_b(p, Vector3(0.345, 0.5, 0.082), Vector3(0.435, 0.545, 0.094), "top")
	_rod(p, Vector3(0.14, 0.11, 0.0), Vector3(0.14, 0.33, 0.0), 0.05, "green", 8)   # cleaner bottles
	_rod(p, Vector3(0.14, 0.32, 0.0), Vector3(0.14, 0.38, 0.0), 0.018, "top")
	_rod(p, Vector3(0.3, 0.11, -0.08), Vector3(0.3, 0.3, -0.08), 0.055, "blue", 8)
	var c := TrashCupboard.new()
	c.position = Vector3(0.496, 0, 0.272)
	p.root.add_child(c)
	_b(p, Vector3(-0.492, 0.104, -0.017), Vector3(0.0, 0.856, 0.018), "rib", c.leaf)
	_handle(p, -0.25, 0.79, 0.018, c.leaf)
	# double round sink with a tall curved tap, green cloth
	for x: float in [-0.23, 0.2]:
		_rod(p, Vector3(x, 0.89, 0.03), Vector3(x, 0.912, 0.03), 0.195, "steel", 12)
		_rod(p, Vector3(x, 0.89, 0.03), Vector3(x, 0.915, 0.03), 0.16, "steel_dark", 12)
		_rod(p, Vector3(x, 0.89, 0.03), Vector3(x, 0.917, 0.03), 0.025, "black", 8)
	var path := [Vector3(-0.02, 0.89, -0.23), Vector3(-0.02, 1.17, -0.23), Vector3(-0.02, 1.25, -0.19),
		Vector3(-0.02, 1.27, -0.12), Vector3(-0.02, 1.24, -0.05), Vector3(-0.02, 1.16, -0.03)]
	for i in path.size() - 1:
		_rod(p, path[i], path[i + 1] + (path[i + 1] - path[i]).normalized() * 0.01, 0.016, "steel")
	_rod(p, Vector3(-0.02, 0.89, -0.23), Vector3(-0.02, 0.98, -0.23), 0.028, "steel", 8)
	_rod(p, Vector3(-0.02, 0.96, -0.23), Vector3(0.07, 0.99, -0.23), 0.01, "steel")
	_b(p, Vector3(0.3, 0.895, -0.27), Vector3(0.46, 0.918, -0.17), "green").rotation.y = 0.25

static func _tall_oven(p: Prop, w: float) -> void:
	var h := w * 0.5
	_plinth(p, w)
	_b(p, Vector3(-h, 0.09, -0.29), Vector3(h, p.size.y, 0.265), "gap")
	for d: Array in [[0.1, 0.45], [0.45, 0.7], [0.7, 0.9]]:
		_front(p, -h, h, d[0], d[1], d[1] - 0.07)
	_front(p, -h, h, 0.9, 1.04, 0.97)
	_front(p, -h, h, 1.68, p.size.y, 1.77)
	_b(p, Vector3(-h + 0.006, 1.044, 0.255), Vector3(h - 0.006, 1.676, 0.294), "steel")
	_b(p, Vector3(-0.25, 1.07, 0.28), Vector3(0.25, 1.49, 0.299), "black")
	_b(p, Vector3(-0.27, 1.53, 0.28), Vector3(0.27, 1.65, 0.298), "black")
	for x: float in [-0.19, -0.11, 0.11, 0.19]:
		_rod(p, Vector3(x, 1.59, 0.29), Vector3(x, 1.59, 0.318), 0.022, "steel", 8)
	_rod(p, Vector3(-0.23, 1.45, 0.33), Vector3(0.23, 1.45, 0.33), 0.012, "steel")
	for x: float in [-0.2, 0.2]:
		_rod(p, Vector3(x, 1.45, 0.29), Vector3(x, 1.45, 0.33), 0.009, "steel")
	_b(p, Vector3(-h - 0.003, 0.094, -0.295), Vector3(-h + 0.012, p.size.y + 0.004, 0.258), "side")   # grey end panel
	p.add_collider(Vector3(0, p.size.y * 0.5, 0), Vector3(w, p.size.y, 0.6))

static func _hood(p: Prop) -> void:
	_b(p, Vector3(-0.29, 0.02, 0), Vector3(0.29, 0.5, 0.09), "side")
	_b(p, Vector3(-0.17, 0.48, 0), Vector3(0.17, 0.85, 0.22), "side")   # duct up to the ceiling
	var tilt := Node3D.new()
	tilt.position = Vector3(0, 0.0, 0.09)
	tilt.rotation.x = deg_to_rad(33.0)   # the top edge leans out over the hob
	p.root.add_child(tilt)
	_b(p, Vector3(-0.3, 0.0, -0.02), Vector3(0.3, 0.58, 0.02), "black", tilt)
	_b(p, Vector3(-0.22, 0.1, 0.012), Vector3(0.22, 0.48, 0.026), "steel", tilt)
	_b(p, Vector3(-0.2, 0.12, 0.02), Vector3(0.2, 0.46, 0.03), "steel_dark", tilt)

static func _key(p: Prop) -> void:
	# ring and key lying flat; a red tag hangs over the front edge of whatever it lies on (seen from below)
	for e: Array in [[-0.03, -0.045, 0.03, -0.03], [-0.03, 0.0, 0.03, 0.015], [-0.035, -0.04, -0.02, 0.01], [0.02, -0.04, 0.035, 0.01]]:
		_b(p, Vector3(e[0], 0.0, e[1]), Vector3(e[2], 0.012, e[3]), "steel")
	_b(p, Vector3(0.028, 0.001, -0.022), Vector3(0.13, 0.013, -0.006), "brass")
	for x: float in [0.085, 0.108]:
		_b(p, Vector3(x, 0.002, -0.01), Vector3(x + 0.014, 0.012, 0.012), "brass")
	_b(p, Vector3(-0.012, 0.0, 0.01), Vector3(0.012, 0.013, 0.07), "red")
	var tag := _b(p, Vector3(-0.042, -0.115, 0.056), Vector3(0.042, 0.013, 0.072), "red")
	var label := _b(p, Vector3(-0.026, -0.085, 0.066), Vector3(0.026, -0.055, 0.075), "top")
	# held up in item_get.gd: the tag unfolds into the plane of the key, the key stands up with the tag dangling
	var hinge := Vector3(0, 0, 0.064)
	for mi: MeshInstance3D in [tag, label]:   # and shrinks towards the hinge: the key is the star, not its tag
		mi.set_meta("item_get_xf", Transform3D(Basis().scaled(Vector3.ONE * 0.45), hinge) * Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3.ZERO) * Transform3D(Basis(), -hinge))
	p.root.set_meta("item_get_basis", Basis(Vector3.BACK, deg_to_rad(72.0)) * Basis(Vector3.RIGHT, PI / 2))
	p.root.set_meta("item_get_grip", Vector3(-0.026, 0.006, -0.012))   # the bottom of the ring
	var key := KitchenKey.new()
	p.root.add_child(key)

static func _bin(p: Prop) -> void:
	_b(p, Vector3(-0.24, 0.06, -0.28), Vector3(0.24, 0.5, 0.29), "bin")
	_b(p, Vector3(-0.27, 0.48, -0.31), Vector3(0.27, 0.98, 0.32), "bin")
	_b(p, Vector3(-0.29, 0.95, -0.33), Vector3(0.29, 1.0, 0.34), "black")    # rim
	_b(p, Vector3(-0.3, 0.995, -0.35), Vector3(0.3, 1.045, 0.36), "bin")     # lid
	_b(p, Vector3(-0.24, 1.03, -0.28), Vector3(0.24, 1.075, 0.3), "bin")
	_rod(p, Vector3(-0.27, 1.02, -0.375), Vector3(0.27, 1.02, -0.375), 0.018, "black")   # push handle
	for s: float in [-1.0, 1.0]:
		_rod(p, Vector3(s * 0.21, 0.09, -0.28), Vector3(s * 0.29, 0.09, -0.28), 0.09, "black", 10)
		_b(p, Vector3(s * 0.2 - 0.02, 0.0, 0.2), Vector3(s * 0.2 + 0.02, 0.08, 0.26), "black")
	_b(p, Vector3(-0.11, 0.7, 0.31), Vector3(0.11, 0.82, 0.326), "side")   # label
	p.add_collider(Vector3(0, 0.54, 0), Vector3(0.6, 1.08, 0.74))

static func _flash(tree: SceneTree, text: String) -> void:
	if tree != null:
		Net.flash(Net.who(), text, 2.5)

# Hotspot on the key. The prop stays for good: shown while jobs.key_at is "fridge"; the same spot takes the key and,
# while the player has it, puts it back. Big enough to win over the fridge's own "Take a beer" spot behind it.
class KitchenKey extends Node3D:
	const Kit = preload("res://scripts/props/kitchen.gd")
	const Spot = preload("res://scripts/jobs/hotspot.gd")
	const Garage = preload("res://scripts/garage.gd")
	var _spot: Area3D
	var _at := "fridge"

	func _init() -> void:
		_spot = Spot.make(self, Vector3(0.76, 0.38, 0.3), Vector3(0, 0.02, 0.06), _use, "Take the kitchen key")

	func _jobs() -> Node:
		return get_tree().get_first_node_in_group("jobs")

	func _ready() -> void:
		add_to_group("kitchen_key")
		Net.friend_left.connect(func(peer: int, _name: String) -> void:   # the key is not gone with them
			var jobs := _jobs()
			if Net.is_host() and jobs != null and jobs.key_at == "player" and jobs.key_player == peer:
				jobs.move_key("fridge"))

	func _use() -> void:
		var jobs := _jobs()
		if jobs == null:
			return
		var who := Net.who()
		if jobs.key_at == "fridge":
			jobs.move_key("player")   # booked at once: nobody else can take it during the show
			if Net.is_local(who):
				Kit.ItemGet.show(get_tree(), get_parent(), "KITCHEN KEY", Kit.KEY_LINES)
			else:
				Garage.tell(get_tree(), "key", [Net.id_of(who)])
		elif jobs.key_at == "player":
			if Net.running and jobs.key_player != Net.id_of(who):
				for p: Node in Net.players():
					if Net.id_of(p) == jobs.key_player:
						Kit._flash(get_tree(), "%s has the kitchen key" % Net.name_of(p))
				return
			jobs.move_key("fridge")
			if Net.is_local(who):
				Kit.ItemGet.put_back(get_tree())
			else:
				Garage.tell(get_tree(), "key_back", [Net.id_of(who)])
			Kit._flash(get_tree(), "The key is back on the fridge")

	func _process(_dt: float) -> void:
		var jobs := _jobs()
		if jobs == null or str(jobs.key_at) == _at or not get_parent().is_in_group("furniture"):
			return
		_at = jobs.key_at
		for n: Node in get_parent().get_children():
			if n is MeshInstance3D:
				n.visible = _at == "fridge"
		_spot.set("hint", "Put the kitchen key back" if _at == "player" else "Take the kitchen key")
		_spot.collision_layer = Spot.LAYER if _at in ["fridge", "player"] and not Net.client() else 0

# The cupboard under the sink (group "trash_cupboard"): E opens it, E again hands out a trash bag.
class TrashCupboard extends Node3D:
	const Kit = preload("res://scripts/props/kitchen.gd")
	const Spot = preload("res://scripts/jobs/hotspot.gd")
	var open := false
	var leaf := Node3D.new()   # hinged at this node, extends toward -x
	var _spot: Area3D
	var _t := 0.0

	func _init() -> void:
		add_to_group("trash_cupboard")
		add_child(leaf)
		_spot = Spot.make(self, Vector3(0.48, 0.74, 0.05), Vector3(-0.246, 0.48, 0.065), interact_cupboard, "Open the cupboard")

	func interact_cupboard() -> void:
		var pl := Net.who()
		if not open:
			_set_open(true)
			return
		if pl == null:
			return
		if pl.held != null and is_instance_valid(pl.held):
			if str(pl.held.get_meta("item", "")) != "trash_bag":
				Kit._flash(get_tree(), "Your hands are full")
				return
			_set_open(false)
			return
		var bag: Node3D = load("res://scripts/props/catalog.gd").make("trash_bag")
		bag.set_meta("item", "trash_bag")
		pl.hold(bag)
		_set_open(false)

	func _ready() -> void:
		Net.mirror.thing("trash_cupboard", self)

	func net_apply(d: Array) -> void:
		open = d[0]

	func _set_open(on: bool) -> void:
		open = on
		_spot.set("hint", "Take a trash bag" if on else "Open the cupboard")
		Net.mirror.push("trash_cupboard", [on])

	func _process(dt: float) -> void:
		var goal := 1.0 if open else 0.0
		if _t != goal:
			_t = move_toward(_t, goal, dt / 0.35)
			leaf.rotation.y = deg_to_rad(105.0) * smoothstep(0.0, 1.0, _t)
