# Before act 3, version A: the last guests stagger out of the front door, one is carried; one camera move through the first floor
# and out onto the balcony while the night turns into morning; the phone: Marc is there in 4 minutes.
extends "res://scripts/acts/films/film.gd"

const OUT := Vector3(-0.996, 0, 0.09)      # the way the three with the sleeper go
const ROOM := 5.4       # the move through the house ...
const PHONE := 12.4     # ... ends here
const UP := 14.3        # everybody wide awake

var sleeper: CharacterBody3D
var porters: Array = []
var bottle: Node3D
var helper: CharacterBody3D
var leaner: CharacterBody3D
var juan: CharacterBody3D
var others: Array = []    # [character, asleep, awake, time]
var mobile: Node3D

func build() -> void:
	length = 17.6
	Daylight.apply(main, "night")
	swing(take_door(Vector3(0, 1, 10.875)), DOOR_ANGLE)
	# 1: out of the front door
	shot(0, ROOM, Vector3(-4.7, 1.45, 16.3), Vector3(-4.5, 1.25, 15.4), Vector3(-1.3, 0.95, 10.9), Vector3(-2.1, 0.8, 10.9), 47)
	say(0.4, "THE LAST GUESTS", "are leaving, more or less")
	var solo := guest(12, Vector3(-1.9, 0, 11.6), -60)
	solo.set_drunk(1.0)
	var beer: Node3D = Character.make_item("beer")
	stage.add_child(beer)
	solo.held = beer
	walk(solo, 0.0, 4.9, [Vector3(-1.9, 0, 11.5), Vector3(-2.5, 0, 12.1), Vector3(-2.7, 0, 12.8), Vector3(-3.7, 0, 13.0), Vector3(-4.4, 0, 12.7), Vector3(-7.0, 0, 13.2)])
	helper = guest(31, Vector3(-0.6, 0, 10.6), -90)
	leaner = guest(44, Vector3(-0.6, 0, 11.0), -90)
	leaner.set_drunk(1.0)
	walk(helper, 0.0, 6.0, [Vector3(-0.7, 0, 10.55), Vector3(-3.0, 0, 10.0), Vector3(-5.6, 0, 10.4)])
	sleeper = guest(7, Vector3(2.2, 0.6, 10.75), -90)
	porters = [guest(18, Vector3(1, 0, 10.8), 90), guest(27, Vector3(3, 0, 10.8), -90)]
	bottle = litter("beer", Vector3.ZERO, 0, true)
	sound(0.5, "burp_large", -8.0)
	dip(ROOM)
	# 2: through the mess into the morning
	swing(take_door(Vector3(10.5, 4, 5.7)), DOOR_ANGLE)
	swing(take_door(Vector3(14.125, 4, 2.6)), DOOR_ANGLE)
	glide([[ROOM, Vector3(8.3, 4.55, 8.6), Vector3(10.6, 3.6, 6.2)], [ROOM + 1.7, Vector3(10.3, 4.4, 6.9), Vector3(10.9, 3.5, 3.0)],
		[ROOM + 3.3, Vector3(10.45, 4.25, 4.2), Vector3(12.2, 3.5, 1.4)], [ROOM + 5.0, Vector3(12.2, 4.3, 2.75), Vector3(15.0, 4.1, 2.5)],
		[PHONE, Vector3(14.75, 4.6, 2.5), Vector3(20.5, 5.3, -5.0)]], 64)
	cue(ROOM - 0.02, func() -> void: _say.call("", ""))
	say(ROOM + 4.6, "GOOD MORNING", "nobody cleaned up")
	_mess()
	# 3: the phone on his chest
	juan = mate("Juan", Vector3(10.9, 3.0, 1.2), 25)
	put(juan, lie())
	mobile = phone("MARC\n4 MINUTES")
	dip(PHONE)
	shot(PHONE, UP, Vector3(11.10, 3.66, 1.42), Vector3(11.05, 3.58, 1.34), Vector3(10.79, 3.22, 0.98), Vector3(10.79, 3.22, 0.97), 40)
	cue(PHONE - 0.02, func() -> void: _say.call("", ""))
	for i in 3:
		sound(PHONE + 0.25 + i * 0.6, "message", -6.0)
	say(PHONE + 0.6, "MARC", "\"I am there in 4 minutes\"")
	# 4: awake
	shot(UP, length, Vector3(12.25, 3.85, 3.7), Vector3(12.05, 3.8, 3.4), Vector3(11.3, 3.66, 0.9), Vector3(11.3, 3.68, 0.9), 50)
	_other("Johannes", Vector3(12.5, 3.52, -0.2), -90, {}, 0.45)
	_other("Pia", Vector3(9.8, 3.0, 0.5), 25, {}, 0.62)
	_other("Caro", Vector3(11.75, 3.0, 0.35), -5, {}, 0.8)
	say(UP + 0.1, "", "")
	say(UP + 1.0, "4 MINUTES", "until the landlord is here")
	sound(UP + 0.05, "thud_soft", -6.0, 1.3)

func _other(who: String, at: Vector3, yaw: float, p: Dictionary, late: float) -> void:
	var c := mate(who, at, yaw)
	put(c, lie(p))
	others.append([c, UP + late])

