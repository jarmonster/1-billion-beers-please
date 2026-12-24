# The liver of organs.gd when it is getting too full: it goes woozy. Nothing below START, first signs right above it, wild from
# WILD on: it swells and wobbles like jelly, sick green rises in the yellow, froth boils over, runs down the glass and spits.
# Everything is a function of the time, nothing is remembered. organs.gd takes its liver shaders from here and calls update().
extends Node3D

const START := 70.0
const WILD := 92.0
const CREAM := Color(1.0, 0.98, 0.72)
const SICK := Color(0.60, 0.66, 0.10)

# bend(): model -> world with the wobble, p in warp() counts from the middle of the liver; back() returns to the model, which
# only turns. f 0 is the plain liver.
const WARP := """
uniform float f = 0.0;
uniform vec2 stretch = vec2(1.0);
vec3 warp(vec3 p) {
	p.xy *= stretch;
	p.x += f * 0.17 * sin(t * 3.1 + p.y * 2.4);
	p.y += f * 0.11 * sin(p.x * 3.4 - t * 6.2) + 0.02 * f;
	// onto neither boombox nor head: the last pixels are squeezed together
	float over = abs(p.x) - 1.05;
	if (over > 0.0) p.x = mix(p.x, sign(p.x) * (1.05 + 0.21 * tanh(over / 0.21)), min(f * 3.0, 1.0));
	return p;
}
vec3 bend(mat4 m, vec3 v) {
	vec3 w = (m * vec4(v, 1.0)).xyz;
	return f > 0.0 ? m[3].xyz + warp(w - m[3].xyz) : w;
}
vec3 back(mat4 m, vec3 v, vec3 w) {
	return f > 0.0 ? transpose(mat3(m)) * (w - m[3].xyz) : v;
}
"""

const LIQUID := """
shader_type spatial;
render_mode unshaded, cull_disabled;
%s
uniform vec3 low = vec3(0.0);     // lowest y, surface y, how far the green has risen
void vertex() {
	vec3 v = VERTEX - NORMAL * 0.035;
	wpos = bend(MODEL_MATRIX, v);
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
	lpos = wpos - MODEL_MATRIX[3].xyz;
	VERTEX = back(MODEL_MATRIX, v, wpos);
}
void fragment() {
	float slosh = 1.0 + f * 1.6;
	float surf = level + (sin(lpos.x * 4.5 + t * 4.0) * 0.06 + lpos.x * sin(t * 2.3) * 0.1) * slosh;
	if (wpos.y > surf) discard;
	bool lit = dot(normalize(wnorm), L) > 0.15;
	vec3 c = fill * (lit ? 1.1 : 0.6);
	vec2 cell = floor(vec2(wpos.x, wpos.y - t * 0.35) / 0.1);
	if (bubbles && fract(sin(dot(cell, vec2(12.99, 78.23))) * 43758.5) > 0.965) c = line;
	if (!FRONT_FACING) c = mix(fill, line, 0.3);
	if (f > 0.0 && dot(wnorm, vec3(0.0, 0.17, 0.98)) < 0.0) {   // the outside (its normals point inwards), not the surface seen from above
		float edge = mix(low.x, low.y, low.z) + 0.10 * sin(lpos.x * 6.0 - t * 2.6);
		if (wpos.y < edge) c = vec3(0.07, 0.16, 0.005);
		else if (wpos.y < edge + 0.11) c = vec3(0.24, 0.36, 0.01);
		// fat bubbles on their way up
		vec2 q = vec2(lpos.x, wpos.y - t * 0.5) / 0.3;
		vec2 id = floor(q);
		float dice = fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.5);
		if (dice < f * 0.42 && length(fract(q) - vec2(0.35 + dice * 0.6, 0.5)) < 0.27) c = wpos.y < edge ? vec3(0.24, 0.36, 0.01) : line;
	}
	if (surf - wpos.y < 0.07) c = line;
	ALBEDO = c;
}
"""

