# Catalogue category "audio" (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"ultima40": {"name": "Speaker tower (Ultima 40)", "size": Vector3(0.2, 1.05, 0.3), "colorable": true, "color": Color(0.95, 0.95, 0.95), "solid": true},
	"av_receiver": {"name": "AV receiver", "size": Vector3(0.43, 0.16, 0.38), "colorable": true, "color": Color(0.12, 0.12, 0.13), "solid": true},
}

# driver at (x, y) on the front baffle (z = zf): dark ring + recessed cone (cone mesh pointing back)
static func _driver(p: Prop, x: float, y: float, zf: float, r: float, dome: bool) -> void:
	var dark := Color(0.12, 0.12, 0.13)
	var rm := CylinderMesh.new()
	rm.top_radius = r
	rm.bottom_radius = r
	rm.height = 0.02
	rm.radial_segments = 10
	rm.rings = 1
	p.mesh(rm, "dark", dark, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, y, zf)))
	if dome:
		p.ball(Vector3(x, y, zf + 0.008), Vector3(r * 0.6, r * 0.6, 0.012), "metal", Color(0.75, 0.7, 0.55), 8, 3)
	else:
		var cm := CylinderMesh.new()
		cm.top_radius = r * 0.15
		cm.bottom_radius = r * 0.8
		cm.height = 0.025
		cm.radial_segments = 10
		cm.rings = 1
		# top radius toward -z (recessed), wide end at the front
		p.mesh(cm, "dark", Color(0.25, 0.25, 0.27), Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, y, zf + 0.004)))

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var c := p.color
	match type:
		"ultima40":
			var foot := 0.05
			var plw := w + 0.06
			var pld := d + 0.06
			p.box(Vector3(-plw / 2, foot, -pld / 2), Vector3(plw / 2, foot + 0.025, pld / 2), "plinth", Color(0.2, 0.2, 0.2), false)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					p.cyl(Vector3(sx * (plw / 2 - 0.03), 0, sz * (pld / 2 - 0.03)), 0.004, 0.012, foot + 0.005, "metal", Color(0.6, 0.6, 0.62), 4, false)
			# cabinet (tapered back: slim top section)
			p.box(Vector3(-w / 2, foot + 0.02, -d / 2), Vector3(w / 2, h, d / 2), "stucco", c, false)
			p.box(Vector3(-w / 2 - 0.004, h - 0.025, -d / 2 - 0.004), Vector3(w / 2 + 0.004, h, d / 2 + 0.004), "stucco", c * 0.95, false)
			var zf := d / 2
			# front baffle trim (dark inset panel behind drivers)
			p.box(Vector3(-w / 2 + 0.02, foot + 0.1, zf - 0.01), Vector3(w / 2 - 0.02, h - 0.06, zf + 0.004), "stucco", c * 0.8, false)
			var r := w * 0.42
			_driver(p, 0, h - 0.13, zf + 0.004, w * 0.2, true)       # tweeter
			_driver(p, 0, h - 0.30, zf + 0.004, w * 0.32, false)     # midrange
			_driver(p, 0, h - 0.55, zf + 0.004, r, false)            # woofer 1
			_driver(p, 0, h - 0.85, zf + 0.004, r, false)            # woofer 2
			p.add_collider(Vector3(0, h / 2, 0), Vector3(plw, h, pld))
		"av_receiver":
			var dark := Color(0.06, 0.06, 0.07)
			var m := Color(0.7, 0.7, 0.72)
			var feet := 0.015
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					p.cyl(Vector3(sx * (w / 2 - 0.04), 0, sz * (d / 2 - 0.04)), 0.015, 0.015, feet + 0.003, "dark", dark, 6, false)
			p.box(Vector3(-w / 2, feet, -d / 2), Vector3(w / 2, h, d / 2), "stucco", c, false)   # "metal" x a dark colour comes out black
			var zf := d / 2
			# front plate
			p.box(Vector3(-w / 2, feet, zf - 0.015), Vector3(w / 2, h, zf), "stucco", c * 1.3, false)
			# display strip
			p.box(Vector3(-w * 0.32, h * 0.58, zf - 0.01), Vector3(w * 0.2, h * 0.88, zf + 0.004), "dark", Color(0.05, 0.12, 0.1), false)
			p.box(Vector3(-w * 0.28, h * 0.68, zf), Vector3(w * 0.12, h * 0.78, zf + 0.006), "glass", Color(0.3, 1.0, 0.6), false)
			# big volume knob
			var kr := h * 0.34
			var km := CylinderMesh.new()
			km.top_radius = kr
			km.bottom_radius = kr
			km.height = 0.03
			km.radial_segments = 10
			km.rings = 1
			p.mesh(km, "metal", m, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(w * 0.32, h * 0.5, zf + 0.012)))
			p.box(Vector3(w * 0.32 - 0.004, h * 0.5 + kr * 0.4, zf + 0.025), Vector3(w * 0.32 + 0.004, h * 0.5 + kr * 0.95, zf + 0.03), "dark", dark, false)
			# small buttons
			for i in 4:
				p.box(Vector3(-w * 0.32 + i * 0.045, h * 0.12, zf), Vector3(-w * 0.32 + i * 0.045 + 0.03, h * 0.3, zf + 0.008), "metal", m, false)
			for i in 2:
				p.cyl(Vector3(w * 0.1 + i * 0.04, h * 0.5 - 0.03, zf), 0.01, 0.01, 0.012, "metal", m, 6, false)
			p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))
