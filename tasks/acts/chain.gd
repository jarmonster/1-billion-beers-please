# The whole night in a minute: act 1 -> party -> SURVIVED -> act 3 -> Marc -> score -> "Play again" -> act 1 of a new night.
# Headless with a HOME of its own (chain.sh), so the player's settings, records and nights stay as they are.
extends SceneTree

const WAY := ["act 1", "party", "act 3", "score", "act 1 again"]   # part a up to act 3, part b from there
var at := -1
var t := 0.0
var pressed := false
var wait := 0.0

func _initialize() -> void:
	change_scene_to_file("res://scenes/loading.tscn")

func _step(n: int) -> void:
	at = n
	print("%5.1f s  %s  night: %s" % [t, WAY[n], root.get_node("Settings").night.keys()])

func _process(dt: float) -> bool:
	t += dt
	var s: Node = root.get_node("Settings")
	var acts := get_first_node_in_group("acts")
	match at:
		-1:
			if acts != null and s.act == 1: _step(0)
			if acts != null and s.act == 3: _step(2)   # second half: starts with act 3
		0:
			var p := get_first_node_in_group("party")
			var pl := get_first_node_in_group("player")
			if s.act == 2 and p != null and pl != null and not pl.frozen and p.stage == "" and p.process_mode != Node.PROCESS_MODE_DISABLED:
				wait += dt
			if wait > 4.0:   # it is really on, the intro is over
				_step(1)
				print("        fun %.0f danger %.0f stress %.0f, late %s" % [p.fun, p.danger, p.stress, s.night.get("late")])
				p.survived = true
				p.lost_by = "survived"
				p.get_node("ending").show_ending("SURVIVED")
		1:
			if acts != null and s.act == 3:
				_step(2)
				print("chain: 0 wrong")
				return true
		2:
			wait += dt
			if acts != null and not acts.running and wait > 3.0:   # a key: skips Marc, goes on from the score
				wait = 0.0
				for down: bool in [true, false]:
					var e := InputEventKey.new()
					e.physical_keycode = KEY_SPACE
					e.keycode = KEY_SPACE
					e.pressed = down
					Input.parse_input_event(e)
			var c := root.find_child("Chat", true, false)
			if acts != null and not acts.running and c != null:
				_step(3)
		3:
			if not pressed:
				pressed = true
				root.find_child("Chat", true, false).picked.emit("again")
			elif acts != null and s.act == 1 and acts.running:
				_step(4)
				print("chain: 0 wrong")
				return true
	if Time.get_ticks_msec() > 70000:
		print("BAD chain stops after: ", WAY[at] if at >= 0 else "loading")
		return true
	return false
