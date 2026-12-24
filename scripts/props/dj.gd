# Catalogue module "dj": the DJ set (booth, mixer, receiver, PA towers, subs), its stage (riser, LED wall, truss),
# the dance floor, LED strip, PC monitor.
# "Club" parts (LED wall, booth front, dance floor, LED trims) share two palette colours and the beat clock through
# club_sync(), which interior/party_room.gd calls every frame; without it they show a still image.
# The small gear LEDs use unlit shaders driven by TIME; props/led_pulse.gd runs the led_strip's omni light.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Pulse = preload("res://scripts/props/led_pulse.gd")

const BLACK := Color(0.07, 0.07, 0.08)
# Gear greys for the (light) stucco texture: dark, but never a black hole under the party lights
const CAB := Color(0.075, 0.077, 0.088)
const BAFFLE := Color(0.035, 0.036, 0.042)
const CONE := Color(0.13, 0.13, 0.145)
const EDGE := Color(0.36, 0.37, 0.4)

const ITEMS := {
	"dj_table": {"name": "DJ table", "size": Vector3(3.2, 0.95, 0.8), "colorable": true, "color": Color(0.1, 0.1, 0.12), "solid": true},
	"dj_mixer": {"name": "DJ mixer / controller", "size": Vector3(0.9, 0.1, 0.45), "colorable": false, "color": Color(0.12, 0.12, 0.14), "solid": false},
	"dj_receiver": {"name": "DJ receiver (amp)", "size": Vector3(0.5, 0.2, 0.38), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": true},
	"dj_speaker": {"name": "PA speaker tower", "size": Vector3(0.62, 1.5, 0.55), "colorable": false, "color": Color(0.08, 0.08, 0.09), "solid": true},
	"dj_subwoofer": {"name": "Subwoofer", "size": Vector3(0.85, 0.85, 0.8), "colorable": false, "color": Color(0.08, 0.08, 0.09), "solid": true},
	"dj_stage": {"name": "DJ riser", "size": Vector3(6.3, 0.3, 2.05), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": true},
	"led_wall": {"name": "LED wall", "size": Vector3(5.2, 3.35, 0.14), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": true},
	"truss_gate": {"name": "Lighting truss", "size": Vector3(6.22, 3.8, 0.22), "colorable": false, "color": Color(0.6, 0.6, 0.63), "solid": true},
	"dance_floor": {"name": "Dance floor", "size": Vector3(7.0, 0.02, 4.0), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": false},
	"led_strip": {"name": "LED strip", "size": Vector3(2.0, 0.08, 0.05), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 2.0},
	"pc_monitor": {"name": "PC monitor", "size": Vector3(0.56, 0.44, 0.2), "colorable": false, "color": Color(0.1, 0.1, 0.11), "solid": false},
}

# ---------- shaders (unlit, TIME driven) ----------

const GLOW_SH := "shader_type spatial;
render_mode unshaded;
uniform vec3 col : source_color = vec3(1.0);
uniform float speed = 2.0;
uniform float depth = 0.4;
varying float ph;
void vertex() { ph = dot(MODEL_MATRIX[3].xyz, vec3(3.1, 5.3, 4.7)); }
void fragment() { ALBEDO = col * (1.0 - depth + depth * (0.5 + 0.5 * sin(TIME * speed + ph))); }"

const VU_SH := "shader_type spatial;
render_mode unshaded;
uniform vec3 col : source_color = vec3(0.2, 1.0, 0.3);
uniform float thr = 0.5;
uniform float ch = 0.0;
void fragment() {
	float lv = 0.5 + 0.5 * sin(TIME * 4.1 + ch) * sin(TIME * 1.3 + ch * 2.7);
	lv = clamp(lv * 1.25 - 0.05 + 0.15 * sin(TIME * 9.0 + ch * 5.0), 0.0, 1.0);
	ALBEDO = col * mix(0.1, 1.0, step(thr, lv));
}"

const STRIP_SH := "shader_type spatial;
render_mode unshaded;
varying float ph;
vec3 hsv(float h, float v) {
	vec3 k = clamp(abs(fract(h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return v * k;
}
void vertex() { ph = dot(MODEL_MATRIX[3].xz, vec2(0.5, 0.7)); }
void fragment() {
	float h = 0.5 + 0.45 * (0.5 + 0.5 * sin(TIME * 0.25 + ph));
	float v = 0.6 + 0.4 * sin(TIME * 0.8 + ph * 1.7);
	ALBEDO = hsv(h, v);
}"

# ---------- club shaders (palette + beat from club_sync) ----------

const CLUB := "
uniform vec3 ca = vec3(0.9, 0.02, 0.25);   // palette, linear
uniform vec3 cb = vec3(0.0, 0.35, 0.9);
uniform float beat = 0.6;
uniform float kick = 0.5;                  // 1 on the beat, decays
uniform float on = 1.0;                    // 0 = music off
uniform int mode = 0;                      // pattern of the current section
const float CELL = 0.13;                   // LED module (m)

// LED wall image at p (m from the panel centre, +y up); hs = half size.
vec3 wall_px(vec2 p, vec2 hs) {
	vec2 c = (floor(p / CELL) + 0.5) * CELL;
	float ax = abs(c.x);
	float v = 0.0;
	float m = 0.0;
	if (mode == 0) {          // rings leaving the booth
		float d = length(vec2(c.x, (c.y + hs.y) * 1.1));
		v = smoothstep(0.55, 0.9, 0.5 + 0.5 * cos(6.2832 * (d * 0.8 - beat * 0.25)));
		m = step(0.5, fract(d * 0.4 - beat * 0.125 + 0.25));
	} else if (mode == 1) {   // mirrored spectrum
		float col = floor(ax / (CELL * 2.0));
		float h = 0.22 + 0.7 * abs(sin(col * 1.7 + beat * 0.785) * cos(col * 0.6 - beat * 0.393)) + 0.12 * kick;
		float y = (c.y + hs.y) / (2.0 * hs.y);
		v = step(y, h) * (0.45 + 0.55 * y / h);
		m = smoothstep(0.35, 0.75, y);
	} else if (mode == 2) {   // chevrons running outwards
		float f = ax * 0.75 + abs(c.y) * 0.6 - beat * 0.25;
		v = smoothstep(0.0, 0.12, fract(f)) * (1.0 - smoothstep(0.3, 0.46, fract(f)));
		m = step(0.5, fract(f * 0.5));
	} else {                  // slow rays from behind the DJs
		float a = atan(c.y + hs.y * 1.05, c.x);
		float r = a * 2.2 + beat * 0.0625;            // ray count over the half circle ~7
		v = 1.0 - smoothstep(0.2, 0.34, abs(fract(r) - 0.5));
		v *= 0.35 + 0.65 * smoothstep(0.6, 2.2, length(c + vec2(0.0, hs.y)));   // dimmer around the DJs
		m = mod(floor(r), 2.0);
	}
	float edge = step(ax, hs.x) * step(abs(c.y), hs.y);
	return mix(ca, cb, m) * (0.035 + v * (0.4 + 0.45 * kick)) * edge * on;
}

// Booth front: vertical light slats, level mirrored about the middle. p in m, hs = half size.
const float PITCH = 0.2;
vec3 slat_px(vec2 p, vec2 hs) {
	float col = floor(abs(p.x) / PITCH);
	float x = fract(abs(p.x) / PITCH) - 0.5;
	float h = 0.3 + 0.55 * abs(sin(col * 0.9 - beat * 0.785)) + 0.15 * kick;
	float y = abs(p.y) / hs.y;
	float lit = step(abs(x), 0.27) * step(y, h);
	return mix(cb, ca, smoothstep(0.1, 0.8, y)) * (lit * (0.45 + 0.45 * kick) * on + step(abs(x), 0.27) * 0.012);
}
"

const WALL_SH := "shader_type spatial;
render_mode unshaded;
uniform vec2 half_size = vec2(1.0);
varying vec2 lp;" + CLUB + "
void vertex() { lp = VERTEX.xy; }
void fragment() {
	vec2 g = abs(fract(lp / CELL) - 0.5);           // dark gaps between the modules, averaged out in the distance
	float w = clamp(fwidth(lp.x / CELL) * 1.6, 0.0, 1.0);
	float gap = mix(1.0 - 0.85 * smoothstep(0.36, 0.42, max(g.x, g.y)), 0.75, w);
	ALBEDO = vec3(0.004, 0.004, 0.006) + wall_px(lp, half_size) * gap;
}"

const SLAT_SH := "shader_type spatial;
render_mode unshaded;
uniform vec2 half_size = vec2(1.0);
varying vec2 lp;" + CLUB + "
void vertex() { lp = VERTEX.xy; }
void fragment() { ALBEDO = vec3(0.006, 0.006, 0.008) + slat_px(lp, half_size); }"

# Thin LED lines and lamp faces: which = 0 colour a, 1 colour b, 2 = both drifting along the line.
const TRIM_SH := "shader_type spatial;
render_mode unshaded;
uniform float which = 0.0;
uniform float gain = 0.8;
varying vec3 wp;" + CLUB + "
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float m = which < 1.5 ? which : smoothstep(0.25, 0.75, 0.5 + 0.5 * sin((wp.x + wp.z) * 0.9 - beat * 0.785));
	ALBEDO = vec3(0.01) + mix(ca, cb, m) * gain * (0.5 + 0.5 * kick) * on;
}"

# Glossy black panels: lit by the real lights, faint light wave, and a mirror image of the LED wall and booth front
# (their planes are given in world space by club_mirror).
const FLOOR_SH := "shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 wall_c = vec3(0.0);    // centre of the LED face (faces -z)
uniform vec2 wall_hs = vec2(0.0);
uniform vec3 booth_c = vec3(0.0);
uniform vec2 booth_hs = vec2(0.0);
uniform vec2 tiles = vec2(1.0);     // panels along x and z
varying vec3 wp;" + CLUB + "
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 tp = UV * tiles;
	vec2 id = floor(tp);
	vec2 e = abs(fract(tp) - 0.5);
	float w = fwidth(tp.x) + fwidth(tp.y);
	float seam = smoothstep(0.485 - w, 0.485, max(e.x, e.y));
	float n = hash(id);
	ALBEDO = vec3(0.085, 0.085, 0.1) * (0.85 + 0.3 * n) * (1.0 - 0.6 * seam);
	// light wave rolling away from the booth, one step per tile
	float wave = 0.5 + 0.5 * sin(6.2832 * (distance(id + 0.5, vec2(tiles.x * 0.5, 0.0)) * 0.22 - beat * 0.125) + n * 1.2);
	float rim = 0.35 + 0.65 * smoothstep(0.1, 0.45, max(e.x, e.y));
	vec3 glow = mix(ca, cb, mod(id.x + id.y, 2.0)) * (0.004 + 0.07 * pow(wave, 5.0) * (0.6 + 0.4 * kick)) * rim * on;
	// mirror image, a little broken up per tile
	vec3 v = normalize(wp - CAMERA_POSITION_WORLD);
	float f = 0.16 + 0.5 * pow(1.0 - abs(v.y), 4.0);
	vec3 r = normalize(vec3(v.x, -v.y, v.z) + vec3(n - 0.5, 0.0, 0.0) * 0.03);
	vec3 refl = vec3(0.0);
	if (r.z > 0.02 && wall_hs.x > 0.0) {
		vec2 b = (wp + r * ((booth_c.z - wp.z) / r.z)).xy - booth_c.xy;
		vec2 q = (wp + r * ((wall_c.z - wp.z) / r.z)).xy - wall_c.xy;
		if (abs(b.x) < booth_hs.x && abs(b.y) < booth_hs.y) refl = slat_px(b, booth_hs);
		else if (b.y > booth_hs.y || abs(b.x) > booth_hs.x) refl = wall_px(vec2(-q.x, q.y), wall_hs);
	}
	EMISSION = (glow + refl * f) * (1.0 - 0.8 * seam);
}"

static var _club: Array[ShaderMaterial] = []

# Palette (linear Vector3), beat, kick, music level and pattern of every club part (one call per frame).
static func club_sync(ca: Vector3, cb: Vector3, beat: float, kick: float, on: float, mode: int) -> void:
	for m: ShaderMaterial in _club:
		m.set_shader_parameter("ca", ca)
		m.set_shader_parameter("cb", cb)
		m.set_shader_parameter("beat", beat)
		m.set_shader_parameter("kick", kick)
		m.set_shader_parameter("on", on)
		m.set_shader_parameter("mode", mode)

static func club_material(key: String, code: String, params := {}) -> ShaderMaterial:
	var fresh := not _gm.has(key)
	var m := _material(key, code, params)
	if fresh:
		_club.append(m)
	return m

static func trim(which: float, gain := 0.8) -> ShaderMaterial:
	return club_material("trim%s_%s" % [which, gain], TRIM_SH, {"which": which, "gain": gain})

# Tells the dance floor what it mirrors: the placed led_wall and dj_table (either may be null).
static func club_mirror(wall: Node3D, booth: Node3D) -> void:
	var m := club_material("floor", FLOOR_SH)
	if wall != null and booth != null:
		var wf: Node3D = wall.find_child("Led", true, false)
		var bf: Node3D = booth.find_child("Slats", true, false)
		var ws: Vector2 = ((wf as MeshInstance3D).mesh as QuadMesh).size
		var bs: Vector2 = ((bf as MeshInstance3D).mesh as QuadMesh).size
		m.set_shader_parameter("wall_c", wf.global_position)
		m.set_shader_parameter("wall_hs", ws * 0.5)
		m.set_shader_parameter("booth_c", bf.global_position)
		m.set_shader_parameter("booth_hs", bs * 0.5)

# Upright quad facing +z, centred at c, with a club material that knows its half size.
static func _screen(p: Prop, node_name: String, c: Vector3, sz: Vector2, code: String) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = sz
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = q
	mi.material_override = club_material("%s%s" % [node_name, sz], code, {"half_size": sz * 0.5})
	mi.position = c
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.root.add_child(mi)
	return mi

static var _sh := {}
static var _gm := {}

static func _shader(code: String) -> Shader:
	if not _sh.has(code):
		var s := Shader.new()
		s.code = code
		_sh[code] = s
	return _sh[code]

static func _material(key: String, code: String, params: Dictionary) -> ShaderMaterial:
	if not _gm.has(key):
		var m := ShaderMaterial.new()
		m.shader = _shader(code)
		for k: String in params:
			m.set_shader_parameter(k, params[k])
		_gm[key] = m
	return _gm[key]

static func _put(p: Prop, a: Vector3, b: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.root.add_child(mi)
	return mi

# Blinking/pulsing LED box between corners a and b.
static func _glow(p: Prop, a: Vector3, b: Vector3, c: Color, speed := 2.0, depth := 0.4) -> void:
	_put(p, a, b, _material("g%s%s%s" % [c, speed, depth], GLOW_SH, {"col": Vector3(c.r, c.g, c.b), "speed": speed, "depth": depth}))

# Vertical stack of n LED segments (VU meter), x/z fixed, from y0 upward; channel phase `ch`.
static func _vu(p: Prop, x: float, y0: float, z: float, n: int, w: float, seg: float, ch: float) -> void:
	for i in n:
		var f := (i + 0.5) / n
		var c := Color(0.2, 1.0, 0.3) if f < 0.6 else (Color(1.0, 0.85, 0.15) if f < 0.85 else Color(1.0, 0.15, 0.1))
		var m := _material("v%s%s%s" % [c, f, ch], VU_SH, {"col": Vector3(c.r, c.g, c.b), "thr": f, "ch": ch})
		var y := y0 + i * seg * 1.35
		_put(p, Vector3(x - w / 2, y, z), Vector3(x + w / 2, y + seg, z + 0.004), m)

# Disc facing +z at (x, y, z), radius r, thickness t.
static func _disc(p: Prop, x: float, y: float, z: float, r: float, t: float, kind: String, tint: Color, sides := 12, r_top := -1.0) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = t
	cm.radial_segments = sides
	cm.rings = 1
	p.mesh(cm, kind, tint, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, y, z)))

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	var c := p.color
	match type:
		"dj_table": _table(p, w, h, d, c)
		"dj_mixer": _mixer(p, w, h, d, c)
		"dj_receiver": _receiver(p, w, h, d, c)
		"dj_speaker": _speaker(p, w, h, d)
		"dj_subwoofer": _sub(p, w, h, d)
		"dj_stage": _stage(p, w, h, d)
		"led_wall": _wall(p, w, h, d)
		"truss_gate": _truss(p, w, h, d)
		"dance_floor": _floor(p, w, h, d)
		"led_strip": _strip(p, w, h, d)
		"pc_monitor": _monitor(p, w, h, d, c)
	_merge(p)

# One mesh per psx material instead of one per part (the gear has dozens of small boxes).
static func _merge(p: Prop) -> void:
	var groups := {}
	for n: Node in p.root.get_children():
		var mi := n as MeshInstance3D
		if mi != null and mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).shader == Prop.SHADER:
			if not groups.has(mi.material_override):
				groups[mi.material_override] = []
			groups[mi.material_override].append(mi)
	for m: Material in groups:
		var st := preload("res://scripts/merge.gd").new()
		for mi: MeshInstance3D in groups[m]:
			st.add(mi.mesh, mi.transform)
			p.root.remove_child(mi)
			mi.free()
		var out := MeshInstance3D.new()
		out.mesh = st.commit()
		out.material_override = m
		p.root.add_child(out)

static func _table(p: Prop, w: float, h: float, d: float, c: Color) -> void:
	var top := 0.06
	p.box(Vector3(-w / 2, h - top, -d / 2), Vector3(w / 2, h, d / 2), "stucco", CAB * 1.3, false)
	p.box(Vector3(-w / 2 - 0.01, h - top - 0.012, -d / 2 - 0.01), Vector3(w / 2 + 0.01, h - top, d / 2 + 0.01), "stucco", EDGE, false)
	# side panels, back shelf, closed front facade (room side, +z)
	for s: float in [-1.0, 1.0]:
		p.box(Vector3(s * (w / 2 - 0.05) - 0.025, 0.05, -d / 2 + 0.03), Vector3(s * (w / 2 - 0.05) + 0.025, h - top, d / 2 - 0.03), "stucco", CAB, false)
	p.box(Vector3(-w / 2 + 0.05, 0.38, -d / 2 + 0.06), Vector3(w / 2 - 0.05, 0.42, d / 2 - 0.08), "dark", c * 1.2, false)
	p.box(Vector3(-w / 2 + 0.05, 0.05, d / 2 - 0.07), Vector3(w / 2 - 0.05, h - top, d / 2 - 0.03), "stucco", c * 0.9, false)
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, 0.05, d / 2), "dark", Color(0.04, 0.04, 0.05), false)
	# facade: light slats behind an aluminium frame
	var zf := d / 2 - 0.03
	var y0 := 0.1
	var y1 := h - top - 0.05
	_screen(p, "Slats", Vector3(0, (y0 + y1) * 0.5, zf + 0.006), Vector2(w - 0.2, y1 - y0), SLAT_SH)
	for fr: Array in [[-w / 2, 0.05, w / 2, y0], [-w / 2, y1, w / 2, h - top], [-w / 2, 0.05, -w / 2 + 0.1, h - top], [w / 2 - 0.1, 0.05, w / 2, h - top]]:
		p.box(Vector3(fr[0], fr[1], zf - 0.02), Vector3(fr[2], fr[3], zf + 0.03), "stucco", CAB * 1.6, false)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

static func _mixer(p: Prop, w: float, h: float, d: float, c: Color) -> void:
	var m := Color(0.62, 0.62, 0.66)
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, h * 0.75, d / 2), "stucco", CAB, false)
	p.box(Vector3(-w / 2 + 0.01, h * 0.75, -d / 2 + 0.01), Vector3(w / 2 - 0.01, h, d / 2 - 0.01), "stucco", CAB * 1.6, false)
	# two jog wheels
	for s: float in [-1.0, 1.0]:
		var x := s * w * 0.33
		var z := -d * 0.04
		p.cyl(Vector3(x, h * 0.9, z), 0.125, 0.125, 0.012, "dark", Color(0.02, 0.02, 0.03), 14, false)
		p.cyl(Vector3(x, h * 0.9 + 0.005, z), 0.108, 0.108, 0.012, "metal", m, 14, false)
		p.cyl(Vector3(x, h * 0.9 + 0.012, z), 0.04, 0.04, 0.008, "dark", Color(0.03, 0.03, 0.04), 10, false)
		_glow(p, Vector3(x - 0.004, h + 0.012, z - 0.095), Vector3(x + 0.004, h + 0.016, z - 0.05), Color(1.0, 0.3, 0.9), 3.5, 0.6)
		# pads under the wheels
		for i in 4:
			p.box(Vector3(x - 0.1 + i * 0.052, h, d / 2 - 0.1), Vector3(x - 0.065 + i * 0.052, h + 0.008, d / 2 - 0.065), "dark", Color(0.15, 0.04, 0.2), false)
			_glow(p, Vector3(x - 0.096 + i * 0.052, h + 0.008, d / 2 - 0.096), Vector3(x - 0.069 + i * 0.052, h + 0.011, d / 2 - 0.069), Color(0.2, 0.9, 1.0) if i % 2 == 0 else Color(1.0, 0.3, 0.8), 2.0 + i * 0.7, 0.8)
	# centre section: 4 faders with knobs above, VU columns, crossfader
	for i in 4:
		var x := -0.105 + i * 0.07
		p.box(Vector3(x - 0.005, h, -d * 0.02), Vector3(x + 0.005, h + 0.004, d * 0.28), "dark", Color(0.01, 0.01, 0.01), false)
		p.box(Vector3(x - 0.016, h + 0.004, d * 0.1 - 0.012 + (i % 2) * 0.05), Vector3(x + 0.016, h + 0.022, d * 0.1 + 0.012 + (i % 2) * 0.05), "metal", m, false)
		p.cyl(Vector3(x, h, -d * 0.2), 0.016, 0.014, 0.022, "metal", m if i % 2 == 0 else Color(0.9, 0.2, 0.3), 8, false)
		p.cyl(Vector3(x, h, -d * 0.32), 0.014, 0.012, 0.018, "metal", m, 8, false)
	for j in 2:
		for i in 7:
			var f := (i + 0.5) / 7.0
			var col := Color(0.2, 1.0, 0.3) if f < 0.6 else (Color(1.0, 0.85, 0.15) if f < 0.85 else Color(1.0, 0.15, 0.1))
			var mt := _material("mx%s%s%s" % [col, f, j], VU_SH, {"col": Vector3(col.r, col.g, col.b), "thr": f, "ch": float(j) * 1.9})
			var xx := -0.012 + j * 0.024
			_put(p, Vector3(xx - 0.007, h, -d * 0.1 + i * 0.012 - 0.1), Vector3(xx + 0.007, h + 0.004, -d * 0.1 + i * 0.012 - 0.1 + 0.009), mt)
	p.box(Vector3(-0.09, h, d / 2 - 0.07), Vector3(0.09, h + 0.004, d / 2 - 0.058), "dark", Color(0.01, 0.01, 0.01), false)
	p.box(Vector3(0.0, h + 0.004, d / 2 - 0.078), Vector3(0.03, h + 0.024, d / 2 - 0.05), "metal", m, false)
	# effect knobs rows beside the centre section
	for s: float in [-1.0, 1.0]:
		for i in 3:
			p.cyl(Vector3(s * (0.18 + i * 0.035) * 1.0, h, -d / 2 + 0.05), 0.011, 0.01, 0.014, "metal", Color(0.8, 0.2, 0.3) if i == 1 else m, 6, false)
	p.box(Vector3(-w / 2 + 0.005, 0.0, d / 2 - 0.003), Vector3(w / 2 - 0.005, h * 0.75, d / 2), "metal", Color(0.3, 0.3, 0.33), false)

