# Workshop of the pour view: a little stage of its own (own world, see-through background) drawn over the running game, so
# neither the drunk effect nor a guest in the way touches the picture (the player's arms are put away meanwhile);
# the glass with its drink (cup.gd), streams, drops, puddles. Metres, y up, the camera looks along -z from the origin.
extends "res://scripts/minigames/pour/view.gd"

const Cup = preload("res://scripts/minigames/pour/cup.gd")
const Player = preload("res://scripts/player.gd")
const Prop = preload("res://scripts/props/prop.gd")
const Sfx = preload("res://scripts/sfx.gd")
const DRINK_SHADER = preload("res://scripts/minigames/pour/drink.gdshader")
const FOV := 45.0
const GRAVITY := 3.0      # drops fall slower than real ones, else nobody sees them
const DROPS := 90

static var _shaders := {}
static var _mats := {}

var col: Color            # the drink
var player: Node          # null in the test menu
var cam: Camera3D
var stage: Node3D
var cup: Cup
var warming := false      # warm_up.gd: only drawn once so that it is ready, the player's arms stay
var t := 0.0              # s since the start
var over := -1.0          # s since the end, < 0 = still pouring
var kind := ""            # how it ended
var flow := 0.0           # fill per second, 0 .. ~0.95
var on := 0.0             # 0..1 the stream is there (eased)
var gush := 0.0           # s a spilled drink runs on
var shade := 0.45         # how dark the game behind gets
var _last := 0.0
var _drops: MultiMesh
var _drop: Array = []     # [pos, vel, life, size, colour, floor y]
var _next_drop := 0
var _level_y := 0.0
var _marks: Control
var _dark: ColorRect
var _hid := false         # the player's own arms are put away
var _band := 0.7
var _half := 0.035
var _rim := 0.0

# ---------- interface ----------

func setup(c: Color, band: float) -> void:
	col = c
	_band = band
	player = Net.who()
	_dark = ColorRect.new()
	_dark.set_anchors_preset(PRESET_FULL_RECT)
	_dark.mouse_filter = MOUSE_FILTER_IGNORE
	_dark.color = Color(0, 0, 0, shade)
	add_child(_dark)
	var frame := SubViewportContainer.new()
	frame.stretch = true
	frame.set_anchors_preset(PRESET_FULL_RECT)
	frame.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(frame)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(320, 240)
	frame.add_child(vp)
	stage = Node3D.new()
	vp.add_child(stage)
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 0.03
	cam.rotation.x = deg_to_rad(-8.0)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.62, 0.85)
	env.ambient_light_energy = 0.5
	cam.environment = env
	stage.add_child(cam)
	var sun := DirectionalLight3D.new()   # the lamp over the bar
	sun.rotation_degrees = Vector3(-48, 32, 0)
	sun.light_color = Color(1.0, 0.9, 0.74)
	sun.light_energy = 0.72
	stage.add_child(sun)
	_drops = MultiMesh.new()
	_drops.transform_format = MultiMesh.TRANSFORM_3D
	_drops.use_colors = true
	_drops.mesh = BoxMesh.new()
	_drops.instance_count = DROPS
	for i in DROPS:
		_drops.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
		_drop.append([Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, Color.WHITE, -9.0])
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _drops
	mm.material_override = paint()
	mm.custom_aabb = AABB(Vector3.ONE * -3.0, Vector3.ONE * 6.0)
	stage.add_child(mm)
	_marks = Control.new()
	_marks.set_anchors_preset(PRESET_FULL_RECT)
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	if player != null and player._arms_shown and not warming:
		_hid = true
		player.show_arms(false)
	build()

func update(fill: float, pouring: bool, band: float, half: float, rim: float, dt: float) -> void:
	_band = band
	_half = half
	_rim = rim
	t += dt
	if over >= 0.0:
		over += dt
	flow = lerpf(flow, (fill - _last) / maxf(dt, 0.001), 1.0 - exp(-20.0 * dt)) if pouring else flow
	_last = fill
	on = move_toward(on, 1.0 if pouring or (kind == "spill" and over < gush) else 0.0, dt / 0.08)
	if cup != null:
		cup.fill = fill
		cup.stir = move_toward(cup.stir, on * (0.45 + flow), dt * 6.0)
	_dark.color.a = shade * (1.0 - bye())
	tick(dt)
	if cup != null:
		cup.tick(dt)
	_fall(dt)
	_marks.queue_redraw()

