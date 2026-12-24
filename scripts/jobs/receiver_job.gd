# Jobs "dj_overheat" (dj_receiver, Living room) and "room5_overheat" (av_receiver, Room 5).
# The receiver overheats (burnt, red glow, smoke, party off). Take a fresh one from the garage rack and swap it at the
# set: the fresh one takes the old place, the burnt one lands in your hands, party back on. Park the burnt one on the
# rack: done. Also possible: take the hot one out first, exchange it at the rack, plug the fresh one in.
# A fresh one in the hands fits whichever set it is plugged into. Only the player can do it, flatmates never take it.
# State of a set: "old" = where the burnt unit is ("in" its place, "hands" of the player, "floor" where a flatmate
# dropped it, "away" with a flatmate, "parked"), "done" = the fresh one is installed. Hints and steps follow from that.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const JobsProps = preload("res://scripts/props/jobs.gd")
const L = preload("res://scripts/house_layout.gd")

const SETS := {   # job id -> [receiver type, party room]
	"dj_overheat": ["dj_receiver", "2:Living room"],
	"room5_overheat": ["av_receiver", "1:Room 5"],
}

const MAX_NIGHT := 5       # both sets together: no more often than this per night

var random := true
var _count := 0
var jobs: Node
var _st := {}   # job id -> {node, fid, xf, parent, mark, spot, room, old, done, fx, plan, who, floor_spot, step}
var _fresh: Node3D = null   # the fresh receiver in the player's hands
var _fresh_id := ""         # the set it was fetched for
var _rack_spot: Area3D = null
var _parked: Array = []     # burnt units on the rack, by slot
var _park_n := 0

func setup(j: Node) -> void:
	jobs = j
	for id: String in SETS:
		j.register(id, self)

func _house() -> Node:
	return get_tree().current_scene.get_node_or_null("House")

func _player() -> Node:
	return Net.who()

func _find(id: String) -> Node3D:   # placed receiver of the job's type (free, not carried)
	var h := _house()
	if h == null or not ("furniture" in h):
		return null
	for fid in h.furniture:
		var n: Variant = h.furniture[fid]   # untyped: things carried off and thrown away stay in here, freed
		if is_instance_valid(n) and n.is_inside_tree() and n.get_meta("type", "") == SETS[id][0]:
			return n
	return null

func _rack() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "receiver_rack":
			return n as Node3D
	return null

func can_start(id: String) -> bool:
	return (_count < MAX_NIGHT or Settings.practice) and not _st.has(id) and _find(id) != null and _rack() != null

func start(id: String) -> void:
	_count += 1
	var node := _find(id)
	var room: String = SETS[id][1]
	var mark := Node3D.new()   # the unit's place, for the hotspot and the waypoint
	_house().add_child(mark)
	mark.global_transform = node.global_transform
	var s := {"node": node, "fid": int(node.get_meta("fid", -1)), "xf": node.transform, "parent": node.get_parent(),
		"mark": mark, "room": room, "old": "in", "done": false, "step": ""}
	s["spot"] = Hotspot.make(mark, Vector3(0.8, 0.6, 0.7), Vector3(0, 0.1, 0), _at_set.bind(id))
	_st[id] = s
	JobsProps.burn(node)
	var party := get_tree().get_first_node_in_group("party")
	if party != null and not Settings.practice:
		party.event("receiver_down")
	_overheat(s)
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		crowd.set_party(room, false)
	_sync()

func _overheat(s: Dictionary) -> void:
	var node: Node3D = s.node
	var fx := Node3D.new()
	fx.name = "Overheat"
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.15, 0.05)
	l.light_energy = 2.0
	l.omni_range = 2.5
	l.position = Vector3(0, 0.3, 0.3)
	fx.add_child(l)
	var sm := CPUParticles3D.new()
	sm.amount = 14
	sm.lifetime = 2.0
	sm.direction = Vector3.UP
	sm.spread = 12.0
	sm.initial_velocity_min = 0.25
	sm.initial_velocity_max = 0.45
	sm.gravity = Vector3(0, 0.1, 0)
	sm.scale_amount_min = 0.5
	sm.scale_amount_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.25, 0.25, 0.27, 0.55)
	q.material = m
	sm.mesh = q
	sm.position = Vector3(0, 0.2, 0)
	fx.add_child(sm)
	node.add_child(fx)
	s["fx"] = fx

# Out of its place the unit only smokes a little (no glow).
func _smolder(s: Dictionary) -> void:
	if not s.has("fx") or not is_instance_valid(s.fx):
		return
	for c: Node in s.fx.get_children():
		if c is OmniLight3D:
			c.queue_free()
		elif c is CPUParticles3D:
			c.amount = 8
			c.scale_amount_min = 0.4
			c.scale_amount_max = 0.8
			c.position.y = 0.24

# ---------- hotspots and steps, from the state ----------

func _process(_dt: float) -> void:
	if not _st.is_empty() or _rack_spot != null:
		_sync()

# The set whose hot / burnt unit is n, or "".
func _owner_of(n: Node3D) -> String:
	for id: String in _st:
		if n != null and is_instance_valid(_st[id].node) and _st[id].node == n:
			return id
	return ""

