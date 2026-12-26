# A conversation that stays in view (talk_job.gd, police.gd questions, neighbours_job.gd).
# var s := TalkStage.stage(player, npc): the player stands (player.hold_talk), the other one glides to a place with a
# free line from the eye to their face and chest (walls, furniture, doors, people), 0.9-1.2 m away on the same floor,
# and is held there; bystanders in the line step aside (crowd.keep_clear, never while the police use it). Only in a
# corner without any such place the player is moved too (at most 0.5 m). npc_moves false (the neighbours): the other one
# stays, only the player may shift.
# TalkStage.release(s) puts everything back. It also lets go by itself: they are gone, the police, the night is over,
# blackout, somebody else takes the player's view, the scene changes.
extends Node

const L := preload("res://scripts/house_layout.gd")
const SOLID := 1 | 1 << 11   # walls, furniture, door leaves (police.gd)
const EYE := 1.6
const HEAD := 1.6            # x the other one's height
const CHEST := 1.1
const NEAR_LINE := 0.33      # m: nobody else this close to the line of sight
const GLIDE := 0.35          # s
const JUMP_FROM := 1.6       # m: further than that they fade in instead
const SHIFT := [0.25, 0.48]  # m the player may be moved
const DISTS := [1.05, 0.95, 1.17]
# [height difference, navmesh slack, min distance, max distance, door swings allowed]
const STRICT := [0.3, 0.15, 0.9, 1.2, false]
const LOOSE := [0.65, 0.25, 0.82, 1.35, true]

static var _doors: Array = []

var player: CharacterBody3D
var npc: CharacterBody3D
var moves := true
var _from := Vector3.ZERO    # glide of the other one
var _to := Vector3.ZERO
var _t := 1.0
var _fade := false
var _pfrom := Vector3.INF    # glide of the player
var _pto := Vector3.ZERO
var _held_brain: Node = null
var _phys := true
var _mask := 0
var _cleared := false        # keep_clear is ours
var _check := 0.0
var _blocked := 0.0
var _done := false

static func stage(player_: CharacterBody3D, npc_: CharacterBody3D, npc_moves := true) -> Node:
	var s: Node = (load("res://scripts/party/talk_stage.gd") as GDScript).new()
	s.player = player_
	s.npc = npc_
	s.moves = npc_moves
	s.process_physics_priority = 10   # after everybody who might move them
	player_.get_parent().add_child(s)
	s._start()
	return s

# Untyped: the stage may be gone already.
static func release(s: Variant) -> void:
	if is_instance_valid(s):
		s._release()

# ---------- finding the place ----------

func _start() -> void:
	var police := _police()
	if police != null:
		police._find_soft(player.global_position, 5.0)
	_find_doors()
	var me := _floor(player.global_position)
	var at := npc.global_position
	if moves:
		var found := _find(me)
		if found.cost > 0:   # a corner: the player a short way over
			for r: float in SHIFT:
				for k in 8:
					var p := _player_spot(me, me + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 8.0 + player.rotation.y))
					if p == Vector3.INF:
						continue
					var other := _find(p)
					if other.cost < found.cost:
						found = other
						_pfrom = player.global_position
						_pto = p
					if found.cost == 0:
						break
				if found.cost == 0:
					break
		if found.at != Vector3.INF:
			at = found.at
		_hold_npc()
		_move_npc(at)
	elif _cost(me, npc.global_position, LOOSE, false) > 0:   # they stay: find the player a free view
		for r: float in SHIFT:
			for k in 8:
				var p := _player_spot(me, me + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 8.0 + player.rotation.y))
				if _pfrom == Vector3.INF and p != Vector3.INF and _cost(p, npc.global_position, LOOSE, false) == 0:
					_pfrom = player.global_position
					_pto = p
	_clear_way(_pto if _pfrom != Vector3.INF else me, at)
	player.hold_talk(npc)
	if _pfrom != Vector3.INF:
		player.look_at_point(at + Vector3(0, HEAD * _height(), 0))

# {"at", "cost"}: the best place for them as seen from `me` (cost 0: all is well). Where they stand, else rings around
# the player, smallest turn of the view first.
func _find(me: Vector3) -> Dictionary:
	var best := {"at": Vector3.INF, "cost": 1000000}
	var ahead := Vector3(-sin(player.rotation.y), 0, -cos(player.rotation.y))
	for rule: Array in [STRICT, LOOSE]:
		var spots: Array[Vector3] = [npc.global_position]
		for i in 19:
			var a := deg_to_rad(20.0 * ceili(i / 2.0) * (1.0 if i % 2 == 1 else -1.0))
			for r: float in DISTS:
				spots.append(me + ahead.rotated(Vector3.UP, a) * r)
		for p: Vector3 in spots:
			var q := _place(me, p, rule)
			if q == Vector3.INF:
				continue
			var c := _cost(me, q, rule, true)
			if c == 0:
				return {"at": q, "cost": 0}
			if c < int(best.cost):
				best = {"at": q, "cost": c}
	return best

