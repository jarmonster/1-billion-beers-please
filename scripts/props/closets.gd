# Catalogue category "closets" (see catalog.gd for the module contract).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"wardrobe": {"name": "Wardrobe (2 doors)", "size": Vector3(1.0, 2.0, 0.55), "colorable": true, "color": Color(0.9, 0.85, 0.75), "solid": true},
	"cabinet_tall": {"name": "Tall cabinet", "size": Vector3(0.45, 1.8, 0.4), "colorable": true, "color": Color(0.85, 0.85, 0.85), "solid": true},
	"drawers": {"name": "Chest of drawers", "size": Vector3(0.9, 0.9, 0.48), "colorable": true, "color": Color(0.85, 0.7, 0.5), "solid": true},
}

static func _handle(p: Prop, x: float, y: float, z: float, vertical: bool) -> void:
	var m := Color(0.7, 0.7, 0.72)
	if vertical:
		p.box(Vector3(x - 0.012, y - 0.07, z), Vector3(x + 0.012, y + 0.07, z + 0.03), "metal", m, false)
	else:
		p.box(Vector3(x - 0.07, y - 0.012, z), Vector3(x + 0.07, y + 0.012, z + 0.03), "metal", m, false)

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var c := p.color
	match type:
		"wardrobe", "cabinet_tall":
			var foot := 0.06
			p.box(Vector3(-w / 2, foot, -d / 2), Vector3(w / 2, h, d / 2 - 0.02), "pine", c, false)
			p.box(Vector3(-w / 2 - 0.01, h - 0.05, -d / 2 - 0.01), Vector3(w / 2 + 0.01, h, d / 2 + 0.01), "pine", c * 0.9, false)
			p.box(Vector3(-w / 2 + 0.02, 0, -d / 2 + 0.02), Vector3(w / 2 - 0.02, foot + 0.02, d / 2 - 0.04), "dark", Color(0.25, 0.2, 0.18), false)
			var doors := 2 if type == "wardrobe" else 1
			var dw := (w - 0.04) / doors
			for i in doors:
				var x0 := -w / 2 + 0.02 + dw * i
				p.box(Vector3(x0 + 0.005, foot + 0.02, d / 2 - 0.04), Vector3(x0 + dw - 0.005, h - 0.07, d / 2), "pine", c * 1.05, false)
				# panel inset (slightly darker, proud)
				p.box(Vector3(x0 + 0.06, foot + 0.1, d / 2 - 0.02), Vector3(x0 + dw - 0.06, h - 0.15, d / 2 + 0.004), "pine", c * 0.88, false)
				var hx := (x0 + dw - 0.05) if (i == 0 and doors == 2) else (x0 + 0.05)
				_handle(p, hx, h * 0.5, d / 2, true)
			if doors == 2:
				p.box(Vector3(-0.004, foot + 0.02, d / 2 - 0.02), Vector3(0.004, h - 0.07, d / 2 + 0.006), "dark", Color(0.3, 0.25, 0.2), false)
			p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))
		"drawers":
			p.box(Vector3(-w / 2, 0.06, -d / 2), Vector3(w / 2, h - 0.03, d / 2 - 0.02), "oak", c, false)
			p.box(Vector3(-w / 2 - 0.015, h - 0.04, -d / 2 - 0.01), Vector3(w / 2 + 0.015, h, d / 2 + 0.015), "oak", c * 1.05, false)
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					p.box(Vector3(sx * (w / 2 - 0.05) - 0.025, 0, sz * (d / 2 - 0.05) - 0.025), Vector3(sx * (w / 2 - 0.05) + 0.025, 0.1, sz * (d / 2 - 0.05) + 0.025), "oak", c * 0.8, false)
			var n := 4
			var avail := h - 0.14
			var dh := avail / n
			for i in n:
				var y0 := 0.08 + dh * i
				p.box(Vector3(-w / 2 + 0.03, y0 + 0.01, d / 2 - 0.04), Vector3(w / 2 - 0.03, y0 + dh - 0.01, d / 2), "oak", c * 0.92, false)
				_handle(p, 0.0, y0 + dh / 2, d / 2, false)
			p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))