# The longest waiting set a fresh receiver can be fetched for, or "".
func _needy() -> String:
	var best := ""
	for id: String in _st:
		var s: Dictionary = _st[id]
		if not s.done and not jobs.claimed.has(id) and (s.old == "in" or s.old == "parked") \
				and (best == "" or jobs.age(id) > jobs.age(best)):
			best = id
	return best

func _show(spot: Area3D, hint: String) -> void:   # "" = off
	spot.set("hint", hint)
	spot.collision_layer = 0 if hint == "" else Hotspot.LAYER

func _sync() -> void:
	var p := _player()
	var rack := _rack()
	if p == null or rack == null:
		return
	var held: Node3D = p.held if p.held != null and is_instance_valid(p.held) else null
	if _fresh != null and (not is_instance_valid(_fresh) or held != _fresh):
		_fresh = null
	var fresh := _fresh != null
	for id: String in _st:
		var s: Dictionary = _st[id]
		var claimed: bool = jobs.claimed.has(id)
		var hint := ""
		if not claimed and not s.done:
			if s.old == "in":
				hint = "Swap the receivers" if fresh else ("Pick up the hot receiver" if held == null else "Hands full")
			elif s.old == "parked" and fresh:
				hint = "Plug it in"
		_show(s.spot, hint)
		if s.has("floor_spot"):
			_show(s.floor_spot, "" if claimed else ("Pick up the burnt receiver" if held == null else "Hands full"))
		if claimed:
			continue
		var step := "Get a fresh receiver from the garage"
		var where: Vector3 = rack.global_position
		if s.done:
			if s.old == "floor":
				step = "Pick up the burnt receiver"
				where = (s.node as Node3D).global_position
			else:
				step = "Bring the burnt one to the garage"
		elif s.old == "hands":
			step = "Bring the hot one to the garage"
		elif fresh:
			step = "Swap the receivers" if s.old == "in" else "Plug it back in"
			where = (s.mark as Node3D).global_position
		if step != s.step:
			s.step = step
			jobs.set_step(id, step, where)
	var mine := _owner_of(held)
	var text := ""
	if mine != "":
		text = "Park the burnt receiver" if _st[mine].done else "Swap the receiver"
	elif fresh:
		text = "Put the fresh one back"
	elif _needy() != "":
		text = "Take a fresh receiver" if held == null else "Hands full"
	if _rack_spot == null or not is_instance_valid(_rack_spot):
		if text == "":
			return
		_rack_spot = Hotspot.make(rack, Vector3(1.4, 2.0, 0.7), Vector3(0, 0.9, 0.1), _at_rack)
	_show(_rack_spot, text)

# ---------- the player ----------

func _at_rack() -> void:
	var p := _player()
	if p == null:
		return
	if p.held != null:
		var id := _owner_of(p.held)
		if id != "":
			var s: Dictionary = _st[id]
			_park(s, p.take())
			if s.done:
				_finish(id)
			else:
				_give(id)   # one click: hot one in, fresh one out
		elif p.held == _fresh:
			p.take().queue_free()
			_fresh = null
	else:
		var id := _needy()
		if id != "":
			_give(id)
	_sync()

func _give(id: String) -> void:
	_fresh = Catalog.make(SETS[id][0])
	_fresh_id = id
	_player().hold_two_handed(_fresh, true)

func _at_set(id: String) -> void:
	var p := _player()
	var s: Dictionary = _st.get(id, {})
	if p == null or s.is_empty() or s.done or jobs.claimed.has(id):
		return
	if _fresh != null and p.held == _fresh:
		if s.old != "in" and s.old != "parked":
			return
		p.take().queue_free()
		_fresh = null
		if s.old == "in":   # the burnt one goes straight into the hands
			_unplug(s)
			_to_hands(s)
			_install(id)
		else:
			_install(id)
			_finish(id)
	elif p.held == null and s.old == "in":
		_unplug(s)
		_to_hands(s)
	_sync()

func _pick_floor(id: String) -> void:
	var p := _player()
	var s: Dictionary = _st.get(id, {})
	if p == null or p.held != null or s.is_empty() or s.old != "floor" or jobs.claimed.has(id):
		return
	_off_floor(s)
	_to_hands(s)
	_sync()

# ---------- moving the units ----------

# The hot unit leaves its place (still a child of the house until it is moved on).
func _unplug(s: Dictionary) -> void:
	var node: Node3D = s.node
	for g: StringName in [&"furniture", &"nav_src"]:
		node.remove_from_group(g)
	node.remove_meta("fid")
	_house().furniture.erase(s.fid)
	_smolder(s)

func _to_hands(s: Dictionary) -> void:
	s.old = "hands"
	_player().hold_two_handed(s.node, true)

func _off_floor(s: Dictionary) -> void:
	if s.has("floor_spot"):
		s.floor_spot.get_parent().remove_child(s.floor_spot)   # must not travel with the unit
		s.floor_spot.queue_free()   # may be the one being clicked
		s.erase("floor_spot")

