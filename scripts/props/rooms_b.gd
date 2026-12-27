# Catalogue category "rooms_b" (contract: catalog.gd): personal things in the flatmates' rooms 6, 7, 8 (designs data/rooms/<room>_<v>.json).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Deco = preload("res://scripts/props/living_decor.gd")   # glow, lamp light, rods, little meshes

const ITEMS := {
	"rb_football": {"name": "Football, boots and shin pads", "size": Vector3(0.8, 0.24, 0.5), "colorable": true, "color": Color(0.75, 0.08, 0.08), "solid": false},
	"rb_shirt": {"name": "Football shirt on the wall", "size": Vector3(0.9, 0.85, 0.04), "colorable": true, "color": Color(0.76, 0.1, 0.1), "solid": false, "wall": true, "wall_y": 1.2},
	"rb_spill": {"name": "Dropped things", "size": Vector3(0.9, 0.12, 0.7), "colorable": false, "color": Color.WHITE, "solid": false},
	"rb_pinboard": {"name": "Pinboard full of notes", "size": Vector3(1.2, 0.8, 0.03), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.15},
	"rb_easel": {"name": "Easel, half a painting", "size": Vector3(0.7, 1.55, 0.6), "colorable": false, "color": Color.WHITE, "solid": true},
	"rb_vanity": {"name": "Dressing table with bulbs", "size": Vector3(1.1, 1.55, 0.5), "colorable": true, "color": Color(0.9, 0.86, 0.82), "solid": true},
	"rb_disco": {"name": "Mirror ball", "size": Vector3(0.5, 1.0, 0.5), "colorable": false, "color": Color.WHITE, "solid": false},
	"rb_heels": {"name": "Boots and heels", "size": Vector3(1.1, 0.55, 0.3), "colorable": false, "color": Color.WHITE, "solid": false},
}

