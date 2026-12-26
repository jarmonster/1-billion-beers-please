# Job "fresh_air": a guest who drank too much lies down (brain.drunk, crowd/brain.gd). Help them up, take them
# to a wall on Nico's balcony or outside (the shorter way), they sit it off there.
# The player drags them there by the wrists (drag_guest.gd: phases pick, walk); as soon as their hips are out in the open
# the rest runs by itself: step (to the wall), hoist (up by the wrist, back to the wall), slide. A flatmate takes them over the
# shoulder: reach (step up to them), pull (up by the arm), swing (round and under the arm), walk, bring (off the
# shoulder, back to the wall), slide (down the wall); this file moves those two bodies, the poses are character.gd
# lean_on() / _ov_help().
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Rooms := preload("res://scripts/rooms.gd")
const L := preload("res://scripts/house_layout.gd")
const Zone := preload("res://scripts/games/zone.gd")
const Brain := preload("res://scripts/crowd/brain.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Character := preload("res://scripts/character/character.gd")
const Drag := preload("res://scripts/jobs/drag_guest.gd")
const Garage := preload("res://scripts/garage.gd")
const Looks := preload("res://scripts/net/looks.gd")
const NET := ["net_let_go"]            # a friend's click: let them down
const ID := "fresh_air"
const FIRST := Vector2(120.0, 220.0)   # s before the first one may lie down
const GAP := Vector2(230.0, 360.0)     # s from one to the next
const RECOVER := 60.0
const APART := 0.76                    # m between the two while they face each other
const SWING_T := 1.0
const BRING_T := 1.05
const HOLD_T := 1.45                   # s into the slide the wrist is let go
const SLIDE_T := 2.15
const MUMBLE := Vector2(16.0, 30.0)    # s between two
const LINES := ["\"You're my best friend. What's your name?\"", "\"I'm not drunk. The floor is drunk.\"", "\"Are we there yet?\"",
	"\"Wait... whose legs are these?\"", "\"You smell like my uncle.\"", "\"Tell the DJ I love him.\"", "\"One more. Just a small one.\""]

# ---- co-op: dragging a blacked-out friend (party/drunk_fx.gd) -----------------------------------------------------------
# Host only. The body on screen is a stand-in with the ragdoll of drag_guest.gd; the dragged player is moved along and sees it
# from their own eyes. The caller says who is down: put the hotspot on their body and ask
#   can_drag(player)         may anybody take them by the wrists now (in the night, not dragged already)?
#   drag_player(who, player) who starts dragging them: false (and a line for `who`) if `who` cannot
#   stop_player_drag(player) they are up again: let go of them
# picked_up: stop the 7 s. let_go: put down somewhere indoors, lie on. fresh_air: brought outside or onto a balcony and
# let go: restore them at once.
signal picked_up(player: Node, by: Node)
signal let_go(player: Node)
signal fresh_air(player: Node)

var carries := {}             # dragged player -> Carry

var random := false
var jobs: Node
var state := ""              # "" / "down" / "player" / "helper"
var guest: CharacterBody3D
var goal := Vector3.ZERO
var goal_name := ""
var _spot: Area3D
var _who: Node3D             # who they hang on
var _drag: Node              # the player is dragging them (drag_guest.gd)
var _rng := RandomNumberGenerator.new()
var _wait := 0.0
var _blend := 0.0            # 0 facing each other .. 1 on the shoulder
var _ph := ""
var _pt := 0.0               # s in this phase
var _from := Transform3D.IDENTITY
var _stand := Vector3.ZERO   # where the helper stands for it
var _front := Vector3.FORWARD   # helper -> guest while they face each other
var _off := Vector2.ZERO     # place beside the helper just now (side, forward), see _room_for()
var _gy := 0.0
var _sit := {}               # the wall at the goal: {"at", "away"}
var _look := 0.0             # s until the next look for a wall
var _out := 0.0              # s their hips have been in the open
var _trip := 0.0             # s until the next stumble
var _talk := 0.0             # ... mumble
var _t := 0.0
var _waited := 0.0           # s somebody has been over the top without a fit spot

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()
	_wait = _rng.randf_range(FIRST.x, FIRST.y)
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID and state != "":   # ended from outside
			_reset(true))
	Net.friend_left.connect(_gone)

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

# Whose drag it is while a player has them by the wrists, else whoever clicked.
func _player() -> CharacterBody3D:
	if state == "player" and _who != null and is_instance_valid(_who):
		return _who as CharacterBody3D
	return Net.who() as CharacterBody3D

func _brain(g: Node) -> Node:
	return g.get_node_or_null("Brain")

func can_start(_id: String) -> bool:
	var c := _crowd()
	return state == "" and c != null and c.ready_nav and _player() != null

# Somebody free for it (children and flatmates are never available / never drunk).
func _free(g: CharacterBody3D) -> bool:
	var c := _crowd()
	var b := _brain(g)
	if b == null or c.is_gone(g) or not g.visible or g.has_meta("door_guest") or g.has_meta("kid") or not b.available():
		return false
	var talk: Node = jobs.get_node_or_null("talk_job")
	return not (talk != null and talk.has_method("confronting") and talk.confronting(g))

