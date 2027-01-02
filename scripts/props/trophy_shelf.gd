# Catalogue module "trophy_shelf" (contract: catalog.gd): where the eight statues of scripts/acts/statues.gd stand, three
# designs. Wall items: origin at the lower end of the back, front +z. Places: four above four, in the list's order from
# the upper left; the jokes in a third row of five below them (only shelf 1 has it). Catalog.make() gives the empty shelf; fill() puts the won statues in.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Decor = preload("res://scripts/props/living_decor.gd")   # its glow, lamp and rod helpers
const Statues = preload("res://scripts/acts/statues.gd")

const ITEMS := {
	"trophy_shelf1": {"name": "Trophy shelf, wood with lamps", "size": Vector3(1.8, 1.38, 0.28), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 0.7},
	"trophy_shelf2": {"name": "Trophy cabinet, glass", "size": Vector3(1.8, 1.4, 0.3), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 0.7},
	"trophy_shelf3": {"name": "Trophy shelf, beer crates", "size": Vector3(1.72, 1.5, 0.3), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 0.45},
}

const PITCH := 0.42
# What stands on the labels (statues.gd titles, cut to eight letters a line).
const SHORT := {"guanyin": "GUANYIN", "saint": "SAINT", "blacklung": "BLACK\nLUNG", "combostar": "COMBO\nSTAR",
	"pacifist": "PACIFIST", "dirtydancing": "DIRTY\nDANCING", "ironliver": "IRON\nLIVER", "diplomat": "DIPLOMAT",
	"fecal": "FECAL\nSTATUE", "bum": "LAZY\nBUM", "alcoholic": "ALCO-\nHOLIC", "loser": "LOSER", "death": "DEATH"}
const INK := Color(0.14, 0.08, 0.04)
const LOW := -0.46   # the jokes' board

static var _flat := {}

static func build(type: String, p: Prop) -> void:
	match type:
		"trophy_shelf1": _wood(p)
		"trophy_shelf2": _cabinet(p)
		"trophy_shelf3": _crates(p)
	fill(p.root, [])

# won: ids of statues.gd. A won place holds its statue, any other the dark shape of the one that belongs there.
static func fill(shelf: Node3D, won: Array) -> void:
	var old := shelf.get_node_or_null("Places")
	if old != null:
		shelf.remove_child(old)
		old.queue_free()
	var holder := Node3D.new()
	holder.name = "Places"
	shelf.add_child(holder)
	var labels := Node3D.new()   # not in Places: that holds the statues, in the order of the list
	labels.name = "JokeLabels"
	var before := shelf.get_node_or_null("JokeLabels")
	if before != null:
		shelf.remove_child(before)
		before.queue_free()
	shelf.add_child(labels)
	var spots: Array = shelf.get_meta("places")
	var back: float = shelf.get_meta("back")   # the face the shapes are stuck on
	var make: GDScript = load("res://scripts/props/catalog.gd")   # load: the catalogue preloads this file
	for i in mini(Statues.LIST.size(), spots.size()):
		var e: Dictionary = Statues.LIST[i]
		var n: Node3D = make.make(e.type)
		n.position = spots[i]
		holder.add_child(n)
		if e.has("joke"):   # its name is a secret, too
			_write(labels, SHORT[e.id] if e.id in won else "???", Vector3(spots[i].x, LOW - 0.086, 0.276), INK)
		if e.id in won:
			n.name = "Won_" + str(e.id)
			continue
		n.name = "Missing_" + str(e.id)
		n.remove_from_group("catalog")
		n.position.z = back + 0.003
		n.scale = Vector3(1.0, 1.0, 0.02)
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _plain(Color(0.035, 0.028, 0.03))
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Unlit, one colour.
static func _plain(c: Color) -> StandardMaterial3D:
	if not _flat.has(c):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		if c.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flat[c] = m
	return _flat[c]

