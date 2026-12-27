# Pictures of a flatmate's room with one design (data/rooms/<room>_<v>.json), 640x480, no people, dusk.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 55 --path . --fixed-fps 30 -s res://scripts/tools/room_shot.gd -- --room=6 --v=1
#   [--a=x,y,z,x,y,z --b=...]   own cameras: from, at (x and z as in the plan, y above the room's floor)
# Writes previews/acts/rooms/<room>_<v>_a.png (from the door) and _b.png (from the far corner back).
# An entry whose id is already in data/furniture.json moves that piece, every other id is a new one.
extends SceneTree

const Rooms = preload("res://scripts/rooms.gd")
const L = preload("res://scripts/house_layout.gd")
var room := 6
var v := 1
var cams := {}
var main: Node
var cam: Camera3D
var frame := 0

static func key_of(n: int) -> String:
	return "%d:Room %d" % [0 if n < 4 else (2 if n == 8 else 1), n]

static func design(n: int, ver: int) -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/rooms/%d_%d.json" % [n, ver]))
	var out: Array = d if d is Array else []
	for e: Dictionary in out:
		e["id"] = int(e.id)
		e["level"] = int(e.level)
	return out

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--v="):
			v = int(a.get_slice("=", 1))
		elif a.begins_with("--room="):
			room = int(a.get_slice("=", 1))
		elif a.begins_with("--a=") or a.begins_with("--b="):
			var f := a.get_slice("=", 1).split_floats(",")
			cams[a[2]] = [Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5])]

func _start() -> void:
	var furniture: GDScript = load("res://scripts/furniture.gd")
	furniture.load_data()
	var there: Array = furniture.items.map(func(e: Dictionary) -> int: return e.id)
	furniture.extra = []
	furniture.patch = {}
	for e: Dictionary in design(room, v):
		if e.id in there:
			furniture.patch[e.id] = e
		else:
			furniture.extra.append(e)
	root.size = Vector2i(640, 480)
	root.content_scale_size = Vector2i(640, 480)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.fov = 78.0
	root.add_child(cam)

func _clear() -> void:
	load("res://scripts/acts/daylight.gd").apply(main, "dusk")
	for name: String in ["Player", "Crowd"]:
		var n := main.get_node_or_null(name)
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in get_nodes_in_group("characters"):
		n.visible = false
	# from just inside the door to the far corner, and back
	var key := key_of(room)
	var r: Array = Rooms.rect(key)
	var mid := Vector3((r[0] + r[2]) * 0.5, 0, (r[1] + r[3]) * 0.5)
	var door := Vector3(mid.x, 0, r[1])
	for d: Node in get_nodes_in_group("house_doors"):
		if key in d.rooms:
			door = d.centre
			d.set_physics_process(false)
			d.leaf.rotation.y = 0.0
	var far := Vector3(r[0] + 0.3 if door.x > mid.x else r[2] - 0.3, 0, r[1] + 0.3 if door.z > mid.z else r[3] - 0.3)
	var into := (Vector3(clampf(door.x, r[0] + 0.35, r[2] - 0.35), 0, clampf(door.z, r[1] + 0.35, r[3] - 0.35)))
	if not cams.has("a"):
		cams["a"] = [into + Vector3(0, 1.75, 0), far + Vector3(0, 0.5, 0)]
	if not cams.has("b"):
		cams["b"] = [far + Vector3(0, 2.1, 0), into + Vector3(0, 0.4, 0)]

func _process(_dt: float) -> bool:
	if main == null:
		_start()
	frame += 1
	if frame < 30:
		var people := main.get_node_or_null("Crowd")
		if people != null:
			people.process_mode = Node.PROCESS_MODE_DISABLED
		return false
	if frame == 30:
		_clear()
	if DisplayServer.get_name() == "headless":
		print("room %d version %d: %d pieces" % [room, v, design(room, v).size()])
		return true
	var i := maxi((frame - 40) / 15, 0)
	if i >= 2:
		return true
	for n: Node in root.find_children("*", "CanvasLayer", true, false) + root.find_children("*", "Control", true, false):
		n.visible = false
	var c: Array = cams[["a", "b"][i]]
	var up := Vector3(0, L.base(Rooms.level_of(key_of(room))), 0)
	cam.look_at_from_position(c[0] + up, c[1] + up)
	cam.current = true
	if frame >= 40 and (frame - 40) % 15 == 14:
		root.get_texture().get_image().save_png("res://previews/acts/rooms/%d_%d_%s.png" % [room, v, ["a", "b"][i]])
	return false
