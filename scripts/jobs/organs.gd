# The 3D meters: the boombox of boombox.gd (FUN), a liver that fills with yellow (DRUNK) and a faceless grey head that fills
# with red (DANGER), the two swaying gently from side to side. The fill compares world height with a level, so the surface stays level while
# the model sways. The stress is hidden: the head only bounces like the boombox, the more the worse. PRO mode
# draws a level line across the liver at `need`; what the head does is in head_fx.gd, the too full liver in liver_funk.gd. The picture is deep-fried like the hand in phone.gd _build_hand. `style` 1 chunky, 2 dithered, 3 glass.
# The control is the 136x46 row; the picture overhangs it upwards and to the right, for the steam and the fountain.
# It is fried twice (models, then the finished picture): that is how the designs were approved. `apart` 0..1 stacks the
# three left of the phone: boombox at the bottom, liver on it, head on top.
extends Control

const Fried := preload("res://scripts/fried.gd")

const Boombox := preload("res://scripts/jobs/boombox.gd")
const HeadFx := preload("res://scripts/jobs/head_fx.gd")
const Funk := preload("res://scripts/jobs/liver_funk.gd")

signal boomed   # the head has just exploded

const SIZE := Vector2i(136, 46)
const VIEW := Vector2i(160, 90)   # the viewport: SIZE plus room for the effects
const UNIT := 2.15 / 42.0    # world units per pixel
const PITCH := 10.0          # the camera looks down a little, so the surface reads as a surface
const SWAY := 5.2            # s of one sway of head and liver, to one side and back
const LIVER_YAW := -0.06     # rad, how they stand: thick lobe left and tail right, the face three quarters to the right
const HEAD_YAW := -1.02           # three quarters to the left; nearer the front than 30 degrees the faceless head is a vase
const HEAD_SWING := TAU * 0.15 / 2.0   # to each side: 15 % of a turn in all, there and back in one SWAY
# middles of the three, in pixels from the left
const BOX_X := 27.0
const LIVER_X := 78.0
const HEAD_X := 122.0
const CUTS := [0, 54, 104, 160]   # the strips of the picture: boombox, liver, head
const LIFT := {"fun": Vector2.ZERO, "drunk": Vector2(-51, -41), "danger": Vector2(-95, -82)}   # where each goes while the phone is up
const LINE_X := Vector2i(56, 103)   # the PRO line stays between these: clear of boombox and head
const LINE_Z := 0.3          # its height is taken this far in front of the axis: where the yellow surface shows
# y, half width, front, back (the face looks to +z): shoulders, neck, jutting chin, face, round skull
const HEAD := [[0.00, 0.57, 0.30, -0.48], [0.10, 0.49, 0.29, -0.46], [0.22, 0.34, 0.25, -0.40], [0.44, 0.31, 0.24, -0.34],
	[0.53, 0.31, 0.48, -0.34], [0.62, 0.35, 0.66, -0.36], [0.80, 0.43, 0.60, -0.45], [1.02, 0.52, 0.57, -0.62],
	[1.22, 0.58, 0.54, -0.74], [1.40, 0.61, 0.63, -0.78], [1.62, 0.58, 0.58, -0.74], [1.80, 0.48, 0.46, -0.61],
	[1.93, 0.31, 0.28, -0.40], [2.00, 0.08, 0.06, -0.10]]
const HEAD_LOW := [0, 1, 2, 3, 5, 7, 9, 11, 12, 13]
# x, top, bottom, depth: a thick right lobe on the viewer's left, a deep notch, the thin left lobe
const LIVER := [[-1.15, 0.12, -0.18, 0.08], [-1.08, 0.46, -0.48, 0.42], [-0.88, 0.66, -0.67, 0.64],
	[-0.58, 0.75, -0.72, 0.72], [-0.24, 0.72, -0.62, 0.64], [0.04, 0.54, -0.42, 0.40], [0.14, 0.38, -0.30, 0.22],
	[0.28, 0.55, -0.24, 0.34], [0.56, 0.54, -0.04, 0.28], [0.86, 0.45, 0.07, 0.20], [1.08, 0.34, 0.12, 0.14],
	[1.18, 0.26, 0.19, 0.04]]
