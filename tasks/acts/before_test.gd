# Headless test of act 1 (scripts/acts/before.gd). Parts: none (nothing done), all (everything done by the interfaces, then the
# front door), time (nobody plays: DJs, crew and chairs by themselves),
# held (like time, but the flatmates are busy until just before the DJs' latest start).
# usage: tasks/acts/before_test.sh
# Pictures of the living room while nobody plays: tasks/coop/slot.sh tasks/quiet/godot.sh 55 --path . --fixed-fps 30 -s tasks/acts/before_test.gd -- --act=1 --part=pic --out=<folder>
extends SceneTree

var part := ""
var acts: Node
var main: Node
var asked := false
var t := 0.0
var step := 0
var todo: Array = []
var bad := 0
var gone := {}          # crew pieces seen hidden
var back_again := 0     # ... and seen again after that
var first_gear := -1.0  # s of the act
var built_at := -1.0
var in_way := 0         # crew pieces on the DJ area when the first gear shows
var held: Array = []    # flatmates made busy by the test
var caught := Vector2i.ZERO   # at the DJs' start: (crew jobs, queued trips)
var before_start := Vector2i.ZERO
var at_it: Array = []  # who had a crew job just before

func check(ok: bool, what: String) -> void:
	if not ok: bad += 1
	print("%s %s" % ["ok " if ok else "BAD", what])

func _process(dt: float) -> bool:
	if not asked:
		asked = true
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--part="):
				part = a.get_slice("=", 1)
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null:
		return false
	if acts == null:
		main = current_scene
		if not main.get_node("Crowd").built:
			return false
		acts = load("res://scripts/acts/acts.gd").new()
		main.add_child(acts)
		acts.begin(main)
		acts.left = 1e9
		return false
	t += dt
	if t < 1.0:
		return false
	return call("_" + part)

# Ends the act through `how` and looks at the party's start values.
func _party(how: Callable, want: Array, done: float) -> bool:
	how.call()
	var S: Node = root.get_node("Settings")
	var stock: Dictionary = S.night.stock
	S.night.erase("stock")   # (the old scene is gone: no bar to fill)
	check(S.act == 2 and absf(float(S.night.get("done", -1.0)) - done) < 0.02, "to the party, done %.2f" % S.night.get("done", -1.0))
	load("res://scripts/acts/acts.gd").start_values(main)
	var p: Node = main.get_node("Party")
	check(absf(p.fun - want[0]) < 0.5 and absf(p.danger - want[1]) < 0.5 and absf(p.stress - want[2]) < 0.5,
		"party starts with fun %d danger %d stress %d, stock %s, late %s" % [p.fun, p.danger, p.stress, stock, S.night.late])
	print("before %s: %d wrong" % [part, bad])
	return true

func _none() -> bool:
	var b: Node = acts.part
	check(b.done() < 0.01, "nothing done: %.2f" % b.done())
	var jobs: Node = main.get_node("Jobs")
	check(get_nodes_in_group("table_players").is_empty() and jobs.get_node("beer_pong_job")._games.is_empty() \
		and jobs.get_node("rage_cage_job")._games.is_empty(), "no game at the tables")
	print(b.todo().map(func(x: Dictionary) -> String: return "%s %d/%d" % [x.text, x.n, x.of]))
	return _party(b.finish, [45, 28, 25], 0.0)

func _all() -> bool:
	var h: Node = acts.haul
	if step == 0:
		todo = h.pieces.keys()
		step = 1
	elif step == 1 and Engine.get_process_frames() % 4 == 0:   # a piece now and then, so the physics knows where the last went
		if todo.is_empty():
			step = 2
			return false
		var id: int = todo.pop_front()
		var p: Dictionary = h.pieces[id]
		if id in h.TABLES:
			p.node.global_transform = h._goal_xf(p.goal)
		else:
			for key: String in h.lockable():
				if h.is_store(key) and h.fill(key) + int(p.units) <= 100:
					var x: Transform3D = h._free_place(p, key, Transform3D(Basis.IDENTITY, load("res://scripts/rooms.gd").centre(key)))
					if x.origin != Vector3.INF:
						p.node.global_transform = x
						p.room = key
						break
		h._judge(id)
		check(p.done, "%s placed (%s)" % [p.type, p.room])
	elif step == 2:
		var restock: Node = main.get_node("Jobs").modules["restock_bar"]
		for kind: String in ["beer", "long"]:
			restock.give(kind)
			restock.counter()
		for key: String in h.lockable():
			h.set_locked(key, true)
		step = 3
		t = 1.0
	elif step == 3 and t > 2.0:
		var b: Node = acts.part
		check(b.done() > 0.999, "everything done: %.2f" % b.done())
		check(b.todo().back().id == "ready" and b._door != null and b._door.collision_layer != 0, "front door is ready")
		return _party(b._door.interact, [68, 4, 0], 1.0)
	return false

