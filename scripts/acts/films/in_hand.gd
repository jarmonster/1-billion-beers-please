# Base of the openings seen with your own eyes (open_c, open_d, open_e): a phone fills the picture and a message comes in; the
# view eases back, the phone lies in your left hand; the hand puts it away while the view lifts, and you stand in the house. The last
# picture is the player's own view at start_at(): the arms are copies of the player's and end in their resting pose.
# A film sets `msgs`, `back`, `away`, `eyes` in build() and says where everybody is when the game goes on (mate(), elsewhere()).
extends "res://scripts/acts/films/film.gd"

const SEAMLESS := true
const U := 0.00091                      # m per unit of the phone's picture, which is as big as the one in the game (phone.gd SIZE)
const FACE := Vector2(150, 204)
const THICK := 0.015
const SHARP := 3                        # pixels per unit
const CLOSE := {"fov": 34.0, "wide": 145.0, "wide2": 150.0, "top": 60.0}   # units across the picture first / before it eases back, unit in its middle
const HELD := Vector3(-0.022, -0.034, -0.27)
const HAND_TURN := 62.0                 # degrees the hand leans to the right behind the phone

var eyes: Array = []                    # [[time, eye, yaw, pitch], ...] in degrees; ends at start_at() by itself
var msgs: Array = []                    # {"at", "who" ("" = you), "text", "typing": s before it, "time"}
var back := Vector2(3.6, 5.0)           # from .. to: the phone moves away from the eyes
var away := Vector2(5.6, 6.5)           # from .. to: the hand goes down with it
var pan := Vector3(0, 0, 0)             # from .. to: the close view moves down by z units
var wake := -1.0                        # the lock screen: dark until then. -1 = the chat is open
var player: Node3D
var ph: Node                            # jobs/phone.gd: its boxes, letters and faces
var rig: Node3D                         # what the eyes carry along
var arms: Array = []                    # left, right
var gadget: Node3D
var glow: OmniLight3D
var paper: Control
var _bob := 0.0
var _swing := 0.0
var _eye_was := Vector3.INF
var _doubles := {}                      # who -> node, or Transform3D (nobody sees them)

# Where the player stands when the game goes on.
func start_at() -> Transform3D:
	return Transform3D()

# ---------- for the films ----------

func look(who: String, at: Vector3, yaw := 0.0) -> CharacterBody3D:   # a flatmate who is there when the game goes on, too
	var c := mate(who, at, yaw)
	_doubles[who] = c
	var real := _real(who)
	if real != null:   # the name over the head comes with the game
		for l: Node in real.find_children("*", "Label3D", false, false).filter(func(x: Label3D) -> bool: return x.text == who):
			var tag := l.duplicate()
			tag.set("modulate", Color(1, 1, 1, 0))
			tag.set("outline_modulate", Color(0, 0, 0, 0))
			tag.name = "Tag"
			c.add_child(tag)
	return c

func elsewhere(who: String, at: Vector3, yaw := 0.0) -> void:
	_doubles[who] = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)

func _real(who: String) -> Node3D:
	var crowd := main.get_node_or_null("Crowd")
	return crowd.flatmates.character(who) if crowd != null and crowd.get("flatmates") != null else null

# ---------- the phone and the arms ----------

func play(main_: Node3D, cam_: Camera3D, say_: Callable, fade_: Callable) -> void:
	player = main_.get_node("Player")
	ph = main_.get_node("Jobs/phone")
	super(main_, cam_, say_, fade_)