const LIVER_LOW := [0, 1, 3, 4, 6, 7, 9, 11]
# gall bladder: y, half width, front, back
const GALL := [[0.0, 0.05, 0.05, -0.05], [0.07, 0.15, 0.15, -0.15], [0.2, 0.17, 0.17, -0.17], [0.32, 0.11, 0.11, -0.11],
	[0.5, 0.07, 0.07, -0.07]]

const COMMON := """
uniform vec3 base : source_color;
uniform vec3 fill : source_color;
uniform vec3 line : source_color;
uniform float level = -9.0;
uniform float seam = 99.0;
uniform float t = 0.0;
uniform float melt = 0.0;
uniform bool glint = true;
uniform bool bubbles = true;
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 lpos;
const vec3 L = vec3(-0.55, 0.55, 0.63);
float bayer(vec2 p) {
	ivec2 i = ivec2(mod(p, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i.y * 4 + i.x]) + 0.5) / 16.0;
}
"""

# styles 1 and 2: a solid model, painted up to the level
const SOLID := """
shader_type spatial;
render_mode unshaded, cull_back;
%s
uniform bool dithered = false;
uniform bool facets = true;
varying flat vec3 facet;
void vertex() {
	VERTEX.y -= melt * max(0.0, 1.0 - pow(VERTEX.x / 1.1, 2.0)) * step(0.7, VERTEX.y);
	lpos = VERTEX;
	facet = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
}
void fragment() {
	vec3 n = normalize(wnorm);
	float d = dot(n, L);
	bool full = wpos.y < level;
	vec3 c = full ? fill : base;
	if (abs(lpos.x - seam) < 0.04 && !full) c = mix(c, vec3(0.75, 0.5, 0.4), 0.6);
	float shade;
	if (dithered) {
		float s = clamp(d * 0.55 + 0.5, 0.0, 0.999) * 4.0;
		s = floor(s) + step(bayer(FRAGCOORD.xy), fract(s));
		shade = mix(0.07, 1.2, s / 4.0);
	} else {
		shade = d > 0.6 ? 1.3 : (d > 0.1 ? 0.75 : 0.3);
		if (facets) shade *= 0.72 + 0.56 * fract(sin(dot(floor(facet * 40.0 + 0.5), vec3(12.99, 78.23, 37.72))) * 43758.5);
	}
	c *= shade;
	if (dithered) {
		float spec = pow(max(dot(n, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), 24.0);
		if (glint && spec > bayer(FRAGCOORD.xy)) c = mix(c, vec3(1.0), 0.65);
		float back = 1.0 - abs(n.z);
		if (!full && back * 1.1 - 0.45 > bayer(FRAGCOORD.xy + 2.0) && d < 0.2) c += vec3(0.05, 0.09, 0.2);
	}
	if (full && level - wpos.y < 0.065) c = line;
	ALBEDO = c;
}
"""

# style 3: the liquid, cut off at a sloshing surface; the back faces seen through the cut are its top
const LIQUID := """
shader_type spatial;
render_mode unshaded, cull_disabled;
%s
void vertex() {
	vec3 v = VERTEX - NORMAL * 0.035;
	wpos = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
	lpos = wpos - MODEL_MATRIX[3].xyz;
	VERTEX = v;
}
void fragment() {
	float surf = level + sin(lpos.x * 4.5 + t * 4.0) * 0.06 + lpos.x * sin(t * 2.3) * 0.1;
	if (wpos.y > surf) discard;
	vec3 c = fill * (dot(normalize(wnorm), L) > 0.15 ? 1.1 : 0.6);
	vec2 cell = floor(vec2(wpos.x, wpos.y - t * 0.35) / 0.1);
	if (bubbles && fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.5) > 0.965) c = line;
	if (!FRONT_FACING) c = mix(fill, line, 0.3);
	if (surf - wpos.y < 0.07) c = line;
	ALBEDO = c;
}
"""

