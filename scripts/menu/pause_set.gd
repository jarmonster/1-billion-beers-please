# The pause screen's 3D set: the main menu's drinks table again, on two spots (page 0 pause, page 1 "are you sure"), and a
# bulb sign hanging in front of the camera. Lives in a SubViewport with its own world (pause_menu.gd). Time stands still
# while it is up, so nothing here uses delta, TIME or tweens: pause_menu calls step() with real seconds.
extends Node3D

const Things = preload("res://scripts/menu/things.gd")
const Catalog = preload("res://scripts/props/catalog.gd")

const TOP := 0.75
const FRONT := 0.12
const PAGE_X := 1.5        # the second page's spot along the table
const SIDE := 0.24
const SLIDE := 0.3         # s
const COASTER := 0.008

var cam := Camera3D.new()
var things: Array = []     # [page][i] -> things.gd dictionary + x, scale, up
var _signs: Array[Node3D] = []
var _holder := Node3D.new()
var _spot := SpotLight3D.new()
var _sweep: Array[OmniLight3D] = []
var _bubbles: Array = []   # [{node, d, r, a, lo, hi, v, phase}]
var _mats: Array[ShaderMaterial] = []   # their shaders take the real time as `now`
var _page := 0
var _sel := 0
var _k := 1.0
var _t := 0.0
static var _shaders := {}   # kept between openings: compiled once

func _init(font: Font) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.36, 0.68)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for i in 3:
		_put("table_dining", Vector3(-0.45 + i * 1.2, 0, -0.07), 0.0, Vector3(1.22, TOP, 0.9))
	for e: Array in [["beer_bottle", -0.55, -0.27], ["beer_bottle", -0.47, -0.36], ["cig_pack", -0.46, -0.05], ["long_drink", 0.58, -0.3],
			["shots_tray", 0.75, -0.18], ["beer_bottle", 2.04, -0.28], ["long_drink", 0.98, -0.26]]:
		_put(e[0], Vector3(e[1], TOP, e[2]), 0.4)
	_row(0, [Things.beer(), Things.water()], [1.15, 1.6])
	_row(1, [Things.baby(), Things.whiskey()], [1.3, 1.15])
	_drops(things[0][0])
	_fizz(things[0][0], 0.02, 0.362, 0.43, 7, 0.006)
	_fizz(things[0][1], 0.032, 0.012, 0.124, 12, 0.005)
	_lights()
	cam.fov = 50.0
	cam.near = 0.1
	cam.far = 6.0
	cam.rotation_degrees.x = -10.0
	add_child(cam)
	cam.current = true
	_holder.position = Vector3(0, 0.425, -1.2)
	cam.add_child(_holder)
	_sign(font, "NOT PAUSED" if Net.running else "PAUSED", 0.72 if Net.running else 0.58)   # co-op: the night goes on
	_sign(font, "ARE YOU SURE?", 0.82)
	step(0.0)

func _put(type: String, at: Vector3, yaw := 0.0, size: Variant = null) -> void:
	var n := Catalog.make(type, null, size)
	n.position = at
	n.rotation.y = yaw
	add_child(n)

func _row(page: int, list: Array, scales: Array) -> void:
	for i in 2:
		var d: Dictionary = list[i]
		var x := page * PAGE_X + (i * 2 - 1) * SIDE
		d["x"] = x
		d["scale"] = scales[i]
		d["up"] = 0.0
		var n := d["node"] as Node3D
		n.scale = Vector3.ONE * float(scales[i])
		n.position = Vector3(x, TOP + COASTER, FRONT)
		add_child(n)
		var r := float(d["hw"]) * float(scales[i]) + 0.022
		var at := Node3D.new()
		at.position = Vector3(x, TOP, FRONT)
		add_child(at)
		Things.cyl(at, r, r, 0.0, COASTER * 0.7, Things.mat("plaster", Color(0.5, 0.06, 0.04), 8.0), 12)
		Things.cyl(at, r - 0.012, r - 0.012, 0.0, COASTER, Things.mat("plaster", Color(0.5, 0.34, 0.17), 8.0), 12)
	things.append(list)

# ice cold: beads of water on the bottle
func _drops(d: Dictionary) -> void:
	var m := Things.mat("plaster", Color(0.75, 0.88, 1.0), 6.0, 0.45)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 46:
		var a := rng.randf() * TAU
		var y := rng.randf_range(0.012, 0.215)
		var r := 0.053 if y < 0.18 else lerpf(0.05, 0.022, (y - 0.18) / 0.065)
		var b := Things.box(d["node"], Vector3(-0.0022, -0.003, -0.0015), Vector3(0.0022, 0.003 + 0.006 * (i % 5 / 4), 0.0015), m)
		b.transform = Transform3D(Basis(Vector3.UP, a), Vector3(sin(a) * r, y, cos(a) * r))

