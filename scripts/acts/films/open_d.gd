# Before act 1, version D: you stand in the attic, one message after the other; when you look up, Juan and Caro have the big table
# between them and Juan waves you over. Dusk.
extends "res://scripts/acts/films/in_hand.gd"

const FLOOR_Y := 6.0
var juan: CharacterBody3D
var caro: CharacterBody3D
var table: Node3D
var table_y := 0.0

func start_at() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-30.0)), Vector3(10.5, FLOOR_Y, 10.0))

func build() -> void:
	length = 9.2
	Daylight.apply(main, "dusk")
	living_room(true)
	msgs = [{"at": 0.75, "who": "Katharina", "text": "Party starts in 4 minutes!", "typing": 0.6, "time": "21:56"},
		{"at": 1.65, "who": "Caro", "text": "We still have stuff to do!", "typing": 0.5, "time": "21:56"},
		{"at": 2.5, "who": "Juan", "text": "Phone away. Table. NOW", "typing": 0.45, "time": "21:56"}]
	for m: Dictionary in msgs:
		sound(m.at, "message", -6.0)
	pan = Vector3(2.0, 2.6, 24.0)
	back = Vector2(3.8, 5.2)
	away = Vector2(5.7, 6.7)
	var eye := Vector3(10.5, FLOOR_Y + 1.6, 10.0)
	eyes = [[0.0, eye + Vector3(-0.05, -0.03, 0.12), 24.0, -30.0], [5.3, eye + Vector3(-0.05, -0.03, 0.12), 20.0, -30.0], [6.4, eye + Vector3(-0.03, -0.01, 0.07), 0.0, -15.0],
		[7.4, eye, -24.0, -4.0]]
	juan = look("Juan", Vector3(13.72, FLOOR_Y, 7.0), -90.0)
	caro = look("Caro", Vector3(10.68, FLOOR_Y, 7.0), 90.0)
	for who: Array in [["Johannes", 7.0], ["Pia", 8.0], ["Sophie", 9.0], ["Sophia", 10.0], ["Katharina", 11.0]]:
		elsewhere(who[0], Vector3(who[1], 0.0, 7.0), 90.0)
	for n: Node3D in get_tree().get_nodes_in_group("catalog"):
		if str(n.get_meta("type", "")) == "beer_pong" and n.global_position.distance_to(Vector3(12.2, FLOOR_Y, 7.0)) < 1.0:
			table = n
			table_y = n.position.y
	for x: float in [5.75, 7.35]:
		sound(x, "thud_soft", -8.0)
	set_up()

func tick(dt: float) -> void:
	super(dt)
	var lift := 0.0   # up, down, up, down
	for x: float in [4.6, 6.2]:
		lift = maxf(lift, step(x, x + 0.35, t) * (1.0 - step(x + 0.9, x + 1.15, t)))
	if table != null:
		table.position.y = table_y + 0.07 * lift
	for c: CharacterBody3D in [caro, juan]:
		if t > 7.5 and c == caro or t > 8.5:
			let_go(c, 0.5)
			continue
		var y := 0.78 + 0.07 * lift
		var p := pose({"hip": 0.80 + 0.03 * lift, "pz": -0.10, "sp": 0.42 - 0.10 * lift, "np": -0.12, "l": Vector3(0.27, y, 0.40), "r": Vector3(-0.27, y, 0.40), "fl": Vector3(0.10, 0, 0.08), "fr": Vector3(-0.10, 0, -0.12)})
		if c == juan:   # come here
			var wave := pose({"sp": 0.04, "ny": 0.62, "r": Vector3(-0.42, 1.62 + 0.07 * sin(t * 11.0), 0.22), "l": Vector3(0.27, 0.86, 0.30)})
			p = blend(p, wave, step(7.35, 7.75, t))
		put(c, p)

func clean_up() -> void:
	if table != null and is_instance_valid(table):
		table.position.y = table_y
	super()
