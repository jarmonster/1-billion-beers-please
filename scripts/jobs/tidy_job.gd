# Job "tidy": empty bottles stand around one party room or hallway (group tidy_empties). Click each to collect it (no
# hand needed), then click the crate. A flatmate can do it (helper_tasks): a few stops, bottles vanish, then the crate.
# Quick lobby (Settings.quick): empties and crate stand there without a job, again after each time; put-down bottles go, too.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Rooms = preload("res://scripts/rooms.gd")
const L = preload("res://scripts/house_layout.gd")
const Zone = preload("res://scripts/games/zone.gd")
const Garage = preload("res://scripts/garage.gd")

const ID := "tidy"
const AREAS := ["1:Room 5", "2:Living room", "0:Hallway", "1:Hallway"]
const COUNT := Vector2i(6, 9)

var random := true
var jobs: Node
var _bottles: Array[Node3D] = []   # still standing around
var _crate: Node3D
var _total := 0
var _groups: Array = []            # per helper stop: the bottles cleared there
var _helped := false
var _room := Vector3.ZERO
var _retry := 0.0                  # quick lobby: s until the next try to set them up

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_clear())

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func can_start(_id: String) -> bool:
	var c := _crowd()
	return (_crate == null or Settings.quick) and c != null and c.ready_nav

func start(_id: String) -> void:
	_clear()   # (the quick lobby's)
	var areas := AREAS.duplicate()
	areas.shuffle()
	var found: Array[Vector3] = []
	var crate_at := Vector3.INF
	for key: String in areas:
		found.clear()
		crate_at = _find(key, found, 0.3, true)
		if crate_at == Vector3.INF:
			continue
		var want := randi_range(COUNT.x, COUNT.y)
		for _i in 600:
			if found.size() >= want:
				break
			var p := _candidate(key)
			if p != Vector3.INF and p.distance_to(crate_at) > 0.6 \
					and found.all(func(q: Vector3) -> bool: return q.distance_to(p) > 0.5):
				found.append(p)
		if found.size() >= COUNT.x:
			_room = Rooms.centre(key)
			break
	if found.size() < COUNT.x or crate_at == Vector3.INF:
		jobs.complete.call_deferred(ID, true)
		return
	_crate = Catalog.make("beer_crate")
	for body: Node in _crate.find_children("*", "CollisionObject3D", true, false):
		body.free()   # the navmesh does not know it: nobody may get stuck
	jobs.get_parent().add_child(_crate)
	_crate.global_position = crate_at
	for p: Vector3 in found:
		var b: Node3D = Catalog.make("beer_bottle")
		b.add_to_group("tidy_empties")
		jobs.get_parent().add_child(b)
		b.global_position = p
		_bottles.append(b)
	_total = _bottles.size()
	_helped = false
	_offer()
	_update()

# ---------- where they stand ----------

func _find(key: String, taken: Array[Vector3], radius: float, floor_only: bool) -> Vector3:
	for _i in 300:
		var p := _candidate(key, radius, floor_only)
		if p != Vector3.INF and taken.all(func(q: Vector3) -> bool: return q.distance_to(p) > 0.5):
			return p
	return Vector3.INF

# A random spot in the room: the floor beside a wall or the top of a piece of furniture, else INF.
func _candidate(key: String, radius := 0.05, floor_only := false) -> Vector3:
	var r := Rooms.rect(key)
	var lvl := Rooms.level_of(key)
	var base: float = L.base(lvl)
	var x := randf_range(float(r[0]) + 0.2, float(r[2]) - 0.2)
	var z := randf_range(float(r[1]) + 0.2, float(r[3]) - 0.2)
	if randf() < 0.5:   # hug one side
		match randi() % 4:
			0: x = float(r[0]) + randf_range(0.15, 0.4)
			1: x = float(r[2]) - randf_range(0.15, 0.4)
			2: z = float(r[1]) + randf_range(0.15, 0.4)
			_: z = float(r[3]) - randf_range(0.15, 0.4)
	var at := Vector2(x, z)
	var s: Array = L.STAIRWELL
	if Rect2(float(s[0]), float(s[1]), float(s[2]) - float(s[0]), float(s[3]) - float(s[1])).grow(0.4).has_point(at):
		return Vector3.INF
	for w: Array in L.LEVELS[lvl].walls:
		var a := Vector2(w[0], w[1])
		var dir := (Vector2(w[2], w[3]) - a).normalized()
		for o: Array in w[5]:
			if str(o[2]).contains("door"):
				var from := a + dir * float(o[0])
				if Geometry2D.get_closest_point_to_segment(at, from, from + dir * float(o[1])).distance_to(at) < 0.8:
					return Vector3.INF
	var space: PhysicsDirectSpaceState3D = (jobs.get_parent() as Node3D).get_world_3d().direct_space_state
	var y := INF
	for d: Vector3 in [Vector3.ZERO, Vector3(0.07, 0, 0), Vector3(-0.07, 0, 0), Vector3(0, 0, 0.07), Vector3(0, 0, -0.07)]:
		var from := Vector3(x, base + 1.45, z) + d
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 1.7, 0), 1))
		if hit.is_empty() or hit["collider"] is CharacterBody3D or (hit["normal"] as Vector3).y < 0.9:
			return Vector3.INF
		var hy: float = (hit["position"] as Vector3).y
		if y == INF:
			y = hy
		if absf(hy - y) > 0.02:
			return Vector3.INF
	var h := y - base
	var on_floor := absf(h) < 0.08
	if not on_floor and (floor_only or h < 0.35 or h > 1.15):
		return Vector3.INF
	var p := Vector3(x, y, z)
	if Zone.blocks(jobs.get_tree(), p, maxf(radius, 0.12)):   # beer pong and rage cage need their room
		return Vector3.INF
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = 1
	q.transform = Transform3D(Basis(), p + Vector3(0, radius + 0.06, 0))
	if not space.intersect_shape(q, 1).is_empty():
		return Vector3.INF
	if on_floor:   # along a wall, not in the middle of the room
		var walled := false
		for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var from := p + Vector3(0, 0.15, 0)
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * (radius + 0.45), 1)).is_empty():
				walled = true
				break
		if not walled:
			return Vector3.INF
	var near: Vector3 = _crowd().closest(Vector3(x, base, z))
	if Vector2(near.x - x, near.z - z).length() > 1.1 or absf(near.y - base) > 0.3 or not _crowd().reachable(near):
		return Vector3.INF
	return p

