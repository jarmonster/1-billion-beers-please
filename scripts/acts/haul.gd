# Moving the furniture (acts 1 and 3; node "Haul" under "Acts"). Knows every piece, where it belongs, which room it is in, how full
# the flatmates' rooms are, and locks a room that is 100 % full. Big pieces: a flatmate takes the other end (pair_carry.gd).
#   pieces: id -> {"id", "type", "name", "units" (% of a room), "heavy", "node", "goal": {"level", "pos", "rot_y"} or {} (= any flatmate's
#           room), "room": room key, "done": bool}
#   fill(key) 0..100+, stored(key) -> [ids], is_store(key), locked(key), set_locked(key, on), carrying -> id or 0, where() = save()
extends Node3D

signal grabbed(id: int)
signal put_down(id: int)          # it stands, `room` and `done` are up to date
signal room_full(key: String)     # 100 %: the door has just locked itself
signal door_locked(key: String, on: bool)
signal refused(why: String)

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const PairCarry = preload("res://scripts/acts/pair_carry.gd")
const UNITS := {"sofa_a": 50, "sofa_b": 30, "tv_board": 20, "living_chair": 10}
const TABLES := [430, 431]        # beer pong, rage cage (data/furniture.json)
const SNAP := 1.6                 # m from its place: it goes exactly there
const FAR := 4.0                  # a flatmate further away than this turns up behind the player
const STUCK := 4.0                # s until flatmates who do not find out of a full room are fetched

var acts: Node
var pieces := {}
var carrying := 0
var helper := ""                  # who carries with the player
var _pair: Node3D = null
var _doors := {}                  # room key -> [doors]
var _spots := {}                  # id -> click box
var _wait := {}                   # full rooms that lock once everybody is out -> s since no player is in there
var _put_t := 0.0

func setup(a: Node, goals: Dictionary) -> void:
	acts = a
	var house: Node = a.main.get_node("House")
	for id: int in goals:
		var n: Node3D = house.furniture.get(id)
		if n == null:
			continue
		var type: String = n.get_meta("type")
		var kind := type.rstrip("0123456789")
		pieces[id] = {"id": id, "type": type, "name": Catalog.items()[type].name, "units": int(UNITS.get(kind, 100)), "heavy": kind != "living_chair",
			"node": n, "goal": goals[id], "room": Rooms.room_at(n.global_position + Vector3(0, 0.3, 0)), "done": false}
		_spot(id)
		_judge(id)
		_cups(id)
	for d: Node in get_tree().get_nodes_in_group("house_doors"):
		for key: String in d.rooms:
			if key in Rooms.LOCKED:
				_doors[key] = _doors.get(key, []) + [d]
	for key: String in _doors:
		for d: Node3D in _doors[key]:
			var w: float = absf(d.to_local(d.centre).x) * 2.0
			var s := Hotspot.make(d, Vector3(0.5, 0.5, 0.34), Vector3(w - 0.25, 1.05, 0), _use_door.bind(key), "Lock " + Rooms.shown(key))
			s.set_meta("glow", [])
			s.set_meta("room", key)

func _spot(id: int) -> void:
	var p: Dictionary = pieces[id]
	var s: Vector3 = Catalog.items()[p.type].size
	_spots[id] = Hotspot.make(p.node, s + Vector3(0.06, 0.06, 0.06), Vector3(0, s.y * 0.5, 0), _grab.bind(id), "Carry: " + str(p.name))

# ---------- rooms ----------

func is_store(key: String) -> bool:
	return key in Rooms.LOCKED and key != "0:Kitchen"

func stored(key: String) -> Array:
	return pieces.keys().filter(func(id: int) -> bool: return pieces[id].room == key and id != carrying and not id in TABLES)

func fill(key: String) -> int:
	var n := 0
	for id: int in stored(key):
		n += int(pieces[id].units)
	return n

func lockable() -> Array:
	return _doors.keys()

func locked(key: String) -> bool:
	return _doors.has(key) and bool(_doors[key][0].locked)

func set_locked(key: String, on: bool) -> void:
	if not _doors.has(key) or locked(key) == on:
		return
	for d: Node in _doors[key]:
		d.locked = on
	_wait.erase(key)
	for d: Node in _doors[key]:
		for s: Node in d.get_children():
			if s.has_meta("room"):
				s.set("hint", ("Unlock " if on else "Lock ") + Rooms.shown(key))
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_node("sound"):
		party.get_node("sound").sfx("lock", _doors[key][0].centre)
	door_locked.emit(key, on)

func _use_door(key: String) -> void:
	if carrying != 0:
		return
	if not locked(key) and inside(key):
		_no("Somebody is still in there")
		return
	set_locked(key, not locked(key))

