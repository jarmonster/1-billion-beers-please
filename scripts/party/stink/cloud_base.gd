# The bad aura (party.aura below 0): the player stinks. What lies under fart_clouds.gd: the stages, where
# the arms are on the screen, how fumes trail behind when the player walks and turns, the flies and the shader parts (dither,
# noise, skull, light). Nothing lies on the skin. aura_fx.gd owns it: it says how bad it is (`level`) and calls show_it()
# while the arms are in view. All positions are pixels of the picture: 320x240, in a tall pane H high.
#   light (from about -12): a thin puff now and then
#   bad (-40): a steady cloud, the first flies
#   unbearable (-75): thick, a swarm, skulls that form in the fumes for a moment
extends Node3D

const Sprites = preload("res://scripts/party/stink/sprites.gd")
var W := 320.0
const WARM := 8        # frames drawn empty after setup, so that nothing has to be compiled when it starts
const FLIES := 9
const MIDDLE := Vector2(160.0, 112.0)
const HEAD := "shader_type spatial;
render_mode skip_vertex_transform, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled, blend_mix, specular_disabled, diffuse_lambert_wrap;
uniform float t = 0.0;
const vec3 DEEP = vec3(0.060, 0.045, 0.020);   // linear: dark brown, olive, dirty yellow, pale ochre
const vec3 MID = vec3(0.185, 0.160, 0.055);
const vec3 PALE = vec3(0.390, 0.335, 0.130);
const vec3 TOP = vec3(0.560, 0.490, 0.245);
// Half a metre in front of the eye, like the arms: the lights of the room fall on it as on them.
vec3 in_view(vec2 clip, mat4 proj) {
	return vec3(clip * 0.5 / vec2(proj[0][0], proj[1][1]), -0.5);
}
float bayer(vec2 p) {
	vec2 c = mod(floor(p), 4.0);
	vec2 lo = mod(c, 2.0);
	vec2 hi = floor(c / 2.0);
	return (4.0 * mod(2.0 * lo.x + 3.0 * lo.y, 4.0) + mod(2.0 * hi.x + 3.0 * hi.y, 4.0) + 0.5) / 16.0;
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
// The view stays free: nothing in the middle, thinner towards the notes at the top.
float free_view(vec2 p, vec2 size) {
	return smoothstep(0.78, 1.22, length((p - vec2(size.x * 0.5, size.y * 0.5 - 14.0)) / vec2(62.0, 62.0))) * smoothstep(28.0, 85.0, p.y);
}
// x: the skull's outline, y: eyes, nose, gaps of the teeth. Its head has radius 1 round the origin, y down.
vec2 skull(vec2 p) {
	float x = abs(p.x);
	float top = length(p * vec2(1.0, 1.08)) - 1.0;
	vec2 b = abs(p - vec2(0.0, 0.95)) - vec2(0.42, 0.34);
	float jaw = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.14;
	float body = 1.0 - smoothstep(-0.12, 0.12, min(top, jaw));
	float eye = length(vec2(x - 0.43, (p.y - 0.20 + x * 0.12) * 1.1)) - 0.29;
	float nose = max(x * 1.9 - (p.y - 0.42), p.y - 0.74);
	float teeth = max(max(abs(p.y - 1.10) - 0.20, x - 0.44), abs(fract(p.x * 2.6 + 0.5) - 0.5) / 2.6 - 0.045);
	return vec2(body, 1.0 - smoothstep(-0.05, 0.07, min(min(eye, nose), teeth)));
}
// Four flat tones with dithered steps between them.
vec3 tone(float s, float d) {
	float k = clamp(floor(clamp(s, 0.0, 1.0) * 3.0 + d), 0.0, 3.0);
	return k < 0.5 ? DEEP : (k < 1.5 ? MID : (k < 2.5 ? PALE : TOP));
}
float steps(float a, float d) {
	return clamp(floor(a * 6.0 + d) / 6.0, 0.0, 1.0);
}
"

var H := 240.0         # the picture's height
var level := 0.0       # 0..1
var player: Node
var cam: Camera3D
var flies: Sprites
var light := 0.0       # the three stages, 0..1 each
var bad := 0.0
var worst := 0.0
var shift := Vector2.ZERO   # px this frame: how far the room moves on the screen when the view turns
var drag := Vector2.ZERO    # px: how far what rises trails behind the arms
var pace := 0.0             # m/s forwards
var _mats: Array[ShaderMaterial] = []
var _swarm: Array[Dictionary] = []   # {p, v, to, wait, side, here, flip}
var _t := 0.0
var _frames := 0
var _view := Vector2.INF
var _at := Vector3.INF
var _hands := Vector2.INF

func setup() -> void:
	_build()
	var pal := {"k": Color("15110d"), "b": Color("2f2a20"), "w": Color("8f8a78"), "g": Color("5b5647")}
	flies = Sprites.new()
	add_child(flies)
	flies.build({"up": Sprites.art(["w.....w", "gw...wg", ".gkkkg.", "..kkkb.", "..k.k.."], pal), "down": Sprites.art([".......", "..kkkb.", ".gkkkg.", "gwk.kwg", "w.....w"], pal)}, FLIES, 104)
	for i in FLIES:
		_swarm.append({"p": Vector2.ZERO, "v": Vector2.ZERO, "to": Vector2.ZERO, "wait": 0.0, "side": i % 2, "here": false, "flip": 1.0})

# For the designs: what they draw, and one step of it.
func _build() -> void:
	pass

func _step(_dt: float) -> void:
	pass

func _clear() -> void:
	pass

func _mat(code: String, priority: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	m.render_priority = priority
	_mats.append(m)
	return m

func _add(n: GeometryInstance3D, m: ShaderMaterial) -> void:
	n.material_override = m
	n.custom_aabb = AABB(Vector3.ONE * -9999.0, Vector3.ONE * 19998.0)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)

# Numbers go into the instances' matrices (three axes and the place), the shader reads them there.
func _many(mesh: Mesh, most: int, m: ShaderMaterial) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = most
	for i in most:
		mm.set_instance_transform(i, Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	_add(mi, m)
	return mm

# Still being drawn once, empty?
func warming() -> bool:
	return _frames < WARM

func hide_it() -> void:
	_frames += 1
	visible = warming()
	_view = Vector2.INF
	_clear()
	for f in _swarm:
		f.here = false

func show_it(p: Node, dt: float) -> void:
	_frames += 1
	visible = true
	player = p
	cam = p.cam
	W = Settings.picture(11).size.x
	H = Settings.picture(11).size.y
	dt = minf(dt, 0.05)
	_t += dt
	light = smoothstep(0.07, 0.2, level)
	bad = smoothstep(0.32, 0.55, level)
	worst = smoothstep(0.66, 0.9, level)
	_follow(dt)
	for m in _mats:
		m.set_shader_parameter("t", _t)
	_step(dt)
	_fly(dt)

# A point of an arm (its own units: z -0.13 finger roots, 0 wrist, 0.3 towards the elbow): x, y in pixels, z the arms' depth.
func _spot(side: int, p: Vector3) -> Vector3:
	var arm: Node3D = player.arm_l if side == 0 else player.arm_r
	var q := cam.global_transform.affine_inverse() * (arm.global_transform * p)
	var far := maxf(-q.z, 0.06)
	var f := _focal()
	return Vector3(W * 0.5 + q.x / far * f, H * 0.5 - q.y / far * f, 0.9 + 0.1 * cam.near / maxf(far, cam.near * 1.01))

func _focal() -> float:   # (a tall picture is as wide: the same pixels per metre)
	return 120.0 / tan(deg_to_rad(cam.fov * 0.5))

# In view, and not behind somebody's back (player.gd _lean_far)?
func _arm_there(side: int) -> bool:
	if side == 1 and not player._lean_far.is_empty():
		return false
	var at := _spot(side, Vector3(0, 0, -0.05))
	return at.y < H + 25.0 and at.x > -30.0 and at.x < W + 30.0

func _follow(dt: float) -> void:
	var view := Vector2(cam.global_rotation.y, cam.global_rotation.x)
	var at := cam.global_position
	var l := _spot(0, Vector3.ZERO)
	var r := _spot(1, Vector3.ZERO)
	var hands := Vector2(l.x + r.x, l.y + r.y) * 0.5
	shift = Vector2.ZERO
	var move := 0.0
	if _view != Vector2.INF:
		shift = (Vector2(wrapf(view.x - _view.x, -PI, PI), view.y - _view.y) * _focal()).limit_length(40.0)
		move = -(at - _at).dot(cam.global_transform.basis.z) / maxf(dt, 0.004)
		drag = drag.lerp(((shift - (hands - _hands) * 0.6) / maxf(dt, 0.004) * 0.17).limit_length(34.0), 1.0 - exp(-5.0 * dt))
	pace = lerpf(pace, clampf(move, -4.0, 6.0), 1.0 - exp(-6.0 * dt))
	_view = view
	_at = at
	_hands = hands

# What hangs in the air: turns away with the room (`loose` of it) and slides outwards past the player who walks.
func _carried(p: Vector2, dt: float, loose := 0.24) -> Vector2:
	var out := (p - MIDDLE - Vector2(W - 320.0, H - 240.0) * 0.5) / 100.0
	return shift * loose + Vector2(out.x * 7.0, maxf(out.y, -0.3) * 3.0) * pace * dt

func _fly(dt: float) -> void:
	var want := roundi(3.0 * bad + 6.0 * worst)
	flies.begin()
	for i in FLIES:
		var f := _swarm[i]
		if not f.here:
			if i >= want or not _arm_there(f.side):
				continue
			f.here = true
			f.p = Vector2(-8.0 if f.side == 0 else W + 8.0, randf_range(80.0, 170.0) + (H - 240.0) * 0.5)
			f.v = Vector2.ZERO
			f.wait = 0.0
		var leaving: bool = i >= want or not _arm_there(f.side)
		f.wait -= dt
		if leaving:
			f.to = Vector2(-20.0 if f.side == 0 else W + 20.0, 90.0 + (H - 240.0) * 0.5)
		elif f.wait <= 0.0:
			f.wait = randf_range(0.15, 0.6)
			f.to = _lure(i, f.side)
		f.p += shift * 0.35
		f.v = (f.v + (f.to - f.p) * 26.0 * dt + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 900.0 * dt).limit_length(150.0) * exp(-3.2 * dt)
		f.p += f.v * dt
		if absf(f.v.x) > 12.0:
			f.flip = signf(f.v.x)
		if leaving and (f.p.x < -8.0 or f.p.x > W + 8.0):
			f.here = false
			continue
		flies.put("up" if int(_t * 24.0 + i) % 2 == 0 else "down", f.p, 0.9001 if i % 3 == 2 else 0.99, Vector2(f.flip, 1.0))
	flies.end()

# Where fly i goes next.
func _lure(_i: int, side: int) -> Vector2:
	var at := _spot(side, Vector3(0, 0, randf_range(-0.12, 0.12)))
	return Vector2(clampf(at.x, 12.0, W - 12.0), minf(at.y, H - 35.0)) + Vector2(randf_range(-32, 32), randf_range(-58, 6))
