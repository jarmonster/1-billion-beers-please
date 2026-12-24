extends "res://scripts/tools/clips/base.gd"
# In the 1st floor hallway.

const AT := Vector3(12.0, 3.0, 7.6)

func stage() -> void:
	place(AT, 90.0, -4.0)
	var fwd := -player.global_basis.z
	var side := player.global_basis.x
	look(AT + fwd * 1.3 + side * 0.75 + Vector3(0, 1.55, 0), AT + Vector3(0, 1.35, 0), 42.0)

func act() -> void:
	await wait(0.5)
	player.drink_shot()
	await wait(2.4)
	player.drink_shot()
	await wait(2.3)
