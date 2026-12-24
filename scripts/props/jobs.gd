# Catalogue module "jobs" (see catalog.gd for the contract): garage receiver rack, carried bar items.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

# long drinks are either cola-brown or clear
const COLA := Color(0.3, 0.13, 0.05)
const CLEAR := Color(0.86, 0.94, 0.97)

const ITEMS := {
	"receiver_rack": {"name": "Receiver rack", "size": Vector3(1.2, 1.8, 0.5), "colorable": false, "color": Color(0.6, 0.62, 0.66), "solid": true},
	"burnt_receiver": {"name": "Burnt receiver", "size": Vector3(0.46, 0.18, 0.38), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": false},
	"beer_bottle": {"name": "Beer bottle", "size": Vector3(0.07, 0.24, 0.07), "colorable": false, "color": Color(0.7, 0.45, 0.25), "solid": false},
	"shots_tray": {"name": "Tray of shots", "size": Vector3(0.45, 0.1, 0.3), "colorable": false, "color": Color(0.5, 0.35, 0.2), "solid": false},
	"long_drink": {"name": "Long drink", "size": Vector3(0.07, 0.16, 0.07), "colorable": true, "color": COLA, "solid": false},
}

# Shelf heights of the rack; receiver_job parks burnt receivers on the two middle ones, fresh ones wait on the others.
const SHELVES := [0.08, 0.6, 1.1, 1.6]

static func build(type: String, p: Prop) -> void:
	match type:
		"receiver_rack":
			_rack(p)
		"burnt_receiver":
			_burnt(p)
		"beer_bottle":
			# same look as bar.gd _bottle (brown, 6-sided, thin neck), 0.24 high
			p.cyl(Vector3.ZERO, 0.035, 0.035, 0.15, "bottle", Color(0.7, 0.45, 0.25), 6, false)
			p.cyl(Vector3(0, 0.14, 0), 0.018, 0.012, 0.1, "bottle", Color(0.7, 0.45, 0.25), 6, false)
			p.cyl(Vector3(0, 0.235, 0), 0.015, 0.015, 0.012, "metal", Color(0.8, 0.75, 0.3), 6, false)
		"shots_tray":
			_shots(p)
		"long_drink":
			var clear := p.color.get_luminance() > 0.5   # gin / vodka mix: see-through, else cola
			p.cyl(Vector3.ZERO, 0.03, 0.037, 0.16, "glass", Color(0.6, 0.6, 0.6) if clear else Color(0.35, 0.14, 0.07), 8, false)
			# the drink: mesh 1, player.gd _drain sinks it (and everything with meta "ice")
			p.cyl(Vector3(0, 0.005, 0), 0.027, 0.034, 0.12, "glass" if clear else "plaster", Color(0.4, 0.42, 0.42) if clear else p.color.srgb_to_linear(), 8, false)
			p.cyl(Vector3(0.012, 0.05, 0), 0.004, 0.004, 0.17, "plaster", Color(0.15, 0.15, 0.17) if clear else Color(0.95, 0.95, 0.92), 4, false)   # straw
			for i in 2:
				var at := Vector3(-0.011 + 0.006 * i, 0.108 - 0.022 * i, -0.008 + 0.017 * i)
				var ice := p.box(at - Vector3.ONE * 0.009, at + Vector3.ONE * 0.009, "plaster", Color(0.55, 0.65, 0.7), false)
				ice.rotation.y = 0.5 + i
				ice.set_meta("ice", ice.position.y)

# Wooden tray with 8 shot glasses: 6 full, 1 empty, 1 knocked over with a small puddle.
static func _shots(p: Prop) -> void:
	var w := p.size.x
	var d := p.size.z
	var wood := Color(0.85, 0.65, 0.45)
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, 0.015, d / 2), "wood", wood, false)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(-w / 2, 0.005, s * d / 2 - 0.008), Vector3(w / 2, 0.035, s * d / 2 + 0.008), "wood", wood * 0.8, false)
		p.box(Vector3(s * w / 2 - 0.009, 0.004, -d / 2 + 0.004), Vector3(s * w / 2 + 0.007, 0.034, d / 2 - 0.004), "wood", wood * 0.8, false)
	var drinks: Array[Color] = [Color(1.0, 0.75, 0.2), Color(0.3, 1.0, 0.35), Color(1.0, 0.2, 0.25), Color(0.25, 0.6, 1.0),
		Color(1.0, 0.5, 0.1), Color(0.9, 0.3, 1.0)]
	var full := 0
	for i in 8:
		var at := Vector3(-0.15 + (i % 4) * 0.1 + (0.012 if i > 3 else -0.008), 0.014, -0.065 if i < 4 else 0.068)
		if i == 6:   # knocked over, its drink spilled
			var lying := Transform3D(Basis(Vector3.UP, 0.6) * Basis(Vector3.RIGHT, PI / 2), at + Vector3(0, 0.026, 0))
			var cm := CylinderMesh.new()
			cm.bottom_radius = 0.021
			cm.top_radius = 0.028
			cm.height = 0.065
			cm.radial_segments = 8
			cm.rings = 1
			p.mesh(cm, "plaster", Color(0.75, 0.85, 0.9), lying)
			p.cyl(at + Vector3(0.025, 0, 0.035), 0.035, 0.03, 0.004, "plaster", Color(1.0, 0.75, 0.2), 8, false)
			continue
		p.cyl(at, 0.021, 0.028, 0.065, "glass", Color.WHITE, 8, false)
		p.cyl(at, 0.022, 0.022, 0.008, "plaster", Color(0.75, 0.85, 0.9), 8, false)   # thick glass foot
		if i != 2:   # one is already empty
			p.cyl(at + Vector3(0, 0.008, 0), 0.019, 0.024, 0.042, "plaster", drinks[full % drinks.size()], 8, false)
			full += 1