static func _receiver(p: Prop, w: float, h: float, d: float, c: Color) -> void:
	var m := Color(0.68, 0.68, 0.72)
	var feet := 0.015
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			p.cyl(Vector3(sx * (w / 2 - 0.04), 0, sz * (d / 2 - 0.04)), 0.015, 0.015, feet + 0.003, "dark", BLACK, 6, false)
	p.box(Vector3(-w / 2, feet, -d / 2), Vector3(w / 2, h, d / 2), "stucco", CAB * 1.3, false)
	var zf := d / 2
	p.box(Vector3(-w / 2, feet, zf - 0.015), Vector3(w / 2, h, zf), "stucco", EDGE * 0.7, false)
	for i in 6:   # top vents
		p.box(Vector3(-w / 2 + 0.05 + i * 0.07, h, -d / 2 + 0.06), Vector3(-w / 2 + 0.08 + i * 0.07, h + 0.003, d / 2 - 0.1), "dark", Color(0.0, 0.0, 0.0), false)
	# two analog meters (amber lit) with needles
	for s: float in [-1.0, 1.0]:
		var x := s * w * 0.28
		p.box(Vector3(x - 0.06, h * 0.45, zf - 0.004), Vector3(x + 0.06, h * 0.9, zf + 0.004), "dark", Color(0.03, 0.03, 0.03), false)
		_glow(p, Vector3(x - 0.052, h * 0.5, zf + 0.004), Vector3(x + 0.052, h * 0.86, zf + 0.007), Color(1.0, 0.72, 0.25), 0.7, 0.25)
		p.box(Vector3(x - 0.002, h * 0.52, zf + 0.0075), Vector3(x + 0.002, h * 0.8, zf + 0.0085), "dark", Color(0.02, 0.02, 0.02), false)
	# LED ladders (centre) and knobs / buttons
	_vu(p, -0.02, h * 0.3, zf + 0.001, 6, 0.02, h * 0.1, 0.7)
	_vu(p, 0.02, h * 0.3, zf + 0.001, 6, 0.02, h * 0.1, 2.3)
	for i in 4:
		p.cyl(Vector3(-w * 0.4 + i * 0.12, h * 0.2, zf), 0.016, 0.016, 0.02, "metal", m, 8, false)
	p.cyl(Vector3(w * 0.42, h * 0.5, zf), 0.032, 0.032, 0.025, "metal", m, 10, false)
	_glow(p, Vector3(w * 0.4, h * 0.88, zf), Vector3(w * 0.4 + 0.012, h * 0.88 + 0.012, zf + 0.004), Color(1.0, 0.1, 0.1), 1.0, 0.5)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

