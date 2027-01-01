# The mess of act 3 (node "Mess" under Acts "Part"): made from Settings.night, with the looks and handling of the party's jobs.
#   build()            (awaitable; needs physics frames) then `built`, signal changed
#   bits: {"kind": "bottle"|"puke"|"trash"|"window", "node", "at": Vector3, "done": bool}
#   do_bit(bit)        it is cleaned up (player, flatmates, tests)
# Bottles: one click takes everything near it. Puddles: hold the click. Bags: into the wheelie bin. Windows: open them.
# Co-op: build() and cleaning run on the host only. Bottles, bags and click boxes are mirrored by themselves, puddles by
# net_make / net_update, the smoke by net_smoke / net_air; windows are window.gd's own.
extends Node

signal changed

const Catalog = preload("res://scripts/props/catalog.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Garage = preload("res://scripts/garage.gd")
const PukeJob = preload("res://scripts/jobs/puke_job.gd")

const BOTTLE_ROOMS := ["1:Room 5", "2:Living room", "0:Hallway", "1:Hallway"]
const BAG_ROOMS := ["0:Hallway", "1:Hallway", "1:Room 5"]
const SMOKY := ["2:Living room", "1:Room 5", "0:Kitchen", "2:Room 8"]   # hallways have no windows; the attic airs through Room 8 too
const NEAR := 1.1       # m: one click takes every bottle this near
const MOP_T := 2.5      # s
const SELF := "res://scripts/acts/mess.gd"
const NET := ["net_smoke", "net_air", "net_release"]

var main: Node3D
var acts: Node
var bits: Array = []
var built := false
var bin: Node3D
var _mops := {}         # peer id -> {"p": player, "b": puddle, "k": 0..1, "let": a friend let the button go, "t": s until sent}
var _haze := {}         # room key -> material
var _look := 0.0

func setup(a: Node) -> void:
	acts = a
	main = a.main

# How much of everything, from what the night left (sensible without a night).
static func amounts(night: Dictionary) -> Dictionary:
	var party: Dictionary = night.get("party", {})
	var tally: Dictionary = party.get("tally", {})
	var open: Array = night.get("open", [])
	var drinks := int(tally.get("served", 0)) + int(tally.get("shot", 0))
	var bottles := 18 if night.get("party", {}).is_empty() else clampi(10 + int(night.get("empties", 0)) + drinks / 3, 12, 30)
	var puffs := int(tally.get("puff", 0))
	return {"bottle": bottles,
		"puke": clampi(1 + int("puke" in open) + int(float(party.get("drunk", 60.0)) > 50.0), 1, 3),
		"trash": clampi(1 + bottles / 9 + int("unclog" in open), 2, 4),
		"window": 3 if party.is_empty() else clampi(2 + int(puffs > 2) + int(puffs > 6), 2, 4)}

func build() -> void:
	for i in 2:
		await get_tree().physics_frame
	var want := amounts(Settings.night)
	var jobs: Node = main.get_node("Jobs")
	var finder: Node = jobs.get_node("tidy_job")   # its spots: floor along the walls, reachable, not in doorways
	_bottles(finder, want.bottle)
	var taken: Array = []
	for i: int in want.puke:
		var p := _spot(finder, BOTTLE_ROOMS[(i + 2) % 4], 0.33, taken)
		if p != Vector3.INF:
			_puddle(p)
	for i: int in want.trash:
		var p := _spot(finder, BAG_ROOMS[i % BAG_ROOMS.size()], 0.2, taken)
		if p != Vector3.INF:
			_bag(p)
	_windows(want.window)
	bin = _bin()
	Hotspot.make(bin, Vector3(0.75, 1.15, 0.89), Vector3(0, 0.55, 0), _throw, "Wheelie bin")
	built = true
	changed.emit()

# A free floor spot in this room (else another of the party's), away from where furniture has to go.
func _spot(finder: Node, key: String, radius: float, taken: Array) -> Vector3:
	var rooms := [key] + BOTTLE_ROOMS
	for k: String in rooms:
		for _i in 250:
			var p: Vector3 = finder._candidate(k, radius, true)
			if p != Vector3.INF and _clear(p) and taken.all(func(q: Vector3) -> bool: return q.distance_to(p) > 0.9):
				taken.append(p)
				return p
	return Vector3.INF

func _clear(p: Vector3) -> bool:
	for piece: Dictionary in acts.haul.pieces.values():
		if not (piece.goal as Dictionary).is_empty() and (acts.haul._goal_xf(piece.goal) as Transform3D).origin.distance_to(p) < 1.4:
			return false
	return true

# In little groups of 2 to 4.
func _bottles(finder: Node, want: int) -> void:
	var taken: Array = []
	var n := 0
	for g in 40:
		if n >= want:
			break
		var centre := _spot(finder, BOTTLE_ROOMS[g % 4], 0.08, taken)
		if centre == Vector3.INF:
			continue
		var group: Array = [centre]
		var size := mini(randi_range(2, 4), want - n)
		var space := main.get_world_3d().direct_space_state
		for _i in 60:
			if group.size() >= size:
				break
			var p := centre + Vector3(randf_range(0.14, 0.55), 0, 0).rotated(Vector3.UP, randf() * TAU)
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.5, 0), p - Vector3(0, 0.3, 0), 1))
			var up := Vector3(0, 0.12, 0)
			if down.is_empty() or absf((down.position as Vector3).y - centre.y) > 0.03 \
					or not space.intersect_ray(PhysicsRayQueryParameters3D.create(centre + up, p + up, 1)).is_empty() \
					or not group.all(func(q: Vector3) -> bool: return q.distance_to(p) > 0.13):
				continue
			group.append(p)
		for p: Vector3 in group:
			_bottle(p)
		n += group.size()

