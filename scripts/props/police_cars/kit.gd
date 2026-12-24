# Shared parts of the police car designs (this folder). A design is `const INFO` + `static func build(p)`: a drop-in for
# the catalogue's "police_car": front +z, wheels on y 0, child "Flasher" (on, roll(metres), set_door(0..1)), rear door on
# the car's -x side with its opening around z -0.5 (police.gd DOOR_AT), box colliders. All in car coordinates.
# The body is one loft: rings of (x, y) points along z, mirrored; every cell gets its material from the design, the door
# is cut out of the same cells, so it always fits. Everything is merged per material (few draw calls).
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")
const T = preload("res://scripts/psx_textures.gd")

const DARK := Color(0.03, 0.07, 0.25)      # blue lamp, off
const BLUE := Color(0.25, 0.5, 1.0)        # blue lamp, on
const WARM := Color(1.0, 0.95, 0.75)

class Flasher extends Node:
	var on := true
	var lamps: Array[StandardMaterial3D] = []   # left, right
	var lights: Array[OmniLight3D] = []
	var head: SpotLight3D
	var head_mat: StandardMaterial3D
	var wheels: Array[Node3D] = []
	var wheel_r := 0.33
	var door: Node3D
	var swing := Vector3(0, 1.15, 0)     # door: rotation when open ...
	var out := Vector3.ZERO              # ... or first out, then along `slide`
	var slide := Vector3.ZERO
	var pops: Array[Node3D] = []         # pop-up headlights, up while on
	var dodgy := false                   # a loose contact in the right lamp
	var _home := Vector3.INF
	var _t := 0.0

	func _process(dt: float) -> void:
		_t += dt
		var phase := int(_t * 7.0) % 4   # left, left-off, right, right-off
		for i in 2:
			var lit := on and phase == i * 2
			if dodgy and i == 1 and int(_t * 1.75) % 3 == 1:
				lit = false
			lamps[i].albedo_color = BLUE if lit else DARK
			lights[i].visible = lit
		head.visible = on
		head_mat.albedo_color = WARM if on else Color(0.55, 0.55, 0.5)
		for n in pops:
			n.rotation.x = move_toward(n.rotation.x, 0.0 if on else 1.3, dt * 3.0)

	func roll(metres: float) -> void:
		for w in wheels:
			w.rotate_x(metres / wheel_r)

	func set_door(k: float) -> void:
		if _home == Vector3.INF:
			_home = door.position
		door.rotation = swing * k
		door.position = _home + out * minf(k * 5.0, 1.0) + slide * clampf((k - 0.2) / 0.8, 0.0, 1.0)

static var _mats := {}
static var _art := {}

var p: Prop
var f := Flasher.new()
var _b := {}          # node -> {material -> Merge}
var _to: Node3D       # parts go into this node ...
var _off := Vector3.ZERO
var pivot_y := 0.0    # height of the door's hinge point (only matters when it swings up)

func _init(ctx: Prop) -> void:
	p = ctx
	_to = p.root
	f.name = "Flasher"
	f.head_mat = lamp_mat(WARM)
	for i in 2:
		f.lamps.append(lamp_mat(DARK))

# ---------- materials ----------

# Painted metal (the shared "trim" texture and shader), colour as you see it.
static func paint(c: Color, kind := "trim") -> Material:
	var key := kind + str(c)
	if not _mats.has(key):
		var l := c.srgb_to_linear()
		var m := ShaderMaterial.new()   # as Prop.mat(), but with exact_depth: all flat-shaded, no pieces poking through
		m.shader = Prop.SHADER
		m.set_shader_parameter("tex", T.make(kind))
		m.set_shader_parameter("density", T.DENSITY[kind])
		m.set_shader_parameter("tint", Vector3(l.r, l.g, l.b))
		_mats[key] = m
	return _mats[key]

# Unlit: insides, red lights.
static func lit(c: Color) -> Material:
	var key := "lit" + str(c)
	if not _mats.has(key):
		_mats[key] = lamp_mat(c)
	return _mats[key]