# The fresh receiver goes into the original spot: party back on.
func _install(id: String) -> void:
	var s: Dictionary = _st[id]
	var n := Catalog.make(SETS[id][0])
	n.transform = s.xf
	n.set_meta("fid", s.fid)
	n.add_to_group("nav_src")
	n.add_to_group("furniture")
	s.parent.add_child(n)
	_house().furniture[s.fid] = n
	s.done = true
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		crowd.set_party(s.room, true)
	jobs.renew(id)

func _park(s: Dictionary, burnt: Node3D) -> void:
	if s.has("fx"):
		s.fx.queue_free()
		s.erase("fx")
	var slot: int = _park_n % JobsProps.PARK_SLOTS
	_park_n += 1
	if _parked.size() <= slot:
		_parked.append(burnt)
	else:
		if is_instance_valid(_parked[slot]):
			_parked[slot].queue_free()
		_parked[slot] = burnt
	if burnt.get_parent() != null:
		burnt.get_parent().remove_child(burnt)
	_rack().add_child(burnt)
	burnt.position = JobsProps.park_slot(slot)
	burnt.rotation = Vector3.ZERO
	s.old = "parked"

func _finish(id: String) -> void:
	_st[id].mark.queue_free()
	_st.erase(id)
	jobs.complete(id, true)

# ---------- flatmates ----------

const LABELS := {"dj_overheat": "DJ receiver", "room5_overheat": "receiver in Nico's room"}

# A floor point by n for a flatmate to stand on: in front of it if walkable, else the nearest walkable one around it
# (the DJ set has its back to the room).
func _front(n: Node3D) -> Vector3:
	var floor_y := L.base(L.level_at(n.global_position.y))
	var front := n.global_position + n.global_basis.z * 0.7
	front.y = floor_y
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null or not crowd.ready_nav:
		return front
	var at := n.global_position
	for r: float in [0.0, 0.7, 1.1, 1.5, 2.0, 2.5, 3.0]:
		for k in (1 if r == 0.0 else 12):
			var p := front if r == 0.0 else Vector3(at.x, floor_y, at.z) + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 12.0)
			var q: Vector3 = crowd.closest(p)
			if absf(q.y - floor_y) < 0.3 and Vector2(q.x - p.x, q.z - p.z).length() < 0.4 and crowd.reachable(q):
				return Vector3(q.x, floor_y, q.z)
	return front

# Nobody else can do this one (tickets.gd stamps it ONLY YOU).
func helper_tasks() -> Array:
	return []

func helper_begin(id: String) -> void:
	var s: Dictionary = _st[id]
	s["plan"] = s.old
	s["who"] = jobs.claimed[id]
	s.step = ""
	var where: Vector3 = (s.node as Node3D).global_position if s.old == "floor" else (s.mark as Node3D).global_position
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], where)
	_sync()

func helper_step(id: String, i: int) -> void:
	var s: Dictionary = _st.get(id, {})
	if s.is_empty():
		return
	if s.plan == "in" and i == 1:   # the swap: the music is back
		_take_away(s)
		_install(id)
	elif s.plan == "floor" and i == 0:
		_take_away(s)

# A flatmate has the burnt unit in their arms: gone from the world.
func _take_away(s: Dictionary) -> void:
	if s.old == "in":
		_unplug(s)
	_off_floor(s)
	var node: Node3D = s.node
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	s.old = "away"

func helper_finish(id: String) -> void:
	if not _st.has(id):
		return
	var s: Dictionary = _st[id]
	if s.old == "in" or s.old == "floor":
		_take_away(s)
	if not s.done:
		_install(id)
	if s.old != "parked":
		_park(s, s.node)
	_finish(id)

# The player takes what the flatmate carries: the burnt unit (already out of the world) or the fresh one.
func helper_takeover(id: String) -> void:
	var s: Dictionary = _st.get(id, {})
	if s.is_empty():
		return
	s.step = ""
	if s.old == "away":
		_to_hands(s)
	else:
		_give(id)
	_sync()

# Nothing done on it yet (a flatmate may take it by themself, BABY).
func untouched(id: String) -> bool:
	var p := _player()
	return _st.has(id) and _st[id].old == "in" and not (_fresh != null and p != null and p.held == _fresh and _fresh_id == id)

# Gave up: whatever they had in their arms lands on the floor where they stand. A fresh one is simply back on the rack.
func helper_fail(id: String) -> void:
	var s: Dictionary = _st.get(id, {})
	if s.is_empty():
		return
	s.step = ""
	if s.old == "away":
		var node: Node3D = s.node
		_house().add_child(node)
		var crowd := get_tree().get_first_node_in_group("crowd")
		var c: Node3D = crowd.flatmates.character(s.who) if crowd != null and crowd.flatmates != null else null
		var at: Vector3 = c.global_position if c != null else _front(s.mark)
		node.global_position = at
		for b: CollisionObject3D in node.find_children("*", "CollisionObject3D", true, false):
			b.collision_layer = 0   # nobody trips over it
		s.old = "floor"
		s["floor_spot"] = Hotspot.make(node, Vector3(0.7, 0.6, 0.7), Vector3(0, 0.2, 0), _pick_floor.bind(id))
	_sync()
