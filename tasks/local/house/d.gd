extends "/Users/deerman/.claude/jobs/9023fc81/tmp/house/base.gd"
# D: the house is a bouncy castle and two flatmates pump it up
const BUILD := 5.5
const LOOP := 3.0
const END := 1.5
const Y1 := Color(0.95, 0.66, 0.12)
const B2 := Color(0.16, 0.55, 0.85)
var men := []
var handles := []
var hoses := []
var boss: Node3D
var caps := []
var white := ColorRect.new()
var glowl := OmniLight3D.new()
const AT := [Vector3(-3.9, 0.0, 24.3), Vector3(2.7, 0.0, 27.0)]
const YAW := [0.83, -1.68]

func mat(c: Color, em := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	if em > 0.0:
		m.emission_enabled = true
		m.emission = c * em
	return m
func cyl(p: Node3D, r: float, a: Vector3, b: Vector3, m: Material, r2 := -1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r; c.top_radius = r if r2 < 0.0 else r2
	c.height = a.distance_to(b); c.radial_segments = 8; c.rings = 1
	var i := MeshInstance3D.new()
	i.mesh = c; i.material_override = m
	p.add_child(i)
	var up := (b - a).normalized()
	var s := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.BACK).normalized()
	i.transform = Transform3D(Basis(s, up, s.cross(up)), (a + b) * 0.5)
	return i

func build() -> void:
	dir = "D"
	patch_vinyl()
	make_house("hb2.gd")
	for g: String in ["L0", "L1", "L2", "roof", "chimney"]:
		for x: Node in (house.groups[g] as Node).find_children("*", "GeometryInstance3D", true, false):
			(x as GeometryInstance3D).set_instance_shader_parameter("puffy", 1.0)
			(x as GeometryInstance3D).extra_cull_margin = 8.0
			var mm: Material = (x as MeshInstance3D).material_override if x is MeshInstance3D else null
			if not mm is ShaderMaterial: (x as Node3D).visible = false
	for k: String in house.mats:
		var m: Material = house.mats[k]
		if m is ShaderMaterial:
			if k.begins_with("slate"): m.set_shader_parameter("tint", Vector3(2.6, 0.75, 1.5))
			elif k == "stucco": m.set_shader_parameter("tint", Vector3(1.25, 1.12, 0.78)); m.set_shader_parameter("grime", 0.0)
			elif k == "soffit": m.set_shader_parameter("tint", Vector3(3.6, 2.6, 0.6))
			elif k == "brick": m.set_shader_parameter("tint", Vector3(1.5, 1.0, 0.8))
	(house.groups["garage"] as Node3D).visible = false
	for m: Material in house.mats.values():
		if m is ShaderMaterial and m != house.mats["grass"]: m.set_shader_parameter("exact_depth", false)
	for i in 2:
		var c := person(mates(["Juan", "Pia"][i]), AT[i], YAW[i])
		men.append(c)
		var P := Node3D.new()
		world.add_child(P)
		var fwd := Vector3(sin(c.rotation.y), 0, cos(c.rotation.y))
		P.position = AT[i] + fwd * 0.40
		P.rotation.y = c.rotation.y
		var col: Color = [Y1, B2][i]
		cyl(P, 0.085, Vector3(0, 0.05, 0), Vector3(0, 0.62, 0), mat(col))
		cyl(P, 0.095, Vector3(0, 0.58, 0), Vector3(0, 0.66, 0), mat(Color(0.1, 0.1, 0.12)))
		cyl(P, 0.03, Vector3(-0.24, 0.03, 0), Vector3(0.24, 0.03, 0), mat(Color(0.1, 0.1, 0.12)))
		var hd := Node3D.new()
		P.add_child(hd)
		cyl(hd, 0.022, Vector3(0, -0.5, 0), Vector3(0, 0, 0), mat(Color(0.75, 0.77, 0.8)))
		cyl(hd, 0.035, Vector3(-0.24, 0, 0), Vector3(0.24, 0, 0), mat(Color(0.12, 0.1, 0.1)))
		handles.append(hd)
		# hose over the lawn to the wall
		var pts := [P.position + Vector3(0, 0.08, 0), P.position + Vector3([0.2, 0.9][i], 0.05, [-1.5, -1.3][i]), Vector3([-1.6, 5.4][i], 0.05, [21.5, 22.6][i]), Vector3([1.2, 7.0][i], 0.05, [18.6, 19.0][i]), Vector3([2.6, 8.6][i], 0.25, 15.0)]
		var last: Vector3 = pts[0]
		var hs := []
		for s in range(1, 25):
			var u := s / 24.0 * (pts.size() - 1)
			var a := mini(int(u), pts.size() - 2)
			var q: Vector3 = (pts[a] as Vector3).cubic_interpolate(pts[a + 1], pts[maxi(a - 1, 0)], pts[mini(a + 2, pts.size() - 1)], u - a)
			hs.append(cyl(world, 0.07, last, q, mat(col.darkened(0.15))))
			last = q
		hoses.append(hs)
	boss = person(mates("Johannes"), Vector3(0.0, 0, 24.6), -0.42)
	give(boss)
	var crate: Node3D = load("res://scripts/props/catalog.gd").make("beer_crate")
	world.add_child(crate)
	crate.position = Vector3(1.1, 0, 24.7); crate.rotation.y = 0.9
	var R := RandomNumberGenerator.new()
	R.seed = 3
	for i in 90:
		var m := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.24, 0.24)
		m.mesh = q
		var k := mat([Y1, B2, Color(0.95, 0.2, 0.4), Color(0.95, 0.93, 0.85), Color(0.4, 0.85, 0.3)][i % 5], 0.7)
		k.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = k
		world.add_child(m)
		m.visible = false
		caps.append([m, Vector3(R.randf_range(1.0, 17.0), R.randf_range(8.0, 13.5), R.randf_range(10, 17)), Vector3(R.randf_range(-5, 5), R.randf_range(4, 11), R.randf_range(2, 9)), Vector3(R.randf(), R.randf(), R.randf()) * 12.0])
	glowl.position = Vector3(1.0, 4.0, 19.5)
	glowl.omni_range = 16.0
	world.add_child(glowl)
	for i in 34:
		var a := i * TAU / 34.0
		puff(Vector3(9 + cos(a) * 9.6, 0.3, 6.6 + sin(a) * 9.0), Vector3(cos(a), 0.25, sin(a)) * 4.6, 0.75, BUILD + LOOP + 0.42 + (i % 3) * 0.02, 0.9)
	var cl := CanvasLayer.new()
	cl.layer = 9
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	cl.add_child(white)
	vp.add_child(cl)
	DirAccess.make_dir_recursive_absolute(OUT + "D")
	at(0.0)

