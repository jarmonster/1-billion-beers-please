# common part: a hidden 384x240 picture of its own, saved frame by frame
extends SceneTree
const OUT := "/Users/deerman/.claude/jobs/9023fc81/tmp/house/"
const FPS := 16
const SUB := 3        # steps per picture (run with --fixed-fps 48)
var vp := SubViewport.new()
var world := Node3D.new()
var cam := Camera3D.new()
var env := Environment.new()
var sky := ShaderMaterial.new()
var sun := DirectionalLight3D.new()
var house: Node3D
var f := -1
var n := 0
var dir := ""
var args := {}
var _busy := false

func _process(_d: float) -> bool:
	if f < 0:
		f = 0
		for a: String in OS.get_cmdline_user_args():
			args[a.get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else "1"
		_setup()
		return false
	if _busy: return false
	f += 1
	return step()

func _setup() -> void:
	root.disable_3d = true
	vp.size = Vector2i(384, 240)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(world)
	RenderingServer.global_shader_parameter_add("lamps", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ONE)
	patch_shader()
	sky.shader = load("res://shaders/night_sky.gdshader")
	var sk := Sky.new()
	sk.sky_material = sky
	env.background_mode = Environment.BG_SKY
	env.sky = sk
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.58)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.14)
	env.fog_density = 0.006
	env.fog_sky_affect = 0.1
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	cam.fov = 40
	world.add_child(cam)
	cam.current = true
	var fl := CanvasLayer.new()
	fl.layer = 5
	fl.add_child(root.get_node("Fried").filter())
	vp.add_child(fl)
	build()

# the psx shader of this run: a floor that is on its way keeps its texture and baked light, lamps per floor
func patch_shader() -> void:
	var sh: Shader = load("res://shaders/psx.gdshader")
	var c := sh.code
	c = c.replace("uniform float grime = 0.0;", "uniform float grime = 0.0;\ninstance uniform vec3 shift = vec3(0.0);\nglobal uniform vec3 lamps;")
	c = c.replace("vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;", "vec3 wq = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; vec3 wp = wq - shift;")
	c = c.replace("VIEW_MATRIX * vec4(wp, 1.0)", "VIEW_MATRIX * vec4(wq, 1.0)")
	c = c.replace("vec4 b = texture(bake, buv);", "vec4 b = texture(bake, buv); b.rgb *= b.a > 0.5 ? sqrt(lamps[int(lvl)]) : sqrt(lamps.x);")
	sh.code = c
	# the plants get the same (the bed bushes come down with their floor)
	sh = load("res://shaders/plant.gdshader")
	c = sh.code
	c = c.replace("varying vec2 uv_persp;", "instance uniform vec3 shift = vec3(0.0);\nglobal uniform vec3 lamps;\nvarying vec2 uv_persp;")
	c = c.replace("vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;", "vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - shift;")
	c = c.replace("VIEW_MATRIX * vec4(wp, 1.0)", "VIEW_MATRIX * vec4(wp + shift, 1.0)")
	c = c.replace("vec4 b = textureLod(bake, buv, 0.0);", "vec4 b = textureLod(bake, buv, 0.0); b.rgb *= b.a > 0.5 ? sqrt(lamps[int(lvl)]) : sqrt(lamps.x);")
	sh.code = c