func set_up() -> void:   # call it at the end of build()
	var end := start_at()
	var yaw := rad_to_deg(end.basis.get_euler().y)
	yaw = eyes[-1][2] + rad_to_deg(angle_difference(deg_to_rad(eyes[-1][2]), deg_to_rad(yaw)))
	for at: float in [length - 0.35, length]:
		eyes.append([at, end * (player.EYE as Vector3), yaw, 0.0])
	for d: Node3D in get_tree().get_nodes_in_group("house_doors"):   # all shut, and so they stay for the game
		if main.is_ancestor_of(d):
			_doors[d] = {"t": 0.0, "yaw": 0.0, "phys": d.is_physics_processing(), "want": 0.0}
			d.set_physics_process(false)
	rig = Node3D.new()
	stage.add_child(rig)
	for i in 2:
		var from: Node3D = [player.arm_l, player.arm_r][i]
		var a: Node3D = from.duplicate()
		rig.add_child(a)
		var fingers: Array = []
		for f: Node3D in from.get_meta("fingers"):
			var g: Node3D = a.get_child(f.get_index())
			fingers.append([g, g.get_child((f.get_meta("tip") as Node3D).get_index()), float(f.get_meta("ph"))])
		var grips: Array = []
		if i == 0:   # the same fingers, bent round a phone (degrees per bone)
			for j in 4:
				var g: Node3D = player._finger(a, Vector3([-0.027, -0.009, 0.009, 0.027][j], 0.006, -0.1 - (0.004 if j in [1, 2] else 0.0)), [0.086, 0.094, 0.088, 0.070][j], 0.0112, ROUND[j], deg_to_rad(float(j - 1) * 2.0), player.skin_mats[0], -1.0)
				grips.append(g)
		var own := func(n: Node) -> Node3D: return a.get_child(n.get_index())
		arms.append({"node": a, "fingers": fingers, "grips": grips, "fore": own.call(from.get_meta("fore")), "ball": own.call(from.get_meta("ball")), "thumb": own.call(from.get_meta("thumbs")[0]),
			"pos": from.get_meta("base_pos"), "rot": from.get_meta("base_rot")})
		(arms[i].thumb as Node3D).visible = true
	_make_phone()
	_place(0.0)

func _shade(unlit: bool) -> Shader:   # the player's: over the world, sorted among themselves
	var sh := Shader.new()
	sh.code = (load("res://shaders/psx_viewmodel.gdshader") as Shader).code.replace("uniform vec2 snap_res = vec2(160.0, 120.0);", "uniform vec2 snap_res = vec2(640.0, 480.0);")
	if unlit:   # and calm letters when it is small: nine samples per pixel
		sh.code = sh.code.replace("specular_disabled, diffuse_lambert_wrap, cull_disabled", "unshaded, cull_disabled").replace("filter_nearest", "filter_linear").replace("ALBEDO = texture(tex, UV).rgb * tint;", "vec3 c = vec3(0.0);\n	vec2 dx = dFdx(UV) / 3.0;\n	vec2 dy = dFdy(UV) / 3.0;\n	for (int i = -1; i < 2; i++) {\n		for (int j = -1; j < 2; j++) {\n			c += texture(tex, UV + dx * float(i) + dy * float(j)).rgb;\n		}\n	}\n	ALBEDO = c / 9.0 * tint;")
	return sh

