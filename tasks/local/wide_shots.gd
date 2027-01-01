# The overlays in a wide split screen picture (three, four players), one picture each:
# tasks/quiet/godot.sh 100 --path . --fixed-fps 30 -s res://tasks/local/wide_shots.gd -- --out=<folder> [--wide=434] [--high=240]
extends SceneTree
const Tall = preload("res://scripts/local/tall.gd")
var tall: Node
var out := ""
var size := Vector2i(434, 240)
var busy := false
var n := 0
func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.get_slice("=", 1)
		if a.begins_with("--wide="): size.x = int(a)
		if a.begins_with("--high="): size.y = int(a)
	change_scene_to_file("res://scenes/main.tscn")
func wait(s: float) -> void:
	for i in int(s * 30): await process_frame
func snap(what: String) -> void:
	tall.lens()
	await RenderingServer.frame_post_draw
	n += 1
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [out, n, what])
func _process(_dt: float) -> bool:
	if tall != null: tall.lens()
	if not busy and current_scene != null and current_scene.get_node_or_null("Jobs") != null and current_scene.get_node("Crowd").ready_nav and current_scene.get_node("Jobs").built:
		busy = true
		go()
	return false
func go() -> void:
	var S: Node = root.get_node("Settings")
	tall = Tall.new()
	root.add_child(tall)
	S.tall = tall
	tall.set_size(size.x, size.y)
	var j: Node = current_scene.get_node("Jobs")
	var party: Node = current_scene.get_node("Party")
	var p: Node = current_scene.get_node("Player")
	j.events = false
	await wait(3)
	for id: String in ["puke", "restock_bar", "pickups", "calm"]:
		j.start(id)
	party.aura = -90.0
	await wait(2.5)
	await snap("stinky_tickets")
	party.aura = 90.0
	party.stress = 95.0
	await wait(2.5)
	await snap("radiant_stressed")
	party.stress = 0.0
	j.get_node("phone")._set_open(true)
	await wait(1.2)
	await snap("phone")
	j.get_node("phone").close()
	await wait(1)
	party.drunk = 96.0
	await wait(2)
	await snap("drunk")
	party.drunk = 20.0
	for g: String in ["punchout", "unclog", "beer_pong", "rage_cage", "talk"]:
		var m: Node = j.play(g, {}, p)
		await wait(4.5)
		await snap(g)
		if is_instance_valid(m): m.end(true)
		await wait(1.5)
	party.drunk = 111.0
	await wait(2.6)
	await snap("blackout")
	await wait(5)
	party.drunk = 10.0
	root.add_child(load("res://scripts/pause_menu.gd").new())
	await wait(1.5)
	await snap("pause")
	for m: Node in get_nodes_in_group("pause_menu"):
		m.queue_free()
	await wait(0.5)
	# a tap the way pane.gd sends it has to hit the right answer
	for k in 2:
		var g: Node = j.play("talk", {}, p)
		await wait(0.5)
		for i in 300:
			if g._phase == g.P.ASK: break
			await wait(0.1)
		var got: Array = []
		var at: Vector2 = g._tile(k).get_center() + Vector2(tall.left_of(50), tall.top_of(50))
		for i in g._n_tiles():
			if g._tile(i).has_point(g._art.get_global_transform_with_canvas().affine_inverse() * at): got.append(i)
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			e.global_position = at
			Input.parse_input_event(e)
			Input.flush_buffered_events()
		await wait(0.1)
		print("tap ", k, " lands on tile ", got, ", answered: ", g._phase != g.P.ASK)
		g.end(true)
		await wait(1)
	# the WG board: the pane is narrow and tall while it is open, then wide again
	var board: Node = load("res://scripts/local/wg_board.gd").new()
	root.add_child(board)
	board.show_board()
	tall.set_size(320, 416)
	await wait(1.5)
	await snap("board")
	board.close()
	tall.set_size(size.x, size.y)
	await wait(1.5)
	await snap("after_board")
	print("done ", n)
	quit()