# style 3: the glass around it, clear in the middle, bright at the edge, with one glint
const GLASS := """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never;
%s
uniform float body = 0.35;
void vertex() {
	VERTEX.y -= melt * max(0.0, 1.0 - pow(VERTEX.x / 1.1, 2.0)) * step(0.7, VERTEX.y);
	lpos = VERTEX;
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
}
void fragment() {
	vec3 n = normalize(wnorm);
	float rim = 1.0 - abs(dot(n, normalize(VIEW * mat3(VIEW_MATRIX))));
	float spec = pow(max(dot(n, normalize(L + vec3(0.0, 0.0, 1.0))), 0.0), 40.0);
	vec3 c = base * (dot(n, L) > 0.2 ? 1.0 : 0.6);
	float a = body;
	if (abs(lpos.x - seam) < 0.04) { c = line; a = 0.6; }
	if (rim > 0.55) { c = mix(base, vec3(1.0), dot(n, L) > 0.0 ? 0.45 : 0.1); a = 1.0; }
	if (glint && spec > 0.5) { c = vec3(1.0); a = 1.0; }
	ALBEDO = c;
	ALPHA = a;
}
"""

var style := 3:
	set(v):
		style = clampi(v, 1, 3)
		if _root != null:
			_build()
var drunk := 0.0:     # 0..100
	set(v):
		drunk = v
		_touch()
var danger := 0.0:
	set(v):
		danger = v
		_touch()
var stress := 0.0:    # 0..1, hidden: the head bounces
	set(v):
		stress = v
		_touch()
var fun := 60.0:
	set(v):
		fun = v
		_touch()
var need := 0.0:      # PRO: the drunkenness to stay above, 0 = no line
	set(v):
		need = v
		_touch()
var sober := false:   # PRO: below it the line blinks red
	set(v):
		sober = v
		_touch()
var raided := false   # party.raided / cops_here: what the head does about the police (head_fx.gd)
var cops := false
var spin := 0.0:      # s of animation so far
	set(v):
		spin = v
		_touch()

var fake := {}   # tutorial/show_states.gd: values shown instead of the party's ("drunk" as 0..100 of the liver)
var apart := 0.0:
	set(v):
		if v != apart:
			apart = v
			_out.queue_redraw()

var _dirty := false
var _views: Array[SubViewport] = []
var _out: Control
var _root: Node3D
var _liver: Node3D
var _head: Node3D
var _box: Node3D
var _fx: Node3D
var _funk: Node3D
var _ink: ShaderMaterial
var _liver_mats: Array[ShaderMaterial] = []
var _head_mats: Array[ShaderMaterial] = []
var _gall_mats: Array[ShaderMaterial] = []
var _bounds := {}   # "liver" / "head": Vector2(lowest, highest) world y

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(SIZE)
	_out = Control.new()
	_out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_out.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = VIEW
	vp.own_world_3d = true
	vp.transparent_bg = true
	var second := SubViewport.new()   # the inked models, fried once more on the way to the screen
	second.size = VIEW
	second.disable_3d = true
	second.transparent_bg = true
	add_child(second)
	second.add_child(vp)
	_views = [second, vp]
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = VIEW.y * UNIT
	cam.h_offset = (VIEW.x - SIZE.x) / 2.0 * UNIT
	cam.v_offset = (VIEW.y - SIZE.y) / 2.0 * UNIT
	cam.rotation_degrees.x = -PITCH
	cam.position = Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH))) * 6.0
	vp.add_child(cam)
	_root = Node3D.new()
	vp.add_child(_root)
	var r := TextureRect.new()
	r.texture = vp.get_texture()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m := ShaderMaterial.new()
	m.shader = _fried_shader()
	m.set_shader_parameter("screen", vp.get_texture())
	m.set_shader_parameter("k", Fried.STRENGTH)
	r.material = m
	_ink = m
	second.add_child(r)
	var code: String = Fried.SHADER.code.replace("hint_screen_texture, ", "").replace("SCREEN_PIXEL_SIZE", "TEXTURE_PIXEL_SIZE") \
		.replace("SCREEN_UV", "UV").replace("vec4(clamp(o, 0.0, 1.0), 1.0)", "vec4(clamp(o, 0.0, 1.0), texture(screen, UV).a)")
	var sh := Shader.new()
	sh.code = code
	var last := ShaderMaterial.new()
	last.shader = sh
	last.set_shader_parameter("screen", second.get_texture())
	last.set_shader_parameter("k", Fried.STRENGTH)
	_out.material = last
	_out.position.y = SIZE.y - VIEW.y
	_out.draw.connect(_draw_out.bind(second.get_texture()))
	add_child(_out)
	_build()

