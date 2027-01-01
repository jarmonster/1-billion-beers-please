# The picture's edges on fire during a hot streak (table_minigame.gd): real fire up both sides, the old demo-scene way, a bit
# deep-fried. A small heat field (SIM, a SubViewport that reads its own last frame) is fed at the bottom, rises, drifts and
# cools; CODE maps heat to a dithered palette, then sharpens, blocks and oversaturates it (FRY), the picture beside it too.
# set_streak(n), off(): burn_base.gd. Other designs the user has seen: docs/designs/combo_edges/.
extends "res://scripts/games/burn_base.gd"

const GRID := Vector2i(160, 120)
const STEP := 1.0 / 30.0
const SIM := """shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D last : hint_screen_texture, filter_linear, repeat_disable;   // r heat, g smoke
uniform float t;
uniform float level;
uniform float flare;
uniform float feed = 1.0;   // 0: the fire is out
uniform float wipe = 0.0;
""" + LIB + """
void fragment() {
	vec2 px = 1.0 / vec2(160.0, 120.0);
	vec2 p = floor(UV / px);
	float up = 119.0 - p.y;
	float side = min(p.x, 159.0 - p.x);
	float dir = p.x < 80.0 ? 1.0 : -1.0;
	// drift: slow swaying gusts, small swirls, a little lean towards the edge higher up
	float gust = (noise(vec2(up * 0.035 - t * 1.1, dir * 5.0)) - 0.5) * 1.5;
	float swirl = (noise(vec2(p.x * 0.11, up * 0.11 - t * 3.2)) - 0.5) * 2.4;
	vec2 from = vec2(p.x + 0.5 + (gust + swirl) * min(up * 0.08, 1.0) + dir * 0.12, p.y + 0.5 + 2.0);
	vec4 a = texture(last, from * px);
	vec4 b = texture(last, (from + vec2(1.0, 0.5)) * px);
	vec4 c = texture(last, (from - vec2(1.0, -0.5)) * px);
	vec2 v = a.rg * 0.6 + (b.rg + c.rg) * 0.2;
	// how tall the fire may stand here (cells): high at the sides, falling away to a low fringe
	float tall = mix(16.0, 125.0, level) * (1.0 + 0.3 * flare);
	float wide = mix(13.0, 22.0, level);
	float h = tall * exp(-pow(side / wide, 1.5)) + mix(0.0, 5.0, level) * smoothstep(90.0, 40.0, side);
	// cold air rises with the flames and tears them into tongues
	float n = noise(vec2(p.x * 0.2 + 3.0, up * 0.07 - t * 4.2)) * 0.6 + noise(vec2(p.x * 0.45, up * 0.16 - t * 9.6)) * 0.4;
	float cool = 2.0 / max(h, 1.0) * (0.1 + 5.5 * n * n * n) + 0.05 * smoothstep(0.62, 0.8, n)
			+ 0.09 * smoothstep(31.0, 42.0, side) * smoothstep(4.0, 24.0, up);   // the ball and the cups stay clear
	float heat = v.r - cool * mix(3.0, 1.0, feed) - 0.002;
	if (up < 3.0) {
		float coal = noise(vec2(p.x * 0.17 + t * dir, t * 3.0)) * 0.7 + noise(vec2(p.x * 0.5 - t * 4.0, t * 8.0)) * 0.3;
		heat = feed * smoothstep(1.0, 9.0, h) * (0.3 + 1.05 * coal + 0.2 * flare);
	}
	float smoke = v.g * 0.965 - 0.004 + (1.0 - feed) * max(v.r - 0.12, 0.0) * 0.16;
	COLOR = vec4(clamp(vec2(heat, smoke), 0.0, 1.0) * (1.0 - wipe), 0.0, 1.0);
}"""
const FRY := 0.5   # how deep-fried, 0 = clean fire
const CODE := """shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D field : filter_linear, repeat_disable;
uniform float level;
uniform float flare;
uniform float glow;    // light of the fire on the picture
uniform float fry;
uniform float t;
""" + LIB + """

vec3 fire(float h) {
	vec3 c = mix(vec3(0.13, 0.01, 0.03), vec3(0.45, 0.03, 0.02), smoothstep(0.05, 0.22, h));
	c = mix(c, vec3(0.85, 0.17, 0.02), smoothstep(0.2, 0.4, h));
	c = mix(c, vec3(1.0, 0.45, 0.04), smoothstep(0.36, 0.55, h));
	c = mix(c, vec3(1.0, 0.76, 0.16), smoothstep(0.55, 0.8, h));
	return mix(c, vec3(1.0, 0.97, 0.72), smoothstep(0.8, 1.02, h));
}

// The fire is 320x240 and stands on the bottom edge; `size` is the whole picture (taller in a split screen pane).
float heat(vec2 p) {
	return texture(field, (p + 0.5) / vec2(320.0, 240.0)).r;
}

vec3 pic(vec2 p, vec2 size) {
	return texture(screen, (clamp(p, vec2(0.0), size - 1.0) + 0.5) / size).rgb;
}

// Lens flare of every fried meme: core, long flat streak, short upright one
float glint(vec2 d, float r) {
	d = abs(d);
	return 1.4 * exp(-dot(d, d) / (r * r * 0.03)) + 0.6 * exp(-length(d) / (r * 0.4))
			+ 1.2 * exp(-d.x / (r * 1.5)) * exp(-d.y * d.y / 1.4) + 0.9 * exp(-d.y / (r * 0.6)) * exp(-d.x * d.x / 1.1);
}

void fragment() {
	vec2 size = round(1.0 / SCREEN_PIXEL_SIZE);
	vec2 at_px = floor(UV * size);   // in the picture
	vec2 p = vec2(at_px.x * 320.0 / size.x, at_px.y - size.y + 240.0);   // in the fire
	float d = bayer(at_px);
	vec2 v = texture(field, (p + 0.5) / vec2(320.0, 240.0)).rg;
	// fried: sharpened much too far, saved as 8x8 JPEG blocks with ringing where the flame has an edge
	vec2 b = floor(p / 8.0);
	vec2 in_b = p - b * 8.0;
	float tick = floor(t * 8.0);
	float around = 0.25 * (heat(p + vec2(5, 0)) + heat(p - vec2(5, 0)) + heat(p + vec2(0, 5)) + heat(p - vec2(0, 5)));
	float mid = heat(b * 8.0 + 3.5);
	float edge = clamp(abs(v.r - mid) * 4.0 + abs(v.r - around) * 6.0, 0.0, 1.0);
	vec2 fq = floor(vec2(hash(b + tick * 0.37), hash(b.yx + 7.7)) * 3.0) + 1.0;
	float ring = cos((2.0 * in_b.x + 1.0) * fq.x * 0.19635) * cos((2.0 * in_b.y + 1.0) * fq.y * 0.19635);
	float raw = v.r;
	v.r = mix(v.r, mid, step(hash(b + tick * 1.7), 0.55) * 0.55 * fry);
	v.r += ((raw - around) * 2.6 + ring * 0.26 * edge) * fry * smoothstep(0.04, 0.2, max(raw, mid));
	v.r = clamp(v.r, 0.0, 1.1);
	// the counter on the left stays readable: the fire is dark behind it
	// (it sits in the 320x240 frame in the middle)
	vec2 at = (at_px - vec2(19.0 + floor((size.x - 320.0) * 0.5), 105.0 + floor((size.y - 240.0) * 0.5))) / vec2(30.0, 24.0);
	float calm = smoothstep(0.5, 1.1, length(at));
	v.r *= mix(0.22, 1.0, calm);
	float steps = mix(18.0, 9.0, fry);
	float h = floor(v.r * steps + d) / steps;
	float a = floor(smoothstep(0.03, mix(0.34, 0.2, fry), v.r) * 5.0 + d) / 5.0;
	vec3 f = fire(h);
	f = clamp((f - 0.5) * (1.0 + 0.5 * fry) + 0.5 + vec3(0.1, -0.02, -0.08) * fry, 0.0, 1.0);
	// the picture beside the fire: lit, and fried along with it
	float side = min(p.x, 319.0 - p.x);
	float lit = glow * exp(-length(vec2(side, (239.0 - p.y) * 0.55)) / mix(45.0, 80.0, level));
	float w = clamp(floor((lit * 1.7 - 0.12 + (hash(b + 3.1) - 0.5) * 0.12) * 8.0) / 8.0, 0.0, 1.0) * fry * calm;
	lit = floor(lit * 14.0 + d) / 14.0 * 0.45;
	float split = floor(1.0 + 3.0 * w + 2.0 * flare * fry) * (p.x < 160.0 ? 1.0 : -1.0);
	vec3 c = vec3(pic(at_px + vec2(split, 0.0), size).r, pic(at_px, size).g, pic(at_px - vec2(split, 0.0), size).b);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = vec3(l) + (c - l) * (1.0 + 2.6 * w);
	c = (c - 0.35) * (1.0 + 1.3 * w) + 0.35 + (ring * 0.14 + (hash(b + tick) - 0.5) * 0.12) * w;
	c = mix(pic(at_px, size), floor(clamp(c, 0.0, 1.0) * 10.0 + 0.5) / 10.0, step(0.01, w));
	c = mix(c, vec3(1.0, 0.33, 0.06), lit);
	float s = floor(smoothstep(0.03, 0.5, v.g) * 5.0 + d) / 5.0 * 0.7;
	c = mix(c, vec3(0.33, 0.3, 0.31), s);
	// colours that slipped apart along the flame's edge
	float slip = heat(p + vec2(3.0 * sign(split), 0.0)) - heat(p - vec2(3.0 * sign(split), 0.0));
	f = clamp(f + vec3(slip, -slip * 0.3, -slip * 1.4) * 1.6 * fry, 0.0, 1.0);
	c = mix(c, f, a);
	if (flare > 0.0 && fry > 0.0) {
		float g = glint(p - vec2(30.0, 196.0), 30.0 * flare * fry + 0.01) + glint(p - vec2(284.0, 210.0), 40.0 * flare * fry + 0.01);
		g = floor(min(g * min(flare * 1.6, 1.0), 1.2) * 6.0 + d * 0.5) / 6.0;
		c = 1.0 - (1.0 - c) * (1.0 - mix(vec3(1.0, 0.55, 0.15), vec3(1.0), clamp(g, 0.0, 1.0)) * clamp(g, 0.0, 1.0));
	}
	COLOR = vec4(c, 1.0);
}"""

