# Before act 1, version A: Marc at the front door ("NO PARTIES"), drives off; heads pop out; the phone; everybody runs. Dusk.
extends "res://scripts/acts/films/film.gd"

const DOOR := Vector3(0, 1, 10.875)
const PARK := Vector3(-4.0, 0, 17.0)
const TURN := [PARK, Vector3(-4, 0, 25.5), Vector3(-20, 0, 25.5)]
const GONE := 9.5      # the car is out of the picture, the house lies still
const POP := 10.35     # the first head

var marc: CharacterBody3D
var finger: MeshInstance3D
var car: Node3D
var front: Node3D
var trio: Array = []      # in the doorway while he talks
var heads: Array = []     # [character, from, to, pose, time]

func build() -> void:
	length = 17.6
	Daylight.apply(main, "dusk")
	front = take_door(DOOR)
	swing(front, DOOR_ANGLE)
	marc = person(Marc.LOOKS[0], Vector3(-0.85, 0, 10.9), 90)
	finger = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.024, 0.085, 0.024)
	var m := StandardMaterial3D.new()
	m.albedo_color = Marc.LOOKS[0].skin
	bm.material = m
	finger.mesh = bm
	stage.add_child(finger)
	trio = [mate("Juan", Vector3(0.7, 0, 10.36), -90), mate("Caro", Vector3(0.55, 0, 11.42), -90), mate("Johannes", Vector3(1.35, 0, 11.52), -90)]
	car = Car.make()
	stage.add_child(car)
	car.position = PARK
	# 1: over their shoulders at Marc
	shot(0, 3.5, Vector3(2.5, 1.72, 11.0), Vector3(1.95, 1.62, 10.95), Vector3(-0.85, 1.4, 10.92), Vector3(-0.85, 1.5, 10.92), 44)
	say(0.35, "NO PARTIES", "said Marc, the landlord")
	# 2: the three angels
	shot(3.5, 5.3, Vector3(-1.75, 1.72, 10.1), Vector3(-1.6, 1.66, 10.15), Vector3(0.95, 1.32, 11.05), Vector3(0.95, 1.36, 11.05), 46)
	say(3.65, "", "\"never, Marc\"")
	# 3: into the car and off
	shot(5.3, 7.7, Vector3(-7.9, 1.5, 14.7), Vector3(-7.7, 1.45, 14.9), Vector3(-3.2, 1.0, 15.8), Vector3(-3.6, 0.9, 16.9), 52)
	shot(7.7, GONE, Vector3(-7.7, 1.45, 14.9), Vector3(-7.7, 1.45, 14.9), Vector3(-3.6, 0.9, 16.9), Vector3(-9.0, 0.6, 25.5), 52)
	say(5.3, "", "")
	walk(marc, 5.0, 6.75, [Vector3(-2.3, 0, 13.4), Vector3(-2.75, 0, 16.6)])
	cue(5.3, func() -> void:
		finger.visible = false
		let_go(marc, 0.05)
		for c: CharacterBody3D in trio:
			c.visible = false
		swing(front, 0.0))
	sound(5.35, "door", -8.0, 0.8)
	sound(7.15, "door", -4.0)
	# 4: silence, then the heads
	shot(GONE, 12.2, Vector3(-8.1, 1.9, 13.5), Vector3(-7.6, 1.95, 13.4), Vector3(0, 2.55, 12.0), Vector3(0, 2.55, 12.0), 40)
	var out := {"sp": 0.62, "np": -0.42, "l": Vector3(0.24, 0.98, 0.22), "r": Vector3(-0.24, 0.98, 0.22)}
	_head("Sophie", Vector3(0.75, 0, 10.72), Vector3(0.02, 0, 10.72), out, {"hip": 0.52, "fl": Vector3(0.05, 0, 0.12), "fr": Vector3(-0.05, 0, -0.2)}, 0.0)
	_head("Caro", Vector3(0.85, 0, 10.98), Vector3(0.12, 0, 10.98), out, {"hip": 0.80}, 0.12)
	_head("Johannes", Vector3(0.95, 0, 11.22), Vector3(0.16, 0, 11.22), out, {"hip": 0.925, "sp": 0.45, "np": -0.3}, 0.24)
	_head("Pia", Vector3(0.9, 3.05, 11.05), Vector3(0.22, 3.05, 11.05), out, {}, 0.5)
	_head("Sophia", Vector3(0.9, 3.05, 11.75), Vector3(0.22, 3.05, 11.75), out, {}, 0.64)
	_head("Katharina", Vector3(0.9, 0.42, 13.5), Vector3(0.2, 0.42, 13.5), out, {}, 0.86)
	_head("Juan", Vector3(-0.3, -0.75, 13.6), Vector3(-0.3, -0.12, 13.6), {"hip": 0.75, "sp": 0.2, "np": -0.1}, {}, 1.12)
	cue(POP - 0.12, func() -> void: swing(front, DOOR_ANGLE))
	for i in 5:
		sound(POP + [0.0, 0.12, 0.5, 0.86, 1.12][i], "thud_soft", -10.0, 1.2 + 0.15 * i)
	# 5: the phone
	shot(12.2, 13.9, Vector3(-2.15, 1.5, 11.75), Vector3(-1.75, 1.42, 11.6), Vector3(-0.1, 0.88, 10.95), Vector3(-0.1, 0.88, 10.95), 50)
	sound(12.25, "message", -6.0)
	cue(12.05, func() -> void: (heads[0][0] as CharacterBody3D).texting(true))
	say(12.75, "80 PEOPLE", "are on their way here")
	# 6
	rush(13.9)