func _draw_out(tex: Texture2D) -> void:
	if apart <= 0.0:
		_out.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, VIEW), Rect2(Vector2.ZERO, VIEW))
		return
	for i in 3:
		var strip := Rect2(CUTS[i], 0, CUTS[i + 1] - CUTS[i], VIEW.y)
		var by: Vector2 = LIFT.values()[i]
		_out.draw_texture_rect_region(tex, Rect2((strip.position + by * apart).round(), strip.size), strip)

# Nothing is rendered while the HUD is hidden.
func _process(_dt: float) -> void:
	var mode := SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	for v in _views:
		if v.render_target_update_mode != mode:
			v.render_target_update_mode = mode

func tick(party: Node, dt: float) -> void:
	drunk = float(fake.get("drunk", float(party.drunk) / party.DRUNK_MAX * 100.0))   # full = blackout
	danger = float(fake.get("danger", party.danger))
	stress = float(fake.get("stress", party.strain()))
	raided = party.raided and not fake.has("danger")
	cops = party.cops_here and not fake.has("danger")
	fun = float(fake.get("fun", party.fun))
	need = (party.PRO_DRUNK if party.drunk_needed() > 0.0 else 0.0) / party.DRUNK_MAX * 100.0   # co-op: one's share of the sum
	sober = need > 0.0 and party.sober_left >= 0.0
	spin += dt
	advance(dt)

# moves the steam and the explosion on (tick does it; tests and pictures call it themselves)
func advance(dt: float) -> void:
	_apply_dirty()   # the head has to stand before the steam starts
	var was: bool = _fx.drained
	_fx.step(dt, danger, raided, cops)
	if was != _fx.drained:
		_apply()

func explode() -> void:
	_fx.explode()

func reset_head() -> void:
	_fx.reset()
	_apply()

# The hand's shader of phone.gd, plus a 1 px ink line around the models so they stand out on any wall.
func _fried_shader() -> Shader:
	var code: String = Fried.SHADER.code.replace("hint_screen_texture, ", "").replace("SCREEN_PIXEL_SIZE", "TEXTURE_PIXEL_SIZE") \
		.replace("SCREEN_UV", "UV").replace("vec4(clamp(o, 0.0, 1.0), 1.0)", "vec4(clamp(o, 0.0, 1.0), texture(screen, UV).a)")
	var ink := """
	float glassy = texture(screen, UV).a;
	if (glassy > 0.05 && glassy < 0.95) COLOR.rgb = min(COLOR.rgb / glassy, vec3(1.0));   // see-through pixels come premultiplied
	if (texture(screen, UV).a < 0.05) {
		float a = max(max(texture(screen, UV + vec2(px.x, 0.0)).a, texture(screen, UV - vec2(px.x, 0.0)).a),
				max(texture(screen, UV + vec2(0.0, px.y)).a, texture(screen, UV - vec2(0.0, px.y)).a));
		COLOR = vec4(0.03, 0.01, 0.01, step(0.05, a));
	}
	// the PRO line: one straight row of pixels with a dark one below, from just outside the liver to just outside it
	ivec2 at = ivec2(UV / px);
	if ((at.y == need_row || at.y == need_row + 1) && at.x >= need_x.x && at.x <= need_x.y) {
		bool on = false;
		for (int i = -3; i <= 3; i++) {
			int x = at.x + i;
			if (x >= need_x.x && x <= need_x.y && texelFetch(screen, ivec2(x, need_row), 0).a > 0.05) on = true;
		}
		if (on) COLOR = vec4(at.y == need_row ? need_col : vec3(0.05, 0.0, 0.0), 1.0);
	}
}"""
	var sh := Shader.new()
	sh.code = code.substr(0, code.rfind("}")).replace("void fragment()", "uniform int need_row = -9;\nuniform ivec2 need_x;\nuniform vec3 need_col = vec3(1.0);\nvoid fragment()") + ink
	return sh

