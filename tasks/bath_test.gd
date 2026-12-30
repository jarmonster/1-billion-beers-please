# Headless test: nobody gets locked into a bathroom with a guest (crowd.gd bathroom_locked, door.gd), every bathroom.
# usage: tasks/coop/slot.sh perl -e 'alarm 90; exec @ARGV' <godot> --headless --fixed-fps 60 --path . -s tasks/bath_test.gd -- --no-events
extends SceneTree

var crowd: Node
var pl: Node3D
var guest: CharacterBody3D
var keys: Array = []
var i := -1
var step := 0
var f := 0
var bad := 0
var door: Node3D
var out := Vector3.ZERO   # from the door to the hallway
var at := Vector3.ZERO    # the player is held here
var away := Vector3.ZERO

func check(ok: bool, what: String) -> void:
	if not ok: bad += 1
	print("%s %s: %s" % ["ok " if ok else "BAD", keys[i], what])

func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")

func _next() -> bool:
	i += 1
	step = 0
	f = 0
	if i >= keys.size():
		print("bath: %d wrong" % bad)
		quit(mini(bad, 1))
		return true
	crowd._baths[keys[i]].who = guest   # reserved, on the way
	var d: Dictionary = crowd._door_of(keys[i])
	out = -(d.n as Vector3)
	for n: Node in current_scene.find_children("*", "", true, false):
		if n.get("bath_key") == keys[i]:
			door = n
	at = (d.c as Vector3) - out * 1.0
	return false

func _process(_dt: float) -> bool:
	if current_scene == null:
		return false
	if crowd == null:
		var c := current_scene.get_node_or_null("Crowd")
		if c == null or not c.built or c.guests.is_empty():
			return false
		crowd = c
		pl = root.get_node("Net").who()
		pl.set_physics_process(false)
		guest = c.guests[0]
		for g: Node in c.guests:   # nobody else opens a door or takes a bathroom
			g.process_mode = Node.PROCESS_MODE_DISABLED
			(g as Node3D).global_position = Vector3(0, -40, 0)
		c.set_physics_process(false)
		c.field.pos.fill(Vector3(0, -40, 0))
		keys = c._baths.keys()
		away = Vector3(9.0, 0.1, -12.0)
		return _next()
	f += 1
	pl.global_position = at
	var c: Vector3 = door.centre
	if step == 0 and f == 40:   # inside, the guest is still outside: now they reach the toilet
		check(crowd._player_in(keys[i]), "player is inside")
		guest.global_position = crowd._baths[keys[i]].pos
	elif step == 0 and f == 100:
		check(not crowd.bathroom_locked(keys[i]) and door.t > 0.9, "not locked in: the door is open (%.2f)" % door.t)
		at = Vector3(c.x, at.y, c.z) + out * 0.7
		step = 1
		f = 0
	elif step == 1 and f == 60:
		check(door.t > 0.9, "stays open while the player steps out (%.2f)" % door.t)
		at = away
		step = 2
		f = 0
	elif step == 2 and f == 60:
		check(crowd.bathroom_locked(keys[i]) and door.t == 0.0, "locked once the player is gone (%.2f)" % door.t)
		at = Vector3(c.x, c.y, c.z) + out * 0.9
		step = 3
		f = 0
	elif step == 3 and f == 60:
		check(door.t == 0.0 and door.leaf.collision_layer == 1, "stays shut for a player outside (%.2f)" % door.t)
		crowd._baths[keys[i]].who = null
		guest.global_position = Vector3(0, -40, 0)
		return _next()
	return false