# Light edges along the front of a cabinet, so its silhouette reads in the dark.
static func _edges(p: Prop, w: float, y0: float, h: float, zf: float) -> void:
	var t := 0.022
	for fr: Array in [[-w / 2, y0, w / 2, y0 + t], [-w / 2, h - t, w / 2, h], [-w / 2, y0, -w / 2 + t, h], [w / 2 - t, y0, w / 2, h]]:
		p.box(Vector3(fr[0], fr[1], zf - 0.02), Vector3(fr[2], fr[3], zf + 0.024), "stucco", EDGE, false)

# Driver at height y, radius r: glowing ring (club trim) or metal one, rubber surround, cone, dust cap.
static func _driver(p: Prop, y: float, zf: float, r: float, glow := false) -> void:
	var ring := CylinderMesh.new()
	ring.top_radius = r
	ring.bottom_radius = r
	ring.height = 0.02
	ring.radial_segments = 18
	ring.rings = 1
	var mi := p.mesh(ring, "stucco", EDGE * 0.7, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(0, y, zf + 0.008)))
	if glow:
		mi.material_override = trim(0.0, 0.75)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_disc(p, 0, y, zf + 0.014, r * 0.9, 0.02, "stucco", BAFFLE, 18)
	_disc(p, 0, y, zf + 0.022, r * 0.36, 0.02, "stucco", CONE * 0.6, 16, r * 0.8)   # cone, wide end to the front
	_disc(p, 0, y, zf + 0.034, r * 0.62, 0.006, "stucco", CONE, 16)
	_disc(p, 0, y, zf + 0.04, r * 0.26, 0.014, "stucco", EDGE * 0.6, 10)

