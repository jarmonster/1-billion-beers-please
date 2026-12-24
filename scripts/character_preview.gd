# Crowd-animation showcase: six characters in a row play a looping script (grab/drink/put_down, light_up/smoke_puff/
# drop_cigarette, punch + get_hit, a talking pair, then five guests dancing levels 1-5). ESC quits.
# Screenshot mode (user args after "--"):
#   --shot=<prefix> --at=t1,t2,... --cams="x,y,z,tx,ty,tz|..." [--seed=N]   (shot i at time t_i with camera i, the last repeats)
extends Node3D

const T = preload("res://scripts/psx_textures.gd")
const CharacterScript = preload("res://scripts/character/character.gd")
const TEMPLATES = preload("res://scripts/character/templates.gd")

const XS := [-2.6, -1.5, -0.3, 0.5, 1.8, 2.7]
const LOOP := 28.0
static var seed_keep := -1

var cs: Array = []
var cam := Camera3D.new()
var label := Label.new()
var table: MeshInstance3D
var t := 0.0
var steps: Array = []   # [time, Callable]
var next := 0

var shot := ""
var shot_at: Array = []
var shot_cams: Array = []
var shot_i := 0
var shot_wait := 0

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.09, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.62, 0.68)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 30, 0)
	sun.light_color = Color(1.0, 0.93, 0.82)
	sun.shadow_enabled = true
	add_child(sun)

	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(14, 8)
	pm.subdivide_width = 14
	pm.subdivide_depth = 8
	fl.mesh = pm
	var fm := ShaderMaterial.new()
	fm.shader = load("res://shaders/psx.gdshader")
	fm.set_shader_parameter("tex", T.make("stone_floor"))
	fm.set_shader_parameter("density", T.DENSITY["stone_floor"])
	fm.set_shader_parameter("tint", Vector3(0.6, 0.6, 0.6))
	fl.material_override = fm
	add_child(fl)
	var ground := StaticBody3D.new()
	var gc := CollisionShape3D.new()
	gc.shape = WorldBoundaryShape3D.new()
	ground.add_child(gc)
	add_child(ground)

	cam.fov = 50.0
	cam.position = Vector3(0.2, 1.5, 5.6)
	cam.look_at_from_position(cam.position, Vector3(0.2, 0.95, 0.0))
	add_child(cam)
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	label.add_theme_font_size_override("font_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 2)
	label.position = Vector2(4, 4)
	ui.add_child(label)

	var seed_arg := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="): shot = a.substr(7)
		elif a.begins_with("--seed="): seed_arg = a.substr(7)
		elif a.begins_with("--at="):
			for s in a.substr(5).split(","):
				shot_at.append(float(s))
		elif a.begins_with("--cams="):
			for s in a.substr(7).split("|"):
				var p := s.split(",")
				shot_cams.append([Vector3(float(p[0]), float(p[1]), float(p[2])), Vector3(float(p[3]), float(p[4]), float(p[5]))])
	var rng := RandomNumberGenerator.new()
	if seed_arg != "": rng.seed = seed_arg.to_int()
	elif seed_keep >= 0: rng.seed = seed_keep
	else: rng.randomize()
	seed_keep = int(rng.seed)

	var tpls: Array = [TEMPLATES.ALL["HOST"]]
	for _g in XS.size() - 1:
		tpls.append(TEMPLATES.random_guest(rng))
	for i in tpls.size():
		var c: CharacterBody3D = CharacterScript.new()
		c.setup(tpls[i])
		c.position = Vector3(XS[i], 0.05, 0.0)
		add_child(c)
		cs.append(c)

	# the table c0 puts its bottle on
	table = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.9, 0.06, 0.7)
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.45, 0.3, 0.18)
	bm.material = tm
	table.mesh = bm
	table.position = Vector3(XS[0], 0.93, 0.85)
	add_child(table)
	var leg := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.7, 0.9, 0.5)
	lm.material = tm
	leg.mesh = lm
	leg.position = Vector3(0, -0.46, 0)
	table.add_child(leg)

	cs[2].punch_landed.connect(func(tg: Node3D) -> void: (tg as Node).call("get_hit", cs[2].global_position))
	_script()

func _script() -> void:
	var c0: Node = cs[0]
	var c1: Node = cs[1]
	var c2: Node = cs[2]
	var c3: Node = cs[3]
	var c4: Node = cs[4]
	var c5: Node = cs[5]
	var cp := cam.global_position
	var tbl := Vector3(XS[0], 0.96, 0.7)
	steps = [
		[0.0, "grab / drink / put_down + smoker + fight + talking", func() -> void:
			c4.face(c5.global_position)
			c5.face(c4.global_position)
			c4.set_talking(true)],
		[0.5, "grab", func() -> void: c0.grab("beer")],
		[0.5, "light_up", func() -> void: c1.light_up()],
		[2.2, "drink", func() -> void: c0.drink()],
		[3.0, "smoke_puff", func() -> void: c1.smoke_puff()],
		[3.5, "talk", func() -> void:
			c4.set_talking(false)
			c5.set_talking(true)],
		[4.2, "put_down", func() -> void: c0.put_down(tbl)],
		[5.8, "smoke_puff", func() -> void: c1.smoke_puff()],
		[6.0, "punch", func() -> void: c2.punch(c3)],
		[6.5, "talk", func() -> void:
			c5.set_talking(false)
			c4.set_talking(true)],
		[8.5, "drop_cigarette", func() -> void: c1.drop_cigarette()],
		[9.0, "talk", func() -> void:
			c4.set_talking(false)
			c5.set_talking(true)],
		[10.0, "", func() -> void:
			c2.face(cp)
			c3.face(cp)],
		[12.0, "talk", func() -> void:
			c5.set_talking(false)
			c4.set_talking(true)],
		[14.0, "DANCE 1 2 3 4 5", func() -> void:
			c4.set_talking(false)
			for i in 6:
				cs[i].face(cp)
			for i in 5:
				cs[i].set_dance(i + 1)],
		[LOOP - 0.5, "", func() -> void: get_tree().reload_current_scene()],
	]

func _process(dt: float) -> void:
	t += dt
	while next < steps.size() and t >= (steps[next][0] as float):
		var s: Array = steps[next]
		if s[1] != "":
			label.text = "t=%d  %s" % [int(t), s[1]]
		(s[2] as Callable).call()
		next += 1
	if shot != "" and shot_i < shot_at.size() and t >= shot_at[shot_i]:
		if not shot_cams.is_empty():
			var sc: Array = shot_cams[mini(shot_i, shot_cams.size() - 1)]
			cam.look_at_from_position(sc[0], sc[1])
		shot_wait += 1
		if shot_wait >= 4:   # let the new camera render
			shot_wait = 0
			get_viewport().get_texture().get_image().save_png("%s_%d.png" % [shot, shot_i])
			shot_i += 1
			if shot_i >= shot_at.size():
				get_tree().quit()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_tree().quit()