func _drunkest(min_drunk: float) -> CharacterBody3D:
	var best: CharacterBody3D = null
	var bd := min_drunk
	for g: CharacterBody3D in _crowd().guests:
		if _free(g) and float(_brain(g).drunk) >= bd:
			bd = _brain(g).drunk
			best = g
	return best

func start(_id: String) -> void:
	var g := _drunkest(Brain.TOO_DRUNK)
	if g == null or not _fit(g.global_position, g):
		g = _make_one(g)
	guest = g
	var b := _brain(g)
	b.drunk = maxf(b.drunk, 95.0)
	b.go_down()
	_wait = _rng.randf_range(GAP.x, GAP.y)
	_waited = 0.0
	_pick_goal()
	_lie()

# Forced (practice, --job): a drunk near the player on a fit spot.
func _make_one(g: CharacterBody3D) -> CharacterBody3D:
	var c := _crowd()
	var p := _player().global_position
	if g == null:
		g = _drunkest(0.0)
	if g == null:
		g = c.add_guest({}, {"alcoholic": 5})
		_brain(g).free_mind()
	var at := _spot_near(p, g, 1.5, 6.0)
	if at == Vector3.INF:
		for _i in 200:
			var q: Vector3 = c.random_point()
			if _fit(q, g):
				at = q
				break
	if at != Vector3.INF:
		g.global_position = at + Vector3(0, 0.03, 0)
	return g

func _spot_near(p: Vector3, g: CharacterBody3D, from: float, to: float) -> Vector3:
	var c := _crowd()
	var r := from
	while r <= to:
		var a0 := _rng.randf() * TAU
		for k in 12:
			var q: Vector3 = c.closest(p + Vector3(r, 0, 0).rotated(Vector3.UP, a0 + TAU * k / 12.0))
			if absf(q.y - p.y) < 0.4 and _fit(q, g):
				return q
		r += 0.7
	return Vector3.INF

# Open floor in a room or hallway the player can get to, out of everybody's way.
func _fit(p: Vector3, g: CharacterBody3D) -> bool:
	var key := Rooms.room_at(p)
	if key == "" or not Rooms.open_to_guests(key) or Rooms.is_balcony(key) or Rooms.name_of(key) == "Kitchen":
		return false
	var at := Vector2(p.x, p.z)
	var s: Array = L.STAIRWELL
	if Rect2(float(s[0]), float(s[1]), float(s[2]) - float(s[0]), float(s[3]) - float(s[1])).grow(0.7).has_point(at):
		return false
	for w: Array in L.LEVELS[Rooms.level_of(key)].walls:
		var a := Vector2(w[0], w[1])
		var dir := (Vector2(w[2], w[3]) - a).normalized()
		for o: Array in w[5]:
			if str(o[2]).contains("door"):   # [centre along the wall, width, kind]
				var from := a + dir * (float(o[0]) - float(o[1]) * 0.5)
				var to := a + dir * (float(o[0]) + float(o[1]) * 0.5)
				if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) < 0.9:
					return false
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		var type := str(n.get_meta("type", ""))
		if (type.begins_with("bar_") or type.contains("shot")) and (n as Node3D).global_position.distance_to(p) < 2.2:
			return false
	if Zone.blocks(get_tree(), p, 0.8):
		return false
	var pl := _player()
	if Net.players().any(func(q: Node3D) -> bool: return q.global_position.distance_to(p) < 0.9):
		return false
	for o: Node3D in _crowd().guests:
		if o != g and not _crowd().is_gone(o) and o.global_position.distance_to(p) < 0.7:
			return false
	var space := pl.get_world_3d().direct_space_state
	for d: Vector3 in [Vector3.ZERO, Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
		var from := p + d + Vector3(0, 0.5, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0.8, 0), 1))
		if hit.is_empty() or absf((hit["position"] as Vector3).y - p.y) > 0.12:
			return false
	for k in 8:
		var from := p + Vector3(0, 0.25, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.6, 0, 0).rotated(Vector3.UP, TAU * k / 8.0), 1)
		if not space.intersect_ray(q).is_empty():
			return false
	return _crowd().reachable(p)

# The shorter way from where they lie: Nico's balcony, the front or the garden.
func _pick_goal() -> void:
	var c := _crowd()
	var from: Vector3 = c.closest(guest.global_position)
	var map := guest.get_world_3d().navigation_map
	var best := INF
	for e: Array in [["Nico's balcony", Rooms.centre("1:Balcony")], ["the front yard", Vector3(-1.6, 0.0, 12.6)],
			["the garden", Vector3(6.0, 0.0, -4.0)]]:
		var q: Vector3 = c.closest(e[1])
		var path := NavigationServer3D.map_get_path(map, from, q, true)
		if path.is_empty() or path[path.size() - 1].distance_to(q) > 0.6:
			continue
		var d := 0.0
		for i in range(1, path.size()):
			d += path[i].distance_to(path[i - 1])
		if d < best:
			best = d
			goal = q
			goal_name = e[0]
	if best == INF:
		goal = c.street_exit()
		goal_name = "the front yard"
	_sit = _wall_near(goal + Vector3(0, 0.0, 0), 5.0)
	if not _sit.is_empty():
		goal = c.closest((_sit.at as Vector3) + (_sit.away as Vector3) * APART)