static func _speaker(p: Prop, w: float, h: float, d: float) -> void:
	var zf := d / 2
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, h, d / 2), "stucco", CAB, false)
	p.box(Vector3(-w / 2 + 0.02, 0.02, zf - 0.01), Vector3(w / 2 - 0.02, h - 0.02, zf + 0.006), "stucco", BAFFLE, false)
	_edges(p, w, 0.0, h, zf)
	_driver(p, h * 0.21, zf, w * 0.4)
	_driver(p, h * 0.56, zf, w * 0.4)
	# flared horn: four lips around a dark throat, bright compression driver
	var hy := h * 0.85
	p.box(Vector3(-w * 0.4, hy - 0.13, zf), Vector3(w * 0.4, hy + 0.13, zf + 0.02), "stucco", CONE, false)
	p.box(Vector3(-w * 0.34, hy - 0.09, zf + 0.01), Vector3(w * 0.34, hy + 0.09, zf + 0.024), "stucco", BAFFLE * 0.5, false)
	for i in 3:
		var x := (i - 1) * w * 0.17
		p.box(Vector3(x - 0.008, hy - 0.1, zf + 0.012), Vector3(x + 0.008, hy + 0.1, zf + 0.03), "stucco", CONE, false)
	_glow(p, Vector3(w / 2 - 0.09, 0.045, zf + 0.002), Vector3(w / 2 - 0.05, 0.06, zf + 0.012), Color(0.1, 0.9, 1.0), 2.0, 0.6)
	for s: float in [-1.0, 1.0]:   # side handles
		p.box(Vector3(s * w / 2, h * 0.45, -0.1), Vector3(s * (w / 2 + 0.014), h * 0.53, 0.1), "stucco", EDGE * 0.6, false)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

