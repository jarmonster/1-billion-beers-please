# The menu page STATUES: close-up, spin, putting back, the secret jokes. usage: tasks/acts/statue_page_test.sh   -> "statue page: 0 wrong"
# With --shots=<prefix> and a window (tasks/quiet/godot.sh): pictures of the page, a joke, the close-up; --film=<folder>: its frames.
extends SceneTree

var t := 0
var wrong := 0
var page: Control
var rest: Transform3D
var shots := ""
var film := ""

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.trim_prefix("--shots=")
		elif a.begins_with("--film="):
			film = a.trim_prefix("--film=")

func check(ok: bool, what: String) -> void:
	if not ok:
		wrong += 1
		print("WRONG: ", what)

func shot(n: String) -> void:
	if shots != "":
		root.get_texture().get_image().save_png("%s_%s.png" % [shots, n])

func mouse(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	page._input(e)

func drag(by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	page._input(e)

func key(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	page._input(e)

func _process(_dt: float) -> bool:
	t += 1
	var m := current_scene
	if film != "" and t >= 260 and t < 480 and t % 2 == 0:
		root.get_texture().get_image().save_png("%s/%03d.png" % [film, (t - 260) / 2])
	match t:
		1:
			var all := {}
			for s: Dictionary in load("res://scripts/acts/statues.gd").LIST:
				if s.id != "bum" and s.id != "saint":
					all[s.id] = "2027-01-02"
			root.get_node("Settings").statues = all
			change_scene_to_file("res://scenes/menu.tscn")
		60: m.skip_boot = true; m.fade.color.a = 0.0; m._show("menu")
		130: shot("menu"); m._open_statues(); page = m.ui.get_child(-1)
		220:
			check(page._spots.size() == 13, "13 places")
			for b: Button in page._spots:
				check(Rect2(0, 0, 320, 194).encloses(b.get_rect()), "place on the screen: %s" % b.get_rect())
				for o: Button in page._spots:
					check(o == b or not o.get_rect().grow(-1).intersects(b.get_rect().grow(-1)), "places overlap")
			page._spots[9].grab_focus()
			check(page._title.text == "???" and page._what.text == "", "an unwon joke tells nothing: %s" % page._title.text)
			page._take(9)
			check(page._open < 0, "unwon: no close-up")
			shot("secret")
		250:
			check(page._nodes[9].position == page._rest[9], "stands still after the shake")
			page._spots[8].grab_focus()
			check(page._title.text == "FECAL STATUE", "joke by name")
			rest = Transform3D(Basis(), page._rest[8])
		270: page._spots[8].pressed.emit(); check(page._open == 8, "close-up")
		330: shot("close"); mouse(Vector2(160, 90), true)
		331, 332, 333, 334, 335, 336, 337, 338, 339, 340: drag(Vector2(9, 1))
		341: mouse(Vector2(160, 90), false); check(page._spin > 1.5, "it keeps spinning: %.2f" % page._spin)
		420: check(absf(page._spin) < 3.0, "the spin runs down: %.2f" % page._spin); mouse(Vector2(20, 90), true); check(page._open < 0, "click beside puts it back")
		421: page._spots[8].focus_exited.emit(); page._back.grab_focus()
		520:
			var n: Node3D = page._nodes[8]
			check(n.position.distance_to(rest.origin) < 0.002 and n.rotation.length() < 0.02, "back on its place: %s %s" % [n.position, n.rotation])
			page._spots[0].grab_focus(); page._take(0)
		530: key("ui_cancel"); check(page._open < 0 and m.page == "statues", "Esc only puts it back")
		540: key("ui_cancel"); check(m.page == "menu", "the second Esc leaves")
		560:
			check(m.stage.shelf.get_node("Places").get_child(0).transform.is_equal_approx(Transform3D(Basis(), m.stage.shelf.get_meta("places")[0])), "shelf as before")
			print("statue page: %d wrong" % wrong)
			return true
	return false
