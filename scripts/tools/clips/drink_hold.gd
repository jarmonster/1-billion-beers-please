extends "res://scripts/tools/clips/base.gd"
# C held until the beer is empty (the first 7.6 s), then the same with a long drink. 1st floor hallway.

const AT := Vector3(12.0, 3.0, 7.6)

func my_look() -> Dictionary:   # pale, in a light top: the bottle has to stand out
	var n := 0
	while true:
		n += 1
		var t: Dictionary = Templates.seeded_avatar(n, n % 2 == 0)
		if (t["skin"] as Color).get_luminance() > 0.6 and (t["top"] as Color).get_luminance() > 0.55:
			return t
	return {}

func stage() -> void:
	place(AT, 90.0, -8.0)
	show_meters()
	var b: Node3D = Catalog.make("beer_bottle")
	b.set_meta("item", "beer")
	player.hold(b)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	look(AT + fwd * 1.3 + side * 0.75 + Vector3(0, 1.55, 0), AT + Vector3(0, 1.35, 0), 42.0)

func act() -> void:
	await wait(0.6)
	key(KEY_C, true)
	await wait(6.6)
	key(KEY_C, false)
	await wait(0.4)
	player.take().queue_free()
	var long_: Node3D = Catalog.make("long_drink")   # the cola, as the bar gives it: the level shows
	long_.set_meta("item", "long")
	player.hold(long_)
	await wait(1.0)
	key(KEY_C, true)
	await wait(7.0)
	key(KEY_C, false)