static func build(type: String, p: Prop) -> void:
	var s := p.size
	var c := p.color
	match type:
		"rb_football":
			p.ball(Vector3(-0.22, 0.11, 0.02), Vector3(0.11, 0.11, 0.11), "ceramic", Color(1.3, 1.3, 1.3))
			for d: Vector3 in [Vector3(0, 1, 0), Vector3(0.8, 0.2, 0.55), Vector3(-0.7, 0.1, 0.7), Vector3(0.1, 0.1, 1), Vector3(-1, 0.2, 0)]:
				p.ball(Vector3(-0.22, 0.11, 0.02) + d.normalized() * 0.095, Vector3(0.035, 0.035, 0.035), "dark", Color(0.4, 0.4, 0.45), 6, 3)
			for i in 2:
				var x := 0.04 + i * 0.14
				p.box(Vector3(x, 0, -0.12), Vector3(x + 0.1, 0.07, 0.14), "trim", Color(0.12, 0.12, 0.14), false)
				p.box(Vector3(x + 0.01, 0.07, -0.11), Vector3(x + 0.09, 0.11, -0.01), "trim", Color(0.12, 0.12, 0.14), false)
				p.box(Vector3(x + 0.02, 0.07, 0.02), Vector3(x + 0.08, 0.075, 0.12), "trim", Color(1.2, 1.2, 1.1), false)
				p.box(Vector3(x - 0.01, 0, 0.19), Vector3(x + 0.09, 0.05, 0.24), "carpet", c * 1.9, false)
			p.box(Vector3(0.04, 0, -0.25), Vector3(0.38, 0.04, -0.15), "carpet", c * 1.9, false)
		"rb_shirt":
			var w := s.x / 2
			p.box(Vector3(-w, 0, 0), Vector3(w, s.y, 0.012), "oak", Color(0.45, 0.32, 0.22), false)
			p.box(Vector3(-w + 0.05, 0.05, 0.012), Vector3(w - 0.05, s.y - 0.05, 0.016), "trim", Color(0.95, 0.93, 0.85), false)
			p.box(Vector3(-0.2, 0.12, 0.016), Vector3(0.2, 0.68, 0.024), "carpet", c * 1.9, false)
			p.box(Vector3(-0.36, 0.5, 0.016), Vector3(0.36, 0.68, 0.022), "carpet", c * 1.7, false)
			for x: float in [-0.36, 0.29]:
				p.box(Vector3(x, 0.5, 0.022), Vector3(x + 0.07, 0.68, 0.027), "trim", Color(1.1, 1.1, 1.05), false)
			p.box(Vector3(-0.07, 0.65, 0.024), Vector3(0.07, 0.69, 0.028), "trim", Color(0.1, 0.1, 0.1), false)
			# the 9
			for r: Array in [[-0.08, 0.47, 0.08, 0.51], [-0.08, 0.36, 0.08, 0.4], [-0.08, 0.4, -0.04, 0.47], [0.04, 0.22, 0.08, 0.47], [-0.08, 0.22, 0.04, 0.26]]:
				p.box(Vector3(r[0], r[1], 0.024), Vector3(r[2], r[3], 0.029), "trim", Color(1.2, 1.2, 1.15), false)
		"rb_spill":
			# knocked-over mug and its puddle, loose paper, a tipped crisp bag, keys and a sock
			p.cyl(Vector3(-0.14, 0, 0.02), 0.17, 0.17, 0.004, "trim", Color(0.45, 0.24, 0.1), 9, false)
			p.cyl(Vector3(0.02, 0, 0.14), 0.07, 0.07, 0.005, "trim", Color(0.45, 0.24, 0.1), 7, false)
			Deco._rod(p, Vector3(-0.34, 0.045, -0.04), Vector3(-0.23, 0.045, 0.02), 0.045, "ceramic", Color(1.3, 1.2, 0.5), 8)
			for i in 4:
				var xf := Transform3D(Basis(Vector3.UP, i * 1.9), Vector3(0.14 + (i % 2) * 0.16, 0.006 + i * 0.002, -0.18 + i * 0.11))
				p.mesh(Deco._box(Vector3(0.2, 0.002, 0.27)), "trim", Color(1.15, 1.15, 1.1), xf)
			p.mesh(Deco._box(Vector3(0.24, 0.07, 0.17)), "trim", Color(1.4, 0.7, 0.1), Transform3D(Basis(Vector3.UP, 0.6), Vector3(-0.22, 0.035, 0.25)))
			for i in 7:
				p.box(Vector3(-0.1 + (i * 37 % 11) * 0.022, 0, 0.2 + (i * 13 % 7) * 0.02), Vector3(-0.07 + (i * 37 % 11) * 0.022, 0.012, 0.23 + (i * 13 % 7) * 0.02), "trim", Color(1.5, 1.1, 0.35), false)
		"rb_pinboard":
			var w := s.x / 2
			p.box(Vector3(-w, 0, 0), Vector3(w, s.y, 0.014), "oak", Color(0.55, 0.4, 0.28), false)
			p.box(Vector3(-w + 0.04, 0.04, 0.014), Vector3(w - 0.04, s.y - 0.04, 0.018), "carpet", Color(1.5, 1.05, 0.6), false)
			var cols := [Color(1.5, 1.4, 0.3), Color(1.5, 0.55, 0.8), Color(0.5, 1.3, 1.5), Color(1.3, 1.3, 1.25), Color(0.7, 1.4, 0.5), Color(1.6, 0.8, 0.25)]
			for i in 17:
				var x := -w + 0.14 + (i % 6) * (s.x - 0.28) / 5.0 + ((i * 7) % 5 - 2) * 0.014
				var y := 0.17 + (i / 6) * 0.23 + ((i * 11) % 5 - 2) * 0.012
				var note := Vector3(0.13, 0.13, 0.002) if i % 4 != 1 else Vector3(0.16, 0.2, 0.002)
				var xf := Transform3D(Basis(Vector3.BACK, ((i * 29) % 9 - 4) * 0.06), Vector3(x, y, 0.02 + (i % 3) * 0.002))
				p.mesh(Deco._box(note), "trim", cols[(i * 5) % 6], xf)
				p.ball(Vector3(x, y + note.y / 2 - 0.02, 0.03), Vector3(0.012, 0.012, 0.012), "trim", Color(1.2, 0.1, 0.1), 6, 3)
		"rb_easel":
			for x: float in [-0.3, 0.3]:
				Deco._rod(p, Vector3(x, 0, 0.14), Vector3(x * 0.25, s.y, -0.08), 0.018, "oak", Color(0.7, 0.5, 0.3))
			Deco._rod(p, Vector3(0, 0, -0.3), Vector3(0, s.y - 0.1, -0.08), 0.018, "oak", Color(0.7, 0.5, 0.3))
			p.box(Vector3(-0.33, 0.6, 0.02), Vector3(0.33, 0.64, 0.14), "oak", Color(0.8, 0.6, 0.38), false)
			p.box(Vector3(-0.3, 0.64, 0.05), Vector3(0.3, 1.34, 0.08), "trim", Color(1.15, 1.12, 1.0), false)
			# a sunset, the right third still blank
			for r: Array in [[-0.28, 1.08, 0.12, 1.32, Color(1.4, 0.55, 0.35)], [-0.28, 0.9, 0.08, 1.08, Color(1.6, 1.0, 0.25)], [-0.28, 0.66, 0.02, 0.9, Color(0.25, 0.45, 1.0)], [-0.14, 0.92, -0.02, 1.04, Color(1.7, 1.5, 0.4)]]:
				p.box(Vector3(r[0], r[1], 0.08), Vector3(r[2], r[3], 0.083 if r[0] < -0.2 else 0.086), "trim", r[4], false)
			for i in 4:
				p.cyl(Vector3(-0.18 + i * 0.11, 0.64, 0.11), 0.025, 0.025, 0.07, "ceramic", [Color(1.5, 0.3, 0.3), Color(0.3, 0.6, 1.5), Color(1.5, 1.3, 0.3), Color(0.4, 1.2, 0.5)][i], 6, false)
			p.add_collider(Vector3(0, s.y / 2, 0), Vector3(0.6, s.y, 0.45))
		"rb_vanity":
			var w := s.x / 2
			var d := s.z / 2
			p.box(Vector3(-w, 0.7, -d), Vector3(w, 0.76, d), "oak", c, false)
			for x: float in [-w + 0.02, w - 0.36]:
				p.box(Vector3(x, 0, -d + 0.03), Vector3(x + 0.34, 0.7, d - 0.04), "oak", c * 0.85, false)
				for y: float in [0.2, 0.44]:
					p.box(Vector3(x + 0.12, y, d - 0.04), Vector3(x + 0.22, y + 0.03, d - 0.01), "metal", Color(4.5, 3.8, 2.0), false)
			p.box(Vector3(-0.38, 0.76, -d), Vector3(0.38, s.y, -d + 0.04), "oak", c, false)
			p.box(Vector3(-0.3, 0.84, -d + 0.04), Vector3(0.3, s.y - 0.09, -d + 0.048), "mirror", Color(1.3, 1.4, 1.55), false)
			for i in 5:
				for x: float in [-0.34, 0.34]:
					Deco._shine(p, Deco._sphere(0.026), Color(1.0, 0.92, 0.65), Vector3(x, 0.9 + i * 0.145, -d + 0.06))
			Deco._light(p, Vector3(0, 1.25, 0.05), 0.8, 2.0)
			for i in 7:
				var col: Color = [Color(1.6, 0.3, 0.45), Color(1.3, 1.2, 1.1), Color(0.6, 0.3, 0.8), Color(1.4, 0.8, 0.3)][i % 4]
				p.cyl(Vector3(-w + 0.1 + i * 0.075 + (0.35 if i > 3 else 0.0), 0.76, -0.04 + (i % 3) * 0.06), 0.02, 0.022, 0.06 + (i % 3) * 0.035, "ceramic", col, 6, false)
			p.add_collider(Vector3(0, 0.39, 0), Vector3(s.x, 0.78, s.z))
		"rb_disco":
			p.ball(Vector3(0, 0.25, 0), Vector3(0.23, 0.23, 0.23), "metal", Color(4.0, 4.2, 4.8), 10, 6)
			for i in 22:
				var y := 1.0 - (i + 0.5) / 11.0
				var r := sqrt(1.0 - y * y)
				var a := i * 2.4
				var col: Color = [Color(1, 1, 1), Color(0.6, 0.8, 1.0), Color(1.0, 0.55, 0.85), Color(0.7, 1.0, 0.75)][i % 4]
				Deco._shine(p, Deco._box(Vector3(0.035, 0.035, 0.035)), col, Vector3(cos(a) * r, y, sin(a) * r) * 0.228 + Vector3(0, 0.25, 0))
			p.box(Vector3(-0.006, 0.46, -0.006), Vector3(0.006, s.y, 0.006), "dark", Color(0.7, 0.7, 0.75), false)
			Deco._light(p, Vector3(0, 0.0, 0), 1.0, 3.5, Color(0.85, 0.5, 1.0))
		"rb_heels":
			var cols := [Color(0.1, 0.09, 0.09), Color(1.5, 0.15, 0.2), Color(0.45, 0.25, 0.15), Color(1.6, 1.35, 0.5), Color(0.9, 0.2, 0.7)]
			for i in 5:
				for k in 2:
					var x := -0.52 + i * 0.22 + k * 0.085
					var col: Color = cols[i]
					p.box(Vector3(x, 0.02, -0.05), Vector3(x + 0.065, 0.075, 0.14), "trim", col, false)
					if i % 2 == 0:   # boots
						p.box(Vector3(x, 0.07, -0.07), Vector3(x + 0.065, 0.46, 0.02), "trim", col, false)
						p.box(Vector3(x + 0.015, 0, -0.07), Vector3(x + 0.05, 0.02, -0.03), "trim", col, false)
					else:   # heels
						p.box(Vector3(x, 0.05, -0.08), Vector3(x + 0.065, 0.13, -0.03), "trim", col, false)
						p.box(Vector3(x + 0.022, 0, -0.08), Vector3(x + 0.042, 0.06, -0.062), "trim", col, false)