# the same shader for a house of blown-up vinyl: `air` 0 flat on the lawn .. 1 tight
func patch_vinyl() -> void:
	for g: Array in [["air", 1.0], ["wob", 0.0], ["tt", 0.0], ["glow", Vector3.ZERO]]:
		RenderingServer.global_shader_parameter_add(g[0], RenderingServer.GLOBAL_VAR_TYPE_VEC3 if g[1] is Vector3 else RenderingServer.GLOBAL_VAR_TYPE_FLOAT, g[1])
	var sh: Shader = load("res://shaders/psx.gdshader")
	var c := sh.code
	c = c.replace("global uniform vec3 lamps;", """global uniform vec3 lamps;
instance uniform float puffy = 0.0;
global uniform float air; global uniform float wob; global uniform float tt; global uniform vec3 glow;
varying flat float pf;
vec3 inflate(vec3 p) {
	vec2 q = p.xz - vec2(9.0, 6.6);
	float k = min(air, 1.0);
	float over = max(air - 1.0, 0.0);
	float n = sin(p.x * 0.75 + 1.3) * sin(p.z * 0.6 + 0.4) * 0.5 + 0.5;
	float loc = k * (1.0 - (1.0 - k) * 1.1 * n * (0.8 + 0.2 * sin(tt * 3.0 + p.x)));
	float up = smoothstep(0.0, 1.5, p.y);
	float y = p.y * loc * (1.0 + over * 0.9);
	y += up * (1.0 - k) * (1.0 - k) * (0.5 * n + 0.35 * abs(sin(p.x * 1.9 + p.z * 1.3)) + 0.25 * abs(sin(p.x * 0.8 - p.z * 2.3)));
	q *= 1.0 + 0.10 * (1.0 - k) * up + over * 0.7 * up;
	float mid = sin(clamp(p.y / 6.0, 0.0, 1.0) * 3.1416);
	q += normalize(q + 0.001) * mid * (0.25 * k + 2.5 * over);
	q.x += (1.0 - k) * k * 1.6 * sin(tt * 2.4) * (p.y / 13.0) + wob * 0.55 * sin(tt * 15.0) * (p.y / 13.0);
	y *= 1.0 + wob * 0.05 * sin(tt * 19.0 + p.x * 0.35);
	y += wob * 0.18 * sin(p.x * 0.9 + tt * 17.0) * up;
	return vec3(q.x + 9.0, max(y, 0.02), q.y + 6.6);
}""")
	c = c.replace("vec3 wd = normalize", "pf = puffy; if (puffy > 0.5) wq = inflate(wp);\n	vec3 wd = normalize")
	c = c.replace("	ALBEDO = col;", """	if (pf > 0.5) {
		vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		if (dot(n, VERTEX) > 0.0) n = -n;
		bool roof = abs(wnrm.y) > 0.3;
		float s = fract(roof ? wpos.z / 1.15 : wpos.y / 0.86) * 2.0 - 1.0;
		vec3 ax = (VIEW_MATRIX * vec4(roof ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0), 0.0)).xyz;
		NORMAL = normalize(n + ax * s * 0.75);
		col = mix(col, textureLod(tex, uv, 5.0).rgb * tint * 1.15, 0.7) * mix(0.55, 1.0, smoothstep(1.0, 0.8, abs(s)));
		EMISSION += col * glow;
	}
	ALBEDO = col;""")
	c = c.replace("DIFFUSE_LIGHT += k * LIGHT_COLOR / PI;", "DIFFUSE_LIGHT += k * LIGHT_COLOR / PI;\n	if (pf > 0.5) DIFFUSE_LIGHT += floor(pow(max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0), 30.0) * 4.0 + bayer(FRAGCOORD.xy)) / 4.0 * ATTENUATION * LIGHT_COLOR * 0.8;")
	sh.code = c

func gset(n: String, v: Variant) -> void: RenderingServer.global_shader_parameter_set(n, v)

func lamps(v: Vector3) -> void:
	RenderingServer.global_shader_parameter_set("lamps", v)

var _geo := {}
func shift(tag: String, at: Vector3, sq := 1.0) -> void:   # sq: squashed (< 1) or stretched
	var g: Node3D = house.groups[tag]
	g.position = at
	var foot: float = {"L1": 3.0, "L2": 6.0, "roof": 5.8, "chimney": 12.0}.get(tag, 0.0)
	var c := Vector3(9, foot, 6.6) if tag != "garage" else Vector3(-3, 0, 1)
	var w := 1.0 / sqrt(sq)
	g.transform = Transform3D(Basis.from_scale(Vector3(w, sq, w)), at + c - c * Vector3(w, sq, w))
	if not _geo.has(tag): _geo[tag] = g.find_children("*", "GeometryInstance3D", true, false)
	for q: Node in _geo[tag]:
		if is_instance_valid(q): (q as GeometryInstance3D).set_instance_shader_parameter("shift", at)

func person(t: Dictionary, at: Vector3, yaw: float, on: Node = null) -> Node3D:
	var c: Node3D = load("res://scripts/character/character.gd").new()
	c.setup(t)
	(on if on != null else world).add_child(c)
	c.staged = true
	for x: Node in c.find_children("*", "CollisionShape3D", true, false): x.free()
	c.set_physics_process(false)
	c.position = at
	c.rotation.y = yaw
	return c

func give(c: Node3D, kind := "beer") -> void:
	var i: Node3D = c.make_item(kind)
	c.add_child(i)
	c.held = i

func mates(n: String) -> Dictionary: return load("res://scripts/character/templates.gd").FLATMATES[n]

# a falling thing: from `h` above at time a, on the ground at b, one little hop; [height, squash]
func drop(t: float, a: float, b: float, h: float, hop := 0.35, hop_t := 0.28) -> Array:
	if t <= a: return [h, 1.0]
	if t < b:
		var u := (t - a) / (b - a)
		return [h * (1.0 - u * u), 1.0 + 0.05 * u]
	var s := t - b
	var y := 0.0
	if s < hop_t: y = hop * 4.0 * (s / hop_t) * (1.0 - s / hop_t) if s > 0.07 else 0.0
	return [y, 1.0 - 0.085 * exp(-s * 6.5) * cos(s * 24.0)]

