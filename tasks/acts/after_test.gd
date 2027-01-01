# Headless test of act 3 through its interfaces. --part=none: nothing done -> meters unchanged, everything listed.
# --part=all: everything done -> danger as at the start, stress at LEFT of it, nothing left.
# --part=night: the real way in (loading screen, chat, morning film) with the figures collect() kept.  usage: tasks/acts/after_test.sh
# Also: no DJ gear (seen or solid, also after Marc), no game at the tables, the drunk level of the night, falling half as fast.
extends SceneTree

var main: Node
var acts: Node
var asked := false
var t := 0.0
var bad := 0
var start := Vector2.ZERO
const DRUNK := 108.5   # over 100 (party.gd goes to DRUNK_MAX): only the score stops at 100
var part_ := ""
var sober := Vector2(-1, -1)   # drunk, party time at the start of the measurement
var ended := false

func check(ok: bool, what: String) -> void:
	bad += int(not ok)
	print("%s %s" % ["ok " if ok else "BAD", what])

# The party ends with DRUNK: what collect() keeps is what act 3 gets.
func _collect() -> void:
	var fake := Node.new()
	for n: String in ["Party", "Jobs"]:
		var c := Node.new()
		c.name = n
		c.set_script(_stub(n))
		fake.add_child(c)
	root.add_child(fake)
	load("res://scripts/acts/acts.gd").collect(fake)
	check(root.get_node("Settings").night.party.drunk == DRUNK, "collect keeps drunk %s" % root.get_node("Settings").night.party.drunk)
	fake.free()

