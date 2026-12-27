# Three acts together: host and client run this script (tasks/coop/acts.sh). --part=carry (act 1), change (act 1 -> 2 -> 3), leave (the
# friend goes while they lead a piece). Both print "same" lines; acts.sh compares them.
extends SceneTree
const START := 1.0
var net: Node
var acts: Node
var part := ""
var host := false
var t := 0.0
var step := 0
var n := 0

func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
		if a.begins_with("--host"): host = true

func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok " if ok else "BAD", what])

func places() -> String:
	var out := []
	for id: int in acts.haul.pieces:
		var p: Dictionary = acts.haul.pieces[id]
		var at: Vector3 = (p.node as Node3D).global_position
		out.append("%d %.1f %.1f %.1f %s %s" % [id, at.x + 0.001, at.y + 0.001, at.z + 0.001, p.room, p.done])
	return ", ".join(out)

func same(what: String, v: Variant) -> void:
	print("same %s: %s" % [what, v])

func spot(hint: String, near: Vector3) -> Node:   # the click box a client sees there
	var best: Node = null
	for id: int in net.mirror._nodes:
		var h: Variant = net.mirror._nodes[id]
		if is_instance_valid(h) and h is Area3D and str(h.hint).begins_with(hint) and (best == null or h.global_position.distance_to(near) < best.global_position.distance_to(near)):
			best = h
	return best

func _physics_process(dt: float) -> bool:
	net = root.get_node_or_null("Net")
	if net == null or not net.going or net.local() == null:
		return false
	var now: Node = get_first_node_in_group("acts")
	var S: Node = root.get_node("Settings")
	if part == "change" and S.act == 2:
		return _party(dt)
	if now == null:
		return false
	if now != acts:
		acts = now
		t = 0.0
		step = 0
		acts.haul.refused.connect(func(why: String) -> void: print("probe refused: ", why, " at %.1f" % t))
	t += dt
	match part:
		"carry": return _carry()
		"change": return _change()
		"leave": return _leave()
	return true

func at(id: int) -> Vector3:
	return acts.haul.pieces[id].node.global_position

func go(from: Vector3, to: Vector3, a: float, b: float) -> void:   # walks from .. to between the times a and b
	if t >= a and t <= b + 0.05:
		net.local().global_position = from.lerp(to, clampf((t - a) / (b - a), 0.0, 1.0))
		net.local().velocity = Vector3.ZERO

func once(when: float) -> bool:
	if t >= when and step < int(when * 10.0):
		step = int(when * 10.0)
		return true
	return false

func _carry() -> bool:
	var me: CharacterBody3D = net.local()
	var h: Node = acts.haul
	var a := Vector3(14.3, 6.0, 11.3)
	var b := Vector3(10.1, 6.0, 9.5)
	if host:
		go(a, a, 0.2, 2.4)
		if once(1.5): h._grab(900)
		if once(1.7): check(h.carrying == 900, "host leads the long sofa, flatmate %s" % h.helper)
		go(a, Vector3(13.2, 6, 9.5), 2.5, 4.0)
		go(Vector3(13.2, 6, 9.5), b, 4.1, 6.5)
		if once(4.4): check(h.carries[1].friend != 0 and h.helper == "", "friend took the other end")
		if once(5.6): check(h.carries[1].friend == 0 and h.helper != "", "friend let go, flatmate %s" % h.helper)
		if once(7.0): check(h.put(), "host puts it down")
		if once(8.5): h._grab(905)   # both the same chair
		if once(9.0): me.global_position = Vector3(13.5, 6, 10.0); me.rotation.y = 0.0
		if once(9.5):
			check(h.carries.size() == 1, "one of two has the chair: %s" % [h.carries.keys()])
			for id: int in h.carries.keys(): net.as_player(net.player(id), h.put)
		if once(12.0): check(h.carries.size() == 1 and not h.carries.has(1) and h.pieces[h.carries.values()[0].id].heavy, "friend leads %s" % [h.carries])
		if once(16.5): h.set_locked("0:Room 1", true)
	else:
		if once(1.0): me.global_position = Vector3(12.0, 6.0, 13.0)
		if once(2.8):
			var s := spot("Take the other end", at(900))
			check(s != null, "client sees the far end")
			if s != null: me.global_position = s.global_position - Vector3(0, 0.8, 0)
		if once(3.4):
			var s := spot("Take the other end", at(900))
			if s != null: s.interact()
		if once(4.2):
			check(me.has_meta("led") and me.held != null, "client is led")
			same_far = me.global_position
		if once(5.2):
			check(me.global_position.distance_to(same_far) > 0.6 and me.global_position.distance_to(at(900)) < 2.6, "client came along %.2f m, %.2f from the sofa" % [me.global_position.distance_to(same_far), me.global_position.distance_to(at(900))])
			net.ask("Haul", "net_want")
		if once(5.6): check(not me.has_meta("led") and me.held == null and not me.pinned, "client is free again")
		if once(8.0):
			chair = spot("Carry: ", at(905))
			me.global_position = at(905) + Vector3(-0.8, 0, 0)
		if once(8.5) and is_instance_valid(chair): chair.interact()
		if once(10.5):
			var id: int = 901
			me.global_position = at(id) + Vector3(-1.3, 0, 0)
		if once(11.2):
			var s := spot("Carry: ", at(901))
			check(s != null, "client sees the short sofa")
			if s != null: s.interact()
		go(at(901) + Vector3(-1.3, 0, 0) if n == 0 else start, Vector3(10.0, 6.0, 13.1), 12.0, 15.0)
		if once(11.9): start = me.global_position; n = 1
		if once(15.4): net.ask("Haul", "net_want")
	if once(18.0):
		same("places", places())
		same("locked", h.locked("0:Room 1"))
		same("in hands", h.carries.size())
		check(me.held == null, "hands free")
		if not host:
			check(acts.todo().size() == 5, "client has the list: %s" % [acts.todo().map(func(d: Dictionary) -> String: return "%s %d/%d" % [d.id, d.n, d.of])])
	return t > 19.0

