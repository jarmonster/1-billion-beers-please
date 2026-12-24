# Dance duet, look B "Floor": from high above the dance floor. Each dancer has a cross of four glass tiles; the tile to step
# on lights up and a square closes round it, on the beat it sits on the tile. The dancers really go there. The strip between
# the two is their streak: it fills with gold while both hit and goes out when one of them does not.
extends "res://scripts/minigames/dance.gd"

const PAD := [Vector2(-2.0, 0.5), Vector2(2.0, 0.5)]   # middle of the crosses on the floor: x to the right, y towards the camera
const OFF := {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
const STEP := 0.45        # m a dancer goes out of the middle
const FULL := 8.0         # streak that fills the strip
const FLOOR_SH := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 cue[5];         // tile, beats to go, 0 = none
uniform vec3 cue_col[5];
uniform vec2 pad[2];
uniform vec4 hit[2];         // tile, 1..0 since then, 1 hit / -1 miss
uniform vec3 cols[4];        // up, down, left, right
uniform float mine = 0.0;    // which cross is mine
uniform float beat = 0.0;
uniform float streak = 0.0;
uniform float wave = 0.0;    // 1..0 after a joint hit
uniform float bad = 0.0;     // 1..0 after a joint miss
varying vec2 lp;
void vertex() { lp = VERTEX.xz; }
float arrow(vec2 p, vec2 d) {   // 1 inside an arrow pointing along d
	vec2 q = vec2(abs(dot(p, vec2(-d.y, d.x))), dot(p, d));
	return max(step(q.x, 0.24 - q.y) * step(0.0, q.y), step(q.x, 0.085) * step(-0.24, q.y) * step(q.y, 0.01));
}
void over(inout vec4 c, vec3 col, float a) {
	c.rgb = mix(c.rgb, col, a);
	c.a = max(c.a, a);
}
void fragment() {
	vec4 c = vec4(0.0, 0.0, 0.01, 0.55);              // the show steps back
	float kick = exp(-fract(beat) * 3.0);
	for (int i = 0; i < 2; i++) {
		vec2 p = lp - pad[i];
		vec2 tile = floor(p + 0.5);
		vec2 f = p - tile;
		float m = max(abs(f.x), abs(f.y));
		float own = float(i) == mine ? 1.0 : 0.6;
		if (abs(tile.x) + abs(tile.y) == 1.0) {
			int d = tile.y < 0.0 ? 0 : (tile.y > 0.0 ? 1 : (tile.x < 0.0 ? 2 : 3));
			over(c, cols[d] * 0.16, step(m, 0.46) * own);
			over(c, cols[d] * 0.7, step(0.43, m) * step(m, 0.47) * own);
			over(c, cols[d] * 0.6, arrow(f, tile) * own);
		} else if (tile == vec2(0.0)) {
			over(c, vec3(1.0), step(0.43, m) * step(m, 0.47) * (0.25 + 0.6 * kick) * own);
		}
		for (int k = 4; k >= 0; k--) {
			if (cue[k].w < 0.5) continue;
			vec2 q = p - cue[k].xy;
			float s = max(abs(q.x), abs(q.y));
			float go = cue[k].z;
			float near = 1.0 - clamp(go / 3.0, 0.0, 1.0);
			over(c, cue_col[k] * (0.25 + 0.75 * near), step(s, 0.46) * near * own);
			over(c, vec3(1.0), arrow(q, cue[k].xy) * smoothstep(0.2, 0.6, near) * own);
			float r = 0.48 + max(go, 0.0) * 0.42;             // closes round the tile, sits on it on the beat
			float w = 0.035 + 0.03 * near;
			over(c, mix(cue_col[k], vec3(1.0), 0.5), step(abs(s - r), w) * smoothstep(1.7, 1.4, go) * own);
		}
		if (hit[i].z > 0.0) {
			vec2 q = p - hit[i].xy;
			float s = max(abs(q.x), abs(q.y));
			vec3 hc = hit[i].w > 0.0 ? vec3(1.0, 1.0, 0.9) : vec3(1.0, 0.04, 0.02);
			over(c, hc, step(s, 0.47) * hit[i].z);
			if (hit[i].w > 0.0) over(c, hc, step(abs(length(q) - 0.5 - 1.2 * (1.0 - hit[i].z)), 0.04) * hit[i].z);
			else over(c, vec3(0.0), step(abs(abs(q.x) - abs(q.y)), 0.07) * step(s, 0.36));
		}
	}
	if (abs(lp.x) < 0.47) {                             // the streak
		float row = floor((2.0 - lp.y) * 2.0);          // half tiles, from the camera backwards
		vec2 f = vec2(lp.x, fract((2.0 - lp.y) * 2.0) - 0.5);
		float in_ = step(abs(f.x), 0.4) * step(abs(f.y), 0.4);
		over(c, vec3(1.0, 0.62, 0.05) * (row < streak * 8.0 - 0.01 ? 0.75 + 0.25 * kick : 0.07), in_);
		over(c, vec3(1.0, 0.03, 0.02), in_ * bad);
	}
	float w = (1.0 - wave) * 4.5;                       // both: gold runs out of the middle over the whole floor
	over(c, vec3(1.0, 0.7, 0.1), step(abs(abs(lp.x) - w), 0.16) * wave);
	vec2 g = abs(fract(lp) - 0.5);
	c.rgb *= 1.0 - 0.8 * step(0.485, max(g.x, g.y));
	ALBEDO = c.rgb;
	ALPHA = c.a;
}"

var _mat: ShaderMaterial
var _spot: Array = [Vector2.ZERO, Vector2.ZERO]   # where me / the partner are going, from the middle of the cross
var _until := [0.0, 0.0]
var _at: Array = [Vector2.ZERO, Vector2.ZERO]
var _hits := [Vector4.ZERO, Vector4.ZERO]          # tile, when (s), 1 / -1
var _num: Label3D

func _stands() -> Array:
	return [_world(PAD[0]), _world(PAD[1]), PI]

# Floor plan (x right, y towards the camera) -> offset from the middle of the dance floor. The camera looks along +z.
func _world(p: Vector2) -> Vector3:
	return Vector3(-p.x, 0, -p.y)

func _build() -> void:
	led = 0.45
	led_mode = 1
	finish_after = 0.5
	cam.fov = 60.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(7, 4)
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLOOR_SH
	_mat.shader = sh
	var cols := PackedVector3Array()
	for d: String in DIRS:
		cols.append(_lin(COL[d]))
	_mat.set_shader_parameter("cols", cols)
	_mat.set_shader_parameter("pad", PackedVector2Array(PAD))
	_mat.set_shader_parameter("mine", float(side))
	pm.material = _mat
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = floor_at + Vector3(0, 0.035, 0)
	mi.rotation.y = PI
	var lamp := SpotLight3D.new()                     # faces and shoulders, seen from up here
	lamp.spot_range = 9.0
	lamp.spot_angle = 50.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.9, 0.8)
	add_child(lamp)
	lamp.look_at_from_position(floor_at + Vector3(0, 3.9, -3.6), floor_at + Vector3(0, 0.8, -0.5))
	_look(0.0)

