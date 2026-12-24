# Catalogue category "bar" (see catalog.gd for the module contract): closed L-shaped pallet bar (both ends against a
# wall, no door) with kegs on the counter, beer crates and a bottle shelf behind.
# Local frame: footprint x -1.1..1.1, z -0.885..0.885. +z = guest side, the +x end and z = -0.885 stand against walls.
# Front counter z 0.33..0.885, return leg x -1.1..-0.55; the bartender stands inside (x -0.55..1.1, z < 0.33).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const KEG = preload("res://scripts/props/keg.gd")
const STORAGE = preload("res://scripts/props/storage.gd")
const JOB_PROPS = preload("res://scripts/props/jobs.gd")

const TOP := 1.08      # top of the counter's top board (above the floor)
const STEP := 0.255    # pallet layer pitch
const BROWN := Color(0.7, 0.45, 0.25)
const CLEAR := Color(1.4, 1.4, 1.4)

const ITEMS := {
	"bar_l": {"name": "Pallet bar (L)", "size": Vector3(2.2, 2.2, 1.77), "colorable": false, "color": Color.WHITE, "solid": true},
}

static func build(type: String, p: Prop) -> void:
	if type == "bar_l":
		_bar(p)

static func _bar(p: Prop) -> void:
	for i in 4:
		var y0: float = i * STEP
		var y1: float = y0 + 0.2
		# front counter: guest and inner face (split in two against the texture warp)
		p.box(Vector3(-1.07, y0, 0.74), Vector3(0.02, y1, 0.84), "pine", Color.WHITE, false)
		p.box(Vector3(0.0, y0, 0.74), Vector3(1.1, y1, 0.84), "pine", Color.WHITE, false)
		p.box(Vector3(-0.67, y0, 0.36), Vector3(0.22, y1, 0.46), "pine", Color.WHITE, false)
		p.box(Vector3(0.2, y0, 0.36), Vector3(1.1, y1, 0.46), "pine", Color.WHITE, false)
		# return leg: outer and inner face
		p.box(Vector3(-1.07, y0, -0.885), Vector3(-0.97, y1, 0.0), "pine", Color.WHITE, false)
		p.box(Vector3(-1.07, y0, -0.02), Vector3(-0.97, y1, 0.84), "pine", Color.WHITE, false)
		p.box(Vector3(-0.67, y0, -0.885), Vector3(-0.57, y1, 0.46), "pine", Color.WHITE, false)
	# pallet blocks
	for x: float in [-1.02, -0.34, 0.34, 0.91]:
		p.box(Vector3(x, 0, 0.41), Vector3(x + 0.18, TOP - 0.03, 0.79), "pine", Color.WHITE, false)
	for z: float in [-0.87, -0.3]:
		p.box(Vector3(-1.02, 0, z), Vector3(-0.62, TOP - 0.03, z + 0.18), "pine", Color.WHITE, false)
	# counter top
	p.box(Vector3(-1.1, TOP - 0.05, 0.33), Vector3(0.0, TOP, 0.885), "pine", Color.WHITE, false)
	p.box(Vector3(0.0, TOP - 0.05, 0.33), Vector3(1.1, TOP, 0.885), "pine", Color.WHITE, false)
	p.box(Vector3(-1.1, TOP - 0.05, -0.885), Vector3(-0.55, TOP, 0.33), "pine", Color.WHITE, false)
	# colliders: 4 cm below the top, so the job's counter hotspot (to 1.05) wins the interact ray over the counter
	var ch := TOP - 0.04
	p.add_collider(Vector3(0.0, ch * 0.5, 0.6075), Vector3(2.2, ch, 0.555))
	p.add_collider(Vector3(-0.825, ch * 0.5, -0.2775), Vector3(0.55, ch, 1.215))
	# clutter (keep clear: the cigarette pack around (0.68, 0.46) and the take-drink spots)
	_bottle(p, Vector3(0.95, TOP, 0.5), BROWN, 0.22, 0.035)
	_bottle(p, Vector3(-0.95, TOP, 0.55), CLEAR, 0.28, 0.04)
	p.cyl(Vector3(-0.75, TOP, 0.7), 0.032, 0.045, 0.1, "ceramic", Color(0.9, 0.1, 0.1), 6, false)
	var coil := TorusMesh.new()
	coil.inner_radius = 0.035
	coil.outer_radius = 0.07
	coil.rings = 8
	coil.ring_segments = 4
	p.mesh(coil, "metal", Color.WHITE, Transform3D(Basis(), Vector3(-0.75, TOP + 0.02, 0.45)))
	# drinks for the taking, on the guest edge
	var tb := _group(p, "TakeBeer", Vector3(0.1, TOP, 0.73))
	for i in 3:
		_bottle(p, Vector3(-0.09 + 0.09 * i, 0, 0.04 * (i % 2)), BROWN, 0.24, 0.035, tb)
	var tl := _group(p, "TakeLong", Vector3(-0.35, TOP, 0.73))
	var cols := [JOB_PROPS.COLA, JOB_PROPS.CLEAR, JOB_PROPS.COLA]
	for i in 3:
		var g := _group(p, "Glass%d" % i, Vector3(-0.1 + 0.1 * i, 0, 0.04 * (i % 2)), tl)
		JOB_PROPS.build("long_drink", Prop.new(g, cols[i], Vector3(0.07, 0.16, 0.07), false))
	# wall shelf against the back wall
	var tiers := [1.4, 1.75]
	for y: float in tiers:
		p.box(Vector3(0.05, y, -0.885), Vector3(1.08, y + 0.03, -0.66), "pine", Color.WHITE, false)
	for x: float in [0.05, 1.05]:
		p.box(Vector3(x, 1.3, -0.885), Vector3(x + 0.03, 1.9, -0.68), "pine", Color.WHITE, false)
	var kinds: Array = [null, BROWN, CLEAR]
	var n := 0
	for y: float in tiers:
		for i in 5:
			_bottle(p, Vector3(0.18 + 0.19 * i, y + 0.03, -0.77), kinds[n % 3], 0.2 + 0.03 * (n % 2), 0.032)
			n += 1
	# 3 see-through kegs on the return leg, taps (+z) turned to the bartender (+x)
	for i in 3:
		var k := Node3D.new()
		k.name = "Keg%d" % i
		k.set_script(KEG)
		k.set("colour", cols[i])
		k.position = Vector3(-0.85, TOP, -0.68 + 0.28 * i)
		k.rotation.y = PI * 0.5
		p.root.add_child(k)
	# beer crates on the floor against the back wall
	var cn := 0
	for cp: Vector3 in [Vector3(-0.3, 0, -0.705), Vector3(0.22, 0, -0.705), Vector3(-0.3, 0.26, -0.705)]:
		_crate(p, cn, cp)
		cn += 1

