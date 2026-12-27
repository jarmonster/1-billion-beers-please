# Headless: do the designs of the flatmates' rooms (data/rooms/<room>_<v>.json) leave space for what act 1 stores there?
# Per design: long sofa + short sofa + TV (100 %) find a place, the door stays free, nothing sticks out of the room.
# usage: tasks/acts/room_fit.sh [rooms, e.g. 6,7,8]
extends SceneTree

const Shot = preload("res://scripts/tools/room_shot.gd")
const FULL := ["sofa_a", "sofa_b", "tv_board"]
const DOOR := 1.25   # m from the middle of the door to the nearest solid piece
var asked := false
var acts: Node
var going := false
var bad := 0

func _process(_dt: float) -> bool:
	if not asked:
		asked = true
		load("res://scripts/acts/acts.gd").prepare()
		var Fu: GDScript = load("res://scripts/furniture.gd")   # without the picked designs: every design is tried here
		Fu.extra = Fu.extra.filter(func(e: Dictionary) -> bool: return int(e.id) < 2100)
		Fu.patch = load("res://scripts/acts/acts.gd").HOMES.duplicate(true)
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null or not current_scene.get_node("Crowd").built:
		return false
	if not going:
		going = true
		_run()
	return false

func _box(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b := m.global_transform * m.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out

func _wait() -> void:
	for i in 3:
		await physics_frame

func _run() -> void:
	acts = load("res://scripts/acts/acts.gd").new()
	current_scene.add_child(acts)
	acts.begin(current_scene)
	acts.running = false
	var F: GDScript = load("res://scripts/furniture.gd")
	var R: GDScript = load("res://scripts/rooms.gd")
	var Cat: GDScript = load("res://scripts/props/catalog.gd")
	var L: GDScript = load("res://scripts/house_layout.gd")
	var house: Node = current_scene.get_node("House")
	var old := {}
	for e: Dictionary in F.items:
		old[int(e.id)] = e
	var want := [1, 2, 3, 4, 6, 7, 8]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--rooms="):
			want = Array(a.get_slice("=", 1).split(",")).map(func(s: String) -> int: return int(s))
	for room: int in want:
		var key: String = Shot.key_of(room)
		var r: Array = R.rect(key)
		var door: Vector3 = acts.haul._doors[key][0].centre
		for v in [1, 2, 3]:
			var list: Array = Shot.design(room, v)
			var wrong := []
			if list.is_empty():
				print("--  room %d version %d: no design" % [room, v])
				continue
			for e: Dictionary in list:
				if house.furniture.has(e.id) and not old.has(e.id):
					wrong.append("id %d taken" % e.id)
				if not Cat.items().has(e.type):
					wrong.append("unknown type " + str(e.type))
				F.place(house, e)
			await _wait()
			for e: Dictionary in list:
				var n: Node3D = house.furniture[e.id]
				var b := _box(n)
				if b.position.x < r[0] or b.position.z < r[1] or b.end.x > r[2] or b.end.z > r[3] or b.position.y < L.base(e.level) - 0.02:
					wrong.append("%d %s sticks out: x %.2f..%.2f z %.2f..%.2f" % [e.id, e.type, b.position.x, b.end.x, b.position.z, b.end.z])
				if bool(Cat.items()[e.type].get("solid", true)):
					var gap := Vector2(maxf(maxf(b.position.x - door.x, door.x - b.end.x), 0.0), maxf(maxf(b.position.z - door.z, door.z - b.end.z), 0.0)).length()
					if gap < DOOR:
						wrong.append("%d %s is %.2f m from the door" % [e.id, e.type, gap])
			var was := {}
			for kind: String in FULL:
				for id: int in acts.haul.pieces:
					var p: Dictionary = acts.haul.pieces[id]
					if str(p.type).begins_with(kind):
						was[id] = p.node.global_transform
						var x: Transform3D = acts.haul._free_place(p, key, Transform3D(Basis.IDENTITY, R.centre(key)))
						if x.origin == Vector3.INF:
							wrong.append("no place for " + str(p.type))
						else:
							p.node.global_transform = x
							await _wait()
			for id: int in was:
				acts.haul.pieces[id].node.global_transform = was[id]
			for e: Dictionary in list:
				house.furniture[e.id].free()
				house.furniture.erase(e.id)
				if old.has(e.id):
					F.place(house, old[e.id])
			await _wait()
			bad += int(not wrong.is_empty())
			print("%s room %d version %d: %d pieces %s" % ["ok " if wrong.is_empty() else "BAD", room, v, list.size(), "; ".join(wrong)])
	print("room_fit: %d wrong" % bad)
	quit()
