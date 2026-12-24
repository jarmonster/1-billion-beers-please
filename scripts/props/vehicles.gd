# Vehicles. police_car: police_cars/beater.gd, a worn-out 80s saloon, fictional livery, front +z. The root has a child "Flasher"
# (set `on` for the blue lights and headlights, roll(metres) turns the wheels, set_door(0..1) opens the rear door).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")
const Beater = preload("res://scripts/props/police_cars/beater.gd")

const ITEMS := {
	"police_car": {"name": "Police car", "size": Vector3(1.9, 1.64, 4.7), "colorable": false, "color": Color.WHITE, "solid": true},
	"ambulance": {"name": "Ambulance", "size": Vector3(2.15, 2.7, 5.3), "colorable": false, "color": Color.WHITE, "solid": true},
}

const WHEEL_R := 0.33

class Flasher extends Node:
	var on := true
	var lamps: Array[StandardMaterial3D] = []   # light bar: left, right
	var lights: Array[OmniLight3D] = []
	var head: SpotLight3D
	var head_mat: StandardMaterial3D
	var wheels: Array[Node3D] = []
	var door: Node3D                             # police car
	var doors: Array[Node3D] = []               # ambulance: DoorL, DoorR
	var cabin: OmniLight3D                      # ambulance: light in the back, on while a door is open
	var _t := 0.0

	func _process(dt: float) -> void:
		_t += dt
		var phase := int(_t * 7.0) % 4   # left, left-off, right, right-off
		for i in 2:
			var lit := on and phase == i * 2
			lamps[i].albedo_color = Color(0.25, 0.5, 1.0) if lit else Color(0.03, 0.07, 0.25)
			lights[i].visible = lit
		head.visible = on
		head_mat.albedo_color = Color(1.0, 0.95, 0.75) if on else Color(0.55, 0.55, 0.5)

	func roll(metres: float) -> void:
		for w in wheels:
			w.rotate_x(metres / WHEEL_R)

	func set_door(k: float) -> void:
		if door:
			door.rotation.y = 1.15 * k
		for i in doors.size():   # ambulance: DoorL (+x) swings negative, DoorR positive
			doors[i].rotation.y = (-1.9 if i == 0 else 1.9) * k
		if cabin:
			cabin.visible = k > 0.01

static func build(type: String, p: Prop) -> void:
	if type == "ambulance":
		_ambulance(p)
		return
	Beater.build(p)