static func _group(p: Prop, name: String, at: Vector3, parent: Node3D = null) -> Node3D:
	var g := Node3D.new()
	g.name = name
	g.position = at
	(parent if parent else p.root).add_child(g)
	return g

# Crate of beer bottles: Node3D "BeerCrate<i>" (group beer_crate), origin = floor centre, long side along x.
static func _crate(p: Prop, i: int, at: Vector3) -> void:
	var c := _group(p, "BeerCrate%d" % i, at)
	c.add_to_group("beer_crate")
	var b := STORAGE.Batch.new()
	STORAGE.crate(b, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO), Color(0.9, 0.7, 0.35))
	b.commit(p, c)
	p.add_collider(at + Vector3(0, 0.1, 0), Vector3(0.5, 0.2, 0.36))

# Bottle: 6-sided body plus a thin neck. base = bottom centre; tint null = default green.
static func _bottle(p: Prop, base: Vector3, tint: Variant, height: float, r: float, parent: Node3D = null) -> void:
	var c: Color = tint if tint is Color else Color.WHITE
	var parts := [p.cyl(base + Vector3(0, -0.005, 0), r, r, height * 0.65, "bottle", c, 6, false),
		p.cyl(base + Vector3(0, height * 0.65 - 0.02, 0), r * 0.5, r * 0.35, height * 0.4, "bottle", c, 6, false)]
	if parent:
		for m: Node3D in parts:
			p.root.remove_child(m)
			parent.add_child(m)