# The nearest piece of straight wall or railing somebody can sit against (a metre wide, room for the helper in front of it).
func _wall_near(from: Vector3, reach: float) -> Dictionary:
	var space := guest.get_world_3d().direct_space_state
	var best := reach
	var out := {}
	var y := _floored(from, from.y).y
	for k in 32:
		var dir := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * k / 32.0)
		var a := Vector3(from.x, y + 0.35, from.z)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + dir * reach, 1))
		if hit.is_empty() or (hit["collider"] as Node).get_parent().name != "House":   # not the bar or other furniture
			continue
		var n: Vector3 = hit["normal"]
		n.y = 0.0
		var p: Vector3 = hit["position"]
		if n.length() < 0.9 or p.distance_to(a) >= best:
			continue
		n = n.normalized()
		var side := n.cross(Vector3.UP)
		var ok := true
		for x: float in [-0.5, 0.0, 0.5]:
			for h: float in [0.35, 0.85]:
				var q := Vector3(p.x, y + h, p.z) + side * x
				var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(q + n * 0.6, q - n * 0.12, 1))
				ok = ok and not back.is_empty() and absf((back["position"] as Vector3).distance_to(q + n * 0.6) - 0.6) < 0.08
		var at := Vector3(p.x, y, p.z) + n * 0.30
		var stand := at + n * APART
		var m: Vector3 = _crowd().closest(stand)
		ok = ok and Vector2(m.x - stand.x, m.z - stand.z).length() < 0.15 and _there(stand) and _crowd().reachable(m) \
			and space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, 0.5, 0), stand + n * 0.3 + Vector3(0, 0.5, 0), 1)).is_empty()
		for x: float in [-0.5, 0.5]:   # not squeezed against the bar
			var c := at + n * 0.1 + Vector3(0, 0.35, 0)
			ok = ok and space.intersect_ray(PhysicsRayQueryParameters3D.create(c, c + side * x, 1)).is_empty()
		if ok:
			best = p.distance_to(a)
			out = {"at": at, "away": n}
	return out

# ---------- states ----------

func _drop_spot() -> void:
	if _spot != null and is_instance_valid(_spot):
		_spot.collision_layer = 0
		_spot.queue_free()
	_spot = null

func _pose(m: String, args := []) -> void:
	if guest.has_method(m):
		guest.callv(m, args)

# On the floor, waiting for somebody.
func _lie() -> void:
	state = "down"
	_who = null
	_phase("")
	guest.velocity = Vector3.ZERO
	guest.global_position = _floored(guest.global_position, guest.global_position.y)
	_pose("lie_down")
	_drop_spot()
	_spot = Hotspot.make(guest, Vector3(1.5, 0.7, 1.5), Vector3(0, 0.35, 0), _help, "Help them up")
	jobs.set_step(ID, "Somebody passed out. Help them up", guest.global_position)

func _phase(p: String) -> void:
	_ph = p
	_pt = 0.0
	if guest != null and is_instance_valid(guest):
		_from = guest.global_transform

# First the step up to them; lean_on() then pulls them up.
func _hang_on(who: Node3D) -> void:
	_who = who
	_blend = 0.0
	_off = _place()
	_trip = _rng.randf_range(2.5, 5.0)
	_talk = _rng.randf_range(4.0, 14.0)
	_stand = _stand_at(who.global_position)
	guest.set("floor_at", _tread)
	if who.is_in_group("characters"):
		who.set("floor_at", _tread)
	_phase("reach")

func _place() -> Vector2:   # beside the helper (side, forward)
	var at: Dictionary = Character.LEAN_AT_1P if _who.is_in_group("player") else Character.LEAN_AT
	return Vector2(at["side"], at["forward"])

# Free floor beside them to pull from, the nearest to `p`; not on their head or hair.
func _stand_at(p: Vector3) -> Vector3:
	var at := guest.global_position
	var head := -guest.global_basis.z
	var space := guest.get_world_3d().direct_space_state
	var best := INF
	var out := p
	for k in 24:
		var dir := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * k / 24.0)
		var q := at + dir * (1.30 if dir.dot(head) > 0.6 else 0.92)
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d >= best:
			continue
		var clear := true
		for h: float in [0.3, 1.1]:
			clear = clear and space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3(0, h, 0), q + dir * 0.3 + Vector3(0, h, 0), 1)).is_empty()
		if clear:
			best = d
			out = q
	return out

