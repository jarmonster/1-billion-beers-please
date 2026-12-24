# Catalogue category "chairs" (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"chair_wood": {"name": "Wooden chair", "size": Vector3(0.42, 0.9, 0.45), "colorable": true, "color": Color(0.85, 0.7, 0.5), "solid": true},
	"chair_office": {"name": "Office chair", "size": Vector3(0.62, 1.05, 0.62), "colorable": true, "color": Color(0.2, 0.2, 0.22), "solid": true},
	"armchair": {"name": "Armchair", "size": Vector3(0.85, 0.85, 0.85), "colorable": true, "color": Color(0.55, 0.3, 0.25), "solid": true},
}

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var c := p.color
	match type:
		"chair_wood":
			var sh := h * 0.5   # seat height
			p.box(Vector3(-w / 2, sh - 0.04, -d / 2), Vector3(w / 2, sh, d / 2), "oak", c, false)
			for sx: float in [-1.0, 1.0]:
				# front leg
				var fx := sx * (w / 2 - 0.03)
				p.box(Vector3(fx - 0.025, 0, d / 2 - 0.055), Vector3(fx + 0.025, sh - 0.03, d / 2 - 0.005), "oak", c, false)
				# back leg runs up to the top of the backrest
				p.box(Vector3(fx - 0.025, 0, -d / 2 + 0.005), Vector3(fx + 0.025, h, -d / 2 + 0.055), "oak", c, false)
			p.box(Vector3(-w / 2 + 0.02, h - 0.12, -d / 2 + 0.01), Vector3(w / 2 - 0.02, h - 0.02, -d / 2 + 0.05), "oak", c, false)
			p.box(Vector3(-w / 2 + 0.02, sh + 0.08, -d / 2 + 0.01), Vector3(w / 2 - 0.02, sh + 0.16, -d / 2 + 0.05), "oak", c, false)
			p.add_collider(Vector3(0, sh / 2, 0), Vector3(w, sh, d))
			p.add_collider(Vector3(0, (sh + h) / 2, -d / 2 + 0.03), Vector3(w, h - sh, 0.06))
		"chair_office":
			var dark := Color(0.15, 0.15, 0.16)
			var sh := h * 0.45
			var r := minf(w, d) / 2
			# 5-star base
			p.cyl(Vector3(0, 0.07, 0), 0.03, 0.03, sh - 0.2, "metal", dark, 6, false)
			p.cyl(Vector3(0, 0.07, 0), 0.05, 0.03, 0.06, "metal", dark, 6, false)
			for i in 5:
				var a := i * TAU / 5
				var dir := Vector3(sin(a), 0, cos(a))
				var bm := BoxMesh.new()
				bm.size = Vector3(0.04, 0.035, r * 0.95)
				p.mesh(bm, "metal", dark, Transform3D(Basis(Vector3.UP, a), dir * r * 0.475 + Vector3(0, 0.07, 0)))
				p.cyl(dir * r * 0.9 + Vector3(0, 0, 0), 0.03, 0.03, 0.06, "dark", Color(0.1, 0.1, 0.1), 6, false)
			p.box(Vector3(-0.06, sh - 0.14, -0.06), Vector3(0.06, sh - 0.07, 0.06), "metal", dark, false)
			# seat + back
			p.box(Vector3(-w * 0.4, sh - 0.08, -d * 0.4), Vector3(w * 0.4, sh, d * 0.4), "carpet", c, false)
			p.box(Vector3(-w * 0.37, sh + 0.2, -d * 0.4), Vector3(w * 0.37, h, -d * 0.4 + 0.07), "carpet", c, false)
			p.box(Vector3(-0.03, sh, -d * 0.4), Vector3(0.03, sh + 0.22, -d * 0.4 + 0.04), "metal", dark, false)
			# armrests
			for sx: float in [-1.0, 1.0]:
				p.box(Vector3(sx * w * 0.4 - 0.02, sh + 0.17, -d * 0.2), Vector3(sx * w * 0.4 + 0.02, sh + 0.2, d * 0.2), "dark", Color(0.1, 0.1, 0.1), false)
				p.box(Vector3(sx * w * 0.4 - 0.015, sh, -0.01), Vector3(sx * w * 0.4 + 0.015, sh + 0.18, 0.03), "metal", dark, false)
			p.add_collider(Vector3(0, sh / 2, 0), Vector3(w * 0.9, sh, d * 0.9))
			p.add_collider(Vector3(0, (sh + h) / 2, -d * 0.4 + 0.03), Vector3(w * 0.75, h - sh, 0.08))
		"armchair":
			var sh := h * 0.45
			var arm := minf(0.17, w * 0.2)
			# base/legs
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					p.box(Vector3(sx * (w / 2 - 0.08) - 0.025, 0, sz * (d / 2 - 0.08) - 0.025), Vector3(sx * (w / 2 - 0.08) + 0.025, 0.1, sz * (d / 2 - 0.08) + 0.025), "oak", Color(0.5, 0.35, 0.25), false)
			p.box(Vector3(-w / 2, 0.08, -d / 2), Vector3(w / 2, sh - 0.12, d / 2), "carpet", c * 0.9, false)
			# seat cushion
			p.box(Vector3(-w / 2 + arm - 0.02, sh - 0.14, -d / 2 + 0.12), Vector3(w / 2 - arm + 0.02, sh, d / 2), "carpet", c, false)
			# backrest
			p.box(Vector3(-w / 2, 0.08, -d / 2), Vector3(w / 2, h, -d / 2 + 0.18), "carpet", c, false)
			# arms
			for sx: float in [-1.0, 1.0]:
				var x0 := sx * (w / 2 - arm)
				var x1 := sx * w / 2
				p.box(Vector3(minf(x0, x1), 0.08, -d / 2), Vector3(maxf(x0, x1), sh + 0.2, d / 2), "carpet", c, false)
			p.add_collider(Vector3(0, (sh + 0.2) / 2, 0), Vector3(w, sh + 0.2, d))
			p.add_collider(Vector3(0, (sh + h) / 2, -d / 2 + 0.09), Vector3(w, h - sh, 0.18))