func _build() -> void:
	for c in _root.get_children():
		c.free()
	_liver_mats.clear()
	_head_mats.clear()
	_gall_mats.clear()
	var low := style == 1
	_liver = Node3D.new()
	_liver.position = Vector3(_at(LIVER_X), 0.02, 0)
	_root.add_child(_liver)
	_head = Node3D.new()
	_head.position = Vector3(_at(HEAD_X), 0, 0)
	_root.add_child(_head)
	_box = Boombox.new()
	_root.add_child(_box)
	_box.setup(self, style, UNIT)

	var lobes := _loft_x(_stations(LIVER, LIVER_LOW), 6 if low else 24, 0.9 if low else 0.8, not low, true)
	var skull := _loft_y(_stations(HEAD, HEAD_LOW), 7 if low else 24, 0.9, not low)
	var gall := _loft_y(GALL, 6 if low else 12, 1.0, not low)
	var liver_col := [Color(0.36, 0.09, 0.09), Color(0.98, 0.76, 0.05), Color(1.0, 0.97, 0.62)]
	var head_col := [Color(0.40, 0.40, 0.43), Color(0.90, 0.07, 0.04), Color(1.0, 0.62, 0.45)]
	var green := [Color(0.16, 0.34, 0.10), Color(0.16, 0.34, 0.10), Color(0.5, 0.8, 0.3)]
	_funk = Funk.new()
	_root.add_child(_funk)
	_funk.setup(self, _liver, UNIT)
	_organ(_liver, lobes, Vector3.ZERO, liver_col, _liver_mats, 0.14, 0.62)
	_organ(_head, skull, Vector3(0, -1.0, 0), head_col, _head_mats, 99.0, 0.55)
	var whole: Array[Node3D] = []
	for c in _head.get_children():
		whole.append(c)
	var cap := _material(SOLID if style < 3 else GLASS, head_col[0], head_col[1], head_col[2])
	cap.set_shader_parameter("dithered", style == 2)
	cap.set_shader_parameter("glint", false)
	cap.set_shader_parameter("body", 0.55)
	_fx = HeadFx.new()
	_root.add_child(_fx)
	_fx.setup(self, _head, whole, _broken_mesh(9 if low else 20, not low), _cap_mesh(9 if low else 20, not low), _head_mats, cap, UNIT)
	_fx.boomed.connect(boomed.emit)
	_organ(_liver, gall, Vector3(-0.18, -0.86, 0.16), green, _gall_mats, 99.0, 0.85)
	_bounds = {"liver": Vector2(-0.70, 0.75), "head": Vector2(-1.0, 1.0)}
	_apply()

func _organ(on: Node3D, mesh: ArrayMesh, at: Vector3, cols: Array, mats: Array[ShaderMaterial], seam: float, body: float) -> void:
	var codes: Array = [SOLID] if style < 3 else [LIQUID, GLASS]
	if style == 3 and seam > 50.0 and body > 0.8:
		codes = [SOLID]   # the gall bladder stays solid
	for code: String in codes:
		var own := code
		if style == 3 and not is_same(mats, _head_mats):   # the liver's own versions can wobble
			own = Funk.code(Funk.LIQUID if code == LIQUID else (Funk.GLASS if code == GLASS else Funk.SOLID))
		var m := _material(own, cols[0], cols[1], cols[2])
		if own != code:
			_funk.bends(m)
		m.set_shader_parameter("seam", seam)
		m.set_shader_parameter("glint", code == SOLID and mats == _liver_mats)   # a dot on the head reads as an eye
		m.set_shader_parameter("bubbles", mats == _liver_mats)
		if code == SOLID:
			m.set_shader_parameter("dithered", style == 2)
		if code == GLASS:
			m.set_shader_parameter("body", body)
			if mats == _liver_mats:
				m.set_shader_parameter("base", Color(0.55, 0.14, 0.13))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = m
		mi.position = at
		on.add_child(mi)
		mats.append(m)