static func _sub(p: Prop, w: float, h: float, d: float) -> void:
	var zf := d / 2
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, h, d / 2), "stucco", CAB, false)
	p.box(Vector3(-w / 2 + 0.02, 0.02, zf - 0.01), Vector3(w / 2 - 0.02, h - 0.02, zf + 0.006), "stucco", BAFFLE, false)
	_edges(p, w, 0.0, h, zf)
	_driver(p, h * 0.5, zf, w * 0.42, true)
	for sx: float in [-1.0, 1.0]:   # reflex ports in the corners
		for sy: float in [-1.0, 1.0]:
			_disc(p, sx * w * 0.39, h * 0.5 + sy * h * 0.39, zf + 0.01, 0.05, 0.012, "stucco", CONE, 8)
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

# Low riser: dark deck, light edge, LED line under the lip of the front.
static func _stage(p: Prop, w: float, h: float, d: float) -> void:
	var zf := d / 2
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, h - 0.03, zf - 0.03), "stucco", BAFFLE, false)
	var n := maxi(1, roundi(w / 1.05))
	for i in n:   # deck boards ~1 m (affine warp), overlapping a little
		p.box(Vector3(-w / 2 + i * w / n, h - 0.05, -d / 2), Vector3(-w / 2 + (i + 1) * w / n + (0.0 if i == n - 1 else 0.01), h, zf), "stucco", CAB, false)
	p.box(Vector3(-w / 2 - 0.004, h - 0.045, zf - 0.02), Vector3(w / 2 + 0.004, h + 0.004, zf + 0.008), "stucco", EDGE, false)
	_put(p, Vector3(-w / 2 + 0.02, h - 0.075, zf - 0.03), Vector3(w / 2 - 0.02, h - 0.05, zf - 0.008), trim(1.0, 0.8))
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

