extends "res://scripts/tools/clips/base.gd"
# In the living room, under the party lights.

const AT := Vector3(12.0, 6.0, 9.0)

func my_look() -> Dictionary:   # pale, in a light top: the bottle has to stand out
	var n := 0
	while true:
		n += 1
		var t: Dictionary = Templates.seeded_avatar(n, n % 2 == 0)
		if (t["skin"] as Color).get_luminance() > 0.6 and (t["top"] as Color).get_luminance() > 0.55:
			return t
	return {}

func stage() -> void:
	place(AT, 70.0, -6.0)
	var b: Node3D = Catalog.make("beer_bottle")
	b.set_meta("item", "beer")
	player.hold(b)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	look(AT + fwd * 1.4 + side * 0.7 + Vector3(0, 1.55, 0), AT + Vector3(0, 1.3, 0), 42.0)

func act() -> void:
	await wait(0.6)
	player._sip()
	await wait(2.2)
	player._sip()
	await wait(2.4)
