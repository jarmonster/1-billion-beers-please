# The tasks of acts 1 and 3 for two: host and client run this script (tasks/coop/acts_tasks.sh). Act 1: the client brings a
# bar crate, DJ gear and decor. Act 3 (the host jumps there): both mop, the client throws a bag, opens a window, collects
# bottles, rings. Both print "same" lines; the .sh compares them.
extends SceneTree
var net: Node
var acts: Node
var host := false
var t := 0.0
var step := {}
var start_stress := 0.0
var target: Node = null
var mine := Vector3.ZERO
var had := 0

func _initialize() -> void:
	host = Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--host"))

func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok " if ok else "BAD", what])

func same(what: String, v: Variant) -> void:
	print("same %s: %s" % [what, v])

func once(when: float) -> bool:
	if t >= when and not step.has(when):
		step[when] = true
		return true
	return false

func spot(hint: String, near: Vector3) -> Node:   # the click box a client sees there
	var best: Node = null
	for id: int in net.mirror._nodes:
		var h: Variant = net.mirror._nodes[id]
		if is_instance_valid(h) and h is Area3D and str(h.hint).begins_with(hint) and (best == null or h.global_position.distance_to(near) < best.global_position.distance_to(near)):
			best = h
	return best

func go(s: Node, what: String, drop: float) -> void:
	check(s != null, "client sees: " + what)
	if s != null:
		target = s
		net.local().global_position = s.global_position + Vector3(0.6, -drop, 0)
		net.local().velocity = Vector3.ZERO

func use() -> void:
	if is_instance_valid(target):
		target.interact()

