extends "res://scripts/tools/clips/base.gd"
# By the front door, under the porch light.

const AT := Vector3(-1.5, 0.0, 10.6)

func stage() -> void:
	place(AT, 60.0, -8.0)
	var c: Node3D = Character.make_item("cigarette")
	c.set_meta("item", "cig")
	(c.get_node("ember") as Node3D).visible = true
	player.hold(c)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	look(AT + fwd * 1.35 - side * 0.75 + Vector3(0, 1.55, 0), AT + Vector3(0, 1.35, 0), 42.0)

func act() -> void:
	await wait(0.6)
	player._puff()
	await wait(2.6)
	player._puff()
	await wait(2.8)
