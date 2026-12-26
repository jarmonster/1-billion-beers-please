# Before act 1, version B: seven flatmates sunk into the sofa in front of the TV; the phone: 80 people are coming; they look at
# each other, jump up and run in all directions. Dusk.
extends "res://scripts/acts/films/film.gd"

const JUMP := 9.75
const EAST := -90.0   # the sofa looks west: local +z = world -x, local +x = world +z

const FLOOR_Y := 6.0
var seats: Array = []     # [character, home, yaw, pose, ny when they look at each other, runs through these points]
var mobile: Node3D
var glow: OmniLight3D     # the TV on their faces
var telly := StandardMaterial3D.new()

func build() -> void:
	length = 16.0
	Daylight.apply(main, "dusk")
	living_room()
	_seat("Katharina", Vector3(-0.62, 0, 0.06), 6, {"np": 0.28, "nz": 0.18, "sz": 0.05}, 1.0, [Vector3(13.4, 6, 7.0), Vector3(10.0, 6, 6.5)])
	_seat("Johannes", Vector3(-0.13, 0, 0.12), 0, {"np": -0.55, "nz": -0.1, "pp": -0.5, "fl": Vector3(0.12, 0, 0.62), "fr": Vector3(-0.10, 0, 0.55), "hip": 0.55}, -1.0,
		[Vector3(14.1, 6, 7.4), Vector3(13.9, 6, 5.0)])
	_seat("Pia", Vector3(0.36, 0, 0.04), -4, {"np": 0.22, "l": Vector3(0.05, 0.78, 0.2), "r": Vector3(-0.05, 0.76, 0.2)}, 1.0, [Vector3(13.3, 6, 9.6), Vector3(10.2, 6, 10.4)])
	_seat("Caro", Vector3(0.83, 0, 0.05), -6, {"np": 0.10, "nz": -0.55, "sz": -0.10, "fl": Vector3(0.0, 0, 0.42), "fr": Vector3(0.0, 0, 0.5)}, -1.0,
		[Vector3(14.5, 6, 9.6), Vector3(14.2, 6, 13.0)])
	_seat("Sophie", Vector3(1.40, 0, -0.06), -28, {"hip": 0.58, "np": 0.30, "fl": Vector3(0.03, 0.38, 0.30), "fr": Vector3(-0.03, 0.38, 0.27),
		"l": Vector3(0.10, 0.80, 0.33), "r": Vector3(-0.10, 0.80, 0.33)}, -0.9, [Vector3(13.6, 6, 10.4), Vector3(10.4, 6, 11.6)])
	_seat("Sophia", Vector3(1.50, 0, 0.36), -90, {"np": 0.25, "nz": 0.15}, 0.35, [Vector3(14.5, 6, 11.4), Vector3(14.2, 6, 10.0), Vector3(14.0, 6, 6.2)])
	_seat("Juan", Vector3(0.12, 0, 0.86), 4, {"hip": 0.15, "pp": -0.35, "np": 0.15, "fl": Vector3(0.05, 0, 0.72), "fr": Vector3(-0.02, 0.05, 0.70), "fp": [-0.9, -0.9],
		"l": Vector3(0.24, 0.42, 0.26), "r": Vector3(-0.22, 0.40, 0.30)}, 0.0, [Vector3(13.0, 6, 7.5), Vector3(10.4, 6, 8.6)])
	(seats[6][0] as CharacterBody3D).held = _beer()
	var table := prop("table_coffee", sofa * Vector3(0.45, 0, 2.05), EAST)
	var top: float = 6.0 + 0.42
	mobile = phone("80 PEOPLE\nARE COMING")
	mobile.position = Vector3(table.position.x - 0.08, top, 8.62)
	mobile.rotation.y = deg_to_rad(EAST)
	for b: Array in [["beer", 0.12, 8.42, 0.0], ["beer", 0.16, 8.98, 40.0], ["cup", -0.02, 8.95, 0.0], ["beer", 0.05, 9.12, 0.0]]:
		litter(b[0], Vector3(table.position.x + b[1], top, b[2]), b[3], b[3] == 0.0)
	telly.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.465, 0.385)
	qm.material = telly
	quad.mesh = qm
	stage.add_child(quad)
	quad.position = Vector3(6.335, 6.842, 9.072)
	quad.rotation.y = PI * 0.5
	glow = OmniLight3D.new()
	glow.omni_range = 6.0
	glow.light_color = Color(0.55, 0.72, 1.0)
	stage.add_child(glow)
	glow.position = Vector3(11.8, 7.1, 8.7)
	# 1: nothing happens
	shot(0, 1.7, Vector3(15.85, 7.30, 8.42), Vector3(15.80, 7.27, 8.42), Vector3(6.3, 6.85, 8.98), Vector3(6.3, 6.85, 8.98), 27)
	shot(1.7, 3.6, Vector3(11.5, 7.55, 8.1), Vector3(12.2, 7.25, 8.5), Vector3(15.5, 6.7, 8.75), Vector3(15.5, 6.72, 8.8), 47)
	say(0.4, "NO PLANS", "none at all")
	# 2: the phone
	shot(3.6, 6.0, Vector3(13.10, 6.76, 8.50), Vector3(13.20, 6.70, 8.54), Vector3(13.50, 6.39, 8.62), Vector3(13.51, 6.39, 8.62), 40)
	say(3.6, "", "")
	for i in 3:
		sound(3.8 + i * 0.75, "message", -6.0)
	say(4.35, "80 PEOPLE ARE COMING", "tonight, to this house")
	# 3: slow heads
	shot(6.0, 9.35, Vector3(13.05, 7.0, 8.45), Vector3(13.45, 6.98, 8.75), Vector3(15.5, 6.86, 8.72), Vector3(15.5, 6.88, 8.82), 47)
	say(6.0, "", "")
	# 4: up and away
	shot(9.35, 12.2, Vector3(11.9, 6.75, 8.7), Vector3(11.7, 6.8, 8.7), Vector3(15.3, 6.85, 8.75), Vector3(15.3, 6.8, 8.75), 58)
	sound(JUMP + 0.4, "thud", -6.0)
	sound(JUMP + 0.55, "thud_soft", -6.0, 0.8)
	# 5
	rush(12.2)