func _mess() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 42:
		var hall := i % 3 == 0
		var at := Vector3(r.randf_range(7.6, 12.8), 3.0, r.randf_range(6.3, 9.2)) if hall else Vector3(r.randf_range(8.6, 13.7), 3.0, r.randf_range(0.2, 5.3))
		if absf(at.x - 10.9) < 0.6 and absf(at.z - 1.2) < 1.0:
			continue
		litter("beer" if r.randf() < 0.6 else "cup", at, r.randf_range(0, 360), r.randf() < 0.3)
	for b: Array in [["trash_bag_full", Vector3(11.7, 3, 6.4), 30.0], ["trash_bag_full", Vector3(13.4, 3, 4.6), 80.0], ["trash_bag_full", Vector3(9.2, 3, 5.0), 0.0],
			["beer_crate", Vector3(11.9, 3, 4.2), 25.0], ["beer_crate", Vector3(9.3, 3, 8.9), 70.0]]:
		prop(b[0], b[1], b[2])
	var chair := prop("chair_wood", Vector3(12.6, 3.21, 3.6), 40)
	chair.rotation = Vector3(-PI * 0.5, deg_to_rad(40), 0)

func tick(dt: float) -> void:
	if t < ROOM:
		_carry_out()
	else:
		for c: Node3D in [sleeper, helper, leaner, porters[0], porters[1]]:
			c.visible = false
		bottle.visible = false
	if t > ROOM - 0.1 and t < PHONE + 0.2:
		Daylight.mix(main, "night", "morning", clampf((t - ROOM - 1.3) / (PHONE - ROOM - 1.8), 0.0, 1.0))
	if t > PHONE - 0.2:
		_wake()

func _carry_out() -> void:
	leaner.global_transform = Character.lean_spot(helper)
	if leaner.get("_leaning") == false:
		leaner.lean_on(helper)
	var at := Vector3(2.0, 0, 10.80) + OUT * 1.02 * t
	var yaw := atan2(OUT.x, OUT.z)
	var bob := 0.02 * sin(t * 9.0)
	sleeper.global_position = at + Vector3(0, 0.60 + bob, 0)
	sleeper.rotation.y = yaw
	put(sleeper, lie({"hip": 0.05, "fp": [-0.7, -0.7], "np": -0.35, "nz": 0.15 * sin(t * 4.0), "fl": Vector3(0.0, 0.10, 0.80), "fr": Vector3(0.0, 0.10, 0.80),
		"l": Vector3(0.42, -0.30, -0.35 + 0.05 * sin(t * 4.5)), "r": Vector3(-0.42, -0.30, -0.35 + 0.05 * sin(t * 4.5 + 1.0))}))
	var x := sleeper.global_transform
	bottle.global_position = x * Vector3(0, 0.17, -0.15)
	bottle.rotation = Vector3(0.05 * sin(t * 9.0), 0, 0.06 * sin(t * 5.0))
	var front: CharacterBody3D = porters[0]   # goes backwards, has the feet
	front.global_position = at + OUT * 1.32
	front.rotation.y = yaw + PI
	front.hold_at(x * Vector3(0.10, 0.17, 0.80), x * Vector3(-0.10, 0.17, 0.80))
	var rear: CharacterBody3D = porters[1]
	rear.global_position = at - OUT * 0.98
	rear.rotation.y = yaw
	rear.hold_at(x * Vector3(0.20, 0.02, -0.52), x * Vector3(-0.20, 0.02, -0.52))

func _wake() -> void:
	var breath := 0.012 * sin(t * 2.4)
	var up := pop((t - UP - 0.08) / 0.4) if t > UP + 0.08 else 0.0
	var hands := step(UP + 0.55, UP + 0.8, t)
	var p := blend(lie({"sp": breath, "l": Vector3(0.34, 0.09, 0.05)}), pose({"hip": 0.13, "pp": -0.05, "sp": 0.10, "np": -0.05, "l": Vector3(0.24, 0.12, -0.05), "r": Vector3(-0.24, 0.12, -0.05),
		"fl": Vector3(0.04, 0, 0.83), "fr": Vector3(-0.04, 0, 0.83), "fp": [-1.1, -1.1]}), up)
	p["l"] = (p["l"] as Vector3).lerp(Vector3(0.17, 0.88, 0.06), hands)
	p["r"] = (p["r"] as Vector3).lerp(Vector3(-0.17, 0.88, 0.06), hands)
	p["ll"] = lerpf(p["ll"], 1.1, hands)
	p["el"] = lerpf(p["el"], 1.1, hands)
	put(juan, p)
	var ring := 1.0 if fmod(t - PHONE - 0.25, 0.6) < 0.4 and t > PHONE + 0.25 and t < UP else 0.0
	var chest := (juan.joints["spine"] as Node3D).global_transform
	mobile.global_position = chest * Vector3(0.0, 0.19, 0.145) + Vector3(0, 0.003 * ring * absf(sin(t * 90.0)) + breath * 0.3, 0)
	mobile.rotation = Vector3(0, juan.rotation.y + 0.06 * ring * sin(t * 70.0), 0)
	mobile.visible = up < 0.3
	for o: Array in others:
		var c: CharacterBody3D = o[0]
		var k := pop((t - float(o[1])) / 0.4) if t > float(o[1]) else 0.0
		put(c, blend(lie(), pose({"hip": 0.13, "pp": 0.0, "sp": 0.12, "np": -0.1, "l": Vector3(0.24, 0.12, 0.0), "r": Vector3(-0.24, 0.12, 0.0),
			"fl": Vector3(0.04, 0, 0.83), "fr": Vector3(-0.04, 0, 0.83), "fp": [-1.1, -1.1]}), k))