func _material(code: String, base: Color, fill: Color, line: Color) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code % COMMON
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("fill", fill)
	m.set_shader_parameter("line", line)
	return m

# pixels from the left edge -> world x
func _at(x: float) -> float:
	return (x - SIZE.x / 2.0) * UNIT

func _touch() -> void:
	if not _dirty:
		_dirty = true
		_apply_dirty.call_deferred()

func _apply_dirty() -> void:
	if _dirty:
		_apply()

func _apply() -> void:
	_dirty = false
	if _liver == null:
		return
	var a := spin / SWAY * TAU
	_liver.basis = Basis(Vector3.BACK, 0.10 * sin(a)) * Basis(Vector3.UP, LIVER_YAW + 0.16 * sin(a - 0.8))
	_fx.stand(HEAD_YAW + HEAD_SWING * sin(a), 0.07 * sin(a - 0.5), stress, spin)
	_box.set_state(fun, spin, Vector3(_at(BOX_X), -1.02, 0))
	_set_level(_liver_mats, drunk, _funk.update(drunk, spin, _bounds["liver"]) + Vector2.ONE * _liver.position.y)
	_set_level(_head_mats, 56.0 if _fx.drained else danger, _bounds["head"])
	_pro_line()
	for m in _gall_mats:
		m.set_shader_parameter("level", -9.0)

func _set_level(mats: Array[ShaderMaterial], v: float, range_y: Vector2) -> void:
	var level := -9.0 if v < 0.5 else lerpf(range_y.x, range_y.y, clampf(v / 100.0, 0.0, 1.0))
	if v >= 99.5:
		level = 9.0
	for m in mats:
		m.set_shader_parameter("level", level)
		m.set_shader_parameter("t", spin)

# The line is drawn over the finished picture, so it stays straight and sharp whatever the liver does.
func _pro_line() -> void:
	var y := lerpf(_bounds["liver"].x, _bounds["liver"].y, need / 100.0) + _liver.position.y
	var p := deg_to_rad(PITCH)
	var row := VIEW.y - SIZE.y / 2.0 - (y * cos(p) - LINE_Z * sin(p)) / UNIT
	_ink.set_shader_parameter("need_row", int(row) if need > 0.0 else -9)
	_ink.set_shader_parameter("need_x", LINE_X)
	_ink.set_shader_parameter("need_col", Color(1.0, 0.1, 0.05) if sober and fposmod(spin, 0.36) < 0.2 else Color.WHITE)

# how far the head's surface is from its axis at model height y towards angle a (drips run down it)
func head_radius(y: float, a: float) -> float:
	for i in range(1, HEAD.size()):
		if y <= float(HEAD[i][0]):
			var k := clampf((y - float(HEAD[i - 1][0])) / (float(HEAD[i][0]) - float(HEAD[i - 1][0])), 0.0, 1.0)
			var w := lerpf(HEAD[i - 1][1], HEAD[i][1], k)
			var d := lerpf(HEAD[i - 1][2], HEAD[i][2], k) if cos(a) > 0.0 else -lerpf(HEAD[i - 1][3], HEAD[i][3], k)
			return 1.0 / sqrt(pow(sin(a) / w, 2.0) + pow(cos(a) / d, 2.0))
	return 0.1