func _fizz(d: Dictionary, r: float, lo: float, hi: float, count: int, size: float) -> void:
	var m := Things.mat("plaster", Color(0.95, 0.98, 1.0), 6.0, 0.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = count
	for i in count:
		var b := Things.box(d["node"], Vector3.ONE * -size * 0.5, Vector3.ONE * size * 0.5, m)
		_bubbles.append({"node": b, "d": d, "r": r * sqrt(rng.randf()), "a": rng.randf() * TAU, "lo": lo, "hi": hi,
			"v": rng.randf_range(0.35, 0.8), "phase": rng.randf()})

func _lights() -> void:
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, 24, 0)
	key.light_color = Color(1.0, 0.82, 0.62)
	key.light_energy = 0.45
	add_child(key)
	for c: Color in [Color(1.0, 0.1, 0.55), Color(0.1, 0.6, 1.0)]:
		var l := OmniLight3D.new()
		l.light_color = c
		l.omni_range = 1.3
		l.light_energy = 1.3
		add_child(l)
		_sweep.append(l)
	_spot.spot_range = 2.0
	_spot.spot_angle = 13.0
	_spot.spot_attenuation = 0.4
	_spot.light_color = Color(1.0, 0.92, 0.7)
	_spot.light_energy = 3.4
	_spot.rotation_degrees.x = -58.0
	add_child(_spot)

func _timed(code: String) -> ShaderMaterial:
	if not _shaders.has(code):
		var sh := Shader.new()
		sh.code = code.replace("TIME", "now").replace("render_mode unshaded;", "render_mode unshaded;\nuniform float now = 0.0;")
		_shaders[code] = sh
	var m := ShaderMaterial.new()
	m.shader = _shaders[code]
	_mats.append(m)
	return m

# A board like the main menu's sign: gold letters, running bulbs, one of them dying.
func _sign(font: Font, text: String, w: float) -> void:
	var n := Node3D.new()
	var h := 0.21
	for x: float in [-w * 0.36, w * 0.36]:
		Things.cyl(n, 0.005, 0.005, h * 0.5, 0.4, Things.mat("metal", Color(0.6, 0.6, 0.65)), 5).position.x = x
	Things.box(n, Vector3(-w / 2, -h / 2, -0.03), Vector3(w / 2, h / 2, 0.0), Things.mat("beam", Color(0.55, 0.3, 0.2), 0.0, 0.5))
	Things.box(n, Vector3(-w / 2 + 0.028, -h / 2 + 0.028, -0.01), Vector3(w / 2 - 0.028, h / 2 - 0.028, 0.006),
		Things.mat("plaster", Color(0.06, 0.014, 0.035), 0.0, 0.6))
	Things._line(n, font, text, w - 0.11, 0.105, 0.0)
	var letters := n.get_child(n.get_child_count() - 1) as MeshInstance3D
	letters.scale.z = 0.14
	letters.position.z = 0.022
	var old := letters.material_override as ShaderMaterial
	var gold := _timed(Things.GOLD_SH)
	gold.set_shader_parameter("lo", old.get_shader_parameter("lo"))
	gold.set_shader_parameter("hi", old.get_shader_parameter("hi"))
	letters.material_override = gold
	var spots: Array[Vector3] = []
	var nx := int(w / 0.065)
	for i in nx:
		spots.append(Vector3(lerpf(-w / 2 + 0.014, w / 2 - 0.014, float(i) / nx), h / 2 - 0.014, 0.008))
	for i in 3:
		spots.append(Vector3(w / 2 - 0.014, lerpf(h / 2 - 0.014, -h / 2 + 0.014, i / 3.0), 0.008))
	for i in nx:
		spots.append(Vector3(lerpf(w / 2 - 0.014, -w / 2 + 0.014, float(i) / nx), -h / 2 + 0.014, 0.008))
	for i in 3:
		spots.append(Vector3(-w / 2 + 0.014, lerpf(-h / 2 + 0.014, h / 2 - 0.014, i / 3.0), 0.008))
	Things.bulbs(n, spots, 0.01, Things.BULB_SH)
	var bulbs := n.get_child(n.get_child_count() - 1) as MultiMeshInstance3D
	bulbs.material_override = _timed(Things.BULB_SH.replace("void fragment() { ALBEDO = mix(vec3(0.28, 0.1, 0.02), vec3(1.0, 0.82, 0.4), on); }",
		"varying flat float dead;\nvoid fragment() { ALBEDO = mix(vec3(0.28, 0.1, 0.02), vec3(1.0, 0.82, 0.4), on); }")
		.replace("void vertex() {", "varying flat float bad;\nvoid vertex() { bad = float(INSTANCE_ID == 2);")
		.replace("ALBEDO = mix(vec3(0.28, 0.1, 0.02), vec3(1.0, 0.82, 0.4), on);",
			"float f = step(0.45, fract(sin(floor(TIME * 13.0) * 12.9898) * 43758.5453));\n\tALBEDO = mix(vec3(0.28, 0.1, 0.02), vec3(1.0, 0.82, 0.4), mix(on, f, bad));"))
	_holder.add_child(n)
	_signs.append(n)

