# Act "after": the clean-up before the landlord (see acts.gd). The furniture goes back (haul), the mess is mess.gd,
# two flatmates help with the mess (never the furniture), crew.gd brings the small living room things back. The DJ set is gone.
# Every row of the list names where the nearest thing left for it is.
# Every bit done takes its share off danger and stress. Early end: everything done, or ring the landlord at the front door.
# Co-op: rules and helpers on the host; a client only builds what is seen (no DJ gear, the decor hidden).
extends Node

const Mess = preload("res://scripts/acts/mess.gd")
const Rooms = preload("res://scripts/rooms.gd")
const DjSetup = preload("res://scripts/acts/dj_setup.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const CREW := "res://scripts/acts/crew.gd"
const MARC := "res://scripts/acts/marc.gd"
const SCORE := "res://scripts/acts/score_screen.gd"
const TABLES := [430, 431]
const WEIGHT := {"furniture": 0.35, "tables": 0.1, "bottles": 0.2, "puke": 0.15, "trash": 0.1, "windows": 0.1}
const TEXT := {"furniture": "Furniture back", "tables": "Game tables back", "bottles": "Bottles", "puke": "Puddles to mop", "trash": "Trash bags out", "windows": "Open windows"}
const KIND := {"bottles": "bottle", "puke": "puke", "trash": "trash", "windows": "window"}
const HELPERS := 2
const WORK := 4.0      # s a flatmate takes for one bit, once there
const REST := 4.0      # ... and before the next
const GIVE_UP := 70.0  # s on the way

var acts: Node
var mess: Node
var _moved := {}       # "furniture" / "tables" -> {id: true}: pieces that are or were out of place
var _start := 0.0       # danger as the night left it
var _stress := {}       # peer id -> stress as the night left it
var _rang: Node         # who rang once
var _helpers: Array = []
var _crew: Node
var _door: Area3D
var _sure := 0.0       # s the second ring still counts
var _all := -1.0       # everything is done: s until the landlord comes
var _over := false

func setup(a: Node) -> void:
	acts = a
	_no_dj_set()   # in this very frame
	_start = a.main.get_node("Party").danger
	for p: Node in Net.players():
		_stress[Net.id_of(p)] = Net.state(p).stress
	_moved = {"furniture": {}, "tables": {}}
	mess = Mess.new()
	mess.name = "Mess"
	add_child(mess)
	mess.setup(a)
	mess.changed.connect(func() -> void: acts.changed.emit())
	acts.changed.connect(_apply)
	_counts()
	if ResourceLoader.exists(CREW):
		_crew = load(CREW).new()
		_crew.name = "Crew"
		add_child(_crew)
		_crew.setup(a, true, a.left * 0.6)
	if Net.client():
		return
	for i in HELPERS:
		_helpers.append({"who": "", "bit": {}, "state": "rest", "t": 4.0 + i * 3.0})
	_front_door()
	await mess.build()
	Net.flash(null, "Done early? Ring the landlord at the front door.", 7.0)

# The DJs took their things home: gear, DJs, light show and music as act 1 finds them (dj_setup.gd), and nothing is built.
func _no_dj_set() -> void:
	var dj := DjSetup.new()
	dj.name = "DjSetup"
	add_child(dj)
	dj.setup(acts)
	dj.set_process(false)
	for n: Node3D in dj._all:
		n.remove_from_group("nav_src")   # no obstacle for anybody
	if not Net.client():   # a client has no walking map
		acts.rebake()

func _front_door() -> void:
	var at := Rooms.centre("0:Entrance") + Vector3(0, 1.0, 0)
	for d: Node in get_tree().get_nodes_in_group("house_doors"):
		if "0:Entrance" in d.rooms and "" in d.rooms:
			at = d.centre
	var home := Node3D.new()
	home.name = "Ring"
	acts.main.add_child(home)
	home.global_position = at
	_door = Hotspot.make(home, Vector3(1.0, 1.9, 1.0), Vector3.ZERO, _ring, "Ring the landlord: ready for inspection")

func _ring() -> void:
	if Net.running and not acts.haul.carries.is_empty():
		Net.flash(Net.who(), "Somebody is still carrying something", 2.0)
		return
	if _sure > 0.0 and _rang == Net.who():
		acts.end()
		return
	_rang = Net.who()
	_sure = 5.0
	Net.flash(Net.who(), "Click again and the landlord comes now", 4.0)

# ---------- what there is to do ----------

func _out_of_place() -> Array:
	return acts.haul.pieces.values().filter(func(p: Dictionary) -> bool: return not p.done)

# id -> [done, of]
func _counts() -> Dictionary:
	for p: Dictionary in _out_of_place():
		_moved["tables" if p.id in TABLES else "furniture"][p.id] = true
	var out := {}
	for id: String in WEIGHT:
		if _moved.has(id):
			var open: int = (_moved[id] as Dictionary).keys().filter(func(i: int) -> bool: return not acts.haul.pieces[i].done).size()
			out[id] = [_moved[id].size() - open, _moved[id].size()]
		else:
			var of: int = mess.bits.filter(func(b: Dictionary) -> bool: return b.kind == KIND[id]).size()
			out[id] = [of - mess.left(KIND[id]).size(), of]
	return out

# Where the things of row `id` that are left lie (the carried piece only when there is no other).
func _left_at(id: String) -> Array:
	if not _moved.has(id):
		return mess.left(KIND[id]).map(func(b: Dictionary) -> Vector3:
			return (b.node.at as Vector3) + Vector3(0, 0.3, 0) if b.kind == "window" else b.at)   # (b.at of a window is in the wall)
	var open: Array = _out_of_place().filter(func(p: Dictionary) -> bool: return _moved[id].has(p.id))
	if open.size() > 1:
		open = open.filter(func(p: Dictionary) -> bool: return not acts.haul.in_hands(p.id))
	return open.map(func(p: Dictionary) -> Vector3: return (p.node as Node3D).global_position + Vector3(0, 0.3, 0))

# "Bathroom, ground floor" of the nearest of them to the player, "" = nothing left. Another floor counts as far.
func _nearest(id: String) -> String:
	var from: Vector3 = Net.who().global_position
	var best := Vector3.INF
	var near := INF
	for at: Vector3 in _left_at(id):
		var d := ((at - from) * Vector3(1, 4, 1)).length_squared()
		if d < near:
			near = d
			best = at
	return "" if best == Vector3.INF else Rooms.words_for(best)

func todo() -> Array:
	var c := _counts()
	var out := []
	for id: String in c:
		if c[id][1] > 0:
			var where := _nearest(id) if c[id][0] < c[id][1] else ""
			out.append({"id": id, "text": TEXT[id] if where == "" else "%s: %s" % [TEXT[id], where], "n": c[id][0], "of": c[id][1]})
	return out

func done() -> float:
	var c := _counts()
	var sum := 0.0
	var of := 0.0
	for id: String in c:
		if c[id][1] > 0:
			sum += float(WEIGHT[id]) * float(c[id][0]) / float(c[id][1])
			of += float(WEIGHT[id])
	return sum / of if of > 0.0 else 0.0

func _apply() -> void:
	if _over or not mess.built:
		return
	var k := lerpf(1.0, acts.LEFT, done())
	var party: Node = acts.main.get_node("Party")
	party.danger = _start * k
	for p: Node in Net.players():
		Net.state(p).stress = float(_stress.get(Net.id_of(p), 0.0)) * k
	if done() > 0.999 and _all < 0.0:
		_all = 4.0
		Net.flash(null, "All clean. The landlord is on his way.", 4.0)
	elif done() <= 0.999:
		_all = -1.0

# What the landlord finds.
func left_over() -> Dictionary:
	var spots := []
	var pieces := _out_of_place()
	for p: Dictionary in pieces:
		var at: Vector3 = (p.node as Node3D).global_position
		spots.append({"kind": "piece", "at": at, "text": "%s: %s" % [p.name, Rooms.words_for(at + Vector3(0, 0.3, 0))]})
	var names := {"bottle": "A bottle", "puke": "Puke", "trash": "A trash bag", "window": "Smoke"}
	for kind: String in names:
		for b: Dictionary in mess.left(kind):
			spots.append({"kind": "smoke" if kind == "window" else kind, "at": b.at, "text": "%s: %s" % [names[kind], Rooms.words_for(b.at)]})
			if kind == "window":   # (the point is in the wall)
				spots[-1].text = "Smoke: " + Rooms.words_for(b.node.at + Vector3(0, 0.3, 0))
	return {"bottles": mess.left("bottle").size(), "pieces": pieces.size(), "puke": not mess.left("puke").is_empty(),
		"smoke": not mess.left("window").is_empty(), "trash": not mess.left("trash").is_empty(), "spots": spots}

# ---------- the flatmates ----------

func _fm() -> Node:
	return acts.main.get_node("Crowd").flatmates

func _process(dt: float) -> void:
	_sure = maxf(_sure - dt, 0.0)
	if _over or not acts.running or mess == null or not mess.built:
		return
	if _all > 0.0:
		_all -= dt
		if _all <= 0.0:
			acts.end()
			return
	if _fm() == null:
		return
	for h: Dictionary in _helpers:
		h.t = float(h.t) - dt
		match str(h.state):
			"rest":
				if h.t <= 0.0:
					_next(h)
			"walk", "out":
				if h.t <= 0.0:
					_release(h)
			"work":
				if h.t <= 0.0:
					_worked(h)

# Free for a flatmate: nobody's, not done, not in the player's hands.
func _free_bit(from: Vector3) -> Dictionary:
	var best := {}
	var d := INF
	for b: Dictionary in mess.bits:
		if b.done or b.get("skip", false) or _helpers.any(func(h: Dictionary) -> bool: return is_same(h.bit, b)) \
				or (b.kind == "trash" and (not is_instance_valid(b.node) or mess.held(b.node))):
			continue
		var dist := from.distance_to(b.at) * randf_range(0.6, 1.4)
		if dist < d:
			d = dist
			best = b
	return best

func _next(h: Dictionary) -> void:
	var fm := _fm()
	h.t = 2.0
	var free: Array = fm.everybody().filter(func(n: String) -> bool: return not fm.busy(n) and not acts.is_busy(n))
	if free.is_empty():
		return
	var who: String = free.pick_random()
	var b := _free_bit(fm.character(who).global_position)
	if b.is_empty():
		return
	var at: Vector3 = b.node.at if b.kind == "window" else b.at
	h.merge({"who": who, "bit": b, "state": "walk", "t": GIVE_UP}, true)
	acts._busy[who] = true
	if not fm.station(who, at, b.at, _arrived.bind(h, b, "walk", "work")):
		b["skip"] = true
		_release(h)

func _arrived(ok: bool, h: Dictionary, b: Dictionary, from: String, to: String) -> void:
	if _over or not is_same(h.bit, b) or h.state != from:
		return
	if not ok:
		b["skip"] = true
		_release(h)
	elif to == "work":
		h.merge({"state": "work", "t": WORK}, true)
	else:
		mess.do_bit(b)
		_release(h)

func _worked(h: Dictionary) -> void:
	var b: Dictionary = h.bit
	var fm := _fm()
	if b.done or (b.kind == "trash" and (not is_instance_valid(b.node) or mess.held(b.node))):
		_release(h)
		return
	if b.kind != "trash":
		if b.kind != "window" or b.node.can_open():
			mess.do_bit(b)
		else:
			b["skip"] = true
		_release(h)
		return
	# the bag goes to the bin in their hand
	var who: String = h.who
	b.node.visible = false
	_spots_of(b.node, false)
	fm.unstation(who)
	h.merge({"state": "out", "t": GIVE_UP}, true)
	if fm.station(who, mess.bin.global_position, mess.bin.global_position, _arrived.bind(h, b, "out", "bin")):
		fm._carry(fm.character(who), "trash_bag_full")
	else:
		b["skip"] = true
		_release(h)

func _spots_of(n: Node3D, on: bool) -> void:
	var s := n.get_node_or_null("Hotspot") as Area3D
	if s != null:
		s.collision_layer = Hotspot.LAYER if on else 0

func _release(h: Dictionary) -> void:
	var who: String = h.who
	var b: Dictionary = h.bit
	if who != "":
		var fm := _fm()
		if h.state == "out":
			fm._carry(fm.character(who), "")
		fm.unstation(who)
		acts._busy.erase(who)
	if h.state == "out" and not b.done and is_instance_valid(b.node):   # the bag is where it was
		b.node.visible = true
		_spots_of(b.node, true)
	h.merge({"who": "", "bit": {}, "state": "rest", "t": REST}, true)

# ---------- the end ----------

func finish() -> void:
	acts.haul.put_all()
	_over = true
	for h: Dictionary in _helpers:
		_release(h)
	if _crew != null:
		_crew.finish()
	if _door != null and is_instance_valid(_door):
		_door.collision_layer = 0
	var found := left_over()
	print("act 3 over, done ", done(), " left ", found.spots.size())
	var evicted := false
	if ResourceLoader.exists(MARC):
		evicted = await load(MARC).inspect(acts, found)
	if ResourceLoader.exists(SCORE):
		load(SCORE).new().show(acts, evicted)
