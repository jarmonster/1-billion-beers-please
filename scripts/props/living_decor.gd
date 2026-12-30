# Catalogue category "living_decor" (contract: catalog.gd): what makes the attic living room lived in (designs
# data/living_1..3.json). Sizes are stretchable where it says so; lamps carry their own small warm light.
# Hanging things (lr_lantern, lr_hanging): origin at their lower end, the cord runs up to size.y.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Storage = preload("res://scripts/props/storage.gd")
const Living = preload("res://scripts/props/living.gd")   # its soft upholstery
const Decor = preload("res://scripts/props/decor.gd")     # its painted pictures

const ITEMS := {
	"lr_rug1": {"name": "Oriental rug", "size": Vector3(2.6, 0.026, 1.8), "colorable": true, "color": Color(0.55, 0.12, 0.1), "solid": false},
	"lr_rug2": {"name": "Striped jute rug", "size": Vector3(2.6, 0.026, 1.8), "colorable": true, "color": Color(0.72, 0.6, 0.4), "solid": false},
	"lr_rug3": {"name": "Round rug", "size": Vector3(2.0, 0.026, 2.0), "colorable": true, "color": Color(0.14, 0.22, 0.5), "solid": false},
	"lr_lamp1": {"name": "Floor lamp", "size": Vector3(0.45, 1.6, 0.45), "colorable": true, "color": Color(1.0, 0.72, 0.4), "solid": true},
	"lr_lamp2": {"name": "Paper lamp", "size": Vector3(0.45, 1.1, 0.45), "colorable": true, "color": Color(1.0, 0.86, 0.6), "solid": true},
	"lr_lamp3": {"name": "Lava lamp", "size": Vector3(0.16, 0.45, 0.16), "colorable": true, "color": Color(1.0, 0.25, 0.55), "solid": false},
	"lr_lantern": {"name": "Paper lantern", "size": Vector3(0.45, 1.0, 0.45), "colorable": true, "color": Color(1.0, 0.7, 0.35), "solid": false},
	"lr_shelf": {"name": "Bookshelf", "size": Vector3(1.0, 1.7, 0.32), "colorable": true, "color": Color(0.75, 0.52, 0.32), "solid": true},
	"lr_records": {"name": "Record player and LPs", "size": Vector3(1.1, 0.85, 0.42), "colorable": true, "color": Color(0.7, 0.5, 0.3), "solid": true},
	"lr_coffee_crate": {"name": "Crate coffee table", "size": Vector3(1.1, 0.4, 0.6), "colorable": true, "color": Color(0.8, 0.62, 0.42), "solid": true},
	"lr_coffee_pallet": {"name": "Pallet coffee table", "size": Vector3(1.2, 0.32, 0.6), "colorable": true, "color": Color(0.85, 0.7, 0.48), "solid": true},
	"lr_top1": {"name": "Tea things", "size": Vector3(0.7, 0.2, 0.4), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_top2": {"name": "Magazines and candles", "size": Vector3(0.7, 0.2, 0.4), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_top3": {"name": "Pizza box and bottles", "size": Vector3(0.8, 0.25, 0.45), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_beanbag": {"name": "Bean bag", "size": Vector3(0.9, 0.7, 0.9), "colorable": true, "color": Color(0.85, 0.3, 0.12), "solid": true},
	"lr_pouf": {"name": "Pouf", "size": Vector3(0.55, 0.38, 0.55), "colorable": true, "color": Color(0.6, 0.35, 0.18), "solid": true},
	"lr_cushions": {"name": "Sofa cushions", "size": Vector3(0.9, 0.36, 0.25), "colorable": true, "color": Color(0.9, 0.6, 0.15), "solid": false},
	"lr_throw": {"name": "Folded blanket", "size": Vector3(0.6, 0.12, 0.7), "colorable": true, "color": Color(0.2, 0.45, 0.45), "solid": false},
	"lr_basket": {"name": "Basket of blankets", "size": Vector3(0.55, 0.65, 0.55), "colorable": true, "color": Color(0.6, 0.15, 0.15), "solid": true},
	"lr_monstera": {"name": "Big leaf plant", "size": Vector3(0.8, 1.3, 0.8), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_palm": {"name": "Potted palm", "size": Vector3(0.9, 1.8, 0.9), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_hanging": {"name": "Hanging plant", "size": Vector3(0.45, 1.2, 0.45), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_pots": {"name": "Small pots", "size": Vector3(0.7, 0.3, 0.18), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_clothes_rack": {"name": "Clothes rack", "size": Vector3(1.2, 1.6, 0.5), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_console": {"name": "Games console corner", "size": Vector3(0.7, 0.6, 0.45), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_guitar": {"name": "Guitar on a stand", "size": Vector3(0.4, 1.05, 0.3), "colorable": true, "color": Color(0.85, 0.5, 0.18), "solid": true},
	"lr_curtains": {"name": "Curtains", "size": Vector3(2.4, 1.8, 0.025), "colorable": true, "color": Color(0.55, 0.1, 0.1), "solid": false, "wall": true},
	"lr_armchair": {"name": "Soft armchair", "size": Vector3(0.95, 0.88, 0.88), "colorable": true, "color": Color(0.2, 0.42, 0.24), "solid": true},
	"lr_lowtable": {"name": "Low table with things", "size": Vector3(1.0, 0.55, 0.55), "colorable": true, "color": Color(0.85, 0.62, 0.4), "solid": true},
	"lr_boardgame": {"name": "Board game table", "size": Vector3(0.9, 0.4, 0.9), "colorable": true, "color": Color(0.85, 0.65, 0.42), "solid": true},
	"lr_floorcushion": {"name": "Floor cushion", "size": Vector3(0.6, 0.18, 0.6), "colorable": true, "color": Color(0.75, 0.45, 0.12), "solid": false},
	"lr_foosball": {"name": "Table football", "size": Vector3(1.2, 0.9, 0.62), "colorable": true, "color": Color(0.8, 0.6, 0.35), "solid": true},
	"lr_desk": {"name": "Desk with laptop", "size": Vector3(1.2, 1.15, 0.6), "colorable": true, "color": Color(0.85, 0.65, 0.42), "solid": true},
	"lr_airer": {"name": "Clothes horse with laundry", "size": Vector3(1.1, 1.0, 0.6), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_books": {"name": "Books lying about", "size": Vector3(0.9, 0.25, 0.8), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_shoes": {"name": "Shoes and socks", "size": Vector3(0.9, 0.2, 0.7), "colorable": false, "color": Color.WHITE, "solid": false},
	"lr_boxes": {"name": "Cardboard boxes", "size": Vector3(0.8, 0.75, 0.6), "colorable": false, "color": Color.WHITE, "solid": true},
	"lr_tapestry1": {"name": "Tapestry, medallion", "size": Vector3(2.0, 1.5, 0.03), "colorable": true, "color": Color(0.6, 0.14, 0.12), "solid": false, "wall": true},
	"lr_tapestry2": {"name": "Tapestry, sun and hills", "size": Vector3(2.0, 1.5, 0.03), "colorable": true, "color": Color(0.16, 0.34, 0.24), "solid": false, "wall": true},
	"lr_tapestry3": {"name": "Big flag", "size": Vector3(2.0, 1.3, 0.03), "colorable": true, "color": Color(0.14, 0.22, 0.55), "solid": false, "wall": true},
	"lr_frames": {"name": "Group of frames", "size": Vector3(2.0, 1.2, 0.03), "colorable": true, "color": Color(0.3, 0.18, 0.1), "solid": false, "wall": true},
	"lr_fairy": {"name": "String lights", "size": Vector3(2.4, 0.35, 0.05), "colorable": true, "color": Color(1.0, 0.75, 0.35), "solid": false, "wall": true},
}

const BLACK := Color(0.7, 0.7, 0.75)   # on "dark"
const CHROME := Color(4.5, 4.7, 5.0)   # on "metal"
const WOOD := Color(0.8, 0.62, 0.45)   # on "oak"
const CREAM := Color(0.95, 0.9, 0.75)
const BOOKS := [Color(1.5, 0.35, 0.3), Color(0.35, 0.7, 1.4), Color(1.6, 1.3, 0.4), Color(0.45, 1.1, 0.55), Color(1.6, 1.55, 1.4), Color(1.1, 0.45, 1.0), Color(1.6, 0.8, 0.3)]

static var _glows := {}

static func build(type: String, p: Prop) -> void:
	var s := p.size
	var c := p.color
	p.exact = type.begins_with("lr_rug")
	match type:
		"lr_rug1": _rug1(p, s.x / 2, s.z / 2, c)
		"lr_rug2": _rug2(p, s.x / 2, s.z / 2, c)
		"lr_rug3": _rug3(p, s.x / 2, c)
		"lr_lamp1":
			p.cyl(Vector3.ZERO, 0.17, 0.15, 0.04, "dark", BLACK, 8, false)
			p.cyl(Vector3(0, 0.03, 0), 0.018, 0.018, s.y - 0.3, "metal", CHROME * 0.6, 6, false)
			_shine(p, _cone(0.23, 0.14, 0.3, 8), c * 0.95, Vector3(0, s.y - 0.16, 0))
			_light(p, Vector3(0, s.y - 0.2, 0), 2.0, 3.5)
			p.add_collider(Vector3(0, s.y / 2, 0), Vector3(0.3, s.y, 0.3))
		"lr_lamp2":
			for i in 3:
				var a := i * TAU / 3.0
				_rod(p, Vector3(cos(a) * 0.2, 0, sin(a) * 0.2), Vector3(0, 0.55, 0), 0.015, "oak", WOOD)
			_shine(p, _cone(0.17, 0.17, 0.5, 8), c * 0.92, Vector3(0, 0.82, 0))
			for y: float in [0.68, 0.82, 0.96]:
				p.cyl(Vector3(0, y, 0), 0.174, 0.174, 0.008, "oak", WOOD * 0.8, 8, false)
			_light(p, Vector3(0, 0.85, 0), 1.8, 3.0)
			p.add_collider(Vector3(0, 0.55, 0), Vector3(0.36, 1.1, 0.36))
		"lr_lamp3":
			p.cyl(Vector3.ZERO, 0.075, 0.045, 0.12, "metal", CHROME * 0.6, 8, false)
			_shine(p, _cone(0.058, 0.035, 0.24, 8), c * 0.6, Vector3(0, 0.24, 0))
			for b: Array in [[0.17, 0.04], [0.26, 0.028], [0.32, 0.018]]:
				_shine(p, _sphere(b[1]), Color(1.0, 0.85, 0.3), Vector3(0.012, b[0], 0.032))
			p.cyl(Vector3(0, 0.36, 0), 0.04, 0.02, 0.07, "metal", CHROME * 0.6, 8, false)
			_light(p, Vector3(0, 0.3, 0.08), 0.5, 1.4, c)
		"lr_lantern":
			_shine(p, _sphere(0.22), c * 0.95, Vector3(0, 0.2, 0), Vector3(1, 0.85, 1))
			for y: float in [0.08, 0.2, 0.32]:
				var r := 0.222 * sqrt(maxf(0.0, 1.0 - pow((y - 0.2) / 0.187, 2.0)))
				p.cyl(Vector3(0, y, 0), r + 0.003, r + 0.003, 0.006, "oak", WOOD, 8, false)
			p.box(Vector3(-0.007, 0.38, -0.007), Vector3(0.007, s.y, 0.007), "dark", BLACK, false)
			_light(p, Vector3(0, 0.1, 0), 1.1, 3.0)
		"lr_shelf": _shelf(p, s.x / 2, s.y, s.z / 2, c)
		"lr_records": _records(p, c)
		"lr_coffee_crate":
			var b := Storage.Batch.new()
			for x: float in [-0.33, 0.33]:
				Storage.crate(b, Transform3D(Basis(Vector3.UP, x * 0.12) * Basis.from_scale(Vector3(1, 1.2, 0.95)), Vector3(x, 0, 0)), Color(0.9, 0.7, 0.35) if x < 0 else Color(1.0, 0.45, 0.3))
			b.commit(p)
			for i in 4:
				p.box(Vector3(-0.55, 0.34, -0.3 + i * 0.152), Vector3(0.55, 0.395 + (i % 2) * 0.004, -0.155 + i * 0.152), "pine", c * (1.0 if i % 2 else 0.85), false)
			p.add_collider(Vector3(0, 0.2, 0), Vector3(1.1, 0.4, 0.6))
		"lr_coffee_pallet":
			for y: float in [0.0, 0.16]:
				for x: float in [-0.55, -0.05, 0.45]:
					p.box(Vector3(x, y + 0.02, -0.29), Vector3(x + 0.1, y + 0.12, 0.29), "pine", c * 0.6, false)
				for i in 5:
					p.box(Vector3(-0.6, y + 0.12, -0.3 + i * 0.128), Vector3(0.6, y + 0.155, -0.212 + i * 0.128), "pine", c * (1.0 if i % 2 else 0.88), false)
				for z: float in [-0.29, 0.21]:
					p.box(Vector3(-0.6, y, z), Vector3(0.6, y + 0.02, z + 0.08), "pine", c * 0.7, false)
			p.add_collider(Vector3(0, 0.16, 0), Vector3(1.2, 0.32, 0.6))
		"lr_top1":
			p.box(Vector3(-0.3, 0, -0.15), Vector3(0.08, 0.02, 0.14), "oak", WOOD * 0.7, false)   # tray
			p.ball(Vector3(-0.18, 0.09, -0.02), Vector3(0.09, 0.07, 0.09), "ceramic", Color(0.5, 0.9, 1.0))
			_rod(p, Vector3(-0.11, 0.08, -0.02), Vector3(-0.04, 0.14, -0.02), 0.012, "ceramic", Color(0.5, 0.9, 1.0))
			for at: Array in [[0.0, 0.07, Color(1.2, 0.35, 0.3)], [0.2, -0.08, Color(1.1, 0.95, 0.4)]]:
				p.cyl(Vector3(at[0], 0.02 if at[0] < 0.08 else 0.0, at[1]), 0.04, 0.045, 0.09, "ceramic", at[2], 8, false)
			p.box(Vector3(0.14, 0, 0.02), Vector3(0.33, 0.035, 0.17), "carpet", BOOKS[1], false)
		"lr_top2":
			for i in 3:
				p.box(Vector3(-0.32 + i * 0.015, i * 0.012, -0.12 + i * 0.02), Vector3(-0.06 + i * 0.015, (i + 1) * 0.012, 0.1 + i * 0.02), "carpet", BOOKS[(i * 2 + 1) % 7], false)
			for at: Array in [[0.06, -0.08, 0.14], [0.14, 0.0, 0.09], [0.04, 0.06, 0.07]]:
				p.cyl(Vector3(at[0], 0, at[1]), 0.025, 0.025, at[2], "ceramic", CREAM, 6, false)
				_shine(p, _cone(0.011, 0.001, 0.035, 5), Color(1.0, 0.75, 0.25), Vector3(at[0], at[2] + 0.02, at[1]))
			p.box(Vector3(0.2, 0, 0.05), Vector3(0.34, 0.022, 0.1), "dark", BLACK, false)   # remote
		"lr_top3":
			for i in 2:
				p.box(Vector3(-0.36 + i * 0.02, i * 0.04, -0.18), Vector3(0.0 + i * 0.02, i * 0.04 + 0.038, 0.17), "trim", Color(0.85, 0.68, 0.45) * (1.0 - i * 0.12), false)
			p.cyl(Vector3(-0.17, 0.079, 0), 0.09, 0.09, 0.004, "trim", Color(1.1, 0.2, 0.15), 10, false)
			for at: Vector2 in [Vector2(0.1, -0.1), Vector2(0.2, 0.06), Vector2(0.33, -0.04)]:
				p.cyl(Vector3(at.x, 0, at.y), 0.032, 0.032, 0.17, "bottle", Color(1.2, 0.8, 0.4), 6, false)
				p.cyl(Vector3(at.x, 0.17, at.y), 0.013, 0.013, 0.07, "bottle", Color(1.2, 0.8, 0.4), 6, false)
			p.box(Vector3(0.04, 0, 0.1), Vector3(0.16, 0.035, 0.18), "dark", BLACK, false)
		"lr_beanbag":
			_beanbag(p, c * 1.9)
			p.add_collider(Vector3(0, 0.22, 0), Vector3(0.75, 0.44, 0.75))
		"lr_pouf":
			var f := c * 1.9
			p.cyl(Vector3(0, 0, 0), 0.25, 0.275, 0.18, "carpet", f * 0.85, 10, false)
			p.cyl(Vector3(0, 0.18, 0), 0.275, 0.23, 0.18, "carpet", f, 10, false)
			p.cyl(Vector3(0, 0.36, 0), 0.05, 0.04, 0.02, "carpet", f * 0.6, 8, false)
			p.add_collider(Vector3(0, 0.19, 0), Vector3(0.5, 0.38, 0.5))
		"lr_cushions":
			for i in 2:
				var x := -0.24 + i * 0.48
				var xf := Transform3D(Basis(Vector3.BACK, 0.22 - i * 0.5) * Basis(Vector3.RIGHT, -0.18), Vector3(x, 0.18, 0))
				p.mesh(_box(Vector3(0.36, 0.34, 0.11)), "carpet", c * (1.9 if i == 0 else 1.1), xf)
				p.mesh(_box(Vector3(0.3, 0.05, 0.116)), "carpet", CREAM * 1.6, xf)
		"lr_throw":
			p.box(Vector3(-0.3, 0, -0.35), Vector3(0.3, 0.06, 0.35), "carpet", c * 1.9, false)
			p.box(Vector3(-0.28, 0.06, -0.3), Vector3(0.24, 0.11, 0.3), "carpet", c * 1.6, false)
			for i in 3:
				p.box(Vector3(-0.285, 0.108, -0.24 + i * 0.2), Vector3(0.245, 0.118, -0.17 + i * 0.2), "carpet", CREAM * 1.6, false)
		"lr_basket":
			p.cyl(Vector3.ZERO, 0.22, 0.27, 0.36, "carpet", Color(1.2, 0.85, 0.45), 10, false)
			p.cyl(Vector3(0, 0.34, 0), 0.285, 0.285, 0.04, "oak", WOOD * 0.8, 10, false)
			for i in 3:
				var a := Vector3(-0.1 + i * 0.1, 0.2, -0.04 + (i % 2) * 0.09)
				var col: Color = c * 1.9 if i != 1 else CREAM * 1.5
				_rod(p, a, a + Vector3((i - 1) * 0.1, 0.42 - (i % 2) * 0.07, 0), 0.085, "carpet", col, 8)
			p.add_collider(Vector3(0, 0.25, 0), Vector3(0.5, 0.5, 0.5))
		"lr_monstera":
			_pot(p, Vector3.ZERO, 0.2, 0.34, Color(0.75, 0.36, 0.2))
			for i in 13:
				var a := i * 2.4
				var h := 0.55 + (i % 5) * 0.17
				var r := 0.16 + (i % 3) * 0.08
				var tip := Vector3(cos(a) * r, h, sin(a) * r)
				_rod(p, Vector3(0, 0.3, 0), tip, 0.01, "leaves", Color(0.4, 0.55, 0.3))
				_leaf(p, tip, a, 0.19 + (i % 2) * 0.04, 0.14, -0.35, Color(0.35, 0.75, 0.3) if i % 3 else Color(0.55, 0.95, 0.4))
			p.add_collider(Vector3(0, 0.3, 0), Vector3(0.45, 0.6, 0.45))
		"lr_palm":
			_pot(p, Vector3.ZERO, 0.22, 0.38, Color(0.9, 0.88, 0.8))
			var top := Vector3(0.03, s.y - 0.45, 0)
			_rod(p, Vector3(0, 0.34, 0), top, 0.04, "oak", WOOD * 0.6)
			for i in 11:
				var a := i * TAU / 11.0
				var out := Vector3(cos(a), 0, sin(a))
				var mid := top + out * 0.24 + Vector3(0, 0.22 + (i % 3) * 0.08, 0)
				_leaf(p, (top + mid) / 2, a, 0.19, 0.045, 0.8, Color(0.45, 0.85, 0.35))
				_leaf(p, mid + out * 0.15, a, 0.21, 0.06, -0.45, Color(0.35, 0.7, 0.3))
			p.add_collider(Vector3(0, 0.6, 0), Vector3(0.4, 1.2, 0.4))
		"lr_hanging":
			_pot(p, Vector3(0, 0.26, 0), 0.12, 0.18, Color(0.8, 0.45, 0.25))
			for i in 3:
				var a := i * TAU / 3.0
				_rod(p, Vector3(cos(a) * 0.11, 0.42, sin(a) * 0.11), Vector3(0, 0.75, 0), 0.004, "trim", CREAM)
			p.box(Vector3(-0.007, 0.74, -0.007), Vector3(0.007, s.y, 0.007), "trim", CREAM, false)
			for i in 6:
				var a := i * TAU / 6.0 + 0.3
				for j in 3 + i % 3:
					_leaf(p, Vector3(cos(a) * (0.15 + 0.012 * j), 0.4 - j * 0.09, sin(a) * (0.15 + 0.012 * j)), a + j, 0.065, 0.045, -0.9, Color(0.4, 0.8, 0.35))
				_leaf(p, Vector3(cos(a) * 0.08, 0.48, sin(a) * 0.08), a, 0.1, 0.06, 0.3, Color(0.5, 0.95, 0.4))
		"lr_pots":
			for i in 4:
				var x := -0.27 + i * 0.18
				_pot(p, Vector3(x, 0, 0), 0.055, 0.09 + (i % 2) * 0.03, Color(0.8, 0.4, 0.22) if i % 2 else Color(0.9, 0.9, 0.85))
				var y := 0.09 + (i % 2) * 0.03
				if i % 2 == 0:   # cactus
					p.ball(Vector3(x, y + 0.06, 0), Vector3(0.035, 0.08, 0.035), "leaves", Color(0.4, 0.8, 0.45))
					p.ball(Vector3(x + 0.035, y + 0.07, 0), Vector3(0.018, 0.035, 0.018), "leaves", Color(0.4, 0.8, 0.45))
				else:
					for k in 5:
						_leaf(p, Vector3(x + cos(k * 1.26) * 0.035, y + 0.05, sin(k * 1.26) * 0.035), k * 1.26, 0.05, 0.03, 0.5, Color(0.5, 0.95, 0.4))
		"lr_clothes_rack": _clothes(p)
		"lr_console": _console(p)
		"lr_guitar":
			var lean := Basis(Vector3.RIGHT, -0.14)
			var at := func(v: Vector3) -> Vector3: return lean * v + Vector3(0, 0.12, 0.04)
			for d: Array in [[0.18, 0.17, c], [0.42, 0.13, c]]:
				p.mesh(_cone(d[1], d[1], 0.09, 10), "oak", d[2], Transform3D(lean * Basis(Vector3.RIGHT, PI / 2), at.call(Vector3(0, d[0], 0))))
			p.mesh(_cone(0.05, 0.05, 0.096, 10), "dark", BLACK, Transform3D(lean * Basis(Vector3.RIGHT, PI / 2), at.call(Vector3(0, 0.31, 0))))
			p.mesh(_box(Vector3(0.055, 0.42, 0.03)), "oak", WOOD * 0.5, Transform3D(lean, at.call(Vector3(0, 0.73, 0.03))))
			p.mesh(_box(Vector3(0.09, 0.13, 0.03)), "oak", c * 0.7, Transform3D(lean, at.call(Vector3(0, 0.99, 0.03))))
			for x: float in [-0.14, 0.14]:
				_rod(p, Vector3(x, 0, 0.14), Vector3(0, 0.3, -0.05), 0.012, "dark", BLACK)
			_rod(p, Vector3(0, 0, -0.15), Vector3(0, 0.3, -0.05), 0.012, "dark", BLACK)
			p.add_collider(Vector3(0, 0.5, 0), Vector3(0.36, 1.0, 0.26))
		"lr_armchair": _armchair(p, c)
		"lr_lowtable": _lowtable(p, c)
		"lr_boardgame": _boardgame(p, c)
		"lr_floorcushion":
			Living._soft(p, Vector3(-0.3, 0.0, -0.3), Vector3(0.3, 0.17, 0.3), "carpet", c * 1.9, 0.14, 0.03)
			p.cyl(Vector3(0, 0.135, 0), 0.035, 0.028, 0.012, "carpet", c, 8, false)
		"lr_foosball": _foosball(p, c)
		"lr_desk": _desk(p, c)
		"lr_airer": _airer(p)
		"lr_books": _books(p)
		"lr_shoes": _shoes(p)
		"lr_boxes": _boxes(p)
		"lr_tapestry1", "lr_tapestry2", "lr_tapestry3": _tapestry(p, int(type.right(1)), s.x / 2, s.y, c)
		"lr_frames": _frames(p, s.x, s.y, c)
		"lr_curtains": _curtains(p, s.x / 2, s.y, c)
		"lr_fairy": _fairy(p, s.x, s.y, c)

# ---------- pieces ----------

static func _flat(p: Prop, x: float, z: float, y: float, tint: Color) -> void:   # one rug layer, top at y
	p.box(Vector3(-x, 0.008, -z), Vector3(x, y, z), "carpet", tint, false)

static func _rug1(p: Prop, x: float, z: float, c: Color) -> void:
	var f := c * 1.9
	_flat(p, x, z, 0.016, f)
	_flat(p, x - 0.08, z - 0.08, 0.018, CREAM * 1.4)
	_flat(p, x - 0.14, z - 0.14, 0.020, Color(0.3, 0.4, 0.8))
	_flat(p, x - 0.24, z - 0.24, 0.022, f * 1.1)
	for d: Array in [[0.0, z * 0.6, CREAM * 1.4, 0.023], [0.0, z * 0.42, Color(0.3, 0.4, 0.8), 0.024], [0.0, z * 0.22, Color(1.8, 1.2, 0.4), 0.025],
			[-x * 0.58, z * 0.22, CREAM * 1.4, 0.023], [x * 0.58, z * 0.22, CREAM * 1.4, 0.023]]:
		p.mesh(_box(Vector3(d[1], 0.008, d[1])), "carpet", d[2], Transform3D(Basis(Vector3.UP, PI / 4), Vector3(d[0], float(d[3]) - 0.004, 0)))
	for i in int(z * 2 / 0.09):   # fringe
		for sx: float in [-1.0, 1.0]:
			var zz := -z + 0.03 + i * 0.09
			p.box(Vector3(sx * x, 0.008, zz), Vector3(sx * (x + 0.07), 0.014, zz + 0.025), "carpet", CREAM * 1.5, false)

static func _rug2(p: Prop, x: float, z: float, c: Color) -> void:
	_flat(p, x, z, 0.016, c * 1.7)
	var cols := [Color(0.2, 0.42, 0.3), Color(0.85, 0.6, 0.15), CREAM, Color(0.6, 0.22, 0.14)]
	var i := 0
	var a := -x + 0.16
	while a < x - 0.2:
		var w := 0.05 if i % 2 else 0.14
		p.box(Vector3(a, 0.008, -z + 0.001), Vector3(a + w, 0.019, z - 0.001), "carpet", (cols[i % 4] as Color) * 1.7, false)
		a += w + 0.13
		i += 1
	for sx: float in [-1.0, 1.0]:
		for k in int(z * 2 / 0.08):
			var zz := -z + 0.02 + k * 0.08
			p.box(Vector3(sx * x, 0.008, zz), Vector3(sx * (x + 0.08), 0.013, zz + 0.02), "carpet", c * 2.0, false)

static func _rug3(p: Prop, r: float, c: Color) -> void:
	var cols: Array[Color] = [c, Color(0.9, 0.6, 0.12), c, CREAM, Color(0.75, 0.18, 0.2)]
	for i in 5:
		p.cyl(Vector3(0, 0.008, 0), r * (1.0 - i * 0.2), r * (1.0 - i * 0.2), 0.008 + i * 0.0025, "carpet", cols[i] * 1.8, 20, false)

# One round sack, smooth: wide at the floor, pushed up into a back at -z, a soft hollow to sit in.
static func _beanbag(p: Prop, tint: Color) -> void:
	var rings := [[0.25, 0.0, 0.0], [0.39, 0.025, 0.0], [0.455, 0.11, 0.01], [0.46, 0.21, 0.05], [0.41, 0.3, 0.12], [0.31, 0.36, 0.2], [0.19, 0.37, 0.18], [0.08, 0.34, 0.1]]   # radius, y, lift at the back
	var n := 18
	var pts: Array = []
	for r: Array in rings:
		var ring := PackedVector3Array()
		for i in n:
			var a := i * TAU / n
			var back := smoothstep(-0.5, 1.0, -sin(a))
			ring.append(Vector3(cos(a) * r[0], r[1] + r[2] * back * 1.5, sin(a) * r[0] - r[2] * 0.35))
		pts.append(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var last := rings.size() - 1
	for i in n:
		var j := (i + 1) % n
		for k in last:
			for v: Vector3 in [pts[k][i], pts[k][j], pts[k + 1][j], pts[k][i], pts[k + 1][j], pts[k + 1][i]]:
				st.add_vertex(v)
		for v: Vector3 in [pts[last][i], pts[last][j], Vector3(0, 0.33, -0.03)]:
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	p.mesh(st.commit(), "carpet", tint)

static func _armchair(p: Prop, c: Color) -> void:
	var t := c * 1.25
	for x: float in [-0.36, 0.36]:
		for z: float in [-0.32, 0.32]:
			_rod(p, Vector3(x, 0, z), Vector3(x, 0.1, z), 0.028, "oak", WOOD * 0.6, 8)
	Living._soft(p, Vector3(-0.42, 0.08, -0.4), Vector3(0.42, 0.31, 0.41), "curtain", t * 0.75, 0.1)
	Living._soft(p, Vector3(-0.4, 0.12, -0.44), Vector3(0.4, 0.74, -0.22), "curtain", t * 0.85, 0.1)
	_rod(p, Vector3(-0.33, 0.72, -0.33), Vector3(0.33, 0.72, -0.33), 0.11, "curtain", t * 0.9, 12)
	for x: float in [-0.33, 0.33]:
		p.ball(Vector3(x, 0.72, -0.33), Vector3(0.11, 0.11, 0.11), "carpet", c * 1.9, 12, 6)
		Living._soft(p, Vector3(x - 0.12, 0.1, -0.3), Vector3(x + 0.12, 0.54, 0.42), "curtain", t * 0.85, 0.09)
		_rod(p, Vector3(x * 1.04, 0.53, -0.25), Vector3(x * 1.04, 0.53, 0.37), 0.12, "curtain", t, 12)
		p.ball(Vector3(x * 1.04, 0.53, 0.37), Vector3(0.12, 0.12, 0.07), "carpet", c * 1.9, 12, 6)
	Living._soft(p, Vector3(-0.23, 0.27, -0.24), Vector3(0.23, 0.48, 0.43), "curtain", t * 1.1, 0.09, -0.02)
	Living._soft(p, Vector3(-0.25, 0.44, -0.27), Vector3(0.25, 0.88, -0.07), "curtain", t * 1.15, 0.09)
	Living._soft(p, Vector3(-0.17, 0.48, -0.09), Vector3(0.17, 0.74, 0.02), "carpet", Color(1.7, 1.15, 0.35), 0.05)   # a cushion
	p.add_collider(Vector3(0, 0.3, 0), Vector3(0.9, 0.6, 0.86))

static func _mug(p: Prop, at: Vector3, tint: Color) -> void:
	p.cyl(at, 0.038, 0.043, 0.09, "ceramic", tint, 8, false)

static func _lowtable(p: Prop, c: Color) -> void:
	Living._soft(p, Vector3(-0.5, 0.36, -0.275), Vector3(0.5, 0.42, 0.275), "oak", c * 1.1, 0.12)
	p.box(Vector3(-0.4, 0.15, -0.2), Vector3(0.4, 0.175, 0.2), "oak", c * 0.8, false)
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.19, 0.19]:
			_rod(p, Vector3(x * 1.08, 0, z * 1.08), Vector3(x, 0.38, z), 0.028, "oak", c * 0.7, 8)
	_mug(p, Vector3(-0.3, 0.42, -0.08), Color(1.3, 0.35, 0.3))
	_mug(p, Vector3(0.05, 0.42, 0.13), Color(0.4, 0.9, 1.2))
	p.cyl(Vector3(0.27, 0.42, -0.03), 0.07, 0.12, 0.08, "ceramic", Color(1.2, 1.1, 0.8), 10, false)   # bowl
	p.ball(Vector3(0.27, 0.49, -0.03), Vector3(0.09, 0.045, 0.09), "carpet", Color(1.9, 1.3, 0.4))
	p.box(Vector3(-0.2, 0.42, 0.03), Vector3(0.0, 0.445, 0.19), "carpet", BOOKS[5], false)
	p.box(Vector3(-0.12, 0.42, -0.17), Vector3(-0.08, 0.442, -0.03), "dark", BLACK, false)
	for i in 3:
		p.box(Vector3(-0.3 + i * 0.03, 0.175 + i * 0.022, -0.14), Vector3(0.02 + i * 0.03, 0.197 + i * 0.022, 0.12), "carpet", BOOKS[i + 2], false)
	p.add_collider(Vector3(0, 0.21, 0), Vector3(1.0, 0.42, 0.55))

static func _boardgame(p: Prop, c: Color) -> void:
	p.cyl(Vector3(0, 0.26, 0), 0.44, 0.45, 0.05, "oak", c, 18, false)
	p.cyl(Vector3.ZERO, 0.22, 0.1, 0.26, "oak", c * 0.7, 10, false)
	p.box(Vector3(-0.22, 0.31, -0.22), Vector3(0.22, 0.325, 0.22), "trim", Color(0.3, 0.6, 0.35), false)
	for i in 12:
		var a := i * TAU / 12.0
		var at := Vector3(cos(a) * 0.17, 0.325, sin(a) * 0.17)
		p.box(at + Vector3(-0.025, 0, -0.025), at + Vector3(0.025, 0.006, 0.025), "trim", BOOKS[i % 4], false)
		if i % 3 == 0:
			p.cyl(at, 0.02, 0.008, 0.06, "trim", BOOKS[(i / 3 + 1) % 7], 6, false)
	p.box(Vector3(0.25, 0.31, -0.08), Vector3(0.34, 0.345, 0.06), "trim", Color(1.1, 1.1, 1.0), false)   # cards
	_mug(p, Vector3(-0.32, 0.31, 0.12), Color(1.3, 1.0, 0.3))
	p.add_collider(Vector3(0, 0.16, 0), Vector3(0.8, 0.32, 0.8))

static func _foosball(p: Prop, c: Color) -> void:
	for x: float in [-0.52, 0.52]:
		for z: float in [-0.24, 0.24]:
			p.box(Vector3(x - 0.045, 0, z - 0.045), Vector3(x + 0.045, 0.6, z + 0.045), "oak", c * 0.6, false)
	p.box(Vector3(-0.6, 0.55, -0.31), Vector3(0.6, 0.66, 0.31), "oak", c, false)
	for z: float in [-0.31, 0.28]:
		p.box(Vector3(-0.6, 0.66, z), Vector3(0.6, 0.82, z + 0.03), "oak", c * 1.1, false)
	for x: float in [-0.6, 0.57]:
		p.box(Vector3(x, 0.66, -0.28), Vector3(x + 0.03, 0.82, 0.28), "oak", c * 0.9, false)
	p.box(Vector3(-0.57, 0.66, -0.28), Vector3(0.57, 0.675, 0.28), "trim", Color(0.2, 0.75, 0.3), false)
	p.box(Vector3(-0.008, 0.675, -0.28), Vector3(0.008, 0.678, 0.28), "trim", Color(1.2, 1.2, 1.2), false)
	for i in 6:
		var x := -0.45 + i * 0.18
		var red := i in [0, 1, 3]
		_rod(p, Vector3(x, 0.78, -0.4), Vector3(x, 0.78, 0.4), 0.008, "metal", CHROME, 6)
		var h := 0.4 if i % 2 else -0.4
		_rod(p, Vector3(x, 0.78, h), Vector3(x, 0.78, h * 1.2), 0.022, "dark", BLACK, 8)
		for z: float in [-0.15, 0.0, 0.15]:
			p.box(Vector3(x - 0.018, 0.69, z - 0.028), Vector3(x + 0.018, 0.8, z + 0.028), "trim", Color(1.3, 0.2, 0.15) if red else Color(0.25, 0.45, 1.4), false)
	p.ball(Vector3(0.07, 0.695, 0.06), Vector3(0.022, 0.022, 0.022), "trim", Color(1.4, 1.3, 1.1))
	p.add_collider(Vector3(0, 0.45, 0), Vector3(1.2, 0.9, 0.62))

static func _desk(p: Prop, c: Color) -> void:
	p.box(Vector3(-0.6, 0.71, -0.3), Vector3(0.6, 0.75, 0.3), "oak", c, false)
	for x: float in [-0.56, 0.52]:
		p.box(Vector3(x, 0, -0.27), Vector3(x + 0.04, 0.71, 0.27), "oak", c * 0.7, false)
	p.box(Vector3(0.16, 0.45, -0.27), Vector3(0.52, 0.71, 0.27), "oak", c * 0.85, false)
	p.box(Vector3(-0.22, 0.75, -0.06), Vector3(0.18, 0.77, 0.2), "dark", BLACK * 1.5, false)   # laptop
	p.box(Vector3(-0.22, 0.77, -0.085), Vector3(0.18, 1.03, -0.065), "dark", BLACK, false)
	_shine(p, _box(Vector3(0.36, 0.22, 0.004)), Color(0.55, 0.75, 1.0), Vector3(-0.02, 0.9, -0.062))
	p.cyl(Vector3(0.45, 0.75, -0.18), 0.07, 0.06, 0.025, "dark", BLACK, 10, false)
	_rod(p, Vector3(0.45, 0.76, -0.18), Vector3(0.38, 1.07, -0.14), 0.012, "metal", CHROME)
	_shine(p, _cone(0.085, 0.04, 0.09, 8), Color(1.0, 0.8, 0.45), Vector3(0.34, 1.07, -0.11))
	_light(p, Vector3(0.3, 1.0, 0.05), 0.9, 1.8)
	_mug(p, Vector3(-0.4, 0.75, 0.1), Color(1.3, 0.4, 0.3))
	for i in 3:
		p.box(Vector3(-0.54, 0.75 + i * 0.03, -0.24), Vector3(-0.34 + i * 0.01, 0.778 + i * 0.03, -0.08), "carpet", BOOKS[i], false)
	p.box(Vector3(0.22, 0.75, 0.04), Vector3(0.42, 0.756, 0.26), "trim", Color(1.1, 1.1, 1.05), false)
	p.add_collider(Vector3(0, 0.38, 0), Vector3(1.2, 0.76, 0.6))

static func _airer(p: Prop) -> void:
	for x: float in [-0.5, 0.5]:
		for s: float in [-1.0, 1.0]:
			_rod(p, Vector3(x, 0, s * 0.3), Vector3(x, 0.98, -s * 0.18), 0.012, "metal", CHROME, 6)
	var cols := [Color(1.7, 0.4, 0.3), Color(0.4, 0.8, 1.6), Color(1.6, 1.55, 1.4), Color(1.8, 1.4, 0.3), Color(0.4, 0.4, 0.45), Color(0.6, 1.3, 0.7)]
	for i in 3:
		var z := -0.18 + i * 0.18
		var y := 0.98 if i != 1 else 0.82
		_rod(p, Vector3(-0.52, y, z), Vector3(0.52, y, z), 0.01, "metal", CHROME, 6)
		var x := -0.47
		for k in 3:
			var w := 0.2 + ((i + k) % 3) * 0.06
			p.box(Vector3(x, y - 0.25 - ((i * 2 + k) % 4) * 0.07, z - 0.014), Vector3(x + w, y + 0.016, z + 0.014), "carpet", cols[(i * 2 + k) % 6], false)
			x += w + 0.04
	p.add_collider(Vector3(0, 0.5, 0), Vector3(1.1, 1.0, 0.55))

static func _books(p: Prop) -> void:
	for d: Array in [[-0.3, -0.18, 6, 0.3], [0.27, 0.2, 3, -0.5], [0.3, -0.25, 1, 0.9]]:
		for i in int(d[2]):
			var xf := Transform3D(Basis(Vector3.UP, float(d[3]) + i * 0.23), Vector3(d[0], 0.022 + i * 0.043, d[1]))
			p.mesh(_box(Vector3(0.24, 0.042, 0.17)), "carpet", BOOKS[(i * 2 + int(d[2])) % 7], xf)
	for s: float in [-1.0, 1.0]:   # one lies open
		p.mesh(_box(Vector3(0.17, 0.018, 0.23)), "trim", Color(1.2, 1.15, 1.0), Transform3D(Basis(Vector3.BACK, s * 0.14), Vector3(-0.08 + s * 0.085, 0.035, 0.2)))
	_mug(p, Vector3(0.02, 0, -0.08), Color(0.4, 0.9, 1.2))
	_mug(p, Vector3(-0.38, 0, 0.18), Color(1.3, 1.0, 0.35))

static func _shoes(p: Prop) -> void:
	for d: Array in [[-0.3, -0.15, 0.4, Color(1.6, 1.55, 1.45)], [-0.14, -0.2, 0.15, Color(1.6, 1.55, 1.45)], [0.26, 0.16, -1.3, Color(1.6, 0.35, 0.3)], [0.33, -0.14, 2.4, Color(1.6, 0.35, 0.3)]]:
		var b := Basis(Vector3.UP, d[2])
		var at := Vector3(d[0], 0, d[1])
		p.mesh(_box(Vector3(0.11, 0.035, 0.28)), "trim", Color(0.9, 0.9, 0.85), Transform3D(b, at + Vector3(0, 0.018, 0)))
		p.mesh(_box(Vector3(0.105, 0.075, 0.16)), "carpet", d[3], Transform3D(b, at + b * Vector3(0, 0.07, -0.05)))
		p.mesh(_box(Vector3(0.105, 0.045, 0.11)), "carpet", d[3], Transform3D(b, at + b * Vector3(0, 0.055, 0.08)))
	for d: Array in [[-0.08, 0.18, 0.7, Color(0.4, 0.8, 1.6)], [0.05, 0.25, -0.4, Color(1.8, 1.4, 0.3)], [-0.34, 0.2, 2.0, Color(0.5, 0.5, 0.55)]]:
		p.mesh(_box(Vector3(0.08, 0.018, 0.22)), "carpet", d[3], Transform3D(Basis(Vector3.UP, d[2]), Vector3(d[0], 0.01, d[1])))
	p.ball(Vector3(0.06, 0.05, -0.02), Vector3(0.17, 0.07, 0.14), "carpet", Color(0.55, 0.9, 0.65) * 1.3)   # a hoodie
	_mug(p, Vector3(0.14, 0, -0.27), Color(1.2, 1.2, 1.1))

static func _boxes(p: Prop) -> void:
	for d: Array in [[-0.17, 0.0, 0.0, 0.44, 0.38, 0.08], [0.25, 0.0, 0.05, 0.34, 0.3, -0.25], [-0.15, 0.38, 0.0, 0.34, 0.28, -0.2]]:
		var b := Basis(Vector3.UP, d[5])
		var at := Vector3(d[0], float(d[1]) + float(d[4]) / 2, d[2])
		p.mesh(_box(Vector3(d[3], d[4], float(d[3]) * 0.9)), "trim", Color(0.75, 0.52, 0.3), Transform3D(b, at))
		p.mesh(_box(Vector3(0.07, 0.006, float(d[3]) * 0.9 + 0.006)), "trim", Color(0.95, 0.82, 0.55), Transform3D(b, at + Vector3(0, float(d[4]) / 2, 0)))
	p.add_collider(Vector3(0, 0.3, 0), Vector3(0.8, 0.6, 0.55))

# Flat cloth on the wall: thin layers, each one a little further out.
static func _cloth(p: Prop, x0: float, x1: float, y0: float, y1: float, layer: int, tint: Color) -> void:
	p.box(Vector3(x0, y0, 0.001), Vector3(x1, y1, 0.006 + layer * 0.002), "carpet", tint, false)

static func _diamond(p: Prop, x: float, y: float, r: float, layer: int, tint: Color) -> void:
	p.mesh(_box(Vector3(r, r, 0.004)), "carpet", tint, Transform3D(Basis(Vector3.BACK, PI / 4), Vector3(x, y, 0.004 + layer * 0.002)))

static func _tapestry(p: Prop, v: int, x: float, h: float, c: Color) -> void:
	var f := c * 1.9
	var gold := Color(1.8, 1.25, 0.4)
	var cream := CREAM * 1.5
	var blue := Color(0.35, 0.5, 0.95)
	_rod(p, Vector3(-x - 0.06, h - 0.015, 0.016), Vector3(x + 0.06, h - 0.015, 0.016), 0.014, "oak", WOOD * 0.7, 6)
	_cloth(p, -x, x, 0.07, h - 0.02, 0, f)
	match v:
		1:
			_cloth(p, -x + 0.09, x - 0.09, 0.16, h - 0.11, 1, cream)
			_cloth(p, -x + 0.14, x - 0.14, 0.21, h - 0.16, 2, f * 0.8)
			var mid := h / 2 + 0.02
			for d: Array in [[0.62, 3, gold], [0.48, 4, blue], [0.3, 5, cream], [0.14, 6, f]]:
				_diamond(p, 0, mid, d[0], d[1], d[2])
			for sx: float in [-1.0, 1.0]:
				for sy: float in [-1.0, 1.0]:
					_diamond(p, sx * (x - 0.32), mid + sy * (h / 2 - 0.36), 0.16, 3, gold)
				_diamond(p, sx * x * 0.62, mid, 0.18, 3, cream)
		2:
			for i in 9:   # rays, then the sun, then hills in front
				var a := PI * i / 8.0
				p.mesh(_box(Vector3(0.34, 0.04, 0.004)), "carpet", gold, Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a) * 0.55, h * 0.52 + sin(a) * 0.5, 0.008)))
			for i in 7:
				var y := -0.3 + i * 0.1
				var w := sqrt(0.34 * 0.34 - minf(y * y, 0.1))
				_cloth(p, -w, w, h * 0.52 + y - 0.05, h * 0.52 + y + 0.05, 1, gold)
			_cloth(p, -x + 0.04, x - 0.04, 0.1, h * 0.3, 3, f * 1.5)
			for d: Array in [[-x * 0.5, 0.75, 4, Color(0.4, 0.8, 0.45)], [x * 0.45, 0.6, 3, Color(0.3, 0.65, 0.5)], [x * 0.05, 0.4, 5, Color(1.3, 0.6, 0.25)]]:
				_diamond(p, d[0], h * 0.3, d[1] * 0.7, d[2], d[3])
			_cloth(p, -x + 0.04, x - 0.04, 0.1, h * 0.19, 6, Color(1.5, 0.5, 0.25))
		3:   # a band across with a big star in a circle
			_cloth(p, -x, x, h * 0.36, h * 0.64, 1, cream)
			_cloth(p, -x, x, h * 0.42, h * 0.58, 2, Color(1.7, 0.3, 0.25))
			p.mesh(_cone(h * 0.3, h * 0.3, 0.004, 20), "carpet", cream, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, h * 0.5, 0.012)))
			for i in 2:
				p.mesh(_box(Vector3(h * 0.3, h * 0.3, 0.004)), "carpet", gold, Transform3D(Basis(Vector3.BACK, i * PI / 4), Vector3(0, h * 0.5, 0.0155 + i * 0.001)))
	for i in int(x * 2 / 0.09):   # fringe
		p.box(Vector3(-x + 0.02 + i * 0.09, 0.0, 0.002), Vector3(-x + 0.05 + i * 0.09, 0.075, 0.007), "carpet", cream, false)

static func _frames(p: Prop, w: float, h: float, c: Color) -> void:
	# x, y, width, height as parts of the whole
	var list := [["hills", -0.5, 0.18, 0.3, 0.74], ["car", -0.17, 0.57, 0.36, 0.4], ["photo0", -0.17, 0.08, 0.17, 0.42], ["photo1", 0.02, 0.1, 0.17, 0.4],
		["gig", 0.22, 0.34, 0.2, 0.66], ["photo2", 0.445, 0.62, 0.055, 0.2], ["beer", 0.44, 0.02, 0.06, 0.4], ["photo3", 0.22, 0.0, 0.2, 0.3]]
	for d: Array in list:
		var x0: float = d[1] * w
		var y0: float = d[2] * h
		var fw: float = d[3] * w
		var fh: float = d[4] * h
		p.box(Vector3(x0, y0, 0), Vector3(x0 + fw, y0 + fh, 0.014), "oak", c * 1.4, false)
		p.box(Vector3(x0 + 0.02, y0 + 0.02, 0.014), Vector3(x0 + fw - 0.02, y0 + fh - 0.02, 0.018), "trim", Color(1.1, 1.08, 1.0), false)
		var inset := minf(0.055, fw * 0.14)
		Decor.panel(p, d[0], Vector3(x0 + fw / 2, y0 + fh / 2, 0.028), Vector2(fw - inset * 2, fh - inset * 2))

static func _shelf(p: Prop, x: float, h: float, z: float, c: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		p.box(Vector3(sx * x, 0, -z), Vector3(sx * (x - 0.03), h, z), "oak", c, false)
	p.box(Vector3(-x + 0.03, 0.001, -z), Vector3(x - 0.03, h - 0.001, -z + 0.012), "oak", c * 0.55, false)
	var n := int(h / 0.4)
	for k in n + 1:
		var y := 0.05 + k * (h - 0.08) / n
		p.box(Vector3(-x + 0.03, y, -z + 0.012), Vector3(x - 0.03, y + 0.028, z - 0.005), "oak", c * 1.1, false)
		if k == n:
			break
		var room := (h - 0.08) / n - 0.05
		var a := -x + 0.05
		var i := k * 3
		while a < x - 0.1:
			if (i * 7 + k) % 11 == 9:   # a gap with something in it
				if k % 2:
					_pot(p, Vector3(a + 0.07, y + 0.028, 0), 0.05, 0.09, Color(0.85, 0.45, 0.25))
					p.ball(Vector3(a + 0.07, y + 0.17, 0), Vector3(0.07, 0.06, 0.07), "leaves", Color(0.45, 0.9, 0.4))
				else:
					p.ball(Vector3(a + 0.07, y + 0.1, 0), Vector3(0.065, 0.075, 0.065), "ceramic", Color(0.4, 0.8, 1.0))
				a += 0.15
			var w := 0.03 + (i * 5 % 4) * 0.008
			var bh := minf(room, 0.2 + (i * 3 % 5) * 0.025)
			p.box(Vector3(a, y + 0.028, -z + 0.03), Vector3(a + w - 0.003, y + 0.028 + bh, z - 0.05 - (i % 3) * 0.015), "carpet", BOOKS[i % 7], false)
			a += w
			i += 1
	p.add_collider(Vector3(0, h / 2, 0), Vector3(x * 2, h, z * 2))

static func _records(p: Prop, c: Color) -> void:
	p.box(Vector3(-0.55, 0.44, -0.21), Vector3(0.55, 0.5, 0.21), "oak", c, false)
	for x: float in [-0.52, -0.02, 0.49]:
		p.box(Vector3(x, 0, -0.19), Vector3(x + 0.03, 0.45, 0.19), "oak", c * 0.7, false)
	p.box(Vector3(-0.5, 0.06, -0.19), Vector3(0.5, 0.09, 0.19), "oak", c * 0.8, false)
	for i in 24:   # LPs in the two compartments
		var x := -0.47 + i * 0.035 + (0.1 if i >= 12 else 0.0)
		p.box(Vector3(x, 0.09, -0.15), Vector3(x + 0.028, 0.4 - (i % 4) * 0.012, 0.16), "carpet", BOOKS[(i * 3) % 7], false)
	p.box(Vector3(-0.45, 0.5, -0.17), Vector3(0.03, 0.57, 0.17), "oak", c * 0.55, false)   # the player
	p.cyl(Vector3(-0.24, 0.57, 0), 0.14, 0.14, 0.012, "dark", BLACK, 14, false)
	p.cyl(Vector3(-0.24, 0.582, 0), 0.045, 0.045, 0.004, "trim", Color(1.1, 0.25, 0.2), 10, false)
	_rod(p, Vector3(-0.03, 0.6, -0.11), Vector3(-0.14, 0.592, 0.07), 0.007, "metal", CHROME)
	p.box(Vector3(0.12, 0.5, -0.12), Vector3(0.46, 0.84, 0.1), "oak", c * 0.45, false)   # a speaker
	for d: Array in [[0.61, 0.085], [0.76, 0.045]]:
		p.mesh(_cone(d[1], d[1], 0.014, 10), "dark", BLACK, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0.29, d[0], 0.107)))
	p.add_collider(Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.42))

