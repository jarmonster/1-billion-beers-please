# Flatmates who clear the small things out of the living room (act 1) or bring them back (act 3, back = true), and who take a
# chair now and then (take_piece). Whoever is at it is in acts._busy; if haul.gd would find nobody free, one of them lets go.
# Act 1: what stands on the DJs' area (DjSetup.MIDDLE) goes first, without waiting, and at once when they start anyway.
# Co-op: the trips run on the host; a client only hides and shows the things (net_show).
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Prop = preload("res://scripts/props/prop.gd")
const Rooms = preload("res://scripts/rooms.gd")
const DjSetup = preload("res://scripts/acts/dj_setup.gd")
const Highlight = preload("res://scripts/highlight.gd")

const NET := ["net_show"]
const OUT := Vector3(4.9, 6.0, 6.7)   # where the things go: out of the stair door
const HANDS := 3           # at most so many at once
const PICK := 1.2          # s to pick up / put down
const PACE := 2.6          # m/s at least: they are in a hurry
const NEAR := 1.6          # m: small things this close go along in one go
const SMALL := 0.75        # m
const GIVE_UP := 30.0      # s for one way, then it is done anyway

var acts: Node
var back := false
var _secs := 150.0
var _t := 0.0
var _queue: Array = []     # [[id, ...]]: one trip each
var _count := 0
var _jobs: Array = []      # {"who", "at": [Vector3, Vector3], "do": [Callable, Callable], "leg", "t", "wait", "there", "token"}
var _nodes := {}           # id -> node
var _layers := {}          # collision object -> its layer
var _token := 0

func setup(a: Node, back_: bool, secs: float) -> void:
	acts = a
	back = back_
	_secs = secs
	_nodes = acts.crew()
	var mid := Vector3(10.0, 6.0, 11.0)   # the dance floor is cleared first (and filled last)
	var ids: Array = _nodes.keys()
	ids.sort_custom(func(x: int, y: int) -> bool: return _home(x).distance_to(mid) < _home(y).distance_to(mid))
	if back:
		ids.reverse()
		for id: int in ids:
			net_show(id, false)
	while not ids.is_empty():
		var trip: Array = [ids.pop_front()]
		if _small(trip[0]):
			for id: int in ids.duplicate():
				if _small(id) and _home(id).distance_to(_home(trip[0])) < NEAR:
					trip.append(id)
					ids.erase(id)
		_queue.append(trip)
	var first := _queue.filter(_urgent)
	_queue = first + _queue.filter(func(trip: Array) -> bool: return not _urgent(trip))
	_count = _queue.size()

func _home(id: int) -> Vector3:
	return (_nodes[id] as Node3D).global_position

func _size(n: Node3D) -> Vector3:
	return Catalog.items()[n.get_meta("type")].size

func _small(id: int) -> bool:
	var s := _size(_nodes[id])
	return maxf(s.x, s.z) <= SMALL

func _in_middle(at: Vector3) -> bool:
	return DjSetup.MIDDLE.has_point(at + Vector3(0, 0.1, 0))

# Act 1: the trip has something on the DJs' area.
func _urgent(trip: Array) -> bool:
	return not back and trip.any(func(id: int) -> bool: return _in_middle(_home(id)))

func _show(id: int, on: bool) -> void:
	Net.tell(null, "Crew", "net_show", [id, on])
	net_show(id, on)

# Placed furniture is not mirrored: every computer does it.
func net_show(id: int, on: bool) -> void:
	var n: Node3D = _nodes[id]
	n.visible = on
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		var c := b as CollisionObject3D
		if not _layers.has(c):
			_layers[c] = c.collision_layer
		c.collision_layer = _layers[c] if on else 0

# What they have in their arms: the piece itself, a rug rolled up.
func _load_of(n: Node3D) -> Node3D:
	if str(n.get_meta("type")).begins_with("lr_rug"):
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.11
		c.bottom_radius = 0.11
		c.height = 1.1
		c.radial_segments = 8
		c.material = Prop.mat("rug", Color(0.6, 0.45, 0.35))
		m.mesh = c
		m.rotation.z = PI * 0.5
		var holder := Node3D.new()
		holder.add_child(m)
		return holder
	var copy: Node3D = n.duplicate(Node.DUPLICATE_SCRIPTS)   # (without its groups)
	copy.visible = true
	for b: Node in copy.find_children("*", "CollisionObject3D", true, false):
		b.free()
	for g: Node in copy.find_children("*", "GeometryInstance3D", true, false):
		if g.has_meta(Highlight.SKIN):
			g.free()
	return copy

func _hand(who: String, n: Node3D) -> void:
	var c: Node3D = _fm().character(who)
	if n == null:
		c.carry(null)
		return
	var load_ := _load_of(n)
	var deep := _size(n).z
	c.carry(load_)
	load_.position.z += maxf(deep * 0.5 - 0.3, 0.0)

func _fm() -> Node:
	return acts.main.get_node("Crowd").flatmates

func _free() -> Array:
	var fm := _fm()
	var crowd: Node = acts.main.get_node("Crowd")
	return fm.everybody().filter(func(n: String) -> bool:
		return not fm.busy(n) and not acts.is_busy(n) and not fm._mates[n].posted and not crowd.is_gone(fm.character(n)))

# Sends `who` to at[0], does do[0] there, then to at[1] and do[1].
func _start(who: String, at: Array, todo_: Array) -> void:
	var fm := _fm()
	fm._take(who)
	fm._mates[who].station = true
	acts._busy[who] = true
	var j := {"who": who, "at": at, "do": todo_, "leg": 0}
	_jobs.append(j)
	_walk(j)