static func _rack(p: Prop) -> void:
	var w := p.size.x
	var d := p.size.z
	var h := p.size.y
	var steel := p.color
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var x: float = sx * (w / 2 - 0.03)
			var z: float = sz * (d / 2 - 0.03)
			p.box(Vector3(x - 0.025, 0, z - 0.025), Vector3(x + 0.025, h, z + 0.025), "metal", steel * 0.8, false)
	for y: float in SHELVES:
		p.box(Vector3(-w / 2, y, -d / 2), Vector3(w / 2, y + 0.03, d / 2), "metal", steel, false)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))
	# fresh receivers waiting on the lowest and top shelves
	for y: float in [SHELVES[0], SHELVES[3]]:
		for x: float in [-0.3, 0.3]:
			p.box(Vector3(x - 0.215, y + 0.03, -0.19), Vector3(x + 0.215, y + 0.19, 0.19), "metal", Color(0.12, 0.12, 0.13), false)
			p.box(Vector3(x - 0.215, y + 0.03, 0.19), Vector3(x + 0.215, y + 0.19, 0.194), "metal", Color(0.75, 0.77, 0.8), false)   # clean silver front
			p.box(Vector3(x - 0.17, y + 0.09, 0.194), Vector3(x - 0.03, y + 0.14, 0.197), "glass", Color(0.3, 1.0, 0.6), false)
			p.box(Vector3(x + 0.07, y + 0.08, 0.194), Vector3(x + 0.14, y + 0.15, 0.206), "metal", Color(0.2, 0.2, 0.22), false)   # knob

# Where burnt receivers are parked (rack-local), slot n of PARK_SLOTS.
const PARK_SLOTS := 4
static func park_slot(n: int) -> Vector3:
	return Vector3(-0.3 + 0.6 * (n % 2), SHELVES[1 + (n % PARK_SLOTS) / 2] + 0.03, 0.0)

# Sooty, scorched and dead: every mesh under n, glowing lights included.
static func burn(n: Node3D) -> void:
	var i := 0
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		m.material_override = Prop.mat("stucco", SOOT[i % SOOT.size()])
		i += 1

const SOOT := [Color(0.05, 0.042, 0.038), Color(0.11, 0.075, 0.055), Color(0.022, 0.02, 0.02), Color(0.2, 0.19, 0.18), Color(0.07, 0.06, 0.055)]

# What a flatmate carries back to the garage.
static func _burnt(p: Prop) -> void:
	var s := p.size
	p.box(Vector3(-s.x / 2, 0, -s.z / 2), Vector3(s.x / 2, s.y, s.z / 2), "stucco", SOOT[0], false)
	p.box(Vector3(-s.x / 2 + 0.02, 0.02, s.z / 2), Vector3(s.x / 2 - 0.02, s.y - 0.03, s.z / 2 + 0.006), "stucco", SOOT[1], false)
	for x: float in [-0.13, 0.02]:
		p.box(Vector3(x, s.y, -0.1), Vector3(x + 0.09, s.y + 0.006, 0.08), "stucco", SOOT[3], false)   # ash