func _bit(kind: String, node: Node3D, at: Vector3) -> Dictionary:
	var b := {"kind": kind, "node": node, "at": at, "done": false}
	bits.append(b)
	return b

func _put(n: Node3D, at: Vector3) -> void:
	main.add_child(n)
	n.global_position = at
	n.reset_physics_interpolation()

func _bottle(at: Vector3) -> void:
	var n := Catalog.make("beer_bottle")
	_put(n, at)
	n.rotation.y = randf() * TAU
	var b := _bit("bottle", n, at)
	Hotspot.make(n, Vector3(0.3, 0.34, 0.3), Vector3(0, 0.16, 0), _collect.bind(b), "Collect the empties")

func _puddle(at: Vector3) -> void:
	var seed_ := randi()
	var n := PukeJob._make_puddle(seed_)
	_put(n, at + Vector3(0, 0.03, 0))
	Net.mirror.add(n, SELF, {"seed": seed_, "by": 0})
	var b := _bit("puke", n, at)
	b["seed"] = seed_
	Hotspot.make(n, Vector3(0.9, 0.3, 0.9), Vector3(0, 0.1, 0), _start_mop.bind(b), "Mop it up (hold click)")

func _bag(at: Vector3) -> void:
	var n := Catalog.make("trash_bag_full")
	n.set_meta("item", "trash_bag_full")
	_put(n, at)
	_bit("trash", n, at)
	main.get_node("Player").make_pickup(n)

# Shut windows of the rooms the party was in, the smoke hangs where they are.
func _windows(want: int) -> void:
	var by_room := {}
	for w: Node in get_tree().get_nodes_in_group("windows"):
		if w.key in SMOKY and not w.open and w.can_open():
			by_room[w.key] = by_room.get(w.key, []) + [w]
	var n := 0
	for round_ in 4:
		for key: String in SMOKY:
			var list: Array = by_room.get(key, [])
			if n < want and round_ < list.size():
				var w: Node3D = list[round_]
				_bit("window", w, w.to_global(Vector3(float(w._width) * 0.5, float(w._hgt) * 0.5, 0)))
				if not _haze.has(key):
					net_smoke(key)
					Net.tell(null, "Mess", "net_smoke", [key])
				n += 1

func _bin() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "wheelie_bin":
			return n as Node3D
	var stand := Catalog.make("wheelie_bin")
	_put(stand, Rooms.centre("0:Entrance"))
	return stand

# ---------- smoke ----------

func net_smoke(key: String) -> void:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var d := Vector2(x - 7.5, y - 7.5).length() / 8.0
			img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - d) * randf_range(0.6, 1.5), 0.0, 1.0)))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.62, 0.62, 0.66, 0.2)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.4
	_haze[key] = m
	var r := Rooms.rect(key)
	var base := Rooms.centre(key).y
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 0.8)
	q.material = m
	for i in 14:
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		main.add_child(mi)
		mi.global_position = Vector3(randf_range(float(r[0]) + 0.8, float(r[2]) - 0.8), base + randf_range(1.3, 2.1), randf_range(float(r[1]) + 0.8, float(r[3]) - 0.8))
		mi.create_tween().set_loops().tween_property(mi, "position:y", mi.position.y + 0.15, randf_range(2.0, 3.5)).as_relative().from_current()

func _clear_smoke() -> void:
	for key: String in _haze:
		var mine := bits.filter(func(b: Dictionary) -> bool: return b.kind == "window" and b.node.key == key)
		var shut := mine.filter(func(b: Dictionary) -> bool: return not b.done).size()
		var a := 0.2 * shut / maxf(mine.size(), 1.0)
		net_air(key, a)
		Net.tell(null, "Mess", "net_air", [key, a])

func net_air(key: String, a: float) -> void:
	if _haze.has(key):
		create_tween().tween_property(_haze[key], "albedo_color:a", a, 2.0)

# ---------- cleaning ----------

func left(kind: String) -> Array:
	return bits.filter(func(b: Dictionary) -> bool: return b.kind == kind and not b.done)

func do_bit(b: Dictionary) -> void:
	if b.done:
		return
	b.done = true
	var n: Node3D = b.node if is_instance_valid(b.node) else null
	match str(b.kind):
		"window":
			n.set_open(true)
			_clear_smoke()
		"bottle":
			Garage.sfx(get_tree(), "clink", b.at)
			if n != null:
				n.queue_free()
		_:
			if n != null and not held(n):
				n.queue_free()
	changed.emit()