func _lin(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)

func _judged(mine: bool, c: Dictionary) -> void:
	var i := 0 if mine else 1
	var q: float = c.mine if mine else c.mate
	var o: Vector2 = OFF[c.dir]
	_hits[side if mine else 1 - side] = Vector4(o.x, o.y, now(), 1.0 if q > 0.0 else -1.0)
	if q > 0.0:
		_spot[i] = o * STEP
		_until[i] = now() + BEAT * 1.15

func _look(dt: float) -> void:
	var cue := []
	var col := PackedVector3Array()
	for c: Dictionary in cues:
		var k: float = c.beat - beat
		if cue.size() < 5 and k < 4.0 and (c.mine if side == 0 else c.mate) < 0.0 or (k > -0.4 and k < 4.0 and cue.size() < 5 and not c.done and c.mine < 0.0):
			var o: Vector2 = OFF[c.dir]
			cue.append(Vector4(o.x, o.y, k, 1.0))
			col.append(_lin(COL[c.dir]))
	while cue.size() < 5:
		cue.append(Vector4.ZERO)
		col.append(Vector3.ZERO)
	_mat.set_shader_parameter("cue", cue)
	_mat.set_shader_parameter("cue_col", col)
	var hs := []
	for h: Vector4 in _hits:
		hs.append(Vector4(h.x, h.y, clampf(1.0 - (now() - h.z) / 0.35, 0.0, 1.0) if h.w != 0.0 else 0.0, h.w))
	_mat.set_shader_parameter("hit", hs)
	_mat.set_shader_parameter("beat", maxf(beat, 0.0))
	_mat.set_shader_parameter("streak", minf(combo / FULL, 1.0))
	_mat.set_shader_parameter("wave", flash(true, 0.5))
	_mat.set_shader_parameter("bad", flash(false, 0.6))
	for i in 2:
		var who := me if i == 0 else mate
		if who == null or not is_instance_valid(who):
			continue
		if now() > float(_until[i]):
			_spot[i] = Vector2.ZERO
		if _phase == "over" and _won:   # the last pose together, on the strip
			_spot[i] = Vector2(1.25 if (side if i == 0 else 1 - side) == 0 else -1.25, 0.0)
		_at[i] = (_at[i] as Vector2).lerp(_spot[i], 1.0 - exp(-(14.0 if _phase == "dance" else 6.0) * dt))
		var p := floor_at + _world((PAD[side if i == 0 else 1 - side] as Vector2) + (_at[i] as Vector2))
		who.global_position = Vector3(p.x, who.global_position.y, p.z)
	var down := exp(-fposmod(beat, 1.0) * 4.0)
	cam.global_position = floor_at + Vector3(0.15 * sin(beat * PI / 16.0), 4.05 - 0.04 * down, -4.0)
	cam.look_at(floor_at + Vector3(0, 0.25, -0.35))
	cam.global_position.y += 0.12 * flash(false, 0.35) * sin(now() * 55.0)

func _hud() -> void:
	clock_and_misses(Vector2(156, 15))
	for i in 2:
		var who := me if i == 0 else mate
		if who == null or not is_instance_valid(who) or _phase == "over":
			continue
		var head := on_screen(who.global_position + Vector3(0, 2.0, 0))
		var c := word_colour(i)
		if c.a <= 0.0 or _said[i] == "":
			text(head, "YOU" if i == 0 else mate_name, 8, Color.WHITE if i == 0 else Color(0.8, 0.8, 0.85), 1)
		else:
			word(i, head, 1)
	draw_verdict(34)
	if _phase == "dance" and combo > 1:
		text(on_screen(floor_at + Vector3(0, 0.05, 0.2)), "x%d" % combo, 16, Color.WHITE, 1)
	announce(56.0)