static func lamp_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# A picture drawn once: draw(img), dithered to the PlayStation's colours.
static func art(name: String, w: int, h: int, draw: Callable) -> Material:
	if not _art.has(name):
		var img := Image.create_empty(w, h, false, Image.FORMAT_RGB8)
		draw.call(img)
		var m := ShaderMaterial.new()
		m.shader = Prop.SHADER
		m.set_shader_parameter("tex", T.paint(w, h, img.get_pixel))
		_art[name] = m
	return _art[name]

# The colour paint(c) really has on the car, for picture backgrounds.
static func on_car(c: Color) -> Color:
	return (c.srgb_to_linear() * Color(0.86, 0.84, 0.78).srgb_to_linear()).linear_to_srgb()

const FONT := {
	"A": 0x0E11111F111111, "B": 0x1E11111E11111E, "C": 0x0E11101010110E, "D": 0x1E11111111111E, "E": 0x1F10101E10101F,
	"F": 0x1F10101E101010, "G": 0x0E11101711110E, "H": 0x1111111F111111, "I": 0x0E04040404040E, "K": 0x11121418141211,
	"L": 0x1010101010101F, "M": 0x111B1515111111, "N": 0x11191513111111, "O": 0x0E11111111110E, "P": 0x1E11111E101010,
	"R": 0x1E11111E141211, "S": 0x0F10100E01011E, "T": 0x1F040404040404, "U": 0x1111111111110E, "V": 0x11111111110A04,
	"W": 0x11111115151B11, "X": 0x11110A040A1111, "Y": 0x11110A04040404, "J": 0x0702020202120C, "Q": 0x0E11111115120D,
	"Z": 0x1F01020408101F, "0": 0x0E11131519110E, "1": 0x040C040404040E, "2": 0x0E11010608101F, "3": 0x0E11010601110E,
	"4": 0x02060A121F0202, "5": 0x1F101E0101110E, "!": 0x04040404040004, "?": 0x0E110102040004, "'": 0x04040000000000,
	" ": 0, "-": 0x0000001F000000,
}

# 5x7 pixel letters, one cell = 6 * sx wide.
static func text(img: Image, s: String, x: int, y: int, c: Color, sx := 1, sy := 1) -> void:
	for n in s.length():
		var g: int = FONT.get(s[n], 0)
		for r in 7:
			for b in 5:
				if (g >> ((6 - r) * 8 + 4 - b)) & 1:
					img.fill_rect(Rect2i(x + (n * 6 + b) * sx, y + r * sy, sx, sy), c)

# ---------- pieces ----------

func on_door() -> void:
	_to = f.door
	_off = f.door.position

func on_body() -> void:
	_to = p.root
	_off = Vector3.ZERO

func on_node(n: Node3D) -> void:   # n: child of the root, already placed
	_to = n
	_off = n.position

func _batch(m: Material) -> Merge:
	var d: Dictionary = _b.get_or_add(_to, {})
	return d.get_or_add(m, Merge.new())

# a, b, c, d clockwise seen from outside.
func quad(m: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, flip := false) -> void:
	if flip:
		tri(m, a, c, b)
		tri(m, a, d, c)
	else:
		tri(m, a, b, c)
		tri(m, a, c, d)