# Free-standing LED wall: the screen fills the part above the booth (from 0.75 m), back closed with a cloth that
# lets some light through (it hangs in front of the gable window).
static func _wall(p: Prop, w: float, h: float, d: float) -> void:
	var y0 := 0.75
	p.box(Vector3(-w / 2, 0.0, -d / 2), Vector3(w / 2, h, d / 2 - 0.02), "stucco", BAFFLE, false)   # down to the deck: hides the wall behind the DJs
	for fr: Array in [[-w / 2, y0, w / 2, y0 + 0.05], [-w / 2, h - 0.05, w / 2, h], [-w / 2, y0, -w / 2 + 0.05, h], [w / 2 - 0.05, y0, w / 2, h]]:
		p.box(Vector3(fr[0], fr[1], -d / 2 + 0.01), Vector3(fr[2], fr[3], d / 2), "stucco", CAB * 1.5, false)
	_screen(p, "Led", Vector3(0, (y0 + h) * 0.5, d / 2 - 0.012), Vector2(w - 0.1, h - y0 - 0.1), WALL_SH)
	_put(p, Vector3(-w / 2 + 0.06, y0 + 0.05, -d / 2 - 0.006), Vector3(w / 2 - 0.06, h - 0.05, -d / 2 + 0.01), trim(2.0, 0.22))
	p.add_collider(Vector3(0, h / 2, 0), Vector3(w, h, d))