func _make_phone() -> void:
	var v := SubViewport.new()
	v.size = Vector2i(FACE) * SHARP
	v.size_2d_override = Vector2i(FACE)
	v.size_2d_override_stretch = true
	v.disable_3d = true
	v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage.add_child(v)
	paper = Control.new()
	paper.size = FACE
	paper.draw.connect(_paint)
	v.add_child(paper)
	gadget = Node3D.new()
	rig.add_child(gadget)
	var rim: Array[Vector2] = []
	var r := 10.0
	for i in 4:
		var mid := Vector2(FACE.x - r if i in [1, 2] else r, FACE.y - r if i >= 2 else r)
		for k in 4:
			rim.append(mid + Vector2.from_angle(PI + i * PI * 0.5 + k * PI / 6.0) * r)
	var front := SurfaceTool.new()
	front.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(p: Vector2, z: float) -> Vector3: return Vector3((p.x - FACE.x * 0.5) * U, (FACE.y * 0.5 - p.y) * U, z)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		for p: Vector2 in [FACE * 0.5, a, b]:
			front.set_uv(p / FACE)
			front.set_normal(Vector3.BACK)
			front.add_vertex(at.call(p, THICK * 0.5))
		var n := Vector3(a.x + b.x - FACE.x, FACE.y - a.y - b.y, 0).normalized()
		var mid := FACE * 0.5
		var a2 := a.move_toward(mid, 5.0)
		var b2 := b.move_toward(mid, 5.0)
		var z := THICK * 0.5
		for t3: Array in [[at.call(a, z), at.call(b, z), at.call(b, -z * 0.4), at.call(a, -z * 0.4), n], [at.call(a, -z * 0.4), at.call(b, -z * 0.4), at.call(b2, -z), at.call(a2, -z), (n + Vector3.FORWARD).normalized()],
				[at.call(a2, -z), at.call(b2, -z), at.call(mid, -z), at.call(mid, -z), Vector3.FORWARD]]:
			for q: int in [0, 1, 2, 0, 2, 3]:
				side.set_normal(t3[4])
				side.add_vertex(t3[q])
	var glass := ShaderMaterial.new()
	glass.shader = _shade(true)
	glass.set_shader_parameter("tex", v.get_texture())
	var shell: ShaderMaterial = player._arm_mat(Color(0.20, 0.21, 0.26))
	shell.shader = _shade(false)
	for part: Array in [[front, glass], [side, shell]]:
		var mi := MeshInstance3D.new()
		mi.mesh = (part[0] as SurfaceTool).commit()
		mi.material_override = part[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gadget.add_child(mi)
	# the thumb comes round the left edge and rests on the frame
	var thumb := Node3D.new()
	thumb.position = Vector3(-0.098, -0.052, -0.020)
	gadget.add_child(thumb)
	var path := []
	for p: Vector3 in [Vector3(-0.103, -0.076, -0.030), Vector3(-0.103, -0.052, -0.020), Vector3(-0.095, -0.028, -0.002), Vector3(-0.080, -0.010, 0.013), Vector3(-0.066, 0.006, 0.0185), Vector3(-0.059, 0.013, 0.0175)]:
		path.append(p - thumb.position)
	thumb.add_child(player._loft(path, [Vector2(0.018, 0.016), Vector2(0.0185, 0.016), Vector2(0.0165, 0.0145), Vector2(0.0145, 0.0125), Vector2(0.0125, 0.010), Vector2(0.007, 0.006)], player.skin_mats[1], 1.0, 8, Vector3.BACK))
	glow = OmniLight3D.new()   # the screen on the hand
	glow.omni_range = 0.6
	glow.light_color = Color(0.92, 0.95, 1.0)
	rig.add_child(glow)

# ---------- every frame ----------

func skip() -> void:   # where everything ends, at once
	if _on:
		t = length
		_walk_on(1.0, true)
		tick(0.0)
		_aim()
	super()

func _end(cut := false) -> void:
	if _on:   # the game's own people stand where these stood, and the player's hands are as they were here
		for who: String in _doubles:
			var c := _real(who)
			if c != null:
				c.global_transform = Transform3D(Basis(Vector3.UP, _yaw_of(_doubles[who])), (_doubles[who] as Node3D).global_position if _doubles[who] is Node3D else (_doubles[who] as Transform3D).origin)
				c.velocity = Vector3.ZERO
				if _doubles[who] is Node3D:   # breathes on where that one was
					for v: String in ["_t", "_style", "_boff", "_phase", "_iw"]:
						c.set(v, _doubles[who].get(v))
		for i in 2:
			var real: Array = ([player.arm_l, player.arm_r][i] as Node3D).get_meta("fingers")
			for j in 4:
				(real[j] as Node3D).rotation.x = (arms[i].fingers[j][0] as Node3D).rotation.x
				((real[j] as Node3D).get_meta("tip") as Node3D).rotation.x = (arms[i].fingers[j][1] as Node3D).rotation.x
	super(cut)

func _yaw_of(x: Variant) -> float:
	return (x as Node3D).rotation.y if x is Node3D else (x as Transform3D).basis.get_euler().y

func _aim() -> void:
	var i := 1
	while i < eyes.size() - 1 and t > float(eyes[i][0]):
		i += 1
	var p: Array = eyes
	var a: Array = p[maxi(i - 2, 0)]
	var b: Array = p[i - 1]
	var c: Array = p[i]
	var d: Array = p[mini(i + 1, p.size() - 1)]
	var span := maxf(c[0] - b[0], 0.001)
	var k := clampf((t - b[0]) / span, 0.0, 1.0)
	var t0 := minf(a[0] - b[0], -0.01)
	var t1 := maxf(d[0] - b[0], span + 0.01)
	var eye := (b[1] as Vector3).cubic_interpolate_in_time(c[1], a[1], d[1], k, span, t0, t1)
	var yaw := cubic_interpolate_in_time(b[2], c[2], a[2], d[2], k, span, t0, t1)
	var pitch := cubic_interpolate_in_time(b[3], c[3], a[3], d[3], k, span, t0, t1)
	if t >= length:
		eye = p[-1][1]
		yaw = p[-1][2]
		pitch = 0.0
	cam.global_transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0)), eye)
	var dt := get_process_delta_time()
	_place(0.0 if _eye_was == Vector3.INF or dt <= 0.0 else Vector2(eye.x - _eye_was.x, eye.z - _eye_was.z).length() / dt)
	_eye_was = eye

