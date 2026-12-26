# The staging of capture.gd.
extends Node

var out := ""
var steps: Array = []
var scene: Node
var player: CharacterBody3D
var party: Node
var jobs: Node
var crowd: Node
var cam := Camera3D.new()

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			continue
		if out == "":
			out = a
		else:
			steps.append(a)
	_run()

func wait(secs: float) -> void:
	for i in maxi(int(secs * 30.0), 1):
		await get_tree().process_frame

func save(name_: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name_])
	print("SAVED ", name_)

func _run() -> void:
	if steps[0] == "menu":
		await s_menu()
		get_tree().quit()
		return
	scene = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	player = scene.get_node("Player")
	party = scene.get_node("Party")
	jobs = scene.get_node("Jobs")
	crowd = scene.get_node("Crowd")
	while not (crowd.built and crowd.ready_nav and jobs.built and party.built):
		await get_tree().process_frame
	add_child(cam)
	await wait(4.0)
	for s: String in steps:
		print("STEP ", s)
		await call("s_" + s)
	get_tree().quit()

# A free camera without HUD.
func view(name_: String, from: Vector3, at: Vector3, fov := 70.0, secs := 1.0) -> void:
	var shown: Array = get_tree().root.find_children("*", "CanvasLayer", true, false).filter(func(c: CanvasLayer) -> bool: return c.visible)
	var h: Node = jobs.get_node("hud")
	h.process_mode = Node.PROCESS_MODE_DISABLED   # it would show itself again
	for c: CanvasLayer in shown:
		c.visible = false
	cam.fov = fov
	cam.position = from
	cam.look_at(at)
	cam.current = true
	await wait(secs)
	await save(name_)
	player.cam.current = true
	h.process_mode = Node.PROCESS_MODE_INHERIT
	for c: CanvasLayer in shown:
		if is_instance_valid(c):
			c.visible = true

