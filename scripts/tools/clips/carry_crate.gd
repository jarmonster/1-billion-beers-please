extends "res://scripts/tools/clips/base.gd"
# A beer crate off the floor with both hands and away with it.

const AT := Vector3(12.9, 3.0, 7.6)
var crate: Node3D
var walk := false

func stage() -> void:
	place(AT, 90.0, -38.0)
	crate = Catalog.make("beer_crate")
	crate.set_meta("item", "crate_beer")
	scene.add_child(crate)
	crate.global_position = AT - player.global_basis.z * 0.7
	look(Vector3(10.6, 4.7, 9.35), Vector3(12.5, 3.75, 7.6), 50.0)

func tick(dt: float) -> void:
	if walk:
		player.global_position += -player.global_basis.z * 0.7 * dt
		player.cam.rotation.x = lerpf(player.cam.rotation.x, deg_to_rad(-18.0), 0.06)
		player._calm_view()
		look(out_cam.global_position, player.global_position + Vector3(0, 0.95, 0), 50.0)

func act() -> void:
	await wait(0.7)
	player.hold_two_handed(crate)
	await wait(1.8)
	walk = true
	await wait(3.2)
	walk = false
	await wait(0.5)
