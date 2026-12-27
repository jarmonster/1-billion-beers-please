# Base of the short films between the acts (open_a, open_b, morning_a, morning_b). The caller adds the film to the tree, calls
# play() and waits for `finished`; the picture is black then. After that clean_up() (also after skip()), then free the film.
# Every film sets its own time of day while it runs; the caller sets the act's own afterwards.
# A film with `const SEAMLESS := true` (in_hand.gd) has no black at its end, unless it was skipped: its last picture is what the
# player sees who stands at `start_at() -> Transform3D` (feet on the floor, looking level along -z).
# No coroutines: everything hangs on one clock (`t`), so skip() works in any frame and nothing is left running.
#   build()               set the stage: people(), prop(), cue(), shot(), walk() ...
#   tick(dt)              every frame, for whatever moves by hand
# All that is made hangs in `stage`; what the house has is only hidden (hide_node) or borrowed (doors, the attic's show).
extends Node

signal finished

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Marc = preload("res://scripts/acts/marc_looks.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Daylight = preload("res://scripts/acts/daylight.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Car = preload("res://scripts/acts/films/marc_car.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Feet := Vector3(0.05, 0.0, 0.0)
const DOOR_ANGLE := 1.6

var main: Node3D
var cam: Camera3D
var stage: Node3D
var t := 0.0
var length := 15.0
var _say: Callable
var _fade: Callable
var _on := false
var _cues: Array = []     # [time, Callable]
var _shots: Array = []    # {"t0", "t1", "a", "b", "la", "lb", "fov", "fov2", "up", "up2", "soft"}
var _walks: Array = []    # {"c", "t0", "t1", "path", "len"}
var _hidden: Array = []   # nodes this film made invisible
var _doors := {}          # door -> {"t", "yaw", "phys", "want"}
var _show := {}           # interior/party_room.gd as it was
var _cam_was := {}
var _crowd_was := -1      # its process mode: nobody walks about unseen and opens doors

# ---------- for the caller ----------

func _init() -> void:
	process_priority = 100   # after the people have moved

func play(main_: Node3D, cam_: Camera3D, say: Callable, fade: Callable) -> void:
	main = main_
	cam = cam_
	_say = say
	_fade = fade
	_cam_was = {"fov": cam.fov, "near": cam.near}
	stage = Node3D.new()
	stage.name = "Film"
	stage.child_entered_tree.connect(func(n: Node) -> void: n.set_meta("net_local", true))   # co-op: everybody plays their own
	main.add_child(stage)
	_empty_house()
	_fade.call(1.0, 0.0)
	build()
	_cues.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	cam.near = 0.03
	cam.current = true
	_on = true
	cue_now()
	_aim()
	_fade.call(0.0, 0.25)

func skip() -> void:
	_end(true)

func clean_up() -> void:
	_on = false
	if stage == null:
		return
	main.remove_child(stage)
	stage.queue_free()
	stage = null
	for n: Variant in _hidden:   # (co-op: the mirror may have freed a copy meanwhile)
		if is_instance_valid(n):
			n.set("visible", true)
	_hidden.clear()
	if _crowd_was >= 0 and main.has_node("Crowd"):
		main.get_node("Crowd").process_mode = _crowd_was
	_crowd_was = -1
	for d: Node3D in _doors:
		if is_instance_valid(d):
			d.t = _doors[d].t
			d.leaf.rotation.y = _doors[d].yaw
			d.set_physics_process(_doors[d].phys)
	_doors.clear()
	if not _show.is_empty() and is_instance_valid(_show.node):
		_show.node._party = _show.party
		if _show.crowd != null and is_instance_valid(_show.crowd):
			if _show.had == null:
				_show.crowd._party.erase(_show.node.ROOM_KEY)
			else:
				_show.crowd._party[_show.node.ROOM_KEY] = _show.had
	_show = {}
	if is_instance_valid(cam):
		cam.fov = _cam_was.fov
		cam.near = _cam_was.near

# ---------- for the films ----------

func build() -> void:
	pass

func tick(_dt: float) -> void:
	pass

func cue(at: float, what: Callable) -> void:
	_cues.append([at, what])

func say(at: float, big: String, small: String) -> void:
	cue(at, func() -> void: _say.call(big, small))

# A cut through black, as between the shots of the loader's intro.
func dip(at: float) -> void:
	cue(at - 0.12, func() -> void: _fade.call(1.0, 0.1))
	cue(at, func() -> void: _fade.call(0.0, 0.2))

# Camera from a to b, looking from la to lb. more: "fov2", "up", "up2", "soft" (false = even speed), "shake"
func shot(t0: float, t1: float, a: Vector3, b: Vector3, la: Vector3, lb: Vector3, fov: float, more := {}) -> void:
	var s := {"t0": t0, "t1": t1, "a": a, "b": b, "la": la, "lb": lb, "fov": fov}
	s.merge(more)
	_shots.append(s)

# One long move through several points: [[time, camera, looks at], ...]
func glide(points: Array, fov: float) -> void:
	_shots.append({"t0": points[0][0], "t1": points[-1][0], "pts": points, "fov": fov})

func person(look: Dictionary, at: Vector3, yaw := 0.0) -> CharacterBody3D:   # yaw in degrees, 0 = towards +z
	var c: CharacterBody3D = Character.new()
	c.setup(look.duplicate(true))
	c.puppet = true
	c.collision_layer = 0
	c.collision_mask = 0
	stage.add_child(c)
	c.global_position = at
	c.rotation.y = deg_to_rad(yaw)
	return c

func mate(who: String, at: Vector3, yaw := 0.0) -> CharacterBody3D:
	return person(Templates.FLATMATES[who], at, yaw)

func guest(seed_: int, at: Vector3, yaw := 0.0) -> CharacterBody3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	return person(Templates.random_guest(r), at, yaw)

func prop(type: String, at: Vector3, yaw := 0.0) -> Node3D:
	var n := Catalog.make(type)
	stage.add_child(n)
	n.global_position = at
	n.rotation.y = deg_to_rad(yaw)
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		(b as CollisionObject3D).collision_layer = 0
	return n

# An empty bottle (lying, unless up) or a cup.
func litter(kind: String, at: Vector3, yaw: float, up := false) -> Node3D:
	var n: Node3D = Character.make_item(kind)
	stage.add_child(n)
	n.global_position = at if up else at + Vector3(0, 0.032 if kind == "beer" else 0.045, 0)
	n.rotation = Vector3(0, deg_to_rad(yaw), 0) if up else Vector3(PI * 0.5, deg_to_rad(yaw), 0)
	return n

# From t0 to t1 along the points, the legs follow by themselves. face: a fixed heading in degrees (backwards, sideways).
func walk(c: Node3D, t0: float, t1: float, path: Array, face := INF) -> void:
	var len := 0.0
	for i in range(1, path.size()):
		len += (path[i] as Vector3).distance_to(path[i - 1])
	_walks.append({"c": c, "t0": t0, "t1": t1, "path": path, "len": len, "face": face})

func sound(at: float, name_: String, db := 0.0, pitch := 1.0) -> void:
	cue(at, func() -> void:
		var party := main.get_node_or_null("Party/sound")
		var s: AudioStream = null
		if name_ in ["knock", "door", "window", "message", "clink", "lock"]:
			s = party._effect(name_) if party != null else null
		else:
			s = Sfx.generated(name_, func() -> AudioStream: return null) if name_.begins_with("thud") or name_ == "smash" else Sfx.stream(name_)
		if s == null:
			return
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = db
		p.pitch_scale = pitch
		stage.add_child(p)
		p.play())

func hide_node(n: Node) -> void:
	if n != null and bool(n.get("visible")):
		n.set("visible", false)
		_hidden.append(n)

# The framed door whose middle is nearest to `at`; it obeys swing() from now on.
func take_door(at: Vector3) -> Node3D:
	var best: Node3D = null
	for n: Node in main.get_node("House").get_children():
		if n is Door and (best == null or (n.centre as Vector3).distance_to(at) < (best.centre as Vector3).distance_to(at)):
			best = n
	if best != null and not _doors.has(best):
		_doors[best] = {"t": best.t, "yaw": best.leaf.rotation.y, "phys": best.is_physics_processing(), "want": best.leaf.rotation.y}
		best.set_physics_process(false)
	return best

func swing(d: Node3D, yaw: float) -> void:   # radians
	if d != null:
		_doors[d].want = yaw

# The living room as it is without the party: no DJ gear, no dance floor, no light show; the sofa corner and the TV.
# as_act: the furniture of the act (data/furniture_acts.json): what stands there already stays, else it is put there.
var sofa := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(15.61, 6.0, 8.3))   # of the long part
func living_room(as_act := false) -> void:
	var there := false
	var lo := Vector3(5.6, 5.8, 5.6)
	var box := AABB(lo, Vector3(11.8, 6.0, 9.4))
	for n: Node3D in get_tree().get_nodes_in_group("catalog"):
		if not main.is_ancestor_of(n) or stage.is_ancestor_of(n) or not box.has_point(n.global_position + Vector3(0, 0.1, 0)):
			continue
		var type := str(n.get_meta("type", ""))
		var kind: String = Catalog.items().get(type, {}).get("category", "")
		if as_act and kind == "living":
			there = true
		elif kind in ["dj", "living"] or type == "painting_hills" and not as_act:
			hide_node(n)
	for n: Node in main.get_node("House").get_children():
		if n.get("_spots") is Array and n.get("_party") != null:   # interior/party_room.gd
			var crowd := get_tree().get_first_node_in_group("crowd")
			_show = {"node": n, "party": n._party, "crowd": crowd, "had": crowd._party.get(n.ROOM_KEY) if crowd != null else null}
			n._party = 0.0
			if crowd != null:
				crowd._party[n.ROOM_KEY] = false
			for s: Dictionary in n._spots:
				hide_node(s.pivot)
	if as_act:
		if not there:
			for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/furniture_acts.json")):
				prop(e.type, Vector3(e.pos[0], 3.0 * float(e.level) + float(e.pos[1]), e.pos[2]), e.rot_y)
			prop("beer_pong", Vector3(12.2, 6.0, 7.0))
		return
	prop("sofa_a1", sofa.origin, -90)
	prop("sofa_b1", sofa * Vector3(1.575, 0, 0.575), -90)
	prop("tv_board1", Vector3(6.12, 6.0, 8.95), 90)

