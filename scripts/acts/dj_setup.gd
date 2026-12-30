# Act 1: the two DJs (crowd/djs.gd) carry their gear up and build it, piece by piece, while the player is busy. setup() hides
# gear, show and DJs at once; they start when the middle of the living room is free, after LATEST s at the latest
# (the crew then takes its things off it at once).
# Co-op: the DJs walk on the host; a client only lets the pieces appear (net_stand).
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Prop = preload("res://scripts/props/prop.gd")
const Film = preload("res://scripts/acts/films/film.gd")
const Rooms = preload("res://scripts/rooms.gd")

const LATEST := 100.0
const BUILD := 112.0       # s from their start until the last piece stands
const SPEED := 1.9
const WORK := 3.0          # s at a piece, at least
const DOOR := Vector3(6.4, 6.0, 6.7)                       # they come up the stairs
const MIDDLE := AABB(Vector3(6.4, 5.8, 8.3), Vector3(7.2, 2.0, 6.4))
const NET := ["net_stand"]
const ORDER := ["dj_stage", "dance_floor", "truss_gate", "led_wall", "dj_subwoofer", "dj_speaker", "dj_table", "dj_receiver", "dj_mixer", "pc_monitor"]

var acts: Node
var gear: Array = []       # still to build: [node]
var started := false
var built := false         # everything stands
var _all: Array = []       # [node]
var _layers := {}          # collision object -> its layer
var _scale := {}           # node -> its scale
var _solid: Array = []     # standing, but the player is in the way: [node]
var _djs: Array = []       # {"c", "home", "layers", "puppet", "state", "path", "len", "d", "item", "due", "wait"}
var _t := 0.0
var _t0 := 0.0
var _n := 0

func setup(a: Node) -> void:
	acts = a
	var main: Node = acts.main
	var box := AABB(Vector3(5.6, 5.8, 5.6), Vector3(11.8, 6.0, 9.4))
	for n: Node3D in get_tree().get_nodes_in_group("catalog"):
		if main.is_ancestor_of(n) and box.has_point(n.global_position + Vector3(0, 0.1, 0)) \
				and Catalog.items().get(str(n.get_meta("type", "")), {}).get("category", "") == "dj":
			_all.append(n)
	var rank := func(n: Node3D) -> int:
		var i := ORDER.find(n.get_meta("type"))
		return ORDER.size() if i < 0 else i
	_all.sort_custom(func(x: Node3D, y: Node3D) -> bool: return rank.call(x) < rank.call(y))
	for n: Node3D in _all:
		_scale[n] = n.scale
		n.visible = false
		_collide(n, false)
	gear = _all.duplicate()
	_n = gear.size()
	var crowd: Node = main.get_node("Crowd")
	for n: Node in main.get_node("House").get_children():
		if n.get("_spots") is Array and n.get("_party") != null:   # interior/party_room.gd: show off, now
			n._party = 0.0
			n._dark = false
			crowd.set_party(n.ROOM_KEY, false)
			n._process(0.0)
	var djs := crowd.get_node_or_null("DJs")
	if djs != null:
		for c: CharacterBody3D in djs.get_children():
			_djs.append({"c": c, "home": c.global_transform, "layers": Vector2i(c.collision_layer, c.collision_mask), "puppet": c.puppet,
				"state": "idle", "wait": _djs.size() * 4.0})
			c.puppet = true
			c.visible = false
			c.collision_layer = 0
			c.collision_mask = 0

func _collide(n: Node3D, on: bool) -> void:
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		var c := b as CollisionObject3D
		if not _layers.has(c):
			_layers[c] = c.collision_layer
		c.collision_layer = _layers[c] if on else 0

# Client: the host's piece number `i` of _all stands (the same order everywhere).
func net_stand(i: int) -> void:
	_stand(_all[i])

func _stand(n: Node3D) -> void:
	Net.tell(null, "DjSetup", "net_stand", [_all.find(n)])
	n.visible = true
	n.scale = _scale[n] * 0.2
	n.create_tween().tween_property(n, "scale", _scale[n], 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_solid.append(n)

# Its colliders come back once the player is not inside.
func _solidify() -> void:
	var at: Vector3 = acts.main.get_node("Player").global_position
	for n: Node3D in _solid.duplicate():
		var s: Vector3 = Catalog.items()[n.get_meta("type")].size
		var p := n.global_transform.affine_inverse() * at
		if absf(p.x) > s.x * 0.5 + 0.4 or absf(p.z) > s.z * 0.5 + 0.4 or n.get_meta("type") == "dance_floor":
			_collide(n, true)
			_solid.erase(n)

func _middle_free() -> bool:
	for n: Node3D in acts.crew().values():
		if n.visible and MIDDLE.has_point(n.global_position + Vector3(0, 0.1, 0)):
			return false
	for p: Dictionary in acts.haul.pieces.values():
		if MIDDLE.has_point((p.node as Node3D).global_position + Vector3(0, 0.1, 0)):
			return false
	return true

# A black flight case in the arms.
func _case() -> Node3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.62, 0.34, 0.34)
	b.material = Prop.mat("stucco", Color(0.09, 0.09, 0.11))
	m.mesh = b
	var holder := Node3D.new()
	holder.add_child(m)
	return holder