# 0..1 during the last moments: everything clears the view.
func bye() -> float:
	return smoothstep(0.66, 0.9, over)

func finish(k: String) -> void:
	kind = k
	over = 0.0
	ended()

func leave(_won: bool) -> void:
	_arms_back()

func _exit_tree() -> void:
	_arms_back()

func _arms_back() -> void:
	if _hid and is_instance_valid(player):
		player.show_arms(true)
	_hid = false

# ---------- for the views to fill in ----------

func build() -> void:
	pass

func tick(_dt: float) -> void:
	pass

func ended() -> void:
	pass

# ---------- materials and shapes ----------

# Unshaded vertex colours. cull: "cull_back" / "cull_front" / "cull_disabled"; clear = see-through; order = draw order of those.
static func paint(clear := false, cull := "cull_back", order := 0) -> ShaderMaterial:
	var key := "%s%s%d" % [clear, cull, order]
	if not _mats.has(key):
		var sk := "%s%s" % [clear, cull]
		if not _shaders.has(sk):
			var s := Shader.new()
			s.code = DRINK_SHADER.code.replace("CULL;", cull + ";").replace("//ALPHA", "ALPHA = c.a;" if clear else "")
			_shaders[sk] = s
		var m := ShaderMaterial.new()
		m.shader = _shaders[sk]
		m.render_priority = order
		_mats[key] = m
	return _mats[key]

# Lit, textured, like a thing the player holds (Prop kinds "metal", "pine", "plaster" ...); glow = share without light.
static func solid(tex: String, tint: Color, glow := 0.0) -> ShaderMaterial:
	var key := "%s%s%.2f" % [tex, tint, glow]
	if not _mats.has(key):
		var src := Prop.mat(tex) as ShaderMaterial
		var m := ShaderMaterial.new()
		m.shader = Player.HELD_SHADER
		m.set_shader_parameter("tex", src.get_shader_parameter("tex"))
		m.set_shader_parameter("density", src.get_shader_parameter("density"))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("glow", glow)
		_mats[key] = m
	return _mats[key]

