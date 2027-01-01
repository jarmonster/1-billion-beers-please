# Party module: the aura made visible (party.aura, nothing named, no meter). A radiant golden mist of good energy:
# nearly white-gold on the skin of the hands and forearms, amber further out, thinning into drifting wisps that curl
# upwards, with no edge anywhere. Small sparkles rise from it and, high up, a cream shimmer in the lower corners and a
# soft light on whatever is close. A gain (aura_up) is a short swell with a gentle bell chime.
# The glow is good news only: nothing fast, nothing dark, nothing solid. Below zero the hands stink instead: stink/fart_clouds.gd.
# Never both: `level` has to pass zero, and what is left of the gold goes first.
extends Node

const Stink = preload("res://scripts/party/stink/fart_clouds.gd")

const FROM := 12.0                 # aura where the glow starts (noticeable from about 15-20)
const BREATH := 0.25               # Hz
const REACH := Vector2(18.0, 48.0)   # how far the mist gets from the arms, pixels of 320x240, faintest .. full
const MIST := Vector2(0.42, 1.0)    # its opacity right beside the skin
const RIM := Vector2(0.18, 0.7)
const LIGHT_FROM := 0.45           # share of the way to 100 where the light and the corner shimmer begin
const LIGHT := 0.4
const SPARKS := Vector2(0.6, 8.0)  # per second
const CHIME_GAP := 1.2             # s at least between chimes
const CHIME_DB := Vector2(-36.0, -17.0)   # gain of 3 .. 15
const AMBER := Color(1.0, 0.60, 0.02)
const GOLD := Color(1.0, 0.80, 0.14)
const CREAM := Color(1.0, 0.92, 0.56)
const WHITE := Color(1.0, 0.98, 0.86)

# The edge of the skin itself lights up. Snaps and squashes depth like psx_viewmodel.gdshader, so it sits exactly on the arms.
const RIM_CODE := "shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_back, blend_mix;
uniform vec4 inner : source_color;
uniform vec4 outer : source_color;
uniform float k = 0.0;
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) {
		clip.xy = round(clip.xy / clip.w * vec2(160.0, 120.0)) / vec2(160.0, 120.0) * clip.w;
	}
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
}
void fragment() {
	float e = 1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = mix(inner.rgb, outer.rgb, e * e);
	ALPHA = k * smoothstep(0.3, 1.0, e);
}"
# The mist: one quad over the screen. The arms are the only thing at depth > 0.9 (the viewmodel shaders), so the depth
# buffer is their mask for free; how much of it lies around a pixel is the glow there. The taps are turned per pixel by
# an ordered dither, and looked up through rising noise so the outer part drifts and curls.
const MIST_CODE := "shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled, blend_premul_alpha;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec4 far_col : source_color;
uniform vec4 mid_col : source_color;
uniform vec4 near_col : source_color;
uniform vec4 seg_l;   // each forearm and hand on screen (from, to), as a share of the picture
uniform vec4 seg_r;
uniform float k = 0.0;
uniform float reach = 30.0;
uniform float t = 0.0;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
float seg_dist(vec2 p, vec4 s, vec2 size) {
	vec2 a = s.xy * size;
	vec2 ab = s.zw * size - a;
	return length(p - a - ab * clamp(dot(p - a, ab) / max(dot(ab, ab), 0.001), 0.0, 1.0));
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
void fragment() {
	vec2 p = floor(SCREEN_UV * VIEWPORT_SIZE) + 0.5;
	float away = min(seg_dist(p, seg_l, VIEWPORT_SIZE), seg_dist(p, seg_r, VIEWPORT_SIZE));
	float room = reach * 1.6 + 22.0;
	if (away > room) {
		discard;
	}
	vec2 c = mod(floor(p), 4.0);
	vec2 lo = mod(c, 2.0);
	vec2 hi = floor(c / 2.0);
	float dither = (4.0 * mod(2.0 * lo.x + 3.0 * lo.y, 4.0) + mod(2.0 * hi.x + 3.0 * hi.y, 4.0) + 0.5) / 16.0;
	vec2 q = p * vec2(0.075, 0.05) + vec2(0.0, t * 0.55);   // the noise rises
	vec2 curl = vec2(noise(q), noise(q + vec2(19.3, 7.7))) - 0.5;
	float wisp = noise(q * 1.9 + curl * 2.5 + vec2(0.0, t * 0.35));
	float sum = 0.0;
	for (int i = 0; i < 32; i++) {
		float f = (float(i) + dither) / 32.0;
		float a = float(i) * 2.39996 + dither * 6.2832;
		vec2 off = vec2(cos(a), sin(a)) * reach * pow(f, 1.3);
		off += (curl * 22.0 + vec2(0.0, reach * 0.45)) * f;   // looking lower down: the mist stands up from the arms
		sum += step(0.9, texture(depth_tex, (p + off) / VIEWPORT_SIZE).r);
	}
	float g = clamp(sum / 32.0 * 2.1, 0.0, 1.0);
	g *= mix(0.35 + 1.3 * wisp, 1.0, smoothstep(0.1, 0.75, g));   // solid light at the skin, wisps further out
	g = clamp(g, 0.0, 1.0);
	float alpha = k * pow(g, 0.9) * smoothstep(room, room * 0.6, away);
	vec3 col = mix(far_col.rgb, mid_col.rgb, smoothstep(0.1, 0.5, g));
	col = mix(col, near_col.rgb, smoothstep(0.6, 1.0, g));
	if (texture(depth_tex, SCREEN_UV).r > 0.9) {
		alpha *= 0.1;   // the skin keeps its own colour; its edge is lit by the rim
	}
	alpha = floor(alpha * 48.0 + dither) / 48.0;
	ALPHA = alpha * 0.65;   // covers less than it adds: it stays luminous over dark walls too
	ALBEDO = col * alpha;
}"
const CORNERS := "shader_type canvas_item;
render_mode blend_mix;
uniform float k = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 size = round(1.0 / SCREEN_PIXEL_SIZE);
	vec2 px = floor(UV * size);
	vec2 q = vec2(min(px.x, size.x - px.x) / 120.0, (size.y - px.y) / 100.0);
	float a = pow(max(1.0 - length(q), 0.0), 1.6);
	a *= 0.85 + 0.15 * sin(px.y * 0.09 + t * 1.3 + sin(px.x * 0.05 + t * 0.7) * 2.0);   // slow ripple
	vec2 c = mod(px, 2.0);
	float dither = (c.x * 2.0 + c.y * 3.0 - c.x * c.y * 4.0 + 0.5) / 4.0;
	a = floor(a * k * 48.0 + dither) / 48.0;
	COLOR = vec4(1.0, 0.8, 0.2, a);
}"

