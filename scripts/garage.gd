# Hollow garage at the back of the driveway, against the house's west wall, with a sectional door.
# Called from house_builder._build_outdoors. Door: vertical lift, then a curved track into a horizontal run under the ceiling.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const Z0 := -4.5      # back wall outer face
const Z1 := 6.0       # front wall outer face
const H := 3.0        # top of the walls (was 2.6)
const WALL := 0.2
const FRONT := 0.15   # front wall thickness
const OPEN_H := 2.4   # door opening height
const OPEN_W := 4.2

# Sectional door driver: panels are AnimatableBody3D (sync_to_physics) so collision follows.
class Opener extends Node3D:
	const PANELS := 4
	const PH := 0.6          # panel height along the track
	const VERT := 2.22       # vertical run of the track (panel centre y)
	const R := 0.5           # arc radius
	const U_MAX := 3.0       # track travel: the lowest panel ends past the curve, so all four lie flat under the ceiling
	const DIST := 3.2
	const TIME := 2.2
	var panels: Array[AnimatableBody3D] = []
	var centre := Vector3.ZERO
	var tz := 0.0            # door plane z (local = world, node sits at the origin)
	var t := 0.0
	var open := false
	var inside := AABB()     # garage interior: the door stays open while the player is in here

	func _physics_process(dt: float) -> void:
		var pl := Net.who() as Node3D
		if pl:
			open = pl.global_position.distance_to(centre) < DIST or inside.has_point(pl.global_position)
		t = move_toward(t, 1.0 if open else 0.0, dt / TIME)
		var u := U_MAX * smoothstep(0.0, 1.0, t)
		for i in panels.size():
			place(panels[i], u + (i + 0.5) * PH)

	# position + tilt of a panel whose centre is at track length s
	func place(p: AnimatableBody3D, s: float) -> void:
		var arc := PI * 0.5 * R
		var y := s
		var z := tz
		var phi := 0.0
		if s > VERT + arc:
			y = VERT + R
			z = tz - R - (s - VERT - arc)
			phi = PI * 0.5
		elif s > VERT:
			phi = (s - VERT) / R
			y = VERT + R * sin(phi)
			z = tz - R + R * cos(phi)
		# one transform write: with sync_to_physics, setting position then rotation separately dropped the position
		p.transform = Transform3D(Basis(Vector3.RIGHT, -phi), Vector3(centre.x, y, z))

static func build(h) -> void:
	var x0: float = L.X0
	var gx0 := x0 - 5.675
	var gx1 := x0 - 0.075   # east face tucked 5 cm into the house wall: no crack
	var cx := (gx0 + gx1) * 0.5
	var dx0 := cx - OPEN_W * 0.5
	var dx1 := cx + OPEN_W * 0.5
	var zf := Z1 - FRONT
	# walls, floor slab, ceiling slab, flat roof cap
	h._box(Vector3(gx0, 0, Z0), Vector3(gx0 + WALL, H, Z1), "stucco")
	h._box(Vector3(gx1 - WALL, 0, Z0), Vector3(gx1, H, Z1), "stucco")
	h._box(Vector3(gx0, 0, Z0), Vector3(gx1, H, Z0 + WALL), "stucco")
	h._box(Vector3(gx0, 0, zf), Vector3(dx0, H, Z1), "stucco")
	h._box(Vector3(dx1, 0, zf), Vector3(gx1, H, Z1), "stucco")
	h._box(Vector3(dx0 - 0.1, OPEN_H, zf), Vector3(dx1 + 0.1, H, Z1), "stucco")
	h._box(Vector3(gx0 + 0.1, -0.05, Z0 + 0.1), Vector3(gx1 - 0.1, 0.02, zf + 0.05), "concrete")
	h._box(Vector3(gx0 + 0.1, H - 0.2, Z0 + 0.1), Vector3(gx1 - 0.1, H + 0.05, Z1 - 0.1), "plaster", false)
	h._box(Vector3(x0 - 5.975, H, -4.8), Vector3(gx1, H + 0.15, 6.45), "dark")
	# interior light
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(cx, H - 0.4, 0.5)
	lamp.omni_range = 8.0
	lamp.light_energy = 1.3
	lamp.light_color = Color(1.0, 0.9, 0.7)
	lamp.shadow_enabled = false
	h.add_child(lamp)
	h._box(Vector3(cx - 0.4, H - 0.27, 0.1), Vector3(cx + 0.4, H - 0.2, 0.9), "lampglow" if h.mats.has("lampglow") else "plaster", false)
	# sectional door, hanging just behind the front wall
	var op := Opener.new()
	op.tz = zf - 0.06
	op.centre = Vector3(cx, 1.0, Z1)
	op.inside = AABB(Vector3(gx0, -1.0, Z0), Vector3(gx1 - gx0, H + 2.0, Z1 - Z0))
	var pw := OPEN_W + 0.1 - 0.02
	for i in Opener.PANELS:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(pw, Opener.PH - 0.02, 0.06)
		cs.shape = sh
		body.add_child(cs)
		var bm := BoxMesh.new()
		bm.size = sh.size
		bm.subdivide_width = int(pw / 1.2)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = h.decal_mat("garage_panel", Vector2(sh.size.x, sh.size.y))
		body.add_child(mi)
		op.add_child(body)
		op.panels.append(body)
		op.place(body, (i + 0.5) * Opener.PH)
	h.add_child(op)
	op.position = Vector3.ZERO
	for i in Opener.PANELS:
		op.place(op.panels[i], (i + 0.5) * Opener.PH)