func tri(m: Material, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-9:
		return
	n = n.normalized()
	var g := _batch(m)
	for v: Vector3 in [a, b, c]:
		g._i.append(g._v.size())
		g._v.append(v - _off)
		g._n.append(n)

func box(m: Material, a: Vector3, c: Vector3, turn := Basis()) -> void:
	var bm := BoxMesh.new()
	bm.size = (c - a).abs()
	_batch(m).add(bm, Transform3D(turn, (a + c) * 0.5 - _off))

# The same box on both sides.
func pair(m: Material, a: Vector3, c: Vector3) -> void:
	box(m, a, c)
	box(m, a * Vector3(-1, 1, 1), c * Vector3(-1, 1, 1))

# Faceted turned shape along the local +y of `xf`: profile [[radius, height], ...] from the bottom up, closed ends.
func turned(m: Material, xf: Transform3D, profile: Array, n := 8) -> void:
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		for i in profile.size() - 1:
			var lo: Array = profile[i]
			var hi: Array = profile[i + 1]
			var u0 := Vector3.UP * float(lo[1])
			var u1 := Vector3.UP * float(hi[1])
			quad(m, xf * (d1 * lo[0] + u0), xf * (d1 * hi[0] + u1), xf * (d0 * hi[0] + u1), xf * (d0 * lo[0] + u0))
		var bot := Vector3.UP * float(profile[0][1])
		var top := Vector3.UP * float(profile[-1][1])
		tri(m, xf * bot, xf * (d1 * profile[0][0] + bot), xf * (d0 * profile[0][0] + bot))
		tri(m, xf * top, xf * (d0 * profile[-1][0] + top), xf * (d1 * profile[-1][0] + top))

func ball(m: Material, at: Vector3, r: Vector3, n := 8, rings := 4) -> void:
	var prof := []
	for i in rings + 1:
		var a := PI * i / rings
		prof.append([maxf(sin(a), 0.001), -cos(a)])
	turned(m, Transform3D(Basis.from_scale(r), at), prof, n)

# A round bar from a to b.
func rod(m: Material, a: Vector3, b: Vector3, r: float, n := 5) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.UP).normalized()
	turned(m, Transform3D(Basis(x, y, x.cross(y)), a), [[r, 0.0], [r, a.distance_to(b)]], n)

# Picture on a flat face: yaw 0 = faces +z, PI/2 = faces +x; tilt leans the top back.
func sticker(m: Material, at: Vector3, size: Vector2, yaw := 0.0, tilt := 0.0, spin := 0.0) -> void:
	var own: ShaderMaterial = m
	var key := "decal%s%s" % [m.get_instance_id(), size]
	if not _mats.has(key):
		own = m.duplicate()
		own.set_shader_parameter("decal", size)
		_mats[key] = own
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _mats[key]
	mi.transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -tilt) * Basis(Vector3.BACK, spin), at - _off)
	_to.add_child(mi)

# Uneven patch (rust, mud, flowers) on a face with the outward basis z.
func blot(m: Material, at: Vector3, yaw: float, r: Vector2, sd: int, n := 9) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var prev := Vector3.ZERO
	var first := Vector3.ZERO
	for k in n + 1:
		var a := TAU * k / n
		var q := 0.55 + 0.45 * absf(sin(float(k * 7 + sd * 13)))
		var v := at + bs * Vector3(cos(a) * r.x * q, sin(a) * r.y * q, 0)
		if k == 0:
			first = v
		else:
			tri(m, at, first if k == n else v, prev)
		prev = v

# ---------- body ----------