# ---------- the player ----------

func _offer() -> void:
	_drop_spots()
	for b in _bottles:
		Hotspot.make(b, Vector3(0.2, 0.32, 0.2), Vector3(0, 0.15, 0), _collect.bind(b), "Collect the empty")
	Hotspot.make(_crate, Vector3(0.55, 0.45, 0.55), Vector3(0, 0.2, 0), _finish, "Empties crate")

func _drop_spots() -> void:
	for n: Node3D in _bottles + ([_crate] if _crate != null else []):
		var spot := n.get_node_or_null("Hotspot")
		if spot != null:
			spot.free()

func _sfx(at: Vector3) -> void:
	Garage.sfx(get_tree(), "clink", at)

func _remove(b: Node3D) -> void:
	if not _bottles.has(b):
		return
	_bottles.erase(b)
	_sfx(b.global_position)
	b.queue_free()

func _collect(b: Node3D) -> void:
	_remove(b)
	_update()

func _finish() -> void:
	if not _bottles.is_empty():
		Net.flash(Net.who(), "%d still standing around" % _bottles.size(), 2.0)
		return
	_sfx(_crate.global_position)
	if Settings.quick and not jobs.active.has(ID):
		_clear()   # a new handful follows (_process)
	jobs.complete(ID, true)

func _update() -> void:
	var text := "Empties %d/%d" % [_total - _bottles.size(), _total]
	var where := _crate.global_position
	if _bottles.is_empty():
		text += Settings.pad(": click the crate", ": tap the crate")
	else:
		var p := Net.who() as Node3D
		where = _bottles[0].global_position
		if p != null:
			for b in _bottles:
				if b.global_position.distance_to(p.global_position) < where.distance_to(p.global_position):
					where = b.global_position
	jobs.set_step(ID, text, where)

func _clear() -> void:
	for b in _bottles:
		b.queue_free()
	_bottles.clear()
	_groups.clear()
	if _crate != null:
		_crate.queue_free()
		_crate = null

# For the tutorial's guide: the nearest bottle, then the crate.
func guide_targets(_id: String) -> Array:
	if _crate == null:
		return []
	if _bottles.is_empty():
		return [_crate]
	var p := Net.who() as Node3D
	var best := _bottles[0]
	for b in _bottles:
		if b.global_position.distance_to(p.global_position) < best.global_position.distance_to(p.global_position):
			best = b
	return [best]

# ---------- quick lobby ----------

func _process(dt: float) -> void:
	if not Settings.quick or not Net.going:
		return
	_retry -= dt
	if _crate == null and _retry <= 0.0:
		_retry = 1.0
		if can_start(ID):
			start(ID)
	for n: Node in get_tree().get_nodes_in_group("empties"):   # put down by somebody
		if n is Node3D and not n.is_queued_for_deletion() and n.get_node_or_null("Hotspot") == null:
			Hotspot.make(n, Vector3(0.2, 0.32, 0.2), Vector3(0, 0.15, 0), _take_away.bind(n), "Collect the empty")

func _take_away(n: Node3D) -> void:
	_sfx(n.global_position)
	n.queue_free()

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if _crate == null or _helped:
		return []
	var sorted := _bottles.duplicate()
	var mid := _room
	sorted.sort_custom(func(a: Node3D, b: Node3D) -> bool:   # neighbours end up in the same stop
		return atan2(a.global_position.z - mid.z, a.global_position.x - mid.x) < atan2(b.global_position.z - mid.z, b.global_position.x - mid.x))
	_groups = []
	var stops := []
	var n := mini(3, sorted.size())
	for i in n:
		var group: Array = sorted.slice(i * sorted.size() / n, (i + 1) * sorted.size() / n)
		_groups.append(group)
		stops.append({"at": (group[group.size() / 2] as Node3D).global_position, "secs": 5.0, "carry": "beer_bottle"})
	stops.append({"at": _crate.global_position, "secs": 3.0, "carry": ""})
	return [{"id": ID, "label": "Collect the empties", "stops": stops}]

func helper_begin(id: String) -> void:
	_helped = true
	_drop_spots()
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _crate.global_position)

func helper_step(_id: String, i: int) -> void:
	if _helped and i < _groups.size():
		for b: Variant in _groups[i]:
			if is_instance_valid(b):
				_remove(b)

func helper_finish(_id: String) -> void:
	if _crate == null:
		return
	_sfx(_crate.global_position)
	jobs.complete(ID, true)

func helper_fail(_id: String) -> void:
	if _crate == null:
		return
	_helped = false
	_offer()
	_update()
