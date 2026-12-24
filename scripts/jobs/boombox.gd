# The FUN meter of organs.gd: the menu's boombox (menu/things.gd stereo()), rebuilt in HUD pixels so that the three meter
# styles apply to it. It does not spin. The LED columns between the speakers jump to the beat around the fun value;
# happy it dances, from fun 82 it goes wild (full at 95), sad it droops and its lamps go out, near 0 it burns.
# organs.gd calls set_state().
extends Node3D

const BEAT := 2.0            # beats per s
const LAMPS := [-19.0, -11.5, -4.0, 4.0, 11.5, 19.0]
const PARTY := [Color(1.0, 0.1, 0.6), Color(0.1, 0.9, 1.0), Color(1.0, 0.9, 0.1), Color(0.3, 1.0, 0.2)]

const METER := """
shader_type spatial;
render_mode unshaded;
uniform float h[5];
uniform float low = 0.0;
void fragment() {
	vec2 p = vec2(UV.x * 16.0, (1.0 - UV.y) * 21.0);
	vec3 c = vec3(0.015);
	float x = p.x - 0.5;
	if (x >= 0.0 && x < 15.0 && mod(x, 3.0) < 2.0 && mod(p.y, 3.0) < 2.0) {
		int col = int(x / 3.0);
		float row = floor(p.y / 3.0);
		vec3 lit = row < 3.0 ? vec3(0.05, 1.0, 0.1) : (row < 5.0 ? vec3(1.0, 0.8, 0.0) : vec3(1.0, 0.06, 0.02));
		lit = mix(lit, vec3(1.0, 0.16, 0.06), low);   // low is never green
		c = row + 0.5 < h[col] ? lit : lit * mix(0.2, 0.12, low) + 0.03;   // unlit lamps stay visible: the whole scale can be read
	}
	ALBEDO = pow(c, vec3(2.2));
}
"""

var _px: float               # world units per HUD pixel
var _style: int
var _organs: Object          # organs.gd: its mesh and material helpers
var _body := Node3D.new()    # everything that hops, squashes and tilts
var _front := Node3D.new()
var _handle := Node3D.new()
var _antenna := Node3D.new()
var _speakers: Array[Node3D] = []
var _lamps: Array[StandardMaterial3D] = []
var _flames: Array[MeshInstance3D] = []
var _smoke: Array[MeshInstance3D] = []
var _notes: Array[Node3D] = []
var _case_mats: Array[ShaderMaterial] = []
var _liquid: ShaderMaterial
var _meter: ShaderMaterial
var _edges: Array[StandardMaterial3D] = []
var _more_notes: Array[Node3D] = []
var _party := 0.0            # 0..1, follows the value over half a second, so the wild dance never snaps on or off
var _last_t := -99.0