func _walk(j: Dictionary) -> void:
	var fm := _fm()
	var at: Vector3 = j.at[j.leg]
	_token += 1
	var token := _token
	j.token = token
	j.t = 0.0
	j.wait = 0.0
	var q: Vector3 = fm._spot_for(at)
	j.there = q == Vector3.INF
	if q != Vector3.INF:
		fm._walk_there(j.who, q, at, func(_ok: bool) -> void:
			if j.token == token:
				j.there = true)

func _release(j: Dictionary) -> void:
	var fm := _fm()
	j.token = 0
	_jobs.erase(j)
	_hand(j.who, null)
	acts._busy.erase(j.who)
	fm.unstation(j.who)

func _trip(who: String, trip: Array) -> void:
	var out := OUT
	var here := _home(trip[0])
	if back:
		_start(who, [out, here], [
			func() -> void: _hand(who, _nodes[trip[0]]),
			func() -> void:
				for id: int in trip:
					_show(id, true)])
	else:
		_start(who, [here, out], [
			func() -> void:
				_hand(who, _nodes[trip[0]])
				for id: int in trip:
					_show(id, false),
			func() -> void: pass])
		_jobs.back().trip = trip

# A flatmate takes haul piece `id` (a chair) into a room that has space. False: nobody free, no room.
func take_piece(id: int) -> bool:
	var h: Node = acts.haul
	var p: Dictionary = h.pieces[id]
	var free := _free()
	if free.size() < 2:
		return false
	var n: Node3D = p.node
	var keys: Array = h.lockable().filter(func(k: String) -> bool: return h.is_store(k) and not h.locked(k) and h.fill(k) + int(p.units) <= 100)
	keys.sort_custom(func(a: String, b: String) -> bool: return Rooms.centre(a).distance_to(n.global_position) < Rooms.centre(b).distance_to(n.global_position))
	if keys.is_empty():
		return false
	var key: String = keys[0]
	var who := str(free.pick_random())
	var had := {"xf": Transform3D.IDENTITY, "has": false}
	_start(who, [n.global_position, Rooms.centre(key)], [
		func() -> void:
			if h.in_hands(id) or p.done:   # a player was quicker
				return
			had.xf = n.global_transform
			had.has = true
			_hand(who, n)
			h.away(id),   # out of the world, with its click box, while it is carried
		func() -> void:
			if not had.has:
				return
			had.has = false
			var x := Transform3D(Basis.IDENTITY, Vector3.INF)
			if not h.locked(key) and h.fill(key) + int(p.units) <= 100:
				x = h._free_place(p, key, Transform3D(Basis.IDENTITY, Rooms.centre(key)))
			h.place(id, had.xf if x.origin == Vector3.INF else x)])   # (no space after all: back where it was)
	return true

# Somebody may still need a flatmate at the other end.
func _needed() -> bool:
	return Net.players().any(func(p: Node) -> bool:
		var peer := Net.id_of(p)
		return str(acts.haul.carries.get(peer, {}).get("helper", "")) == "" and acts.haul._led_by(peer) == 0)

func _physics_process(dt: float) -> void:
	if Net.client() or acts == null or not acts.running or _fm() == null:
		return
	_t += dt
	if not _queue.is_empty() and _jobs.size() < HANDS \
			and (_urgent(_queue[0]) or _t >= (_count - _queue.size()) * _secs * 0.8 / _count):
		var free := _free()
		if free.size() > 1:   # one stays for haul.gd
			var at: Vector3 = OUT if back else _home(_queue[0][0])
			free.sort_custom(func(a: String, b: String) -> bool:   # the nearest
				return _fm().character(a).global_position.distance_to(at) < _fm().character(b).global_position.distance_to(at))
			_trip(free[0], _queue.pop_front())
	elif not _jobs.is_empty() and _free().is_empty() and _needed():
		_end_job(_jobs.back())
	for j: Dictionary in _jobs.duplicate():
		j.t += dt
		if not j.there:   # (every order sets it back to a stroll: brain.go_to)
			_fm()._mates[j.who].b.speed = maxf(float(_fm().MATES[j.who].speed), PACE)
		if not j.there and j.t < GIVE_UP:
			continue
		j.wait += dt
		if j.wait < PICK:
			continue
		(j.do[j.leg] as Callable).call()
		j.leg += 1
		if j.leg > 1:
			_release(j)
		else:
			_walk(j)

func _end_job(j: Dictionary) -> void:
	for leg in range(j.leg, 2):
		(j.do[leg] as Callable).call()
	_release(j)

# The DJs start: what still stands, or is being carried, on their area is gone at once.
func clear_middle() -> void:
	for j: Dictionary in _jobs.duplicate():
		var trip: Array = j.get("trip", [])
		if _urgent(trip) and (j.leg == 0 or _in_middle(_fm().character(j.who).global_position)):
			if j.leg == 0:   # not picked up yet
				for id: int in trip:
					_show(id, false)
			_release(j)
	for trip: Array in _queue.filter(_urgent):
		for id: int in trip:
			_show(id, false)
		_queue.erase(trip)

func busy() -> bool:
	return not _queue.is_empty() or not _jobs.is_empty()

func finish() -> void:
	for j: Dictionary in _jobs.duplicate():
		_end_job(j)
	for trip: Array in _queue:
		for id: int in trip:
			_show(id, back)
	_queue.clear()