# A mobile of the time, 12 cm; the screen has room for two short lines. Lies on its back, its foot towards +z.
func phone(text: String) -> Node3D:
	var n := Node3D.new()
	stage.add_child(n)
	for p: Array in [[Vector3(0.052, 0.018, 0.12), Vector3(0, 0.009, 0), Color(0.13, 0.16, 0.30), false],
			[Vector3(0.044, 0.004, 0.046), Vector3(0, 0.018, -0.027), Color(0.62, 0.92, 0.46), true]]:
		_phone_part(n, p[0], p[1], p[2], p[3])
	for i in 12:
		_phone_part(n, Vector3(0.01, 0.004, 0.007), Vector3((i % 3 - 1) * 0.014, 0.0185, 0.014 + (i / 3) * 0.011), Color(0.66, 0.68, 0.74), false)
	var l := Label3D.new()
	l.text = text
	l.font_size = 32
	l.line_spacing = -8.0
	l.outline_size = 0
	l.pixel_size = 0.0003
	l.modulate = Color(0.05, 0.12, 0.05)
	l.rotation.x = -PI * 0.5
	l.position = Vector3(0, 0.0212, -0.027)
	n.add_child(l)
	return n

func _phone_part(n: Node3D, size: Vector3, at: Vector3, c: Color, lit: bool) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if lit:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	mi.mesh = bm
	mi.position = at
	n.add_child(mi)

