# What stands on the menu table: the physical choices (bottles, boombox, model house, water, beer mugs) and the hanging sign.
# Metres, origin at the base centre. They move, so their materials texture in object space (psx_held without its depth trick).
extends RefCounted

const T = preload("res://scripts/psx_textures.gd")
const HELD = preload("res://shaders/psx_held.gdshader")
const DEPTH_TRICK := "clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;"
const MUG_H := 0.25        # drink height of a full mug
const AMBER := Color(1.0, 0.32, 0.012)   # tints are linear

const GOLD_SH := "shader_type spatial;
render_mode unshaded;
uniform float lo = 0.0;
uniform float hi = 1.0;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	float k = clamp((lp.y - lo) / (hi - lo), 0.0, 1.0);
	vec3 up = mix(vec3(1.0, 0.62, 0.08), vec3(1.0, 0.95, 0.55), (k - 0.45) / 0.55);     // sky half of the metal
	vec3 dn = mix(vec3(1.0, 0.72, 0.15), vec3(0.62, 0.2, 0.02), k / 0.45);              // ground half, dark at the horizon
	vec3 c = k > 0.45 ? up : dn;
	float s = fract(TIME * 0.22) * 7.0 - 3.0;
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.05, 0.14, abs(lp.x + lp.y * 0.6 - s)));    // glint running over the letters
	ALBEDO = pow(ln.z > 0.5 ? c : vec3(0.3, 0.07, 0.02), vec3(2.2));
}"

const BULB_SH := "shader_type spatial;
render_mode unshaded;
varying flat float on;
void vertex() { on = step(0.5, fract((float(INSTANCE_ID) - floor(TIME * 5.0)) / 4.0)); }
void fragment() { ALBEDO = mix(vec3(0.28, 0.1, 0.02), vec3(1.0, 0.82, 0.4), on); }"

static var _shader: Shader
static var _mats := {}

static func mat(kind: String, tint := Color.WHITE, density := 0.0, glow := 0.0) -> ShaderMaterial:
	var key := "%s%s%s%s" % [kind, tint, density, glow]
	if not _mats.has(key):
		_mats[key] = _mat(T.make(kind), Vector3(tint.r, tint.g, tint.b), density if density > 0.0 else float(T.DENSITY[kind]), glow)
	return _mats[key]

static func _mat(tex: Variant, tint: Variant, density: Variant, glow := 0.0) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = HELD.code.replace(DEPTH_TRICK, "")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("density", density)
	m.set_shader_parameter("glow", glow)
	return m

