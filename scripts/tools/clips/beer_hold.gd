extends "res://scripts/tools/clips/base.gd"
# Drinks in the fist, seen from all sides in plain light: once round a drinker, then four builds with four things (sip, walk, dance).

const AT := Vector3(10.6, 3.0, 7.75)
var one: CharacterBody3D
var row: Array = []
var t := -1.0

func _init() -> void:
	first_person = false

func _who(female: bool, how: String) -> Dictionary:   # the extreme of 60
	var best := {}
	var top := -INF
	var r := RandomNumberGenerator.new()
	r.seed = 31 if female else 32
	for i in 60:
		var g: Dictionary = Templates.guest(r, female)
		var h: float = g.get("height", 1.0)
		var v: float = {"small": -h, "tall": h, "wide": g.get("build", 1.0)}[how]
		if v > top and int(g.get("hat", 0)) == 0 and (how != "tall" or female or (g["skin"] as Color).get_luminance() + (g["top"] as Color).get_luminance() > 1.1):
			top = v
			best = g
	return best

func _person(look_: Dictionary, at: Vector3, yaw: float, kind: String) -> CharacterBody3D:
	var c: CharacterBody3D = Character.new()
	c.setup(look_)
	scene.add_child(c)
	c.global_position = at + Vector3(0, 0.02, 0)
	c.rotation.y = deg_to_rad(yaw)
	c.set_physics_process(false)
	c.held = Character.make_item(kind)
	scene.add_child(c.held)
	return c

func stage() -> void:
	one = _person(_who(false, "tall"), AT, 90.0, "beer")
	var kinds := ["beer", "beer", "long_drink", "cup"]
	for i in 4:
		row.append(_person(_who(i % 2 == 0, ["small", "wide", "tall", "small"][i]), AT + Vector3(0, -40.0, -0.95 + 0.62 * i), 90.0, kinds[i]))
	_round(0.0)

func _round(u: float) -> void:   # u 0..1 once round him
	var a := deg_to_rad(90.0) - TAU * u
	look(AT + Vector3(sin(a), 0, cos(a)) * 1.3 + Vector3(0, 1.55, 0), AT + Vector3(0.08, 1.40, 0), 48.0)

func tick(dt: float) -> void:
	if t < 0.0:
		return
	t += dt
	if t < 5.0:
		_round(smoothstep(0.0, 1.0, t / 5.0) if t < 5.0 else 1.0)

func act() -> void:
	t = 0.0
	await wait(5.0)
	one.drink()
	await wait(1.8)
	t = -1.0
	one.global_position.y -= 40.0
	for c: Node3D in row:
		c.global_position.y = AT.y + 0.02
	look(AT + Vector3(2.15, 1.5, 0), AT + Vector3(0, 1.22, 0), 48.0)
	await wait(1.0)
	for c: Node in row:
		c.drink()
	await wait(2.0)
	for c: Node in row:
		c.anim_speed = 1.1
	await wait(2.0)
	for c: Node in row:
		c.anim_speed = -1.0
		c.set_dance(4)
	await wait(2.6)
