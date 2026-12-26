extends "res://scripts/tools/clips/base.gd"
# A whole cigarette in one go, V held from a new one to the stub, in the 1st floor hallway (indoors the aura shows).

const AT := Vector3(12.0, 3.0, 7.6)

func stage() -> void:
	place(AT, 90.0, -8.0)
	show_meters()
	var c: Node3D = Character.make_item("cigarette")
	c.set_meta("item", "cig")
	(c.get_node("ember") as Node3D).visible = true
	player.hold(c)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	look(AT + fwd * 1.3 - side * 0.75 + Vector3(0, 1.55, 0), AT + Vector3(0, 1.35, 0), 42.0)

func act() -> void:
	await wait(0.6)
	key(KEY_V, true)
	await wait(10.6)
	key(KEY_V, false)