static var _sh: Shader
static var _sim_sh: Shader

var _vp := SubViewport.new()
var _sim := ShaderMaterial.new()
var _acc := 0.0
var _wipe := true
var _sparks := 0.0

static func shaders() -> Array[Shader]:   # kept (warm_up.gd has them compiled while the house loads)
	return [shader(), _sim_sh]

static func shader() -> Shader:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = CODE
		_sim_sh = Shader.new()
		_sim_sh.code = SIM
	return _sh

func _init() -> void:
	super._init()
	mat.shader = shader()
	mat.set_shader_parameter("fry", FRY)
	_sim.shader = _sim_sh
	_vp.size = GRID
	_vp.disable_3d = true
	_vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var r := ColorRect.new()
	r.size = GRID
	r.material = _sim
	_vp.add_child(r)
	add_child(_vp)

func _ready() -> void:
	mat.set_shader_parameter("field", _vp.get_texture())

func _out_time() -> float:
	return 1.1

func _lit() -> void:
	_wipe = true

func _hit(n: int) -> void:
	for i in 4 + n * 2:
		_spark(1.5)

func _spark(k: float) -> void:
	var left := randf() < 0.5
	var x := absf(randfn(0.0, 14.0 + 16.0 * level))
	var h := (30.0 + 100.0 * level) * exp(-x / 40.0) * randf_range(0.3, 1.0)
	spawn(SPARK, Vector2(x if left else 319.0 - x, 238.0 - h), Vector2(randf_range(-6.0, 16.0) * (1.0 if left else -1.0),
		-randf_range(45.0, 85.0) * k), randf_range(0.5, 1.2), 2 if randf() < 0.2 else 1)

func _update(dt: float) -> void:
	var burning := out < 0.0
	if burning:
		_sparks += dt * (1.0 + 26.0 * level * level)
		while _sparks > 1.0:
			_sparks -= 1.0
			_spark(1.0)
	for m: ShaderMaterial in [mat, _sim]:
		m.set_shader_parameter("level", level)
		m.set_shader_parameter("flare", flare)
	var flicker := 0.85 + 0.15 * sin(time * 23.0) * sin(time * 9.1)
	mat.set_shader_parameter("t", fmod(time, 600.0))
	mat.set_shader_parameter("glow", (0.35 + 0.45 * level + 0.3 * flare) * flicker if burning else maxf(0.6 - out * 1.6, 0.0))
	_acc = minf(_acc + dt, STEP * 2.0)
	if _acc < STEP - 0.001:
		return
	_acc -= STEP
	_sim.set_shader_parameter("t", fmod(time, 600.0))
	_sim.set_shader_parameter("feed", 1.0 if burning else 0.0)
	_sim.set_shader_parameter("wipe", 1.0 if _wipe else 0.0)
	_wipe = false
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