const GLASS := """
shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never;
%s
uniform float body = 0.35;
void vertex() {
	lpos = VERTEX;
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
	VERTEX = back(MODEL_MATRIX, VERTEX, bend(MODEL_MATRIX, VERTEX));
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

const SOLID := """
shader_type spatial;
render_mode unshaded, cull_back;
%s
varying flat vec3 facet;
void vertex() {
	wpos = bend(MODEL_MATRIX, VERTEX);
	wnorm = mat3(MODEL_MATRIX) * NORMAL;
	facet = NORMAL;
	VERTEX = back(MODEL_MATRIX, VERTEX, wpos);
}
void fragment() {
	vec3 n = normalize(wnorm);
	float d = dot(n, L);
	float shade = d > 0.6 ? 1.3 : (d > 0.1 ? 0.75 : 0.3);
	shade *= 0.72 + 0.56 * fract(sin(dot(floor(facet * 40.0 + 0.5), vec3(12.99, 78.23, 37.72))) * 43758.5);
	ALBEDO = base * shade;
}
"""

var f := 0.0

var _organs: Object
var _liver: Node3D
var _px: float
var _mats: Array[ShaderMaterial] = []   # everything that bends
var _balls: Array[MeshInstance3D] = []
var _ball := SphereMesh.new()
var _stretch := Vector2.ONE
var _t := 0.0

func setup(organs: Object, liver: Node3D, px: float) -> void:
	_organs = organs
	_liver = liver
	_px = px
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 9
	_ball.rings = 5

static func code(which: String) -> String:
	return which.replace("%s", "%s" + WARP)

func bends(m: ShaderMaterial) -> void:
	_mats.append(m)

# v: 0..100, range_y: lowest and highest point of the plain liver. Returns them as it stands now: the fill keeps up with it.
func update(v: float, t: float, range_y: Vector2) -> Vector2:
	_t = t
	var was := f
	f = 0.0 if v <= START else lerpf(0.12, 1.0, pow(clampf((v - START) / (WILD - START), 0.0, 1.0), 0.8))
	if f <= 0.0 and was <= 0.0:
		return range_y
	var beat := sin(t * 5.0)
	_stretch = Vector2(1.0 - 0.07 * beat * f, 1.0 + (0.24 + 0.09 * beat) * f)
	var now := range_y * _stretch.y
	for m in _mats:
		m.set_shader_parameter("f", f)
		m.set_shader_parameter("stretch", _stretch)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("low", Vector3(now.x, lerpf(now.x, now.y, v / 100.0), 0.1 + 0.68 * f) + Vector3(1, 1, 0) * _liver.position.y)
	_froth(smoothstep(WILD - 5.0, WILD + 2.0, v))
	return now

# a point on the upper edge of the liver at model x, as it stands now (world)
func _top(x: float) -> Vector3:
	var row: Array = _organs.LIVER[0]
	for r: Array in _organs.LIVER:
		if float(r[0]) <= x:
			row = r
	var p: Vector3 = _liver.basis * Vector3(x, row[1], 0.98 * pow(clampf((x + 0.3) / 1.48, 0.0, 1.0), 2.0) - 0.18)
	p.x *= _stretch.x   # as in warp()
	p.y *= _stretch.y
	p.x += f * 0.17 * sin(_t * 3.1 + p.y * 2.4)
	p.y += f * 0.11 * sin(p.x * 3.4 - _t * 6.2) + 0.02 * f
	return _liver.position + p

func _put(i: int, at: Vector3, r: float, col: Color, tall := 1.0) -> void:
	if _balls.size() <= i:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col
		var mi := MeshInstance3D.new()
		mi.mesh = _ball
		mi.material_override = m
		add_child(mi)
		_balls.append(mi)
	var b := _balls[i]
	b.visible = r > 0.9
	if b.visible:
		at.x = _liver.position.x + clampf(at.x - _liver.position.x, (r - 22.0) * _px, (23.0 - r) * _px)   # never onto boombox or head
		b.position = at
		b.scale = Vector3(r * _px, r * tall * _px, 0.05)

func _froth(wild: float) -> void:
	var n := 0
	var much := smoothstep(0.3, 1.0, f)
	# the heap on top: green blobs, each with a pale crown
	for i in 6:
		var x: float = [-0.62, -0.95, -0.25, 0.1, 0.45, 0.8][i]
		var r := much * ([6.4, 4.6, 5.4, 4.0, 3.4, 2.6][i] as float) * (0.85 + 0.2 * sin(_t * 4.0 + i * 2.1))
		var at := _top(x) + Vector3(0, r * 0.3 * _px, 0)
		_put(n, Vector3(at.x, at.y, 1.6), r, SICK, 0.9)
		_put(n + 1, Vector3(at.x - r * 0.12 * _px, at.y + r * 0.22 * _px, 1.75), r * 0.74, CREAM, 0.85)
		n += 2
	# it runs down the glass, out of the heap
	for i in 3:
		var age := fposmod(_t * 0.5 + i * 0.37, 1.0)
		var at := _top([-0.85, -0.35, 0.3][i])
		var run := (6.0 + age * 20.0) * wild
		_put(n, Vector3(at.x, at.y - run * 0.5 * _px, 1.62), wild * 2.3 * (1.0 - smoothstep(0.75, 1.0, age)), SICK, maxf(run / 4.6, 1.0))
		n += 1
	# and spits
	for i in 3:
		var age := fposmod(_t * 1.1 + i * 0.35, 1.0)
		var at := _top([-0.6, -0.35, -0.8][i])
		var side: float = [-8.0, 9.0, 1.0][i]
		_put(n, Vector3(at.x + side * age * _px, at.y + (6.0 + 62.0 * age - 62.0 * age * age) * _px, 1.4),
			smoothstep(0.65, 1.0, f) * ([2.6, 2.1, 1.7][i] as float) * (1.0 - smoothstep(0.8, 1.0, age)), SICK if i == 1 else CREAM)
		n += 1