# In a player's hand?
func held(n: Node3D) -> bool:
	return get_tree().get_nodes_in_group("player").any(func(p: Node) -> bool: return p.get("held") == n)

func _collect(first: Dictionary) -> void:
	for b: Dictionary in left("bottle"):
		if (b.at as Vector3).distance_to(first.at) < NEAR:
			do_bit(b)

func _start_mop(b: Dictionary) -> void:
	var p: Node = Net.who()
	if p.held != null and is_instance_valid(p.held):
		Net.flash(p, "Hands full", 1.5)
		return
	for peer: int in _mops:
		if peer != Net.id_of(p) and is_same(_mops[peer].b, b):
			Net.flash(p, "%s is on it" % Net.name_of(_mops[peer].p), 1.5)
			return
	_stop_mop(Net.id_of(p))
	_mops[Net.id_of(p)] = {"p": p, "b": b, "k": 0.0, "let": false, "t": 0.0}
	_share(b, Net.id_of(p))

func _throw() -> void:
	var p: Node = Net.who()
	if p.held == null or str(p.held.get_meta("item", "")) != "trash_bag_full":
		Net.flash(p, "Nothing to throw away yet", 2.0)
		return
	var n: Node3D = p.take()
	n.queue_free()
	Garage.tell(get_tree(), "lid")
	var open := left("trash")
	if not open.is_empty():
		var mine := open.filter(func(b: Dictionary) -> bool: return is_same(b.node, n))
		do_bit(open[0] if mine.is_empty() else mine[0])

func _process(dt: float) -> void:
	if not built:
		return
	for peer: int in _mops.keys():
		_mopping(peer, dt)
	_look -= dt
	if _look > 0.0:
		return
	_look = 0.25
	for b: Dictionary in bits:
		if b.done:
			continue
		if b.kind == "window":
			if b.node.open:
				do_bit(b)
		elif b.kind == "trash" and is_instance_valid(b.node):
			_unstick(b)
			b.at = (b.node as Node3D).global_position

# A bag standing where it is half in something solid cannot be reached: onto free floor beside it.
func _unstick(b: Dictionary) -> void:
	var n: Node3D = b.node
	if held(n) or not n.is_visible_in_tree() or n.global_position.is_equal_approx(b.get("fine", Vector3.INF)):
		return
	var player := main.get_node("Player")
	var space := main.get_world_3d().direct_space_state
	if not player.bag_fits(space, n.global_position):
		n.global_position = player.bag_at(space, n.global_position, main.get_node("Crowd").closest(n.global_position))
		n.reset_physics_interpolation()
	b["fine"] = n.global_position

func _mopping(peer: int, dt: float) -> void:
	var m: Dictionary = _mops[peer]
	var p: Node3D = m.p if is_instance_valid(m.p) else null
	var b: Dictionary = m.b
	var pressed: bool = p != null and ((Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) \
		if Net.is_local(p) else not m.let)
	if b.done or not pressed or p.global_position.distance_to(b.at) > 2.3:
		if not b.done and p != null:
			Net.flash(p, Settings.pad("Hold the button to clean", "Hold still to clean"), 1.5)
		_stop_mop(peer)
		return
	m.k = float(m.k) + dt / MOP_T
	(b.node as Node3D).scale = Vector3.ONE * lerpf(1.0, 0.25, minf(m.k, 1.0))
	Net.flash(p, "Cleaning... %d%%" % mini(int(float(m.k) * 100.0), 100), 0.3)
	if m.k >= 1.0:
		_mops.erase(peer)
		do_bit(b)
		return
	m.t = float(m.t) - dt
	if m.t <= 0.0:
		m.t = 0.1
		_share(b, peer)

func _stop_mop(peer: int) -> void:
	if not _mops.has(peer):
		return
	var b: Dictionary = _mops[peer].b
	_mops.erase(peer)
	_share(b, 0)

# ---------- co-op: a puddle on a friend's computer ----------

func _share(b: Dictionary, by: int) -> void:
	if not b.done and is_instance_valid(b.node):
		Net.mirror.update(b.node, {"seed": b.seed, "by": by})

static func net_make(data: Dictionary) -> Node3D:
	var n := PukeJob._make_puddle(int(data.seed))
	var w := Watch.new()
	w.name = "Watch"
	n.add_child(w)
	return n

static func net_update(n: Node3D, data: Dictionary) -> void:
	n.get_node("Watch").by = int(data.by)

# Tells the host when the one mopping lets the button go: the host cannot see their mouse (as puke_job.gd).
class Watch extends Node:
	var by := 0

	func _process(_dt: float) -> void:
		if by == Net.me() and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
			by = 0
			Net.ask("Mess", "net_release")

func net_release() -> void:
	var m: Dictionary = _mops.get(Net.id_of(Net.who()), {})
	if not m.is_empty():
		m.let = true