func _help() -> void:
	var p := _player()
	if state != "down" or p == null or jobs.busy or p.get("leaning") != null:
		return
	if p.held != null and is_instance_valid(p.held):
		Net.flash(p, "Your hands are full", 2.0)
		return
	_who = p
	state = "player"
	_off = Vector2.ZERO
	_talk = _rng.randf_range(4.0, 14.0)
	_phase("pick")
	p.lean_on(guest)
	p.lean_off = _let_go
	_drag = Drag.new()
	add_child(_drag)
	_drag.start(self, p, guest)
	_drop_spot()
	jobs.set_step(ID, "Take them to %s" % goal_name, goal)

func _let_go() -> void:
	if state != "player":
		return
	var p := _player()
	var dragged := _drag != null   # they lie where the drag left them
	_drop_drag(false)
	if p.leaning == guest:
		p.lean_on(null)
	# (the player's height only while they are beside them: not after walking off or a teleport)
	var near := not dragged and guest.global_position.distance_to(p.global_position) < 1.5
	guest.global_position = _floored(guest.global_position, p.global_position.y if near else guest.global_position.y)
	var free: Vector3 = _crowd().closest(guest.global_position)   # not half in a wall
	if near and Vector2(free.x - guest.global_position.x, free.z - guest.global_position.z).length() < 0.6 and absf(free.y - guest.global_position.y) < 0.3:
		guest.global_position = _floored(free, guest.global_position.y)
	_pose("lean_on", [null])
	_lie()

func _floored(p: Vector3, y: float) -> Vector3:
	var from := Vector3(p.x, y + 0.6, p.z)
	var hit := guest.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 1.6, 0), 1))
	return Vector3(p.x, y if hit.is_empty() else (hit["position"] as Vector3).y, p.z)

func _rising() -> bool:   # not on the shoulder yet
	return _ph in ["reach", "pull", "swing"]

func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

# Moves both of them, one phase after the other.
func _follow(dt: float) -> void:
	if _drag != null:   # it moves by itself
		return
	_pt += dt
	var here := _who.global_position
	var p := _player()
	match _ph:
		"reach":
			var d := _flat(guest.global_position - here)
			_step_to(_stand, d, dt)
			if _flat(_stand - here).length() < 0.12 or _pt > 1.0:
				_front = d.normalized() if d.length() > 0.2 else _flat(guest.global_basis.z)
				_phase("pull")
				_pose("lean_on", [_who])
		"pull":   # they turn on their bottom towards the helper and come along a little
			_step_to(_stand if _pt < 0.4 else here, _front, dt)
			var u := smoothstep(0.40, 1.05, _pt)
			var to := here + _front * APART
			var at := _from.origin.lerp(Vector3(to.x, _from.origin.y, to.z), u)
			var yaw := lerp_angle(_from.basis.get_euler().y, atan2(-_front.x, -_front.z), smoothstep(0.30, 1.0, _pt))
			guest.global_transform = Transform3D(Basis(Vector3.UP, yaw), _floored(at, at.y))
			_gy = guest.global_position.y
			if guest.get("_action") != "pull_up":
				_phase("swing")
		"swing":   # round to the helper's side while the arm goes over their head
			_blend = minf(_pt / SWING_T, 1.0)
			_step_to(here, Vector3.ZERO, dt)
			guest.set("arm_over", smoothstep(0.0, 1.0, _blend))
			_room_for(dt)
			_put(_arc(smoothstep(0.0, 1.0, _blend)), dt)
			if _who == p and _blend > 0.8:
				p.lean_lock = false
			if _blend >= 1.0:
				_unstep()
				_phase("walk")
				if _who == p:
					_flash(Settings.pad("Click: let them lie down", "Tap: let them lie down"), 2.0)
		"walk":
			_room_for(dt)
			_put(Character.lean_spot(_who, _off.x, _off.y), dt)
			_antics(dt)
		"bring":   # the way back, but with their back to the wall
			var away: Vector3 = _sit.away
			_step_to(_stand, -away, dt)
			_blend = 1.0 - minf(_pt / BRING_T, 1.0)
			_front = -away
			guest.set("arm_over", smoothstep(0.0, 1.0, _blend))
			var x := _arc(smoothstep(0.0, 1.0, _blend))
			var u := smoothstep(0.25, 1.0, 1.0 - _blend)
			x.origin = x.origin.lerp(_sit.at, u)
			x.basis = Basis(Vector3.UP, lerp_angle(x.basis.get_euler().y, atan2(away.x, away.z), u))
			_put(x, dt)
			if _blend <= 0.0:
				guest.global_position.y = _floored(guest.global_position, here.y).y
				_phase("slide")
				_pose("sit_wall")
		"step":   # the player goes to the wall, they still lie
			_step_to(_stand, _front, dt)
			if _flat(_stand - here).length() < 0.35 or _pt > 1.5:
				_phase("hoist")
				_pose("lean_on", [_who])
		"hoist":   # up by the wrist like "pull", but round to the wall and with their back to it
			_step_to(_stand, _front, dt)
			var u := smoothstep(0.35, 1.45, _pt)
			var yaw := lerp_angle(_from.basis.get_euler().y, atan2(-_front.x, -_front.z), smoothstep(0.25, 1.2, _pt))
			_put(Transform3D(Basis(Vector3.UP, yaw), _from.origin.lerp(_sit.at, u)), dt)
			if guest.get("_action") != "pull_up":
				guest.global_position.y = _floored(guest.global_position, here.y).y
				_phase("slide")
				_pose("sit_wall")
		"slide":
			_put(_from, dt)
			_step_to(_stand, -(_sit.away as Vector3), dt)
			if _pt > HOLD_T:
				_pose("free_wrist")
			if _pt > SLIDE_T:
				_unstep()
				_ph = "done"
				if _who == p:
					_seated()