static func _clothes(p: Prop) -> void:
	for x: float in [-0.57, 0.57]:
		p.box(Vector3(x - 0.015, 0.04, -0.015), Vector3(x + 0.015, 1.6, 0.015), "metal", CHROME * 0.6, false)
		p.box(Vector3(x - 0.02, 0, -0.24), Vector3(x + 0.02, 0.04, 0.24), "metal", CHROME * 0.6, false)
	p.box(Vector3(-0.58, 1.56, -0.012), Vector3(0.58, 1.585, 0.012), "metal", CHROME * 0.6, false)
	p.box(Vector3(-0.55, 0.2, -0.012), Vector3(0.55, 0.22, 0.012), "metal", CHROME * 0.6, false)
	var cols := [Color(0.8, 0.15, 0.12), Color(0.15, 0.3, 0.7), Color(0.95, 0.75, 0.15), Color(0.12, 0.12, 0.14), Color(0.3, 0.55, 0.3), Color(0.9, 0.9, 0.85), Color(0.6, 0.25, 0.6), Color(0.3, 0.4, 0.55)]
	for i in 8:
		var x := -0.46 + i * 0.128
		var low := 0.55 + (i * 3 % 5) * 0.1
		var t: Color = (cols[i] as Color) * 1.8
		p.box(Vector3(x - 0.008, 1.5, -0.008), Vector3(x + 0.008, 1.56, 0.008), "metal", CHROME * 0.5, false)
		p.box(Vector3(x - 0.03, low, -0.17), Vector3(x + 0.03, 1.43, 0.17), "carpet", t, false)
		p.box(Vector3(x - 0.028, 1.43, -0.22), Vector3(x + 0.028, 1.51, 0.22), "carpet", t * 0.9, false)
	for i in 3:   # shoes below
		for k in 2:
			p.box(Vector3(-0.4 + i * 0.32 + k * 0.1, 0, -0.1), Vector3(-0.32 + i * 0.32 + k * 0.1, 0.09, 0.15), "carpet", BOOKS[(i * 2) % 7], false)
	p.add_collider(Vector3(0, 0.8, 0), Vector3(1.2, 1.6, 0.45))

