# The glass of the pour views with the drink in it: origin = middle of the foot, y up. The drink has a surface that sloshes and
# ripples, ice that floats up with it, bubbles on the wall, and can run over. `fill` 0..1 = foot to rim, as in pour.gd.
extends Node3D

const SIDES := 14
const RINGS := 4

var r0 := 0.03            # radius at the foot / at the rim, height (as the long drink of props/jobs.gd)
var r1 := 0.037
var h := 0.16
var foot := 0.007         # thickness of the bottom
var col: Color
var fill := 0.0
var stir := 0.0           # 0..1.4 how much the stream churns it up
var hit := Vector2.ZERO   # where it lands (local x, z)
var tilt := Vector2.ZERO  # of the surface: slope along x and z
var spin := 1.0
var marks := 1.0          # 1 = the target shows
var spill := 0.0          # 0..1 how far it has run down outside
var ice: Array[MeshInstance3D] = []
var straw: Node3D
var see := 0.8           # how much of the ice below the surface the drink hides
var bubbles := 14
var rough := 1.0          # height of the ripples
var _tilt_v := Vector2.ZERO
var _was := Vector3.INF
var _vel := Vector3.ZERO
var _t := 0.0
var _bodies: Array[MeshInstance3D] = []
var _sheet: MeshInstance3D
var _bub: MultiMesh
var _seed := randf() * 9.0
var _kit: Script

func setup(kit: Script, c: Color, cubes := 2) -> void:
	_kit = kit
	col = c
	var dark := col.get_luminance() < 0.45
	# behind the drink: milky for dark ones, smoky for bright ones, so both stand out as the old box did
	var pale := Color(0.62, 0.72, 0.78) if dark else Color(0.16, 0.25, 0.32)
	_add(_wall(0.0, h, 0.0, func(w: float, _y: float) -> Color: return pale.darkened(0.12 + 0.12 * cos(w * 2.0))), kit.paint(false, "cull_front"))
	_add(_disc(foot * 0.4, r0 * 0.98, pale.darkened(0.3)), kit.paint(false, "cull_disabled"))
	for i in 2:   # the drink: far wall and surface solid, near wall lets the ice through
		_bodies.append(_add(null, kit.paint(i == 1, "cull_front" if i == 0 else "cull_back", 1)))
	_bodies.append(_add(null, kit.paint(false, "cull_disabled")))
	for i in cubes:
		var s: float = r0 * randf_range(0.5, 0.62)
		var mi := _add(_kit.box(Vector3.ONE * s), kit.solid("plaster", Color(0.72, 0.84, 0.92) if dark else Color(0.8, 0.95, 1.0), 0.45))
		mi.set_meta("s", s)
		mi.set_meta("w", TAU * i / cubes + 0.7)
		ice.append(mi)
	_bub = MultiMesh.new()
	_bub.transform_format = MultiMesh.TRANSFORM_3D
	_bub.mesh = _kit.box(Vector3.ONE)
	_bub.instance_count = 40
	var bi := MultiMeshInstance3D.new()
	bi.multimesh = _bub
	bi.custom_aabb = AABB(Vector3(-r1, 0, -r1), Vector3(r1 * 2, h, r1 * 2))
	bi.material_override = kit.solid("plaster", col.lightened(0.45) if dark else Color.WHITE, 0.9)
	add_child(bi)
	# the glass in front: two shiny streaks, foot and rim
	_add(_streaks(), kit.paint(true, "cull_disabled", 3))
	_add(_wall(0.0, foot, 0.001, func(_w: float, _y: float) -> Color: return Color(0.72, 0.82, 0.88)), kit.paint(false, "cull_back"))
	_add(_wall(h - h * 0.012, h, 0.0012, func(_w: float, _y: float) -> Color: return Color(0.86, 0.93, 0.97)), kit.paint(false, "cull_disabled"))
	_sheet = _add(null, kit.paint(false, "cull_disabled"))