func _beer() -> Node3D:
	var b: Node3D = Character.make_item("beer")
	stage.add_child(b)
	return b

func _seat(who: String, at: Vector3, turn: float, p: Dictionary, ny: float, way: Array) -> void:
	var c := mate(who, sofa * at, EAST + turn)
	var home := c.global_position
	var late: float = 0.55 if who == "Juan" else 0.03 * (seats.size() % 3)
	var q := sit(p)
	put(c, q)
	var land := home + Vector3(-0.62 if who != "Juan" else -0.1, 0, 0)
	if who in ["Sophie", "Sophia"]:
		land = home + Vector3(-1.0, 0, 0.1)
	var path := [land]
	path.append_array(way)
	var len := 0.0
	for i in range(1, path.size()):
		len += (path[i] as Vector3).distance_to(path[i - 1])
	walk(c, JUMP + late + 0.52, JUMP + late + 0.52 + len / 3.7, path)
	_walks[-1]["t0"] = JUMP + late + 0.52
	seats.append([c, home, deg_to_rad(EAST + turn), q, ny, land, JUMP + late])

func tick(_dt: float) -> void:
	glow.light_energy = 1.1 + 0.5 * sin(t * 7.0) * sin(t * 3.1) + (0.5 if int(t * 3.0) % 4 == 0 else 0.0)
	telly.albedo_color = Color(0.35, 0.5, 0.75).lerp(Color(0.95, 0.9, 0.8), clampf(glow.light_energy - 0.7, 0.0, 1.0))
	glow.visible = t < 12.2
	var ring := 1.0 if fmod(t - 3.8, 0.75) < 0.5 and t > 3.8 and t < 5.9 else 0.0
	mobile.position.y = 6.42 + 0.003 * ring * absf(sin(t * 90.0))
	mobile.rotation.y = deg_to_rad(EAST) + 0.05 * ring * sin(t * 70.0) + 0.10 * step(3.8, 5.9, t)
	for i in seats.size():
		if t < float(seats[i][6]) + 0.56:
			_lounge(i)

func _lounge(i: int) -> void:
	var s: Array = seats[i]
	var c: CharacterBody3D = s[0]
	var p: Dictionary = (s[3] as Dictionary).duplicate()
	var up: float = s[6]
	var breath := sin(t * 1.5 + i * 1.7)
	p["sp"] += 0.02 * breath
	p["np"] += 0.02 * breath
	if i == 6:   # reads the phone, then the news sinks in: slowly round to the others
		var read := step(4.1, 4.6, t)
		p["np"] += 0.35 * read * (1.0 - step(6.4, 7.2, t))
		p["sp"] += 0.25 * read * (1.0 - step(6.6, 7.6, t))
		p["ny"] += 1.25 * step(6.5, 7.4, t) - 1.25 * step(8.5, 9.1, t)
	else:   # one after the other to the neighbour, then all to the front
		var from: float = 6.35 + [0.0, 0.55, 0.75, 1.1, 1.3, 1.5][i]
		var awake := step(from - 0.2, from + 0.3, t)
		p["np"] = lerpf(p["np"], 0.06, awake)
		p["nz"] = lerpf(p["nz"], 0.0, awake)
		p["sz"] = lerpf(p["sz"], 0.0, awake)
		p["ny"] += float(s[4]) * step(from, from + 0.7, t) * (1.0 - step(8.5, 9.1, t))
	if t > up:   # duck, fly, land
		var crouch := pose({"hip": 0.70, "pz": 0.22, "sp": 0.7, "np": -0.4, "l": Vector3(0.36, 0.9, -0.12), "r": Vector3(-0.36, 0.9, -0.12), "fl": Vector3(0.04, 0, 0.40), "fr": Vector3(-0.04, 0, 0.40)})
		var high := pose({"hip": 0.95, "sp": -0.08, "np": -0.12, "l": Vector3(0.38, 1.85, 0.12), "r": Vector3(-0.38, 1.85, 0.12), "fl": Vector3(0.10, 0.10, -0.12), "fr": Vector3(-0.10, 0.18, -0.10)})
		var u := t - up
		p = blend(p, crouch, step(0.0, 0.14, u))
		p = blend(p, high, step(0.14, 0.27, u))
		var k := clampf((u - 0.14) / 0.38, 0.0, 1.0)
		c.global_position = (s[1] as Vector3).lerp(s[5], k) + Vector3(0, 1.4 * k * (1.0 - k), 0)
		if u > 0.52:
			let_go(c, 0.18)
			return
	put(c, p)