static func cyl(p: Node3D, r0: float, r1: float, y0: float, y1: float, m: Material, sides := 10, rot := 0.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = y1 - y0
	c.radial_segments = sides
	c.rings = 1
	return _add(p, c, m, Transform3D(Basis(Vector3.UP, rot), Vector3(0, (y0 + y1) * 0.5, 0)))

static func box(p: Node3D, a: Vector3, b: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = b - a
	return _add(p, bm, m, Transform3D(Basis(), (a + b) * 0.5))

static func _add(p: Node3D, mesh: Mesh, m: Material, xf := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.transform = xf
	p.add_child(mi)
	return mi

# Every choice: {node, h, hw, shard}  (h height, hw half width, shard = material of its splinters)
static func beer() -> Dictionary:
	var n := Node3D.new()
	var g := mat("plaster", Color(0.36, 0.1, 0.012), 6.0)
	cyl(n, 0.05, 0.05, 0.0, 0.18, g)
	cyl(n, 0.05, 0.02, 0.18, 0.245, g)
	cyl(n, 0.02, 0.017, 0.245, 0.35, g)
	cyl(n, 0.0515, 0.0515, 0.045, 0.135, mat("plaster", Color(0.95, 0.6, 0.12), 6.0))
	cyl(n, 0.052, 0.052, 0.082, 0.1, mat("plaster", Color(0.6, 0.05, 0.03), 6.0))
	cyl(n, 0.0212, 0.0205, 0.262, 0.295, mat("plaster", Color(0.95, 0.6, 0.12), 6.0))
	cyl(n, 0.022, 0.022, 0.348, 0.362, mat("metal", Color(1.0, 0.8, 0.25), 8.0))
	return {"node": n, "h": 0.362, "hw": 0.052, "shard": g}

# Two bottles clinking: play together.
static func two_beers() -> Dictionary:
	var n := Node3D.new()
	var shard: Material
	for s: float in [-1.0, 1.0]:
		var b := beer()
		var bottle := b["node"] as Node3D
		bottle.position = Vector3(s * 0.078, 0, 0)
		bottle.rotation.z = s * 0.2
		n.add_child(bottle)
		shard = b["shard"]
	return {"node": n, "h": 0.355, "hw": 0.13, "shard": shard}

static func baby() -> Dictionary:
	var n := Node3D.new()
	var g := mat("plaster", Color(0.35, 0.5, 0.65), 6.0)
	cyl(n, 0.056, 0.056, 0.0, 0.17, g)
	cyl(n, 0.0575, 0.0575, 0.0, 0.115, mat("plaster", Color(0.93, 0.94, 0.98), 6.0))   # milk
	for i in 5:
		box(n, Vector3(-0.012 - 0.008 * (i % 2), 0.03 + i * 0.028, 0.05), Vector3(0.012 + 0.008 * (i % 2), 0.034 + i * 0.028, 0.0595),
			mat("plaster", Color(0.08, 0.2, 0.55), 6.0))
	cyl(n, 0.056, 0.044, 0.17, 0.188, g)
	cyl(n, 0.051, 0.051, 0.186, 0.212, mat("plaster", Color(0.9, 0.1, 0.24), 6.0))
	var rubber := mat("plaster", Color(0.9, 0.45, 0.12), 6.0)
	cyl(n, 0.036, 0.016, 0.212, 0.246, rubber)
	cyl(n, 0.016, 0.02, 0.244, 0.262, rubber)
	cyl(n, 0.02, 0.008, 0.262, 0.278, rubber)
	return {"node": n, "h": 0.278, "hw": 0.058, "shard": g}

static func whiskey() -> Dictionary:
	var n := Node3D.new()
	var g := mat("plaster", Color(0.75, 0.22, 0.015), 6.0)
	var q := PI / 4.0
	var black := mat("plaster", Color(0.03, 0.03, 0.035), 6.0)
	var white := mat("plaster", Color(0.9, 0.88, 0.8), 6.0)
	cyl(n, 0.083, 0.083, 0.0, 0.2, g, 4, q)
	cyl(n, 0.0845, 0.0845, 0.03, 0.15, black, 4, q)
	for y: float in [0.05, 0.125]:
		cyl(n, 0.0855, 0.0855, y, y + 0.006, white, 4, q)
	for s: float in [-1.0, 1.0]:   # XXX on the front
		for x: float in [-0.028, 0.0, 0.028]:
			var b := box(n, Vector3(-0.004, -0.021, -0.001), Vector3(0.004, 0.021, 0.001), white)
			b.transform = Transform3D(Basis(Vector3.BACK, s * 0.55), Vector3(x, 0.09, 0.0608 + s * 0.0004))
	cyl(n, 0.083, 0.034, 0.2, 0.232, g, 4, q)
	cyl(n, 0.024, 0.022, 0.228, 0.29, g)
	cyl(n, 0.028, 0.028, 0.286, 0.325, black)
	return {"node": n, "h": 0.325, "hw": 0.062, "shard": g}

# Silver boombox: two speakers, tape deck, volume meter, handle.
static func stereo() -> Dictionary:
	var n := Node3D.new()
	var silver := mat("metal", Color(1.0, 1.02, 1.1), 5.0)
	var dark := mat("plaster", Color(0.035, 0.035, 0.045), 6.0)
	var grey := mat("plaster", Color(0.2, 0.21, 0.24), 6.0)
	box(n, Vector3(-0.155, 0.006, -0.04), Vector3(0.155, 0.165, 0.04), silver)
	box(n, Vector3(-0.15, 0.0, -0.035), Vector3(0.15, 0.01, 0.035), dark)
	for s: float in [-1.0, 1.0]:
		for e: Array in [[0.052, 0.043, dark], [0.043, 0.047, grey], [0.034, 0.051, dark], [0.014, 0.055, silver]]:
			var c := cyl(n, e[0], e[0], 0.0, e[1], e[2], 14)
			c.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(s * 0.098, 0.066, float(e[1]) * 0.5))
		box(n, Vector3(s * 0.12 - 0.007, 0.16, -0.008), Vector3(s * 0.12 + 0.007, 0.212, 0.008), dark)   # handle
	box(n, Vector3(-0.127, 0.2, -0.009), Vector3(0.127, 0.214, 0.009), dark)
	box(n, Vector3(-0.038, 0.03, 0.03), Vector3(0.038, 0.092, 0.044), dark)      # tape deck
	box(n, Vector3(-0.028, 0.045, 0.03), Vector3(0.028, 0.08, 0.046), mat("plaster", Color(0.8, 0.5, 0.1), 6.0))
	for s: float in [-1.0, 1.0]:
		box(n, Vector3(s * 0.013 - 0.005, 0.057, 0.03), Vector3(s * 0.013 + 0.005, 0.067, 0.0475), dark)
	box(n, Vector3(-0.145, 0.126, 0.03), Vector3(0.145, 0.158, 0.043), dark)     # top strip: meter and knobs
	for i in 9:
		var c := Color(0.05, 0.9, 0.15) if i < 5 else (Color(1.0, 0.6, 0.03) if i < 7 else Color(1.0, 0.05, 0.03))
		box(n, Vector3(-0.062 + i * 0.0145, 0.134, 0.03), Vector3(-0.052 + i * 0.0145, 0.151, 0.0455), mat("plaster", c * 1.4, 6.0, 1.0))
	for x: float in [-0.12, -0.09, 0.09, 0.12]:
		var k := cyl(n, 0.012, 0.012, 0.0, 0.016, silver, 8)
		k.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(x, 0.142, 0.05))
	return {"node": n, "h": 0.214, "hw": 0.155}

# The house as an architect's model: white walls, dark roof, lights on in every room.
static func house() -> Dictionary:
	var n := Node3D.new()
	var wall := mat("stucco", Color(1.25, 1.2, 1.1), 5.0)
	var lit := mat("plaster", Color(1.5, 0.8, 0.12), 5.0, 1.0)
	var wood := mat("wood", Color(0.75, 0.5, 0.3), 8.0)
	box(n, Vector3(-0.145, 0, -0.1), Vector3(0.145, 0.014, 0.13), mat("grass", Color(1.8, 1.9, 1.5), 6.0))
	box(n, Vector3(-0.105, 0.01, -0.075), Vector3(0.105, 0.15, 0.075), wall)
	var pm := PrismMesh.new()
	pm.size = Vector3(0.21, 0.09, 0.148)
	_add(n, pm, wall, Transform3D(Basis(), Vector3(0, 0.194, 0)))
	for s: float in [-1.0, 1.0]:   # roof slabs
		var b := box(n, Vector3(-0.078, -0.005, -0.09), Vector3(0.078, 0.005, 0.09), mat("slate", Color(0.75, 0.62, 0.62), 6.0))
		b.transform = Transform3D(Basis(Vector3.BACK, -s * atan2(0.09, 0.105)), Vector3(s * 0.059, 0.197, 0))
	box(n, Vector3(0.045, 0.18, -0.045), Vector3(0.07, 0.262, -0.02), mat("brick", Color.WHITE, 8.0))
	for y: float in [0.035, 0.095]:
		for x: float in [-0.066, 0.0, 0.066]:
			if y < 0.05 and x == 0.0:
				box(n, Vector3(-0.017, 0.012, 0.07), Vector3(0.017, 0.07, 0.0785), wood)
			else:
				box(n, Vector3(x - 0.018, y, 0.07), Vector3(x + 0.018, y + 0.034, 0.078), lit)
				box(n, Vector3(x - 0.002, y - 0.001, 0.07), Vector3(x + 0.002, y + 0.035, 0.0795), wood)
	box(n, Vector3(-0.016, 0.165, 0.07), Vector3(0.016, 0.193, 0.078), lit)
	return {"node": n, "h": 0.262, "hw": 0.145}

# Nico's phone leaning on a coaster: the tutorial.
static func phone() -> Dictionary:
	var n := Node3D.new()
	var black := mat("plaster", Color(0.035, 0.035, 0.045), 6.0)
	cyl(n, 0.065, 0.065, 0.0, 0.012, mat("wood", Color(0.75, 0.5, 0.3), 8.0))
	var body := Node3D.new()
	body.position = Vector3(0, 0.012, 0)
	body.rotation.x = -0.12
	n.add_child(body)
	box(body, Vector3(-0.065, 0.0, -0.012), Vector3(0.065, 0.25, 0.012), black)
	box(body, Vector3(-0.056, 0.018, 0.008), Vector3(0.056, 0.232, 0.0135), mat("plaster", Color(0.8, 0.72, 0.6), 6.0, 0.8))
	box(body, Vector3(-0.056, 0.202, 0.01), Vector3(0.056, 0.232, 0.0145), mat("plaster", Color(0.02, 0.12, 0.15), 6.0, 0.8))
	for e: Array in [[-0.048, 0.03, 0.16, Color(1, 1, 1)], [-0.02, 0.048, 0.118, Color(0.45, 0.85, 0.25)], [-0.048, 0.02, 0.076, Color(1, 1, 1)]]:
		box(body, Vector3(e[0], e[2], 0.01), Vector3(e[1], e[2] + 0.028, 0.0145), mat("plaster", e[3], 6.0, 0.8))
	box(body, Vector3(-0.02, 0.238, 0.008), Vector3(0.02, 0.244, 0.0135), mat("plaster", Color(0.3, 0.3, 0.35), 6.0))
	return {"node": n, "h": 0.262, "hw": 0.065, "shard": black}

static func water() -> Dictionary:
	var n := Node3D.new()
	cyl(n, 0.043, 0.052, 0.0, 0.17, _clear(Color(0.75, 0.9, 1.0, 0.24)))
	cyl(n, 0.041, 0.048, 0.008, 0.128, _clear(Color(0.35, 0.68, 0.95, 0.5)))
	cyl(n, 0.045, 0.045, 0.0, 0.01, mat("plaster", Color(0.6, 0.75, 0.85), 6.0))
	cyl(n, 0.053, 0.053, 0.166, 0.171, _clear(Color(0.9, 0.97, 1.0, 0.45)))
	for i in 3:
		var b := box(n, Vector3.ONE * -0.013, Vector3.ONE * 0.013, _clear(Color(0.9, 0.97, 1.0, 0.55)))
		b.transform = Transform3D(Basis(Vector3(0.4, 1, 0.2).normalized(), i * 1.1), Vector3([-0.018, 0.016, 0.0][i], [0.117, 0.121, 0.09][i], [0.01, -0.008, 0.02][i]))
	return {"node": n, "h": 0.171, "hw": 0.053}

# A stack of paper with one sheet propped up on it, WASD drawn on: the key bindings.
static func papers() -> Dictionary:
	var n := Node3D.new()
	var white := mat("plaster", Color(0.95, 0.93, 0.85), 6.0, 0.15)
	var shade := mat("plaster", Color(0.6, 0.58, 0.52), 6.0, 0.1)
	for i in 14:   # sheets, none quite on top of the other
		var b := box(n, Vector3(-0.085, -0.004, -0.06), Vector3(0.085, 0.004, 0.06), white if i % 2 == 0 else shade)
		b.position = Vector3([0.0, 0.006, -0.004, 0.003][i % 4], 0.004 + i * 0.008, 0.0)
		b.rotation.y = [0.0, 0.07, -0.05, 0.03, -0.09][i % 5]
	var sheet := Node3D.new()
	sheet.position = Vector3(0, 0.112, 0.02)
	sheet.rotation = Vector3(-0.22, 0, 0.05)
	n.add_child(sheet)
	box(sheet, Vector3(-0.068, 0.0, -0.003), Vector3(0.068, 0.165, 0.003), white)
	var ink := mat("plaster", Color(0.04, 0.03, 0.07), 6.0)
	box(sheet, Vector3(-0.045, 0.14, 0.002), Vector3(0.045, 0.151, 0.0045), ink)
	for k: Vector2 in [Vector2(0, 1), Vector2(-1, 0), Vector2(0, 0), Vector2(1, 0)]:   # keycaps
		var at := Vector3(k.x * 0.035, 0.066 + k.y * 0.035, 0.0)
		box(sheet, at + Vector3(-0.015, -0.015, 0.002), at + Vector3(0.015, 0.015, 0.0045), ink)
		box(sheet, at + Vector3(-0.008, -0.006, 0.004), at + Vector3(0.008, 0.01, 0.0055), white)
	for y: float in [0.012, 0.028]:
		box(sheet, Vector3(-0.05, y, 0.002), Vector3(0.05 - y, y + 0.005, 0.0045), shade)
	return {"node": n, "h": 0.277, "hw": 0.088}

# Beer mug whose fill shows a setting: `beer` is scaled 0..1 in y, `foam` rides on top (see fill()).
static func mug() -> Dictionary:
	var n := Node3D.new()
	var glass := _clear(Color(0.75, 0.88, 0.95, 0.05))
	var solid := mat("plaster", Color(0.3, 0.42, 0.48), 6.0)
	cyl(n, 0.068, 0.068, 0.0, 0.29, glass, 10)
	cyl(n, 0.07, 0.07, 0.0, 0.016, solid, 10)
	cyl(n, 0.0705, 0.0705, 0.284, 0.291, _clear(Color(0.9, 0.97, 1.0, 0.45)), 10)
	for a: float in [-0.75, 0.55]:   # light catching the glass
		var s := box(n, Vector3(-0.004, 0.02, 0.066), Vector3(0.004, 0.28, 0.0685), _clear(Color(0.95, 1.0, 1.0, 0.4)))
		s.transform = Transform3D(Basis(Vector3.UP, a), Vector3(0, 0.15, 0)) * Transform3D(Basis(), Vector3(0, 0, 0.0672))
	var beer_n := Node3D.new()
	beer_n.position.y = 0.017
	n.add_child(beer_n)
	cyl(beer_n, 0.063, 0.063, 0.0, MUG_H, mat("plaster", AMBER, 6.0, 0.12), 10)
	var foam := Node3D.new()
	n.add_child(foam)
	cyl(foam, 0.0635, 0.0635, 0.0, 0.02, mat("plaster", Color(1.0, 0.97, 0.88), 6.0, 0.25), 10)
	for e: Array in [[0.1, 0.045, 0.06, 0.25], [0.04, 0.115, 0.226, 0.25], [0.04, 0.115, 0.06, 0.084]]:   # handle
		box(n, Vector3(0.064 if e[0] < 0.1 else e[0], e[2], -0.012), Vector3(0.118, e[3], 0.012), solid)
	return {"node": n, "h": 0.291, "hw": 0.07, "beer": beer_n, "foam": foam}

static func fill(m: Dictionary, k: float) -> void:
	(m["beer"] as Node3D).visible = k > 0.001
	(m["beer"] as Node3D).scale.y = maxf(k, 0.001)
	(m["foam"] as Node3D).visible = k > 0.001
	(m["foam"] as Node3D).position.y = 0.017 + MUG_H * k

static func _clear(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# The game's name in gold letters on a pub sign with running bulbs. Origin = where the chains hang (it swings round it).
static func sign_board(font: Font) -> Node3D:
	var n := Node3D.new()
	var w := 3.5
	var top := -0.22
	var bot := -1.42
	for x: float in [-1.35, 1.35]:
		cyl(n, 0.018, 0.018, top - 0.05, 0.0, mat("metal", Color(0.6, 0.6, 0.65)), 5).position.x = x
	box(n, Vector3(-w / 2, bot, -0.05), Vector3(w / 2, top, 0.0), mat("beam", Color(0.55, 0.3, 0.2)))
	box(n, Vector3(-w / 2 + 0.1, bot + 0.1, -0.02), Vector3(w / 2 - 0.1, top - 0.1, 0.012), mat("plaster", Color(0.05, 0.012, 0.03)))
	_line(n, font, "1 BILLION", 2.3, 0.4, -0.6)
	_line(n, font, "BEERS PLEASE", 3.0, 0.38, -1.09)
	var spots: Array[Vector3] = []
	for i in 20:
		spots.append(Vector3(lerpf(-w / 2 + 0.05, w / 2 - 0.05, i / 20.0), top - 0.05, 0.02))
	for i in 7:
		spots.append(Vector3(w / 2 - 0.05, lerpf(top - 0.05, bot + 0.05, i / 7.0), 0.02))
	for i in 20:
		spots.append(Vector3(lerpf(w / 2 - 0.05, -w / 2 + 0.05, i / 20.0), bot + 0.05, 0.02))
	for i in 7:
		spots.append(Vector3(-w / 2 + 0.05, lerpf(bot + 0.05, top - 0.05, i / 7.0), 0.02))
	bulbs(n, spots, 0.036, BULB_SH)
	return n

static func _line(p: Node3D, font: Font, text: String, w: float, h: float, y: float) -> void:
	var tm := TextMesh.new()
	tm.font = font
	tm.text = text
	tm.font_size = 64
	tm.pixel_size = 0.01
	tm.depth = 0.16
	tm.curve_step = 4.0
	var box_ := tm.get_aabb()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = GOLD_SH
	m.set_shader_parameter("lo", box_.position.y)
	m.set_shader_parameter("hi", box_.end.y)
	var s := Vector3(w / box_.size.x, h / box_.size.y, 0.8)
	var c := box_.get_center()
	_add(p, tm, m, Transform3D(Basis.from_scale(s), Vector3(-c.x * s.x, y - c.y * s.y, 0.075)))

static func bulbs(p: Node3D, at: Array[Vector3], r: float, code: String) -> void:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis(), at[i]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	mi.material_override = m
	p.add_child(mi)