func _add(m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

# ---------- measures ----------

func level(f: float) -> float:
	return lerpf(foot, h * 0.985, f)

func radius(y: float) -> float:
	return lerpf(r0, r1, clampf(y / h, 0.0, 1.0))

# Point on the outside of the glass at that fill; w = 0 right, PI / 2 near side, PI left.
func wall(f: float, w: float) -> Vector3:
	var y := level(f)
	var r := radius(y) + 0.0006
	return Vector3(cos(w) * r, y, sin(w) * r)

# Height of the surface at x, z over its mean.
func wave(x: float, z: float) -> float:
	var d := Vector2(x, z).distance_to(hit)
	var room := clampf(fill * 6.0, 0.0, 1.0)
	return (tilt.x * x + tilt.y * z + (0.0011 * rough * stir * sin(d * 420.0 - _t * 38.0) - 0.004 * rough * stir * exp(-d * d * 9000.0))
		* (1.0 - 0.6 * d / r1)) * room

# ---------- every frame ----------

func tick(dt: float) -> void:
	_t += dt
	# sloshing: the surface leans against every movement of the glass and swings back
	if _was.is_finite() and dt > 0.0:
		var v := (global_position - _was) / dt
		var a := (v - _vel).limit_length(0.6)
		_vel = v
		_tilt_v += Vector2(-a.x, -a.z) * 1.6
	_was = global_position
	var up := global_basis.inverse() * Vector3.UP
	var want := Vector2(-up.x, -up.z) / maxf(up.y, 0.3)
	_tilt_v += ((want - tilt) * 160.0 - _tilt_v * 5.0) * dt
	_tilt_v += Vector2(sin(_t * 17.0 + _seed), cos(_t * 13.0)) * stir * 3.0 * dt
	tilt = (tilt + _tilt_v * dt).limit_length(0.55)
	_drink()
	_float(dt)
	_fizz()
	_overflow()

func _drink() -> void:
	var y := level(fill)
	for b in _bodies:
		b.visible = fill > 0.004
	if fill <= 0.004:
		return
	var v := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	var top := minf(y, h * 0.985)
	for i in SIDES:
		var w := TAU * i / SIDES
		var c := col.lightened(0.10) if i in [3, 4] else (col.darkened(0.22) if i in [0, 7, 6, 1] else col)
		for k in 2:
			var py := foot if k == 0 else top
			var r := radius(py) - 0.0008
			if k == 1:
				py = clampf(top + wave(cos(w) * r, sin(w) * r), foot, h * 0.99)
			v.append(Vector3(cos(w) * r, py, sin(w) * r))
			var cc := c.darkened(0.18) if k == 0 else c
			cs.append(Color(cc, see))
		var j := (i + 1) % SIDES
		idx.append_array([i * 2, j * 2 + 1, i * 2 + 1, i * 2, j * 2, j * 2 + 1])
	var side: ArrayMesh = _kit.mesh(v, cs, idx)
	_bodies[0].mesh = side
	_bodies[1].mesh = side
	# the surface, brighter than the wall below it
	var c0 := col.lightened(0.22) if col.get_luminance() < 0.45 else col.lightened(0.4)
	var c1 := c0.lightened(0.18)
	v = PackedVector3Array([Vector3(0, top + wave(0, 0), 0)])
	cs = PackedColorArray([c0])
	idx = PackedInt32Array()
	for q in RINGS:
		var r := (radius(top) - 0.001) * (q + 1.0) / RINGS
		for i in SIDES:
			var w := TAU * i / SIDES
			var p := Vector3(cos(w) * r, 0, sin(w) * r)
			var wv := wave(p.x, p.z)
			p.y = clampf(top + wv, foot, h * 0.99)
			v.append(p)
			cs.append(c1 if q == RINGS - 1 or wv > 0.0006 else c0)
			var j := (i + 1) % SIDES
			if q == 0:
				idx.append_array([0, 1 + i, 1 + j])
			else:
				var o := 1 + (q - 1) * SIDES
				idx.append_array([o + i, o + SIDES + i, o + SIDES + j, o + i, o + SIDES + j, o + j])
	_bodies[2].mesh = _kit.mesh(v, cs, idx)

# Ice lies on the bottom, then swims: a third looks out, it bobs and turns.
func _float(dt: float) -> void:
	for i in ice.size():
		var mi := ice[i]
		var s: float = mi.get_meta("s")
		var w: float = float(mi.get_meta("w")) + _t * 0.25 * spin
		var layer := i / 3
		var swim := level(fill) - s * 0.18 - layer * s * 0.95
		var rest := foot + s * 0.5 + layer * s * 0.8
		var y := maxf(rest, swim)
		var r := maxf(radius(y) - s * 0.78, 0.0) if ice.size() > 1 else 0.0
		var p := Vector3(cos(w) * r, y, sin(w) * r)
		if swim > rest:
			p.y = minf(p.y + wave(p.x, p.z) * 1.4 + 0.0009 * sin(_t * 5.0 + i * 2.0), h + s * 0.2)
		var loose := clampf((swim - rest) / s, 0.0, 1.0)
		mi.position = mi.position.lerp(p, 1.0 - exp(-14.0 * dt)) if _t > 0.05 else p
		mi.rotation = Vector3(0.5 * sin(_t * 2.1 + i) * loose + tilt.y, w * 1.7 + i, 0.5 * cos(_t * 1.7 + i * 2.0) * loose - tilt.x)

# Bubbles climb the inside of the near wall.
func _fizz() -> void:
	var y := level(fill)
	for i in _bub.instance_count:
		var k := fposmod(_t * (0.35 + 0.25 * fposmod(i * 0.37, 1.0)) + i * 0.618, 1.0)
		var p := Vector3.ZERO
		var s := 0.0
		if i < bubbles and y - foot > 0.012:
			var w := PI * (0.12 + 0.76 * fposmod(i * 0.41, 1.0))
			p.y = lerpf(foot + 0.003, y - 0.002, k)
			var r := radius(p.y) + 0.0003
			p = Vector3(cos(w) * r, p.y, sin(w) * r)
			s = 0.0016 + 0.0012 * fposmod(i * 0.73, 1.0)
		_bub.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * s), p))

