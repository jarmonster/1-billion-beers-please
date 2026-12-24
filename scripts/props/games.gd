# Catalogue module "games": party tables for the physics minigames (beer_pong, rage_cage).
# The cups are Node3D children "Cup<i>" (origin = centre of the cup's base on the table top); the minigames read their
# positions (`prop.get_node("Cup%d" % i).position`) so the physics matches the visuals.
#   beer_pong: Cup0..9 = triangle at the -x end (the target), Cup10..19 = triangle at the +x end (the thrower's).
#   rage_cage: Cup0..11 = tight round cluster in the table centre (neighbours RACK apart), inner cups first.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const CUP_H := 0.1
const CUP_R_TOP := 0.045
const CUP_R_BOT := 0.032
const TABLE_TOP := 0.04
const RACK := 0.095   # centre distance of neighbouring cups

const ITEMS := {
	"beer_pong": {"name": "Beer pong table", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.9, 0.9, 0.85), "solid": true},
	"rage_cage": {"name": "Rage cage table", "size": Vector3(2.4, 0.76, 1.2), "colorable": true, "color": Color(0.9, 0.9, 0.85), "solid": true},
}

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	# folding table: top, apron rail, X-less splayed legs
	p.box(Vector3(-w / 2, h - TABLE_TOP, -d / 2), Vector3(w / 2, h, d / 2), "laminate", p.color, false)
	p.add_collider(Vector3(0, h - TABLE_TOP / 2, 0), Vector3(w, TABLE_TOP, d))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx := sx * (w / 2 - 0.12)
			var cz := sz * (d / 2 - 0.06)
			p.box(Vector3(cx - 0.02, 0, cz - 0.02), Vector3(cx + 0.02, h - TABLE_TOP, cz + 0.02), "metal", Color(0.45, 0.45, 0.5), false)
	for sx: float in [-1.0, 1.0]:
		var bx := sx * (w / 2 - 0.12)
		p.box(Vector3(bx - 0.015, 0.25, -d / 2 + 0.06), Vector3(bx + 0.015, 0.28, d / 2 - 0.06), "metal", Color(0.45, 0.45, 0.5), false)
	p.add_collider(Vector3(0, (h - TABLE_TOP) / 2, 0), Vector3(w - 0.3, h - TABLE_TOP, d - 0.1))
	var spots: Array[Vector3] = []
	if type == "beer_pong":
		for s: float in [-1.0, 1.0]:
			for r in 4:
				var x := s * (w / 2 - 0.2) - s * r * 0.085
				for k in 4 - r:
					spots.append(Vector3(x, h, (k - (3 - r) / 2.0) * 0.095))
	else:
		# triangular lattice around the middle of a triangle: the 3 + 3 + 6 nearest points make a round 12
		var near: Array[Vector2] = []
		for i in range(-4, 5):
			for j in range(-4, 5):
				near.append(Vector2(i + j * 0.5 - 0.5, (j - 1.0 / 3.0) * sqrt(0.75)) * RACK)
		near.sort_custom(func(a: Vector2, b: Vector2) -> bool:
			return a.angle() < b.angle() if absf(a.length() - b.length()) < 0.001 else a.length() < b.length())
		for i in 12:
			spots.append(Vector3(near[i].x, h, near[i].y))
	for i in spots.size():
		var cup := Node3D.new()
		cup.name = "Cup%d" % i
		cup.position = spots[i]
		p.root.add_child(cup)
		var cm := CylinderMesh.new()
		cm.bottom_radius = CUP_R_BOT
		cm.top_radius = CUP_R_TOP
		cm.height = CUP_H
		cm.radial_segments = 8
		cm.rings = 1
		p.mesh(cm, "ceramic", Color(0.9, 0.08, 0.08), Transform3D(Basis(), Vector3(0, CUP_H / 2, 0)), cup)
