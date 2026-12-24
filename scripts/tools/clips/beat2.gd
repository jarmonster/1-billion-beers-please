extends "res://scripts/tools/clips/base.gd"
# duo.gd beat_up on the fight's lawn (punchout.gd RING), seen through its own `cam`. A lamp as punchout.gd hangs one.

const Duo = preload("res://scripts/character/duo.gd")
const Punchout = preload("res://scripts/minigames/punchout.gd")

var mates_n := 2
var foe: CharacterBody3D
var mates: Array = []
var scene_node: Node

func _init() -> void:
	first_person = false

func stage() -> void:
	var at: Vector3 = Punchout.RING + Vector3(0, 0, 1.0)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.88, 0.66)
	lamp.light_energy = 1.6
	lamp.omni_range = 7.0
	add_child(lamp)
	lamp.global_position = at + Vector3(0.8, 2.8, 0)
	foe = guest(at, 180.0, 61)
	var starts := [Vector3(0, 0, -1.05), Vector3(1.8, 0, 1.4), Vector3(2.2, 0, -1.2), Vector3(-1.9, 0, 0.9)]
	for i in mates_n:
		var p: Vector3 = at + starts[i]
		mates.append(guest(p, face_yaw(p, at), [5, 17, 29, 33][i]))
	look(at + Vector3(3.0, 1.6, 0), at + Vector3(0, 1.0, 0), 55.0)

func act() -> void:
	var at: Vector3 = Punchout.RING + Vector3(0, 0, 1.0)
	await wait(0.3)
	scene_node = Duo.beat_up(scene, foe, mates, at, Vector3(0, 0, 1))
	await wait(6.6)

func tick(_dt: float) -> void:
	if scene_node != null and is_instance_valid(scene_node):
		out_cam.global_transform = scene_node.cam
