# Breakdown (party.meltdown): the shower offers "Cry in the shower". The view glides in (on a camera of its own; the
# player's body does not move), the door shuts, the water runs, a few self-pitying lines, then party.calm_down().
# Not a job: no ticket, no random event. Esc (or anybody else taking the stage) cuts it short and nothing is gained.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Garage := preload("res://scripts/garage.gd")
const NET := ["net_cried"]   # a friend's scene runs on their computer, what it does is booked here

const LINES := [
	"It's fine. It's just beer pong.",
	"Who even invited these people?",
	"Nobody ever thanks the guy with the trash bag.",
	"I bought the good napkins. Nobody noticed.",
	"Someone called my playlist \"interesting\".",
	"I said \"make yourselves at home\". They did.",
	"There is a sock in the punch. Whose sock.",
	"I just wanted one nice evening. ONE.",
	"Why is there always someone in the kitchen?",
	"Nico has a room. I have a shower.",
	"I hoovered. Before. Like an idiot.",
	"Seventy people, and not one brought ice.",
	"This is shampoo in my eyes. Only shampoo.",
	"I am a great host. A great, wet host.",
	"My mum would have known where the coasters are.",
]
const T_IN := 1.2       # s: glide in
const T_SHUT := 1.9     # door shut, water on
const T_DOWN := 3.2     # the view has sunk to the feet
const T_LINES := [1.9, 3.8, 5.7]
const T_UP := 7.6       # water off, rise
const T_OUT := 8.3      # door open again, glide out
const T_END := 9.3
const BLUR := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float wet = 0.0;
uniform float sob = 0.0;
float rnd(float n) { return fract(sin(n * 91.7) * 4375.5); }
void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV + vec2(sin(TIME * 31.0) * 1.5, sin(TIME * 23.0) * 2.0) * px * sob;
	// drops running down the glass of the eye: each column of 7 px has its own
	float col_id = floor(SCREEN_UV.x / (px.x * 7.0));
	float speed = 0.25 + rnd(col_id) * 0.5;
	float head = fract(TIME * speed + rnd(col_id + 7.0)) * 1.5 - 0.2;
	float x = abs(fract(SCREEN_UV.x / (px.x * 7.0)) - 0.5 - 0.25 * sin(SCREEN_UV.y * 21.0 + col_id));
	float tail = head - SCREEN_UV.y;
	float drop = step(0.62, rnd(col_id + 3.0)) * step(x, 0.2) * step(0.0, tail) * step(tail, 0.22) * wet;
	uv.y -= drop * px.y * 5.0;
	vec3 c = vec3(0.0);
	float r = (0.6 + 2.2 * sob) * wet;
	for (int i = -1; i <= 1; i++)
		for (int j = -1; j <= 1; j++)
			c += texture(screen, (floor((uv + vec2(float(i), float(j)) * px * r) / px) + 0.5) * px).rgb;
	c /= 9.0;
	c = mix(c, c * vec3(0.82, 0.92, 1.15), wet);
	c += vec3(0.16, 0.2, 0.26) * drop * (1.0 - tail / 0.22);
	vec2 d = SCREEN_UV - 0.5;
	c *= 1.0 - wet * 0.9 * smoothstep(0.1, 0.5, dot(d, d));
	COLOR = vec4(c, 1.0);
}
"""

var random := false
var jobs: Node
var _spot: Area3D
var _shower: Node3D
var _door: Node3D
var _active := false
var _t := 0.0
var _player: Node
var _cam: Camera3D
var _from := Transform3D.IDENTITY
var _arms := true
var _door_t := 0.0
var _set: Node3D          # water, steam and feet, a child of the shower
var _drops: Array[CPUParticles3D] = []
var _layer: CanvasLayer
var _mat: ShaderMaterial
var _label: Label
var _water: AudioStreamPlayer
var _lines: Array = []
var _said := 0
var _sounds := 0
var _cried := false
var _once := false        # co-op client: one scene, then this node goes
var _by: Node             # co-op host: the friend who is in there

func setup(j: Node) -> void:
	jobs = j

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _find_shower() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "shower" and not n.is_queued_for_deletion():
			return n as Node3D
	return null

func _process(dt: float) -> void:
	var party := _party()
	if _once:
		if _active:
			_run(dt)
		else:
			queue_free()
		return
	if _by != null and (not is_instance_valid(_by) or Net.state(_by).stage != "cry"):
		_by = null
	var want: bool = party != null and not _active and Net.players().any(func(p: Node) -> bool: return Net.state(p).meltdown)
	if want and (_spot == null or not is_instance_valid(_spot)):
		var s := _find_shower()
		if s != null:   # a slab just in front of the glass and the door's handle
			_spot = Hotspot.make(s, Vector3(1.13, 1.9, 0.06), Vector3(0.08, 1.05, 0.52), _cry, "Cry in the shower")
			_shower = s
	elif not want and _spot != null:
		_drop_spot()
	if _active:
		_run(dt)

func _drop_spot() -> void:
	if is_instance_valid(_spot):
		_spot.collision_layer = 0   # gone for this frame's raycasts, too
		_spot.queue_free()
	_spot = null

# Co-op client: the host sends this computer's player into the shower.
func play_here(j: Node) -> void:
	_once = true
	jobs = j
	_shower = _find_shower()
	if _shower != null:
		_cry()
	if not _active:
		Net.ask_stage("cry", false)

# ... what the scene does, booked on the host.
func net_cried() -> void:
	_party().event("cried")
	_party().calm_down()

func _cry() -> void:
	var party := _party()
	var player := Net.who()
	if party == null or player == null or not party.meltdown:
		return
	if _active or _by != null:
		if player != (_player if _active else _by):
			Net.flash(player, "Somebody is in there", 2.0)
		return
	if jobs.busy or jobs.locked or player.frozen or player.get("_sitting") == true or not party.take_stage("cry"):
		Net.flash(player, "Not now. Hold it in.", 2.0)
		return
	if not Net.is_local(player):
		_by = player
		Garage.tell(get_tree(), "cry", [Net.id_of(player)])
		return
	_active = true
	_cried = false
	_t = 0.0
	_said = 0
	_sounds = 0
	_player = player
	_drop_spot()
	var hud := jobs.get_node_or_null("hud")
	if hud != null:
		hud.flash("", 0.0)
	var phone := jobs.get_node_or_null("phone")
	if phone != null and phone.get("open") == true:
		phone.call("_set_open", false)
	player.frozen = true
	player.velocity = Vector3.ZERO
	_arms = bool(player.get("_arms_shown"))
	player.show_arms(false)   # whatever is held stays held, just out of sight
	var eye: Camera3D = player.cam
	_from = eye.global_transform
	_cam = Camera3D.new()
	_cam.near = 0.05
	_cam.fov = 70.0
	_cam.cull_mask = eye.cull_mask
	add_child(_cam)
	_cam.global_transform = _from
	_cam.make_current()
	for n: Node in _shower.find_children("*", "Node3D", true, false):
		if "leaf" in n and "sign_" in n:
			_door = n
	if _door != null:   # ours to move from here on
		_door.set_physics_process(false)
		_door_t = float(_door.get("t"))
		if _door_t < 0.05:
			_door.set("sign_", 1.0)
	_lines = LINES.duplicate()
	_lines.shuffle()
	_build_screen()

func _build_screen() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 8   # over the fried filter, under the HUD
	add_child(_layer)
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_layer.add_child(copy)
	var shader := Shader.new()
	shader.code = BLUR
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	var r := ColorRect.new()
	r.material = _mat
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(r)
	var top := CanvasLayer.new()
	top.layer = 21
	_layer.add_child(top)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_color", Color(0.82, 0.9, 1.0))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 3)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_label)
	_label.position = Vector2(0, 150)
	_label.size = Vector2(320, 12)

# Camera pose at shower-local `at`, looking at shower-local `look`.
func _pose(at: Vector3, look: Vector3) -> Transform3D:
	return Transform3D(Basis(), _shower.to_global(at)).looking_at(_shower.to_global(look), Vector3.UP)

func _ease(a: float, b: float) -> float:
	return smoothstep(a, b, _t)

func _run(dt: float) -> void:
	var party := _party()
	if party == null or party.stage != "cry" or not is_instance_valid(_shower) or not is_instance_valid(_player):
		_end()
		return
	_t += dt
	# front of the glass, in the doorway, standing inside, sunk over the feet
	var door_way := _pose(Vector3(-0.1, 1.55, 0.66), Vector3(0.1, 1.2, -0.5))
	var inside := _pose(Vector3(0.02, 1.5, 0.3), Vector3(0.15, 1.2, -0.5))
	var down := _pose(Vector3(0.07, 1.14, 0.24), Vector3(0.08, 0.08, 0.02))
	var xf: Transform3D
	if _t < T_IN:
		var u := _ease(0.0, T_IN)
		xf = _from.interpolate_with(door_way, u).interpolate_with(door_way.interpolate_with(inside, u), u)
	elif _t < T_UP:
		xf = inside.interpolate_with(down, _ease(T_SHUT - 0.3, T_DOWN))
	elif _t < T_OUT:
		xf = down.interpolate_with(inside, _ease(T_UP, T_OUT))
	else:
		var u := _ease(T_OUT, T_END)
		xf = inside.interpolate_with(door_way, u).interpolate_with(door_way.interpolate_with(_player.cam.global_transform, u), u)
	# sobs: the shoulders heave
	var heave := 0.0
	for at: float in [2.4, 4.4, 6.3]:
		heave += maxf(0.0, sin((_t - at) * TAU * 2.6)) * exp(-(_t - at) * 2.5) if _t > at else 0.0
	xf.origin.y -= 0.04 * heave
	xf.basis = xf.basis * Basis(Vector3.FORWARD, 0.05 * _ease(T_SHUT, T_DOWN) * (1.0 - _ease(T_UP, T_OUT)))
	_cam.global_transform = xf
	if _set == null and _t >= T_IN and _t < T_UP:
		_water_on()
	if _set != null and _t >= T_UP:
		_water_off()
	var wet := _ease(T_IN, T_SHUT) * (1.0 - _ease(T_UP, T_OUT))
	_mat.set_shader_parameter("wet", wet)
	_mat.set_shader_parameter("sob", clampf(heave, 0.0, 1.0) * wet)
	if _water != null:
		_water.volume_db = lerpf(-40.0, -14.0, _ease(T_IN, T_IN + 0.3))
	var times := [2.4, 4.4, 5.4, 6.3]
	if _sounds < times.size() and _t >= float(times[_sounds]):
		if _sounds == 2:
			Sfx.sniff(self)
		else:
			Sfx.sob(self)
		_sounds += 1
	if _said < T_LINES.size() and _t >= float(T_LINES[_said]):
		_label.position.y = 150.0 + Settings.drop(21, 50)   # under the crosshair, in a tall picture too
		_label.text = _lines[_said]
		_said += 1
	if _t >= T_UP:
		_label.text = ""
		if not _cried:
			_cried = true
			if Net.client():
				Net.ask("cry_job", "net_cried")
				party.calm_down()
			else:
				party.event("cried")
				party.calm_down()
	if _t >= T_END:
		_end()
		var hud := jobs.get_node_or_null("hud")
		if hud != null:
			hud.flash("Okay. Okay. Back to it.", 3.5)

func _physics_process(dt: float) -> void:
	if not _active or _door == null or not is_instance_valid(_door):
		return
	var open := _t < T_IN or _t > T_OUT
	if _t > T_OUT and _door_t <= 0.0:
		_door.set("sign_", 1.0)
	_door_t = move_toward(_door_t, 1.0 if open else 0.0, dt / 0.4)
	_door.get("leaf").rotation.y = float(_door.get("sign_")) * deg_to_rad(95.0) * smoothstep(0.0, 1.0, _door_t)

func _water_on() -> void:
	_set = Node3D.new()
	_shower.add_child(_set)
	_water = Sfx.water(self)
	var head := Vector3(0.2, 1.93, -0.3)
	_drops = [
		_rain(head, Vector3(0.05, 0.0, 0.05), Vector3(-0.1, -1.0, 0.22), 13.0, 110),
		_rain(Vector3(0.05, 1.75, 0.02), Vector3(0.3, 0.05, 0.3), Vector3.DOWN, 3.0, 45),   # what falls past the eyes
	]
	# splashes on the tray
	var sp := _particles(Vector3(0.05, 0.075, -0.03), Vector3(0.32, 0.0, 0.25), 60, 0.25, _box(Vector3(0.012, 0.012, 0.012), Color(0.75, 0.86, 1.0, 0.8)))
	sp.direction = Vector3.UP
	sp.spread = 45.0
	sp.initial_velocity_min = 0.3
	sp.initial_velocity_max = 0.8
	sp.gravity = Vector3(0, -6, 0)
	# steam: soft puffs rising
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.5))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 16
	tex.height = 16
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.4, 0.4)
	var m := _flat(Color(0.85, 0.88, 0.95, 0.22))
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	quad.material = m
	var st := _particles(Vector3(0.05, 0.25, -0.15), Vector3(0.35, 0.1, 0.2), 14, 2.2, quad)
	st.direction = Vector3.UP
	st.spread = 20.0
	st.initial_velocity_min = 0.15
	st.initial_velocity_max = 0.35
	st.gravity = Vector3.ZERO
	# two sad feet: white trainers with a red stripe, jeans shins behind them (under the eyes, so the shoes show)
	for side: float in [-1.0, 1.0]:
		var x := 0.08 + side * 0.105
		var turn := Basis(Vector3.UP, side * 0.3)   # toes in
		_part(Vector3(0.12, 0.08, 0.24), Color(0.85, 0.85, 0.88), Vector3(x, 0.1, 0.03), turn)
		_part(Vector3(0.09, 0.055, 0.05), Color(0.78, 0.78, 0.82), turn * Vector3(0, 0, -0.14) + Vector3(x, 0.09, 0.03), turn)   # toe
		_part(Vector3(0.124, 0.025, 0.09), Color(0.85, 0.16, 0.13), Vector3(x, 0.11, 0.04), turn)
		_part(Vector3(0.07, 0.01, 0.1), Color(0.2, 0.2, 0.24), turn * Vector3(0, 0, -0.04) + Vector3(x, 0.143, 0.03), turn)   # laces
		_part(Vector3(0.095, 0.4, 0.095), Color(0.2, 0.3, 0.52), Vector3(x + side * 0.015, 0.31, 0.2), Basis(Vector3.RIGHT, 0.2))

func _flat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if col.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _box(size: Vector3, col: Color) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	b.material = _flat(col)
	return b

func _part(size: Vector3, col: Color, at: Vector3, turn: Basis) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _box(size, col.darkened(0.15))
	mi.transform = Transform3D(turn, at)
	_set.add_child(mi)

func _particles(at: Vector3, extents: Vector3, n: int, life: float, mesh: Mesh) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = n
	p.lifetime = life
	p.mesh = mesh
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	_set.add_child(p)
	return p

# Falling streaks.
func _rain(at: Vector3, extents: Vector3, dir: Vector3, spread: float, n: int) -> CPUParticles3D:
	var p := _particles(at, extents, n, 0.55, _box(Vector3(0.006, 0.075, 0.006), Color(0.72, 0.85, 1.0, 0.65)))
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = 1.8
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0, -5, 0)
	p.preprocess = 0.1
	return p

func _water_off() -> void:
	if is_instance_valid(_set):
		_set.queue_free()
	_set = null
	_drops.clear()
	if _water != null and is_instance_valid(_water):
		_water.queue_free()
	_water = null

# Everything back as it was; also the way out when cut short.
func _end() -> void:
	if not _active:
		return
	_active = false
	_water_off()
	if _door != null and is_instance_valid(_door):
		_door.set("t", _door_t)
		_door.set("open", _door_t > 0.5)
		_door.set_physics_process(true)
	_door = null
	if is_instance_valid(_cam):
		_cam.queue_free()
	if is_instance_valid(_layer):
		_layer.queue_free()
	var party := _party()
	if is_instance_valid(_player):
		if _player.is_inside_tree():
			_player.cam.make_current()
		_player.show_arms(_arms)
		if party == null or party.stage in ["cry", ""]:   # somebody else's scene keeps the player frozen
			_player.frozen = false
	if party != null:
		party.leave_stage("cry")

func _input(e: InputEvent) -> void:
	if _active and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		_end()
		get_viewport().set_input_as_handled()

func _exit_tree() -> void:
	_end()