# keys: [[z, [Vector2(x, y), ...]], ...] with z rising, every ring from the middle of the floor to the middle of the roof;
# arches: [[z, y of the axle, r], ...]; mat_at(z, j, side) -> Material for the strip between points j and j + 1
# (z = -INF / INF: rear / front end). door: [z0, z1, j0, j1] on the -x side; deep: x the inside reaches to.
# cuts: [[z, side (0 = both), last strip], ...]: dark door lines.
func loft(keys: Array, arches: Array, mat_at: Callable, door := [], deep := 0.5, inside := [], cuts := []) -> void:
	var zs: Array[float] = []
	for k: Array in keys:
		zs.append(float(k[0]))
	if not door.is_empty():
		zs.append(door[0])
		zs.append(door[1])
	for a: Array in arches:
		for c: float in [-1.0, -0.8, -0.35, 0.35, 0.8, 1.0]:
			zs.append(a[0] + c * a[2])
	for c: Array in cuts:
		zs.append(c[0] - 0.007)
		zs.append(c[0] + 0.007)
	var gap := paint(Color(0.05, 0.05, 0.06))
	zs.sort()
	var st := []
	for i in zs.size():
		if i > 0 and zs[i] - zs[i - 1] < 0.004:
			continue
		var r := _ring(keys, zs[i])
		for a: Array in arches:
			var d := absf(zs[i] - float(a[0])) / float(a[2])
			if d < 1.0:
				var top := float(a[1]) + float(a[2]) * sqrt(1.0 - d * d)
				for j in r.size() - 1:
					r[j].y = maxf(r[j].y, top)
		st.append([zs[i], r])
	var at := func(i: int, j: int, s: float) -> Vector3:
		var v: Vector2 = st[i][1][j]
		return Vector3(v.x * s, v.y, st[i][0])
	var n: int = (st[0][1] as Array).size() - 1
	if not door.is_empty():
		f.door = Node3D.new()
		f.door.name = "door_rear"
		p.root.add_child(f.door)
		f.door.position = Vector3(-(_ring(keys, door[1])[door[2]] as Vector2).x, pivot_y, door[1])
	for i in st.size() - 1:
		var zm: float = (st[i][0] + st[i + 1][0]) * 0.5
		for j in n:
			for s: float in [1.0, -1.0]:
				var m: Material = mat_at.call(zm, j, s)
				for q: Array in cuts:
					if absf(zm - q[0]) < 0.006 and j > 0 and j <= q[2] and (q[1] == 0 or q[1] == s):
						m = gap
				var c := [at.call(i + 1, j, s), at.call(i + 1, j + 1, s), at.call(i, j + 1, s), at.call(i, j, s)]
				if s < 0.0 and not door.is_empty() and zm > door[0] and zm < door[1] and j >= door[2] and j < door[3]:
					_door_cell(m, mat_at.call(door[0] + 0.01, j, s), c, j, st, i, door, deep, inside)
				else:
					quad(m, c[0], c[1], c[2], c[3], s < 0.0)
	for j in n:   # ends
		var e := st.size() - 1
		quad(mat_at.call(-INF, j, 0.0), at.call(0, j, 1.0), at.call(0, j + 1, 1.0), at.call(0, j + 1, -1.0), at.call(0, j, -1.0))
		quad(mat_at.call(INF, j, 0.0), at.call(e, j, -1.0), at.call(e, j + 1, -1.0), at.call(e, j + 1, 1.0), at.call(e, j, 1.0))

# One cell of the door leaf (outside, inside, edges) and of the hollow behind it: straight through to x = deep.
# inside: materials [floor, sides, ceiling, far wall, far window, leaf inside]
func _door_cell(m: Material, edge: Material, c: Array, j: int, st: Array, i: int, door: Array, deep: float, inside: Array) -> void:
	var is_z0: bool = absf(st[i][0] - door[0]) < 0.004
	var is_z1: bool = absf(st[i + 1][0] - door[1]) < 0.004
	var g := Vector3(0, 0, 0.007)   # a dark line between leaf and body
	var o := [c[0] - (g if is_z1 else Vector3.ZERO), c[1] - (g if is_z1 else Vector3.ZERO),
		c[2] + (g if is_z0 else Vector3.ZERO), c[3] + (g if is_z0 else Vector3.ZERO)]
	var t := Vector3(0.05, 0, 0)
	on_door()
	quad(m, o[0], o[1], o[2], o[3], true)
	quad(inside[4] if j == door[3] - 1 else inside[5], o[0] + t, o[1] + t, o[2] + t, o[3] + t)
	if is_z1:
		quad(edge, o[0], o[1], o[1] + t, o[0] + t)
	if is_z0:
		quad(edge, o[2], o[3], o[3] + t, o[2] + t)
	if j == door[2]:
		quad(edge, o[3], o[0], o[0] + t, o[3] + t)
	if j == door[3] - 1:
		quad(edge, o[1], o[2], o[2] + t, o[1] + t)
	on_body()
	var q := []
	for v: Vector3 in c:
		q.append(Vector3(deep, v.y, v.z))
	quad(inside[4] if j == door[3] - 1 else inside[3], q[0], q[1], q[2], q[3], true)
	var walls := []   # [from, to (in the opening), their far ends, material]
	if is_z1:
		walls.append([c[0], c[1], q[0], q[1], inside[1]])
	if is_z0:
		walls.append([c[2], c[3], q[2], q[3], inside[1]])
	if j == door[2]:
		walls.append([c[3], c[0], q[3], q[0], inside[0]])
	if j == door[3] - 1:
		walls.append([c[1], c[2], q[1], q[2], inside[2]])
	for w: Array in walls:   # the first centimetres black, so that nothing bright shows through the closed door's gap
		quad(paint(Color(0.05, 0.05, 0.06)), w[0], w[1], w[1] + t * 1.4, w[0] + t * 1.4, true)
		quad(w[4], w[0] + t * 1.4, w[1] + t * 1.4, w[3], w[2], true)

