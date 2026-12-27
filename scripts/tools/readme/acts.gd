# Pictures of the three acts for the README (320x240, <out>/acts_<name>.png). Saves nothing.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 55 --path . --fixed-fps 30 -s res://scripts/tools/readme/acts.gd -- --act=3 --part=menu|mess|marc|score --out=<dir>
# (the sofa on the stairs: tasks/acts/carry.gd --shots; the shelf: scripts/tools/shelf_shot.gd)
extends SceneTree

var part := "mess"
var out := ""
var asked := false
var started := false

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.get_slice("=", 1)
		elif a.begins_with("--out="):
			out = a.get_slice("=", 1)

func _process(_dt: float) -> bool:
	if not asked:
		asked = true
		if part == "menu":
			change_scene_to_file("res://scenes/menu.tscn")
			_menu()
			return false
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if part == "menu" or started or current_scene == null or current_scene.get_node_or_null("Crowd") == null or not current_scene.get_node("Crowd").built:
		return false
	started = true
	_run(current_scene)
	return false

func _shot(name_: String) -> void:
	root.get_texture().get_image().save_png("%s/acts_%s.png" % [out, name_])
	print("SAVED ", name_)

func _menu() -> void:
	await create_timer(2.0).timeout
	var m := current_scene
	m.skip_boot = true
	m.fade.color.a = 0.0
	m._show("difficulty")
	await create_timer(1.0).timeout
	m._show("acts")
	await create_timer(2.0).timeout
	_shot("menu")
	quit()

func _run(main: Node) -> void:
	load("res://scripts/acts/daylight.gd").apply(main, "morning")
	var acts: Node = load("res://scripts/acts/acts.gd").new()
	main.add_child(acts)
	var party := main.get_node("Party")
	acts.begin(main)
	acts.left = 171.0
	party.fun = 88.0
	party.drunk = 71.0
	party.danger = 24.0
	party.stress = 20.0
	party.aura = 35.0
	if part == "mess":   # a steady picture
		party.drunk = 20.0
		party.aura = 0.0
	else:
		acts.running = false
	await create_timer(3.0).timeout
	paused = false
	if part == "score":
		root.get_node("Settings").night["statues"] = ["blacklung"]   # (shown, not saved)
		var s: Node = load("res://scripts/acts/score_screen.gd").new()
		s.show(acts, false)
		await create_timer(1.0).timeout
		print("paused ", paused, " mode ", s.can_process(), " t ", s._t)
		await create_timer(5.0).timeout
		_shot("score")
	elif part == "marc":
		party.danger = 40.0
		var spots := [{"kind": "piece", "at": Vector3(12.2, 6.0, 7.0), "text": "The table"}, {"kind": "puke", "at": Vector3(6.0, 0.0, 7.6), "text": "A stain"}]
		load("res://scripts/acts/marc.gd").inspect(acts, {"bottles": 0, "pieces": 1, "puke": true, "smoke": false, "trash": false, "spots": spots})
		for i in 3:
			await create_timer([2.2, 2.6, 2.6][i]).timeout
			_shot("marc_%d" % i)
	else:
		var pl := main.get_node("Player")
		var at := [[Vector3(6.2, 6.05, 7.2), Vector3(13.0, 6.6, 12.5)], [Vector3(6.0, 3.05, 7.7), Vector3(12.0, 3.6, 7.6)], [Vector3(5.6, 0.05, 7.2), Vector3(12.0, 0.6, 7.9)]]
		for i in at.size():
			pl.global_position = at[i][0]
			var d: Vector3 = at[i][1] - at[i][0]
			pl.rotation.y = atan2(-d.x, -d.z)
			pl.cam.rotation.x = deg_to_rad(-14.0)
			await create_timer(2.0).timeout
			_shot("mess_%d" % i)
	quit()