func _go(d: Dictionary, to: Vector3, state: String) -> void:
	var crowd: Node = acts.main.get_node("Crowd")
	var c: Node3D = d.c
	var from: Vector3 = crowd.closest(c.global_position)
	var path: Array = Array(NavigationServer3D.map_get_path(crowd.get_world_3d().navigation_map, from, crowd.closest(to), true))
	if path.size() < 2:
		path = [from, to]
	var len := 0.0
	for i in range(1, path.size()):
		len += (path[i] as Vector3).distance_to(path[i - 1])
	d.merge({"state": state, "path": path, "len": len, "d": 0.0}, true)

func _walked(d: Dictionary, dt: float) -> bool:
	var c: Node3D = d.c
	d.d += SPEED * dt
	var at := Film.along(d.path, minf(d.d, d.len))
	var v := at - c.global_position
	c.global_position = at
	if Vector2(v.x, v.z).length() > 0.001:
		c.rotation.y = lerp_angle(c.rotation.y, atan2(v.x, v.z), 1.0 - exp(-dt * 12.0))
	return d.d >= d.len

func _face(c: Node3D, at: Vector3) -> void:
	c.rotation.y = atan2(at.x - c.global_position.x, at.z - c.global_position.z)

func _home(d: Dictionary) -> void:
	var c: CharacterBody3D = d.c
	c.pose = {}
	c.carry(null)
	c.global_transform = d.home
	c.reset_physics_interpolation()
	c.puppet = d.puppet
	c.collision_layer = d.layers.x
	c.collision_mask = d.layers.y
	c.visible = true
	d.state = "home"

func _process(dt: float) -> void:
	if acts == null or built or not acts.running:
		return
	_t += dt
	_solidify()
	if Net.client():
		return
	if not started:
		if _t < LATEST and (_t < 2.0 or Engine.get_process_frames() % 30 != 0 or not _middle_free()):
			return
		var crew := get_parent().get_node_or_null("Crew")
		if _t >= LATEST and crew != null:
			crew.clear_middle()
		started = true
		_t0 = _t
		print("dj setup starts at %d s" % int(_t))
	if _djs.is_empty():   # nobody to carry: it just appears
		if not gear.is_empty() and _t - _t0 >= (_n - gear.size() + 1) * BUILD / _n:
			_stand(gear.pop_front())
	for d: Dictionary in _djs:
		var c: CharacterBody3D = d.c
		match d.state:
			"idle":
				d.wait -= dt
				if d.wait > 0.0:
					continue
				if gear.is_empty():
					if c.visible:
						_go(d, (d.home as Transform3D).origin, "home_way")
					else:
						_home(d)
					continue
				d.item = gear.pop_front()
				d.due = _t0 + float(_n - gear.size()) * BUILD / _n
				c.global_position = DOOR
				c.reset_physics_interpolation()
				c.visible = true
				c.carry(_case())
				_go(d, (d.item as Node3D).global_position, "there")
			"there":
				if _walked(d, dt):
					c.carry(null)
					_face(c, (d.item as Node3D).global_position)
					d.state = "work"
					d.wait = 0.0
			"work":
				d.wait += dt
				var a := sin(_t * 7.0)
				c.pose = Film.pose({"hip": 0.8, "sp": 0.55, "np": 0.1, "l": Vector3(0.16, 0.85 + 0.07 * a, 0.45), "r": Vector3(-0.16, 0.85 - 0.07 * a, 0.45)})
				if d.wait >= WORK and _t >= d.due:
					c.pose = {}
					_stand(d.item)
					_go(d, DOOR, "back")
			"back":
				if _walked(d, dt):
					d.state = "idle"
					d.wait = 0.5
			"home_way":
				if _walked(d, dt):
					_home(d)
	built = gear.is_empty() and _djs.all(func(d: Dictionary) -> bool: return d.state == "home") and _solid.is_empty()
	if built:
		print("dj setup done at %d s" % int(_t))

# All in place at once (the act is over).
func finish() -> void:
	for n: Node3D in _all:
		n.visible = true
		n.scale = _scale[n]
		_collide(n, true)
	gear.clear()
	_solid.clear()
	for d: Dictionary in _djs:
		if d.state != "home":
			_home(d)
	built = true