# From face to face (u = 0) to the shoulder (1), in an arc round the helper's right side; their left arm stays with the helper.
func _arc(u: float) -> Transform3D:
	var fwd: Vector3 = Character._ahead(_who)
	var yaw := lerp_angle(atan2(_front.x, _front.z), atan2(fwd.x, fwd.z), u)
	var a := atan2(_off.x, _off.y) * u
	var r := lerpf(APART, _off.length(), u) + 0.16 * sin(PI * u)
	var b := Basis(Vector3.UP, yaw)
	return Transform3D(Basis(Vector3.UP, yaw + lerpf(PI, float((Character.LEAN_AT_1P if _who == _player() else Character.LEAN_AT)["yaw"]), u)), _who.global_position + b * Vector3(-sin(a) * r, 0, cos(a) * r))

# On the floor there, whatever the helper stands on.
func _put(x: Transform3D, dt: float) -> void:
	var y := _floored(x.origin, _who.global_position.y).y
	_gy = y if absf(y - _gy) > 0.5 else lerpf(_gy, y, 1.0 - exp(-18.0 * dt))
	x.origin.y = _gy
	guest.global_transform = x

# A narrow door or a wall on their side: they fall back behind the helper's shoulder until there is room again.
func _room_for(dt: float) -> void:
	var fwd: Vector3 = Character._ahead(_who)
	var right := fwd.cross(Vector3.UP)
	var space := guest.get_world_3d().direct_space_state
	var room := 0.75
	for f: float in [0.45, 0.2, -0.05, -0.35]:
		var from := _who.global_position + Vector3(0, 0.9, 0)
		var to := from + fwd * f
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1)).is_empty():
			continue
		for h: float in [-0.4, 0.45]:
			var a := to + Vector3(0, h, 0)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + right * 0.75, 1 | 1 << 11))   # walls and open door leaves
			if not hit.is_empty():
				room = minf(room, a.distance_to(hit["position"]))
	var place := _place()
	var x := clampf(room - 0.25, 0.14, place.x)
	if _who == _player():   # he does not see them fall back, only a head swinging through the view: closer is enough
		_off.x = lerpf(_off.x, clampf(room - 0.12, 0.34, place.x), 1.0 - exp(-8.0 * dt))
		return
	var want := Vector2(x, lerpf(-0.60, place.y, smoothstep(place.x - 0.12, place.x, x)))
	_off = _off.lerp(want, 1.0 - exp(-(9.0 if want.x < _off.x else 3.5) * dt))

# Now and then both of them sway, or the guest has something to say.
func _antics(dt: float) -> void:
	var v := Vector2(_who.get("velocity").x, _who.get("velocity").z).length()
	if v < 0.4:
		return
	_trip -= dt
	_talk -= dt
	if _trip <= 0.0 and _off.x > _place().x - 0.06:
		_trip = _rng.randf_range(4.5, 9.0)
		_pose("stumble")
	if _talk <= 0.0:
		_talk = _rng.randf_range(MUMBLE.x, MUMBLE.y)
		var near := guest.global_position.distance_to(_player().global_position)
		if near > 5.0:
			return
		if _rng.randf() < 0.5:
			Sfx.play(guest, "burp_small", -7.0, _rng.randf_range(1.15, 1.35))
		elif _who == _player():
			_flash(LINES[_rng.randi() % LINES.size()], 2.5)

func _flash(text: String, secs: float) -> void:
	Net.flash(_player(), text, secs)

# The helper takes the last steps by himself: the player through player.gd lean_to, a flatmate here.
func _step_to(at: Vector3, look: Vector3, dt: float) -> void:
	if _who.is_in_group("player"):
		_who.set("lean_to", at)
		if _ph in ["bring", "step", "hoist"]:   # turned to the wall, where they are going to sit
			_who.rotation.y = lerp_angle(_who.rotation.y, atan2(-look.x, -look.z), 1.0 - exp(-5.0 * dt))
		return
	var d := _flat(at - _who.global_position)
	var go := minf(d.length(), 1.2 * dt)
	if d.length() > 0.01:
		var to := _who.global_position + d.normalized() * go
		_who.global_position = _floored(to, to.y)
	_who.set("anim_speed", go / maxf(dt, 0.001) if d.length() > 0.03 else 0.0)
	if look.length() > 0.05:
		_who.rotation.y = lerp_angle(_who.rotation.y, atan2(look.x, look.z), 1.0 - exp(-7.0 * dt))