static func _lit(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

static func _block(parent: Node3D, at: Vector3, size: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)

# Ambulance (Rettungswagen style box van, fictional). Same origin, nose (+z), wheels and "Flasher" as the police car.
# Hollow back: floor top at y 0.55, x +-1.0, z -2.62..0.85, roof inside 2.42. Doors "DoorL" (+x) / "DoorR" (-x) hinged
# at x +-0.99, z -2.66, closed at rotation.y 0; open: DoorL negative, DoorR positive (Flasher.set_door(0..1) does both).
static func _ambulance(p: Prop) -> void:
	var white := Color(0.92, 0.93, 0.95)
	var black := Color(0.06, 0.06, 0.07).srgb_to_linear()
	var glass := Color(0.12, 0.17, 0.24).srgb_to_linear()
	var grey := Color(0.55, 0.57, 0.6).srgb_to_linear()
	var w := Prop.mat("trim", white)
	var k := Prop.mat("trim", black)
	var gl := Prop.mat("trim", glass)
	var gr := Prop.mat("trim", grey)
	var inner := _lit(Color(0.5, 0.55, 0.58))
	var floor_m := _lit(Color(0.2, 0.24, 0.28))
	var neon := _lit(Color(0.9, 0.22, 0.05))
	var yellow := _lit(Color(0.86, 0.76, 0.06))
	var blue := _lit(Color(0.05, 0.22, 0.7))
	var red := _lit(Color(0.75, 0.05, 0.03))
	var f := Flasher.new()
	f.name = "Flasher"
	var b := {}   # material -> Merge

	# patient box: floor, chassis, walls, front wall, roof, rear frame
	_add(b, floor_m, Vector3(-1.0, 0.5, -2.62), Vector3(1.0, 0.55, 0.85))
	_add(b, k, Vector3(-0.8, 0.26, -2.5), Vector3(0.8, 0.5, 2.3))   # chassis
	for sx: float in [-1.0, 1.0]:
		_add(b, w, Vector3(sx * 1.01, 0.5, -2.62), Vector3(sx * 1.06, 2.45, 0.92))
		_add(b, inner, Vector3(sx * 0.995, 0.55, -2.6), Vector3(sx * 1.01, 2.42, 0.86))
		_add(b, w, Vector3(sx * 0.98, 0.5, -2.66), Vector3(sx * 1.06, 2.45, -2.6))   # rear posts
		# skirt below the box, open at the rear wheel
		_add(b, w, Vector3(sx * 0.98, 0.34, -2.62), Vector3(sx * 1.05, 0.52, -2.03))
		_add(b, w, Vector3(sx * 0.98, 0.34, -1.17), Vector3(sx * 1.05, 0.52, 0.92))
		_add(b, w, Vector3(sx * 0.9, 0.67, -2.03), Vector3(sx * 1.0, 0.75, -1.17))   # wheel well inside
		# neon band and checks
		_add(b, neon, Vector3(sx * 1.06, 1.08, -2.66), Vector3(sx * 1.072, 1.46, 0.92))
		_add(b, neon, Vector3(sx * 1.01, 0.92, 0.92), Vector3(sx * 1.022, 1.2, 2.25))
		for i in 12:
			var z := -2.62 + 0.295 * i
			_add(b, yellow if i % 2 == 0 else neon, Vector3(sx * 1.06, 0.8, z), Vector3(sx * 1.074, 0.94, z + 0.295))
			_add(b, neon if i % 2 == 0 else yellow, Vector3(sx * 1.06, 0.94, z), Vector3(sx * 1.074, 1.08, z + 0.295))
		for i in 4:
			var z := 0.92 + 0.33 * i
			_add(b, yellow if i % 2 == 0 else neon, Vector3(sx * 1.01, 0.72, z), Vector3(sx * 1.024, 0.92, z + 0.33))
		# side window of the box, star of life
		_add(b, gl, Vector3(sx * 1.06, 1.68, 0.1), Vector3(sx * 1.068, 2.12, 0.65))
		_star(b, blue, Vector3(sx * 1.07, 1.9, -1.95), Basis(Vector3.UP, sx * PI * 0.5), 0.62)
		# mirrors
		_add(b, k, Vector3(sx * 1.0, 1.3, 1.9), Vector3(sx * 1.16, 1.62, 2.02))
	_add(b, w, Vector3(-1.06, 0.5, 0.85), Vector3(1.06, 2.45, 0.92))
	_add(b, inner, Vector3(-1.0, 0.55, 0.835), Vector3(1.0, 2.42, 0.85))
	_add(b, w, Vector3(-1.06, 2.42, -2.66), Vector3(1.06, 2.52, 0.92))
	_add(b, inner, Vector3(-1.0, 2.405, -2.6), Vector3(1.0, 2.42, 0.85))
	_add(b, w, Vector3(-0.98, 2.3, -2.66), Vector3(0.98, 2.45, -2.6))   # header
	_add(b, k, Vector3(-1.0, 0.28, -2.74), Vector3(1.0, 0.46, -2.6))    # step bumper
	for sx: float in [-1.0, 1.0]:
		_add(b, red, Vector3(sx * 0.74, 0.34, -2.755), Vector3(sx * 0.96, 0.44, -2.74))
	# inside: bench, wall cupboard, monitor
	_add(b, k, Vector3(-0.98, 0.55, -1.9), Vector3(-0.68, 0.9, -0.3))
	_add(b, blue, Vector3(-0.98, 0.9, -1.9), Vector3(-0.66, 0.98, -0.3))
	_add(b, gr, Vector3(0.72, 1.55, -1.8), Vector3(0.99, 2.1, 0.8))
	_add(b, k, Vector3(0.705, 1.65, -0.4), Vector3(0.72, 1.98, 0.1))
	_add(b, yellow, Vector3(0.695, 1.79, -0.34), Vector3(0.705, 1.82, 0.04))
	_add(b, gr, Vector3(-0.7, 0.55, 0.45), Vector3(0.1, 1.35, 0.83))

	# cab: lower body, nose, windscreen and roof
	_add(b, w, Vector3(-1.01, 0.62, 0.92), Vector3(1.01, 1.25, 2.25))
	_add(b, w, Vector3(-1.01, 0.34, 0.92), Vector3(1.01, 0.62, 1.3))
	_add(b, w, Vector3(-0.98, 0.62, 2.25), Vector3(0.98, 1.08, 2.58))
	_add(b, w, Vector3(-1.01, 0.34, 2.19), Vector3(1.01, 0.62, 2.25))
	_add(b, k, Vector3(-1.02, 0.3, 2.3), Vector3(1.02, 0.58, 2.66))   # bumper
	_add(b, k, Vector3(-0.4, 0.68, 2.57), Vector3(0.4, 0.95, 2.59))   # grille
	_add(b, neon, Vector3(-0.98, 0.98, 2.575), Vector3(0.98, 1.07, 2.59))
	_add(b, w, Vector3(-0.24, 0.4, 2.66), Vector3(0.24, 0.52, 2.672))  # plate
	f.head_mat = _lit(Color(1.0, 0.95, 0.75))
	for sx: float in [-1.0, 1.0]:
		_block(p.root, Vector3(sx * 0.68, 0.82, 2.58), Vector3(0.34, 0.18, 0.05), f.head_mat)
	_wedge(b, gl, 0.95, 1.25, 1.98, 0.92, 2.24, 1.84)   # glass house
	_wedge(b, w, 0.97, 1.96, 2.08, 0.92, 1.87, 1.72)    # cab roof
	for sx: float in [-1.0, 1.0]:
		_add(b, w, Vector3(sx * 0.93, 1.25, 0.92), Vector3(sx * 0.965, 1.98, 1.04))
		_add(b, w, Vector3(sx * 0.93, 1.25, 1.62), Vector3(sx * 0.965, 1.98, 1.7))

	# rear doors
	for i in 2:
		var sx := 1.0 if i == 0 else -1.0
		var door := Node3D.new()
		door.name = "DoorL" if i == 0 else "DoorR"
		door.position = Vector3(sx * 0.99, 0.0, -2.66)
		p.root.add_child(door)
		f.doors.append(door)
		var d := {}
		_add(d, w, Vector3(0, 0.55, -0.045), Vector3(-sx * 0.985, 2.3, 0.0))
		_add(d, inner, Vector3(-sx * 0.04, 0.6, 0.0), Vector3(-sx * 0.945, 2.25, 0.012))
		_add(d, gl, Vector3(-sx * 0.2, 1.7, -0.052), Vector3(-sx * 0.8, 2.12, -0.045))
		_add(d, neon, Vector3(0, 1.08, -0.056), Vector3(-sx * 0.985, 1.46, -0.045))
		for j in 4:
			var x := j * 0.246
			_add(d, yellow if (j + i) % 2 == 0 else neon, Vector3(-sx * x, 0.8, -0.056), Vector3(-sx * (x + 0.246), 0.94, -0.045))
			_add(d, neon if (j + i) % 2 == 0 else yellow, Vector3(-sx * x, 0.94, -0.056), Vector3(-sx * (x + 0.246), 1.08, -0.045))
		_star(d, blue, Vector3(-sx * 0.5, 1.58, -0.052), Basis(Vector3.UP, PI), 0.24)
		_add(d, k, Vector3(-sx * 0.86, 1.48, -0.07), Vector3(-sx * 0.93, 1.64, -0.045))   # handle
		_flush(door, d)

	# wheels (rolled by the Flasher)
	for sx: float in [-1.0, 1.0]:
		for wz: float in [-1.6, 1.75]:
			var wh := Node3D.new()
			wh.name = "wheel_%d" % f.wheels.size()
			wh.position = Vector3(sx * 0.91, WHEEL_R, wz)
			p.root.add_child(wh)
			f.wheels.append(wh)
			for q: Array in [[WHEEL_R, 0.26, black], [0.19, 0.29, grey]]:
				var cm := CylinderMesh.new()
				cm.top_radius = q[0]
				cm.bottom_radius = q[0]
				cm.height = q[1]
				cm.radial_segments = 10
				cm.rings = 1
				p.mesh(cm, "trim", q[2], Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO), wh)
			p.box(Vector3(sx * 0.13, -0.15, -0.035), Vector3(sx * 0.162, 0.15, 0.035), "trim", black, false, wh)

	# blue lights: bar above the cab, two on the rear corners
	_add(b, k, Vector3(-0.8, 2.52, 0.55), Vector3(0.8, 2.56, 0.85))
	_add(b, w, Vector3(-0.12, 2.56, 0.57), Vector3(0.12, 2.66, 0.83))
	for i in 2:
		var x := -1.0 if i == 0 else 1.0
		var m := _lit(Color(0.03, 0.07, 0.25))
		f.lamps.append(m)
		_block(p.root, Vector3(x * 0.46, 2.62, 0.7), Vector3(0.66, 0.13, 0.26), m)
		_block(p.root, Vector3(x * 0.86, 2.58, -2.5), Vector3(0.24, 0.12, 0.24), m)
		var o := OmniLight3D.new()
		o.position = Vector3(x * 0.8, 2.95, 0.3)
		o.light_color = Color(0.15, 0.35, 1.0)
		o.light_energy = 3.0
		o.omni_range = 8.0
		p.root.add_child(o)
		f.lights.append(o)
	f.head = SpotLight3D.new()
	f.head.position = Vector3(0, 0.85, 2.75)
	f.head.rotation = Vector3(-0.12, PI, 0)
	f.head.spot_range = 9.0
	f.head.spot_angle = 35.0
	f.head.light_color = Color(1.0, 0.93, 0.75)
	f.head.light_energy = 2.0
	p.root.add_child(f.head)
	f.cabin = OmniLight3D.new()
	f.cabin.position = Vector3(0, 2.1, -1.3)
	f.cabin.light_color = Color(0.9, 0.95, 1.0)
	f.cabin.light_energy = 0.8
	f.cabin.omni_range = 3.0
	f.cabin.visible = false
	p.root.add_child(f.cabin)
	_flush(p.root, b)
	for sx: float in [-1.0, 1.0]:
		_text(p.root, "RETTUNGSDIENST", Vector3(sx * 1.08, 1.27, -0.75), sx * PI * 0.5, 0.0042)
		_text(p.root, "112", Vector3(sx * 1.03, 1.06, 1.45), sx * PI * 0.5, 0.0042)
	p.root.add_child(f)
	p.add_collider(Vector3(0, 0.4, -0.85), Vector3(2.0, 0.3, 3.6))
	for sx: float in [-1.0, 1.0]:
		p.add_collider(Vector3(sx * 1.03, 1.5, -0.87), Vector3(0.08, 1.9, 3.55))
	p.add_collider(Vector3(0, 2.47, -0.87), Vector3(2.1, 0.1, 3.55))
	p.add_collider(Vector3(0, 1.2, 1.75), Vector3(2.05, 1.75, 1.75))