static var _bell: AudioStreamWAV

var party: Node
var level := 0.0       # the aura as shown, -100..100: follows party.aura gently
var fake: Variant = null   # an aura to look like without having it (show_value)
var swell := 0.0       # 0..1 the flash of a gain, eased
var sparks: Array[Dictionary] = []   # {p, v, age, life, col, phase}
var _burst := 0.0      # what the swell is heading for
var _t := 0.0
var _due := 0.0        # sparkles owed
var _extra := 0        # sparkles of a gain, still to come out
var _chimed := -10.0
var _rim: ShaderMaterial
var _mist: ShaderMaterial
var _quad: MeshInstance3D
var _rim_only: ShaderMaterial   # for the phone hand: a see-through picture would show the halo as a dark fringe
var _layer: CanvasLayer
var _corner: ShaderMaterial
var _draw: Control
var _light: OmniLight3D
var _chime: AudioStreamPlayer
var _stink: Node3D

func setup(p: Node) -> void:
	party = p
	_rim = _skin_pass()
	_rim_only = _skin_pass()
	_mist = ShaderMaterial.new()
	_mist.shader = shader(MIST_CODE)
	_mist.set_shader_parameter("far_col", AMBER)
	_mist.set_shader_parameter("mid_col", GOLD)
	_mist.set_shader_parameter("near_col", WHITE)
	_mist.render_priority = 100   # over the other see-through things of the room
	_quad = MeshInstance3D.new()
	_quad.mesh = QuadMesh.new()
	(_quad.mesh as QuadMesh).size = Vector2(2.0, 2.0)
	_quad.material_override = _mist
	_quad.extra_cull_margin = 16384.0
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quad.visible = false
	add_child(_quad)
	_layer = CanvasLayer.new()
	_layer.layer = 11   # over the drunk effect (10), under the stress edges (15), the HUD (20) and the minigames (50)
	_layer.visible = false
	add_child(_layer)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	_corner = ShaderMaterial.new()
	_corner.shader = shader(CORNERS)
	r.material = _corner
	_layer.add_child(r)
	_draw = Control.new()
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.draw.connect(_paint)
	_layer.add_child(_draw)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.80, 0.32)
	_light.omni_range = 3.0
	_light.omni_attenuation = 1.3
	_light.light_specular = 0.0
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)
	_chime = AudioStreamPlayer.new()
	_chime.stream = bell()
	add_child(_chime)
	_stink = Stink.new()
	add_child(_stink)
	_stink.setup()
	party.aura_up.connect(_gain)

static var _shaders := {}

