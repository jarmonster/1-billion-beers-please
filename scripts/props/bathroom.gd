# Catalogue category "bathroom" (see catalog.gd for the module contract). 70s ochre fixtures, brown tiles.
# Wall items have their back at local z = -d/2 (floor items, rotate so the front faces the room);
# mirror / towel items are wall decor with the back at z = 0.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const CHROME := Color(4, 4, 4)

const ITEMS := {
	"double_sink": {"name": "Double sink", "size": Vector3(2.4, 0.95, 0.55), "colorable": true, "color": Color.WHITE, "solid": true},
	"mirror": {"name": "Bathroom mirror", "size": Vector3(0.76, 0.85, 0.06), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"shower": {"name": "Shower", "size": Vector3(1.3, 2.81, 1.0), "colorable": true, "color": Color.WHITE, "solid": true},
	"bathtub": {"name": "Bathtub", "size": Vector3(3.6, 0.58, 0.8), "colorable": true, "color": Color.WHITE, "solid": true},
	"toilet": {"name": "Toilet", "size": Vector3(0.42, 0.85, 0.72), "colorable": true, "color": Color.WHITE, "solid": true},
	"towel_radiator": {"name": "Radiator", "size": Vector3(1.5, 0.6, 0.1), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
	"bath_shelf": {"name": "Bathroom shelf", "size": Vector3(0.6, 1.2, 0.28), "colorable": false, "color": Color.WHITE, "solid": true},
	"towel_rail": {"name": "Towel rail", "size": Vector3(0.6, 0.12, 0.12), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true},
}

# Hinged glass shower door: AnimatableBody3D leaf (rotates about its own origin = the hinge) that
# swings away from the player on proximity, like door.gd. Local +x runs along the leaf.
class ShowerDoor extends Node3D:
	const OPEN_DIST := 1.4
	const OPEN_ANGLE := deg_to_rad(95.0)
	const OPEN_TIME := 0.35
	var leaf := AnimatableBody3D.new()
	var centre := Vector3.ZERO
	var open := false
	var sign_ := 1.0
	var t := 0.0

	func _physics_process(dt: float) -> void:
		if not is_inside_tree():
			return
		var pl := Net.who() as Node3D
		if pl:
			var near := pl.global_position.distance_to(to_global(centre)) < OPEN_DIST
			if near and not open:
				sign_ = 1.0 if to_local(pl.global_position).z > 0.0 else -1.0
			open = near
		t = move_toward(t, 1.0 if open else 0.0, dt / OPEN_TIME)
		leaf.rotation.y = sign_ * OPEN_ANGLE * smoothstep(0.0, 1.0, t)

# Box between a and b (local), cut into ~1 m cells against the affine PS1 warp.
static func _b(p: Prop, a: Vector3, b: Vector3, kind: String, tint := Color.WHITE, collide := false) -> void:
	var sz := (b - a).abs()
	var bm := BoxMesh.new()
	bm.size = sz
	bm.subdivide_width = int(sz.x)
	bm.subdivide_height = int(sz.y)
	bm.subdivide_depth = int(sz.z)
	var c := (a + b) * 0.5
	p.mesh(bm, kind, tint, Transform3D(Basis(), c))
	if collide:
		p.add_collider(c, sz)

static func build(type: String, p: Prop) -> void:
	match type:
		"double_sink": _double_sink(p)
		"mirror": _mirror(p)
		"shower": _shower(p)
		"bathtub": _bathtub(p)
		"toilet": _toilet(p)
		"towel_radiator": _towel_radiator(p)
		"bath_shelf": _shelf(p)
		"towel_rail": _towel_rail(p)

# ---------------------------------------------------------------- double sink
static func _double_sink(p: Prop) -> void:
	var w := p.size.x
	var d := p.size.z
	var zb := -d * 0.5
	var zf := d * 0.5
	p.add_collider(Vector3(0, 0.41, 0), Vector3(w, 0.82, d))
	_b(p, Vector3(-w * 0.5, 0, zb), Vector3(w * 0.5, 0.08, zf - 0.05), "dark")               # plinth
	_b(p, Vector3(-w * 0.5, 0.07, zb), Vector3(w * 0.5, 0.79, zf), "oak")                    # cabinet
	_b(p, Vector3(-w * 0.5 - 0.01, 0.78, zb), Vector3(w * 0.5 + 0.01, 0.82, zf + 0.015), "ceramic", p.color)   # counter
	_b(p, Vector3(-w * 0.5, 0.8, zb), Vector3(w * 0.5, 0.9, zb + 0.03), "ceramic", p.color)  # backsplash
	for gx in [-0.25, 0.0, 0.25]:   # door gaps
		var x: float = gx * w
		_b(p, Vector3(x - 0.006, 0.1, zf - 0.002), Vector3(x + 0.006, 0.76, zf + 0.004), "dark")
	for dx in [-0.375, -0.125, 0.125, 0.375]:   # handles
		var hx: float = dx * w + (-0.07 if dx < 0.0 else 0.07) * (-1.0 if absf(dx) < 0.2 else 1.0)
		_b(p, Vector3(hx - 0.01, 0.62, zf), Vector3(hx + 0.01, 0.74, zf + 0.025), "metal", CHROME)
	for sx in [-0.25, 0.25]:
		var x: float = sx * w
		p.cyl(Vector3(x, 0.82, 0.03), 0.13, 0.2, 0.12, "ceramic", p.color, 16, false)          # vessel basin
		p.cyl(Vector3(x, 0.94, 0.03), 0.165, 0.165, 0.012, "bath_floor", Color.WHITE, 16, false)  # dark bowl
		p.cyl(Vector3(x, 0.82, zb + 0.05), 0.015, 0.015, 0.2, "metal", CHROME, 8, false)       # tap stem
		_b(p, Vector3(x - 0.012, 1.0, zb + 0.04), Vector3(x + 0.012, 1.03, zb + 0.2), "metal", CHROME)
		_b(p, Vector3(x - 0.05, 0.96, zb + 0.035), Vector3(x + 0.05, 0.99, zb + 0.065), "metal", CHROME)   # handle bar

# ---------------------------------------------------------------- mirror (wall decor, 1 of 3)
static func _mirror(p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	_b(p, Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, h, 0.04), "door")                             # dark frame
	_b(p, Vector3(-w * 0.5 + 0.035, 0.035, 0.03), Vector3(w * 0.5 - 0.035, h - 0.035, 0.05), "mirror")
	_b(p, Vector3(-w * 0.5 + 0.05, h - 0.02, 0.01), Vector3(w * 0.5 - 0.05, h + 0.06, 0.1), "frosted")   # light strip

# ---------------------------------------------------------------- shower (pillar on local -x, front +z)
static func _shower(p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var zb := -d * 0.5
	var zf := d * 0.5 - 0.05           # glass plane
	var px := -w * 0.5 + 0.17          # pillar inner face = hinge line
	var fx := w * 0.5 - 0.4            # fixed panel starts here
	# tray + drain
	_b(p, Vector3(-w * 0.5, 0, zb), Vector3(w * 0.5, 0.06, d * 0.5), "ceramic", p.color)
	p.cyl(Vector3(0, 0.059, 0.05), 0.06, 0.06, 0.004, "metal", Color(1.5, 1.5, 1.5), 12, false)
	# tiled partition pillar between shower and tub, up to the ceiling
	_b(p, Vector3(-w * 0.5, 0, zb), Vector3(px, h, d * 0.5), "bath_wall", Color.WHITE, true)
	# fixed glass panel + chrome frame
	_b(p, Vector3(fx, 0.06, zf - 0.012), Vector3(w * 0.5, 1.9, zf + 0.012), "glass", Color.WHITE, true)
	for fb in [[fx, 0.06, fx + 0.03, 1.93], [w * 0.5 - 0.03, 0.06, w * 0.5, 1.93], [fx, 1.9, w * 0.5, 1.93]]:
		_b(p, Vector3(fb[0], fb[1], zf - 0.02), Vector3(fb[2], fb[3], zf + 0.02), "metal", CHROME)
	# hinged leaf
	var hinge := Vector3(px + 0.005, 0.07, zf)
	var lw := fx - 0.02 - hinge.x
	var lh := 1.82
	var door := ShowerDoor.new()
	door.position = hinge
	door.centre = Vector3(lw * 0.5, 0, 0)
	p.root.add_child(door)
	var leaf := door.leaf
	leaf.sync_to_physics = true
	door.add_child(leaf)
	if p.solid:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(lw, lh, 0.03)
		cs.shape = bs
		cs.position = Vector3(lw * 0.5, lh * 0.5, 0)
		leaf.add_child(cs)
	p.box(Vector3(0, 0, -0.012), Vector3(lw, lh, 0.012), "glass", Color.WHITE, false, leaf)
	for fb in [[0.0, 0.0, 0.03, lh], [lw - 0.03, 0.0, lw, lh], [0.0, lh - 0.03, lw, lh], [0.0, 0.0, lw, 0.03]]:
		p.box(Vector3(fb[0], fb[1], -0.02), Vector3(fb[2], fb[3], 0.02), "metal", CHROME, false, leaf)
	p.box(Vector3(lw - 0.1, 0.85, 0.02), Vector3(lw - 0.08, 1.05, 0.05), "metal", CHROME, false, leaf)   # handle
	# shower pipe, arm, head, mixer
	var sx := 0.2
	p.cyl(Vector3(sx, 0.5, zb + 0.04), 0.015, 0.015, 1.5, "metal", CHROME, 8, false)
	_b(p, Vector3(sx - 0.015, 1.97, zb + 0.025), Vector3(sx + 0.015, 2.0, zb + 0.2), "metal", CHROME)
	p.cyl(Vector3(sx, 1.95, zb + 0.2), 0.08, 0.1, 0.04, "metal", CHROME, 12, false)
	_b(p, Vector3(sx - 0.05, 1.0, zb + 0.02), Vector3(sx + 0.05, 1.1, zb + 0.07), "metal", CHROME)

# ---------------------------------------------------------------- bathtub (stretches along p.size.x)
static func _bathtub(p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var x0 := -w * 0.5
	var x1 := w * 0.5
	var zb := -d * 0.5
	var zf := d * 0.5
	p.add_collider(Vector3(0, h * 0.5, 0), Vector3(w, h, d))
	var bl := minf(2.0, w)                       # basin length; the rest is a tiled ledge at each end
	var bx0 := -bl * 0.5
	var bx1 := bl * 0.5
	_b(p, Vector3(bx0, 0, zb), Vector3(bx1, 0.22, zf), "ceramic", p.color)                    # basin floor
	_b(p, Vector3(bx0, 0, zb), Vector3(bx1, h, zb + 0.08), "ceramic", p.color)                # back wall
	_b(p, Vector3(bx0, 0, zf - 0.08), Vector3(bx1, h, zf), "ceramic", p.color)                # front wall
	_b(p, Vector3(bx0, 0, zb), Vector3(bx0 + 0.08, h, zf), "ceramic", p.color)                # basin ends
	_b(p, Vector3(bx1 - 0.08, 0, zb), Vector3(bx1, h, zf), "ceramic", p.color)
	_b(p, Vector3(bx0, 0, zf - 0.02), Vector3(bx1, h - 0.08, zf + 0.01), "bath_wall")         # tiled apron
	if w - bl > 0.02:
		for lx in [[x0, bx0], [bx1, x1]]:   # ledges: solid tiled blocks flush with the rim
			var l0: float = lx[0]
			var l1: float = lx[1]
			_b(p, Vector3(l0, 0, zb), Vector3(l1, h + 0.004, zf + 0.01), "bath_wall")
	# chrome taps on the back wall at the local -x end of the basin
	var tx := bx0 + 0.5
	_b(p, Vector3(tx - 0.03, h + 0.02, zb), Vector3(tx + 0.03, h + 0.1, zb + 0.05), "metal", CHROME)
	_b(p, Vector3(tx - 0.03, h + 0.06, zb + 0.04), Vector3(tx + 0.03, h + 0.1, zb + 0.2), "metal", CHROME)
	for kx in [-0.15, 0.15]:
		p.cyl(Vector3(tx + kx, h + 0.03, zb + 0.01), 0.02, 0.02, 0.04, "metal", CHROME, 8, false)

# ---------------------------------------------------------------- toilet (close-coupled, lid up; ochre like the sinks)
# Ring rows: [y, half width, back z, front z] at the default size. The unclog minigame plays on this same prop: it moves
# the child node "water" with toilet_water().
const WC_SIDES := 16
const WC_BODY := [[0.0, 0.112, -0.27, 0.185], [0.03, 0.108, -0.265, 0.18], [0.1, 0.088, -0.25, 0.155], [0.18, 0.096, -0.24, 0.185],
	[0.26, 0.142, -0.22, 0.275], [0.33, 0.174, -0.2, 0.33], [0.385, 0.184, -0.185, 0.35], [0.402, 0.178, -0.18, 0.344]]
const WC_BOWL := [[0.402, 0.13, -0.07, 0.285], [0.385, 0.126, -0.066, 0.281], [0.31, 0.113, -0.045, 0.26],
	[0.25, 0.09, -0.01, 0.215], [0.2, 0.05, 0.045, 0.16]]
const WC_SEAT := [[0.404, 0.186, -0.13, 0.356], [0.422, 0.19, -0.133, 0.36], [0.434, 0.176, -0.122, 0.346],
	[0.434, 0.13, -0.072, 0.29], [0.424, 0.118, -0.06, 0.277], [0.398, 0.12, -0.062, 0.279], [0.404, 0.186, -0.13, 0.356]]
const WC_LID := [[0.0, 0.172, 0.006, 0.352], [0.006, 0.18, 0.0, 0.36], [0.016, 0.18, 0.0, 0.36], [0.024, 0.168, 0.01, 0.348]]
const WC_WATER := 0.3

static func _toilet(p: Prop) -> void:
	var w := p.size.x
	var d := p.size.z
	p.add_collider(Vector3(0, 0.4, 0), Vector3(w, 0.8, d))
	var xf := Transform3D(Basis.from_scale(p.size / (ITEMS["toilet"]["size"] as Vector3)), Vector3.ZERO)
	var seat := p.color * Color(1.1, 1.26, 1.9)
	_loft(p, _ovals(WC_BODY + WC_BOWL), "ceramic", p.color, xf, false, true)      # foot, bowl, rim and basin in one skin
	_loft(p, _ovals(WC_SEAT), "ceramic", seat, xf)
	var hinge := Vector3(0, 0.432, -0.142)
	_loft(p, _ovals(WC_LID), "ceramic", seat, xf * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-96.0)), hinge), true, true)
	for x in [-0.075, 0.075]:
		_loft(p, _slabs([[0.39, 0.018, -0.155, -0.115], [0.446, 0.018, -0.155, -0.115]], 0.004, x), "ceramic", seat, xf, true, true, true)
	_loft(p, _slabs([[0.24, 0.09, -0.33, -0.1], [0.34, 0.135, -0.345, -0.1], [0.394, 0.14, -0.348, -0.1]], 0.02), "ceramic", p.color, xf, true, true, true)   # shelf behind the bowl
	_loft(p, _slabs([[0.39, 0.165, -0.35, -0.215], [0.41, 0.175, -0.355, -0.208], [0.8, 0.198, -0.357, -0.203]], 0.025), "ceramic", p.color, xf, true, true, true)
	_loft(p, _slabs([[0.796, 0.208, -0.36, -0.193], [0.822, 0.208, -0.36, -0.193], [0.834, 0.196, -0.35, -0.204]], 0.028), "ceramic", p.color, xf, true, true, true)
	_loft(p, _ovals([[0.83, 0.03, -0.307, -0.247], [0.845, 0.03, -0.307, -0.247], [0.85, 0.024, -0.301, -0.253]]), "metal", CHROME * 1.8, xf, true, true)   # flush button
	var disc := CylinderMesh.new()   # unit disc, see toilet_water
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.004
	disc.radial_segments = WC_SIDES
	disc.rings = 1
	var water := p.mesh(disc, "mirror", Color(0.85, 1.05, 1.1), xf * toilet_water(WC_WATER))
	water.name = "water"
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Transform of the unit water disc filling the basin at height y (default size).
static func toilet_water(y: float) -> Transform3D:
	var r: Array = WC_BOWL[-1]
	for i in WC_BOWL.size() - 1:
		var hi: Array = WC_BOWL[i]
		var lo: Array = WC_BOWL[i + 1]
		if y >= lo[0]:
			var k: float = clampf(inverse_lerp(lo[0], hi[0], y), 0.0, 1.0)
			r = [y, lerpf(lo[1], hi[1], k), lerpf(lo[2], hi[2], k), lerpf(lo[3], hi[3], k)]
			break
	return Transform3D(Basis.from_scale(Vector3(r[1] + 0.003, 1.0, (r[3] - r[2]) * 0.5 + 0.003)), Vector3(0, y, (r[2] + r[3]) * 0.5))

static func _ovals(rows: Array) -> Array:
	var out := []
	for r: Array in rows:
		var ring := PackedVector3Array()
		for j in WC_SIDES:
			var a := TAU * j / WC_SIDES
			ring.append(Vector3(r[1] * sin(a), r[0], (r[2] + r[3]) * 0.5 + (r[3] - r[2]) * 0.5 * cos(a)))
		out.append(ring)
	return out

# Rectangles with corners cut by `c`, centred on x.
static func _slabs(rows: Array, c: float, x := 0.0) -> Array:
	var out := []
	for r: Array in rows:
		var ring := PackedVector3Array()
		for q: Array in [[1, r[3], -c, 0.0], [1, r[3], 0.0, -c], [1, r[2], 0.0, c], [1, r[2], -c, 0.0],
				[-1, r[2], c, 0.0], [-1, r[2], 0.0, c], [-1, r[3], 0.0, -c], [-1, r[3], c, 0.0]]:
			ring.append(Vector3(x + q[0] * r[1] + q[2], r[0], q[1] + q[3]))
		out.append(ring)
	return out

# Skin over rings (counter-clockwise from above, going up outside); caps close the first / last ring.
static func _loft(p: Prop, rings: Array, kind: String, tint: Color, xf: Transform3D, cap0 := false, cap1 := false, flat := false) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1 if flat else 0)
	var m: int = rings[0].size()
	for i in rings.size() - 1:
		for j in m:
			var k := (j + 1) % m
			for v: Vector3 in [rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][j], rings[i + 1][k], rings[i][k]]:
				st.add_vertex(v)
	for e: Array in [[cap0, rings[0], 1], [cap1, rings[-1], -1]]:
		if not e[0]:
			continue
		st.set_smooth_group(-1)
		var c := Vector3.ZERO
		for v: Vector3 in e[1]:
			c += v / m
		for j in m:
			var k := (j + 1) % m
			st.add_vertex(c)
			st.add_vertex(e[1][j if e[2] > 0 else k])
			st.add_vertex(e[1][k if e[2] > 0 else j])
	st.generate_normals()
	return p.mesh(st.commit(), kind, tint, xf)

