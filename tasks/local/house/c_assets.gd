extends "/Users/deerman/.claude/jobs/9023fc81/tmp/house/base.gd"
# C: the table from above and a few things to lay on it, as pictures
var Th: GDScript
var stage := 0
var things := {}
var tablen := Node3D.new()
var lamp := SpotLight3D.new()
var fill := DirectionalLight3D.new()
func build() -> void:
	vp.size = Vector2i(640, 400)
	vp.transparent_bg = true
	for x: Node in vp.get_children(): if x is CanvasLayer: x.visible = false
	Th = load("res://scripts/menu/things.gd")
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.fog_enabled = false
	env.ambient_light_color = Color(0.62, 0.55, 0.66)
	env.ambient_light_energy = 0.62
	world.add_child(tablen)
	var R := RandomNumberGenerator.new()
	R.seed = 2
	for i in 6:   # planks
		var z := -0.60 + i * 0.2
		var k := R.randf_range(0.82, 1.05)
		var b: MeshInstance3D = Th.box(tablen, Vector3(-1.0, -0.05, 0.003), Vector3(1.0, 0, 0.197), Th.mat("wood", Color(0.95, 0.62, 0.40) * k, 3.0))
		b.position += Vector3(R.randf_range(-0.2, 0.2), 0, z)
	Th.box(tablen, Vector3(-1, -0.07, -0.7), Vector3(1, -0.045, 0.7), Th.mat("dark", Color(0.1, 0.06, 0.05), 3.0))
	lamp.position = Vector3(-0.35, 1.5, -0.5)
	lamp.spot_range = 4.0
	lamp.spot_angle = 48
	lamp.spot_attenuation = 0.6
	lamp.light_energy = 5.5
	lamp.light_color = Color(1.0, 0.84, 0.62)
	lamp.shadow_enabled = true
	world.add_child(lamp)
	lamp.look_at(Vector3(0.02, 0, 0.02), Vector3.FORWARD)
	# what lies about at the edges
	var side := Node3D.new()
	tablen.add_child(side)
	var bot: Node3D = Th.beer()["node"]
	side.add_child(bot); bot.rotation = Vector3(PI / 2, 0.6, 0); bot.position = Vector3(-0.66, 0.05, 0.02)
	var ph: Node3D = Th.phone()["node"]
	side.add_child(ph); ph.rotation = Vector3(-PI / 2 + 0.12, 0.35, 0); ph.position = Vector3(0.60, 0.012, 0.36)
	ph.get_child(0).visible = false
	var ps: Node3D = load("res://scripts/props/catalog.gd").make("cig_pack")
	side.add_child(ps); ps.scale = Vector3.ONE * 1.3; ps.rotation.y = 0.5; ps.position = Vector3(-0.62, 0, 0.31)
	for q: Array in [[-0.52, -0.33, 0], [-0.44, -0.37, 1], [0.66, -0.02, 2]]: _cap(side, Vector3(q[0], 0.004, q[1]), q[2])
	# single things, far off the table
	var m: Dictionary = Th.mug()
	Th.fill(m, 0.92)
	things["mug"] = m["node"]
	things["cap"] = _cap(null, Vector3.ZERO, 5)
	var pen := Node3D.new()
	for e: Array in [[0.011, 0.011, 0.0, 0.115, Color(0.88, 0.87, 0.82)], [0.0113, 0.0113, 0.035, 0.085, Color(0.03, 0.03, 0.04)], [0.0125, 0.0115, 0.112, 0.13, Color(0.05, 0.05, 0.06)],
			[0.011, 0.007, -0.016, 0.0, Color(0.05, 0.05, 0.06)], [0.005, 0.003, -0.03, -0.016, Color(0.1, 0.08, 0.12)]]:
		Th.cyl(pen, e[0], e[1], e[2], e[3], Th.mat("plaster", e[4], 6.0), 10)
	things["pen"] = pen
	for k: String in things:
		if things[k].get_parent() == null: world.add_child(things[k])
		things[k].visible = false

func _cap(on: Node, at_: Vector3, k: int) -> Node3D:
	var c := Node3D.new()
	(on if on != null else world).add_child(c)
	c.position = at_
	c.rotation.y = k * 1.7
	var col: Color = [Color(0.75, 0.08, 0.06), Color(0.9, 0.65, 0.12), Color(0.12, 0.35, 0.6)][k % 3] if k != 5 else Color(1.0, 0.68, 0.12)
	for i in 14:
		var a := TAU * i / 14.0
		var b: MeshInstance3D = Th.box(c, Vector3(-0.0042, 0, -0.0042), Vector3(0.0042, 0.006, 0.0042), Th.mat("plaster", col * 0.75, 6.0))
		b.position = Vector3(cos(a) * 0.0185, 0.003, sin(a) * 0.0185); b.rotation.y = -a + PI / 4
	Th.cyl(c, 0.018, 0.016, 0.0, 0.008, Th.mat("plaster", col, 6.0), 14)
	if k == 5: Th.cyl(c, 0.0125, 0.0125, 0.0, 0.0086, Th.mat("plaster", Color(0.62, 0.04, 0.04), 6.0), 14)
	return c

func step() -> bool:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	var hgt := 1.62
	cam.position = Vector3(0, hgt, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.fov = 2.0 * rad_to_deg(atan(0.5 / hgt))      # the picture is 1.6 x 1.0 m of table: 400 px to the metre
	if f == 12: save(OUT + "c_table.png")
	if f == 13:
		tablen.visible = false
		things["mug"].visible = true
		things["mug"].scale = Vector3.ONE * 1.55
		things["mug"].position = Vector3(0, -0.45, 0)
		things["mug"].rotation.y = 0.5
		lamp.light_energy = 1.5
	if f == 24: save(OUT + "c_mug.png")
	if f == 25:
		things["mug"].visible = false
		things["cap"].visible = true
		things["cap"].scale = Vector3.ONE * 2.3; lamp.light_energy = 2.2
	if f == 36: save(OUT + "c_cap.png")
	if f == 37:
		things["cap"].visible = false
		things["pen"].visible = true
		things["pen"].rotation = Vector3(PI / 2, 0, 0)
		things["pen"].scale = Vector3.ONE * 1.7
	if f == 48:
		save(OUT + "c_pen.png")
		return true
	return false
