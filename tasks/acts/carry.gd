# Headless: carries every piece along the navmesh from where it stands into flatmates' rooms and to the hallways, as a player who walks.
# Checks: the leader is never stuck, the room takes it, percent, auto lock, refusal, the piece's track stays out of walls.
# usage: tasks/coop/slot.sh perl -e 'alarm 100; exec @ARGV' <godot> --headless --fixed-fps 30 --path . -s tasks/acts/carry.gd -- --act=1 [--part=a|b|c]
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
		var A := [[904, "2:Room 8"], [905, "2:Room 8"], [906, "2:Room 8"], [907, "2:Room 8"], [900, "2:Room 8"], [0, "2:Room 8"]]
		var B := [[901, "1:Room 6"], [905, "0:Room 1"], [907, "0:Room 3"], [903, "1:Room 7"]]
		var C := [[900, "0:Room 2"], [431, "goal"], [430, "goal"]]   # tables last: the walking map does not know their new places
		plan = B if "--part=b" in OS.get_cmdline_user_args() else C if "--part=c" in OS.get_cmdline_user_args() else A
		return false
	t += dt
	match state:
		"wait":
			if t > 1.0: _next()
		"walk":
			_walk(dt)
		"lock":   # 100 %: locks itself once everybody is out; nothing more goes in
			if t > 1.0 and (acts.haul.locked("2:Room 8") or t > 10.0):   # (a flatmate may still be on the way out)
				var h: Node = acts.haul
				var p: Dictionary = h.pieces[901]
				var ok: bool = h.locked("2:Room 8") and h.fill("2:Room 8") + int(p.units) > 100
				if not ok: bad += 1
				print("%s room 8 locked by itself: %s" % ["ok " if ok else "BAD", h.locked("2:Room 8")])
				if not ok:   # who is in the way
					for c: Node3D in get_nodes_in_group("player") + get_nodes_in_group("guests"):
						if load("res://scripts/rooms.gd").room_at(c.global_position) == "2:Room 8" or c.global_position.distance_to(h._doors["2:Room 8"][0].centre) < 1.15:
							print("    ", c.name, " ", c.get("display_name"), " at ", c.global_position, " mode ", c.process_mode, " walks to ", c.get("target"), " helper ", h.helper, " fill ", h.fill("2:Room 8"))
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
		if deep.rail > 0.03:
			bad += 1
			print("BAD through the railing: %.2f m, %s" % [deep.rail, deep.at])
		print("ok  stairs: railing %.2f, walls %.2f m (%s), biggest step in one frame %.2f" % [deep.rail, deep.wall, deep.get("wat", ""), jump])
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
	var size: Vector3 = h.Catalog.items()[h.pieces[id].type].size
	var ax: Vector3 = n.global_basis.x if size.x > size.z else n.global_basis.z
	if id == 901:   # (its long side whatever the model's size says right now)
		ax = n.global_basis.z
	var best := INF
	var a := Vector3.INF   # the end one can stand at (the sofa sits in a corner)
	for side: float in [1.7, -1.7]:
		var want := n.global_position + ax * side
		var q := NavigationServer3D.map_get_closest_point(map, want)
		var out := NavigationServer3D.map_get_path(map, q, NavigationServer3D.map_get_closest_point(map, _mid("1:Hallway")), true)
		if out.is_empty() or out[out.size() - 1].distance_to(_mid("1:Hallway")) > 2.5:
			continue   # sealed space under the roof, inside the chimney
		if a == Vector3.INF or q.distance_to(want) < best - 0.3:
			a = q
			best = q.distance_to(want)
	pl.global_position = a + Vector3(0, 0.05, 0)
	var goal: Vector3 = h._goal_xf(h.pieces[id].goal).origin if key == "goal" else _mid(key)
	h._grab(id)
	if h.carrying != id:
		print("BAD cannot grab ", id); bad += 1; state = "end"; return
	path = NavigationServer3D.map_get_path(map, a, NavigationServer3D.map_get_closest_point(map, goal), true)
	if path.is_empty() or path[path.size() - 1].distance_to(goal) > 2.5:
		print("BAD no way for %d to %s: ends %s" % [id, key, path[path.size() - 1] if not path.is_empty() else Vector3.INF])
	i = 0; stuck = 0.0; last = a; state = "walk"; t = 0.0