func setup(organs: Object, style: int, px: float) -> void:
	_organs = organs
	_style = style
	_px = px
	add_child(_body)
	_body.add_child(_front)
	var silver := Color(0.52, 0.55, 0.64)
	var dark := Color(0.06, 0.06, 0.08)
	var grey := Color(0.24, 0.25, 0.3)

	var rows := []
	for i in 9:
		var x := -23.0 + i * 5.75
		var end := i == 0 or i == 8
		rows.append([x * px, (26.5 if end else 28.0) * px, (1.0 if end else 0.0) * px, (4.0 if end else 6.0) * px])
	var case_mesh: ArrayMesh = _organs._loft_x(rows, 8 if style == 1 else 20, 0.3, style > 1)
	if style < 3:
		_case_mats.append(_mesh(_body, case_mesh, silver))
	else:
		_liquid = _organs._material(_organs.LIQUID, silver, Color.GREEN, Color.WHITE)
		_liquid.set_shader_parameter("bubbles", true)
		_instance(_body, case_mesh, _liquid)
		var glass: ShaderMaterial = _organs._material(_organs.GLASS, Color(0.45, 0.5, 0.62), Color.WHITE, Color.WHITE)
		glass.set_shader_parameter("body", 0.3)
		_instance(_body, case_mesh, glass)
		_case_mats.append(glass)
		for y: float in [0.5, 27.5]:   # the bright edges of the glass case
			_edges.append(_box(_body, Vector3(0, y, 6.3), Vector3(44, 1.4, 1), Color(0.85, 0.9, 1.0)).material_override)
		for x: float in [-22.5, 22.5]:
			_edges.append(_box(_body, Vector3(x, 14, 6.3), Vector3(1.4, 27, 1), Color(0.85, 0.9, 1.0)).material_override)

	# handle and antenna: what changes the outline
	_handle.position = Vector3(-3, 28, 0) * px
	_body.add_child(_handle)
	for x: float in [-12.0, 12.0]:
		_box(_handle, Vector3(x, 2.5, 0), Vector3(2.6, 6, 3), grey)
	_box(_handle, Vector3(0, 5.5, 0), Vector3(27, 2.6, 3), grey)
	_antenna.position = Vector3(19, 28, -2) * px
	_body.add_child(_antenna)
	_box(_antenna, Vector3(0, 6, 0), Vector3(1.3, 12, 1.3), Color(0.75, 0.78, 0.85))
	_box(_antenna, Vector3(0, 12, 0), Vector3(2.6, 2.6, 2.6), Color(1.0, 0.25, 0.15))

	var sides := 8 if style == 1 else 20
	for s: float in [-1.0, 1.0]:
		var sp := Node3D.new()
		sp.position = Vector3(s * 15.5, 11.5, 6) * px
		_front.add_child(sp)
		_speakers.append(sp)
		var z := 0.5
		for ring: Array in [[7.3, dark], [6.2, Color(0.7, 0.73, 0.8)], [5.0, dark], [3.4, grey], [1.5, Color(0.8, 0.82, 0.9)]]:
			var c := CylinderMesh.new()
			c.top_radius = float(ring[0]) * px
			c.bottom_radius = c.top_radius
			c.height = px
			c.radial_segments = sides
			c.rings = 0
			var mi := _instance(sp, c, null)
			mi.rotation.x = PI / 2
			mi.position.z = z * px
			mi.material_override = _flat(ring[1])
			z += 0.4

	var panel := QuadMesh.new()
	panel.size = Vector2(16, 21) * px
	_meter = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = METER
	_meter.shader = sh
	_instance(_front, panel, _meter).position = Vector3(0, 12.5, 7.2) * px

	for x: float in LAMPS:
		var mi := _box(_front, Vector3(x, 24.8, 6.6), Vector3(4, 2.6, 1), Color.BLACK)
		_lamps.append(mi.material_override)

	for i in 4:
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = 5.0 * px
		c.height = 14.0 * px
		c.radial_segments = 5
		c.rings = 0
		var f := _instance(_body, c, _flat(Color(1.0, 0.45, 0.0)))
		_flames.append(f)
		var core := MeshInstance3D.new()
		core.mesh = c
		core.material_override = _flat(Color(1.0, 0.95, 0.2))
		core.scale = Vector3(0.5, 0.55, 0.5)
		core.position = Vector3(0, -2.0, 3.0) * px
		f.add_child(core)
	for i in 4:
		_smoke.append(_box(self, Vector3.ZERO, Vector3(4, 4, 2), Color(0.3, 0.29, 0.3)))
	for i in 2:
		_notes.append(_note(PARTY[i]))
	for i in 4:
		_more_notes.append(_note(PARTY[(i + 2) % PARTY.size()]))

func _note(col: Color) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	_box(n, Vector3(0, 0, 0), Vector3(3.6, 2.8, 1), col)
	_box(n, Vector3(1.3, 3.5, 0), Vector3(1.2, 6, 1), col)
	_box(n, Vector3(2.8, 6, 0), Vector3(2.4, 1.4, 1), col)
	n.visible = false
	return n