# One shader per code, kept (warm_up.gd has it compiled while the house loads).
static func shader(code: String) -> Shader:
	if not _shaders.has(code):
		var s := Shader.new()
		s.code = code
		_shaders[code] = s
	return _shaders[code]

func _skin_pass() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(RIM_CODE)
	m.set_shader_parameter("inner", AMBER)
	m.set_shader_parameter("outer", WHITE)
	return m

func _gain(amount: float) -> void:
	if party.stage in ["intro", "ending"] or party.aura < 0.0:
		return
	var size := clampf(amount / 15.0, 0.0, 1.0)
	_burst = maxf(_burst, size)
	_extra = mini(_extra + roundi(amount * 0.8), 16)
	if _t - _chimed >= CHIME_GAP:
		_chimed = _t
		_chime.volume_db = lerpf(CHIME_DB.x, CHIME_DB.y, clampf((amount - 3.0) / 12.0, 0.0, 1.0))
		_chime.play()

# tutorial/show_states.gd: look like `v` aura; null: the truth again, at once.
func show_value(v: Variant) -> void:
	if v == null and fake != null:
		level = party.aura
		swell = 0.0
		_burst = 0.0
		sparks.clear()
	fake = v

# 0 at FROM .. 1 at 100 aura.
func _share() -> float:
	return clampf((level - FROM) / (100.0 - FROM), 0.0, 1.0)

func _shown(player: Node) -> bool:
	if player == null or player.arms == null or not player.arms.is_visible_in_tree() or not player.cam.current:
		return false
	if party.stage in ["intro", "ending", "blackout"]:
		return false
	var jobs := get_tree().get_first_node_in_group("jobs")
	return jobs == null or not jobs.busy or jobs.current == null or jobs.current.overlay

func _process(dt: float) -> void:
	_t += dt
	var target: float = party.aura if fake == null else float(fake)
	var back := absf(target) < absf(level) and target * level >= 0.0   # fades more slowly than it comes
	var next := lerpf(level, target, 1.0 - exp(-(4.0 if fake != null else (0.5 if back else 1.6)) * dt))
	if target < 0.0:
		_burst = 0.0
		_extra = 0
	if next < 0.0 and level >= 0.0 and (swell > 0.01 or not sparks.is_empty()):   # the last of the gold goes first
		next = 0.0
	level = next
	var player := Net.who()
	var shown := _shown(player)
	if shown and level >= 0.0:   # a gain made out of sight, or while they stink, is shown when the hands are back
		swell = lerpf(swell, _burst, 1.0 - exp(-7.0 * dt))
		_burst = move_toward(_burst, 0.0, dt / 1.4)
	var x := _share()
	var on := smoothstep(FROM, FROM + 6.0, level)
	var glowing := on > 0.0 or swell > 0.01
	var stinks := level < 0.0 and shown
	_stink.level = maxf(-level, 0.0) / 100.0
	if player != null:
		var over: ShaderMaterial = _rim if glowing else null
		for m: ShaderMaterial in player.skin_mats:
			m.next_pass = over
		player.ph_skin.next_pass = _rim_only if glowing else over
		for mi: MeshInstance3D in player._lean_far:
			if stinks:
				mi.material_override.next_pass = null
	if stinks:
		_stink.show_it(player, dt)
	else:
		_stink.hide_it()
	_layer.visible = shown and (glowing or not sparks.is_empty())
	var high := clampf((x - LIGHT_FROM) / (1.0 - LIGHT_FROM), 0.0, 1.0)
	var breath := sin(TAU * BREATH * _t)
	var wave := 0.86 + 0.14 * breath
	_light.visible = shown and (high > 0.0 or swell > 0.01)
	_quad.visible = shown and glowing
	if not shown:
		sparks.clear()
		return
	var cam: Camera3D = player.cam
	_mist.set_shader_parameter("seg_l", _arm_line(cam, player.arm_l))
	_mist.set_shader_parameter("seg_r", _arm_line(cam, player.arm_r))
	_mist.set_shader_parameter("k", (lerpf(MIST.x, MIST.y, x) * on + 0.25 * swell) * wave)
	_mist.set_shader_parameter("reach", (lerpf(REACH.x, REACH.y, x) + 8.0 * swell) * (0.95 + 0.05 * breath))
	_mist.set_shader_parameter("t", _t)
	for m: ShaderMaterial in [_rim, _rim_only]:
		m.set_shader_parameter("k", (lerpf(RIM.x, RIM.y, x) * on + 0.3 * swell) * wave)
	_corner.set_shader_parameter("k", (0.24 * high + 0.08 * swell) * wave)
	_corner.set_shader_parameter("t", _t)
	_light.global_position = cam.global_transform * Vector3(0.0, 0.2, -1.4)   # beyond the hands: it must not wash them out
	_light.light_energy = LIGHT * high * wave + 0.25 * swell
	_sparkle(player, dt, x, on)
	_draw.queue_redraw()

