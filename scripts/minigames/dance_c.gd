# Dance duet, look C "Wall": behind the two, facing the LED wall. Walls of light with two holes come out of it, straight at the
# dancers; the holes show the pose to be struck when the wall arrives. Fits both: it bursts into gold. Fits one: it hits red.
extends "res://scripts/minigames/dance.gd"

const X := 1.2                  # the dancers and their holes, from the middle
const Z := -0.9                 # dancers, from the middle of the dance floor
const WALL_Z := 4.1             # LED wall
const AHEAD := 4.0              # beats on the way
const LAND := 0.25              # s from the key to the pose (character.gd LAND_T): the line lies that far in front of them
const SIZE := Vector2(5.2, 2.5)
const GONE := 0.32              # s a wall takes to disappear
const PX := 0.05                # m per pixel of the pose pictures
# The poses of character.gd dance_step(), from behind: [from, to, radius], m, y from the floor (left: the kick, right: disco)
const POSES := {
	"up": [[Vector2(0, 0.98), Vector2(0, 1.42), 0.19], [Vector2(0, 1.7), Vector2(0, 1.74), 0.15],
		[Vector2(-0.18, 1.42), Vector2(-0.42, 1.95), 0.08], [Vector2(0.18, 1.42), Vector2(0.42, 1.95), 0.08],
		[Vector2(-0.1, 0.92), Vector2(-0.27, 0.05), 0.11], [Vector2(0.1, 0.92), Vector2(0.27, 0.05), 0.11]],
	"down": [[Vector2(0, 0.42), Vector2(0, 0.66), 0.23], [Vector2(0, 0.88), Vector2(0, 0.92), 0.15],
		[Vector2(-0.1, 0.42), Vector2(-0.42, 0.5), 0.12], [Vector2(-0.42, 0.5), Vector2(-0.28, 0.05), 0.1],
		[Vector2(0.1, 0.42), Vector2(0.42, 0.5), 0.12], [Vector2(0.42, 0.5), Vector2(0.28, 0.05), 0.1]],
	"left": [[Vector2(0.12, 0.92), Vector2(0.21, 1.36), 0.19], [Vector2(0.27, 1.64), Vector2(0.27, 1.68), 0.15],
		[Vector2(0.1, 1.4), Vector2(-0.68, 1.4), 0.09],
		[Vector2(0.08, 0.9), Vector2(-0.74, 0.5), 0.11], [Vector2(0.14, 0.9), Vector2(0.13, 0.05), 0.11]],
	"right": [[Vector2(0.11, 0.86), Vector2(0.07, 1.32), 0.19], [Vector2(0.06, 1.6), Vector2(0.06, 1.64), 0.15],
		[Vector2(0.22, 1.36), Vector2(0.62, 1.86), 0.08], [Vector2(-0.12, 1.34), Vector2(-0.42, 1.18), 0.08], [Vector2(-0.42, 1.18), Vector2(-0.18, 0.98), 0.08],
		[Vector2(0.06, 0.82), Vector2(-0.42, 0.05), 0.11], [Vector2(0.14, 0.82), Vector2(0.17, 0.05), 0.11]],
}
const WALL_SH := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform sampler2D pose : filter_linear, repeat_disable;   // distance to the body, 0.5 = its outline, 1 m over the range
uniform vec3 col = vec3(1.0);
uniform vec2 state = vec2(0.0);    // left / right half: 0 open, 1 hit, -1 miss
uniform float show = 1.0;
uniform float late = 0.0;          // 0..1 once both are known: what fitted bursts, what did not fades
uniform float gold = 0.0;
uniform vec2 dir = vec2(0.0, 1.0);
uniform float off = 1.2;           // of the holes from the middle
varying vec2 p;
void vertex() { p = vec2(UV.x, 1.0 - UV.y) * vec2(5.2, 2.5); }
float hash(vec2 v) { return fract(sin(dot(v, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	bool right = p.x > 2.6;
	vec2 cell = floor(p / 0.1);
	vec2 q = vec2(p.x - 2.6 + (right ? -off : off) + 1.3, p.y);
	float d = texture(pose, vec2(q.x / 2.6, 1.0 - q.y / 2.5)).r - 0.5;
	float st = right ? state.y : state.x;
	vec3 c = st < -0.5 ? vec3(1.0, 0.03, 0.02) : (st > 0.5 ? mix(vec3(1.0), col, 0.3) : col);
	c = mix(c, vec3(1.0, 0.62, 0.08), gold);
	vec2 g = abs(fract(p / 0.1) - 0.5);
	float led = 1.0 - 0.7 * step(0.38, max(g.x, g.y));
	float rim = step(p.x, 0.06) + step(5.14, p.x) + step(p.y, 0.06) + step(2.44, p.y);
	vec2 w = p - vec2(2.6, 1.75);                        // the key, between the two
	vec2 r = vec2(abs(dot(w, vec2(-dir.y, dir.x))), dot(w, dir)) / 0.8;
	float key = max(step(r.x, 0.34 - r.y) * step(0.0, r.y), step(r.x, 0.12) * step(-0.34, r.y) * step(r.y, 0.01)) * (1.0 - late);
	float line = step(d, 0.07);
	float a = max(0.42 * led, max(line, min(rim, 1.0)));
	if (d < 0.0) a = st < -0.5 ? 0.45 : 0.0;             // the hole: shut when it did not fit
	if (st > 0.5 && hash(cell) < late * 1.6) a = 0.0;
	a = max(a, key);
	ALBEDO = mix(c * 0.75, mix(c, vec3(1.0), 0.65 * (1.0 - late)), max(line, key));
	ALPHA = a * show * (st > 0.5 ? 1.0 : 1.0 - late);
}"

var _walls := {}                # beat -> MeshInstance3D
var _pics := {}
var _line: StandardMaterial3D

func _stands() -> Array:
	return [Vector3(X, 0, Z), Vector3(-X, 0, Z), 0.0]

func _steps() -> Array:   # one wall a second, so none hides the next; the last beat as in STEPS
	return range(4, 39, 2)

func _build() -> void:
	faces_camera = false
	led = 0.12
	led_mode = 3
	cam.fov = 60.0
	var sh := Shader.new()
	sh.code = WALL_SH
	for d: String in DIRS:
		_pics[d] = _picture(d)
	for c: Dictionary in cues:
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("pose", _pics[c.dir])
		m.set_shader_parameter("off", X)
		var l := (COL[c.dir] as Color).srgb_to_linear()
		m.set_shader_parameter("col", Vector3(l.r, l.g, l.b))
		var u: Vector2 = Vector2.UP.rotated(TURN[c.dir])
		m.set_shader_parameter("dir", Vector2(u.x, -u.y))
		var q := QuadMesh.new()
		q.size = SIZE
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation.y = PI       # towards the camera, which looks along +z
		mi.visible = false
		add_child(mi)
		_walls[c.beat] = mi
	var bm := BoxMesh.new()        # the line on the floor
	bm.size = Vector3(SIZE.x + 0.4, 0.02, 0.09)
	_line = StandardMaterial3D.new()
	_line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = _line
	var li := MeshInstance3D.new()
	li.mesh = bm
	add_child(li)
	li.global_position = floor_at + Vector3(0, 0.04, _line_z())
	var lamp := SpotLight3D.new()
	lamp.spot_range = 8.0
	lamp.spot_angle = 42.0
	lamp.light_energy = 2.2
	add_child(lamp)
	lamp.look_at_from_position(floor_at + Vector3(0, 3.6, -4.2), floor_at + Vector3(0, 0.9, Z))
	_look(0.0)

# How far every pixel of half a wall is from the body in that pose.
func _picture(dir: String) -> ImageTexture:
	var limbs: Array = POSES[dir]
	var im := Image.create(52, 50, false, Image.FORMAT_R8)
	for y in 50:
		for x in 52:
			var p := Vector2((x + 0.5) * PX - 1.3, 2.5 - (y + 0.5) * PX)
			var d := 1.0
			for l: Array in limbs:
				d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, l[0], l[1])) - float(l[2]))
			var v := clampf(d - 0.03 + 0.5, 0.0, 1.0)   # a little room round the body
			im.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(im)

