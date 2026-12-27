# Headless test of Marc's visit (scripts/acts/marc.gd) with made-up finds. usage: tasks/acts/marc_test.sh
# --part=pictures with --shots=<dir>: the door, throwing out, the splash.
# --part=a the table and a full visit, b eviction at exactly 100, c skipped, nothing found. --shots=<dir>: pictures (needs a picture).
extends SceneTree

const Marc = "res://scripts/acts/marc.gd"

var acts: Node
var bad := 0
var asked := false
var started := false

func _process(_dt: float) -> bool:
	if not asked:
		asked = true
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null or started or not current_scene.get_node("Crowd").built:
		return false
	started = true
	_run(current_scene)
	return false

func check(what: String, ok: bool) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["ok " if ok else "BAD", what])

func made_up(bottles: int, pieces: int, puke: bool, smoke: bool, trash: bool) -> Dictionary:
	var spots := []
	for i in bottles:
		spots.append({"kind": "bottle", "at": Vector3(9.5 + (i % 8) * 0.5, 3.0, 1.0 + (i / 8) * 0.6), "text": "A beer bottle"})
	for i in pieces:
		spots.append({"kind": "piece", "at": Vector3(12.2 - i * 1.5, 6.0, 7.0), "text": "The table"})
	if puke:
		spots.append({"kind": "puke", "at": Vector3(6.0, 0.0, 7.6), "text": "A stain"})
	if smoke:
		spots.append({"kind": "smoke", "at": Vector3(10.2, 4.2, 14.7), "text": "Cigarette smoke"})
	if trash:
		spots.append({"kind": "trash", "at": Vector3(9.0, 0.0, 6.4), "text": "A trash bag"})
	return {"bottles": bottles, "pieces": pieces, "puke": puke, "smoke": smoke, "trash": trash, "spots": spots}

func visit(main: Node, danger: float, f: Dictionary, skip := false) -> Array:
	main.get_node("Party").danger = danger
	var out := [null, 0.0]
	var run := func() -> void: out[0] = await load(Marc).inspect(acts, f)
	run.call()
	var m: Node = acts.get_child(acts.get_child_count() - 1)
	var secs := 0.0
	var next := 0.0
	var dir := ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			dir = a.get_slice("=", 1)
	while out[0] == null and secs < 40.0:
		await process_frame
		secs += root.get_process_delta_time()
		if skip and secs > 1.0:
			var e := InputEventKey.new()
			e.keycode = KEY_SPACE
			e.pressed = true
			Input.parse_input_event(e)
		if dir != "" and next < 3 and secs > [2.9, 8.2, 12.0][int(next)] and is_instance_valid(m):
			root.get_texture().get_image().save_png("%s/marc_%d.png" % [dir, int(next)])
			next += 1
	out[1] = secs
	return out

func _run(main: Node) -> void:
	var part := "a"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.get_slice("=", 1)
	acts = load("res://scripts/acts/acts.gd").new()
	main.add_child(acts)
	acts.begin(main)
	acts.running = false
	for i in 5:
		await physics_frame
	var party := main.get_node("Party")
	if part == "pictures":
		await visit(main, 99.0, made_up(1, 0, false, false, false))
		quit()
		return
	var pl := main.get_node("Player")
	var M: GDScript = load(Marc)
	if part == "a":
		for c: Array in [[made_up(3, 0, false, false, false), 13], [made_up(30, 0, false, false, false), 30], [made_up(0, 2, false, false, false), 22],
				[made_up(0, 0, true, false, false), 20], [made_up(0, 0, false, true, false), 15], [made_up(0, 0, false, false, true), 15],
				[made_up(25, 2, true, true, true), 62]]:
			var p: Dictionary = M.plan(c[0], 10.0)
			var sum := 10
			for f: Dictionary in p.finds:
				sum += int(f.add)
			check("%d finds, danger %d (want %d, meter %d)" % [p.finds.size(), p.after, c[1], sum], int(p.after) == c[1] and sum == c[1] and p.finds.size() <= 7)
		var f := made_up(6, 2, true, true, true)
		var r: Array = await visit(main, 10.0, f)
		check("full visit: evicted %s, danger %d (want 48), %.1f s" % [r[0], party.danger, r[1]], r[0] == false and int(party.danger) == 48 and r[1] <= 30.0)
		check("player and camera back", pl.visible and not pl.frozen and root.get_camera_3d() == pl.cam)
		var m: Node = M.new()
		acts.add_child(m)
		m.main = main
		for s: Dictionary in f.spots:
			var v: Array = m.view_of(s.at, s.kind)
			check("view of %s at %s from %s" % [s.kind, s.at, (v[0] as Vector3).snapped(Vector3.ONE * 0.1)], absf(v[0].x - s.at.x) > 0.06 or absf(v[0].z - s.at.z) > 0.06)
	elif part == "b":
		var p: Dictionary = M.plan(made_up(1, 0, false, false, false), 98.0)
		check("99 is not evicted", not p.evicted and int(p.after) == 99)
		var r: Array = await visit(main, 99.0, made_up(1, 0, false, false, false))
		check("99 + 1: evicted %s, danger %d, %.1f s" % [r[0], party.danger, r[1]], r[0] == true and party.danger == 100.0)
		r = await visit(main, 60.0, made_up(20, 3, true, true, true))
		check("worst case: evicted %s, danger %d, %.1f s" % [r[0], party.danger, r[1]], r[0] == true and party.danger == 100.0 and r[1] <= 30.0)
		check("player back", pl.visible and not pl.frozen)
	else:
		var r: Array = await visit(main, 10.0, made_up(6, 2, true, true, true), true)
		check("skipped: evicted %s, danger %d (want 48), %.1f s" % [r[0], party.danger, r[1]], r[0] == false and int(party.danger) == 48 and r[1] < 4.0)
		r = await visit(main, 90.0, made_up(0, 2, false, false, false), true)
		check("skipped eviction: %s, danger %d, %.1f s" % [r[0], party.danger, r[1]], r[0] == true and party.danger == 100.0 and r[1] < 6.0)
		r = await visit(main, 34.0, made_up(0, 0, false, false, false))
		check("nothing found: evicted %s, danger %d, %.1f s" % [r[0], party.danger, r[1]], r[0] == false and party.danger == 34.0 and r[1] <= 30.0)
	print("marc %s: %d wrong" % [part, bad])
	quit()