static func _add(b: Dictionary, m: Material, a: Vector3, c: Vector3, turn := Basis()) -> void:
	if not b.has(m):
		b[m] = Merge.new()
	var bm := BoxMesh.new()
	bm.size = (c - a).abs()
	(b[m] as Merge).add(bm, Transform3D(turn, (a + c) * 0.5))

# Cab piece, full width +-x, from y0 to y1; the rear stands at z0, the front slopes from z_low (y0) to z_high (y1).
static func _wedge(b: Dictionary, m: Material, x: float, y0: float, y1: float, z0: float, z_low: float, z_high: float) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var a := bm.get_mesh_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size():
		var top := v[i].y > 0.0
		v[i] = Vector3(v[i].x * x * 2.0, y1 if top else y0, (z_high if top else z_low) if v[i].z > 0.0 else z0)
	a[Mesh.ARRAY_VERTEX] = v
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var st := SurfaceTool.new()
	st.create_from(out, 0)
	st.generate_normals()
	if not b.has(m):
		b[m] = Merge.new()
	(b[m] as Merge).add(st.commit())

# Six-pointed star of life on a face (basis: local +z out of the face), `size` across.
static func _star(b: Dictionary, m: Material, at: Vector3, face: Basis, size: float) -> void:
	for i in 3:
		var bm := BoxMesh.new()
		bm.size = Vector3(size * 0.28, size, 0.008 + 0.002 * i)
		if not b.has(m):
			b[m] = Merge.new()
		(b[m] as Merge).add(bm, Transform3D(face * Basis(Vector3.BACK, i * PI / 3.0), at))

static func _flush(parent: Node3D, b: Dictionary) -> void:
	for m: Material in b:
		var mi := MeshInstance3D.new()
		mi.mesh = (b[m] as Merge).commit()
		mi.material_override = m
		parent.add_child(mi)

static func _text(parent: Node3D, text: String, at: Vector3, yaw: float, pixel: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = pixel
	l.modulate = Color(1, 1, 1)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.outline_size = 0
	l.position = at
	l.rotation.y = yaw
	parent.add_child(l)