func _unstep() -> void:
	if _who != null and is_instance_valid(_who) and _who.is_in_group("characters"):
		_who.set("anim_speed", -1.0)

# Height of the stair tread at a point (house_builder.gd _flight: 8 steps, collision is only a ramp), NAN off the stairs.
func _tread(p: Vector3) -> float:
	var s: Array = L.STAIRWELL
	var land: float = float(s[0]) + (float(s[2]) - float(s[0])) * 0.27
	if p.x < land or p.x > float(s[2]) or p.z < float(s[1]) or p.z > float(s[3]):
		return NAN
	var south := p.z > (float(s[1]) + float(s[3])) * 0.5
	var q := (p.x - land) / (float(s[2]) - land)   # 0 at the landing
	var out := NAN
	for lvl in L.LEVELS.size() - 1:
		var half: float = float(L.HEIGHTS[lvl]) * 0.5
		var y: float = L.base(lvl) + (half * (floorf((1.0 - q) * 8.0) + 0.75) / 8.0 if south else half + half * (floorf(q * 8.0) + 0.75) / 8.0)
		if absf(y - p.y) < 0.6 and (is_nan(out) or absf(y - p.y) < absf(out - p.y)):
			out = y
	return out

# Is this a place to sit it off? The player may take them to any balcony or anywhere outside, a flatmate to the goal.
func _there(p: Vector3) -> bool:
	var room: String = Rooms.room_at(p)
	var s: Array = L.STAIRWELL   # belongs to no room either
	if room == "" and p.x > float(s[0]) and p.x < float(s[2]) and p.z > float(s[1]) and p.z < float(s[3]):
		return false
	if state == "player":
		return room.ends_with(":Balcony") or (room == "" and p.y < 1.0)
	if goal_name == "Nico's balcony":
		return room == "1:Balcony"
	return room == "" and p.y < 1.0 and Vector2(p.x - goal.x, p.z - goal.z).length() < 5.0

# Dragged into the open: the nearest wall will do, at first only one close by (in the doorway it is still hidden).
func _outside(dt: float) -> bool:
	_look -= dt
	if _look > 0.0 or _drag == null or _drag.ph != "walk":
		return false
	_look = 0.15
	var hips: Vector3 = _drag.puck.global_position
	if not _there(hips):
		_out = 0.0
		return false
	_out += 0.15
	var w := _wall_near(hips, 1.7 if _out < 0.7 else 3.0)
	if w.is_empty() or not _drag.near(w.at):
		return false
	_sit = w
	return true

# Up against the wall and down it. The player's part runs by itself.
func _set_down() -> void:
	_stand = _floored((_sit.at as Vector3) + (_sit.away as Vector3) * APART, _who.global_position.y)
	_front = -(_sit.away as Vector3)
	if _who != _player():
		_phase("bring")
		return
	_drop_drag(false)
	_gy = guest.global_position.y
	_who.set("lean_lock", true)
	_who.set("lean_to", _stand)
	_phase("step")

# They sit: the job is done.
func _seated() -> void:
	var p := _player()
	_drop_drag(true)
	if p.leaning == guest:
		p.lean_on(null)
	_pose("lean_on", [null])
	guest.velocity = Vector3.ZERO
	_brain(guest).recover_t = RECOVER
	_reset(false)
	Net.as_player(p, jobs.complete.bind(ID, true))

# At once, without the walk there (the tutorial's shortcut): against the nearest wall or railing, then they sober up by themselves (brain.gd).
func _arrive() -> void:
	var space := guest.get_world_3d().direct_space_state
	var here: Vector3 = _who.global_position
	var best := 3.0
	var at := guest.global_position
	var away := Vector3.ZERO
	for k in 16:
		var dir := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * k / 16.0)
		var from := here + Vector3(0, 0.6, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * 3.0, 1))
		if not hit.is_empty():
			var d := from.distance_to(hit["position"])
			var q := here + dir * maxf(d - 0.3, 0.0)
			var n: Vector3 = _crowd().closest(q)
			if d < best and Vector2(n.x - q.x, n.z - q.z).length() < 0.45:
				best = d
				at = q
				away = -dir
	var g := guest
	var p := _player()
	_drop_drag(true)
	if p.leaning == g:
		p.lean_on(null)
	_pose("lean_on", [null])
	_unstep()
	g.global_position = _floored(at, here.y)
	g.velocity = Vector3.ZERO
	if away != Vector3.ZERO:
		g.rotation.y = atan2(away.x, away.z)
	_pose("sit_wall")
	_brain(g).recover_t = RECOVER
	_reset(false)
	Net.as_player(p, jobs.complete.bind(ID, true))

func _drop_drag(seated: bool) -> void:
	if _drag != null and is_instance_valid(_drag):
		_drag.end(seated)
	_drag = null