var chair: Node = null
var same_far := Vector3.ZERO
var start := Vector3.ZERO

func _change() -> bool:
	if acts.act == 1:
		if host and once(1.5): acts.haul.place(904, Transform3D(Basis.IDENTITY, Vector3(8, 6, 9)))
		if host and once(2.5):
			same("places 1", places())
			for p: Node in net.players(): net.state(p).drunk = 40.0 if net.is_local(p) else 20.0
			acts.end()
		elif not host and once(2.0): same("places 1", places())
		return false
	if once(1.5):
		same("places 3", places())
		var s: Object = net.state()
		check(absf(s.drunk - (70.0 if host else 30.0)) < 3.0, "own drunk level came along: %.1f" % s.drunk)
		check(absf(acts.main.get_node("Party").danger - 50.0) < 4.0, "danger %.1f" % acts.main.get_node("Party").danger)
		check(absf(acts.left - 238.0) < 5.0, "clock %.1f" % acts.left)
	return t > 3.0

var party_t := 0.0
func _party(dt: float) -> bool:
	if get_first_node_in_group("party") == null or get_first_node_in_group("party").stage == "intro":
		return false
	party_t += dt
	if party_t > 1.0 and n == 0:
		n = 1
		var s: Object = net.state()
		check(absf(s.drunk - (40.0 if host else 20.0)) < 3.0, "act 2, own drunk level %.1f" % s.drunk)
		same("act 2 furniture", root.get_node("Settings").night.get("places", {}).size())
	if host and party_t > 2.0 and n == 1:
		n = 2
		var party: Node = get_first_node_in_group("party")
		for p: Node in net.players(): net.state(p).drunk = 70.0 if net.is_local(p) else 30.0
		party.danger = 50.0
		var A: Script = load("res://scripts/acts/acts.gd")
		A.collect(current_scene)
		A.next(self, 3)
	return false

func _leave() -> bool:
	var h: Node = acts.haul
	if host:
		if once(1.0): same_far = at(901)
		if once(4.0): check(h.carries.size() == 1, "friend leads")
		if once(8.0):
			check(h.carries.is_empty() and at(901).distance_to(same_far) < 0.02 and net.players().size() == 1, "friend gone, the sofa is back")
			check(h._spots[901].collision_layer != 0, "it can be taken again")
			return true
	else:
		if once(1.0): net.local().global_position = at(901) + Vector3(-1.3, 0, 0)
		if once(2.0): spot("Carry: ", at(901)).interact()
		go(Vector3(13.6, 6, 12.8), Vector3(10, 6, 10), 3.0, 5.0)
		if once(5.2):
			net.leave()
			return true
	return false
