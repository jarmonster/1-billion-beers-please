# Shared base of the end-of-night splash screens (scripts/party/splash/<word>_<n>.gd): real-time clock, sound cues,
# the fried picture on top, custom lettering (block polygons and strokes, 2D and 3D) and small 3D helpers.
# A variant overrides _build() (may await slice()) and _tick(t, dt); hook `cue` to play_cue() for sound.
extends Control

signal cue(name: String)

const Sfx = preload("res://scripts/sfx.gd")
const FRIED = preload("res://shaders/fried.gdshader")
const W := 320.0
const H := 240.0
const PHOTO_SH := "shader_type canvas_item;
uniform float grey = 0.0;
uniform float dark = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(mix(c.rgb, vec3(l), grey) * tint * (1.0 - dark), c.a) * COLOR;
}"

var shot: Texture2D
var waiting := false
var t := 0.0
var _on := false
var _draws: Array = []
var _fired := {}

# Plays a cue name of a splash with the sounds of scripts/sfx.gd (recorded or generated). Cues are sound names.
static func play_cue(node: Node, name: String) -> void:
	if Settings.own_sound_only():
		return
	match name:
		"thud": Sfx.thud(node)
		"thud_soft": Sfx.thud(node, true)
		"smash": Sfx.smash(node)
		"sniff": Sfx.sniff(node)
		_:
			var s: AudioStream = Sfx.stream(name) if FileAccess.file_exists(Sfx.DIR + name + ".ogg") else Sfx.generated(name, Callable())
			if s == null:
				return
			if s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED:   # sirens: once
				s = s.duplicate()
				(s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
			var p := AudioStreamPlayer.new()
			p.stream = s
			p.volume_db = -6.0
			p.autoplay = true
			p.finished.connect(p.queue_free)
			node.add_child(p)

func play(pic: Texture2D) -> void:
	shot = pic
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(W, H)
	clip_contents = true
	visible = false
	await _build()
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	var f := ColorRect.new()
	f.size = Vector2(W, H)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = FRIED
	f.material = m
	add_child(f)
	_tick(0.0, 0.0)
	await slice()
	while waiting:   # built ahead, shown when the ending is ready for it
		await slice()
	visible = true
	_on = true

func _build() -> void:
	pass

func _tick(_t: float, _dt: float) -> void:
	pass

func slice() -> void:
	await get_tree().process_frame

func _process(delta: float) -> void:
	if not _on:
		return
	var dt := minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	t += dt
	_tick(t, dt)
	for c: Control in _draws:
		c.queue_redraw()

# True once, when t first passes `when`.
func at(when: float) -> bool:
	if t < when or _fired.has(when):
		return false
	_fired[when] = true
	return true

func cue_at(when: float, name: String) -> void:
	if at(when):
		cue.emit(name)

# ---------------------------------------------------------------- easing

static func k01(t_: float, from: float, dur: float) -> float:
	return clampf((t_ - from) / dur, 0.0, 1.0)

static func out3(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)

static func back(x: float) -> float:   # overshoots, then settles on 1
	var y := x - 1.0
	return 1.0 + y * y * (2.7 * y + 1.7)

static func bounce(x: float) -> float:   # falls to 1 and hops twice
	if x < 0.55:
		return pow(x / 0.55, 2.0)
	if x < 0.82:
		return 1.0 - 0.18 * sin(PI * (x - 0.55) / 0.27)
	return 1.0 - 0.06 * sin(PI * (x - 0.82) / 0.18) if x < 1.0 else 1.0

# Decaying shake after an impact at time `from`.
static func shake(t_: float, from: float, px := 6.0) -> Vector2:
	var u := t_ - from
	if u < 0.0 or u > 0.45:
		return Vector2.ZERO
	return Vector2(sin(u * 91.0), cos(u * 73.0)) * px * (1.0 - u / 0.45)

# ---------------------------------------------------------------- 2D

# A layer drawn by `fn(ci)` every frame.
func canvas(fn: Callable, parent: Node = null) -> Control:
	var c := Control.new()
	c.size = Vector2(W, H)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(fn.bind(c))
	(parent if parent else self).add_child(c)
	_draws.append(c)
	return c

# The last picture of the game (a dark gradient without one).
func photo_tex() -> Texture2D:
	if shot != null:
		return shot
	var g := GradientTexture2D.new()
	g.width = 320
	g.height = 240
	g.fill_to = Vector2(0, 1)
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.25, 0.1, 0.3))
	g.gradient.set_color(1, Color(0.05, 0.04, 0.1))
	return g