# ---------------------------------------------------------------- radiator (same as the hallway one, wall decor)
static func _towel_radiator(p: Prop) -> void:
	p.box(Vector3(0.55, 0.3, 0.065), Vector3(0.49, 0.36, -0.01), "metal", Color.WHITE, false)
	p.box(Vector3(-0.4, 0.3, 0.065), Vector3(-0.46, 0.36, -0.01), "metal", Color.WHITE, false)
	p.box(Vector3(0.75, 0.15, 0.07), Vector3(-0.75, 0.75, 0.01), "radiator", Color.WHITE, false)
	p.box(Vector3(0.75, 0.33, 0.08), Vector3(-0.75, 0.36, 0.03), "radiator", Color.WHITE, false)
	p.box(Vector3(0.75, 0.55, 0.08), Vector3(-0.75, 0.58, 0.03), "radiator", Color.WHITE, false)

# ---------------------------------------------------------------- shelf unit (white, open)
static func _shelf(p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	p.add_collider(Vector3(0, h * 0.5, 0), p.size)
	for x in [-w * 0.5, w * 0.5 - 0.04]:
		_b(p, Vector3(x, 0, -d * 0.5), Vector3(x + 0.04, h, d * 0.5), "radiator")
	for y in [0.06, 0.4, 0.74, 1.08]:
		var yy: float = minf(y, h - 0.04)
		_b(p, Vector3(-w * 0.5, yy - 0.02, -d * 0.5), Vector3(w * 0.5, yy + 0.02, d * 0.5), "radiator")
	_b(p, Vector3(-w * 0.5, h - 0.04, -d * 0.5), Vector3(w * 0.5, h, d * 0.5), "radiator")

# ---------------------------------------------------------------- chrome towel rail along local x
static func _towel_rail(p: Prop) -> void:
	var w := p.size.x
	_b(p, Vector3(-w * 0.5, 0.045, 0.07), Vector3(w * 0.5, 0.075, 0.1), "metal", CHROME)
	for x in [-w * 0.5, w * 0.5 - 0.03]:
		_b(p, Vector3(x, 0.02, 0.0), Vector3(x + 0.03, 0.1, 0.12), "metal", CHROME)