func part(m: Mesh, mat: Material, at := Vector3.ZERO, rot := Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else stage).add_child(mi)
	return mi

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func cone(r0: float, r1: float, h: float, sides := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

# Tube through `pts` with the radii `rs`, six-sided, painted `c` with a bright streak; into `mi`.
static func tube(mi: MeshInstance3D, pts: PackedVector3Array, rs: PackedFloat32Array, c: Color, sides := 6) -> void:
	var v := PackedVector3Array()
	var cs := PackedColorArray()
	var idx := PackedInt32Array()
	for i in pts.size():
		var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var a := dir.cross(Vector3.BACK)
		a = a.normalized() if a.length() > 0.05 else Vector3.RIGHT
		var b := a.cross(dir)
		for k in sides:
			var w := TAU * k / sides
			v.append(pts[i] + (a * cos(w) + b * sin(w)) * rs[i])
			cs.append(c.lightened(0.35) if k == 1 else (c.darkened(0.25) if k in [3, 4] else c))
		if i > 0:
			for k in sides:
				var k2 := (k + 1) % sides
				var p := (i - 1) * sides
				var q := i * sides
				idx.append_array([p + k, q + k, p + k2, p + k2, q + k, q + k2])
	mi.mesh = mesh(v, cs, idx)

static func mesh(v: PackedVector3Array, cs: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	if idx.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_INDEX] = idx
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ---------- streams and drops ----------

# Overflow all round the rim for the given strength 0..1, one frame's worth.
func run_over(power: float) -> void:
	for i in 2:
		var w := randf_range(-0.3, PI + 0.3)
		drop(cup.global_transform * Vector3(cos(w) * cup.r1 * 1.1, cup.h * randf(), sin(w) * cup.r1 * 1.1), Vector3(cos(w) * 0.25, 0.15, 0.12) * power, 0.0035, 0.7)
	if on > 0.5:
		splash(cup.global_transform * Vector3(0, cup.h * 1.03, 0), 2, 0.75 * power, 0.003)

# The bar top from the near edge on, at height y, with a soft dark spot under what stands at (x, z).
func counter(y: float, spot: Vector2, r: float) -> Node3D:
	var n := Node3D.new()
	stage.add_child(n)
	for i in 4:
		for j in 6:   # short pieces: long ones warp
			part(box(Vector3(0.201, 0.03, 0.118)), Prop.mat("pine", Color(0.78, 0.74, 0.7) if i % 2 == 0 else Color(0.66, 0.62, 0.58)),
				Vector3(-0.5 + 0.2 * j, y - 0.015, -0.24 - 0.12 * i), Vector3.ZERO, n)
	var v := PackedVector3Array([Vector3.ZERO])
	var cs := PackedColorArray([Color(0, 0, 0, 0.6)])
	var idx := PackedInt32Array()
	for i in 12:
		var w := TAU * i / 12.0
		v.append(Vector3(cos(w) * r, 0, sin(w) * r))
		cs.append(Color(0, 0, 0, 0))
		idx.append_array([0, 1 + i, 1 + (i + 1) % 12])
	part(mesh(v, cs, idx), paint(true, "cull_disabled", -2), Vector3(spot.x, y + 0.0005, spot.y), Vector3.ZERO, n)
	return n

func jet() -> MeshInstance3D:
	return part(null, paint(false, "cull_disabled"))

func new_cup(at: Vector3, cubes := 2, size := Vector3(0.03, 0.037, 0.16)) -> void:   # size: radius of foot and rim, height
	cup = Cup.new()
	cup.r0 = size.x
	cup.r1 = size.y
	cup.h = size.z
	stage.add_child(cup)
	cup.position = at
	cup.setup(get_script().get_base_script() if get_script().get_base_script() != null else get_script(), col, cubes)

# A falling stream from `from`, starting with `v0`, down to the height `y`: it narrows, wobbles and twists. Returns where it lands.
func stream(mi: MeshInstance3D, from: Vector3, v0: Vector3, y: float, r: float, c := Color(0, 0, 0, 0)) -> Vector3:
	mi.visible = on > 0.02
	var g := 6.0
	var down := maxf(from.y - y, 0.001)
	var end := (v0.y + sqrt(maxf(v0.y * v0.y + 2.0 * g * down, 0.0))) / g
	var pts := PackedVector3Array()
	var rs := PackedFloat32Array()
	var a := 0.0 if over < 0.0 else 1.0 - on      # it tears off at the top, and grows from there
	var b := on if over < 0.0 else 1.0
	for i in 8:
		var k := lerpf(a, b, i / 7.0)
		var s := end * k
		var wob := 0.0009 * k * (0.4 + flow)
		pts.append(from + v0 * s + Vector3(sin(t * 31.0 + k * 9.0) * wob, -0.5 * g * s * s, cos(t * 27.0 + k * 7.0) * wob))
		rs.append(r * (1.0 - 0.35 * k) * (1.0 + 0.16 * sin(t * 40.0 - k * 14.0)))
	if mi.visible:
		tube(mi, pts, rs, c if c.a > 0.0 else stream_col())
	return from + v0 * end + Vector3(0, -0.5 * g * end * end, 0)

func stream_col() -> Color:
	return col.lightened(0.12)

func drop(at: Vector3, vel: Vector3, size := 0.0025, life := 0.8, c := Color(0, 0, 0, 0), floor_y := -9.0) -> void:
	_drop[_next_drop] = [at, vel, life, size, c if c.a > 0.0 else stream_col(), floor_y]
	_drops.set_instance_color(_next_drop, _drop[_next_drop][4])
	_next_drop = (_next_drop + 1) % DROPS

# A splash of n drops upwards and out.
func splash(at: Vector3, n: int, power: float, size := 0.0025, floor_y := -9.0) -> void:
	for i in n:
		var w := randf() * TAU
		drop(at, Vector3(cos(w) * randf_range(0.2, 0.7), randf_range(0.6, 1.2), sin(w) * randf_range(0.2, 0.7)) * power,
			size * randf_range(0.6, 1.3), randf_range(0.4, 0.8), Color(0, 0, 0, 0), floor_y)

func _fall(dt: float) -> void:
	for i in DROPS:
		var d: Array = _drop[i]
		if d[2] <= 0.0:
			continue
		d[2] -= dt
		var v: Vector3 = d[1]
		var p: Vector3 = d[0]
		if p.y > float(d[5]):
			v.y -= GRAVITY * dt
			p += v * dt
			if p.y <= float(d[5]):   # lands and lies there, flat
				p.y = d[5]
		d[0] = p
		d[1] = v
		var s: float = d[3] if d[2] > 0.0 else 0.0
		var flat := p.y <= float(d[5])
		var b := Basis.from_scale(Vector3(1.8, 0.3, 1.8) * s) if flat else Basis(Vector3.UP, i) * Basis.from_scale(Vector3(1, 1.0 + minf(absf(v.y), 1.2), 1) * s)
		_drops.set_instance_transform(i, Transform3D(b, p))

# Leaves a wet patch on a level surface: grows with k 0..1.
func puddle(mi: MeshInstance3D, k: float, r: float) -> void:
	var v := PackedVector3Array([Vector3.ZERO])
	var cs := PackedColorArray([col.lightened(0.05)])
	var idx := PackedInt32Array()
	for i in 22:
		var w := TAU * i / 22.0
		var q := r * k * (0.78 + 0.16 * sin(w * 2.0 + 1.0) + 0.14 * sin(w * 5.0))
		v.append(Vector3(cos(w) * q, 0, sin(w) * q * 0.7))
		cs.append(col.darkened(0.15))
		idx.append_array([0, 1 + i, 1 + (i + 1) % 22])
	mi.mesh = mesh(v, cs, idx)

# ---------- the target ----------

func _draw_marks() -> void:
	if cup == null or cup.marks <= 0.01:
		return
	var m := _marks
	var a := cup.marks
	var lo := _arc(_band - _half)
	var hi := _arc(_band + _half)
	var under := _arc(_band - _half - _rim)
	var above := _arc(_band + _half + _rim)
	var green := Color(0.3, 1.0, 0.3)
	var yellow := Color(1.0, 0.85, 0.1)
	for i in range(1, lo.size()):   # column by column: always whole pixels, at least one high
		for x in range(int(lo[i - 1].x), int(lo[i].x)):
			var k := (x + 0.5 - lo[i - 1].x) / (lo[i].x - lo[i - 1].x)
			var y := roundf(lerpf(hi[i - 1].y, hi[i].y, k) - 0.5)
			var end := maxf(roundf(lerpf(lo[i - 1].y, lo[i].y, k) + 0.5), y + 1.0)
			var top := minf(roundf(lerpf(above[i - 1].y, above[i].y, k) - 0.5), y - 1.0)
			var foot := maxf(roundf(lerpf(under[i - 1].y, under[i].y, k) + 0.5), end + 1.0)
			m.draw_rect(Rect2(x, y, 1, end - y), Color(green, 0.5 * a))
			m.draw_rect(Rect2(x, top, 1, y - top), Color(yellow, 0.6 * a))
			m.draw_rect(Rect2(x, end, 1, foot - end), Color(yellow, 0.6 * a))
	var mid := _arc(_band)
	var n := mid.size() - 1
	for s: float in [-1.0, 1.0]:   # wings beside the glass, as solid as they get
		var e := 0 if s < 0.0 else n
		var y0 := minf(hi[e].y, lo[e].y - 1.0)
		var x0 := mid[e].x if s > 0.0 else mid[e].x - 7.0
		var y1 := minf(above[e].y, y0 - 1.0)
		m.draw_rect(Rect2(x0, y0, 7.0, lo[e].y - y0), Color(green, 0.85 * a))
		m.draw_rect(Rect2(x0, y1, 7.0, y0 - y1), Color(yellow, 0.85 * a))
		m.draw_rect(Rect2(x0, lo[e].y, 7.0, maxf(under[e].y - lo[e].y, 1.0)), Color(yellow, 0.85 * a))
		var tip := Vector2(mid[e].x + s * 4.0, mid[e].y)
		m.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(s * 7, -4), tip + Vector2(s * 7, 4)]), Color(1, 1, 1, a))
	m.draw_polyline(mid, Color(1, 1, 1, a), 1.0)

# The front of the glass at that fill, on screen, on whole pixels.
func _arc(f: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 9:
		var p := cam.unproject_position(cup.global_transform * cup.wall(f, lerpf(0.0, PI, i / 8.0)))
		if not warming:
			p = Settings.on_frame(p, 50)
		out.append((p - Vector2.ONE * 0.5).round() + Vector2.ONE * 0.5)
	out.reverse()
	return out
