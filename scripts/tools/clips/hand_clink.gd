extends "res://scripts/tools/clips/base.gd"
# Two of them: one hands a beer over (give_to, signal gave), gets another, they clink (cheers).

const AT := Vector3(11.85, 3.0, 7.7)   # the glasses in front of the pale wall
var a: CharacterBody3D
var b: CharacterBody3D

func _init() -> void:
	first_person = false

func stage() -> void:
	a = guest(AT + Vector3(-0.49, 0, 0), 90.0, 12)
	b = guest(AT + Vector3(0.49, 0, 0), -90.0, 25)
	await wait(0.3)
	a.grab("beer")
	look(AT + Vector3(0.25, 1.55, 1.75), AT + Vector3(0, 1.15, 0), 46.0)

func act() -> void:
	await wait(0.4)
	a.gave.connect(func() -> void:
		var item: Node3D = a.held
		a.held = null
		item.reparent(b)
		item.top_level = true
		b.held = item, CONNECT_ONE_SHOT)
	a.give_to(b)
	await wait(1.7)
	a.grab("beer")
	await wait(1.4)
	a.cheers()
	b.cheers()
	await wait(1.9)
	b.drink()
	a.drink()
	await wait(1.6)
