# Catalogue category "beds" (see catalog.gd for the module contract). Head at -z, foot toward +z.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"bed_single": {"name": "Single bed", "size": Vector3(0.95, 0.9, 2.05), "colorable": true, "color": Color(0.35, 0.5, 0.7), "solid": true},
	"bed_double": {"name": "Double bed", "size": Vector3(1.65, 1.0, 2.1), "colorable": true, "color": Color(0.75, 0.7, 0.8), "solid": true},
	"bed_bunk": {"name": "Bunk bed", "size": Vector3(0.95, 1.75, 2.05), "colorable": true, "color": Color(0.35, 0.5, 0.7), "solid": true},
}

static var _frame := Color(0.75, 0.55, 0.35)

# mattress + duvet + pillow(s) with its top at y = top, spanning w x d.
static func _bedding(p: Prop, top: float, w: float, d: float, pillows: int) -> void:
	var c := p.color
	p.box(Vector3(-w / 2 + 0.03, top - 0.2, -d / 2 + 0.04), Vector3(w / 2 - 0.03, top - 0.03, d / 2 - 0.03), "laminate", Color(0.92, 0.92, 0.9), false)
	# duvet over the lower 2/3
	p.box(Vector3(-w / 2 + 0.01, top - 0.1, -d / 2 + d * 0.3), Vector3(w / 2 - 0.01, top, d / 2 - 0.01), "carpet", c, false)
	var pw := (w - 0.12) / pillows
	for i in pillows:
		var cx := -w / 2 + 0.06 + pw * (i + 0.5)
		p.box(Vector3(cx - pw * 0.45, top - 0.1, -d / 2 + 0.08), Vector3(cx + pw * 0.45, top + 0.04, -d / 2 + 0.38), "laminate", Color(0.95, 0.95, 0.92), false)

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var fr := _frame
	match type:
		"bed_single", "bed_double":
			var base := 0.28   # slat height
			p.box(Vector3(-w / 2, 0.12, -d / 2), Vector3(w / 2, base, d / 2), "pine", fr, false)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					p.box(Vector3(sx * (w / 2 - 0.04) - 0.04, 0, sz * (d / 2 - 0.04) - 0.04), Vector3(sx * (w / 2 - 0.04) + 0.04, 0.2, sz * (d / 2 - 0.04) + 0.04), "pine", fr, false)
			_bedding(p, base + 0.28, w, d, 1 if type == "bed_single" else 2)
			# headboard (tall) and footboard (low)
			p.box(Vector3(-w / 2, 0.1, -d / 2), Vector3(w / 2, h, -d / 2 + 0.05), "pine", fr, false)
			p.box(Vector3(-w / 2, 0.1, d / 2 - 0.05), Vector3(w / 2, base + 0.4, d / 2), "pine", fr, false)
			p.add_collider(Vector3(0, (base + 0.3) / 2, 0), Vector3(w, base + 0.3, d))
			p.add_collider(Vector3(0, h / 2, -d / 2 + 0.025), Vector3(w, h, 0.05))
		"bed_bunk":
			var post := 0.07
			var lo := 0.3
			var hi := h * 0.62
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var cx := sx * (w / 2 - post / 2)
					var cz := sz * (d / 2 - post / 2)
					p.box(Vector3(cx - post / 2, 0, cz - post / 2), Vector3(cx + post / 2, h, cz + post / 2), "pine", fr, false)
			for lvl: float in [lo, hi]:
				p.box(Vector3(-w / 2, lvl - 0.1, -d / 2), Vector3(w / 2, lvl, d / 2), "pine", fr, false)
				_bedding(p, lvl + 0.18, w, d, 1)
				# side rails (long sides), higher on top bunk
				var rail := 0.3 if lvl == hi else 0.0
				if rail > 0.0:
					for sx: float in [-1.0, 1.0]:
						p.box(Vector3(sx * w / 2 - 0.015, lvl + 0.1, -d / 2), Vector3(sx * w / 2 + 0.015, lvl + 0.35, d / 2), "pine", fr, false)
			# ladder on the foot end (+z), at the right side
			var lx := w / 2 - 0.2
			for sx: float in [-0.12, 0.12]:
				p.box(Vector3(lx + sx - 0.02, 0, d / 2), Vector3(lx + sx + 0.02, hi + 0.3, d / 2 + 0.05), "pine", fr, false)
			var n := 5
			for i in n:
				var y := 0.2 + (hi - 0.1) * i / (n - 1)
				p.box(Vector3(lx - 0.13, y - 0.02, d / 2), Vector3(lx + 0.13, y + 0.02, d / 2 + 0.05), "pine", fr, false)
			p.add_collider(Vector3(0, (lo + 0.1) / 2, 0), Vector3(w, lo + 0.1, d))
			p.add_collider(Vector3(0, (hi + h) / 2 - 0.05, 0), Vector3(w, h - hi + 0.1, d))
			p.add_collider(Vector3(0, hi / 2, 0), Vector3(w * 0.95, hi, d * 0.95))
