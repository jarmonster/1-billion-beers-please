# The two DJs behind every placed dj_table (props/dj.gd): Characters that never walk, jamming in place
# while the party in their room is on, idle otherwise. Added by crowd.gd after the bake.
extends Node

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Rooms = preload("res://scripts/rooms.gd")

var _djs: Array = []   # [{c: Character, room: String}]

func _ready() -> void:
	var house := get_parent().get_parent().get_node_or_null("House")
	if house == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for id: int in house.furniture:
		var t: Node3D = house.furniture[id]
		if not is_instance_valid(t) or t.get_meta("type", "") != "dj_table":
			continue
		var room := Rooms.room_at(t.global_position)
		for k in 2:
			var c: CharacterBody3D = Character.new()
			c.setup(Templates.random_guest(rng))
			c.name = "DJ%d_%d" % [id, k]
			add_child(c)
			# behind the table (local -z side), spread along it; face the room (table front = local +z)
			c.global_position = t.global_transform * Vector3(-0.5 + k * 1.0, 0.05, -0.75)
			c.rotation.y = t.global_rotation.y
			c.set_dance(4)
			_djs.append({"c": c, "room": room})

func _process(_dt: float) -> void:
	var crowd := get_parent()
	for e: Dictionary in _djs:
		var c: Character = e.c
		c.set_dance(4 if crowd.party_on(e.room) else 0)
