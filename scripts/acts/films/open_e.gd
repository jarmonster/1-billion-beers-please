# Before act 1, version E: ground floor hallway outside the kitchen. The dark phone lights up with the message on its lock screen; you
# put it away while you walk, the others hurry past. Dusk.
extends "res://scripts/acts/films/in_hand.gd"

func start_at() -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3(8.7, 0.0, 7.6))

func build() -> void:
	length = 8.8
	Daylight.apply(main, "dusk")
	wake = 0.75
	msgs = [{"at": 0.95, "who": "Katharina", "text": "Party starts in 4 minutes. We still have stuff to do!", "typing": 0.0, "time": "21:56"}]
	sound(0.95, "message", -6.0)
	back = Vector2(3.4, 4.8)
	away = Vector2(5.4, 6.4)
	var y := 1.6
	eyes = [[0.0, Vector3(12.3, y - 0.02, 8.1), 96.0, -30.0], [3.9, Vector3(12.3, y - 0.02, 8.1), 96.0, -30.0], [5.2, Vector3(11.3, y, 7.9), 94.0, -28.0],
		[6.3, Vector3(10.05, y, 7.7), 91.0, -12.0], [7.3, Vector3(9.0, y, 7.6), 90.0, -2.0], [7.8, Vector3(8.7, y, 7.6), 90.0, 0.0]]
	look("Johannes", Vector3(5.9, 0.0, 8.95), 80.0)
	_run("Juan", 4.6, 6.9, [Vector3(14.6, 0, 6.8), Vector3(12.2, 0, 6.85), Vector3(5.2, 0, 7.4), Vector3(4.55, 0, 8.6), Vector3(4.6, 0, 11.2)], "beer_crate")
	_run("Caro", 5.0, 7.2, [Vector3(3.4, 0, 10.6), Vector3(4.5, 0, 8.5), Vector3(5.6, 0, 8.3), Vector3(13.6, 0, 8.6)], "bottle_box")
	for who: Array in [["Pia", 7.0], ["Sophie", 9.0], ["Sophia", 10.0], ["Katharina", 11.0]]:
		elsewhere(who[0], Vector3(who[1], 6.0, 9.6), 90.0)
	set_up()

func _run(who: String, a: float, b: float, path: Array, what: String) -> void:   # carries it past and out of sight
	var c := look(who, path[0], 0.0)
	c.carry(Catalog.make(what))
	walk(c, a, b, path)