# The player at a spot, looking at a point.
func stand(at: Vector3, to: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.pinned = false
	player.look_at_point(to)
	player.cam.current = true

func meters(fun: float, drunk: float, danger: float) -> void:
	party.set_meter("fun", fun)
	party.set_meter("drunk", drunk)
	party.set_meter("danger", danger)

func furniture(type: String) -> Node3D:
	for n: Node3D in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == type:
			return n
	return null

func s_house() -> void:
	player.global_position = Vector3(0, -50, 0)
	player.pinned = true
	await view("house_a", Vector3(-8.0, 3.4, 21.0), Vector3(3.0, 3.2, 9.0), 70, 3.0)
	await view("house_b", Vector3(-7.0, 1.7, 18.0), Vector3(2.0, 3.0, 8.0), 75, 1.0)
	await view("house_c", Vector3(17.0, 6.5, -12.0), Vector3(8.0, 3.0, 3.0), 70, 1.0)

func s_attic() -> void:
	player.global_position = Vector3(0, -50, 0)
	await view("attic_a", Vector3(3.5, 7.9, 8.0), Vector3(10.0, 7.0, 12.5), 80, 3.0)
	await view("attic_b", Vector3(14.0, 7.9, 9.5), Vector3(8.0, 6.8, 13.0), 80, 1.0)
	await view("balcony", Vector3(17.6, 4.9, 0.2), Vector3(15.0, 3.9, 4.8), 80, 2.0)

func s_hud() -> void:
	meters(78.0, 45.0, 55.0)
	for id: String in ["puke", "tidy", "dj_overheat"]:
		jobs.start(id)
	stand(Vector3(6.0, 6.05, 10.5), Vector3(10.0, 7.0, 13.0))
	await wait(4.0)
	await save("hud_attic")
	meters(22.0, 70.0, 82.0)
	await wait(3.0)
	await save("hud_bad")
	var tab := InputEventKey.new()
	tab.keycode = Settings.code("phone") as Key
	tab.pressed = true
	Input.parse_input_event(tab)
	await wait(2.5)
	await save("phone")

# The talk overlay itself, with a guest standing in front (talk_job.gd builds the same ctx).
func s_talk() -> void:
	meters(70.0, 15.0, 15.0)
	stand(Vector3(5.0, 3.05, 10.0), Vector3(10.0, 4.3, 10.0))
	await wait(1.0)
	var hero: CharacterBody3D = crowd.guests[2]
	hero.get_node("Brain").hold_still(true)
	hero.global_position = Vector3(6.5, 3.05, 10.0)
	hero.face(player.global_position)
	await wait(1.0)
	var Talk: GDScript = load("res://scripts/minigames/talk.gd")
	var c: Dictionary = Talk.pick_set("acquaintance")
	c["npc"] = hero
	c["name"] = "???"
	load("res://scripts/party/talk_stage.gd").stage(player, hero)
	await wait(1.0)
	var g: Node = jobs.play("talk", c)
	await wait(5.0)
	await save("talk_a")
	await wait(4.0)
	await save("talk_b")
	g.end(false)
	hero.get_node("Brain").hold_still(false)
	await wait(1.0)

func s_door() -> void:
	meters(70.0, 10.0, 10.0)
	var t: Vector3 = Vector3(-1.35, 0.05, 12.2)
	stand(t, Vector3(-1.35, 1.2, 16.0))
	jobs.start("door_shift")
	await wait(1.0)
	jobs.get_node("door_shift_job").begin_shift()
	await wait(9.0)
	await save("door_card")
	await wait(1.0)
	await save("door_card_b")

func s_kid() -> void:
	meters(70.0, 10.0, 10.0)
	stand(Vector3(-1.35, 0.05, 12.2), Vector3(-1.35, 1.2, 16.0))
	var all: Array = load("res://scripts/minigames/door_check.gd").load_profiles()
	var kids: Array = all.filter(func(p: Dictionary) -> bool: return p.get("kid", false))
	jobs.play("door_check", {"profile": kids[0], "index": 2, "count": 4, "locked": true})
	await wait(3.0)
	await save("kid_card")

func _table_game(id: String, type: String, name_: String) -> void:
	meters(72.0, 25.0, 20.0)
	var t := furniture(type)
	var at := t.global_position
	stand(at + Vector3(0, 0.05, 2.0), at + Vector3(0, 0.8, 0))
	await wait(2.0)
	jobs.modules[id]._use(t)
	await wait(6.0)
	await save(name_ + "_a")
	await wait(3.0)
	await save(name_ + "_b")

func s_pong() -> void:
	await _table_game("beer_pong", "beer_pong", "pong")
	for i in 4:
		await wait(2.0)
		await save("pong_%d" % i)

func s_cage() -> void:
	await _table_game("rage_cage", "rage_cage", "cage")

func s_bar() -> void:
	meters(72.0, 25.0, 20.0)
	var bar := furniture("bar_l")
	stand(bar.to_global(Vector3(0.1, 0.05, 1.3)), bar.to_global(Vector3(0, 1.2, 0)))
	await wait(1.0)
	jobs.modules["bar_shift"]._open()
	await wait(14.0)
	await save("bar_a")
	await wait(6.0)
	await save("bar_b")

func s_fight() -> void:
	meters(60.0, 20.0, 60.0)
	var hero: Node3D = crowd.guests[0]
	stand(Vector3(5.0, 0.05, -6.0), Vector3(5.0, 1.0, -9.0))
	var g: Node = jobs.play("punchout", {"npc": hero, "style": "champ"})
	await wait(3.2)
	await save("fight_a")
	await wait(1.3)
	await save("fight_b")
	await wait(1.7)
	await save("fight_c")
	g.end(true)
	await wait(1.0)

func s_drunk() -> void:
	meters(80.0, 96.0, 20.0)
	stand(Vector3(6.0, 6.05, 10.5), Vector3(10.0, 7.0, 13.0))
	await wait(3.0)
	await save("drunk")

func s_police() -> void:
	meters(60.0, 20.0, 10.0)
	player.global_position = Vector3(3.0, 6.05, 11.0)
	party.set_meter("danger", 100.0)
	for i in 14:
		await view("police_%02d" % i, Vector3(-9.0, 2.6, 22.5), Vector3(-3.5, 1.0, 16.0), 65, 1.2)
	stand(Vector3(3.0, 6.05, 11.0), Vector3(8.0, 7.0, 12.0))
	await wait(2.0)
	await save("police_head")

func s_ambulance() -> void:
	player.global_position = Vector3(3.0, 6.05, 11.0)
	jobs.start("fresh_air")
	await wait(1.0)
	party.get_node("ambulance")._now = true
	for i in 10:
		await view("ambulance_%02d" % i, Vector3(-9.5, 3.0, 23.0), Vector3(-3.0, 1.0, 16.0), 65, 3.0)

func s_mates() -> void:
	player.global_position = Vector3(0, -50, 0)
	var fm: Node = crowd.flatmates
	var x := -5.4
	for n: String in fm._mates:
		var c: CharacterBody3D = fm._mates[n].c
		c.process_mode = Node.PROCESS_MODE_DISABLED
		c.visible = true
		c.global_position = Vector3(x, 0.02, 17.0)
		c.rotation.y = 0.0
		x += 0.72
		print("MATE ", n)
	await view("mates", Vector3(-3.25, 1.35, 21.6), Vector3(-3.25, 0.95, 17.0), 52, 2.0)

func s_menu() -> void:
	var m: Node = load("res://scenes/menu.tscn").instantiate()
	get_tree().root.add_child(m)
	get_tree().current_scene = m
	await wait(3.0)
	m._show("title")
	await wait(3.0)
	await save("menu_title")
	m._show("menu")
	await wait(3.0)
	await save("menu_main")
	m._show("difficulty")
	await wait(3.0)
	await save("menu_difficulty")

# What the two hidden meters look like: the tutorial's showing (tutorial/show_states.gd), 24 frames of every state,
# <out>/<set><i>/f_000.png. A quiet wall, so that the GIFs stay small.
func s_feel() -> void:
	meters(60.0, 10.0, 8.0)
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		c.global_position.y -= 80.0
	crowd.process_mode = Node.PROCESS_MODE_DISABLED
	stand(Vector3(11.0, 3.05, 7.7), Vector3(11.0, 4.2, 12.0))
	var show: Node = load("res://scripts/tutorial/show_states.gd").new()
	add_child(show)
	var data: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/tutorial.json")) as Dictionary).shows
	show.data = data
	show.jobs = jobs
	show.party = party
	show.phone = jobs.get_node("phone")
	for key: String in ["stress", "aura"]:
		for st: Dictionary in data[key].states:
			st.secs = 99.0
		show.start([key])
		for i in data[key].states.size():
			show._enter(i)
			await wait(2.5)
			DirAccess.make_dir_recursive_absolute("%s/%s%d" % [out, key, i])
			for f in 24:
				await save("%s%d/f_%03d" % [key, i, f])
				await wait(2.0 / 30.0)