# Flatmates shut in behind the furniture of a full room: there they are, outside its door.
func _fetch_out(key: String) -> void:
	var crowd: Node = acts.main.get_node("Crowd")
	var door: Vector3 = _doors[key][0].centre
	for n: String in crowd.flatmates._mates:
		var m: Dictionary = crowd.flatmates._mates[n]
		if n == helper or Rooms.room_at(m.c.global_position) != key:
			continue
		for i in 16:
			var q: Vector3 = crowd.closest(door + Vector3(1.5 + 0.4 * (i / 8), 0, 0).rotated(Vector3.UP, i * TAU / 8.0))
			if Rooms.room_at(q) != key and absf(q.y - door.y) < 1.5 and q.distance_to(door) > 1.2 and crowd.reachable(q):
				m.c.global_position = q
				m.c.reset_physics_interpolation()
				if not crowd.flatmates.busy(n):
					m.b.free_mind()
				break

func inside(key: String) -> bool:
	var door: Vector3 = _doors[key][0].centre
	for p: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("guests"):
		if Rooms.room_at(p.global_position) == key or p.global_position.distance_to(door) < 1.15:
			return true
	return false

# ---------- carrying ----------

func _no(why: String) -> void:
	Net.flash(Net.who(), why, 2.0)
	refused.emit(why)

func _grab(id: int) -> void:
	var pl: Node3D = Net.who()
	if carrying != 0 or pl == null or pl.get("held") != null or bool(pl.get("frozen")):
		if pl != null and pl.get("held") != null and carrying == 0:
			_no("Both hands are needed")
		return
	var p: Dictionary = pieces[id]
	carrying = id
	_put_t = 0.35
	for i: int in _spots:
		_spots[i].collision_layer = 0
	if p.heavy:
		_pair = PairCarry.new()
		acts.main.add_child(_pair)
		_pair.down.connect(func(_n: Node3D) -> void: _landed(id))
		_pair.start(p.node, pl, _call_mate(pl, p.node))
	else:
		pl.hold_two_handed(p.node, true)
	grabbed.emit(id)

# The nearest free flatmate, there at once: whoever is far away turns up behind the player's back.
func _call_mate(pl: Node3D, piece: Node3D) -> Node3D:
	var fm: Node = acts.main.get_node("Crowd").flatmates
	helper = ""
	if fm == null:
		return null
	var best := INF
	for n: String in fm._mates:
		var c: Node3D = fm._mates[n].c
		var d := c.global_position.distance_to(piece.global_position)
		if d < best and not fm.busy(n) and not acts.is_busy(n):
			best = d
			helper = n
	if helper == "":
		return null
	var m: Dictionary = fm._mates[helper]
	fm._empty_hands(m)
	m.station = true
	m.b.stop_moving()
	m.b.process_mode = Node.PROCESS_MODE_DISABLED
	if best > FAR:
		m.c.global_position = pl.global_position + pl.global_basis.z * 1.2
		m.c.reset_physics_interpolation()
	return m.c

func _free_mate() -> void:
	var fm: Node = acts.main.get_node("Crowd").flatmates
	if helper != "" and fm != null and fm._mates.has(helper):
		fm._mates[helper].b.process_mode = Node.PROCESS_MODE_INHERIT
		fm.unstation(helper)
	helper = ""

func _input(e: InputEvent) -> void:
	if carrying == 0 or _put_t > 0.0 or get_tree().paused or Settings.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Settings.hit(e, "drop") or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		put()

func _physics_process(dt: float) -> void:
	_put_t = maxf(_put_t - dt, 0.0)
	for key: String in _wait.keys():
		if fill(key) < 100:
			_wait.erase(key)
		elif not inside(key):
			set_locked(key, true)
			room_full.emit(key)
		elif get_tree().get_nodes_in_group("player").any(func(p: Node3D) -> bool: return Rooms.room_at(p.global_position) == key):
			_wait[key] = 0.0
		else:
			_wait[key] += dt
			if _wait[key] > STUCK:
				_wait[key] = 0.0
				_fetch_out(key)

# Puts down what is carried, where it is: true if it goes.
func put() -> bool:
	if carrying == 0:
		return false
	var id := carrying
	var p: Dictionary = pieces[id]
	var pl: Node3D = Net.who()
	var x: Transform3D
	if p.heavy:
		if not is_instance_valid(_pair) or _pair._putting:
			return false
		x = _pair.pose()
		x.origin.y = (_pair.at(_pair.HAND).y + _pair.at(_pair.HAND + _pair.long).y) * 0.5
	else:
		x = Transform3D(Basis(Vector3.UP, pl.global_rotation.y), pl.global_position - pl.global_basis.z * 0.75)
	x.basis = Basis(Vector3.UP, x.basis.get_euler().y)
	var goal: Dictionary = p.goal
	var key := Rooms.room_at(x.origin + Vector3(0, 0.3, 0))
	if not goal.is_empty() and _goal_xf(goal).origin.distance_to(x.origin) < SNAP:
		x = _goal_xf(goal)
	elif is_store(key) and not id in TABLES:
		if acts.act == 1 and fill(key) + int(p.units) > 100:
			_no("%s: only %d %% left" % [Rooms.shown(key), 100 - fill(key)])
			return false
		x = _free_place(p, key, x)
		if x.origin == Vector3.INF:
			_no("It does not fit in here")
			return false
	else:
		if p.heavy and not _pair.flat():
			_no("Not on the stairs")
			return false
		for d: Node3D in get_tree().get_nodes_in_group("house_doors"):
			if d.centre.distance_to(x.origin + Vector3(0, 1, 0)) < 1.1:
				_no("Not in the doorway")
				return false
		var y := L.base(L.level_at(x.origin.y + 0.3)) if key != "" else x.origin.y
		x.origin.y = y
		if _hits(p, x):
			_no("Not enough room here")
			return false
	if p.heavy:
		return _pair.put(x, true)
	var n: Node3D = pl.take()
	acts.main.get_node("House").add_child(n)
	n.global_transform = x
	_landed(id)
	return true

