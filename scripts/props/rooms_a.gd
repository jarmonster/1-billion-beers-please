# Catalogue category "rooms_a" (contract: catalog.gd): personal things in the flatmates' rooms 1 to 4 (designs data/rooms/<room>_<v>.json).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"ra_easel": {"name": "Easel with a painting", "size": Vector3(0.75, 1.65, 0.6), "colorable": false, "color": Color.WHITE, "solid": true},
	"ra_telescope": {"name": "Telescope on a tripod", "size": Vector3(0.6, 1.4, 0.9), "colorable": true, "color": Color(0.9, 0.9, 0.88), "solid": true},
	"ra_binders": {"name": "Shelves of ring binders", "size": Vector3(1.2, 0.8, 0.28), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.35},
	"ra_ashtray": {"name": "Full ashtray and packs", "size": Vector3(0.45, 0.08, 0.3), "colorable": false, "color": Color.WHITE, "solid": false},
	"ra_empties": {"name": "Empty bottles", "size": Vector3(0.7, 0.32, 0.45), "colorable": false, "color": Color.WHITE, "solid": false},
	"ra_punchbag": {"name": "Punching bag on a stand", "size": Vector3(0.65, 1.8, 0.65), "colorable": true, "color": Color(0.75, 0.1, 0.08), "solid": true},
	"ra_bike": {"name": "Bicycle", "size": Vector3(1.7, 1.05, 0.44), "colorable": true, "color": Color(0.1, 0.55, 0.55), "solid": true},
	"ra_sewing": {"name": "Sewing table", "size": Vector3(1.1, 1.1, 0.55), "colorable": true, "color": Color(0.9, 0.42, 0.08), "solid": true},
}

const BLACK := Color(0.7, 0.7, 0.75)    # on "dark"
const CHROME := Color(4.5, 4.7, 5.0)    # on "metal"
const WOOD := Color(0.85, 0.66, 0.46)   # on "oak"

# a thin round bar from a to b
static func _rod(p: Prop, a: Vector3, b: Vector3, r: float, kind: String, tint: Color) -> void:
	var d := b - a
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = d.length()
	m.radial_segments = 6
	m.rings = 1
	p.mesh(m, kind, tint, Transform3D(Basis(Quaternion(Vector3.UP, d.normalized())), (a + b) * 0.5))

static func _ring(p: Prop, at: Vector3, r: float, thick: float, kind: String, tint: Color) -> void:   # standing in the x/y plane
	var m := TorusMesh.new()
	m.inner_radius = r - thick
	m.outer_radius = r
	m.rings = 14
	m.ring_segments = 4
	p.mesh(m, kind, tint, Transform3D(Basis(Vector3.RIGHT, PI / 2), at))

