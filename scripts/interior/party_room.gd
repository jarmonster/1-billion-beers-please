# Living room party atmosphere (note 53): sagging rope lights under the beams, the light show and soft haze, and a
# darker/foggier environment blended in while the camera is inside the room.
# The show is one system: PALETTES gives two colours at a time, SECTION beats each; moving heads, washes, LED lines
# and the club parts of props/dj.gd (LED wall, booth front, dance floor: Dj.club_sync) all take them from here.
# With the music off only the rope lights stay, a little brighter.
# Created by living_room.gd (only when level 2 is built).
extends Node3D

const BPS := 2.0                       # same beat as character.gd (120 BPM)
const ROOM_KEY := "2:Living room"      # crowd.party_on key: false while the DJ set is down
const WARM := Color(1.0, 0.62, 0.28)
const Dj = preload("res://scripts/props/dj.gd")
const SECTION := 32.0                  # beats per palette + LED wall pattern (16 s)
const PALETTES := [
	[Color(1.0, 0.08, 0.5), Color(0.0, 0.6, 1.0)],      # magenta / cyan
	[Color(1.0, 0.4, 0.04), Color(0.3, 0.14, 1.0)],     # amber / indigo
	[Color(0.0, 1.0, 0.6), Color(0.5, 0.12, 1.0)],      # mint / violet
	[Color(1.0, 0.04, 0.08), Color(1.0, 0.5, 0.1)],     # red / amber
]
# Environment inside the room
const AMBIENT := Color(0.26, 0.17, 0.4)
const AMBIENT_E := 0.34
const AMBIENT_OFF := Color(0.42, 0.34, 0.32)   # music off: plain dim attic
const FOG := Color(0.07, 0.05, 0.12)
const ROPE_E := 0.25                   # per rope omni while the music plays (x2.2 when it is off)
const FOG_DENSITY := 0.055

# Additive-free soft puff: billboard, faded at its rim, clipped to the room box so it never leaks.
const HAZE_SH := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
uniform vec3 col : source_color = vec3(0.3, 0.2, 0.45);
uniform vec3 lo;
uniform vec3 hi;
varying vec3 wp;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	wp = c + INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 e = smoothstep(vec3(0.0), vec3(0.6), min(wp - lo, hi - wp));
	float r = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	float n = 0.7 + 0.3 * sin(wp.x * 2.3 + TIME * 0.4) * sin(wp.y * 3.1 + wp.z * 1.7 - TIME * 0.3);
	ALBEDO = col;
	ALPHA = r * r * n * e.x * e.y * e.z * smoothstep(0.6, 2.5, -VERTEX.z) * 0.17;
}"

const BEAM_SH := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled;
uniform vec3 col : source_color = vec3(1.0);
uniform float power = 1.0;
uniform vec3 lo;
uniform vec3 hi;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 e = smoothstep(vec3(0.0), vec3(0.3), min(wp - lo, hi - wp));
	float rim = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float t = clamp(UV.y * 2.0, 0.0, 1.0);           // 0 at the lamp, 1 at the floor
	ALBEDO = col;
	ALPHA = (0.1 + 0.9 * (1.0 - t) * (1.0 - t)) * rim * rim * power * e.x * e.y * e.z * smoothstep(0.4, 2.0, -VERTEX.z) * 0.36;
}"

var house: Node3D
var lo := Vector3.ZERO    # room box
var hi := Vector3.ZERO
var ty := 0.0             # underside of the cross ties
var px := 0.0             # purlin x

var _env: Environment
var _saved := {}
var _k := -1.0            # 0 = normal environment, 1 = inside the room
var _party := 1.0
var _spots: Array = []    # [{light, beam mat, pivot}]
var _wash: Array[OmniLight3D] = []   # [from the LED wall (colour a), from the back of the room (colour b)]
var _key: SpotLight3D     # soft light on the DJs
var _ropes: Array[OmniLight3D] = []
var _near := 1.0          # 1 = camera on this floor (the unshadowed show lights would shine through the slab)
var _env_party := -1.0
var day := 0.0            # 1 = daylight outside (acts/daylight.gd): the room is no darker than the others
var _dark := false        # the show has faded out and its lamps are switched off: nothing left to do for them
var rail := Vector3.ZERO  # LED line along the post-and-rail frame: x, y, south end z (living_room.gd)
var _haze: Array = []     # [[node, home]]
var _haze_mat: ShaderMaterial
var _dim: Array = []      # [[house light, energy]] that would shine into the room