static func _console(p: Prop) -> void:
	var b := Storage.Batch.new()
	Storage.crate(b, Transform3D(Basis(Vector3.UP, 0.08), Vector3(0, 0, -0.02)), Color(0.45, 0.6, 1.0))
	b.commit(p)
	p.box(Vector3(-0.24, 0.28, -0.2), Vector3(0.24, 0.3, 0.17), "pine", WOOD, false)
	p.box(Vector3(-0.19, 0.3, -0.14), Vector3(0.11, 0.375, 0.09), "trim", Color(0.62, 0.64, 0.68), false)
	p.cyl(Vector3(-0.04, 0.375, -0.03), 0.075, 0.075, 0.008, "trim", Color(0.45, 0.47, 0.52), 12, false)
	p.box(Vector3(0.07, 0.34, 0.09), Vector3(0.09, 0.355, 0.096), "ceramic", Color(0.3, 1.3, 0.4), false)
	for i in 6:   # games
		p.box(Vector3(0.14, 0.3 + i * 0.016, -0.18), Vector3(0.23, 0.314 + i * 0.016, -0.05), "carpet", BOOKS[i], false)
	for x: float in [-0.21, 0.2]:   # pads on the floor in front
		p.box(Vector3(x - 0.08, 0, 0.19), Vector3(x + 0.08, 0.035, 0.27), "dark", BLACK * 1.6, false)
		for k: float in [-0.065, 0.065]:
			p.box(Vector3(x + k - 0.025, 0, 0.23), Vector3(x + k + 0.025, 0.028, 0.32), "dark", BLACK * 1.6, false)
		p.box(Vector3(x + 0.02, 0.035, 0.21), Vector3(x + 0.05, 0.043, 0.24), "trim", Color(1.2, 0.2, 0.2), false)
		_rod(p, Vector3(x, 0.02, 0.19), Vector3(x * 0.4 - 0.04, 0.31, 0.1), 0.006, "dark", BLACK)
	p.add_collider(Vector3(0, 0.19, 0), Vector3(0.5, 0.38, 0.45))