# dust: lumpy balls that grow, float out and shrink away
var _puffs: Array = []
static var _clouds: Array = []
var dust_tone := Color.WHITE
func cloud(k: int) -> ImageTexture:   # painted once: lumps with a lit top and a dark foot
	if _clouds.is_empty():
		var r := RandomNumberGenerator.new()
		r.seed = 5
		for i in 4:
			var im := Image.create(20, 20, false, Image.FORMAT_RGBA8)
			var bl := []
			for j in 6:
				var a := TAU * j / 6.0 + r.randf_range(-0.4, 0.4)
				bl.append([Vector2(10, 11) + Vector2(cos(a) * 4.6, sin(a) * 3.4) * r.randf_range(0.8, 1.0), r.randf_range(4.2, 5.4)])
			bl.append([Vector2(10, 9.5), 6.5])
			for y in 20:
				for x in 20:
					var best := -9.0
					var sh := (10.0 - y) / 10.0 + (10.0 - x) / 30.0
					for c: Array in bl:
						var d := Vector2(x + 0.5, y + 0.5) - (c[0] as Vector2)
						var v: float = c[1] - d.length()
						if v > best: best = v
					if best > 0.0 and (best > 1.0 or (x + y) % 2 == 0):
						var l := 0.84 + 0.15 * floorf(clampf(sh + ((x + y) % 2) * 0.3, -0.9, 0.9) * 2.0) / 2.0
						im.set_pixel(x, y, Color(l, l * 0.97, l * 0.92, 1))
			_clouds.append(ImageTexture.create_from_image(im))
	return _clouds[k % 4]
func puff(at: Vector3, vel: Vector3, size: float, t0: float, life := 0.8, col := Color(0.98, 0.92, 0.84)) -> void:
	var m := MeshInstance3D.new()
	var s := QuadMesh.new()
	s.size = Vector2(2.4, 2.4)
	m.mesh = s
	var mt := StandardMaterial3D.new()
	mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mt.albedo_texture = cloud(_puffs.size())
	mt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mt.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mt.billboard_keep_scale = true
	mt.disable_fog = true
	m.material_override = mt
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	world.add_child(m)
	_puffs.append([m, at, vel, size, t0, life, mt, col])
func ring(a: Vector3, b: Vector3, t0: float, count: int, size: float, speed: float, seed_ := 1) -> void:   # along the rectangle a..b
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var w := b.x - a.x
	var d := b.z - a.z
	for i in count:
		var s := (i + r.randf() * 0.7) / count * 2.0 * (w + d)
		var p := Vector3(a.x + s, a.y, b.z)
		var o := Vector3(0, 0, 1)
		if s > w and s < w + d: p = Vector3(b.x, a.y, b.z - (s - w)); o = Vector3(1, 0, 0)
		elif s >= w + d and s < 2 * w + d: p = Vector3(b.x - (s - w - d), a.y, a.z); o = Vector3(0, 0, -1)
		elif s >= 2 * w + d: p = Vector3(a.x, a.y, a.z + (s - 2 * w - d)); o = Vector3(-1, 0, 0)
		puff(p, (o + Vector3(0, r.randf_range(0.1, 0.5), 0)) * speed * r.randf_range(0.6, 1.3), size * r.randf_range(0.6, 1.25), t0 + r.randf() * 0.05, r.randf_range(0.55, 1.0))
func puffs(t: float) -> void:
	for p: Array in _puffs:
		var m: MeshInstance3D = p[0]
		var u: float = (t - p[4]) / p[5]
		m.visible = u > 0.0 and u < 1.0
		if m.visible:
			(p[6] as StandardMaterial3D).albedo_color = (p[7] as Color) * dust_tone
			var e := 1.0 - pow(1.0 - u, 2.6)
			m.position = p[1] + p[2] * e * p[5] + Vector3(0, u * 0.35, 0)
			m.scale = Vector3.ONE * p[3] * (0.35 + 0.65 * e) * (1.0 if u < 0.45 else 1.0 - pow((u - 0.45) / 0.55, 1.5)) + Vector3.ONE * 0.001

func shake(t: float, hits: Array) -> Vector3:   # [[time, strength], ..]
	var o := Vector3.ZERO
	for h: Array in hits:
		var s: float = t - h[0]
		if s >= 0.0 and s < 0.6: o += Vector3(sin(s * 61.0) * 0.4, cos(s * 53.0), 0) * h[1] * exp(-s * 8.0)
	return o

func make_house(script := "hb.gd") -> void:
	house = (load(OUT + script) as GDScript).new()
	house.name = "House"
	world.add_child(house)
	for c: Node in house.get_children():
		if c is DirectionalLight3D: sun = c
	sun.directional_shadow_max_distance = 90.0

func look(from: Vector3, at: Vector3, fov := 40.0) -> void:
	cam.position = from
	cam.fov = fov
	cam.look_at(at)

func save(path := "") -> void:
	if path == "":
		path = "%s%s/%03d.png" % [OUT, dir, n]
		n += 1
	RenderingServer.force_draw(false, 1.0 / 48.0)
	vp.get_texture().get_image().save_png(path)

func build() -> void: pass
func step() -> bool: return true
