# Pictures of the three trophy shelves (scripts/props/trophy_shelf.gd) on their wall in Nico's room, 640x480, no people.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 55 --path . --fixed-fps 30 -s res://scripts/tools/shelf_shot.gd -- --v=1
# Writes previews/acts/shelf_<v>_a.png (all won, 2 m), _b.png (three won), _c.png (from the room door, all won).
# --headless works too: builds and fills the shelf, prints its box and what sticks out, writes nothing.
extends SceneTree

const AT := Vector3(14.0, 0.0, 4.4)   # east wall of Room 5, between the balcony door and the corner; yaw -90
const YAW := -90.0
const THREE := ["guanyin", "blacklung", "diplomat"]
const SHOTS := [   # picture, won all?, camera, looks at (heights above the 1st floor), fov
	["a", true, Vector3(12.0, 1.55, 4.4), Vector3(14.0, 1.32, 4.4), 52.0],
	["b", false, Vector3(12.0, 1.55, 4.4), Vector3(14.0, 1.32, 4.4), 52.0],
	["c", true, Vector3(10.5, 1.65, 5.35), Vector3(14.0, 1.05, 3.8), 68.0],
]

var v := 1
var main: Node
var cam: Camera3D
var shelf: Node3D
var frame := 0

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--v="):
			v = int(a.trim_prefix("--v="))

func _start() -> void:
	var furniture: GDScript = load("res://scripts/furniture.gd")
	var type := "trophy_shelf%d" % v
	var catalog: GDScript = load("res://scripts/props/catalog.gd")
	furniture.extra = [{"id": 9500, "level": 1, "type": type, "pos": [AT.x, catalog.wall_y(type), AT.z], "rot_y": YAW}]
	root.size = Vector2i(640, 480)
	root.content_scale_size = Vector2i(640, 480)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	cam = Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)

func _fill(all: bool) -> void:
	var ids := []
	for e: Dictionary in load("res://scripts/acts/statues.gd").LIST:
		ids.append(e.id)
	load("res://scripts/props/trophy_shelf.gd").fill(shelf, ids if all else THREE)

func _process(_dt: float) -> bool:
	if main == null:
		_start()
	frame += 1
	for name: String in ["Player", "Crowd"]:
		var n := main.get_node_or_null(name)
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	if frame < 30:
		return false
	var placed: Dictionary = main.get_node("House").furniture
	shelf = placed[9500]
	for id: int in placed:   # the one the game hangs there itself (acts/trophies.gd) is not in the picture
		if id != 9500 and str(placed[id].get_meta("type", "")).begins_with("trophy_shelf"):
			placed[id].visible = false
	for n: Node in get_nodes_in_group("catalog"):
		if n != shelf and str(n.get_meta("type", "")).begins_with("trophy_shelf"):
			(n as Node3D).visible = false
	for n: Node in get_nodes_in_group("characters"):
		n.visible = false
	for n: Node in root.find_children("*", "CanvasLayer", true, false) + root.find_children("*", "Control", true, false):
		n.visible = false
	if DisplayServer.get_name() == "headless":
		_fill(true)
		_check()
		return true
	var i := (frame - 30) / 20
	if i >= SHOTS.size():
		return true
	var s: Array = SHOTS[i]
	if (frame - 30) % 20 == 0:
		_fill(s[1])
	cam.fov = s[4]
	cam.look_at_from_position(s[2] + Vector3(0, 3.0, 0), s[3] + Vector3(0, 3.0, 0))
	cam.current = true
	if (frame - 30) % 20 == 19:
		root.get_texture().get_image().save_png("res://previews/acts/shelf_%d_%s.png" % [v, s[0]])
	return false

# Box of the whole shelf, and every statue that does not stand on its place or leaves 0.24 x 0.4 x 0.2.
func _check() -> void:
	var box := _box(shelf, shelf)
	print("shelf %d box %s .. %s" % [v, box.position, box.end])
	for n: Node3D in shelf.get_node("Places").get_children():
		var b := _box(n, shelf)
		print("  %s foot %.3f (place %.3f) size %s z %.3f..%.3f" % [n.name, b.position.y, n.position.y, b.size, b.position.z, b.end.z])

func _box(node: Node3D, rel: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var b := rel.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