# The floor point at p if they can stand there, else INF.
func _place(me: Vector3, p: Vector3, rule: Array) -> Vector3:
	var map := player.get_world_3d().navigation_map
	var nav := NavigationServer3D.map_get_closest_point(map, Vector3(p.x, me.y, p.z))
	var slack: float = rule[1]
	if Vector2(nav.x - p.x, nav.z - p.z).length() > slack:
		return Vector3.INF
	var q := _floor(Vector3(p.x, nav.y + 0.1, p.z))
	var d := Vector2(q.x - me.x, q.z - me.z).length()
	if absf(q.y - me.y) > float(rule[0]) or d < float(rule[2]) or d > float(rule[3]) or not _fits(q, 0.24):
		return Vector3.INF
	var way := 0.0   # not the other side of a railing or a thin wall
	var path := NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, me), nav, true)
	for i in range(1, path.size()):
		way += path[i].distance_to(path[i - 1])
	return q if way < d + 0.6 else Vector3.INF

# How much is wrong with them at q: 100 a line into a wall, 10 a line through somebody, 1 a door that could swing in.
func _cost(me: Vector3, q: Vector3, rule: Array, bodies: bool) -> int:
	var eye := me + Vector3(0, EYE, 0)
	var h := _height()
	var side := Vector3(q.z - me.z, 0, me.x - q.x).normalized() * 0.11
	var head := q + Vector3(0, HEAD * h, 0)
	var people := _people(q)
	var c := 0
	for to: Vector3 in [head, head + side, head - side, q + Vector3(0, CHEST * h, 0)]:
		if not _free(eye, to):
			c += 100
		elif _through(eye, to, people):
			c += 10
	if bodies and people.any(func(o: Vector3) -> bool: return Vector2(o.x - q.x, o.z - q.z).length() < 0.42 and absf(o.y - q.y) < 1.0):
		c += 10
	if not rule[4] and _door_near(me, q):
		c += 1
	return c

func _free(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, SOLID)
	q.hit_from_inside = true
	var police := _police()
	return player.get_world_3d().direct_space_state.intersect_ray(q).is_empty() and (police == null or not police._soft_hit(a, b))

# Feet of everybody else around `at` (heroes, extras, table players, officers).
func _people(at: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if c != npc and c != player.leaning and c.visible and c.global_position.distance_to(at) < 3.0:
			out.append(c.global_position)
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null and crowd.field != null:
		for i: int in crowd.field.near(at, 3.0):
			out.append(crowd.field.extra_pos(i))
	return out

func _through(eye: Vector3, to: Vector3, people: Array[Vector3]) -> bool:
	var a := Vector2(eye.x, eye.z)
	var d := Vector2(to.x, to.z) - a
	for o: Vector3 in people:
		var k := clampf((Vector2(o.x, o.z) - a).dot(d) / maxf(d.length_squared(), 0.001), 0.0, 1.0)
		var y := lerpf(eye.y, to.y, k)
		if k > 0.05 and k < 0.97 and y > o.y and y < o.y + 1.9 and (a + d * k).distance_to(Vector2(o.x, o.z)) < NEAR_LINE:
			return true
	return false

func _floor(p: Vector3) -> Vector3:
	var hit := player.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p - Vector3(0, 1.2, 0), SOLID))
	return p if hit.is_empty() else Vector3(p.x, hit.position.y, p.z)

# A body of radius r fits at floor point p (from knee height, so stair steps don't count).
func _fits(p: Vector3, r: float) -> bool:
	var body := CapsuleShape3D.new()
	body.radius = r
	body.height = 1.45
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.05, 0))
	q.collision_mask = SOLID
	return player.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _player_spot(me: Vector3, p: Vector3) -> Vector3:
	var map := player.get_world_3d().navigation_map
	var nav := NavigationServer3D.map_get_closest_point(map, p)
	if Vector2(nav.x - p.x, nav.z - p.z).length() > 0.3:
		return Vector3.INF
	var q := _floor(p)
	if absf(q.y - me.y) > 0.3 or not _fits(q, 0.3) or not _free(me + Vector3(0, 0.9, 0), q + Vector3(0, 0.9, 0)):
		return Vector3.INF
	return q

static func _leaf(d: Node3D) -> Node3D:
	return d.get("leaf") as Node3D

