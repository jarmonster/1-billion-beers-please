# Catalogue category "tables" (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"table_dining": {"name": "Dining table", "size": Vector3(1.6, 0.75, 0.9), "colorable": true, "color": Color(0.85, 0.7, 0.5), "solid": true},
	"table_coffee": {"name": "Coffee table", "size": Vector3(1.0, 0.42, 0.55), "colorable": true, "color": Color(0.7, 0.5, 0.35), "solid": true},
	"table_bistro": {"name": "Bistro table", "size": Vector3(0.6, 0.72, 0.6), "colorable": true, "color": Color(0.9, 0.9, 0.9), "solid": true},
}

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var c := p.color
	match type:
		"table_dining":
			var t := 0.05
			p.box(Vector3(-w / 2, h - t, -d / 2), Vector3(w / 2, h, d / 2), "oak", c, false)
			p.add_collider(Vector3(0, h - t / 2, 0), Vector3(w, t, d))
			var lg := 0.07
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var cx := sx * (w / 2 - 0.08)
					var cz := sz * (d / 2 - 0.08)
					p.box(Vector3(cx - lg / 2, 0, cz - lg / 2), Vector3(cx + lg / 2, h - t + 0.01, cz + lg / 2), "oak", c, false)
			# apron
			p.box(Vector3(-w / 2 + 0.06, h - t - 0.08, -d / 2 + 0.06), Vector3(w / 2 - 0.06, h - t + 0.01, d / 2 - 0.06), "oak", c * 0.85, false)
			p.add_collider(Vector3(0, (h - t) / 2, 0), Vector3(w - 0.1, h - t, d - 0.1))
		"table_coffee":
			var t := 0.04
			p.box(Vector3(-w / 2, h - t, -d / 2), Vector3(w / 2, h, d / 2), "oak", c, false)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var cx := sx * (w / 2 - 0.06)
					var cz := sz * (d / 2 - 0.06)
					p.box(Vector3(cx - 0.03, 0, cz - 0.03), Vector3(cx + 0.03, h - t + 0.01, cz + 0.03), "oak", c * 0.85, false)
			p.box(Vector3(-w / 2 + 0.05, 0.08, -d / 2 + 0.05), Vector3(w / 2 - 0.05, 0.11, d / 2 - 0.05), "oak", c * 0.85, false)
			p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))
		"table_bistro":
			var r := minf(w, d) / 2
			p.cyl(Vector3(0, 0, 0), r * 0.55, r * 0.6, 0.03, "metal", Color(0.3, 0.3, 0.32), 12, false)
			p.cyl(Vector3(0, 0.03, 0), 0.025, 0.025, h - 0.06, "metal", Color(0.3, 0.3, 0.32), 6, false)
			p.cyl(Vector3(0, h - 0.04, 0), r, r, 0.04, "oak", c, 14, false)
			p.add_collider(Vector3(0, h / 2, 0), Vector3(r * 1.5, h, r * 1.5))