# Too full: it swells over the rim and runs down outside in tongues of different length.
func _overflow() -> void:
	_sheet.visible = spill > 0.0
	if spill <= 0.0:
		return
	var v := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	var n := SIDES * 2
	for i in n:
		var w := TAU * i / n
		var len := clampf(spill * 2.2 - 0.45 - 0.5 * sin(i * 2.3 + _seed) - 0.35 * sin(i * 1.1 + _seed * 2.0), 0.04, 1.0)
		if i % 2 == 1:
			len *= 0.72
		var ring := [[0.0, 0.006 * minf(spill * 5.0, 1.0)], [radius(h) * 0.99, 0.004 * minf(spill * 5.0, 1.0)], [radius(h) + 0.0035, -0.004],
			[radius(h * (1.0 - len)) + 0.0025, -h * len]]
		for k in 4:
			var r: float = ring[k][0]
			v.append(Vector3(cos(w) * r, h + float(ring[k][1]) + (0.001 * sin(_t * 23.0 + i) if k < 3 else 0.0), sin(w) * r))
			var c := col.lightened(0.28) if k < 2 else (col.lightened(0.08) if i % 4 != 0 else col.lightened(0.3))
			cs.append(c.darkened(0.1) if k == 3 else c)
		var j := (i + 1) % n
		for k in 3:
			idx.append_array([i * 4 + k, i * 4 + k + 1, j * 4 + k + 1, i * 4 + k, j * 4 + k + 1, j * 4 + k])
	_sheet.mesh = _kit.mesh(v, cs, idx)

# ---------- shapes ----------

func _streaks() -> ArrayMesh:
	var v := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for q: Array in [[2.25, 0.17, 0.10, 0.93, 0.42], [1.93, 0.07, 0.35, 0.86, 0.3], [0.75, 0.08, 0.12, 0.60, 0.22]]:   # angle, width, from, to, alpha
		var n := v.size()
		for k in 4:
			var w: float = q[0] + (q[1] if k % 2 == 1 else 0.0)
			var y: float = h * (q[2] if k < 2 else q[3])
			v.append(Vector3(cos(w), 0, sin(w)) * (radius(y) + 0.0006) + Vector3(0, y, 0))
			cs.append(Color(0.9, 0.97, 1.0, q[4]))
		idx.append_array([n, n + 1, n + 3, n, n + 3, n + 2])
	return _kit.mesh(v, cs, idx)

func _wall(y0: float, y1: float, out: float, paint_at: Callable) -> ArrayMesh:
	var v := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for i in SIDES:
		var w := TAU * i / SIDES
		for y: float in [y0, y1]:
			var r := radius(y) + out
			v.append(Vector3(cos(w) * r, y, sin(w) * r))
			cs.append(paint_at.call(w, y))
		var j := (i + 1) % SIDES
		idx.append_array([i * 2, j * 2 + 1, i * 2 + 1, i * 2, j * 2, j * 2 + 1])
	return _kit.mesh(v, cs, idx)

func _disc(y: float, r: float, c: Color) -> ArrayMesh:
	var v := PackedVector3Array([Vector3(0, y, 0)])
	var cs := PackedColorArray([c])
	var idx := PackedInt32Array()
	for i in SIDES:
		var w := TAU * i / SIDES
		v.append(Vector3(cos(w) * r, y, sin(w) * r))
		cs.append(c)
		idx.append_array([0, 1 + i, 1 + (i + 1) % SIDES])
	return _kit.mesh(v, cs, idx)