func _goal_xf(g: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(g.rot_y))), Vector3(g.pos[0], L.base(int(g.level)) + float(g.pos[1]), g.pos[2]))

func _hits(p: Dictionary, x: Transform3D) -> bool:
	var s: Vector3 = Catalog.items()[p.type].size
	var b := BoxShape3D.new()
	b.size = s - Vector3(0.06, 0.16, 0.06)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = b
	q.transform = x * Transform3D(Basis.IDENTITY, Vector3(0, s.y * 0.5 + 0.04, 0))
	q.collision_mask = 1
	q.exclude = get_tree().get_nodes_in_group("player").map(func(n: Node) -> RID: return n.get_rid())
	for c: Node in p.node.find_children("*", "CollisionObject3D", true, false):
		q.exclude = q.exclude + [c.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# A place in the room where it stands free: along a wall, near where it was put down, never in the way of the door.
func _free_place(p: Dictionary, key: String, x: Transform3D) -> Transform3D:
	var r: Array = Rooms.rect(key)
	var s: Vector3 = Catalog.items()[p.type].size
	var door: Vector3 = _doors[key][0].centre
	var best := Transform3D(Basis.IDENTITY, Vector3.INF)
	var bd := INF
	for q: int in 2:
		var hx := (s.x if q == 0 else s.z) * 0.5 + 0.1
		var hz := (s.z if q == 0 else s.x) * 0.5 + 0.1
		var cx := float(r[0]) + hx
		while cx <= float(r[2]) - hx:
			var cz := float(r[1]) + hz
			while cz <= float(r[3]) - hz:
				var at := Vector3(cx, L.base(Rooms.level_of(key)), cz)
				var gap := Vector2(maxf(absf(door.x - cx) - hx, 0.0), maxf(absf(door.z - cz) - hz, 0.0)).length()
				var wall := minf(minf(cx - hx - float(r[0]), float(r[2]) - cx - hx), minf(cz - hz - float(r[1]), float(r[3]) - cz - hz))
				var d := at.distance_to(x.origin) * 0.4 + wall * 4.0 + maxf(2.6 - gap, 0.0) * 2.0
				if d < bd and gap > 1.25:
					var t := Transform3D(Basis(Vector3.UP, PI * 0.5 * q), at)
					if not _hits(p, t):
						bd = d
						best = t
				cz += 0.25
			cx += 0.25
	return best

func _landed(id: int) -> void:
	carrying = 0
	_pair = null
	_free_mate()
	pieces[id].room = Rooms.room_at((pieces[id].node as Node3D).global_position + Vector3(0, 0.3, 0))
	_judge(id)
	for i: int in _spots:
		_spots[i].collision_layer = Hotspot.LAYER
	var key: String = pieces[id].room
	if acts.act == 1 and is_store(key) and fill(key) >= 100:
		_wait[key] = 0.0
	_cups(id)
	if id in TABLES:
		acts.rebake()
	put_down.emit(id)

# Cups stand on the game tables only where the party plays, not in the living room or the garage.
func _cups(id: int) -> void:
	if id in TABLES:
		for c: Node in pieces[id].node.find_children("Cup*", "", true, false):
			c.visible = pieces[id].done == (acts.act == 1)

func _judge(id: int) -> void:
	var p: Dictionary = pieces[id]
	p.done = is_store(p.room) if (p.goal as Dictionary).is_empty() else (p.node as Node3D).global_position.distance_to(_goal_xf(p.goal).origin) < 0.1

func where() -> Dictionary:
	var out := {}
	for id: int in pieces:
		var n: Node3D = pieces[id].node
		var lvl := L.level_at(n.global_position.y + 0.1)
		out[id] = {"level": lvl, "pos": [n.global_position.x, n.global_position.y - L.base(lvl), n.global_position.z], "rot_y": rad_to_deg(n.global_rotation.y),
			"room": pieces[id].room, "type": pieces[id].type}
	return out
