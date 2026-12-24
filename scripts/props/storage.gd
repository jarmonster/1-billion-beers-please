# Catalogue module "storage" (see catalog.gd): garage shelves and cupboards for the bar shift, cigarette pack.
# Racks and crates hold many bottles, so their parts are merged into one mesh per material (class Batch).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")

const ITEMS := {
	"shelf_beer": {"name": "Metal shelf (beer crates)", "size": Vector3(1.2, 2.0, 0.45), "colorable": false, "color": Color(0.6, 0.62, 0.66), "solid": true},
	"shelf_bottles": {"name": "Metal shelf (long drink crates)", "size": Vector3(1.2, 2.0, 0.45), "colorable": false, "color": Color(0.6, 0.62, 0.66), "solid": true},
	"garage_cupboard": {"name": "Garage cupboard", "size": Vector3(1.0, 1.9, 0.5), "colorable": true, "color": Color(0.7, 0.72, 0.7), "solid": true},
	"beer_crate": {"name": "Beer crate", "size": Vector3(0.36, 0.28, 0.5), "colorable": false, "color": Color(0.9, 0.7, 0.35), "solid": true},
	"bottle_box": {"name": "Long drink crate (cola, lemon-lime, vodka)", "size": Vector3(0.4, 0.34, 0.3), "colorable": false, "color": Color(0.8, 0.07, 0.06), "solid": true},
	"cig_pack": {"name": "Cigarette pack", "size": Vector3(0.06, 0.025, 0.09), "colorable": false, "color": Color(0.85, 0.1, 0.1), "solid": false},
}

const SHELVES := [0.08, 0.58, 1.08, 1.58]
const BROWN := Color(0.7, 0.45, 0.25)
const CRATE_RED := Color(0.8, 0.07, 0.06)   # long drink crates: red plastic, the beer comes in wood

# Collects primitive meshes per (kind, tint) and commits each group as one MeshInstance3D.
class Batch:
	var groups := {}   # [kind, tint] -> Merge

	func add(kind: String, tint: Color, m: Mesh, xf: Transform3D) -> void:
		var k := [kind, tint]
		if not groups.has(k):
			groups[k] = Merge.new()
		(groups[k] as Merge).add(m, xf)

	func box(a: Vector3, b: Vector3, kind: String, tint: Color, xf := Transform3D.IDENTITY) -> void:
		var bm := BoxMesh.new()
		bm.size = (b - a).abs()
		add(kind, tint, bm, xf * Transform3D(Basis(), (a + b) * 0.5))

	func cyl(foot: Vector3, rb: float, rt: float, h: float, kind: String, tint: Color, xf := Transform3D.IDENTITY, sides := 5) -> void:
		var cm := CylinderMesh.new()
		cm.bottom_radius = rb
		cm.top_radius = rt
		cm.height = h
		cm.radial_segments = sides
		cm.rings = 0
		add(kind, tint, cm, xf * Transform3D(Basis(), foot + Vector3(0, h * 0.5, 0)))

	# Same silhouette as bar.gd _bottle: body plus thin neck.
	func bottle(base: Vector3, tint: Color, height: float, r: float, xf := Transform3D.IDENTITY) -> void:
		cyl(base + Vector3(0, -0.005, 0), r, r, height * 0.65, "bottle", tint, xf)
		cyl(base + Vector3(0, height * 0.65 - 0.02, 0), r * 0.5, r * 0.35, height * 0.4, "bottle", tint, xf)

	func commit(p: Prop, parent: Node3D = null) -> void:
		for k: Array in groups:
			p.mesh((groups[k] as Merge).commit(), k[0], k[1], Transform3D.IDENTITY, parent)