func button(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = down
	Input.parse_input_event(e)

func visible_of(nodes: Array) -> String:
	return "".join(nodes.map(func(n: Node3D) -> String: return "1" if n.visible else "0"))

func places() -> String:
	var out := []
	for id: int in acts.haul.pieces:
		var p: Dictionary = acts.haul.pieces[id]
		var at: Vector3 = (p.node as Node3D).global_position
		out.append("%d %.1f %.1f %.1f %s %s" % [id, at.x + 0.001, at.y + 0.001, at.z + 0.001, p.room, p.done])
	return ", ".join(out)

func list() -> Array:
	return acts.todo().map(func(d: Dictionary) -> String: return "%s %d/%d" % [d.text, d.n, d.of])

func _physics_process(dt: float) -> bool:
	net = root.get_node_or_null("Net")
	if net == null or not net.going or net.local() == null:
		return false
	var now: Node = get_first_node_in_group("acts")
	if now == null:
		return false
	if now != acts:
		acts = now
		t = 0.0
		step = {}
	t += dt
	return _before() if acts.act == 1 else _after()

func _before() -> bool:
	var me: CharacterBody3D = net.local()
	var part: Node = acts.part
	if host:
		if once(1.0):
			for i in 3: part.dj._stand(part.dj.gear.pop_front())
			part._offer_chair()
			check(part._chairs == 1, "a flatmate goes for a chair")
		if once(5.5): check(part._missing().size() == 1, "the crate is on the bar: %s missing" % [part._missing()])
		if once(9.0): part.crew.finish()
	else:
		if once(1.5): go(spot("Take a crate of beer", me.global_position), "beer shelf", 0.9)
		if once(2.5): use()
		if once(3.5):
			check(me.held != null, "client has the crate")
			go(spot("Restock the bar", me.global_position), "bar counter", 0.5)
		if once(4.5): use()
		if once(5.5): check(me.held == null, "client put it on the bar")
	if once(11.0):
		same("gear 1", visible_of(part.dj._all))
		same("decor 1", visible_of(acts.crew().values()))
		same("places 1", places())
		same("list 1", list())
		check(visible_of(part.dj._all).count("1") == 3, "three pieces of DJ gear stand")
	if host and once(12.5):
		var own := {}
		for p: Node in net.players():
			own[net.id_of(p)] = {"drunk": 20.0, "stress": 40.0 if net.is_local(p) else 20.0, "aura": 0.0}
		root.get_node("Settings").night = {"places": acts.haul.where(), "late": [], "done": 0.5, "own": own,
			"party": {"fun": 70.0, "drunk": 60.0, "danger": 80.0, "stress": 40.0, "aura": 0.0}}
		net.next_act(3)
	return false

func _smoky() -> Node3D:
	for key: String in ["2:Living room", "1:Room 5", "0:Kitchen"]:
		for w: Node in get_nodes_in_group("windows"):
			if w.key == key and not w.open and w.can_open():
				return w
	return null

func _after() -> bool:
	var me: CharacterBody3D = net.local()
	var part: Node = acts.part
	var mess: Node = part.mess
	if once(0.8):
		start_stress = net.state().stress
		check(absf(start_stress - (40.0 if host else 20.0)) < 0.5, "own stress came along: %.1f" % start_stress)
	if host:
		if once(1.0):
			check(mess.built and mess.left("puke").size() >= 2, "mess built, %d puddles" % mess.left("puke").size())
			part._helpers.clear()
		if once(4.8): check(mess._mops.is_empty() and mess.left("puke").size() >= 2, "friend let go, mopping stopped")
		if once(5.0):
			var b: Array = mess.left("puke")
			b.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.at.x < y.at.x)
			had = b.size()
			me.global_position = b.back().at + Vector3(0.6, 0.05, 0)
			button(true)
		if once(5.6): mess._start_mop(mess.left("puke").reduce(func(x: Dictionary, y: Dictionary) -> Dictionary: return x if x.at.x > y.at.x else y))
		if once(6.6): check(mess._mops.size() == 2, "two mop at once: %d" % mess._mops.size())
		if once(9.0):
			check(mess.left("puke").size() == had - 2, "both puddles gone (%d left)" % mess.left("puke").size())
			button(false)
			had = mess.left("trash").size()
		if once(13.0): check(mess.left("trash").size() == had - 1, "the friend's bag is in the bin")
		if once(15.5):
			part._ring()
			check(acts.running and part._rang == me, "one ring each does not call the landlord")
		if once(16.0): part._crew.finish()
	else:
		var left_most := func() -> Node:
			var best: Node = spot("Mop it up", Vector3(-100, 0, 0))
			for id: int in net.mirror._nodes:
				var h: Variant = net.mirror._nodes[id]
				if is_instance_valid(h) and h is Area3D and h.hint.begins_with("Mop") and h.global_position.x < best.global_position.x:
					best = h
			return best
		if once(2.5): go(left_most.call(), "puddle", 0.1)
		if once(3.2): button(true)
		if once(3.4): use()
		if once(4.2): button(false)
		if once(5.2):
			go(left_most.call(), "puddle again", 0.1)
			button(true)
		if once(5.6): use()
		if once(9.0):
			button(false)
			go(spot("Pick up the trash bag", me.global_position), "trash bag", 0.3)
		if once(10.0): use()
		if once(11.0):
			check(me.held != null, "client has the bag")
			go(spot("Wheelie bin", me.global_position), "wheelie bin", 0.5)
		if once(12.0): use()
		if once(13.0):
			check(me.held == null, "client threw it in")
			var w := _smoky()
			go(spot("Open the window", w._spot.global_position), "window", 1.0)
			mine = w.global_position
		if once(13.6): use()
		if once(14.2):
			var w: Array = get_nodes_in_group("windows").filter(func(n: Node3D) -> bool: return n.global_position.distance_to(mine) < 0.01)
			check(w[0].open, "window open for the client")
			go(spot("Collect the empties", me.global_position), "bottles", 0.1)
		if once(14.8): use()
		if once(15.2): go(spot("Ring the landlord", me.global_position), "front door", 1.0)
		if once(15.4): use()
	if once(17.0):
		me.global_position = Vector3(14.3, 6.05, 11.3)
		me.velocity = Vector3.ZERO
	if once(19.0):
		same("gear 3", visible_of(part.get_node("DjSetup")._all))
		same("decor 3", visible_of(acts.crew().values()))
		same("places 3", places())
		same("list 3", list())
		same("haze", mess._haze.keys().map(func(k: String) -> String: return "%s %.2f" % [k, mess._haze[k].albedo_color.a]))
		same("open windows", get_nodes_in_group("windows").filter(func(n: Node) -> bool: return n.open).size())
		var spots := {"Collect the empties": 0, "Mop it up": 0}
		var seen: Array = get_nodes_in_group("hotspots")
		if not host:
			seen = net.mirror._nodes.values().filter(func(h: Variant) -> bool: return is_instance_valid(h) and h is Area3D)
		for h: Area3D in seen:
			for k: String in spots:
				if h.collision_layer != 0 and h.hint.begins_with(k): spots[k] += 1
		same("click boxes", spots)
		var k: float = net.state().stress / start_stress
		check(k < 0.95, "own stress went down to %.2f of the start" % k)
		same("stress share", "%.2f" % k)
		check(acts.running, "act 3 still runs")
	return t > 20.0