func _find_doors() -> void:
	if _doors.is_empty() or not is_instance_valid(_doors[0]):
		_doors = get_tree().root.find_children("*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return "leaf" in n and "sign_" in n and "centre" in n)

# Could a door leaf swing into the line me -> q?
func _door_near(me: Vector3, q: Vector3) -> bool:
	for d: Variant in _doors:
		if not is_instance_valid(d):
			continue
		var hinge: Vector3 = _leaf(d).global_position
		if absf(hinge.y - me.y) > 1.0 or hinge.distance_to(me) > 3.0:
			continue
		var w: float = ((_leaf(d).get_child(0) as CollisionShape3D).shape as BoxShape3D).size.x
		var h := Vector2(hinge.x, hinge.z)
		if Geometry2D.get_closest_point_to_segment(h, Vector2(me.x, me.z), Vector2(q.x, q.z)).distance_to(h) < w:
			return true
	return false

func _height() -> float:
	var m: Variant = npc.get("model")
	return (m as Node3D).scale.y if m is Node3D else 1.0

# ---------- holding ----------

func _hold_npc() -> void:
	var b := npc.get_node_or_null("Brain")
	if b != null and not b._still and not b.down:
		b.hold_still(true)
		_held_brain = b
	_phys = npc.is_physics_processing()
	npc.set_physics_process(false)
	_mask = npc.collision_mask
	npc.velocity = Vector3.ZERO
	npc.set("move_dir", Vector3.ZERO)
	_to = npc.global_position

func _move_npc(at: Vector3) -> void:
	_from = npc.global_position
	_to = at
	var d := _from.distance_to(_to)
	if d < 0.02:
		return
	_t = 0.0
	_fade = d > JUMP_FROM or not _free(_from + Vector3(0, 0.5, 0), _to + Vector3(0, 0.5, 0))
	if _fade:   # through a wall or across the room: they are simply there, fading in
		npc.global_position = _to
		npc.set_ghost(1.0)
	else:
		npc.anim_speed = d / GLIDE / npc.model.scale.x

func _police() -> Node:
	var party := get_tree().get_first_node_in_group("party")
	return party.get_node_or_null("police") if party != null else null

# Bystanders out of the line (crowd.keep_clear has one user: not while the police or the ambulance are about).
func _clear_way(me: Vector3, q: Vector3) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	var police := _police()
	var party := get_tree().get_first_node_in_group("party")
	if crowd == null or crowd.field == null or (crowd._kept and not _cleared) or (police != null and police._visiting) \
			or (party != null and party.stage == "ambulance"):
		return
	var short := q.move_toward(me, 0.5)
	var pts := PackedVector2Array()
	for p: Vector3 in [me, short]:
		for k in 8:
			pts.append(Vector2(p.x, p.z) + Vector2(NEAR_LINE + 0.2, 0).rotated(TAU * k / 8.0))
	crowd.keep_clear([Geometry2D.convex_hull(pts)], L.level_at(me.y + 0.3))
	_cleared = true

func _over() -> bool:
	if not is_instance_valid(player) or not is_instance_valid(npc) or not npc.is_inside_tree() or not npc.visible \
			or npc.has_meta("gone") or player.talk_to != npc:
		return true
	var b := npc.get_node_or_null("Brain")
	if b != null and b.down:
		return true
	var party := get_tree().get_first_node_in_group("party")
	var jobs := get_tree().get_first_node_in_group("jobs")
	if party == null:
		return false
	return Net.as_player(player, func() -> bool:   # co-op: the stage of whoever talks
		return party.over or party.stage in ["ending", "blackout", "ambulance"] \
			or (party.raided and party.stage != "police" and not (jobs != null and jobs.busy)))

func _physics_process(dt: float) -> void:
	if _done:
		return
	if _over():
		_release()
		return
	_t = minf(_t + dt / GLIDE, 1.0)
	var k := smoothstep(0.0, 1.0, _t)
	if _pfrom != Vector3.INF:
		var at := _pfrom.lerp(_pto, k)
		player.global_position = Vector3(at.x, player.global_position.y, at.z)
		if _t >= 1.0:
			_pfrom = Vector3.INF
	if not moves:
		return
	npc.velocity = Vector3.ZERO
	npc.global_position = _to if _fade else _from.lerp(_to, k) if _t < 1.0 else _to
	var d := player.global_position - npc.global_position
	npc.rotation.y = lerp_angle(npc.rotation.y, atan2(d.x, d.z), 1.0 - exp(-12.0 * dt))
	if _fade:
		npc.set_ghost(1.0 - _t)
	if _t < 1.0:
		return
	_fade = false
	npc.anim_speed = -1.0
	_check -= dt
	if _check > 0.0:
		return
	_check = 0.2
	var me := _floor(player.global_position)
	if _cost(me, _to, LOOSE, false) == 0:
		_blocked = 0.0
		return
	_blocked += 0.2   # a door swung, somebody walked in (or stayed there)
	if _cleared:   # walking out takes a fraction of a second: who is still there is stuck
		get_tree().get_first_node_in_group("crowd").clear_now()
	if _blocked >= 0.6:
		_blocked = 0.0
		var found := _find(me)
		if found.at != Vector3.INF and found.cost < _cost(me, _to, LOOSE, true):
			_move_npc(found.at)
			_clear_way(me, _to)

func _release() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(player) and (player.talk_to == npc or not is_instance_valid(player.talk_to)):
		player.hold_talk(null)
	if moves and is_instance_valid(npc):
		npc.set_physics_process(_phys)
		npc.collision_mask = _mask
		npc.anim_speed = -1.0
		npc.set_ghost(0.0)
	if is_instance_valid(_held_brain):
		_held_brain.hold_still(false)
	if _cleared and is_inside_tree():
		var crowd := get_tree().get_first_node_in_group("crowd")
		var police := _police()
		if crowd != null and not (police != null and police._visiting):
			crowd.keep_clear([])
	queue_free()

func _exit_tree() -> void:
	_release()