func _stub(n: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node\nvar active := {}\n" if n == "Jobs" else \
		"extends Node\nvar fun := 70.0\nvar drunk := %s\nvar danger := 80.0\nvar stress := 40.0\nvar aura := 10.0\nvar tally := {}\nvar stats := {\"time\": 0.0}\nvar job_log := []\n" % DRUNK
	s.reload()
	return s

# The living room without the DJ set.
func _no_set(when: String) -> void:
	var box := AABB(Vector3(5.6, 5.8, 5.6), Vector3(11.8, 6.0, 9.4))
	var items: Dictionary = load("res://scripts/props/catalog.gd").items()
	var gear := 0
	var wrong := []
	for n: Node3D in get_nodes_in_group("catalog"):
		if not main.is_ancestor_of(n) or not box.has_point(n.global_position + Vector3(0, 0.1, 0)) \
				or items.get(str(n.get_meta("type", "")), {}).get("category", "") != "dj":
			continue
		gear += 1
		if n.is_visible_in_tree() or n.is_in_group("nav_src") \
				or n.find_children("*", "CollisionObject3D", true, false).any(func(c: CollisionObject3D) -> bool: return c.collision_layer != 0):
			wrong.append(n.get_meta("type"))
	check(gear > 8 and wrong.is_empty(), "%s: %d pieces of DJ gear hidden and not solid %s" % [when, gear, wrong])
	var crowd: Node = main.get_node("Crowd")
	check(not crowd.party_on("2:Living room") and crowd.get_node("DJs").get_children().all(func(c: Node3D) -> bool: return not c.is_visible_in_tree()),
		"%s: no music, no DJs" % when)
	for n: Node in main.get_node("House").get_children():
		if n.get("_spots") is Array and n.get("_party") != null:
			check(n._party == 0.0 and n._spots.all(func(s: Dictionary) -> bool: return not s.light.is_visible_in_tree()), "%s: no light show" % when)

func _no_games() -> void:
	var games := 0
	for id: String in ["beer_pong_job", "rage_cage_job"]:
		games += main.get_node("Jobs").get_node(id)._games.size()
	check(games == 0 and get_nodes_in_group("table_players").is_empty(), "no game at the tables")

func _night() -> bool:
	var chat: Variant = null   # the loader stays beside the house, which becomes the current scene
	for n: Node in root.get_children():
		if n.get_script() != null and n.get_script().resource_path.ends_with("intro/loader.gd"):
			chat = n.get("chat")
	var found := get_first_node_in_group("acts")
	if found == null:
		if is_instance_valid(chat):
			chat.emit_signal("closed")
		if Time.get_ticks_msec() < 50000:
			return false
		print("BAD act 3 not reached")
		return true
	acts = found
	main = acts.main
	t += 1.0
	if t == 1.0:
		var drunk: float = main.get_node("Party").drunk
		check(absf(drunk - DRUNK) < 0.02, "after chat and film: drunk %.3f (night ended with %.1f)" % [drunk, DRUNK])
		_no_set("after the film")
	if t < 60.0:
		return false
	_no_set("2 s on")
	_no_games()
	print("after: %d wrong" % bad)
	return true

func _process(dt: float) -> bool:
	if not asked:
		asked = true
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--part="):
				part_ = a.get_slice("=", 1)
		if part_ == "night":   # (loading a script before the loader does can stall its background loading: no collect() here)
			root.get_node("Settings").night = {"party": {"fun": 70.0, "drunk": DRUNK, "danger": 80.0, "stress": 40.0, "aura": 10.0}}
			change_scene_to_file("res://scenes/loading.tscn")
			return false
		_collect()
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if part_ == "night":
		return _night()
	if current_scene == null:
		return false
	main = current_scene
	if acts == null:
		if not main.get_node("Crowd").built or not main.get_node("Jobs").built:
			return false
		acts = load("res://scripts/acts/acts.gd").new()
		main.add_child(acts)
		acts.begin(main)
		acts.left = 1e9
		check(main.get_node("Party").drunk == DRUNK, "act 3 begins with drunk %s" % main.get_node("Party").drunk)
		var party: Node = main.get_node("Party")
		start = Vector2(party.danger, party.stress)
		return false
	if not acts.part.mess.built:
		return false
	t += dt
	var meter: Node = main.get_node("Party")
	if sober.x < 0.0:
		sober = Vector2(meter.drunk, meter.stats["time"])
	if t < 1.5:
		return false
	if ended:   # Marc has been and gone once the score is up
		if acts.part.get_children().all(func(n: Node) -> bool: return n.name != "Ring") and not acts.get_children().any(func(n: Node) -> bool:
				return n.get_script() != null and n.get_script().resource_path.ends_with("score_screen.gd")):
			if Engine.get_process_frames() % 20 == 0:
				for down: bool in [true, false]:
					var e := InputEventKey.new()
					e.keycode = KEY_SPACE
					e.physical_keycode = KEY_SPACE
					e.pressed = down
					Input.parse_input_event(e)
			return false
		_no_set("after Marc")
		print("after: %d wrong" % bad)
		return true
	var rate: float = (sober.x - meter.drunk) / (meter.stats["time"] - sober.y)
	check(absf(rate - 0.035) < 0.0005, "sobering %.4f/s" % rate)
	_no_set("in the act")
	_no_games()
	var part: Node = acts.part
	var mess: Node = part.mess
	var party: Node = main.get_node("Party")
	print(part.todo().map(func(e: Dictionary) -> String: return str(e.text)))
	var count := {}
	for b: Dictionary in mess.bits:
		count[b.kind] = count.get(b.kind, 0) + 1
	print("mess ", count, " todo ", part.todo().map(func(e: Dictionary) -> String: return "%s %d/%d" % [e.id, e.n, e.of]))
	if part_ == "none":
		var f: Dictionary = part.left_over()
		check(count.get("bottle", 0) >= 12 and count.bottle <= 30 and count.get("puke", 0) >= 1 and count.get("trash", 0) >= 2 and count.get("window", 0) >= 1, "amounts")
		check(part.done() == 0.0 and Vector2(party.danger, party.stress).is_equal_approx(start), "nothing done: meters %s as at the start %s" % [Vector2(party.danger, party.stress), start])
		check(f.bottles == count.bottle and f.puke and f.smoke and f.trash and f.pieces == acts.haul.pieces.values().filter(func(p: Dictionary) -> bool: return not p.done).size(), "left_over counts, pieces %d" % f.pieces)
		check(f.spots.size() == mess.bits.size() + f.pieces, "%d spots" % f.spots.size())
		check(part.todo().all(func(e: Dictionary) -> bool: return e.text.contains(": ")), "every row names a place")
		ended = true
		acts.end()
		return false
	else:
		for p: Dictionary in acts.haul.pieces.values():
			if not (p.goal as Dictionary).is_empty():
				(p.node as Node3D).global_transform = acts.haul._goal_xf(p.goal)
				acts.haul._judge(p.id)
		acts.changed.emit()
		for b: Dictionary in mess.bits:
			mess.do_bit(b)
		var f: Dictionary = part.left_over()
		check(is_equal_approx(part.done(), 1.0), "done %.3f" % part.done())
		check(Vector2(party.danger, party.stress).is_equal_approx(Vector2(start.x, start.y * acts.LEFT)), "meters %s from %s" % [Vector2(party.danger, party.stress), start])
		check(part.todo().all(func(e: Dictionary) -> bool: return not e.text.contains(": ")), "no places left")
		check(f.spots.is_empty() and f.bottles == 0 and f.pieces == 0 and not (f.puke or f.smoke or f.trash), "nothing left")
	print("after: %d wrong" % bad)
	return true