func photo(grey: float, dark: float, parent: Node = null, tint := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = photo_tex()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.size = Vector2(W, H)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = shader_mat(PHOTO_SH, {"grey": grey, "dark": dark, "tint": tint})
	(parent if parent else self).add_child(r)
	return r

static func shader_mat(code: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

static func text(ci: CanvasItem, s: String, pos: Vector2, size_: int, col: Color, centred := true) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	ci.draw_string(f, (pos - Vector2(w * 0.5 if centred else 0.0, 0)).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)

# ---------------------------------------------------------------- lettering
# Glyphs are on a grid 10 high, y down. BLOCK: heavy polygons (holes are made of notches or two halves).
# STROKE: centre lines, for tubes, spray paint, traces and marker.

const BLOCK := {
	"A": [7.0, [[0,10, 0,2.5, 2,0, 3.6,0, 3.6,2.6, 2.6,3.2, 2.6,5, 3.6,5, 3.6,7.2, 2.6,7.2, 2.6,10],
		[3.5,0, 5,0, 7,2.5, 7,10, 4.4,10, 4.4,7.2, 3.5,7.2, 3.5,5, 4.4,5, 4.4,3.2, 3.5,2.6]]],
	"B": [7.0, [[0,0, 2.7,0, 2.7,10, 0,10], [2.6,0, 5.4,0, 6.7,1.3, 6.7,3.9, 5.8,4.9, 7,6.1, 7,8.7, 5.7,10, 2.6,10, 2.6,7.6,
		4.4,7.6, 4.4,6.1, 2.6,6.1, 2.6,3.9, 4.1,3.9, 4.1,2.4, 2.6,2.4]]],
	"C": [6.6, [[6.6,0, 6.6,2.8, 2.7,2.8, 2.7,7.2, 6.6,7.2, 6.6,10, 1.8,10, 0,8.2, 0,1.8, 1.8,0]]],
	"D": [7.0, [[0,0, 2.7,0, 2.7,10, 0,10], [2.6,0, 4.8,0, 7,2.2, 7,7.8, 4.8,10, 2.6,10, 2.6,7.4, 4.3,7.4, 4.3,2.6, 2.6,2.6]]],
	"E": [6.0, [[0,0, 6,0, 6,2.4, 2.7,2.4, 2.7,3.9, 5.3,3.9, 5.3,6.2, 2.7,6.2, 2.7,7.6, 6,7.6, 6,10, 0,10]]],
	"G": [7.0, [[7,0, 7,2.8, 2.7,2.8, 2.7,7.3, 4.4,7.3, 4.4,6.4, 3.7,6.4, 3.7,4.4, 7,4.4, 7,8.3, 5.3,10, 1.8,10, 0,8.2, 0,1.8, 1.8,0]]],
	"I": [2.8, [[0,0, 2.8,0, 2.8,10, 0,10]]],
	"K": [7.0, [[0,0, 2.7,0, 2.7,10, 0,10], [2.6,4, 4.2,0, 7,0, 4.9,4.8, 7,10, 4.2,10, 2.6,6]]],
	"L": [5.8, [[0,0, 2.7,0, 2.7,7.5, 5.8,7.5, 5.8,10, 0,10]]],
	"M": [8.4, [[0,10, 0,0, 2.6,0, 4.2,3.2, 5.8,0, 8.4,0, 8.4,10, 5.9,10, 5.9,4.6, 4.9,6.6, 3.5,6.6, 2.5,4.6, 2.5,10]]],
	"N": [7.0, [[0,10, 0,0, 2.6,0, 4.6,4.3, 4.6,0, 7,0, 7,10, 4.4,10, 2.4,5.7, 2.4,10]]],
	"O": [7.0, [[3.6,0, 1.8,0, 0,1.8, 0,8.2, 1.8,10, 3.6,10, 3.6,7.5, 2.7,7.5, 2.7,2.5, 3.6,2.5],
		[3.4,0, 5.2,0, 7,1.8, 7,8.2, 5.2,10, 3.4,10, 3.4,7.5, 4.3,7.5, 4.3,2.5, 3.4,2.5]]],
	"R": [7.0, [[0,0, 2.7,0, 2.7,10, 0,10], [2.6,0, 5.4,0, 7,1.6, 7,4.4, 5.8,5.6, 7.1,10, 4.4,10, 3.3,6.2, 2.6,6.2, 2.6,4,
		4.3,4, 4.3,2.4, 2.6,2.4]]],
	"S": [6.6, [[6.6,0, 6.6,2.4, 2.6,2.4, 2.6,3.8, 5.2,3.8, 6.6,5.2, 6.6,8.6, 5.2,10, 0,10, 0,7.6, 4,7.6, 4,6.2, 1.4,6.2,
		0,4.8, 0,1.4, 1.4,0]]],
	"T": [6.6, [[0,0, 6.6,0, 6.6,2.6, 4.6,2.6, 4.6,10, 2,10, 2,2.6, 0,2.6]]],
	"U": [7.0, [[0,0, 2.6,0, 2.6,7.4, 4.4,7.4, 4.4,0, 7,0, 7,8.2, 5.2,10, 1.8,10, 0,8.2]]],
	"V": [7.4, [[0,0, 2.7,0, 3.7,6, 4.7,0, 7.4,0, 5.2,10, 2.2,10]]],
	"W": [9.6, [[0,0, 2.5,0, 3.1,6, 4,1.5, 5.6,1.5, 6.5,6, 7.1,0, 9.6,0, 8.2,10, 6,10, 4.8,5.2, 3.6,10, 1.4,10]]],
}
const STROKE := {
	"A": [6.0, [[0,10, 3,0, 6,10], [1.2,6.5, 4.8,6.5]]],
	"B": [6.0, [[0,10, 0,0, 3.8,0, 5.4,1.4, 5.4,3.4, 3.8,5, 0,5], [3.8,5, 6,6.6, 6,8.4, 4.2,10, 0,10]]],
	"C": [6.0, [[6,1.6, 4.4,0, 2,0, 0,2.2, 0,7.8, 2,10, 4.4,10, 6,8.4]]],
	"D": [6.0, [[0,0, 3.2,0, 6,2.8, 6,7.2, 3.2,10, 0,10, 0,0]]],
	"E": [5.4, [[5.4,0, 0,0, 0,10, 5.4,10], [0,5, 4,5]]],
	"G": [6.0, [[6,1.6, 4.4,0, 2,0, 0,2.2, 0,7.8, 2,10, 4.4,10, 6,8.4, 6,5.6, 3.4,5.6]]],
	"I": [1.2, [[0.6,0, 0.6,10]]],
	"K": [6.0, [[0,0, 0,10], [5.8,0, 0,6], [2.2,3.8, 6,10]]],
	"L": [5.0, [[0,0, 0,10, 5,10]]],
	"M": [7.0, [[0,10, 0,0, 3.5,6, 7,0, 7,10]]],
	"N": [6.0, [[0,10, 0,0, 6,10, 6,0]]],
	"O": [6.0, [[3,0, 5,0.8, 6,3, 6,7, 5,9.2, 3,10, 1,9.2, 0,7, 0,3, 1,0.8, 3,0]]],
	"R": [6.0, [[0,10, 0,0, 4,0, 5.8,1.6, 5.8,3.6, 4,5.2, 0,5.2], [2.8,5.2, 6,10]]],
	"S": [6.0, [[6,1.4, 4.6,0, 1.6,0, 0,1.4, 0,3.4, 1.6,4.8, 4.4,5.2, 6,6.6, 6,8.6, 4.4,10, 1.4,10, 0,8.6]]],
	"T": [6.0, [[0,0, 6,0], [3,0, 3,10]]],
	"U": [6.0, [[0,0, 0,7.4, 1.2,9.3, 3,10, 4.8,9.3, 6,7.4, 6,0]]],
	"V": [6.0, [[0,0, 3,10, 6,0]]],
	"W": [8.4, [[0,0, 2,10, 4.2,2.5, 6.4,10, 8.4,0]]],
}

# [{c, x (centre), w, polys}] in units of the letter height, centred on the word; polys are centred on their letter.
static func word(s: String, stroke := false, gap := 0.12) -> Array:
	var font: Dictionary = STROKE if stroke else BLOCK
	var out := []
	var x := 0.0
	for c: String in s:
		var g: Array = font.get(c, [4.0, []])
		var w: float = float(g[0]) * 0.1
		var polys := []
		for flat: Array in g[1]:
			var p := PackedVector2Array()
			for i in range(0, flat.size(), 2):
				p.append(Vector2(float(flat[i]) * 0.1 - w * 0.5, float(flat[i + 1]) * 0.1 - 0.5))
			polys.append(p)
		out.append({"c": c, "x": x + w * 0.5, "w": w, "polys": polys})
		x += w + gap
	for l: Dictionary in out:
		l.x -= (x - gap) * 0.5
	return out

static func width(letters: Array) -> float:
	var last: Dictionary = letters.back()
	return float(last.x) * 2.0 + float(last.w)

static func moved(p: PackedVector2Array, xf: Transform2D) -> PackedVector2Array:
	return xf * p

# Fills block polygons (in pixels through xf) with a thick outline around the union.
static func blocks(ci: CanvasItem, polys: Array, xf: Transform2D, fill: Color, edge := Color.TRANSPARENT, ew := 0.0) -> void:
	var px := []
	for p: PackedVector2Array in polys:
		px.append(xf * p)
	if ew > 0.0:
		for p: PackedVector2Array in px:
			for o: PackedVector2Array in Geometry2D.offset_polygon(p, ew, Geometry2D.JOIN_ROUND):
				_fill(ci, o, edge)
	for p: PackedVector2Array in px:
		_fill(ci, p, fill)

static func _fill(ci: CanvasItem, p: PackedVector2Array, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(p)
	for i in range(0, idx.size(), 3):
		ci.draw_primitive(PackedVector2Array([p[idx[i]], p[idx[i + 1]], p[idx[i + 2]]]), PackedColorArray([col, col, col]), PackedVector2Array())

# A whole block word at `centre`, letters `h` px high; per(i) -> Transform2D moves single letters.
static func draw_word(ci: CanvasItem, letters: Array, centre: Vector2, h: float, fill: Color, edge := Color.TRANSPARENT, ew := 0.0,
		per := Callable()) -> void:
	for i in letters.size():
		var l: Dictionary = letters[i]
		var xf := Transform2D(0.0, centre + Vector2(float(l.x) * h, 0))
		if per.is_valid():
			xf = xf * (per.call(i) as Transform2D)
		blocks(ci, l.polys, xf * Transform2D(0.0, Vector2(h, h), 0.0, Vector2.ZERO), fill, edge, ew)

# Stroke word as one list of pixel polylines, in writing order.
static func stroke_lines(letters: Array, centre: Vector2, h: float) -> Array:
	var out := []
	for l: Dictionary in letters:
		var xf := Transform2D(0.0, Vector2(h, h), 0.0, centre + Vector2(float(l.x) * h, 0))
		for p: PackedVector2Array in l.polys:
			out.append(xf * p)
	return out

static func length(lines: Array) -> float:
	var n := 0.0
	for p: PackedVector2Array in lines:
		for i in p.size() - 1:
			n += p[i].distance_to(p[i + 1])
	return n

# The first `upto` pixels of the polylines, and where the tip is.
static func cut(lines: Array, upto: float) -> Array:
	var out := []
	var tip := Vector2.ZERO
	for p: PackedVector2Array in lines:
		if upto <= 0.0:
			break
		var q := PackedVector2Array([p[0]])
		tip = p[0]
		for i in p.size() - 1:
			var d := p[i].distance_to(p[i + 1])
			tip = p[i].lerp(p[i + 1], clampf(upto / maxf(d, 0.001), 0.0, 1.0))
			q.append(tip)
			upto -= d
			if upto <= 0.0:
				break
		out.append(q)
	return [out, tip]

# A fat round line.
static func fat(ci: CanvasItem, p: PackedVector2Array, col: Color, w: float) -> void:
	if p.size() > 1:
		ci.draw_polyline(p, col, w)
	for v in p:
		ci.draw_circle(v, w * 0.5, col)

# ---------------------------------------------------------------- 3D

# A 320x240 world of its own, shown by a TextureRect. Returns {vp, root, cam, rect, env}.
func view(bg: Color, ambient := Color(0.5, 0.5, 0.55), parent: Node = null, shown := true, px := Vector2i(320, 240)) -> Dictionary:
	var vp := SubViewport.new()
	vp.size = px
	vp.own_world_3d = true
	vp.transparent_bg = bg.a < 1.0
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = bg
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = ambient
	we.environment = e
	vp.add_child(we)
	var root := Node3D.new()
	vp.add_child(root)
	var cam := Camera3D.new()
	cam.fov = 40.0
	vp.add_child(cam)
	cam.position = Vector3(0, 0, 4)
	cam.current = true
	var rect: TextureRect = null
	if shown:
		rect = TextureRect.new()
		rect.texture = vp.get_texture()
		rect.size = Vector2(px)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		(parent if parent else self).add_child(rect)
	return {"vp": vp, "root": root, "cam": cam, "rect": rect, "env": e}

# A 320x240 (or `px`) 2D picture drawn by `fn(ci)`, for screens and paper in a 3D world.
func page(fn: Callable, px := Vector2i(320, 240)) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = px
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var c := canvas(fn, vp)
	c.size = Vector2(px)
	return vp

static func sun(root: Node3D, rot: Vector3, col := Color.WHITE, energy := 1.0) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = rot
	l.light_color = col
	l.light_energy = energy
	root.add_child(l)
	return l

static func lamp(root: Node3D, pos: Vector3, col: Color, energy := 1.0, reach := 6.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = reach
	root.add_child(l)
	return l

static func mat(col: Color, flat := false, glow := 0.0, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if flat:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = glow
	return m

static func put(parent: Node3D, mesh: Mesh, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi

static func box(parent: Node3D, size_: Vector3, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size_
	return put(parent, b, m, pos, rot)

static func cyl(parent: Node3D, r: float, h: float, m: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, sides := 10, r_top := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r if r_top < 0.0 else r_top
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return put(parent, c, m, pos, rot)

static func ball(parent: Node3D, r: float, m: Material, pos := Vector3.ZERO, scl := Vector3.ONE, sides := 12) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = sides
	s.rings = sides / 2
	return put(parent, s, m, pos, Vector3.ZERO, scl)

# A textured quad of w x h facing +z, subdivided; `bend(u, v) -> z` curls it.
static func sheet(parent: Node3D, w: float, h: float, m: Material, bend := Callable(), nx := 12, ny := 8) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in ny:
		for i in nx:
			for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				var u := (i + c.x) / float(nx)
				var v := (j + c.y) / float(ny)
				st.set_uv(Vector2(u, v))
				st.add_vertex(Vector3((u - 0.5) * w, (0.5 - v) * h, float(bend.call(u, v)) if bend.is_valid() else 0.0))
	st.generate_normals()
	return put(parent, st.commit(), m)

static func tex_mat(tex: Texture2D, flat := true, uv := Vector2.ONE) -> StandardMaterial3D:
	var m := mat(Color.WHITE, flat)
	m.albedo_texture = tex
	m.uv1_scale = Vector3(uv.x, uv.y, 1)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

# Extruded block letter, height 1, centred: front, lighter inset face, sides, back.
static func solid(polys: Array, depth: float, front: Material, side: Material, face: Material = null, inset := 0.05) -> Node3D:
	var n := Node3D.new()
	var f := SurfaceTool.new()
	var s := SurfaceTool.new()
	var i_ := SurfaceTool.new()
	for st: SurfaceTool in [f, s, i_]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p: PackedVector2Array in polys:
		_cap(f, p, depth * 0.5, 1.0)
		_cap(f, p, -depth * 0.5, -1.0)
		var cw := 1.0 if Geometry2D.is_polygon_clockwise(p) else -1.0
		for k in p.size():
			var a := p[k]
			var b := p[(k + 1) % p.size()]
			var d := (b - a).normalized()
			var nr := Vector3(d.y, d.x, 0) * cw
			var q := [Vector3(a.x, -a.y, depth * 0.5), Vector3(b.x, -b.y, depth * 0.5), Vector3(b.x, -b.y, -depth * 0.5), Vector3(a.x, -a.y, -depth * 0.5)]
			for v: int in [0, 1, 2, 0, 2, 3]:
				s.set_normal(nr)
				s.add_vertex(q[v])
		if face != null:
			for o: PackedVector2Array in Geometry2D.offset_polygon(p, -inset):
				_cap(i_, o, depth * 0.5 + 0.015, 1.0)
	var sm: Material = side.duplicate()
	if sm is BaseMaterial3D:
		(sm as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	put(n, f.commit(), front)
	put(n, s.commit(), sm)
	if face != null:
		put(n, i_.commit(), face)
	return n

static func _cap(st: SurfaceTool, p: PackedVector2Array, z: float, dir: float) -> void:
	var idx := Geometry2D.triangulate_polygon(p)
	for k in range(0, idx.size(), 3):
		var tri := [p[idx[k]], p[idx[k + 1]], p[idx[k + 2]]]
		# Godot front faces wind clockwise seen from the front
		var ccw: bool = (Vector2(tri[1].x, -tri[1].y) - Vector2(tri[0].x, -tri[0].y)).cross(Vector2(tri[2].x, -tri[2].y) - Vector2(tri[0].x, -tri[0].y)) > 0.0
		if ccw == (dir > 0.0):
			tri = [tri[0], tri[2], tri[1]]
		for v: Vector2 in tri:
			st.set_normal(Vector3(0, 0, dir))
			st.set_uv(v)
			st.add_vertex(Vector3(v.x, -v.y, z))

# Corner cutting: rounds a polyline, keeping its ends (closed loops stay closed).
static func smooth(p: PackedVector3Array, times := 2) -> PackedVector3Array:
	for n in times:
		var closed := p[0].is_equal_approx(p[p.size() - 1])
		var q := PackedVector3Array()
		if not closed:
			q.append(p[0])
		for i in p.size() - 1:
			q.append(p[i].lerp(p[i + 1], 0.22))
			q.append(p[i].lerp(p[i + 1], 0.78))
		q.append(q[0] if closed else p[p.size() - 1])
		p = q
	return p

# A round tube along the points with rounded ends, one mesh (so a vertex shader can bend it as a whole).
static func tube(parent: Node3D, p: PackedVector3Array, r: float, m: Material, sides := 8) -> MeshInstance3D:
	var open := not p[0].is_equal_approx(p[p.size() - 1])
	var rings := []   # [centre, normals, radius factor, axial part of the normal]
	var side := Vector3.BACK
	for i in p.size():
		var d := (p[mini(i + 1, p.size() - 1)] - p[maxi(i - 1, 0)]).normalized()
		var u := d.cross(side).normalized()
		if u.length() < 0.5:
			u = d.cross(Vector3.RIGHT).normalized()
		var v := u.cross(d).normalized()
		var ring := []
		for k in sides:
			var a := TAU * k / sides
			ring.append(u * cos(a) + v * sin(a))
		if open and (i == 0 or i == p.size() - 1):   # dome
			var out := -d if i == 0 else d
			var dome := []
			for s: float in [1.45, 0.95, 0.5]:
				dome.append([p[i] + out * r * sin(s), ring, cos(s), out * sin(s)])
			if i > 0:
				dome.reverse()
				rings.append([p[i], ring, 1.0, Vector3.ZERO])
				rings.append_array(dome)
			else:
				rings.append_array(dome)
				rings.append([p[i], ring, 1.0, Vector3.ZERO])
		else:
			rings.append([p[i], ring, 1.0, Vector3.ZERO])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings.size() - 1:
		for k in sides:
			var k2 := (k + 1) % sides
			for c: Array in [[i, k], [i + 1, k], [i + 1, k2], [i, k], [i + 1, k2], [i, k2]]:
				var g: Array = rings[c[0]]
				var nr: Vector3 = (g[1][c[1]] as Vector3) * float(g[2])
				st.set_normal((nr + (g[3] as Vector3)).normalized())
				st.add_vertex((g[0] as Vector3) + nr * r)
	if m is BaseMaterial3D:
		(m as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	return put(parent, st.commit(), m)

# A guest or the host from the Character rig, standing still where put (no physics).
static func person(parent: Node3D, template: Dictionary, pos: Vector3, yaw := 0.0) -> Node3D:
	var c: Node3D = load("res://scripts/character/character.gd").new()
	c.call("setup", template)
	c.position = pos
	c.rotation.y = yaw
	parent.add_child(c)
	c.set_physics_process(false)
	return c
