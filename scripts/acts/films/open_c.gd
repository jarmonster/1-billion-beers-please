# Before act 1, version C: you sit in the corner of the sofa in the attic with the phone, Pia beside you with hers; the message; you put
# it away and get up, and so does she. Dusk.
extends "res://scripts/acts/films/in_hand.gd"

const UP := 6.5   # Pia gets up
const FLOOR_Y := 6.0
var pia: CharacterBody3D
var johannes: CharacterBody3D
var seat := Vector3(15.30, FLOOR_Y, 10.45)
var stand := Vector3(14.50, FLOOR_Y, 10.35)

func start_at() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(4.0)), Vector3(13.45, FLOOR_Y, 11.6))

func build() -> void:
	length = 9.4
	Daylight.apply(main, "dusk")
	living_room(true)
	msgs = [{"at": -1.0, "who": "", "text": "Sitting down for 5 min", "typing": 0.0, "time": "21:41"},
		{"at": 1.35, "who": "Katharina", "text": "Party starts in 4 minutes. We still have stuff to do!", "typing": 1.0, "time": "21:56"}]
	sound(1.35, "message", -6.0)
	back = Vector2(3.7, 5.2)
	away = Vector2(5.9, 6.9)
	var eye := Vector3(14.35, FLOOR_Y + 1.13, 12.72)   # on the short part, looking north
	eyes = [[0.0, eye, -8.0, -27.0], [5.6, eye, -8.0, -27.0], [6.5, eye + Vector3(-0.03, -0.02, -0.14), -7.0, -15.0],
		[7.5, Vector3(14.05, FLOOR_Y + 1.30, 12.2), -2.0, -9.0], [8.4, Vector3(13.52, FLOOR_Y + 1.56, 11.67), 3.0, -2.0]]
	pia = look("Pia", seat, -90.0)
	johannes = look("Johannes", Vector3(12.2, FLOOR_Y, 8.1), 180.0)
	walk(pia, UP + 1.25, UP + 2.75, [stand, Vector3(14.15, FLOOR_Y, 9.4), Vector3(13.75, FLOOR_Y, 8.5)])
	for who: Array in [["Juan", 7.0], ["Caro", 8.0], ["Sophie", 9.0], ["Sophia", 10.0], ["Katharina", 11.0]]:
		elsewhere(who[0], Vector3(who[1], 0.0, 7.0), 90.0)
	set_up()

func tick(dt: float) -> void:
	super(dt)
	var texting := sit({"np": 0.42, "l": Vector3(0.07, 0.86, 0.30), "r": Vector3(-0.07, 0.84, 0.30)})
	var ready := pose({"hip": 0.66, "pz": 0.16, "sp": 0.55, "np": -0.2, "l": Vector3(0.24, 0.66, 0.30), "r": Vector3(-0.24, 0.66, 0.30), "fl": Vector3(0.05, 0, 0.36), "fr": Vector3(-0.05, 0, 0.36)})
	var u := t - UP
	if u < 1.3:
		var over := step(5.2, 5.8, t) * (1.0 - step(0.2, 0.7, u))   # a look at you first
		var p := blend(texting, ready, step(0.0, 0.45, u))
		p["ny"] += 0.8 * over
		p["np"] -= 0.35 * over
		put(pia, blend(p, pose(), step(0.45, 1.15, u)))
		pia.global_position = seat.lerp(stand, step(0.3, 1.15, u))
	else:   # and off to the table
		let_go(pia)
	if t < 7.6:   # Johannes measures the table with his hands
		put(johannes, pose({"hip": 0.88, "sp": 0.42, "np": 0.15, "ny": 0.3 * sin(t * 1.4), "l": Vector3(0.30, 0.80, 0.42), "r": Vector3(-0.30, 0.80, 0.42)}))
	else:
		let_go(johannes, 0.5)