static func _slab(p: Prop, a: Vector3, b: Vector3, c: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	var mi := p.mesh(bm, "trim", Color.WHITE, Transform3D(Basis(), (a + b) * 0.5))
	mi.material_override = _plain(c)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# The label board of place i: its face at z, centred on (x, y).
static func _label(p: Prop, i: int, at: Vector3, board: Color, ink: Color, tight := false) -> void:
	var lines: PackedStringArray = SHORT[Statues.LIST[i].id].split("\n")
	var half := Vector2(0.19, 0.074)
	if tight:   # no more tape than the name needs, so the crate still shows
		var long := 0
		for t: String in lines:
			long = maxi(long, t.length())
		half = Vector2(minf(0.19, 0.035 + long * 0.0205), 0.048 if lines.size() == 1 else 0.082)
	_slab(p, at + Vector3(-half.x, -half.y, -0.008), at + Vector3(half.x, half.y, 0.0), board)
	_write(p.root, SHORT[Statues.LIST[i].id], at, ink)

static func _write(on: Node3D, text: String, at: Vector3, ink: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = 0.00148
	l.line_spacing = -18
	l.modulate = ink
	l.outline_size = 5   # thicker strokes: thin ones break up at 320x240
	l.outline_modulate = ink
	l.shaded = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	l.position = at + Vector3(0, 0, 0.004)
	on.add_child(l)

static func _x(i: int) -> float:
	return (i % 4 - 1.5) * PITCH

# 1: oak wall shelf, two rows, a little warm lamp over every place.
static func _wood(p: Prop) -> void:
	var oak := Color(0.95, 0.72, 0.48)
	var spots := []
	for k in 12:   # back of upright planks, two shades
		p.box(Vector3(-0.87 + k * 0.145, LOW - 0.03, 0.0), Vector3(-0.87 + (k + 1) * 0.145, 1.34, 0.014), "oak", oak * (0.55 if k % 2 == 0 else 0.48), false)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 0.865, LOW - 0.07, 0.0), Vector3(s * 0.9, 1.38, 0.27), "oak", oak * 0.9, false)
	for top: float in [LOW, 0.17, 0.8, 1.37]:
		p.box(Vector3(-0.88, top - 0.035, 0.005), Vector3(0.88, top, 0.262), "oak", oak, false)
	for i in 8:
		var y := 0.8 if i < 4 else 0.17
		spots.append(Vector3(_x(i), y, 0.135))
		_label(p, i, Vector3(_x(i), y - 0.086, 0.276), Color(0.93, 0.87, 0.72), INK)
		var under := y + (0.535 if i < 4 else 0.595)
		p.cyl(Vector3(_x(i), under - 0.022, 0.215), 0.034, 0.026, 0.024, "metal", Color(1.6, 1.2, 0.6), 8, false)
		Decor._shine(p, Decor._cone(0.024, 0.024, 0.006, 8), Color(1.0, 0.85, 0.55), Vector3(_x(i), under - 0.025, 0.215))
	for i in 5:
		var x := (i - 2) * 0.336
		spots.append(Vector3(x, LOW, 0.135))
		_slab(p, Vector3(x - 0.155, LOW - 0.16, 0.268), Vector3(x + 0.155, LOW - 0.012, 0.276), Color(0.93, 0.87, 0.72))
		p.cyl(Vector3(x, LOW + 0.573, 0.215), 0.034, 0.026, 0.024, "metal", Color(1.6, 1.2, 0.6), 8, false)
		Decor._shine(p, Decor._cone(0.024, 0.024, 0.006, 8), Color(1.0, 0.85, 0.55), Vector3(x, LOW + 0.57, 0.215))
	for x: float in [-0.45, 0.45]:
		Decor._light(p, Vector3(x, LOW + 0.49, 0.3), 0.5, 0.62)
	for y: float in [0.68, 1.26]:
		for x: float in [-0.63, -0.21, 0.21, 0.63]:
			Decor._light(p, Vector3(x, y - 0.02, 0.27), 0.34, 0.62)
	p.root.set_meta("places", spots)
	p.root.set_meta("back", 0.014)