func _head(who: String, from: Vector3, to: Vector3, p: Dictionary, more: Dictionary, late: float) -> void:
	var c := mate(who, from, -90)
	c.visible = false
	var q := pose(p)
	q.merge(more, true)
	heads.append([c, from, to, q, POP + late])

func tick(dt: float) -> void:
	if t < 5.3:
		_lecture()
	elif t < 8.0:
		_get_in()
	if t > 7.5 and t < GONE + 0.6:
		_drive()
	if t > GONE and t < 14.0:
		for i in heads.size():
			_peep(i, dt)

func _lecture() -> void:
	var w := sin(t * 9.0) * step(0.2, 0.5, t)
	var jab := 0.5 + 0.5 * sin(t * 2.1)
	put(marc, pose({"sp": 0.10 + 0.05 * jab, "np": 0.06 + 0.03 * absf(w), "nz": 0.05 * w, "sy": 0.10, "el": 0.35, "ll": 1.2,
		"r": Vector3(-0.13 + 0.075 * w, 1.47 + 0.02 * jab, 0.38), "l": Vector3(0.27, 1.02, 0.0), "fl": Vector3(0.06, 0, 0.05), "fr": Vector3(-0.06, 0, -0.03)}))
	finger.global_position = (marc.joints["elbow_r"] as Node3D).global_transform * ((marc._rest["r"]["P"] as Vector3) - (marc._rest["r"]["E"] as Vector3)) + Vector3(0, 0.085, 0)
	finger.global_basis = Basis(Vector3.RIGHT, 0.45 * w)
	for i in trio.size():   # all at the same time, a little too eager
		var c: CharacterBody3D = trio[i]
		var nod := maxf(sin((t - 3.7) * 9.5), -0.2) * step(3.7, 3.85, t) if t > 3.5 else 0.12 * maxf(sin(t * 3.0 + i), 0.0)
		put(c, pose({"np": 0.05 + 0.30 * nod, "ny": [-0.12, 0.14, 0.0][i], "nz": [0.12, -0.12, 0.05][i], "sp": 0.04 + 0.03 * nod,
			"l": Vector3(0.03, 1.0, 0.17), "r": Vector3(-0.03, 1.0, 0.18), "ll": 0.7, "el": 0.7}))

func _get_in() -> void:
	if t > 6.75:
		var k := step(6.75, 7.1, t)
		put(marc, pose({"hip": 0.925 - 0.45 * k, "sp": 0.03 + 0.75 * k, "np": -0.2 * k}))
		marc.global_position = Vector3(-2.75 - 0.5 * k, 0, 16.6)
		marc.rotation.y = lerp_angle(marc.rotation.y, deg_to_rad(-90), 0.2)
		marc.visible = t < 7.1
	var since := t - 7.1
	if since > 0.0 and t < 7.6:   # he sits, the door shuts
		car.position.y = -0.05 * exp(-since * 6.0) * cos(since * 22.0)
		car.rotation.z = -0.03 * exp(-since * 6.0) * cos(since * 18.0)

func _drive() -> void:
	(car.get_node("Flasher")).on = true
	var k := clampf((t - 7.65) / 2.3, 0.0, 1.0)
	var u := k * k
	var at := _bezier(u)
	var dir := _bezier(minf(u + 0.01, 1.0)) - _bezier(maxf(u - 0.01, 0.0))
	at.y = -0.07 * step(20.5, 24.0, at.z)
	(car.get_node("Flasher")).roll(at.distance_to(car.position))
	car.position = at
	car.rotation = Vector3(-0.035 * (1.0 - k) * step(0.0, 0.1, k), atan2(dir.x, dir.z), 0)
	if k >= 1.0:
		car.visible = false

func _bezier(u: float) -> Vector3:
	return (TURN[0] as Vector3).lerp(TURN[1], u).lerp((TURN[1] as Vector3).lerp(TURN[2], u), u)

func _peep(i: int, dt: float) -> void:
	var h: Array = heads[i]
	var c: CharacterBody3D = h[0]
	var at: float = h[4]
	if t < at - 0.05:
		return
	var k := pop((t - at) / 0.32)
	var back := step(13.62 + 0.06 * i, 13.82 + 0.06 * i, t)
	c.visible = back < 1.0
	c.global_position = (h[1] as Vector3).lerp(h[2], k * (1.0 - back))
	var q: Dictionary = (h[3] as Dictionary).duplicate()
	# after him down the street (their left), the other way, then at the phone
	var look := 0.75 * step(at + 0.2, at + 0.4, t) - 1.3 * step(POP + 1.15, POP + 1.35, t) + 0.55 * step(12.0, 12.2, t)
	q["ny"] = look
	if i < 3 and t > 12.2:
		var read := step(12.5 + 0.12 * i, 12.7 + 0.12 * i, t) * (1.0 - step(13.35, 13.45, t))
		q["np"] = lerpf(q["np"], [-0.05, 0.12, 0.35][i], read)
		q["ny"] = lerpf(0.0, [0.0, 0.0, 0.0][i], read)
		q["nz"] = [0.0, 0.12, -0.10][i] * read
	put(c, q)
	c.rotation.y = deg_to_rad(-90.0 + (22.0 * step(12.0, 12.1, t) if i < 3 else 0.0))