static func build(type: String, p: Prop) -> void:
	var b := Batch.new()
	var s := p.size
	match type:
		"shelf_beer":
			_rack(p, b)
			for y: float in SHELVES:
				for x: float in [-0.28, 0.28]:   # crates turned lengthwise to fit the depth
					crate(b, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x, y + 0.03, 0)), Color(0.9, 0.7, 0.35))
		"shelf_bottles":
			_rack(p, b)
			for y: float in SHELVES:
				for x: float in [-0.29, 0.29]:
					mixer_crate(b, Transform3D(Basis(), Vector3(x, y + 0.03, 0)), CRATE_RED)
		"garage_cupboard":
			_cupboard(p)
		"beer_crate":
			crate(b, Transform3D.IDENTITY, p.color)
			p.add_collider(Vector3(0, 0.1, 0), Vector3(0.36, 0.2, 0.5))
		"bottle_box":
			mixer_crate(b, Transform3D.IDENTITY, p.color)
			p.add_collider(Vector3(0, 0.09, 0), Vector3(s.x, 0.18, s.z))
		"cig_pack":
			p.box(Vector3(-s.x / 2, 0, -s.z / 2), Vector3(s.x / 2, s.y, s.z / 2), "ceramic", p.color, false)
			p.box(Vector3(-s.x / 2 - 0.001, -0.001, -s.z / 2 - 0.001), Vector3(s.x / 2 + 0.001, s.y + 0.001, -s.z / 6), "ceramic", Color(1.3, 1.3, 1.3), false)
	b.commit(p)

# Open crate of 6 beer bottles, 0.36 x 0.5 footprint, origin = floor centre.
static func crate(b: Batch, xf: Transform3D, wood: Color) -> void:
	b.box(Vector3(-0.18, 0, -0.25), Vector3(0.18, 0.03, 0.25), "pine", wood, xf)
	for z: float in [-0.24, 0.24]:
		b.box(Vector3(-0.18, 0, z - 0.01), Vector3(0.18, 0.2, z + 0.01), "pine", wood, xf)
	for x: float in [-0.17, 0.17]:
		b.box(Vector3(x - 0.01, 0, -0.25), Vector3(x + 0.01, 0.2, 0.25), "pine", wood, xf)
	for bx: float in [-0.08, 0.08]:
		for bz: float in [-0.15, 0.0, 0.15]:
			b.bottle(Vector3(bx, 0.03, bz), BROWN, 0.24, 0.035, xf)

# Steel rack: 4 posts and 4 boards, one collider.
static func _rack(p: Prop, b: Batch) -> void:
	var w := p.size.x
	var d := p.size.z
	var h := p.size.y
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var x: float = sx * (w / 2 - 0.02)
			var z: float = sz * (d / 2 - 0.02)
			b.box(Vector3(x - 0.02, 0, z - 0.02), Vector3(x + 0.02, h, z + 0.02), "metal", p.color * 0.7)
	for y: float in SHELVES:
		b.box(Vector3(-w / 2 + 0.005, y, -d / 2 + 0.005), Vector3(w / 2 - 0.005, y + 0.03, d / 2 - 0.005), "metal", p.color)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

static func _cupboard(p: Prop) -> void:
	var w := p.size.x
	var d := p.size.z
	var h := p.size.y
	var body := p.box(Vector3(-w / 2, 0, -d / 2), Vector3(w / 2, h, d / 2 - 0.02), "metal", p.color * 1.4, false)
	(body.mesh as BoxMesh).subdivide_height = 1
	for sx: float in [-1.0, 1.0]:
		var door := p.box(Vector3(sx * 0.006, 0.05, d / 2 - 0.03), Vector3(sx * (w / 2 - 0.02), h - 0.04, d / 2), "metal", p.color * 1.9, false)
		(door.mesh as BoxMesh).subdivide_height = 1
		p.box(Vector3(sx * 0.035, h * 0.5 - 0.09, d / 2 - 0.005), Vector3(sx * 0.06, h * 0.5 + 0.09, d / 2 + 0.025), "metal", Color(0.2, 0.2, 0.22), false)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