# Forget the job; `release` puts the guest back on their feet (called off).
func _reset(release: bool) -> void:
	_drop_spot()
	_drop_drag(false)
	_unstep()
	_ph = ""
	var p := _player()
	if p != null and _who == p and not is_instance_valid(guest):
		p.lean_on(null)
	if guest != null and is_instance_valid(guest):
		if p != null and p.get("leaning") == guest:
			p.lean_on(null)
		if release and _brain(guest).down:
			guest.global_position = _floored(guest.global_position, guest.global_position.y)
			_brain(guest).drunk = 40.0
			_brain(guest).revive()
			_brain(guest).free_mind()
		else:
			_pose("free_wrist")
	state = ""
	guest = null
	_who = null

func _process(dt: float) -> void:
	for player: Variant in carries.keys():
		_carry_step(player, dt)
	if state == "":
		_watch(dt)
		return
	var c := _crowd()
	if guest == null or not is_instance_valid(guest) or c.is_gone(guest) or not _brain(guest).down:   # sent home
		_reset(false)
		jobs.complete(ID, false)
		return
	var party := get_tree().get_first_node_in_group("party")
	var p := _player()
	if state == "player":
		if Net.state(p).busy or (party != null and not party.hands_free(p)) or p.frozen or p.talk_to != null or p.leaning != guest \
				or (p.held != null and is_instance_valid(p.held)):
			if _ph == "slide":
				_seated()
			else:
				_let_go()
			return
		_follow(dt)
		if _outside(dt):
			_set_down()
	elif state == "helper" and _who != null and _ph != "done":
		if not is_instance_valid(_who):
			_lie()
			return
		_follow(dt)

# Nothing running: now and then somebody over the top lies down.
func _watch(dt: float) -> void:
	_wait -= dt
	_t -= dt
	if _t > 0.0 or _wait > 0.0:
		return
	_t = 1.0
	var party := get_tree().get_first_node_in_group("party")
	if not jobs.events or Settings.practice or Garage.all_busy() \
			or (party != null and (party.raided or not Net.players().any(func(p: Node) -> bool: return party.hands_free(p)))) or not can_start(ID):
		return
	var g := _drunkest(Brain.TOO_DRUNK)
	if g == null:
		_waited = 0.0
		return
	if _fit(g.global_position, g):
		jobs.start(ID)
		return
	_waited += 1.0
	if _waited >= 8.0:   # walk over to some free floor first
		_waited = -20.0
		var at := _spot_near(g.global_position, g, 1.0, 6.0)
		if at != Vector3.INF:
			var b := _brain(g)
			b.walk_to(at, func(_ok: bool) -> void: b.free_mind.call_deferred())

# The paramedics take them (party/ambulance.gd): the job is over, the guest stays on the floor as they are. null = nobody
# lies there, or somebody is helping already.
func hand_over() -> CharacterBody3D:
	if state != "down" or guest == null or not is_instance_valid(guest):
		return null
	var g := guest
	_drop_spot()
	state = ""
	guest = null
	_who = null
	jobs.complete(ID, false)
	return g

# ---------- guide ----------

func guide_targets(_id: String) -> Array:
	if state == "down" and _spot != null:
		return [_spot]
	if state == "player":
		return [{"label": "Walk them to %s" % goal_name}]
	return []

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if state != "down":
		return []
	return [{"id": ID, "label": "Get the drunk some fresh air", "stops": [
		{"at": _stand_at(guest.global_position + guest.global_basis.z), "face": guest.global_position, "secs": 0.0, "carry": "", "wait": _helper_lift},
		{"at": goal, "secs": 0.3, "carry": "", "wait": _helper_down, "report": true}]}]

func helper_begin(id: String) -> void:
	state = "helper"
	_who = null
	_drop_spot()
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], guest.global_position)

# The flatmate is there: the drunk gets up onto their shoulder; 1 = up, off they go.
func _helper_lift(_dt: float) -> int:
	var c := _crowd()
	if state != "helper" or c.get("flatmates") == null:
		return -1
	if _who == null:
		var who: CharacterBody3D = c.flatmates.character(str(jobs.claimed.get(ID, "")))
		if who == null:
			return -1
		_hang_on(who)
		jobs.set_step(ID, "%s is taking them to %s" % [jobs.claimed[ID], goal_name], goal)
	return 0 if _rising() else 1

# At the wall: 1 = they sit. One who is going to fail does not get that far.
func _helper_down(_dt: float) -> int:
	if state != "helper" or _who == null:
		return -1
	var b := _brain(_who)
	if _sit.is_empty() or (b != null and b.errand.get("fails", false)):
		return 1
	if _ph == "walk":
		_set_down()
	return 1 if _ph == "done" else 0

func helper_finish(_id: String) -> void:
	if state != "helper":
		return
	if _ph == "done":
		_seated()
		return
	if _who == null:
		_who = guest
	_arrive()

func helper_fail(_id: String) -> void:
	if state != "helper":
		return
	_pose("lean_on", [null])
	_unstep()
	_lie()

# ---------- co-op: a blacked-out friend ----------