func _flat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _instance(on: Node3D, mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	on.add_child(mi)
	return mi

# at, size in HUD pixels
func _box(on: Node3D, at: Vector3, box_size: Vector3, col: Color) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = box_size * _px
	var mi := _instance(on, b, _flat(col))
	mi.position = at * _px
	return mi

func _mesh(on: Node3D, mesh: Mesh, col: Color) -> ShaderMaterial:
	var m: ShaderMaterial = _organs._material(_organs.SOLID, col, col, col)
	m.set_shader_parameter("dithered", _style == 2)
	m.set_shader_parameter("glint", _style == 2)
	m.set_shader_parameter("facets", false)
	_instance(on, mesh, m)
	return m

# 1 on a beat, 0 a little before and after it
func _land(d: float) -> float:
	return pow(maxf(0.0, 1.0 - d / 0.22), 2.0)

# The wild dance, one move per 4 beats; u: beats since the move began, m: 1 or -1 mirrors it.
# Returns [x, y (HUD pixels), width, height, yaw, roll, pitch]. All moves touch the ground on whole beats.
func _move(kind: int, u: float, m: float) -> Array[float]:
	var f := fposmod(u, 1.0)
	var air := sin(PI * f)
	var land := _land(minf(f, 1.0 - f))
	var side := m * (1.0 if posmod(floori(u), 2) == 0 else -1.0)
	var x := 0.0
	var h := 0.0
	var sx := 1.0
	var sy := 1.0
	var yaw := 0.22
	var roll := 0.0
	var pitch := 0.0
	match kind:
		0:   # big jumps, the fourth the biggest
			h = (29.0 if posmod(floori(u), 4) == 3 else 21.0) * pow(air, 0.8)
			sx = 1.0 - 0.15 * air + 0.02 * land
			sy = 1.0 + 0.16 * air - 0.24 * land
			roll = 0.19 * air * side
		1:   # stomping from side to side
			var to := clampf(1.6 * cos(PI * u), -1.0, 1.0) * m
			x = 2.0 * to
			h = 9.0 * air
			sx = 0.85 + 0.02 * land
			sy = 1.0 + 0.12 * air - 0.22 * land
			roll = -0.17 * to
		2:   # the twist
			var turn := sin(PI * u) * m
			h = 13.0 * air
			sx = 1.0 - 0.08 * air + 0.01 * land
			sy = 1.0 + 0.1 * air - 0.2 * land
			yaw += 0.48 * turn
			roll = 0.13 * turn
			pitch = -0.12 * air
		3:   # shimmy, shimmy, then one huge jump
			if u > 2.0 and u < 4.0:
				var k := (u - 2.0) / 2.0
				var up := sin(PI * k)
				land = _land(minf(u - 2.0, 4.0 - u))
				h = 34.0 * 4.0 * k * (1.0 - k)
				sx = 1.0 - 0.18 * up + 0.02 * land
				sy = 1.0 + 0.16 * up - 0.24 * land
				yaw += 0.45 * sin(TAU * k) * m
				roll = 0.2 * sin(TAU * k) * m
			else:
				var w := sin(TAU * u) * m
				x = 2.5 * w
				h = 5.0 * absf(w)
				sx = 0.88 + 0.06 * land
				sy = 1.0 - 0.2 * land
				roll = 0.14 * w
	# roll about the middle of the case, the lower corner staying above the ground
	return [x + sin(roll) * 14.0 * sy, h + 23.0 * sx * absf(sin(roll)), sx, sy, yaw, roll, pitch]

func _wild(beat: float) -> Array[float]:
	var phrase := floori(beat / 4.0)
	var u := beat - phrase * 4.0
	var pose := _move(posmod(phrase, 4), u, 1.0 if posmod(phrase, 8) < 4 else -1.0)
	if u < 0.5:   # out of the move before
		var old := _move(posmod(phrase - 1, 4), u + 4.0, 1.0 if posmod(phrase - 1, 8) < 4 else -1.0)
		var w := smoothstep(0.0, 0.5, u)
		for i in pose.size():
			pose[i] = lerpf(old[i], pose[i], w)
	return pose

# v: fun 0..100, t: s, base: where its feet stand
func set_state(v: float, t: float, base: Vector3) -> void:
	var dance := smoothstep(55.0, 78.0, v)
	var nod := smoothstep(32.0, 48.0, v) * (1.0 - dance)
	var sad := 1.0 - smoothstep(22.0, 46.0, v)
	var burn := 1.0 - smoothstep(7.0, 22.0, v)
	var beat := t * BEAT
	var kick := pow(1.0 - fposmod(beat, 1.0), 3.0)
	var sway := sin(PI * beat)
	var want := smoothstep(82.0, 95.0, v)
	var dt := t - _last_t
	_party = want if dt < 0.0 or dt > 0.5 else move_toward(_party, want, dt * 1.8)
	_last_t = t
	var party := _party
	var phase := fposmod(beat, 1.0)

	position = base
	var hop := dance * absf(sway) * 4.0 + nod * absf(sway) * 1.2
	var squash := 1.0 - dance * 0.16 * kick - nod * 0.04 * kick - sad * 0.1
	var at := Vector2(dance * sway * 1.5, hop)
	var grow := Vector2(1.0 + (1.0 - squash) * 0.45, squash)
	var turn := Vector3(nod * 0.08 * kick + sad * 0.12, 0.22, dance * sway * 0.15 - sad * 0.09)
	if party > 0.0:
		var p := _wild(beat)
		at = at.lerp(Vector2(p[0], p[1]), party)
		grow = grow.lerp(Vector2(p[2], p[3]), party)
		turn = turn.lerp(Vector3(p[6], p[4], p[5]), party)
	_body.position = Vector3(at.x, at.y, 0) * _px
	_body.scale = Vector3(grow.x, grow.y, 1.0)
	_body.rotation = turn

	# whipping: the antenna lags behind the beat, the handle flies off its posts after each landing
	var fling := sin(PI * minf(phase / 0.6, 1.0))
	_handle.rotation.z = lerpf(-sad * 0.13 - burn * 0.08, 0.2 * sin(PI * beat) * fling, party)
	_handle.position.y = (28.0 - sad * 2.0 - burn * 2.0 + party * 4.0 * fling) * _px
	_antenna.rotation.z = lerpf(dance * sin(TAU * beat) * 0.25 + sad * 1.25 + burn * 0.6, 0.25 + 0.65 * sin(TAU * beat - 1.3), party)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var pump := pow(0.5 + 0.5 * cos(TAU * (beat - 0.25 + i * 0.5)), 3.0)   # left, right, in the air
		var wide := lerpf(1.0 + dance * 0.2 * kick + nod * 0.06 * kick, 0.92 + 0.3 * pump, party)
		_speakers[i].scale = Vector3(1, 1, 1) * wide
		_speakers[i].scale.y *= 1.0 - sad * 0.14
		_speakers[i].position.x = s * (15.5 + party * 0.6 * pump) * _px
		_speakers[i].position.y = (11.5 - sad * (1.0 if i == 0 else 2.5)) * _px
		_speakers[i].rotation.z = s * sad * 0.3
	_front.scale.y = 1.0 - burn * 0.18

	# a new colour on every beat, bright as it lands
	var light: Color = PARTY[posmod(floori(beat), PARTY.size())]
	var flash := party * (1.0 - smoothstep(0.25, 0.7, phase))
	for m in _edges:
		m.albedo_color = Color(0.85, 0.9, 1.0).lerp(light, party * (0.6 + 0.4 * flash))

	var heat := Color(0.55, 0.07, 0.02)
	for m in _case_mats:
		m.set_shader_parameter("melt", burn * 9.0 * _px)
		var cool := Color(0.45, 0.5, 0.62) if _style == 3 else Color(0.52, 0.55, 0.64)
		m.set_shader_parameter("base", cool.lerp(heat, clampf(sad * 0.45 + burn * 0.55 + burn * 0.15 * sin(t * 9.0), 0.0, 1.0)).lerp(light, flash))

	var heights := PackedFloat32Array()
	for i in 5:
		var jump := sin(t * (11.3 + i * 2.9) + i * 1.7) * 0.6 + sin(t * (6.1 + i * 1.3) + i * 4.0) * 0.4
		var amp := 0.25 + 0.6 * sin(PI * clampf(v / 100.0, 0.05, 0.95))   # small: the height is the value
		var h := v / 100.0 * 7.0 + jump * amp + kick * 0.3 + 0.25
		if v < 1.0 or (v < 15.0 and i == int(t * 7.0) % 5):   # flickering
			h = 0.0
		heights.append(clampf(h, 0.0, 7.0))
	_meter.set_shader_parameter("h", heights)
	_meter.set_shader_parameter("low", 1.0 if v < 35.0 else 0.0)

	var burning_lamps := roundi(clampf((v - 8.0) / 34.0, 0.0, 1.0) * 6.0)
	for i in _lamps.size():
		var c := Color(0.09, 0.08, 0.09)
		if v > 68.0:
			c = PARTY[posmod(i + int(beat * (4.0 if party > 0.5 else 2.0)), PARTY.size())]
		elif i < burning_lamps:
			c = Color(1.0, 0.82, 0.35) if v >= 35.0 else Color(1.0, 0.18, 0.08)
		_lamps[i].albedo_color = c

	if _liquid != null:
		var col := Color(0.1, 0.75, 0.2) if v >= 55.0 else (Color(0.9, 0.65, 0.05) if v >= 35.0 else Color(0.85, 0.1, 0.05))
		_liquid.set_shader_parameter("fill", col.darkened(0.4).lerp(light.darkened(0.15), flash))   # the sound meter is what one reads first
		_liquid.set_shader_parameter("line", col.lerp(Color.WHITE, 0.55))
		_liquid.set_shader_parameter("level", -9.0 if v < 0.5 else base.y + (at.y + v / 100.0 * 28.0 * grow.y) * _px)
		_liquid.set_shader_parameter("t", t)

	for i in _flames.size():
		var f := _flames[i]
		f.visible = burn > 0.05
		var lick := 0.75 + 0.35 * sin(t * (13.0 + i * 3.1) + i * 2.0)
		var tall := burn * lick * (1.15 if i % 2 == 0 else 0.75)
		f.scale = Vector3(burn, tall, burn)
		f.position = Vector3(-18.0 + i * 11.0 + sin(t * 8.0 + i) * 0.8, 25.0 - burn * (5.0 if i in [1, 2] else 2.0) + 7.0 * tall, 4.0) * _px
	var smoking := 1.0 - smoothstep(12.0, 36.0, v)
	for i in _smoke.size():
		var age := fposmod(t * 0.8 + i * 0.25, 1.0)
		_smoke[i].visible = smoking > 0.05
		_smoke[i].position = Vector3(-12.0 + i * 8.0 + sin(age * 6.0 + i) * 3.0, 30.0 + age * 12.0, -3.0) * _px
		_smoke[i].scale = Vector3.ONE * smoking * (0.5 + age * 0.9) * (1.0 - smoothstep(0.8, 1.0, age))
	var flying := smoothstep(68.0, 85.0, v)
	for i in _notes.size():
		var age := fposmod(t * 0.9 + i * 0.5, 1.0)
		var side := -1.0 if i == 0 else 1.0
		_notes[i].visible = flying > 0.05
		_notes[i].position = Vector3(side * (17.0 + age * 5.0 + sin(age * 7.0) * 1.5), 30.0 + age * 9.0, 8.0) * _px
		_notes[i].scale = Vector3.ONE * flying * (1.0 - smoothstep(0.75, 1.0, age))
	for i in _more_notes.size():   # thrown up behind the box, never over the meter
		var age := fposmod(t * 0.8 + i * 0.27, 1.0)
		var side := -1.0 if i % 2 == 0 else 1.0
		_more_notes[i].visible = party > 0.05
		_more_notes[i].position = Vector3(side * (8.0 + age * (9.0 + i) + sin(age * 8.0 + i) * 2.0), 24.0 + age * (40.0 + i * 3.0), -9.0) * _px
		_more_notes[i].scale = Vector3.ONE * party * 1.25 * (1.0 - smoothstep(0.8, 1.0, age))