# Red plastic crate for long drinks, 0.4 x 0.3 footprint, origin = floor centre: two bottles each of cola (dark, red label),
# lemon-lime soda (green, yellow cap) and vodka (clear, white and blue label). Low sides, so that the labels show.
static func mixer_crate(b: Batch, xf: Transform3D, red: Color) -> void:
	var dark := red * 0.6
	b.box(Vector3(-0.2, 0, -0.15), Vector3(0.2, 0.02, 0.15), "plaster", dark, xf)
	for z: float in [-0.144, 0.144]:
		b.box(Vector3(-0.2, 0, z - 0.006), Vector3(0.2, 0.09, z + 0.006), "plaster", red, xf)
		b.box(Vector3(-0.13, 0.035, z - 0.008), Vector3(0.13, 0.062, z + 0.008), "plaster", Color(0.95, 0.93, 0.88), xf)
	for x: float in [-0.194, 0.194]:
		b.box(Vector3(x - 0.006, 0, -0.138), Vector3(x + 0.006, 0.09, 0.138), "plaster", red, xf)
	for x: float in [-0.19, 0.19]:
		for z: float in [-0.14, 0.14]:   # corner posts
			b.box(Vector3(x - 0.013, 0, z - 0.013), Vector3(x + 0.013, 0.13, z + 0.013), "plaster", dark, xf)
	for row: float in [-0.065, 0.065]:
		_cola(b, Vector3(-0.115, 0.02, row), xf)
		_lemon(b, Vector3(0.0, 0.02, row), xf)
		_vodka(b, Vector3(0.115, 0.02, row), xf)

static func _cola(b: Batch, at: Vector3, xf: Transform3D) -> void:
	var c := Color(0.13, 0.04, 0.02)
	b.cyl(at, 0.043, 0.043, 0.19, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.19, 0), 0.043, 0.014, 0.075, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.095, 0), 0.0455, 0.0455, 0.075, "plaster", Color(0.88, 0.04, 0.05), xf, 8)
	b.cyl(at + Vector3(0, 0.125, 0), 0.0465, 0.0465, 0.014, "plaster", Color(0.97, 0.95, 0.92), xf, 8)
	b.cyl(at + Vector3(0, 0.265, 0), 0.017, 0.017, 0.022, "plaster", Color(0.88, 0.04, 0.05), xf, 8)

static func _lemon(b: Batch, at: Vector3, xf: Transform3D) -> void:
	var c := Color(0.06, 0.62, 0.2)
	b.cyl(at, 0.043, 0.043, 0.18, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.18, 0), 0.043, 0.014, 0.085, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.095, 0), 0.0455, 0.0455, 0.07, "plaster", Color(0.05, 0.25, 0.7), xf, 8)
	b.cyl(at + Vector3(0, 0.118, 0), 0.0465, 0.0465, 0.022, "plaster", Color(0.98, 0.9, 0.15), xf, 8)
	b.cyl(at + Vector3(0, 0.265, 0), 0.017, 0.017, 0.022, "plaster", Color(0.98, 0.85, 0.1), xf, 8)

static func _vodka(b: Batch, at: Vector3, xf: Transform3D) -> void:
	var c := Color(0.72, 0.84, 0.9)
	b.cyl(at, 0.04, 0.04, 0.2, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.2, 0), 0.04, 0.016, 0.03, "plaster", c, xf, 8)   # square shoulders, long neck
	b.cyl(at + Vector3(0, 0.23, 0), 0.016, 0.015, 0.06, "plaster", c, xf, 8)
	b.cyl(at + Vector3(0, 0.09, 0), 0.0425, 0.0425, 0.085, "plaster", Color(0.97, 0.97, 0.97), xf, 8)
	b.cyl(at + Vector3(0, 0.112, 0), 0.0435, 0.0435, 0.03, "plaster", Color(0.1, 0.2, 0.6), xf, 8)
	b.cyl(at + Vector3(0, 0.288, 0), 0.018, 0.018, 0.024, "metal", Color(0.9, 0.9, 0.95), xf, 8)