func stroke(ph: float) -> float:   # 1 up .. 0 down: quick push, slower pull
	ph = fposmod(ph, 1.0)
	return 1.0 - pow(ph / 0.32, 1.6) if ph < 0.32 else smoothstep(0.42, 1.0, ph)

func airy(t: float) -> float:
	var a := 0.0       # every push adds a bit
	var n_ := 11.0
	for i in 11:
		var s := t - (i * 0.5 + 0.18)
		if s > 0.0: a += (1.0 - exp(-s * 9.0) * cos(s * 16.0)) / n_
	return a

func at(t: float) -> void:
	var h := maxf(0.0, t - BUILD)
	var e := maxf(0.0, t - BUILD - LOOP)
	var tl := t
	gset("tt", fposmod(t, 1000.0) if h <= 0.0 else BUILD + fposmod(h, 1.0) * 0.0 + h * TAU / 2.4 / 1.0 * 0.0 + h)
	var u := airy(minf(t, BUILD + 0.4))
	var a := 0.03 + 0.87 * pow(u, 1.25)
	var w := 0.0
	if h > 0.0 and e <= 0.0:   # breathing: in with every push, slowly out
		var p := fposmod(h, 0.5)
		a = 0.9 + 0.045 * (1.0 - exp(-maxf(p - 0.12, 0.0) * 16.0)) * exp(-maxf(p - 0.2, 0.0) * 5.0)
	if e > 0.0:
		var s := e - 0.42
		a = 0.9 - 0.10 * smoothstep(0.0, 0.4, e) if s < 0.0 else 1.0 + 0.0 - 0.2 * exp(-s * 5.5) * cos(s * 15.0) + 0.02
		w = 0.8 * exp(-s * 3.0) if s > 0.0 else 0.0
	gset("air", a)
	gset("wob", w)
	var lit := smoothstep(0.42, 0.5, e)
	var beat := e * 3.0
	gset("glow", Vector3(0.55, 0.32, 0.12) * lit * 0.9)
	glowl.light_color = Color(1.0, 0.7, 0.4)
	glowl.light_energy = 2.5 * lit
	# late evening light
	sky.set_shader_parameter("top_color", Color(0.035, 0.05, 0.20))
	sky.set_shader_parameter("horizon_color", Color(0.42, 0.30, 0.46))
	sky.set_shader_parameter("glow_color", Color(0.95, 0.42, 0.16))
	sky.set_shader_parameter("star_density", 0.08)
	sun.light_color = Color(1.0, 0.80, 0.62)
	sun.light_energy = 1.0
	sun.shadow_bias = 0.25
	sun.shadow_normal_bias = 5.0
	sun.rotation_degrees = Vector3(-30, -28, 0)
	env.ambient_light_color = Color(0.42, 0.46, 0.78)
	env.ambient_light_energy = 0.95
	env.fog_light_color = Color(0.34, 0.25, 0.38)
	env.fog_density = 0.004
	for i in 2:
		var ph := t + 0.5 * i
		var y := stroke(ph)
		if e > 0.0:
			y = lerpf(stroke(BUILD + LOOP + 0.5 * i), 1.12, smoothstep(0.0, 0.26, e)) if e < 0.28 else (1.12 * (1.0 - pow((e - 0.28) / 0.14, 1.5)) if e < 0.42 else 0.0)
		var hy := 0.76 + 0.40 * y
		(handles[i] as Node3D).position = Vector3(0, hy, 0)
		var dn := 1.0 - y
		var c: Node3D = men[i]
		c.pose = {"hip": 0.90 - 0.17 * dn, "pz": -0.06 - 0.12 * dn, "sp": 0.10 + 0.62 * dn, "np": -0.05 - 0.45 * dn, "ny": 0.0, "nz": 0.0,
			"l": Vector3(0.17, hy / c.model.scale.y + 0.02, 0.40), "r": Vector3(-0.17, hy / c.model.scale.y + 0.02, 0.40), "fl": Vector3(0.10, 0, 0.02), "fr": Vector3(-0.10, 0, -0.02)}
		var jump := 0.0
		if e > 0.5:   # hands up, a jump for joy
			var v := smoothstep(0.5, 0.62, e)
			var j := fposmod(e - 0.55, 0.42) / 0.42
			jump = 0.32 * 4.0 * j * (1.0 - j) if e > 0.55 else 0.0
			c.pose = {"hip": 0.90, "pz": 0.0, "sp": -0.08 * v, "np": -0.25 * v, "ny": 0.0, "nz": 0.0,
				"l": Vector3(0.30, lerpf(0.9, 1.95, v), 0.10), "r": Vector3(-0.30, lerpf(0.9, 1.95, v), 0.10), "fl": Vector3(0.10, 0, 0), "fr": Vector3(-0.10, 0, 0)}
			c.rotation.y = lerp_angle(YAW[i], [-0.1, -0.7][i], v)
			(handles[i] as Node3D).position = Vector3(0, 0.76, 0)
		c.position = AT[i] + Vector3(0, jump, 0)
		var hs: Array = hoses[i]   # a bulge of air runs down the hose
		var at_ := fposmod(ph - 0.1, 1.0) * 1.5 * hs.size()
		for s in hs.size():
			var g := exp(-pow((s - at_) / 1.6, 2.0))
			(hs[s] as Node3D).scale = Vector3(1.0 + 0.9 * g, 1.05, 1.0 + 0.9 * g)
	if boss.dance_level == 0 and not boss.busy():
		if (h <= 0.0 and fposmod(t, 2.75) < 0.05 and t > 0.4) or (h > 0.0 and h < 0.06): boss.drink()
	for q: Array in caps:
		var s := e - 0.45
		(q[0] as Node3D).visible = s > 0.0
		if s > 0.0:
			(q[0] as Node3D).position = (q[1] as Vector3) + (q[2] as Vector3) * s * (1.0 - 0.25 * s) - Vector3(0, 6.0 * s * s, 0)
			(q[0] as Node3D).rotation = (q[3] as Vector3) * s
	puffs(t)
	white.color = Color(1.0, 0.86, 0.6, smoothstep(1.3, 1.49, e))
	var o := shake(t, [[BUILD + LOOP + 0.42, 0.6]]) * 0.4
	look(Vector3(-5.0, 3.3, 35.0) + o, Vector3(7.2, 4.7, 7.0) + o * 0.5, 44.0)

func step() -> bool:
	var t := (f - 1) / 48.0 - 0.5
	at(maxf(t, 0.0))
	if t < 0.0: return false
	if t >= BUILD + LOOP + END: return true
	if (f - 1) % SUB == 0:
		var k := (f - 1 - 24) / SUB
		if k % int(args.get("every", "1")) == 0: save("%sD/%03d.png" % [OUT, k])
	return false