# a ring of the head at height y, `sides` points, raised by up[j]
func _head_ring(row_y: float, sides: int, up: float, jag: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for j in sides:
		var a := TAU * j / sides
		var y := row_y + up + (jag if j % 2 == 0 else -jag * 0.4) * (1.0 + 0.5 * sin(j * 4.7))
		var r := head_radius(minf(y, 1.93), a)
		ring.append(Vector3(sin(a) * r, y, cos(a) * r))
	return ring

# the head with its top broken off: open, jagged
func _broken_mesh(sides: int, smooth: bool) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for row: Array in _stations(HEAD, HEAD_LOW):
		if float(row[0]) > 1.3:
			break
		rings.append(_head_ring(row[0], sides, 0.0, 0.0))
	rings.append(_head_ring(HeadFx.RIM, sides, 0.0, 0.25))
	return _loft(rings, smooth, false, false)

func _cap_mesh(sides: int, smooth: bool) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = [_head_ring(HeadFx.RIM, sides, 0.0, 0.25)]
	for y: float in [1.72, 1.88, 1.99]:
		rings.append(_head_ring(y, sides, 0.0, 0.0))
	return _loft(rings, smooth, false)

# The rows of a table: the chunky model takes only some; the smooth one gets a row in between each (Catmull-Rom).
func _stations(table: Array, few: Array) -> Array:
	var out := []
	if style == 1:
		for i: int in few:
			out.append(table[i])
		return out
	for i in table.size():
		out.append(table[i])
		if i == table.size() - 1:
			break
		var mid := []
		for k in 4:
			var p0: float = table[maxi(i - 1, 0)][k]
			var p3: float = table[mini(i + 2, table.size() - 1)][k]
			mid.append((9.0 * (float(table[i][k]) + float(table[i + 1][k])) - p0 - p3) / 16.0)
		out.append(mid)
	return out

func _pow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)

# rows: y, half width, front, back
func _loft_y(rows: Array, sides: int, e: float, smooth: bool) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for r: Array in rows:
		var ring := PackedVector3Array()
		for j in sides:
			var a := TAU * j / sides
			var c := cos(a)
			ring.append(Vector3(float(r[1]) * _pow(sin(a), e), r[0], _pow(c, e) * (float(r[2]) if c > 0.0 else -float(r[3]))))
		rings.append(ring)
	return _loft(rings, smooth, false)

# rows: x, top, bottom, depth
func _loft_x(rows: Array, sides: int, e: float, smooth: bool, liver := false) -> ArrayMesh:
	var rings: Array[PackedVector3Array] = []
	for r: Array in rows:
		var ring := PackedVector3Array()
		var mid := (float(r[1]) + float(r[2])) / 2.0
		var half := (float(r[1]) - float(r[2])) / 2.0
		for j in sides:
			var a := TAU * j / sides
			var z := float(r[3]) * _pow(sin(a), e)
			if liver:
				z *= 0.83 * (1.0 - 0.55 * maxf(-cos(a), 0.0))
				z += 0.98 * pow(clampf((float(r[0]) + 0.3) / 1.48, 0.0, 1.0), 2.0) - 0.18
			ring.append(Vector3(r[0], mid + half * _pow(cos(a), e), z))
		rings.append(ring)
	return _loft(rings, smooth, true)

func _loft(rings: Array[PackedVector3Array], smooth: bool, flip: bool, closed_top := true) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0 if smooth else -1)
	var n := rings[0].size()
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		for v: Vector3 in ([a, c, b] if flip else [a, b, c]):
			st.add_vertex(v)
	for i in rings.size() - 1:
		for j in n:
			var k := (j + 1) % n
			tri.call(rings[i][j], rings[i + 1][j], rings[i + 1][k])
			tri.call(rings[i][j], rings[i + 1][k], rings[i][k])
	for end: int in ([0, rings.size() - 1] if closed_top else [0]):
		var mid := Vector3.ZERO
		for v in rings[end]:
			mid += v / n
		for j in n:
			var k := (j + 1) % n
			if end == 0:
				tri.call(mid, rings[end][j], rings[end][k])
			else:
				tri.call(mid, rings[end][k], rings[end][j])
	st.index()
	st.generate_normals()
	return st.commit()