func _place(speed: float) -> void:
	var k := smoothstep(back.x, back.y, t)
	var out := clampf((t - away.x) / (away.y - away.x), 0.0, 1.0)
	out = out * out * (1.6 - 0.6 * out)   # it falls away faster and faster
	cam.fov = lerpf(CLOSE.fov, player.FOV_BASE, k)
	rig.global_transform = cam.global_transform
	# the steps, as player.gd _animate_arms has them
	var dt := get_process_delta_time()
	_swing = lerpf(_swing, 1.0 if speed > 0.5 else 0.0, 1.0 - exp(-8.0 * dt)) if t < length else 0.0
	_bob = _bob + dt * 9.0 * clampf(speed / 2.2, 0.6, 1.0) if speed > 0.5 else lerpf(_bob, round(_bob / PI) * PI, 1.0 - exp(-8.0 * dt))
	var idle := t - length
	var step_ := Vector3(cos(_bob * 0.5) * 0.02 * _swing, -absf(sin(_bob * 0.5)) * 0.02 * _swing + 0.003 * sin(idle * 1.7), 0)
	# the phone: `wide` units of it fill the picture from side to side, that gives its distance
	var f := 120.0 / tan(deg_to_rad(cam.fov * 0.5))
	var f1 := 120.0 / tan(deg_to_rad(player.FOV_BASE * 0.5))
	var wide := lerpf(CLOSE.wide, CLOSE.wide2, smoothstep(0.0, back.x, t))
	var far := 320.0 * -HELD.z / (f1 * U)
	wide = exp(lerpf(log(wide), log(far), k))
	var at := Vector3(HELD.x * k, lerpf(-(FACE.y * 0.5 - float(CLOSE.top) - pan.z * smoothstep(pan.x, pan.y, t)) * U, HELD.y, k), -wide * U * f / 320.0)
	var ring := 0.0
	for m: Dictionary in msgs:
		if t > float(m.at) and float(m.at) > 0.0:
			ring = maxf(ring, 1.0 - (t - m.at) / 0.35)
	at += Vector3(sin(t * 95.0) * 0.0007 * ring + 0.0012 * sin(t * 1.3), 0.0012 * sin(t * 1.9), 0) + step_ * 0.35
	var hold := Basis.from_euler(Vector3(deg_to_rad(-7.0), deg_to_rad(6.0), deg_to_rad(3.0)) * k)
	var turn := hold * Basis.from_euler(Vector3(deg_to_rad(-55.0), deg_to_rad(10.0), deg_to_rad(30.0)) * out)
	gadget.transform = Transform3D(turn, at + Vector3(-0.09, -0.46, 0.06) * out)
	gadget.visible = out < 1.0
	glow.position = gadget.transform * Vector3(0.0, 0.02, 0.16)
	glow.light_energy = 0.15 * _light() * (1.0 - out)
	paper.queue_redraw()
	# the hand on its back, the forearm to the elbow; then empty and up again to where the player has it
	var rest := smoothstep(away.y + 0.05, length - 0.25, t)
	for i in 2:
		var arm: Dictionary = arms[i]
		var side := -1.0 if i == 0 else 1.0
		var ph_ := sin(_bob * 0.5) * _swing
		var elbow := Vector3(0, 0, 0.7) * 1.3
		var rot: Vector3 = arm.rot + Vector3(deg_to_rad(side * ph_ * 9.0), 0, 0)
		var free := Transform3D(Basis.from_euler(rot), arm.pos + Basis.from_euler(arm.rot) * elbow - Basis.from_euler(rot) * elbow)
		free.origin.y += 0.0025 * sin(idle * 1.7 + 0.9 * side)
		free.origin += step_
		var holds := i == 0 and gadget.visible
		var pose_ := free
		if holds:
			pose_ = gadget.transform * _grip()
		elif i == 0:
			pose_ = Transform3D(Basis.from_euler(Vector3(deg_to_rad(17.0), deg_to_rad(-13.0), deg_to_rad(52.0))), Vector3(-0.28, -0.7, -0.38)).interpolate_with(free, rest)
		var n: Node3D = arm.node
		n.transform = Transform3D(pose_.basis.orthonormalized().scaled_local(Vector3.ONE * 1.3), pose_.origin)
		(arm.ball as Node3D).visible = holds
		(arm.thumb as Node3D).visible = not holds
		var fore: Node3D = arm.fore
		fore.basis = Basis(Quaternion(Vector3.BACK, (pose_.basis.orthonormalized().inverse() * (Vector3(-0.23, -0.50, -0.02) - pose_.origin)).normalized())) if holds else Basis()
		for j in 4:
			var g: Array = arm.fingers[j]
			(g[0] as Node3D).rotation.x = -0.22 - 0.05 * j + sin(idle * 1.3 + float(g[2])) * 0.04
			(g[1] as Node3D).rotation.x = -0.30 - 0.05 * j
			(g[0] as Node3D).visible = not holds
			if i == 0:
				(arm.grips[j] as Node3D).visible = holds

