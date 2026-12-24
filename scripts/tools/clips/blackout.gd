extends "res://scripts/tools/clips/drag.gd"
# black_out(), lies there, a friend drags them off by the wrists, lets go, wake_up().

func stage() -> void:
	add_child(job)
	clear_hall()
	place(LIES + Vector3(-2.3, 0, -0.9), yaw_to(LIES + Vector3(-2.3, 0, -0.9), LIES), -12.0)
	victim = guest(LIES, -90.0, 41)
	await wait(0.2)
	_at_mid(LIES + Vector3(0, 0.2, 0))

func act() -> void:
	await wait(0.5)
	victim.black_out()
	await wait(2.4)
	start_drag()
	await wait(3.6)
	drag.end(false)
	drag = null
	body.drag_pose(false)
	await wait(1.3)
	victim.wake_up()
	await wait(2.6)
