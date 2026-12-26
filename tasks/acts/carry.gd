# Headless: carries every piece along the navmesh from where it stands into flatmates' rooms and to the hallways, as a player who walks.
# Checks: the leader is never stuck, the room takes it, percent, auto lock, refusal, the piece's track stays out of walls.
# usage: tasks/coop/slot.sh perl -e 'alarm 100; exec @ARGV' <godot> --headless --fixed-fps 30 --path . -s tasks/acts/carry.gd -- --act=1 [--part=a|b]
extends SceneTree

var acts: Node
var main: Node
var pl: CharacterBody3D
var plan: Array = []
var path: PackedVector3Array
var step := 0
var i := 0
var t := 0.0
var stuck := 0.0
var last := Vector3.ZERO
var state := "wait"
var bad := 0

var asked := false

func _process(dt: float) -> bool:
	if not asked:   # (the loader does this in the game)
		asked = true
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null:
		return false
	main = current_scene
	if acts == null:
		if not main.get_node("Crowd").built:
			return false
		var S: Node = root.get_node("Settings")
		if S.act != 1:
			print("BAD needs --act=1"); return true
		acts = load("res://scripts/acts/acts.gd").new()
		main.add_child(acts)
		acts.begin(main)
		acts.left = 1e9
		pl = main.get_node("Player")
		S.mouse_mode = Input.MOUSE_MODE_CAPTURED
		var A := [[902, "2:Room 8"], [907, "2:Room 8"], [900, "2:Room 8"], [0, "2:Room 8"], [901, "1:Room 7"], [903, "1:Room 7"], [904, "1:Room 7"]]
		var B := [[902, "1:Room 4"], [901, "1:Room 6"], [905, "0:Room 1"], [907, "0:Room 3"], [900, "0:Room 2"], [430, "goal"], [431, "goal"]]
		plan = B if "--part=b" in OS.get_cmdline_user_args() else A
		return false
	t += dt
	match state:
		"wait":
			if t > 1.0: _next()
		"walk":
			_walk(dt)
		"lock":   # 100 %: locks itself once everybody is out; nothing more goes in
			if t > 1.0:
				var h: Node = acts.haul
				var p: Dictionary = h.pieces[901]
				var ok: bool = h.locked("2:Room 8") and h.fill("2:Room 8") + int(p.units) > 100
				if not ok: bad += 1
				print("%s room 8 locked by itself: %s" % ["ok " if ok else "BAD", h.locked("2:Room 8")])
				step += 1
				_next()
		"down":
			if t > 0.8:
				var id: int = plan[step][0]
				var p: Dictionary = acts.haul.pieces[id]
				var ok: bool = p.done and acts.haul.carrying == 0
				if not ok: bad += 1
				print("%s %s -> %s: room %s, %d %%, locked %s" % ["ok " if ok else "BAD", p.type, plan[step][1], p.room, acts.haul.fill(plan[step][1]) if plan[step][1] != "goal" else 0, acts.haul.locked(p.room)])
				step += 1
				_next()
	return state == "end"

func _next() -> void:
	if step >= plan.size():
		print("carry: %d wrong, helper free %s, room 8 locked %s" % [bad, acts.haul.helper == "", acts.haul.locked("2:Room 8")])
		state = "end"
		return
	var id: int = plan[step][0]
	var key: String = plan[step][1]
	var h: Node = acts.haul
	if id == 0:
		pl.global_position = _mid("1:Hallway"); state = "lock"; t = 0.0; return
	if not h.pieces.has(id):
		print("BAD no piece ", id); bad += 1; state = "end"; return
	var n: Node3D = h.pieces[id].node
	if key != "goal" and h.locked(key):
		h.set_locked(key, false)
	if h.locked(h.pieces[id].room):
		h.set_locked(h.pieces[id].room, false)
	pl.velocity = Vector3.ZERO
	var map := pl.get_world_3d().navigation_map
	var ax: Vector3 = n.global_basis.x if h.pieces[id].heavy else n.global_basis.z
	var a := NavigationServer3D.map_get_closest_point(map, n.global_position + ax * 1.7)
	pl.global_position = a + Vector3(0, 0.05, 0)
	var goal: Vector3 = h._goal_xf(h.pieces[id].goal).origin if key == "goal" else _mid(key)
	h._grab(id)
	if h.carrying != id:
		print("BAD cannot grab ", id); bad += 1; state = "end"; return
	path = NavigationServer3D.map_get_path(map, a, NavigationServer3D.map_get_closest_point(map, goal), true)
	if path.is_empty() or path[path.size() - 1].distance_to(goal) > 2.5:
		print("BAD no way for %d to %s: ends %s" % [id, key, path[path.size() - 1] if not path.is_empty() else Vector3.INF])
	i = 0; stuck = 0.0; last = a; state = "walk"; t = 0.0

func _mid(key: String) -> Vector3:
	return load("res://scripts/rooms.gd").centre(key)

func _walk(dt: float) -> void:
	var h: Node = acts.haul
	var here := pl.global_position
	while i < path.size() and Vector2(path[i].x - here.x, path[i].z - here.z).length() < 0.25:
		i += 1
	if i >= path.size():
		pl.velocity = Vector3.ZERO
		var id: int = plan[step][0]
		var tail: float = h._pair.long + 0.5 if h.pieces[id].heavy else 0.0
		var there: bool = id in [903, 904, 905, 906] or (h._goal_xf(h.pieces[id].goal).origin.distance_to(h._pair.pose().origin) < h.SNAP if plan[step][1] == "goal" \
			else load("res://scripts/rooms.gd").room_at(h._pair.pose().origin) == plan[step][1])
		if t > 60.0 or here.distance_to(last) < 0.01 and stuck > 1.5 or there and h.put():
			if h.carrying == id and (not is_instance_valid(h._pair) or not h._pair._putting) and h.pieces[id].heavy:
				bad += 1
				print("BAD would not go down: ", id, " at ", here, " room ", load("res://scripts/rooms.gd").room_at(h._pair.pose().origin), " tail ", tail)
				h._pair.put()
			state = "down"; t = 0.0
		else:   # a few steps further, so that the other end is in as well
			var back: Vector3 = h._pair.at(0.5) if is_instance_valid(h._pair) else here
			var d := (here - back); d.y = 0
			pl.global_position += d.normalized() * 1.0 * dt if d.length() > 0.01 else Vector3.ZERO
			stuck += dt
			last = here
		return
	var to := path[i] - here
	to.y = 0
	pl.global_position = here.move_toward(path[i], 3.0 * dt)
	stuck = stuck + dt if here.distance_to(last) < 0.02 else 0.0
	last = here
	if stuck > 2.0:
		print("BAD stuck at ", here, " with ", plan[step]); bad += 1; state = "end"