# 2: black glass cabinet, red velvet inside, LED strips, brass plates.
static func _cabinet(p: Prop) -> void:
	var black := Color(0.5, 0.42, 0.4)
	var velvet := Color(0.55, 0.06, 0.08)
	var spots := []
	p.box(Vector3(-0.87, 0.14, 0.0), Vector3(0.87, 1.33, 0.012), "plaster", velvet, false)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * 0.855, 0.0, 0.0), Vector3(s * 0.9, 1.4, 0.3), "dark", black, false)
		Decor._shine(p, Decor._cone(0.008, 0.008, 1.0, 4), Color(1.0, 0.93, 0.75), Vector3(s * 0.84, 0.72, 0.245), Vector3(1, 1.1, 1))
	for r: Array in [[0.0, 0.17], [0.64, 0.8], [1.3, 1.4]]:   # front rails and what is behind them
		p.box(Vector3(-0.858, r[0], 0.262), Vector3(0.858, r[1], 0.292), "dark", black, false)
	for top: float in [0.17, 0.8]:
		p.box(Vector3(-0.858, top - 0.035, 0.005), Vector3(0.858, top, 0.265), "plaster", velvet * 0.8, false)
	p.box(Vector3(-0.858, 1.33, 0.005), Vector3(0.858, 1.4, 0.265), "dark", black, false)
	p.box(Vector3(-0.93, 1.385, 0.0), Vector3(0.93, 1.42, 0.315), "dark", black * 1.3, false)
	_slab(p, Vector3(-0.855, 1.337, 0.293), Vector3(0.855, 1.347, 0.296), Color(0.75, 0.58, 0.22))
	for y: float in [0.625, 1.285]:
		Decor._shine(p, Decor._cone(0.008, 0.008, 1.0, 4), Color(1.0, 0.93, 0.75), Vector3(0, y, 0.245), Vector3.ONE)
		var strip := p.root.get_child(p.root.get_child_count() - 1) as MeshInstance3D
		strip.transform = Transform3D(Basis(Vector3.BACK, PI / 2) * Basis.from_scale(Vector3(1, 1.68, 1)), Vector3(0, y, 0.245))
		for x: float in [-0.63, -0.21, 0.21, 0.63]:
			Decor._light(p, Vector3(x, y - 0.04, 0.235), 0.33, 0.62, Color(1.0, 0.82, 0.6))
	for gap: Array in [[0.17, 0.64], [0.8, 1.3]]:   # glass: two sliding panes a row, a glint and a knob on each
		for s: float in [-1.0, 1.0]:
			var z := 0.268 + 0.004 * s
			_slab(p, Vector3(s * 0.01, gap[0], z), Vector3(s * 0.855, gap[1], z + 0.002), Color(0.7, 0.85, 1.0, 0.045))
			for k in 2:
				var bm := BoxMesh.new()
				bm.size = Vector3(0.008 if k == 0 else 0.004, 0.2 - 0.07 * k, 0.001)
				var g := p.mesh(bm, "trim", Color.WHITE, Transform3D(Basis(Vector3.BACK, -0.6), Vector3(s * 0.855 - 0.1 + 0.03 * k, gap[1] - 0.11, z + 0.004)))
				g.material_override = _plain(Color(1, 1, 1, 0.3))
			p.cyl(Vector3(s * 0.035, gap[0] + 0.03, z + 0.008), 0.006, 0.006, 0.05, "metal", Color(3, 2.4, 1.2), 6, false)
	for i in 8:
		var y := 0.8 if i < 4 else 0.17
		spots.append(Vector3(_x(i), y, 0.135))
		_label(p, i, Vector3(_x(i), y - 0.083, 0.302), Color(0.82, 0.66, 0.3), Color(0.08, 0.05, 0.02))
	p.root.set_meta("places", spots)
	p.root.set_meta("back", 0.012)