# Where a wall is on its beat; at that speed it is at the dancers LAND later.
func _line_z() -> float:
	var steps := LAND / BEAT / AHEAD
	return (Z + WALL_Z * steps) / (1.0 + steps)

func _look(_dt: float) -> void:
	var first := true
	for c: Dictionary in cues:
		var mi: MeshInstance3D = _walls[c.beat]
		var k: float = c.beat - beat
		var late: float = now() - maxf(c.done_at, c.beat * BEAT + LAND) if c.done else 0.0   # bursts as it goes through them
		mi.visible = k < AHEAD and (not c.done or late < GONE) and _phase == "dance" or (c.done and late < GONE)
		if not mi.visible:
			continue
		var m: ShaderMaterial = mi.material_override
		var z := _line_z() + maxf(k, -0.6 if not c.both else -2.0) * (WALL_Z - _line_z()) / AHEAD
		mi.global_position = floor_at + Vector3(0, SIZE.y * 0.5 + 0.03, z)
		var st := [clampf(ceilf(c.mine) if c.mine >= 0.0 else 0.0, 0.0, 1.0) if c.mine != 0.0 else -1.0, clampf(ceilf(c.mate) if c.mate >= 0.0 else 0.0, 0.0, 1.0) if c.mate != 0.0 else -1.0]
		m.set_shader_parameter("state", Vector2(st[side], st[1 - side]))
		var show := smoothstep(AHEAD, AHEAD - 0.4, k) * (1.0 if first or c.done else 0.5)
		if c.done:
			m.set_shader_parameter("late", clampf(late / GONE, 0.0, 1.0))
			m.set_shader_parameter("gold", 1.0 if c.both else 0.0)
			mi.scale = Vector3.ONE * (1.0 + (maxf(late, 0.0) * 0.9 if c.both else 0.0))
		else:
			first = false
		m.set_shader_parameter("show", show)
	_line.albedo_color = Color(0.55, 0.55, 0.6).lerp(GOLD, exp(-fposmod(beat, 1.0) * 3.0))
	var a := beat * PI / 16.0
	cam.global_position = floor_at + Vector3(0.35 * sin(a), 2.0 + 0.1 * cos(a), -4.2)
	cam.look_at(floor_at + Vector3(0, 1.12, 1.0))
	cam.rotation.x += 0.05 * flash(false, 0.35) * sin(now() * 50.0)
	cam.fov = 60.0 + 4.0 * flash(true, 0.35)

func _hud() -> void:
	for i in 2:
		var who := me if i == 0 else mate
		if who == null or not is_instance_valid(who):
			continue
		var feet := on_screen(who.global_position)
		text(feet + Vector2(0, 9), "YOU" if i == 0 else mate_name, 8, Color.WHITE if i == 0 else Color(0.8, 0.8, 0.85), 1)
		word(i, Vector2(feet.x, 74), 1, 12)
	clock_and_misses(Vector2(156, 17))
	draw_verdict(54)
	if _phase == "dance" and combo > 1:
		text(Vector2(160, 36), "%d IN A ROW" % combo, 12, Color.WHITE, 1)
	announce(118.0 if _phase == "over" else 46.0, 233.0)