# The carried piece, as it is seen, against the railing between the flights (house_builder.gd _build_stairs) and the stairwell's walls.
var deep := {"rail": 0.0, "wall": 0.0}
var jump := 0.0
var seen := Transform3D.IDENTITY
func _rail(h: Node) -> void:
	if not is_instance_valid(_pair()) or _pair()._putting or _pair()._t < 1.0:
		seen = Transform3D.IDENTITY
		return
	var n: Node3D = _pair().piece
	if seen != Transform3D.IDENTITY:
		jump = maxf(jump, maxf((n.global_position - seen.origin).length(), (n.global_basis.y - seen.basis.y).length()))
	seen = n.global_transform
	if "--shots" in OS.get_cmdline_user_args():
		acts.left = 143.0
		_shot(h, n)
	var L: GDScript = load("res://scripts/house_layout.gd")
	var sw: Array = L.STAIRWELL
	var mid: float = (sw[1] + sw[3]) * 0.5
	var s: Vector3 = h.Catalog.items()[n.get_meta("type")].size
	var pts := PackedVector2Array()
	for k in 8:
		var q := n.global_transform * Vector3(s.x * (0.5 if k & 1 else -0.5), s.y * (1.0 if k & 2 else 0.0), s.z * (0.5 if k & 4 else -0.5))
		pts.append(Vector2(q.x, q.z))
	var hull := Geometry2D.convex_hull(pts)
	var x0: float = sw[0] + (sw[2] - sw[0]) * 0.27
	var rail := PackedVector2Array([Vector2(x0 - 0.04, mid - 0.08), Vector2(sw[2] + 0.04, mid - 0.08), Vector2(sw[2] + 0.04, mid + 0.08), Vector2(x0 - 0.04, mid + 0.08)])
	for cut: PackedVector2Array in Geometry2D.intersect_polygons(hull, rail):
		var lo := cut[0]
		var hi := cut[0]
		for q: Vector2 in cut:
			lo = lo.min(q)
			hi = hi.max(q)
		var d: float = minf(hi.x - lo.x, hi.y - lo.y)
		if d > deep.rail:
			deep.rail = d
			deep.at = "%s piece %s yaw %d, leader %s" % [n.get_meta("type"), n.global_position, roundi(rad_to_deg(n.global_rotation.y)), pl.global_position]
	for q: Vector2 in hull:
		if q.x < sw[2] and n.global_position.x > sw[0] and n.global_position.z < sw[3]:
			var w := maxf(maxf(sw[0] - q.x, sw[1] - q.y), q.y - sw[3])
			if w > deep.wall:
				deep.wall = w
				deep.wat = "%s piece %s yaw %d, leader %s" % [n.get_meta("type"), n.global_position, roundi(rad_to_deg(n.global_rotation.y)), pl.global_position]

# --shots (tasks/quiet/godot.sh, not headless): the piece at the landing, from the flight above -> $TMPDIR/acts/stairs_<n>.png
var cam: Camera3D
var shots := 0
var gap := 0.0

func _shot(h: Node, n: Node3D) -> void:
	var c: Vector3 = n.global_transform * Vector3(0, 0.4, 0)
	if c.x > 3.6 or c.z < 5.7 or c.z > 9.75 or shots >= 8:
		return
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 80
		root.add_child(cam)
	var y: float = floorf(c.y / 3.0) * 3.0 + 1.5
	cam.global_position = Vector3(3.5, y + 2.2, 7.0)
	cam.look_at(Vector3(0.9, y + 0.3, 7.9))
	cam.current = true
	gap += 1.0
	if int(gap) % 15 == 14:
		root.get_texture().get_image().save_png("%s/acts/stairs_%d.png" % [OS.get_environment("TMPDIR"), shots])
		shots += 1

func _mid(key: String) -> Vector3:
	return load("res://scripts/rooms.gd").centre(key)

func _walk(dt: float) -> void:
	var h: Node = acts.haul
	_rail(h)
	var here := pl.global_position
	while i < path.size() and Vector2(path[i].x - here.x, path[i].z - here.z).length() < 0.25:
		i += 1
	if i >= path.size():
		pl.velocity = Vector3.ZERO
		var id: int = plan[step][0]
		var tail: float = _pair().long + 0.5 if h.pieces[id].heavy else 0.0
		var there: bool = id in [903, 904, 905, 906] or (h._goal_xf(h.pieces[id].goal).origin.distance_to(_pair().pose().origin) < h.SNAP if plan[step][1] == "goal" \
			else load("res://scripts/rooms.gd").room_at(_pair().pose().origin) == plan[step][1])
		if t > 60.0 or here.distance_to(last) < 0.01 and stuck > 1.5 or there and h.put():
			if h.carrying == id and (not is_instance_valid(_pair()) or not _pair()._putting) and h.pieces[id].heavy:
				bad += 1
				print("BAD would not go down: ", id, " at ", here, " room ", load("res://scripts/rooms.gd").room_at(_pair().pose().origin), " tail ", tail)
				_pair().put()
			state = "down"; t = 0.0
		else:   # a few steps further, so that the other end is in as well
			var back: Vector3 = _pair().at(0.5) if is_instance_valid(_pair()) else here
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

func _pair() -> Node3D:   # what the player carries with somebody, null = nothing
	return acts.haul.carries.get(1, {}).get("pair")