static func build(type: String, p: Prop) -> void:
	var c := p.color
	match type:
		"ra_easel":
			for x: float in [-0.3, 0.3]:
				_rod(p, Vector3(x, 0, 0.18), Vector3(x * 0.2, 1.65, -0.02), 0.022, "oak", WOOD)
			_rod(p, Vector3(0, 0, -0.28), Vector3(0, 1.55, -0.04), 0.022, "oak", WOOD * 0.8)
			p.box(Vector3(-0.36, 0.7, 0.07), Vector3(0.36, 0.74, 0.18), "oak", WOOD, false)
			p.box(Vector3(-0.34, 0.74, 0.08), Vector3(0.34, 1.34, 0.11), "trim", Color(1.15, 1.12, 1.0), false)
			p.box(Vector3(-0.3, 0.78, 0.11), Vector3(0.3, 1.02, 0.114), "trim", Color(0.15, 0.5, 0.45), false)
			p.box(Vector3(-0.3, 1.02, 0.11), Vector3(0.3, 1.3, 0.114), "trim", Color(1.1, 0.45, 0.55), false)
			p.ball(Vector3(0.1, 1.15, 0.115), Vector3(0.09, 0.09, 0.006), "trim", Color(1.5, 1.2, 0.2))
			p.ball(Vector3(-0.12, 0.97, 0.115), Vector3(0.14, 0.08, 0.006), "trim", Color(0.3, 0.25, 0.8))
			for i in 4:
				p.cyl(Vector3(-0.22 + i * 0.13, 0.74, 0.15), 0.022, 0.022, 0.07, "trim", [Color(1.4, 0.2, 0.2), Color(0.2, 0.4, 1.4), Color(1.5, 1.3, 0.2), Color(0.25, 1.0, 0.4)][i], 6, false)
			p.add_collider(Vector3(0, 0.8, -0.03), Vector3(0.7, 1.6, 0.5))
		"ra_telescope":
			for i in 3:
				var a := i * TAU / 3.0 + PI / 2
				_rod(p, Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), Vector3(0, 0.95, 0), 0.018, "dark", BLACK)
			p.cyl(Vector3(0, 0.9, 0), 0.05, 0.05, 0.14, "metal", CHROME * 0.5, 8, false)
			var lo := Vector3(0, 0.95, 0.38)
			var hi := Vector3(0, 1.32, -0.34)
			_rod(p, lo, hi, 0.075, "trim", c)
			_rod(p, hi, hi.lerp(lo, -0.12), 0.095, "dark", BLACK)
			_rod(p, lo, lo.lerp(hi, -0.14), 0.035, "dark", BLACK)
			_rod(p, lo.lerp(hi, 0.3) + Vector3(0, 0.12, 0), lo.lerp(hi, 0.55) + Vector3(0, 0.12, 0), 0.025, "dark", BLACK)
			p.add_collider(Vector3(0, 0.6, 0), Vector3(0.5, 1.2, 0.5))
		"ra_binders":
			var cols := [Color(0.2, 0.35, 0.9), Color(1.3, 0.2, 0.18), Color(0.2, 0.7, 0.35), Color(1.4, 1.1, 0.2), Color(0.9, 0.9, 0.9)]
			for row in 2:
				var y := row * 0.42
				p.box(Vector3(-0.6, y, 0), Vector3(0.6, y + 0.03, 0.28), "oak", WOOD, false)
				for i in 13 - row * 3:
					var x := -0.57 + i * 0.087
					var col: Color = cols[(i / 3 + row * 2) % 5]
					p.box(Vector3(x, y + 0.03, 0.03), Vector3(x + 0.072, y + 0.35, 0.25), "carpet", col * 1.2, false)
					p.box(Vector3(x + 0.015, y + 0.2, 0.25), Vector3(x + 0.057, y + 0.3, 0.256), "trim", Color(1.2, 1.2, 1.15), false)
			p.box(Vector3(0.36, 0.45, 0.04), Vector3(0.56, 0.62, 0.22), "trim", Color(0.5, 0.5, 0.55), false)
		"ra_ashtray":
			p.cyl(Vector3(-0.08, 0, 0), 0.085, 0.11, 0.035, "ceramic", Color(0.45, 0.55, 0.6), 10, false)
			p.cyl(Vector3(-0.08, 0.035, 0), 0.075, 0.075, 0.004, "dark", BLACK, 10, false)
			for i in 6:
				var a := i * 1.9
				var at := Vector3(-0.08 + cos(a) * 0.035, 0.05, sin(a) * 0.035)
				_rod(p, at, at + Vector3(cos(a) * 0.05, 0.012, sin(a) * 0.05), 0.008, "trim", Color(1.2, 1.15, 1.0) if i % 2 else Color(1.2, 0.7, 0.3))
			p.box(Vector3(0.07, 0, -0.1), Vector3(0.14, 0.03, 0.0), "trim", Color(1.2, 0.2, 0.15), false)
			p.box(Vector3(0.11, 0, 0.04), Vector3(0.2, 0.03, 0.11), "trim", Color(1.15, 1.15, 1.1), false)
			p.box(Vector3(0.05, 0, 0.06), Vector3(0.075, 0.015, 0.13), "trim", Color(0.2, 0.9, 0.5), false)
		"ra_empties":
			var tints := [Color(1.2, 0.8, 0.35), Color(0.5, 1.1, 0.55), Color(1.2, 0.8, 0.35), Color(1.3, 1.3, 1.4)]
			var at := [Vector2(-0.27, -0.1), Vector2(-0.15, 0.04), Vector2(-0.04, -0.12), Vector2(0.08, 0.02), Vector2(0.2, -0.08), Vector2(0.28, 0.1), Vector2(-0.22, 0.15)]
			for i in at.size():
				var v: Vector2 = at[i]
				var col: Color = tints[i % 4]
				p.cyl(Vector3(v.x, 0, v.y), 0.038, 0.038, 0.19, "bottle", col, 6, false)
				p.cyl(Vector3(v.x, 0.19, v.y), 0.038, 0.014, 0.05, "bottle", col, 6, false)
				p.cyl(Vector3(v.x, 0.24, v.y), 0.014, 0.014, 0.07, "bottle", col, 6, false)
			_rod(p, Vector3(-0.02, 0.038, 0.17), Vector3(0.18, 0.038, 0.19), 0.038, "bottle", tints[1])
		"ra_punchbag":
			p.cyl(Vector3.ZERO, 0.32, 0.26, 0.28, "dark", BLACK, 10, false)
			p.cyl(Vector3(0, 0.28, 0), 0.04, 0.04, 0.45, "metal", CHROME * 0.6, 8, false)
			p.cyl(Vector3(0, 0.73, 0), 0.14, 0.2, 0.1, "carpet", c * 1.2, 12, false)
			p.cyl(Vector3(0, 0.83, 0), 0.2, 0.2, 0.85, "carpet", c * 1.7, 12, false)
			p.cyl(Vector3(0, 1.68, 0), 0.2, 0.13, 0.1, "carpet", c * 1.2, 12, false)
			p.cyl(Vector3(0, 1.18, 0), 0.205, 0.205, 0.12, "trim", Color(1.15, 1.15, 1.1), 12, false)
			p.add_collider(Vector3(0, 0.9, 0), Vector3(0.5, 1.8, 0.5))
		"ra_bike":
			var back := Vector3(-0.52, 0.33, 0)
			var front := Vector3(0.52, 0.33, 0)
			var crank := Vector3(-0.05, 0.3, 0)
			var seat := Vector3(-0.2, 0.82, 0)
			var head := Vector3(0.34, 0.8, 0)
			for w: Vector3 in [back, front]:
				_ring(p, w, 0.33, 0.045, "dark", BLACK)
				_ring(p, w, 0.29, 0.016, "metal", CHROME)
				for i in 4:
					var a := i * PI / 4.0
					var d := Vector3(cos(a), sin(a), 0) * 0.28
					_rod(p, w - d, w + d, 0.004, "metal", CHROME)
			var t := c * 1.6
			for seg: Array in [[back, crank], [crank, head], [crank, seat], [seat, head], [back, seat.lerp(crank, 0.1)], [head, front], [head, head + Vector3(-0.04, 0.16, 0)]]:
				_rod(p, seg[0], seg[1], 0.022, "trim", t)
			p.box(Vector3(-0.32, 0.84, -0.05), Vector3(-0.12, 0.89, 0.05), "dark", BLACK, false)
			_rod(p, head + Vector3(-0.04, 0.17, -0.22), head + Vector3(-0.04, 0.17, 0.22), 0.016, "dark", BLACK)
			_rod(p, crank + Vector3(0.1, -0.09, 0.1), crank + Vector3(-0.1, 0.09, 0.1), 0.012, "metal", CHROME)
			p.add_collider(Vector3(0, 0.5, 0), Vector3(1.7, 1.0, 0.3))
		"ra_sewing":
			p.box(Vector3(-0.55, 0.7, -0.27), Vector3(0.55, 0.74, 0.27), "oak", WOOD * 1.1, false)
			for x: float in [-0.52, 0.48]:
				for z: float in [-0.24, 0.2]:
					p.box(Vector3(x, 0, z), Vector3(x + 0.04, 0.7, z + 0.04), "dark", BLACK, false)
			p.box(Vector3(-0.22, 0.74, -0.12), Vector3(0.22, 0.8, 0.06), "trim", Color(1.15, 1.15, 1.1), false)   # machine
			p.box(Vector3(0.1, 0.8, -0.1), Vector3(0.22, 1.02, 0.04), "trim", Color(1.15, 1.15, 1.1), false)
			p.box(Vector3(-0.2, 0.93, -0.1), Vector3(0.1, 1.02, 0.04), "trim", Color(1.15, 1.15, 1.1), false)
			p.box(Vector3(-0.2, 0.86, -0.06), Vector3(-0.13, 0.93, 0.0), "metal", CHROME * 0.7, false)
			p.cyl(Vector3(0.16, 1.02, -0.03), 0.025, 0.025, 0.07, "carpet", Color(0.5, 0.2, 1.2), 8, false)
			p.box(Vector3(-0.5, 0.74, 0.0), Vector3(-0.02, 0.756, 0.26), "carpet", c * 1.8, false)    # cloth, hanging over
			p.box(Vector3(-0.5, 0.45, 0.27), Vector3(-0.08, 0.756, 0.285), "carpet", c * 1.8, false)
			for i in 3:
				p.cyl(Vector3(0.34 + i * 0.07, 0.74, 0.12 - i * 0.05), 0.028, 0.028, 0.07, "carpet", [Color(0.2, 0.9, 0.9), Color(1.6, 0.25, 0.3), Color(1.6, 1.4, 0.3)][i], 8, false)
			p.box(Vector3(0.3, 0.74, -0.24), Vector3(0.52, 0.82, -0.08), "carpet", Color(0.25, 0.7, 0.75), false)
			p.add_collider(Vector3(0, 0.38, 0), Vector3(1.1, 0.76, 0.55))