static func _bar(arr: PackedVector3Array, a: Vector3, b: Vector3, r: float) -> void:
	var dir := (b - a).normalized()
	var s := dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var u := s.cross(dir).normalized() * r
	var off: Array[Vector3] = [s + u, u - s, -s - u, s - u]
	for i in 4:
		var o := off[i]
		var q := off[(i + 1) % 4]
		arr.append_array([a + o, b + o, b + q, a + o, b + q, a + q])

# Square lattice girder from a to b (section t), axis-aligned.
static func _girder(arr: PackedVector3Array, a: Vector3, b: Vector3, t: float) -> void:
	var dir := (b - a).normalized()
	var u := Vector3(0, 0, 1) * (t / 2 - 0.018)
	var v := (Vector3.RIGHT if absf(dir.y) > 0.5 else Vector3.UP) * (t / 2 - 0.018)
	var c: Array[Vector3] = [u + v, u - v, -u - v, -u + v]
	for o: Vector3 in c:
		_bar(arr, a + o, b + o, 0.018)
	var n := maxi(1, roundi(a.distance_to(b) / (t * 1.5)))
	for i in n:
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		for k in 4:
			if i % 2 == 0:
				_bar(arr, p0 + c[k], p1 + c[(k + 1) % 4], 0.009)
			else:
				_bar(arr, p0 + c[(k + 1) % 4], p1 + c[k], 0.009)