func _ring(keys: Array, z: float) -> Array:
	var k := 0
	while k < keys.size() - 2 and z > keys[k + 1][0]:
		k += 1
	var u := clampf(inverse_lerp(keys[k][0], keys[k + 1][0], z), 0.0, 1.0)
	var r := []
	for j in (keys[k][1] as Array).size():
		r.append((keys[k][1][j] as Vector2).lerp(keys[k + 1][1][j], u))
	return r

# Lining for the arch: a strip that stands `w` proud of the body side x and ends at y_min.
func arch(m: Material, z: float, y: float, r: float, x: float, wide := 0.06, w := 0.02, y_min := 0.0) -> void:
	var e := sqrt(1.0 - pow(clampf((y_min - y) / r, 0.0, 0.5), 2.0))
	var cs := [e, 0.8, 0.35, -0.35, -0.8, -e]   # the same corners as the opening in the loft
	for s: float in [1.0, -1.0]:
		var last := []
		for k in cs.size():
			var d := Vector3(0, sqrt(1.0 - cs[k] * cs[k]), cs[k])
			var c := Vector3(s * (x + w), y, z)
			var now := [c + d * r, c + d * (r + wide), Vector3(s * (x - 0.06), y, z) + d * (r + wide), Vector3(s * (x - 0.2), y, z) + d * r]
			if k > 0:
				quad(m, last[0], last[1], now[1], now[0], s < 0.0)
				quad(m, last[1], last[2], now[2], now[1], s < 0.0)
				quad(m, last[3], last[0], now[0], now[3], s < 0.0)
			last = now

# Between the wheels of each axle: nothing to see through the arches.
func axles(m: Material, zs: Array, x: float, y0: float, y1: float, r: float) -> void:
	for z: float in zs:
		box(m, Vector3(-x, y0, z - r), Vector3(x, y1, z + r))

# Four wheels: rim(k, out) may add parts to wheel k (out = +-1, its outer side), centred on the axle.
func wheels(x: float, zs: Array, r: float, w: float, tyre: Material, rim: Callable) -> void:
	f.wheel_r = r
	for s: float in [-1.0, 1.0]:
		for z: float in zs:
			var n := Node3D.new()
			n.name = "wheel_%d" % f.wheels.size()
			n.position = Vector3(s * x, r, z)
			p.root.add_child(n)
			f.wheels.append(n)
			_to = n
			var side := Transform3D(Basis(Vector3.BACK, -s * PI * 0.5), Vector3.ZERO)   # local +y points out
			turned(tyre, side, [[r * 0.93, -w * 0.5], [r, -w * 0.3], [r, w * 0.3], [r * 0.93, w * 0.5]], 10)
			rim.call(f.wheels.size() - 1, side, w * 0.5)
	on_body()

# ---------- lights ----------

func lamp(i: int, a: Vector3, c: Vector3, turn := Basis()) -> void:
	box(f.lamps[i], a, c, turn)

# Light that the blue lamps and the headlights throw.
func glow(left: Vector3, right: Vector3, head: Vector3) -> void:
	for at: Vector3 in [left, right]:
		var o := OmniLight3D.new()
		o.position = at
		o.light_color = Color(0.15, 0.35, 1.0)
		o.light_energy = 3.0
		o.omni_range = 7.0
		p.root.add_child(o)
		f.lights.append(o)
	f.head = SpotLight3D.new()
	f.head.position = head
	f.head.rotation = Vector3(-0.12, PI, 0)
	f.head.spot_range = 9.0
	f.head.spot_angle = 35.0
	f.head.light_color = Color(1.0, 0.93, 0.75)
	f.head.light_energy = 2.0
	p.root.add_child(f.head)

func done() -> void:
	for node: Node3D in _b:
		for m: Material in _b[node]:
			var mi := MeshInstance3D.new()
			mi.mesh = (_b[node][m] as Merge).commit()
			mi.material_override = m
			node.add_child(mi)
	p.root.add_child(f)