# ---------- poses (character.gd `pose`, all channels) ----------

static func pose(over := {}) -> Dictionary:   # standing at ease
	var p := {"hip": 0.925, "pz": 0.0, "pp": 0.0, "sp": 0.03, "np": 0.0, "ny": 0.0, "nz": 0.0, "sy": 0.0, "sz": 0.0, "px": 0.0, "pr": 0.0, "py": 0.0,
		"l": Vector3(0.25, 0.86, 0.06), "r": Vector3(-0.25, 0.86, 0.06), "ll": 0.2, "el": 0.2, "fl": Feet, "fr": -Feet, "fp": [0.0, 0.0]}
	p.merge(over, true)
	return p

static func sit(over := {}) -> Dictionary:   # sunk into a sofa: the body origin is under the hips
	var p := pose({"hip": 0.575, "pp": -0.42, "sp": 0.06, "np": 0.2, "l": Vector3(0.17, 0.66, 0.26), "r": Vector3(-0.17, 0.66, 0.26),
		"fl": Vector3(0.05, 0, 0.44), "fr": Vector3(-0.05, 0, 0.44), "ll": 0.45, "el": 0.45})
	p.merge(over, true)
	return p

static func lie(over := {}) -> Dictionary:   # flat on the back, legs towards +z; blend with sit up straight = pp 0
	var p := pose({"hip": 0.13, "pp": -1.5, "sp": 0.0, "np": 0.12, "l": Vector3(0.36, 0.09, -0.12), "r": Vector3(-0.36, 0.09, -0.12),
		"fl": Vector3(0.04, 0, 0.83), "fr": Vector3(-0.04, 0, 0.83), "fp": [-1.1, -1.1], "ll": 0.5, "el": 0.5})
	p.merge(over, true)
	return p