# What holds all the time while nobody plays.
func _watch() -> void:
	var dj: Node = acts.part.dj
	var crew: Node = acts.part.crew
	for id: int in acts.crew():
		var n: Node3D = acts.crew()[id]
		if not n.visible:
			gone[id] = true
		elif gone.has(id):
			back_again += 1
			gone.erase(id)
	if first_gear < 0.0 and dj._all.any(func(n: Node3D) -> bool: return n.visible):
		first_gear = dj._t
		in_way = acts.crew().values().filter(func(n: Node3D) -> bool: return n.visible and crew._in_middle(n.global_position)).size()
	if built_at < 0.0 and dj.built:
		built_at = dj._t

func _start_room() -> void:
	step = 1
	Engine.time_scale = 4.0
	var room: Node = null
	for n: Node in main.get_node("House").get_children():
		if n.get("_spots") is Array and n.get("_party") != null:
			room = n
	var dj: Node = acts.part.dj
	check(room._party == 0.0 and dj._all.size() > 8 and dj._all.all(func(n: Node3D) -> bool: return not n.visible), "show off, %d pieces of gear hidden, %d DJs" % [dj._all.size(), dj._djs.size()])

func _end_checks() -> void:
	var dj: Node = acts.part.dj
	var crew: Node = acts.part.crew
	check(dj.built and dj._all.all(func(n: Node3D) -> bool: return n.visible), "DJs built everything by themselves (%d left)" % dj.gear.size())
	check(in_way == 0, "first gear at %.0f s, crew pieces on the DJ area then: %d" % [first_gear, in_way])
	check(built_at > 0.0 and built_at < 240.0, "all gear stands at %.0f s" % built_at)
	var there: int = acts.crew().values().filter(func(n: Node3D) -> bool: return n.visible).size()
	check(there == 0 and crew._queue.is_empty() and not crew._jobs.any(func(j: Dictionary) -> bool: return j.has("trip")), "crew cleared the small things (%d left)" % there)
	check(back_again == 0, "no piece shown again (%d)" % back_again)

func _time() -> bool:
	if step == 0:
		_start_room()
	_watch()
	if t > 236.0:
		_end_checks()
		var chairs: int = acts.haul.pieces.values().filter(func(p: Dictionary) -> bool: return not p.heavy and p.done).size()
		check(chairs >= 1 and chairs <= 2 and acts._busy.is_empty(), "flatmates took %d chairs, all free again" % chairs)
		acts.end()
		print("before time: %d wrong" % bad)
		return true
	return false

# The flatmates are busy until 97 s: some crew jobs are under way at 100 s, the rest is still queued.
func _held() -> bool:
	var fm: Node = main.get_node("Crowd").flatmates
	var dj: Node = acts.part.dj
	var crew: Node = acts.part.crew
	if step == 0:
		_start_room()
	if step == 1:
		for who: String in fm.everybody():
			if not acts.is_busy(who):
				acts._busy[who] = true
				held.append(who)
	if step == 1 and dj._t >= 97.0:
		step = 2
		for who: String in held:
			acts._busy.erase(who)
	if not dj.started:
		before_start = Vector2i(crew._jobs.size(), crew._queue.filter(crew._urgent).size())
		at_it = crew._jobs.map(func(j: Dictionary) -> String: return j.who)
	elif caught == Vector2i.ZERO:
		caught = before_start
		var carrying: int = crew._jobs.filter(func(j: Dictionary) -> bool: return crew._urgent(j.get("trip", [])) and j.leg == 0).size()
		check(caught.y > 0 and carrying == 0 and crew._queue.filter(crew._urgent).is_empty(),
			"DJs start at %.0f s with %d crew jobs under way and %d trips waiting on their area: all cleared" % [dj._t, caught.x, caught.y])
		var now: Array = crew._jobs.map(func(j: Dictionary) -> String: return j.who)
		var armed: Array = at_it.filter(func(w: String) -> bool: return not w in now and is_instance_valid(fm.character(w)._carried))
		check(armed.is_empty(), "those taken off their job have empty hands %s" % [armed])
	_watch()
	if t > 236.0:
		_end_checks()
		check(caught.x > 0, "a job was under way at the start")
		var chair: Array = crew._jobs.filter(func(j: Dictionary) -> bool: return not j.has("trip")).map(func(j: Dictionary) -> String: return j.who)   # (may be at it)
		var left: Array = acts._busy.keys().filter(func(w: String) -> bool: return not w in chair)
		check(left.is_empty(), "all flatmates free again %s, on a chair %s" % [left, chair])
		acts.end()
		print("before held: %d wrong" % bad)
		return true
	return false

var cam: Camera3D
var shots := [0.0, 95.0, 190.0]   # s of the act

func _pic() -> bool:
	if step == 0:
		step = 1
		Engine.time_scale = 6.0
		cam = Camera3D.new()
		cam.fov = 80.0
		main.add_child(cam)
		cam.look_at_from_position(Vector3(6.2, 8.1, 6.2), Vector3(11.2, 6.5, 12.0))
	cam.current = true
	if not shots.is_empty() and t > shots[0] + 1.5:
		var out := ""
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--out="):
				out = a.get_slice("=", 1)
		root.get_texture().get_image().save_png("%s/before_%d.png" % [out, int(shots.pop_front())])
	return shots.is_empty()