static func _curtains(p: Prop, x: float, h: float, c: Color) -> void:
	_rod(p, Vector3(-x - 0.05, h - 0.03, 0.014), Vector3(x + 0.05, h - 0.03, 0.014), 0.012, "oak", WOOD * 0.7)
	for side: float in [-1.0, 1.0]:
		p.ball(Vector3(side * (x + 0.06), h - 0.03, 0.014), Vector3(0.03, 0.03, 0.012), "oak", WOOD)
		for i in 5:   # folds, wider towards the floor
			var a := x - i * 0.115
			p.box(Vector3(side * a, 0.0 + (i % 2) * 0.012, 0.0), Vector3(side * (a - 0.117), h - 0.04, 0.014 + (i % 2) * 0.01), "curtain", c * (1.7 if i % 2 else 1.35), false)
		p.box(Vector3(side * (x + 0.004), h * 0.38, 0), Vector3(side * (x - 0.58), h * 0.38 + 0.05, 0.028), "carpet", CREAM * 1.5, false)

# A sagging string with bulbs; every 1.2 m a nail.
static func _fairy(p: Prop, w: float, h: float, c: Color) -> void:
	var spans := maxi(1, roundi(w / 1.2))
	var party := c.s < 0.05   # white = many colours
	var cols := [Color(1.0, 0.25, 0.2), Color(1.0, 0.8, 0.2), Color(0.25, 0.9, 0.4), Color(0.3, 0.55, 1.0), Color(1.0, 0.35, 0.85)]
	var k := 0
	for s in spans:
		var prev := Vector3.ZERO
		for i in 9:
			var t := i / 8.0
			var at := Vector3(-w / 2 + (s + t) * w / spans, h - 0.02 - (h - 0.1) * 4.0 * t * (1.0 - t), 0.02)
			if i > 0:
				_rod(p, prev, at, 0.004, "dark", BLACK)
				var m := (prev + at) / 2 - Vector3(0, 0.028, 0)
				_shine(p, _sphere(0.022), cols[k % 5] if party else c, m + Vector3(0, 0, 0.006), Vector3(1, 1.3, 1))
				k += 1
			prev = at
	var lamp := Color(0.9, 0.6, 0.8) if party else c
	for s in spans:
		_light(p, Vector3(-w / 2 + (s + 0.5) * w / spans, h * 0.4, 0.25), 0.4, 1.4, lamp)