# Elbow end and finger tips of an arm on screen, as a share of the picture (far off it when behind the camera).
func _arm_line(cam: Camera3D, arm: Node3D) -> Vector4:
	var size := cam.get_viewport().get_visible_rect().size
	var ends: Array[Vector2] = []
	for z: float in [0.3, -0.13]:
		var at := arm.global_transform * Vector3(0.0, 0.0, z)
		if (cam.global_transform.affine_inverse() * at).z > -0.06:   # the elbow can be behind the lens
			at = cam.global_transform * ((cam.global_transform.affine_inverse() * at) * Vector3(1, 1, 0) + Vector3(0, 0, -0.06))
		ends.append(Settings.on_frame(cam.unproject_position(at), 11) / size)
	return Vector4(ends[0].x, ends[0].y, ends[1].x, ends[1].y)

func _sparkle(player: Node, dt: float, x: float, on: float) -> void:
	for i in range(sparks.size() - 1, -1, -1):
		var s := sparks[i]
		s.age += dt * (4.0 if (party.aura if fake == null else float(fake)) < 0.0 else 1.0)
		s.p += s.v * dt
		if s.age >= s.life:
			sparks.remove_at(i)
	_due += dt * lerpf(SPARKS.x, SPARKS.y, x * x) * on
	if _extra > 0 and level >= 0.0:   # over half a second or so, not all at once
		var n := mini(_extra, ceili(dt * 24.0))
		_extra -= n
		_due += n
	while _due >= 1.0:
		_due -= 1.0
		var arm: Node3D = player.arm_r if randf() < 0.5 else player.arm_l
		var at := arm.global_transform * Vector3(randf_range(-0.07, 0.07), randf_range(-0.01, 0.04), randf_range(-0.13, 0.2))
		var cam: Camera3D = player.cam
		if cam.is_position_behind(at):
			continue
		var p := Settings.on_frame(cam.unproject_position(at), 11)
		if p.y > Settings.picture(11).size.y + 10.0 or p.x < 0.0 or p.x > Settings.picture(11).size.x:   # that hand is out of view
			continue
		sparks.append({"p": p, "v": Vector2(randf_range(-2.5, 2.5), -randf_range(7.0, 15.0)), "age": 0.0,
			"life": randf_range(1.5, 2.8), "col": [GOLD, WHITE, WHITE, AMBER, CREAM].pick_random(), "phase": randf() * TAU,
			"big": randf() < 0.2 + 0.4 * x})

# Little four-point stars that fade in and out once; no twinkling.
func _paint() -> void:
	for s: Dictionary in sparks:
		var a: float = sin(PI * s.age / s.life)
		var p: Vector2 = (s.p + Vector2(sin(s.age * 2.2 + s.phase) * 2.0, 0.0)).floor()
		var c: Color = s.col
		var core := 2.0 if s.big and a > 0.5 else 1.0
		_draw.draw_rect(Rect2(p, Vector2(core, core)), Color(0.95, 1.0, 0.97, a))
		c.a = 0.75 * a
		var reach := 2 if s.big and a > 0.7 else 1
		var far := core - 1.0   # the arms of the star start outside the core
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			for i in range(1, reach + 1):
				_draw.draw_rect(Rect2(p + d * i + d.max(Vector2.ZERO) * far, Vector2.ONE), c)
				c.a *= 0.8

# A soft bell chord going up (E major), generated once.
static func bell() -> AudioStreamWAV:
	if _bell != null:
		return _bell
	const RATE := 22050
	var b := PackedByteArray()
	b.resize(int(RATE * 1.3) * 2)
	var notes := [659.26, 830.61, 987.77, 1318.51]
	for i in b.size() / 2:
		var t := i / float(RATE)
		var v := 0.0
		for n in notes.size():
			var u: float = t - 0.07 * n
			if u <= 0.0:
				continue
			var f: float = notes[n]
			v += (sin(TAU * f * u) + 0.18 * sin(TAU * f * 2.0 * u) * exp(-u * 6.0)) * minf(u / 0.008, 1.0) * exp(-u * 4.2)
		v *= 0.22 * minf((1.3 - t) / 0.1, 1.0)
		b.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 30000.0))
	_bell = AudioStreamWAV.new()
	_bell.format = AudioStreamWAV.FORMAT_16_BITS
	_bell.mix_rate = RATE
	_bell.data = b
	return _bell