func _ready() -> void:
	_build_ropes()
	_build_lines()
	_build_haze()
	_build_spots.call_deferred()   # needs the placed furniture (truss, LED wall, booth)

# ---------- rope lights ----------

func _build_ropes() -> void:
	var za: float = lo.z + 4.2     # the two cross ties (living_room.gd)
	var zb: float = lo.z + 6.5
	var y := ty + 0.03             # ends sink into the wood
	var pu := px - 0.12
	var strings: Array = []        # [from, to, sag]
	for x: float in [lo.x + 0.8, lo.x + 2.8, lo.x + 4.8]:
		strings.append([Vector3(x, y, za), Vector3(x + 0.5, y, zb), 0.45])
	var zs := [lo.z + 0.25, lo.z + 2.2, za, zb, hi.z - 0.3]   # swags along the purlin
	for i in zs.size() - 1:
		strings.append([Vector3(pu, y, zs[i]), Vector3(pu, y, zs[i + 1]), 0.4])
	strings.append([Vector3(lo.x + 1.2, y, za), Vector3(pu, y, lo.z + 1.2), 0.75])
	strings.append([Vector3(lo.x + 3.6, y, za), Vector3(pu, y, lo.z + 2.6), 0.55])
	strings.append([Vector3(lo.x + 2.0, y, zb), Vector3(pu, y, hi.z - 0.6), 0.6])

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulbs: Array[Vector3] = []
	for s: Array in strings:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var sag: float = s[2]
		var n := maxi(8, ceili(a.distance_to(b) / 0.25))
		var prev := a
		for i in range(1, n + 1):
			var p := _hang(a, b, sag, float(i) / n)
			_segment(st, prev, p, 0.012)
			prev = p
		var nb := maxi(3, roundi(a.distance_to(b) / 0.34))
		for i in nb:
			bulbs.append(_hang(a, b, sag, (i + 0.5) / nb) + Vector3(0, -0.04, 0))
	var rope := MeshInstance3D.new()
	rope.mesh = st.commit()
	rope.material_override = _unshaded(Color(0.05, 0.035, 0.025))
	rope.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rope)

	var sm := SphereMesh.new()
	sm.radius = 0.032
	sm.height = 0.08
	sm.radial_segments = 5
	sm.rings = 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	mm.instance_count = bulbs.size()
	for i in bulbs.size():
		mm.set_instance_transform(i, Transform3D(Basis(), bulbs[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _unshaded(Color(1.0, 0.82, 0.45))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

	# The light itself. No shadows: the range stays short enough not to reach the rooms below (floor at lo.y).
	var yl := ty - 0.55
	for p: Vector2 in [Vector2(lo.x + 1.6, za + 1.1), Vector2(lo.x + 4.6, za + 1.1), Vector2(pu - 0.3, lo.z + 1.6),
			Vector2(lo.x + 3.0, lo.z + 2.8), Vector2(pu - 0.3, hi.z - 1.5), Vector2(pu + 1.2, za + 1.2)]:
		var l := _omni(Vector3(p.x, yl, p.y), yl - lo.y + 0.7, ROPE_E, WARM)
		l.omni_attenuation = 0.6
		_ropes.append(l)

# Point t of a sagging rope from a to b (parabola: close enough to a catenary at this sag).
func _hang(a: Vector3, b: Vector3, sag: float, t: float) -> Vector3:
	return a.lerp(b, t) + Vector3(0, -4.0 * sag * t * (1.0 - t), 0)

func _segment(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP).normalized() * r
	var u := s.cross(d).normalized() * r
	var off := [s, u, -s, -u]
	for i in 4:
		var o: Vector3 = off[i]
		var q: Vector3 = off[(i + 1) % 4]
		for v: Vector3 in [a + o, b + o, b + q, a + o, b + q, a + q, a + o, b + q, b + o, a + o, a + q, b + q]:
			st.add_vertex(v)

# ---------- party lights ----------

# LED lines that trace the timber: underside of both cross ties and the purlin, and the room side of the rail.
func _build_lines() -> void:
	var m := Dj.trim(2.0, 0.7)
	for z: float in [lo.z + 4.2, lo.z + 6.5]:
		_line(Vector3(lo.x + 0.07, ty - 0.018, z - 0.016), Vector3(px - 0.15, ty + 0.01, z + 0.016), m)
	_line(Vector3(px - 0.016, ty - 0.058, lo.z + 0.07), Vector3(px + 0.016, ty - 0.03, hi.z - 0.12), m)
	if rail != Vector3.ZERO:
		_line(Vector3(rail.x - 0.02, rail.y - 0.035, lo.z + 0.07), Vector3(rail.x + 0.02, rail.y, rail.z), m)

func _line(a: Vector3, b: Vector3, m: Material) -> void:
	_box(self, (a + b) * 0.5, b - a, m)

# First placed furniture node of `type` in this room, or null.
func _placed(type: String) -> Node3D:
	for id: int in house.furniture:
		var n: Node3D = house.furniture[id]
		if is_instance_valid(n) and n.get_meta("type", "") == type and AABB(lo, hi - lo).has_point(n.global_position + Vector3(0, 0.1, 0)):
			return n
	return null

# Six moving heads: four on the truss, two on the cross tie over the dance floor. Each aims at a point on the floor
# that travels symmetrically about the room axis, so beams and light pools move as one figure.
func _build_spots() -> void:
	var truss := _placed("truss_gate")
	var booth := _placed("dj_table")
	Dj.club_mirror(_placed("led_wall"), booth)
	var cx: float = booth.global_position.x if booth != null else (lo.x + px) * 0.5
	var y := ty - 0.3
	var z := hi.z - 0.6
	if truss != null:
		var top: Vector3 = truss.global_transform * Vector3(0, float((Dj.ITEMS.truss_gate.size as Vector3).y), 0)
		y = top.y - 0.22
		z = top.z
	var za: float = lo.z + 4.2
	var heads := [[Vector3(cx - 2.2, y, z), -1.0, 0], [Vector3(cx + 2.2, y, z), 1.0, 0], [Vector3(cx - 0.75, y, z), -1.0, 1],
		[Vector3(cx + 0.75, y, z), 1.0, 1], [Vector3(cx - 1.9, ty, za), -1.0, 2], [Vector3(minf(cx + 1.6, px - 0.3), ty, za), 1.0, 2]]
	var angle := 13.0
	var length := 6.5
	var cm := CylinderMesh.new()   # visible beam in the haze, as wide as the light cone
	cm.top_radius = 0.05
	cm.bottom_radius = length * tan(deg_to_rad(angle * 0.8))
	cm.height = length
	cm.radial_segments = 12
	cm.rings = 5
	cm.cap_top = false
	cm.cap_bottom = false
	for h: Array in heads:
		var pivot := Node3D.new()
		pivot.position = (h[0] as Vector3) - Vector3(0, 0.14, 0)
		add_child(pivot)
		var l := SpotLight3D.new()     # looks along -z
		l.spot_range = 8.5
		l.spot_angle = angle
		l.spot_angle_attenuation = 0.6
		l.spot_attenuation = 0.45
		l.shadow_enabled = false
		pivot.add_child(l)
		var m := _shader_mat(BEAM_SH)
		var beam := MeshInstance3D.new()
		beam.mesh = cm
		beam.material_override = m
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.rotation.x = PI / 2       # cylinder top at the lamp, opening along -z
		beam.position.z = -length * 0.5
		pivot.add_child(beam)
		# yoke (fixed) and lamp head (turns with the pivot), lens in the beam's colour
		_box(self, pivot.position + Vector3(0, 0.08, 0), Vector3(0.24, 0.12, 0.1), Dj.Prop.mat("stucco", Dj.CAB))
		_box(pivot, Vector3(0, 0, 0.06), Vector3(0.17, 0.17, 0.24), Dj.Prop.mat("stucco", Dj.CAB))
		var lens := _unshaded(Color.BLACK)
		_box(pivot, Vector3(0, 0, -0.062), Vector3(0.12, 0.12, 0.02), lens)
		_spots.append({"light": l, "mat": m, "pivot": pivot, "beam": beam, "lens": lens, "side": h[1], "row": h[2]})
	_wash.append(_omni(Vector3(cx, lo.y + 2.5, z - 1.7), 7.5, 0.0, WARM))
	_wash.append(_omni(Vector3(cx, lo.y + 3.4, lo.z + 1.2), 7.5, 0.0, WARM))
	for w: OmniLight3D in _wash:
		w.omni_attenuation = 0.8
	if booth != null:
		_key = SpotLight3D.new()
		_key.light_color = Color(1.0, 0.86, 0.72)
		_key.spot_range = 5.5
		_key.spot_angle = 24.0
		_key.spot_attenuation = 0.5
		_key.shadow_enabled = false
		add_child(_key)
		_key.look_at_from_position(Vector3(cx, ty - 0.1, lo.z + 6.2), booth.global_transform * Vector3(0, 1.35, -0.75))

func _box(parent: Node3D, at: Vector3, size: Vector3, m: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------- haze ----------

func _build_haze() -> void:
	_haze_mat = _shader_mat(HAZE_SH)
	var q := QuadMesh.new()
	q.size = Vector2(3.6, 2.2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 53
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = _haze_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
		var home := Vector3(lo.x + 1.0 + (i % 5) * (px - lo.x + 1.5) / 4.0, lo.y + rng.randf_range(0.7, 3.6),
			lo.z + 1.2 + fposmod(i * 3.3, hi.z - lo.z - 2.4))
		mi.position = home
		add_child(mi)
		_haze.append([mi, home])

# ---------- update ----------

func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var crowd := get_tree().get_first_node_in_group("crowd")
	var on: bool = crowd == null or bool(crowd.party_on(ROOM_KEY))
	_party = move_toward(_party, 1.0 if on else 0.0, dt * 2.0)

	var beat := t * BPS
	var kick := exp(-fposmod(beat, 1.0) * 2.6)
	# palette: both colours change together at a section boundary, over one beat
	var sec := int(beat / SECTION)
	var now: Array = PALETTES[sec % PALETTES.size()]
	var was: Array = PALETTES[posmod(sec - 1, PALETTES.size())]
	var u := smoothstep(0.0, 1.0, fposmod(beat, SECTION))
	var ca: Color = (was[0] as Color).lerp(now[0], u)
	var cb: Color = (was[1] as Color).lerp(now[1], u)
	var la := ca.srgb_to_linear()
	var lb := cb.srgb_to_linear()
	Dj.club_sync(Vector3(la.r, la.g, la.b), Vector3(lb.r, lb.g, lb.b), fposmod(beat, SECTION * 64.0), kick, _party, sec % 4)

	var cam := get_viewport().get_camera_3d()
	var up := cam != null and cam.global_position.y > lo.y + 0.4
	_near = move_toward(_near, 1.0 if up else 0.0, dt * 3.0)
	var show := _party * _near
	if show > 0.0 or not _dark:   # once more at 0, to switch them off
		_dark = show == 0.0 and not _spots.is_empty()   # (they are built a frame late)
		var cx := _key.position.x if _key != null else (lo.x + px) * 0.5
		var zc: float = lo.z + 4.3                    # figure centre: middle of the dance floor
		var ph := beat * PI / 8.0                     # one figure = 16 beats
		for s: Dictionary in _spots:
			var row: int = s.row
			var side: float = s.side
			var c := cb if row == 1 else ca
			var lit := 1.0 if int(beat) % 2 == row % 2 else 0.5    # rows answer each other on the beat
			var e := (0.45 + 0.55 * kick) * lit * show
			var l: SpotLight3D = s.light
			l.light_color = c
			l.light_energy = e * (4.0 if row == 2 else 7.0)
			l.visible = show > 0.01
			var m: ShaderMaterial = s.mat
			var lc := c.srgb_to_linear()
			m.set_shader_parameter("col", Vector3(lc.r, lc.g, lc.b))
			m.set_shader_parameter("power", (0.3 + 0.7 * e) * show)
			(s.beam as Node3D).visible = l.visible
			(s.lens as StandardMaterial3D).albedo_color = Color(0.03, 0.03, 0.035).lerp(c.lerp(Color.WHITE, 0.45), e)
			var aim := Vector3(cx + side * (1.7 + 1.3 * sin(ph + row * 2.1)), lo.y, zc + 1.5 * cos(ph * (0.5 if row == 1 else 1.0) + row * 1.3))
			if row == 2:
				aim = Vector3(cx + side * (2.2 + 0.9 * cos(ph)), lo.y, zc + 1.2 * sin(ph))
			(s.pivot as Node3D).look_at(aim)
		for i in _wash.size():
			var w := _wash[i]
			w.light_color = (ca if i == 0 else cb).lerp(Color.WHITE, 0.12)
			w.light_energy = (0.55 + 0.45 * kick) * show * (0.9 if i == 0 else 0.6)
			w.visible = show > 0.01
	if _key != null:
		_key.light_energy = lerpf(0.5, 1.6, _party) * _near
		_key.visible = _near > 0.01
	for l: OmniLight3D in _ropes:
		l.light_energy = ROPE_E * lerpf(2.2, 1.0, _party)

	var hc := Color(0.2, 0.17, 0.19).lerp(ca.lerp(cb, 0.5 + 0.5 * sin(beat * PI / 16.0)) * 0.5, 0.6 * _party)
	_haze_mat.set_shader_parameter("col", Vector3(hc.r, hc.g, hc.b))
	for i in _haze.size():
		var mi: Node3D = _haze[i][0]
		var home: Vector3 = _haze[i][1]
		mi.position = home + Vector3(sin(t * 0.13 + i) * 0.8, sin(t * 0.21 + i * 2.0) * 0.2, cos(t * 0.11 + i * 1.3) * 0.6)

	_update_env(dt)

# Darker and foggier while the camera is in the room. The house's ceiling lights of neighbouring rooms have no
# shadows and would shine through walls and floor, so they are faded out too for as long as we are in here.
func _update_env(dt: float) -> void:
	if _env == null:
		_env = get_viewport().find_world_3d().environment
		if _env == null:
			return
		for key: String in ["ambient_light_color", "ambient_light_energy", "fog_light_color", "fog_density"]:
			_saved[key] = _env.get(key)
		var box := AABB(lo, hi - lo)
		for n: Node in get_tree().get_nodes_in_group("house_lights"):
			var l := n as OmniLight3D
			var p := l.global_position
			if p.distance_to(p.clamp(box.position, box.end)) < l.omni_range:
				_dim.append([l, l.light_energy])
	var cam := get_viewport().get_camera_3d()
	var inside := false
	if cam != null:
		var p := cam.global_position
		inside = p.x > lo.x and p.x < hi.x and p.z > lo.z and p.z < hi.z and p.y > lo.y - 0.2 and p.y < hi.y + 2.0
	var target := 1.0 if inside else 0.0
	var k := target if _k < 0.0 else move_toward(_k, target, dt * 2.0)
	if k == _k and _env_party == _party:
		return
	_k = k
	_env_party = _party
	k *= 1.0 - 0.85 * day
	_env.ambient_light_color = (_saved.ambient_light_color as Color).lerp(AMBIENT_OFF.lerp(AMBIENT, _party), k)
	_env.ambient_light_energy = lerpf(_saved.ambient_light_energy, AMBIENT_E, k)
	_env.fog_light_color = (_saved.fog_light_color as Color).lerp(FOG, k)
	_env.fog_density = lerpf(_saved.fog_density, FOG_DENSITY * lerpf(0.4, 1.0, _party), k)
	for d: Array in _dim:
		(d[0] as OmniLight3D).light_energy = float(d[1]) * (1.0 - k)

func _exit_tree() -> void:   # the environment resource outlives a scene reload
	if _env != null:
		for key: String in _saved:
			_env.set(key, _saved[key])

# ---------- helpers ----------

func _omni(pos: Vector3, range_m: float, energy: float, c: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.omni_range = range_m
	l.light_energy = energy
	l.light_color = c
	l.shadow_enabled = false
	add_child(l)
	return l

func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

func _shader_mat(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	m.set_shader_parameter("lo", lo)
	m.set_shader_parameter("hi", hi)
	return m