# ---------- shapes ----------

static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m

static func _cone(r0: float, r1: float, h: float, sides: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r0
	m.top_radius = r1
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return m

static func _sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2
	m.radial_segments = 8
	m.rings = 4
	return m

static func _rod(p: Prop, a: Vector3, b: Vector3, r: float, kind: String, tint: Color, sides := 4) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	p.mesh(_cone(r, r, a.distance_to(b), sides), kind, tint, Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5))

# A flat leaf around `at`, pointing to angle a, rising by `up` radians.
static func _leaf(p: Prop, at: Vector3, a: float, len: float, wide: float, up: float, tint: Color) -> void:
	var basis := Basis(Vector3.UP, -a) * Basis(Vector3.BACK, up)
	p.mesh(_sphere(1.0), "leaves", tint, Transform3D(basis * Basis.from_scale(Vector3(len, 0.012, wide)), at))

static func _pot(p: Prop, foot: Vector3, r: float, h: float, tint: Color) -> void:
	p.cyl(foot, r * 0.75, r, h, "plaster", tint, 8, false)
	p.cyl(foot + Vector3(0, h - 0.025, 0), r * 1.1, r * 1.1, 0.025, "plaster", tint * 0.85, 8, false)
	p.cyl(foot + Vector3(0, h, 0), r * 0.85, r * 0.85, 0.006, "bark", Color(0.5, 0.4, 0.3), 8, false)

# Something that glows by itself.
static func _shine(p: Prop, m: Mesh, c: Color, at: Vector3, scale := Vector3.ONE) -> void:
	if not _glows.has(c):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = c
		_glows[c] = mat
	var mi := p.mesh(m, "trim", Color.WHITE, Transform3D(Basis.from_scale(scale), at))
	mi.material_override = _glows[c]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# No shadows: keep the range short, or it shines through the floor.
static func _light(p: Prop, at: Vector3, energy: float, range_m: float, c := Color(1.0, 0.68, 0.36)) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = c
	l.light_energy = energy
	l.omni_range = range_m
	l.shadow_enabled = false
	p.root.add_child(l)
