# Pictures of the attic living room before the party (designs data/living_<v>.json), 640x480, no people, dusk.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 55 --path . --fixed-fps 30 -s res://scripts/tools/living_shot.gd -- --v=1
# Writes previews/acts/living_<v>_a.png (stair door -> sofa corner), _b.png (sofa corner -> TV, table), _c.png (corner).
# --headless works too: loads everything and checks the data, writes nothing.
extends SceneTree

const CAMS := {
	"a": [Vector3(6.05, 2.15, 6.25), Vector3(11.6, 0.25, 11.4), 76.0],
	"b": [Vector3(13.25, 2.25, 12.55), Vector3(8.2, 0.35, 9.3), 80.0],
	"c": [Vector3(11.9, 1.7, 9.5), Vector3(14.9, 0.8, 12.4), 68.0],
}

var v := 1
var main: Node
var cam: Camera3D
var frame := 0
var keys := CAMS.keys()

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--v="):
			v = int(a.trim_prefix("--v="))

func _list(path: String) -> Array:
	var d: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
	for e: Dictionary in d:
		e["id"] = int(e.id)
		e["level"] = int(e.level)
	return d

func _start() -> void:   # first frame: the autoloads exist by now
	var furniture: GDScript = load("res://scripts/furniture.gd")
	furniture.extra = _list("res://data/furniture_acts.json") + _list("res://data/living_%d.json" % v)
	furniture.patch = {430: {"pos": [0.0, 0.0, -40.0], "level": 0}}
	root.size = Vector2i(640, 480)
	root.content_scale_size = Vector2i(640, 480)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	cam = Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)

# The room as it is before the party: nobody, no DJ gear, no dance floor, no light show, no cups.
func _clear() -> void:
	load("res://scripts/acts/daylight.gd").apply(main, "dusk")
	for name: String in ["Player", "Crowd"]:
		var n := main.get_node_or_null(name)
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in get_nodes_in_group("characters"):
		n.visible = false
	var catalog: GDScript = load("res://scripts/props/catalog.gd")
	for n: Node3D in get_nodes_in_group("catalog"):
		if catalog.items().get(str(n.get_meta("type", "")), {}).get("category", "") == "dj":
			n.visible = false
		if str(n.get_meta("type", "")).begins_with("pong_living"):
			for c: Node in n.find_children("Cup*", "", true, false):
				c.visible = false
	for n: Node in main.get_node("House").get_children():
		if n.get("leaf") != null and n.get("centre") != null:   # doors (class Door names autoloads: not usable here)
			n.set_physics_process(false)
			n.leaf.rotation.y = 0.0
		if n.get("_spots") is Array and n.get("_party") != null:   # interior/party_room.gd, as in films/film.gd
			var crowd := get_first_node_in_group("crowd")
			n._party = 0.0
			if crowd != null:
				crowd._party[n.ROOM_KEY] = false
			for s: Dictionary in n._spots:
				s.pivot.visible = false
			if n._key != null:
				n._key.queue_free()
				n._key = null
			for m: Node in n.get_children():   # the yokes of the moving heads
				if m is MeshInstance3D and m.mesh is BoxMesh and (m.mesh as BoxMesh).size.is_equal_approx(Vector3(0.24, 0.12, 0.1)):
					m.visible = false

func _process(_dt: float) -> bool:
	if main == null:
		_start()
	frame += 1
	if frame < 30:
		var people := main.get_node_or_null("Crowd")
		if people != null:
			people.process_mode = Node.PROCESS_MODE_DISABLED
	var i := (frame - 40) / 15
	if frame == 30:
		_clear()
	if DisplayServer.get_name() == "headless":
		if frame < 35:
			return false
		var placed := 0
		for e: Dictionary in _list("res://data/living_%d.json" % v):
			placed += int(main.get_node("House").furniture.has(e.id))
		print("living %d: %d placed" % [v, placed])
		_clips()
		return true
	if frame < 30:
		return false
	if i >= keys.size():
		return true
	for n: Node in root.find_children("*", "CanvasLayer", true, false):   # HUD, pockets, clocks
		n.visible = false
	for n: Node in root.find_children("*", "Control", true, false):
		n.visible = false
	var c: Array = CAMS[keys[maxi(i, 0)]]
	cam.fov = c[2]
	cam.look_at_from_position(c[0] + Vector3(0, 6.0, 0), c[1] + Vector3(0, 6.0, 0))
	cam.current = true
	if frame >= 40 and (frame - 40) % 15 == 14:
		root.get_texture().get_image().save_png("res://previews/acts/living_%d_%s.png" % [v, keys[i]])
	return false

# Headless check: anything of the design that sticks into a wall, the floor or the slope above the rail.
func _clips() -> void:
	for e: Dictionary in _list("res://data/living_%d.json" % v):
		if e.type in ["lr_lantern", "lr_hanging"] or e.type.begins_with("pong"):
			continue
		var node: Node3D = main.get_node("House").furniture[e.id]
		var box := AABB()
		var first := true
		for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var lo := box.position
		var hi := box.end
		var roof := 6.0 + 1.07 + 1.253 * (16.145 - hi.x)
		if lo.x < 5.84 or lo.z < 5.74 or hi.x > 15.99 or hi.z > 14.71 or lo.y < 5.99 or hi.y > roof or (hi.z > 13.36 and hi.x > 13.22):
			print("  clips? %d %s x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f (roof %.2f)" % [e.id, e.type, lo.x, hi.x, lo.y - 6.0, hi.y - 6.0, lo.z, hi.z, roof - 6.0])