const ROUND := [[4, 10, 95], [4, 12, 112], [4, 12, 115], [4, 14, 115]]   # flat along the back, the tips round the right edge

# The hand in the phone's space (as player.gd's arm poses: wrist, -z along the fingers, the palm down).
func _grip() -> Transform3D:
	var a := deg_to_rad(HAND_TURN)
	var b := Basis(Vector3.BACK, -a) * Basis(Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN)
	return Transform3D(b, Vector3(-0.119, -0.088, -0.028))

func _light() -> float:   # 0 dark .. 1 the screen is on
	return 1.0 if wake < 0.0 else smoothstep(wake, wake + 0.12, t)

# ---------- its picture (jobs/phone.gd draws the same way) ----------

func _paint() -> void:
	var c := paper
	ph._box(c, Rect2(Vector2.ZERO, FACE), Color(0.05, 0.05, 0.07), 10)
	ph._box(c, Rect2(1, 1, FACE.x - 2, FACE.y - 2), Color(0.24, 0.26, 0.31), 9)
	c.draw_rect(Rect2(FACE.x * 0.5 - 12, 3, 24, 3), Color(0.03, 0.03, 0.04))
	c.draw_rect(Rect2(FACE.x * 0.5 - 16, FACE.y - 5, 32, 2), Color(0.75, 0.77, 0.8))
	if wake >= 0.0:
		_paint_lock(c, ph.SCREEN)
	else:
		_paint_chat(c, ph.SCREEN)

func _paint_chat(c: Control, s: Rect2) -> void:
	c.draw_rect(s, ph.PAPER)
	var dot: Color = (ph.PAPER as Color).darkened(0.07)
	for y in range(25, int(s.size.y) - 20, 12):
		for x in range(4 + (6 if (y / 12) % 2 == 1 else 0), int(s.size.x) - 2, 12):
			c.draw_rect(Rect2(s.position + Vector2(x, y), Vector2(2, 2)), dot)
	var typing := false
	var y := s.position.y + 23.0
	var last := "-"
	for m: Dictionary in msgs:
		if t < float(m.at):
			if t >= float(m.at) - float(m.typing):
				typing = true
				var b := Rect2(s.position.x + 22, y, 26, 12)
				ph._box(c, b, Color.WHITE, 4)
				var lit := int(t / 0.2) % 3
				for i in 3:
					c.draw_circle(b.position + Vector2(7 + i * 6.0, 5.0 if i == lit else 6.0), 2.0, ph.INK if i == lit else (ph.GREY as Color).lightened(0.3))
			break
		var grow := 1.0 - clampf((t - float(m.at)) / 0.14, 0.0, 1.0)
		y += _bubble(c, s, y + 5.0 * grow * grow, m, m.who != last) + 3.0
		last = m.who
	c.draw_rect(Rect2(s.position, Vector2(s.size.x, 19)), ph.TEAL)
	ph._put(c, s.position.x + 5, s.position.y + 9, "The House", Color.WHITE)
	ph._put(c, s.position.x + 5, s.position.y + 17, "typing..." if typing else "8 members", Color(0.72, 0.86, 0.86))
	ph._put(c, s.end.x - ph._width("21:56") - 4, s.position.y + 12, "21:56", Color.WHITE)
	c.draw_rect(Rect2(s.position.x, s.end.y - 18, s.size.x, 18), Color(0.95, 0.96, 0.97))
	ph._box(c, Rect2(s.position.x + 4, s.end.y - 15, s.size.x - 24, 12), Color.WHITE, 5)
	ph._put(c, s.position.x + 9, s.end.y - 6, "Message", ph.GREY)
	c.draw_circle(Vector2(s.end.x - 10, s.end.y - 9), 6.0, ph.TEAL)
	c.draw_colored_polygon(PackedVector2Array([Vector2(s.end.x - 13, s.end.y - 12), Vector2(s.end.x - 6, s.end.y - 9), Vector2(s.end.x - 13, s.end.y - 6)]), Color.WHITE)