# Goalpost of lattice girders; party_room.gd hangs its moving heads on it.
static func _truss(p: Prop, w: float, h: float, d: float) -> void:
	var arr := PackedVector3Array()
	var x := w / 2 - d / 2
	for s: float in [-1.0, 1.0]:
		_girder(arr, Vector3(s * x, 0.02, 0), Vector3(s * x, h - d, 0), d)
		p.box(Vector3(s * x - d / 2, 0.0, -d / 2), Vector3(s * x + d / 2, 0.025, d / 2), "stucco", EDGE * 0.6, false)
		p.box(Vector3(s * x - d / 2, h - d, -d / 2), Vector3(s * x + d / 2, h, d / 2), "stucco", EDGE * 0.6, false)
		p.add_collider(Vector3(s * x, h / 2, 0), Vector3(d, h, d))
	_girder(arr, Vector3(-x + d / 2, h - d / 2, 0), Vector3(x - d / 2, h - d / 2, 0), d)
	p.tris(arr, "stucco", EDGE)

# Flat glossy panels (1 m tiles on the world grid) in a thin aluminium edge; no collider.
static func _floor(p: Prop, w: float, h: float, d: float) -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(w, d)
	pm.subdivide_width = int(w)
	pm.subdivide_depth = int(d)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = club_material("floor", FLOOR_SH)
	(mi.material_override as ShaderMaterial).set_shader_parameter("tiles", Vector2(roundf(w), roundf(d)))
	mi.position.y = h
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.root.add_child(mi)
	# edge: unsnapped like the panels, or it would fight with the carpet 2 cm below
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color(0.42, 0.42, 0.46)
	edge.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for s: float in [-1.0, 1.0]:
		_put(p, Vector3(-w / 2 - 0.03, 0.0, s * d / 2 - 0.03), Vector3(w / 2 + 0.03, h + 0.008, s * d / 2 + 0.03), edge)
		_put(p, Vector3(s * w / 2 - 0.03, 0.0, -d / 2 - 0.03), Vector3(s * w / 2 + 0.03, h + 0.008, d / 2 + 0.03), edge)

static func _strip(p: Prop, w: float, h: float, d: float) -> void:
	# alu channel on the wall (back at z = 0), glowing face, one soft no-shadow omni
	p.box(Vector3(-w / 2, -h / 2, 0.0), Vector3(w / 2, h / 2, 0.012), "metal", Color(0.3, 0.3, 0.33), false)
	_put(p, Vector3(-w / 2 + 0.01, -h / 2 + 0.012, 0.012), Vector3(w / 2 - 0.01, h / 2 - 0.012, d * 0.55), _material("strip", STRIP_SH, {}))
	var l := OmniLight3D.new()
	l.position = Vector3(0, 0, 0.35)
	l.omni_range = 3.6
	l.light_energy = 0.8
	l.shadow_enabled = false
	l.set_script(Pulse)
	p.root.add_child(l)

static func _monitor(p: Prop, w: float, h: float, d: float, c: Color) -> void:
	var m := Color(0.5, 0.5, 0.54)
	p.cyl(Vector3(0, 0, -0.01), 0.1, 0.1, 0.012, "dark", c, 10, false)
	p.box(Vector3(-0.025, 0.012, -0.04), Vector3(0.025, h * 0.4, -0.015), "metal", m * 0.7, false)
	var y0 := h * 0.28
	p.box(Vector3(-w / 2, y0, -0.05), Vector3(w / 2, h, -0.012), "stucco", CAB, false)
	p.box(Vector3(-w / 2, y0, -0.012), Vector3(w / 2, y0 + 0.025, 0.0), "dark", c * 0.8, false)
	p.box(Vector3(-w / 2, h - 0.012, -0.012), Vector3(w / 2, h, 0.0), "dark", c * 0.8, false)
	p.box(Vector3(-w / 2, y0, -0.012), Vector3(-w / 2 + 0.012, h, 0.0), "dark", c * 0.8, false)
	p.box(Vector3(w / 2 - 0.012, y0, -0.012), Vector3(w / 2, h, 0.0), "dark", c * 0.8, false)
	_glow(p, Vector3(-w / 2 + 0.012, y0 + 0.025, -0.012), Vector3(w / 2 - 0.012, h - 0.012, -0.004), Color(0.3, 0.55, 0.9), 0.5, 0.12)
	# fake waveform lines on the screen
	for i in 5:
		_glow(p, Vector3(-w * 0.4, y0 + 0.05 + i * 0.045, -0.004), Vector3(-w * 0.4 + 0.1 + ((i * 37) % 5) * 0.07, y0 + 0.056 + i * 0.045, 0.0), Color(1.0, 0.9, 1.0), 0.0, 0.0)
	_glow(p, Vector3(w / 2 - 0.05, y0 + 0.004, 0.0), Vector3(w / 2 - 0.04, y0 + 0.012, 0.004), Color(0.2, 1.0, 0.3), 1.0, 0.6)