# The job object drag_guest.gd talks to while the body is a player's.
class Carry extends Node:
	var job: Node
	var by: Node
	var player: Node
	var drag: Node
	var proxy: CharacterBody3D
	var _ph := "pick"
	var out := 0.0     # s in the fresh air

	func _crowd() -> Node:
		return job._crowd()

	func _tread(p: Vector3) -> float:
		return job._tread(p)

	func _flash(text: String, secs: float) -> void:
		Net.flash(by, text, secs)

	func _antics(_dt: float) -> void:
		pass

func can_drag(player: Node) -> bool:
	return Net.running and Net.is_host() and player != null and is_instance_valid(player) and not carries.has(player)

func dragged_by(player: Node) -> Node:
	return carries[player].by if carries.has(player) else null

func drag_player(who: Node, player: Node) -> bool:
	if not can_drag(player) or who == null or who == player or carries.has(who):
		return false
	var party := get_tree().get_first_node_in_group("party")
	if Net.state(who).busy or (party != null and not party.hands_free(who)) or who.frozen or who.leaning != null:
		return false
	if who.held != null and is_instance_valid(who.held):
		Net.flash(who, "Your hands are full", 2.0)
		return false
	var c := Carry.new()
	c.job = self
	c.by = who
	c.player = player
	add_child(c)
	var p := Character.new()   # lies where they are
	p.setup(Looks.look(int(Net.roster[Net.id_of(player)].look)))
	p.add_to_group("bodies")
	p.set_meta("net_local", true)
	p.set_meta("shoe", c)   # (they keep their shoes on)
	get_tree().current_scene.add_child(p)
	p.global_position = player.global_position
	p.rotation.y = player.rotation.y + PI
	p.collision_layer = 0
	p.collision_mask = 0
	p.set_physics_process(false)
	p.lie_down()
	p.set("_at", 2.2)
	p.call("_process", 0.001)
	p.set("_snap_w", 0.0)
	p.call("_process", 0.001)
	p.visible = not Net.is_local(player)
	if not Net.is_local(player):
		player.body.visible = false
		player.set_physics_process(false)   # their node goes with the body
	c.proxy = p
	carries[player] = c
	who.lean_on(player)   # slower, no sprint
	who.lean_off = release_player.bind(player)
	c.drag = Drag.new()
	c.drag.player_id = Net.id_of(player)
	c.drag.drop_after = false
	c.add_child(c.drag)
	c.drag.start(c, who, p)
	picked_up.emit(player, who)
	return true

func _carry_step(player: Variant, dt: float) -> void:
	var c: Carry = carries[player]
	if not is_instance_valid(player) or not is_instance_valid(c.by):
		release_player(player)
		return
	var party := get_tree().get_first_node_in_group("party")
	var by: Node = c.by
	if Net.state(by).busy or (party != null and not party.hands_free(by)) or by.frozen or by.talk_to != null or by.leaning != player \
			or (by.held != null and is_instance_valid(by.held)):
		release_player(player)
		return
	var hips: Vector3 = c.drag.puck.global_position
	if Net.is_local(player):
		Drag.own_view(player, hips, (c.proxy.joints["neck"] as Node3D).global_position, by.global_position)
	else:
		player.global_position = hips
	if c._ph == "walk":   # (drag_guest sets it once they are up by the wrists)
		c.out = c.out + dt if _outdoors(hips) else 0.0
		if c.out > 0.3:
			release_player(player, true)

# A balcony or anywhere outside.
func _outdoors(p: Vector3) -> bool:
	var room: String = Rooms.room_at(p)
	var s: Array = L.STAIRWELL
	if room == "" and p.x > float(s[0]) and p.x < float(s[2]) and p.z > float(s[1]) and p.z < float(s[3]):
		return false
	return room.ends_with(":Balcony") or (room == "" and p.y < 1.0)

func stop_player_drag(player: Node) -> void:
	release_player(player)

func release_player(player: Variant, aired := false) -> void:
	if not carries.has(player):
		return
	var c: Carry = carries[player]
	carries.erase(player)
	var hips: Vector3 = c.drag.puck.global_position
	c.drag.end(false)
	if is_instance_valid(c.by) and c.by.leaning == player:
		c.by.lean_on(null)
	c.proxy.queue_free()
	c.queue_free()
	if not is_instance_valid(player):
		return
	if Net.is_local(player):
		player.global_position = hips
		player.cam.position = Vector3(0, 1.6, 0)
		player.cam.rotation = Vector3.ZERO
	else:
		player.body.visible = true
		player.set_physics_process(true)
		player.teleport(hips)
	if aired:
		fresh_air.emit(player)
	else:
		let_go.emit(player)

# A friend's click while dragging (guest or player).
func net_let_go() -> void:
	var who := Net.who()
	if state == "player" and _who == who:
		_let_go()
	for player: Variant in carries.keys():
		if carries[player].by == who:
			release_player(player)

func _gone(peer: int, _name: String) -> void:
	var p := Net.player(peer)
	if p == null:
		return
	if state == "player" and _who == p:
		_let_go()
	for player: Variant in carries.keys():
		if player == p or carries[player].by == p:
			release_player(player)