static func blend(a: Dictionary, b: Dictionary, k: float) -> Dictionary:
	var out := {}
	for n: String in a:
		if n == "fp":
			out[n] = [lerpf(a[n][0], b[n][0], k), lerpf(a[n][1], b[n][1], k)]
		else:
			out[n] = lerp(a[n], b[n], k)
	return out

func put(c: CharacterBody3D, p: Dictionary) -> void:
	c.pose = p

func let_go(c: CharacterBody3D, secs := 0.25) -> void:   # back to the rig's own life
	if not c.pose.is_empty():
		c._crossfade(secs)
		c.pose = {}

static func step(from: float, to: float, x: float) -> float:
	return smoothstep(from, to, x)

# Up quickly, a little too far, back: for heads that pop up.
static func pop(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0) * cos(k * 7.0)

# ---------- the end both opening films share ----------

# The hallway on the ground floor: everybody runs past with something in their hands. 3.6 s.
func rush(t0: float) -> void:
	var z := func(k: float) -> float: return lerpf(6.35, 9.25, k)
	shot(t0, t0 + 3.8, Vector3(4.75, 1.35, 8.75), Vector3(5.25, 1.3, 8.6), Vector3(9.5, 1.0, 7.5), Vector3(9.5, 1.0, 7.6), 58.0)
	var run := func(who: String, a: float, secs: float, x0: float, x1: float, k0: float, k1: float) -> CharacterBody3D:
		var from := Vector3(x0, 0, z.call(k0))
		var to := Vector3(x1, 0, z.call(k1))
		var c := mate(who, from, 90.0 if x1 > x0 else -90.0)
		walk(c, t0 + a, t0 + a + secs, [from, to])
		c.visible = false
		cue(t0 + maxf(a, -0.1), func() -> void: c.visible = true)
		return c
	(run.call("Juan", -0.5, 2.3, 4.2, 12.9, 0.12, 0.1) as CharacterBody3D).carry(Catalog.make("beer_crate"))
	(run.call("Caro", -0.6, 2.5, 12.9, 3.4, 0.9, 0.55) as CharacterBody3D).carry(Catalog.make("trash_bag_full"))
	(run.call("Johannes", 0.7, 2.4, 12.9, 3.6, 0.05, 0.12) as CharacterBody3D).carry(Catalog.make("dj_receiver"))
	(run.call("Katharina", 1.0, 2.2, 3.6, 12.9, 0.93, 0.95) as CharacterBody3D).carry(Catalog.make("bottle_box"))
	var panic: CharacterBody3D = run.call("Sophia", 1.9, 2.4, 12.9, 3.0, 0.95, 0.5)
	(run.call("Pia", 2.1, 2.4, 3.4, 12.9, 0.2, 0.05) as CharacterBody3D).carry(Catalog.make("chair_wood"))
	(run.call("Sophie", 2.7, 2.4, 12.9, 3.6, 0.1, 0.25) as CharacterBody3D).carry(Catalog.make("dj_mixer"))
	_panic = [panic, t0]
	for i in 6:
		sound(t0 + 0.15 + i * 0.55, "thud_soft", -14.0, 1.0 + 0.1 * (i % 3))
	say(t0, "", "")
	say(t0 + 0.35, "3 MINUTES", "until the first guests")

var _panic: Array = []   # runs with her hands in the air

# ---------- every frame ----------