func _bubble(c: Control, s: Rect2, y: float, m: Dictionary, head: bool) -> float:   # returns its height
	var f := ThemeDB.fallback_font
	var mine: bool = m.who == ""
	head = head and not mine
	var size: Vector2 = f.get_multiline_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, 100, 8)
	size = Vector2(ceilf(maxf(size.x, maxf(ph._width(m.time), ph._width(m.who) if head else 0.0))) + 8, ceilf(size.y) + (21 if head else 12))
	var r := Rect2(s.end.x - size.x - 4 if mine else s.position.x + 22, y, size.x, size.y)
	ph._box(c, r, ph.MINE if mine else Color.WHITE, 4)
	if head:
		ph._portrait(c, r.position - Vector2(18, 0), m.who)
		ph._put(c, r.position.x + 4, r.position.y + 9, m.who, ph._name_col(m.who))
	c.draw_multiline_string(f, r.position + Vector2(4, 18 if head else 9), m.text, HORIZONTAL_ALIGNMENT_LEFT, 100, 8, -1, ph.INK)
	ph._put(c, r.end.x - ph._width(m.time) - 3, r.end.y - 2, m.time, ph.GREY)
	return size.y

func _paint_lock(c: Control, s: Rect2) -> void:
	var on := _light()
	if on <= 0.0:
		c.draw_rect(s, Color(0.02, 0.02, 0.03))
		return
	for i in 12:   # dusk over the roofs
		c.draw_rect(Rect2(s.position.x, s.position.y + i * s.size.y / 12.0, s.size.x, s.size.y / 12.0 + 0.5), Color(0.10, 0.12, 0.30).lerp(Color(0.78, 0.38, 0.24), pow(i / 11.0, 1.4)))
	var f := ThemeDB.fallback_font
	for l: Array in [["21:56", 30, 36.0], ["Friday", 9, 48.0]]:
		c.draw_string(f, Vector2(s.position.x, s.position.y + l[2]), l[0], HORIZONTAL_ALIGNMENT_CENTER, s.size.x, l[1], Color.WHITE)
	var y := s.position.y + 56.0
	for m: Dictionary in msgs:
		if t < float(m.at):
			break
		var h: float = 20.0 + f.get_multiline_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, 100, 8).y
		var k := 1.0 - pow(1.0 - clampf((t - float(m.at)) / 0.22, 0.0, 1.0), 2.0)
		var r := Rect2(s.position.x + 4, y - 10.0 * (1.0 - k), s.size.x - 8, h)
		ph._box(c, r, Color(0.93, 0.94, 0.96), 6)
		ph._portrait(c, r.position + Vector2(4, 5), m.who)
		ph._put(c, r.position.x + 24, r.position.y + 11, m.who, ph.TEAL)
		ph._put(c, r.end.x - ph._width("now") - 5, r.position.y + 11, "now", ph.GREY)
		c.draw_multiline_string(f, r.position + Vector2(24, 20), m.text, HORIZONTAL_ALIGNMENT_LEFT, 100, 8, -1, ph.INK)
		y += h + 3.0
	c.draw_rect(s, Color(0.02, 0.02, 0.03, 1.0 - on))

func tick(_dt: float) -> void:   # the names appear with the game (super() where a film has its own)
	var a := smoothstep(length - 0.7, length, t)
	for who: String in _doubles:
		if _doubles[who] is Node3D and (_doubles[who] as Node3D).has_node("Tag"):
			var tag: Label3D = (_doubles[who] as Node3D).get_node("Tag")
			tag.modulate.a = a
			tag.outline_modulate.a = a