# 3: eight beer crates screwed upside down to the wall, names on masking tape, a fairy light round it all.
static func _crates(p: Prop) -> void:
	var cols: Array[Color] = [Color(0.75, 0.06, 0.04), Color(0.95, 0.62, 0.03), Color(0.04, 0.34, 0.12), Color(0.05, 0.16, 0.55)]
	var order := [0, 1, 2, 3, 2, 3, 0, 1]
	var lift := [0.02, 0.05, 0.0, 0.035, 0.0, 0.025, 0.045, 0.01]
	var spots := []
	for i in 8:
		var x := _x(i)
		var y: float = (0.75 if i < 4 else 0.0) + lift[i]
		_crate(p, x, y, cols[order[i]].srgb_to_linear())
		spots.append(Vector3(x, y + 0.28, 0.145))
		_label(p, i, Vector3(x + (0.004 if i % 2 == 0 else -0.004), y + 0.132, 0.294), Color(0.9, 0.84, 0.62), Color(0.05, 0.05, 0.09), true)
		var ring := TorusMesh.new()   # where it stands, or stood: a ring in the dust
		ring.inner_radius = 0.075
		ring.outer_radius = 0.092
		ring.rings = 12
		ring.ring_segments = 4
		p.mesh(ring, "plaster", Color(1.4, 1.35, 1.2), Transform3D(Basis.from_scale(Vector3(1, 0.2, 1)), Vector3(x, y + 0.28, 0.145)))
	# the fairy light: over the upper statues, down the sides, and behind the lower row
	var runs := [
		[Vector3(-0.86, 0.3, 0.03), Vector3(-0.85, 1.46, 0.03), Vector3(-0.42, 1.52, 0.03), Vector3(0.0, 1.47, 0.03), Vector3(0.42, 1.53, 0.03), Vector3(0.85, 1.47, 0.03), Vector3(0.86, 0.3, 0.03)],
		[Vector3(-0.86, 0.72, 0.03), Vector3(-0.42, 0.64, 0.03), Vector3(0.0, 0.73, 0.03), Vector3(0.42, 0.65, 0.03), Vector3(0.86, 0.72, 0.03)],
	]
	var bulbs: Array[Color] = [Color(1.0, 0.82, 0.4), Color(1.0, 0.62, 0.25), Color(1.0, 0.9, 0.65)]
	var n := 0
	for run: Array in runs:
		for k in run.size() - 1:
			var a: Vector3 = run[k]
			var b: Vector3 = run[k + 1]
			Decor._rod(p, a, b, 0.004, "dark", Color(0.4, 0.5, 0.4), 3)
			var count := maxi(1, int(a.distance_to(b) / 0.11))
			for j in count:
				Decor._shine(p, Decor._sphere(0.016), bulbs[n % 3], a.lerp(b, (j + 0.5) / count) + Vector3(0, -0.012, 0.01))
				n += 1
	for y: float in [0.62, 1.38]:
		for x: float in [-0.63, -0.21, 0.21, 0.63]:
			Decor._light(p, Vector3(x, y, 0.36), 0.3, 0.6)
	p.root.set_meta("places", spots)
	p.root.set_meta("back", 0.0)

# One crate, 0.4 x 0.28 x 0.28, its bottom up: rim, corner posts, slats, and the dark between them.
static func _crate(p: Prop, x: float, y: float, c: Color) -> void:
	p.box(Vector3(x - 0.188, y + 0.012, 0.01), Vector3(x + 0.188, y + 0.262, 0.268), "dark", Color(0.3, 0.3, 0.3), false)
	p.box(Vector3(x - 0.2, y + 0.245, 0.0), Vector3(x + 0.2, y + 0.28, 0.282), "trim", c, false)   # the bottom, now the top
	p.box(Vector3(x - 0.2, y, 0.0), Vector3(x + 0.2, y + 0.038, 0.282), "trim", c, false)
	p.box(Vector3(x - 0.2, y + 0.11, 0.004), Vector3(x + 0.2, y + 0.15, 0.278), "trim", c * 0.85, false)
	for dx: float in [-0.182, -0.062, 0.062, 0.182]:
		var w := 0.018 if absf(dx) > 0.1 else 0.009
		p.box(Vector3(x + dx - w, y + 0.02, 0.01), Vector3(x + dx + w, y + 0.26, 0.28), "trim", c, false)
	for s: float in [-1.0, 1.0]:   # the screws that hold it, with their washers
		var at := Vector3(x + s * 0.178, y + 0.262, 0.284)
		_slab(p, at - Vector3(0.014, 0.014, 0.002), at + Vector3(0.014, 0.014, 0.001), Color(0.62, 0.64, 0.66))
		_slab(p, at - Vector3(0.006, 0.006, 0.0), at + Vector3(0.006, 0.006, 0.004), Color(0.22, 0.22, 0.24))