func _process(dt: float) -> void:
	if not _on:
		return
	dt = minf(dt, 0.1)
	t += dt
	cue_now()
	if not _on:   # skipped by a cue
		return
	_walk_on(dt)
	if not _panic.is_empty() and t > float(_panic[1]):
		var c: CharacterBody3D = _panic[0]
		var a := t * 15.0
		c.joints["shoulder_l"].rotation = Vector3(-2.7 + 0.25 * sin(a), 0, 0.25)   # over what the run does with them
		c.joints["shoulder_r"].rotation = Vector3(-2.7 - 0.25 * sin(a), 0, -0.25)
	tick(dt)
	_aim()
	if t >= length:
		_end()

func _walk_on(dt: float, all := false) -> void:   # all: also those who arrived long ago
	for w: Dictionary in _walks:
		if not all and (t < w.t0 - 0.2 or t > w.t1 + 0.2):
			continue
		var k := clampf((t - w.t0) / (w.t1 - w.t0), 0.0, 1.0)
		var c: Node3D = w.c
		var at := along(w.path, w.len * k)
		c.global_position = at
		var d := along(w.path, w.len * k + 0.15) - along(w.path, w.len * k - 0.15)
		d.y = 0.0
		if w.face != INF:
			c.rotation.y = deg_to_rad(w.face)
		elif d.length() > 0.01:
			c.rotation.y = lerp_angle(c.rotation.y, atan2(d.x, d.z), 1.0 - exp(-dt * 14.0))

func cue_now() -> void:
	while _on and not _cues.is_empty() and float(_cues[0][0]) <= t:
		var c: Array = _cues.pop_front()
		(c[1] as Callable).call()

func _physics_process(_dt: float) -> void:
	for d: Node3D in _doors:
		d.leaf.rotation.y = _doors[d].want

static func along(path: Array, d: float) -> Vector3:
	for i in range(1, path.size()):
		var l := (path[i] as Vector3).distance_to(path[i - 1])
		if d <= l or i == path.size() - 1:
			return (path[i - 1] as Vector3).lerp(path[i], clampf(d / maxf(l, 0.001), 0.0, 1.0))
		d -= l
	return path[0]

func _aim() -> void:
	for i in range(_shots.size() - 1, -1, -1):
		var s: Dictionary = _shots[i]
		if t < float(s.t0) and i > 0:
			continue
		if s.has("pts"):
			_glide(s)
			return
		var k := clampf((t - s.t0) / (s.t1 - s.t0), 0.0, 1.0)
		if s.get("soft", true):
			k = smoothstep(0.0, 1.0, k)
		cam.fov = lerpf(s.fov, s.get("fov2", s.fov), k)
		var up: Vector3 = (s.get("up", Vector3.UP) as Vector3).lerp(s.get("up2", s.get("up", Vector3.UP)), k)
		cam.look_at_from_position((s.a as Vector3).lerp(s.b, k), (s.la as Vector3).lerp(s.lb, k), up)
		return

func _glide(s: Dictionary) -> void:
	var p: Array = s.pts
	var i := 1
	while i < p.size() - 1 and t > float(p[i][0]):
		i += 1
	var k := clampf((t - p[i - 1][0]) / (p[i][0] - p[i - 1][0]), 0.0, 1.0)
	var v := []
	for n in [1, 2]:
		v.append((p[i - 1][n] as Vector3).cubic_interpolate_in_time(p[i][n], p[maxi(i - 2, 0)][n], p[mini(i + 1, p.size() - 1)][n], k,
			p[i][0] - p[i - 1][0], minf(p[maxi(i - 2, 0)][0] - p[i - 1][0], -0.01), maxf(p[mini(i + 1, p.size() - 1)][0] - p[i - 1][0], p[i][0] - p[i - 1][0] + 0.01)))
	cam.fov = s.fov
	cam.look_at_from_position(v[0], v[1])

func _end(cut := false) -> void:
	if not _on:
		return
	_on = false
	_say.call("", "")
	if cut or get("SEAMLESS") != true:
		_fade.call(1.0, 0.0)
	finished.emit()

# Nobody and nothing of the game's own people is in the picture.
func _empty_house() -> void:
	hide_node(main.get_node_or_null("Crowd"))
	hide_node(main.get_node_or_null("Player"))
	var crowd := main.get_node_or_null("Crowd")
	if crowd != null:
		_crowd_was = crowd.process_mode
		crowd.process_mode = Node.PROCESS_MODE_DISABLED
	for c: Node in get_tree().get_nodes_in_group("characters"):
		if main.is_ancestor_of(c) and not stage.is_ancestor_of(c):
			hide_node(c)
