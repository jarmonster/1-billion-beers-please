extends "res://scripts/tools/clips/base.gd"
# Two guests scuffle in the 1st floor hallway; two more come up behind, hold them, they give up.

const Duo = preload("res://scripts/character/duo.gd")
const AT := Vector3(11.0, 3.0, 7.7)
var a: CharacterBody3D
var b: CharacterBody3D
var c: CharacterBody3D
var d: CharacterBody3D

func _init() -> void:
	first_person = false

func stage() -> void:
	a = guest(AT + Vector3(-0.55, 0, 0), 90.0, 71)
	b = guest(AT + Vector3(0.55, 0, 0), -90.0, 83)
	c = guest(AT + Vector3(-1.9, 0, -0.9), 90.0, 5)
	d = guest(AT + Vector3(1.9, 0, -0.9), -90.0, 17)
	look(AT + Vector3(0.0, 1.85, 2.0), AT + Vector3(0, 1.0, 0), 66.0)

func act() -> void:
	var s: Node = Duo.brawl(scene, a, b, AT)
	await wait(3.4)
	s.hold(0, c)
	await wait(0.5)
	s.hold(1, d)
	await wait(4.1)

# From the side of the two (the scuffle turns round), inside the hallway.
func tick(_dt: float) -> void:
	if a == null:
		return
	var side := (b.global_position - a.global_position).cross(Vector3.UP).normalized()
	if side.z < 0.0:
		side = -side
	var mid := (a.global_position + b.global_position) * 0.5
	var from := mid + side * 2.4
	from.z = minf(from.z, 9.5)
	from.y = AT.y + 1.85
	look(out_cam.global_position.lerp(from, 0.08) if rec else from, mid + Vector3(0, 0.95, 0), 62.0)