# ---------- what pause_menu.gd calls ----------

func go(page: int) -> void:
	if page != _page:
		_page = page
		_k = 0.0

func select(i: int) -> void:
	_sel = i

func sliding() -> bool:
	return _k < 1.0

func thing_x(page: int, i: int) -> float:
	return things[page][i]["x"]

# 320x240 point of a spot on the table, from where the camera is now
func screen_x(page: int, i: int) -> float:
	return cam.unproject_position(Vector3(thing_x(page, i), TOP, FRONT)).x - _side()

# How far the 320x240 frame lies from the left edge (split screen: a wider picture).
func _side() -> float:
	return floorf((cam.get_viewport().get_visible_rect().size.x - 320.0) * 0.5)

func screen_rect(page: int, i: int) -> Rect2:
	var d: Dictionary = things[page][i]
	var hw := float(d["hw"]) * float(d["scale"])
	var a := cam.unproject_position(Vector3(d["x"] - hw, TOP + float(d["h"]) * float(d["scale"]), FRONT))
	var b := cam.unproject_position(Vector3(d["x"] + hw, TOP, FRONT))
	return Rect2(a - Vector2(_side(), 0), b - a)

func step(dt: float) -> void:
	_t += dt
	_k = minf(1.0, _k + dt / SLIDE)
	var k := _k * _k * (3.0 - 2.0 * _k)
	var x := lerpf((1 - _page) * PAGE_X, _page * PAGE_X, k)
	cam.position = Vector3(x, TOP + 0.42 + 0.003 * sin(_t * 0.9), FRONT + 0.98)
	# the sign turns over with the slide and shows its other face half way
	var shown := _page if k >= 0.5 else 1 - _page
	_signs[0].visible = shown == 0
	_signs[1].visible = shown == 1
	_holder.rotation = Vector3(PI * (k if k < 0.5 else k - 1.0) + 0.05 * sin(_t * 1.1), 0.07 * sin(_t * 0.7), 0.012 * sin(_t * 0.9))
	for p in 2:
		for i in 2:
			var d: Dictionary = things[p][i]
			var n := d["node"] as Node3D
			var on := p == _page and i == _sel
			d["up"] = move_toward(d["up"], 1.0 if on else 0.0, dt * 6.0)
			var up: float = d["up"]
			n.position.y = TOP + COASTER + (0.035 + 0.008 * sin(_t * 4.0)) * up
			n.rotation.y = lerp_angle(n.rotation.y, sin(_t * 1.7) * 0.8 if on else 0.0, 1.0 - exp(-dt * 8.0))
			n.rotation.z = sin(_t * 2.6) * 0.05 * up
	var goal := thing_x(_page, _sel)
	_spot.position = Vector3(lerpf(_spot.position.x, goal, 1.0 - exp(-dt * 14.0)) if dt > 0.0 else goal, TOP + 1.05, FRONT + 0.68)
	_sweep[0].position = Vector3(x + sin(_t * 1.3) * 0.7, TOP + 0.3, -0.25 + 0.2 * cos(_t * 1.3))
	_sweep[1].position = Vector3(x + sin(_t * 0.9 + 2.5) * 0.7, TOP + 0.35, 0.05 + 0.25 * cos(_t * 0.9))
	for b: Dictionary in _bubbles:
		var f := fposmod(float(b["phase"]) + _t * float(b["v"]), 1.0)
		var n := b["node"] as Node3D
		var a := float(b["a"]) + sin(_t * 3.0 + float(b["phase"]) * 9.0) * 0.4
		n.position = Vector3(cos(a) * float(b["r"]), lerpf(b["lo"], b["hi"], f), sin(a) * float(b["r"]))
		# the bottle only foams while it is in the hand
		n.visible = float(b["hi"]) < 0.3 or float((b["d"] as Dictionary)["up"]) > 0.5
	for m in _mats:
		m.set_shader_parameter("now", _t)
