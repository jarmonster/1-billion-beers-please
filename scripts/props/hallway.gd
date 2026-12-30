# Catalogue category "hallway" (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Decor = preload("res://scripts/props/decor.gd")
const Switch = preload("res://scripts/props/switch.gd")
const FridgeDoor = preload("res://scripts/props/fridge_door.gd")

const ITEMS := {
	"hall_sideboard": {"name": "Sideboard", "size": Vector3(1.44, 1.28, 0.46), "colorable": false, "color": Color.WHITE, "solid": true},
	"hall_whiteboard": {"name": "Whiteboard", "size": Vector3(1.0, 0.65, 0.05), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"hall_wg_board": {"name": "WG whiteboard", "size": Vector3(1.2, 0.8, 0.07), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"hall_wall_switch": {"name": "Wall switch", "size": Vector3(0.08, 0.08, 0.03), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"hall_fridge": {"name": "Fridge", "size": Vector3(0.7, 1.85, 0.69), "colorable": false, "color": Color.WHITE, "solid": true},
	"hall_wardrobe": {"name": "Built-in wardrobe", "size": Vector3(1.2, 2.81, 0.6), "colorable": false, "color": Color.WHITE, "solid": true},
	"hall_radiator": {"name": "Radiator", "size": Vector3(1.5, 0.6, 0.1), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"hall_rug": {"name": "Shaggy rug", "size": Vector3(1.5, 0.025, 2.3), "colorable": false, "color": Color.WHITE, "solid": false},
	"hall_plant_stool": {"name": "Plant stool", "size": Vector3(0.5, 1.2, 0.5), "colorable": false, "color": Color.WHITE, "solid": false},
	"hall_spot_bar": {"name": "Ceiling spot bar", "size": Vector3(1.6, 0.25, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"hall_wall_poster": {"name": "Framed poster", "size": Vector3(0.8, 1.0, 0.05), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"hall_wall_picture": {"name": "Small picture", "size": Vector3(0.6, 0.5, 0.05), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
}

static func build(type: String, p: Prop) -> void:
	match type:
		"hall_sideboard":
			_sideboard(p)
		"hall_whiteboard":
			_whiteboard(p)
		"hall_wg_board":
			_wg_board(p)
		"hall_wall_switch":
			_wall_switch(p)
		"hall_fridge":
			_fridge(p)
		"hall_wardrobe":
			_wardrobe(p)
		"hall_radiator":
			_radiator(p)
		"hall_rug":
			_rug(p)
		"hall_plant_stool":
			_plant_stool(p)
		"hall_spot_bar":
			_spot_bar(p)
		"hall_wall_poster":
			_wall_poster(p)
		"hall_wall_picture":
			_wall_picture(p)

static func _sideboard(p: Prop) -> void:
	p.box(Vector3(0.7, 0, 0.23), Vector3(0.58, 0.12, 0.11), "door", Color.WHITE, true)
	p.box(Vector3(0.7, 0, -0.11), Vector3(0.58, 0.12, -0.23), "door", Color.WHITE, true)
	p.box(Vector3(-0.58, 0, 0.23), Vector3(-0.7, 0.12, 0.11), "door", Color.WHITE, true)
	p.box(Vector3(-0.58, 0, -0.11), Vector3(-0.7, 0.12, -0.23), "door", Color.WHITE, true)
	p.box(Vector3(0.7, 0.1, 0.23), Vector3(-0.7, 0.85, -0.23), "door", Color.WHITE, true)
	p.box(Vector3(0.72, 0.85, 0.25), Vector3(-0.72, 0.88, -0.23), "door", Color.WHITE, true)
	p.box(Vector3(0.66, 0.16, 0.24), Vector3(-0.66, 0.8, 0.22), "door", Color(0.7, 0.7, 0.7), false)
	p.box(Vector3(0.61, 0.21, 0.245), Vector3(0.03, 0.75, 0.235), "glass", Color.WHITE, false)
	p.box(Vector3(-0.03, 0.21, 0.245), Vector3(-0.61, 0.75, 0.235), "glass", Color.WHITE, false)
	p.box(Vector3(0.085, 0.45, 0.26), Vector3(0.055, 0.52, 0.235), "metal", Color.WHITE, false)
	p.box(Vector3(-0.055, 0.45, 0.26), Vector3(-0.085, 0.52, 0.235), "metal", Color.WHITE, false)
	p.cyl(Vector3(0.4, 0.88, 0.02), 0.08, 0.07, 0.02, "metal", Color.WHITE, 8, false)
	p.cyl(Vector3(0.4, 0.89, 0.02), 0.02, 0.02, 0.22, "metal", 6, 8, false)
	p.cyl(Vector3(0.4, 1.085, 0.02), 0.13, 0.1, 0.17, "frosted", Color.WHITE, 8, false)

static func _whiteboard(p: Prop) -> void:
	p.box(Vector3(0.5, 0, 0.02), Vector3(-0.5, 0.65, -0.02), "metal", Color.WHITE, false)
	p.box(Vector3(0.47, 0.03, 0.025), Vector3(-0.47, 0.62, 0), "frosted", Color.WHITE, false)

# Functional rocker switch: Switch (StaticBody3D) with a tilting rocker; see props/switch.gd.
static func _wall_switch(p: Prop) -> void:
	p.box(Vector3(-0.04, 0, -0.01), Vector3(0.04, 0.08, 0.012), "radiator", Color.WHITE, false)
	var sw := Switch.new()
	sw.name = "Switch"
	p.root.add_child(sw)
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 0.04, 0.012)
	sw.add_child(pivot)
	sw.rocker = pivot
	p.box(Vector3(-0.015, -0.025, -0.004), Vector3(0.015, 0.025, 0.01), "radiator", Color(0.85, 0.85, 0.8), false, pivot)

# Whiteboard 1.2 x 0.8 with aluminium frame, marker tray, scribbles and "WG board" in marker (back at z = 0).
static func _wg_board(p: Prop) -> void:
	p.box(Vector3(-0.58, 0.02, -0.005), Vector3(0.58, 0.78, 0.016), "frosted", Color(1.15, 1.15, 1.15), false)
	for fz: Array in [[-0.6, 0.0, -0.575, 0.8], [0.575, 0.0, 0.6, 0.8], [-0.6, 0.0, 0.6, 0.025], [-0.6, 0.775, 0.6, 0.8]]:
		p.box(Vector3(fz[0], fz[1], -0.008), Vector3(fz[2], fz[3], 0.024), "metal", Color(1.2, 1.2, 1.25), false)
	p.box(Vector3(-0.5, -0.012, -0.004), Vector3(0.5, 0.012, 0.07), "metal", Color(1.2, 1.2, 1.25), false)
	var cols: Array[Color] = [Color(0.15, 0.15, 0.2), Color(0.8, 0.12, 0.1), Color(0.1, 0.3, 0.8)]
	for i in 3:
		p.box(Vector3(-0.3 + i * 0.15, 0.012, 0.03), Vector3(-0.18 + i * 0.15, 0.027, 0.045), "plaster", cols[i], false)
	var ink := Color(0.1, 0.25, 0.75)
	var lbl := Label3D.new()
	lbl.text = "WG board"
	lbl.font_size = 96
	lbl.pixel_size = 0.0021
	lbl.modulate = ink
	lbl.outline_size = 0
	lbl.shaded = false
	lbl.position = Vector3(-0.02, 0.5, 0.02)
	p.root.add_child(lbl)
	# scribbles: underline, arrow, doodle star, a few list lines
	var sc: Array = [
		[Vector3(0, 0.38, 0.019), Vector3(0.7, 0.012, 0.004), 2.0, ink],
		[Vector3(-0.3, 0.21, 0.019), Vector3(0.4, 0.01, 0.004), 0.0, Color(0.8, 0.12, 0.1)],
		[Vector3(-0.35, 0.14, 0.019), Vector3(0.3, 0.01, 0.004), 0.0, Color(0.8, 0.12, 0.1)],
		[Vector3(0.3, 0.2, 0.019), Vector3(0.1, 0.01, 0.004), 40.0, Color(0.15, 0.15, 0.2)],
		[Vector3(0.3, 0.2, 0.019), Vector3(0.1, 0.01, 0.004), -40.0, Color(0.15, 0.15, 0.2)],
		[Vector3(0.3, 0.2, 0.019), Vector3(0.1, 0.01, 0.004), 90.0, Color(0.15, 0.15, 0.2)],
		[Vector3(0.38, 0.62, 0.019), Vector3(0.14, 0.01, 0.004), -35.0, Color(0.15, 0.15, 0.2)],
	]
	for s: Array in sc:
		var bm := BoxMesh.new()
		bm.size = s[1]
		p.mesh(bm, "plaster", s[3], Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(float(s[2]))), s[0]))

# Hollow below 1.2 m, the freezer above is one block. The big door, the lamp and the bottles are fridge_door.gd.
static func _fridge(p: Prop) -> void:
	p.add_collider(Vector3(0, 0.925, 0), Vector3(0.7, 1.85, 0.66))
	var shell := [p.box(Vector3(0.35, 1.19, 0.33), Vector3(-0.35, 1.85, -0.33), "radiator", Color.WHITE, false),
		p.box(Vector3(-0.35, 0, -0.33), Vector3(-0.31, 1.2, 0.29), "radiator", Color.WHITE, false),
		p.box(Vector3(0.31, 0, -0.33), Vector3(0.35, 1.2, 0.29), "radiator", Color.WHITE, false),
		p.box(Vector3(-0.32, 0, -0.33), Vector3(0.32, 1.2, -0.29), "radiator", Color.WHITE, false),
		p.box(Vector3(-0.32, 0, -0.31), Vector3(0.32, 0.08, 0.29), "radiator", Color.WHITE, false)]
	for mi: MeshInstance3D in shell:
		(mi.mesh as BoxMesh).subdivide_height = 1
	for x: float in [-0.305, 0.305]:   # lining, a centimetre proud of the shell
		_lining(p, Vector3(x - 0.01, 0.07, -0.3), Vector3(x + 0.01, 1.195, 0.265), 0.64)
	_lining(p, Vector3(-0.31, 0.07, -0.3), Vector3(0.31, 1.195, -0.28), 0.76)
	_lining(p, Vector3(-0.31, 0.07, -0.29), Vector3(0.31, 0.09, 0.265), 0.55)
	_lining(p, Vector3(-0.31, 1.175, -0.29), Vector3(0.31, 1.195, 0.265), 0.86)
	for y: float in FridgeDoor.LEVELS:
		p.box(Vector3(-0.3, y - 0.015, -0.285), Vector3(0.3, y, 0.23), "glass", Color.WHITE, false)
		p.box(Vector3(-0.3, y - 0.025, 0.22), Vector3(0.3, y - 0.001, 0.245), "metal", Color.WHITE, false)
	p.box(Vector3(0.35, 1.2, 0.34), Vector3(-0.35, 1.22, 0.32), "metal", Color.WHITE, false)
	p.box(Vector3(-0.25, 1.25, 0.35), Vector3(-0.29, 1.7, 0.32), "metal", Color.WHITE, false)
	var door := FridgeDoor.new()
	door.name = "FridgeDoor"
	p.root.add_child(door)
	door.build(p)

static func _lining(p: Prop, a: Vector3, b: Vector3, v: float) -> void:
	p.box(a, b, "ceramic", Color.WHITE, false).material_override = FridgeDoor.white(v)

static func _wardrobe(p: Prop) -> void:
	p.box(Vector3(-0.6, 0, 0.3), Vector3(0.6, 2.81, -0.3), "oak", Color.WHITE, true)
	p.box(Vector3(-0.01, 0, 0.31), Vector3(0.01, 1.95, 0.295), "oak", Color(0.45, 0.4, 0.35), false)
	p.box(Vector3(-0.6, 1.95, 0.31), Vector3(0.6, 1.97, 0.295), "oak", Color(0.45, 0.4, 0.35), false)
	p.box(Vector3(-0.01, 1.97, 0.31), Vector3(0.01, 2.8, 0.295), "oak", Color(0.45, 0.4, 0.35), false)
	p.box(Vector3(-0.07, 0.95, 0.33), Vector3(-0.04, 1.25, 0.3), "metal", Color.WHITE, false)
	p.box(Vector3(-0.07, 2.2, 0.33), Vector3(-0.04, 2.35, 0.3), "metal", Color.WHITE, false)
	p.box(Vector3(0.04, 0.95, 0.33), Vector3(0.07, 1.25, 0.3), "metal", Color.WHITE, false)
	p.box(Vector3(0.04, 2.2, 0.33), Vector3(0.07, 2.35, 0.3), "metal", Color.WHITE, false)

static func _radiator(p: Prop) -> void:
	p.box(Vector3(0.55, 0.3, 0.065), Vector3(0.49, 0.36, -0.01), "metal", Color.WHITE, false)
	p.box(Vector3(-0.4, 0.3, 0.065), Vector3(-0.46, 0.36, -0.01), "metal", Color.WHITE, false)
	p.box(Vector3(0.75, 0.15, 0.07), Vector3(-0.75, 0.75, 0.01), "radiator", Color.WHITE, false)
	p.box(Vector3(0.75, 0.33, 0.08), Vector3(-0.75, 0.36, 0.03), "radiator", Color.WHITE, false)
	p.box(Vector3(0.75, 0.55, 0.08), Vector3(-0.75, 0.58, 0.03), "radiator", Color.WHITE, false)

static func _rug(p: Prop) -> void:
	p.exact = true
	p.box(Vector3(-0.75, 0.01, -1.15), Vector3(0.75, 0.025, 1.15), "rug", Color.WHITE, false)

static func _plant_stool(p: Prop) -> void:
	p.cyl(Vector3(0, 0.41, 0), 0.19, 0.19, 0.04, "oak", Color.WHITE, 8, false)
	p.box(Vector3(0.095, 0, -0.025), Vector3(0.145, 0.43, 0.025), "oak", Color.WHITE, false)
	p.box(Vector3(-0.085, 0, 0.075), Vector3(-0.035, 0.43, 0.125), "oak", Color.WHITE, false)
	p.box(Vector3(-0.085, 0, -0.125), Vector3(-0.035, 0.43, -0.075), "oak", Color.WHITE, false)
	p.cyl(Vector3(0, 0.45, 0), 0.1, 0.13, 0.24, "plaster", Color(0.62, 0.34, 0.2), 8, false)
	p.box(Vector3(-0.2, 0.7, -0.04), Vector3(-0.02, 0.95, 0.04), "leaves", Color(0.3, 0.6, 0.25), false)
	p.box(Vector3(0.02, 0.7, -0.2), Vector3(0.1, 1.05, -0.02), "leaves", Color(0.2, 0.5, 0.2), false)
	p.box(Vector3(-0.06, 0.7, 0.02), Vector3(0.16, 0.85, 0.1), "leaves", Color(0.3, 0.6, 0.25), false)
	p.box(Vector3(-0.03, 0.7, -0.03), Vector3(0.03, 1.2, 0.03), "leaves", Color(0.2, 0.5, 0.2), false)

static func _spot_bar(p: Prop) -> void:
	p.box(Vector3(-0.8, 2.74, -0.05), Vector3(0.8, 2.81, 0.05), "metal", Color.WHITE, false)
	var on := StandardMaterial3D.new()
	on.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	on.albedo_color = Color(1.0, 0.9, 0.66)
	for i in 3:   # spots tilted outwards, lit lens
		var xf := Transform3D(Basis(Vector3.BACK, (i - 1) * 0.5), Vector3((i - 1) * 0.5, 2.74, 0))
		var cm := CylinderMesh.new()
		cm.bottom_radius = 0.07
		cm.top_radius = 0.05
		cm.height = 0.18
		cm.radial_segments = 8
		cm.rings = 1
		p.mesh(cm, "metal", Color(1.6, 1.6, 1.7), xf * Transform3D(Basis(), Vector3(0, -0.09, 0)))
		var lens := CylinderMesh.new()
		lens.bottom_radius = 0.058
		lens.top_radius = 0.058
		lens.height = 0.02
		lens.radial_segments = 8
		lens.rings = 1
		p.mesh(lens, "trim", Color.WHITE, xf * Transform3D(Basis(), Vector3(0, -0.18, 0))).material_override = on

static func _wall_poster(p: Prop) -> void:
	p.box(Vector3(0.4, 0, 0.02), Vector3(-0.4, 1, -0.01), "door", Color(0.6, 0.6, 0.6), false)
	Decor.panel(p, "crossing", Vector3(0, 0.5, 0.025), Vector2(0.74, 0.94))

static func _wall_picture(p: Prop) -> void:
	p.box(Vector3(-0.3, 0, -0.01), Vector3(0.3, 0.5, 0.02), "metal", Color.WHITE, false)
	Decor.panel(p, "landscape", Vector3(0, 0.25, 0.028), Vector2(0.54, 0.44))
