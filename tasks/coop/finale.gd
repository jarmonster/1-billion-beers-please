# Co-op, films to lobby: host and client run this script (tasks/coop/finale.sh). --part=win (act 1 -> 2 won -> 3 -> Marc ->
# score -> team chat -> lobby) | lose (act 2 lost -> team chat -> lobby). finale.sh compares what both print.
extends SceneTree

var net: Node
var part := "win"
var host := false
var seen := ""       # what is on: film / act 1 / party / act 3 / marc / score / chat / lobby
var t := 0.0         # s since it is
var did := {}
var total := 0.0

func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
		if a.begins_with("--host"): host = true

func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok " if ok else "BAD", what])

func once(what: String, when: float) -> bool:
	if t >= when and not did.has(seen + what):
		did[seen + what] = true
		return true
	return false

func key() -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_SPACE
		e.physical_keycode = KEY_SPACE
		e.pressed = down
		Input.parse_input_event(e)

func _phase() -> String:
	var s: Node = root.get_node("Settings")
	var acts := get_first_node_in_group("acts")
	if current_scene != null and current_scene.get("together") != null:
		return "lobby" if did.has("chat") else ""
	if root.find_child("Chat", true, false) != null and root.find_child("Chat", true, false).visible and (seen in ["score", "party", "chat"]):
		var c: Node = root.find_child("Chat", true, false)
		if c.get_parent() is CanvasLayer and c.get_parent().layer == 60:
			return "chat"
	if acts != null and acts.get_node_or_null("Marc") != null:
		return "marc"
	if seen in ["marc", "score"]:
		for l: Node in root.find_children("*", "CanvasLayer", true, false):
			if (l as CanvasLayer).layer == 60 and l.get_parent().get_script() == load("res://scripts/acts/score_screen.gd") and l.get_child_count() > 0:
				return "score"
		return seen
	var stage := root.find_child("Film", true, false)
	if stage != null:
		return "film %d" % s.act
	if acts != null and s.act in [1, 3]:
		return "act %d" % s.act
	var party := get_first_node_in_group("party")
	var pl := get_first_node_in_group("player")
	if s.act == 2 and party != null and pl != null and not pl.frozen and party.can_process():
		return "party"
	return ""

func _physics_process(dt: float) -> bool:
	net = root.get_node_or_null("Net")
	if net == null or not (net.running or did.has("chat")):
		return false
	total += dt
	var S: Node = root.get_node("Settings")
	if host and not did.has("films"):   # the host's counter decides: the second film of each act
		did["films"] = true
		S.films = {1: 1, 3: 1}
	if S.act == 2 and seen != "party" and net.local() != null and net.local().frozen:   # the intro: any key
		if int(total * 2.0) != int((total - dt) * 2.0): key()
	var now := _phase()
	if now != seen and now != "":
		seen = now
		t = 0.0
		print("probe phase ", seen, " at %.1f" % total)
	t += dt
	match seen:
		"film 1", "film 3":
			if not host and once("own key", 0.5): key()
			if once("still", 1.8): check(root.find_child("Film", true, false) != null, "%s: still on after the client's key" % seen)
			if host and once("skip", 2.2): key()
		"act 1":
			if host and once("end", 2.0): get_first_node_in_group("acts").end()
		"party":
			var p := get_first_node_in_group("party")
			if once("statue", 2.0): load("res://scripts/acts/trophies.gd")._find().award(["guanyin" if host else "saint"])
			if host and once("deed", 3.0):
				for f: Node in net.players():
					if not net.is_local(f):
						net.as_player(f, func() -> void:
							for i in 3: p.event("served"))
			if host and once("end", 4.0):
				net.state(net.local()).drunk = 66.0
				if part == "win":
					p.survived = true
					p.lost_by = "survived"
				p.get_node("ending").show_ending("SURVIVED" if part == "win" else "WACK")
		"act 3":
			var acts := get_first_node_in_group("acts")
			var me: Node3D = net.local()
			if not host:
				if once("near", 1.5): me.global_position = acts.haul.pieces[901].node.global_position + Vector3(-1.3, 0, 0)
				if once("take", 2.5):
					for id: int in net.mirror._nodes:
						var h: Variant = net.mirror._nodes[id]
						if is_instance_valid(h) and h is Area3D and str(h.hint).begins_with("Carry: ") and h.global_position.distance_to(me.global_position) < 2.5:
							h.interact()
							break
				if once("led", 3.5): check(acts.haul.carrying != 0, "client carries %d when the landlord comes" % acts.haul.carrying)
			if host and once("end", 4.5):
				for p: Node in net.players():
					net.state(p).drunk = 60.0 if net.is_local(p) else 20.0
				acts.end()
		"marc":
			if not host and once("own key", 0.8): key()
			if once("still", 1.8):
				var m: Node = get_first_node_in_group("acts").get_node("Marc")
				check(m._on, "marc still on after the client's key")
				check(root.get_camera_3d() != net.local().cam and net.local().frozen, "marc's camera, player held")
				check(get_first_node_in_group("acts").haul.carries.is_empty() and net.local().held == null, "hands empty")
				same("marc", "%s %s %s" % [m.finds.map(func(f: Dictionary) -> String: return "%s +%d" % [f.text, f.add]), m._said, m.evicted])
			if host and once("skip", 2.5): key()
			if host and once("cut", 4.5): key()
		"score":
			if not host and once("own key", 0.5): key()
			if not host and once("own key 2", 3.5): key()
			if once("still", 4.0):
				check(root.find_child("Chat", true, false) == null, "score still up after the client's keys")
				check(net.local().frozen, "player held")
				var new_: Array = root.get_node("Settings").night.get("statues", [])
				check(new_ == ["guanyin" if host else "saint"], "own new statue of act 2: %s" % [new_])
			if host and t > 5.0 and once("on %d" % int(t), 5.0): key()
		"chat":
			did["chat"] = true
			if once("there", 0.8):
				var c: Node = root.find_child("Chat", true, false)
				check(c != null, "team chat is up")
		"lobby":
			if once("done", 1.5):
				check(current_scene.page == "lobby" or current_scene.get("together") != null, "in the lobby")
				print("finale %s done" % part)
				return true
	return total > 100.0

func same(what: String, v: Variant) -> void:
	print("same %s: %s" % [what, v])
