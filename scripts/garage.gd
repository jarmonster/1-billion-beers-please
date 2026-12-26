# Hollow garage at the back of the driveway, against the house's west wall, with a sectional door.
# Called from house_builder._build_outdoors. Door: vertical lift, then a curved track into a horizontal run under the ceiling.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const Z0 := -4.5      # back wall outer face
const Z1 := 6.0       # front wall outer face
const H := 3.0        # top of the walls (was 2.6)
const WALL := 0.2
const FRONT := 0.15   # front wall thickness
const OPEN_H := 2.4   # door opening height
const OPEN_W := 4.2

# ---------- co-op, shared by the house tasks ----------

# What only the host runs but every computer should see or hear. One on every computer (built with the garage), group
# "house_echo". sfx() is safe to call solo; tell() does nothing there.
class Echo extends Node:
	var n := 0
	var _shown: Array[Node3D] = []   # client: copies of receivers
	var _hidden: Array[Node3D] = []  # ... and the placed ones they stand for
	var _t := 0.0

	func _ready() -> void:
		add_to_group("house_echo")
		for key: String in ["house", "vol", "receivers"]:
			Net.mirror.thing(key, self)

	func _sound() -> Node:
		var party := get_tree().get_first_node_in_group("party")
		return party.get_node_or_null("sound") if party != null else null

	func _process(dt: float) -> void:   # host: the knobs of the two rooms
		if not Net.running or Net.client():
			return
		_t -= dt
		var s := _sound()
		if _t <= 0.0 and s != null:
			_t = 0.2
			var v := []
			for key: String in s.SETS:
				v.append([key, snappedf(float(s.volume[key]), 0.1)])
			Net.mirror.push("vol", [0, "vol", v])

	func net_apply(d: Array) -> void:
		var a: Array = d[2]
		match str(d[1]):
			"sfx":
				var s := _sound()
				if s != null:
					s.sfx(a[0], a[1])
			"vol":
				var s := _sound()
				var jobs := get_tree().get_first_node_in_group("jobs")
				if s == null or (jobs != null and jobs.current != null and str(jobs.current.id) == "volume"):
					return
				for e: Array in a:
					s.volume[e[0]] = e[1]
			"fridge":
				_fridge(a[0], a[1])
			"lid":
				var bin := _furniture("wheelie_bin")
				var lid: Node3D = bin.find_child("*id*", true, false) if bin != null else null
				if lid != null:
					var t := lid.create_tween()
					t.tween_property(lid, "rotation:x", lid.rotation.x - 1.4, 0.25)
					t.tween_property(lid, "rotation:x", lid.rotation.x, 0.35).set_delay(0.4)
			"key", "key_back":
				if int(a[0]) != Net.me():
					return
				var Get: Script = load("res://scripts/jobs/item_get.gd")
				if str(d[1]) == "key_back":
					Get.put_back(get_tree())
				else:
					var lines: Array = (load("res://scripts/props/kitchen.gd") as Script).get_script_constant_map().get("KEY_LINES", [])
					var key := get_tree().get_first_node_in_group("kitchen_key")
					if key != null:
						Get.show(get_tree(), key.get_parent(), "KITCHEN KEY", lines)
			"cry":
				var jobs := get_tree().get_first_node_in_group("jobs")
				if int(a[0]) == Net.me() and jobs != null:
					var scene: Node = load("res://scripts/jobs/cry_job.gd").new()
					jobs.add_child(scene)
					scene.play_here(jobs)
			"receivers":
				_receivers(a[0], a[1])

	func _furniture(type: String) -> Node3D:
		for f: Node in get_tree().get_nodes_in_group("furniture"):
			if f.get_meta("type", "") == type:
				return f as Node3D
		return null

	func _fridge(method: String, a: Array) -> void:
		var fridge := _furniture("hall_fridge")
		var door: Node = fridge.get_node_or_null("FridgeDoor") if fridge != null else null
		if door == null:
			return
		if method == "pour":
			var base: Vector3 = a[0]
			door.pour(func(i: int) -> Vector3: return base + Vector3(-0.08 if i % 2 == 0 else 0.08, 0.0, 0.0), a[1])
		else:
			door.callv(method, a)

	# The hosts receivers: [[fid, type, placed one hidden, where ("" / "place" / "floor"), transform, hot]], [[type, transform]]
	func _receivers(sets: Array, parked: Array) -> void:
		for c in _shown:
			if is_instance_valid(c):
				c.queue_free()
		_shown.clear()
		for o in _hidden:
			if is_instance_valid(o):
				o.visible = true
		_hidden.clear()
		var house := get_tree().current_scene.get_node_or_null("House")
		if house == null:
			return
		var Job: Script = load("res://scripts/jobs/receiver_job.gd")
		for e: Array in sets:
			var orig: Variant = house.furniture.get(e[0])
			if bool(e[2]) and is_instance_valid(orig):
				(orig as Node3D).visible = false
				_hidden.append(orig)
			if str(e[3]) != "":
				_copy(Job, e[1], e[4], 2 if bool(e[5]) else 1)
		for e: Array in parked:
			_copy(Job, e[0], e[1], 0)

	func _copy(Job: Script, type: String, xf: Transform3D, smoke: int) -> void:
		var c: Node3D = Job.burnt_copy(type, smoke)
		get_tree().current_scene.add_child(c)
		c.global_transform = xf
		_shown.append(c)

static func tell(tree: SceneTree, kind: String, args := []) -> void:
	if not Net.running or not Net.is_host():
		return
	var e := tree.get_first_node_in_group("house_echo")
	if e != null:
		e.n += 1
		Net.mirror.push("house", [e.n, kind, args])

# A sound of party/sound.gd at its place, on every computer.
static func sfx(tree: SceneTree, name_: String, at: Vector3) -> void:
	var party := tree.get_first_node_in_group("party")
	var snd: Node = party.get_node_or_null("sound") if party != null else null
	if snd != null and snd.has_method("sfx"):
		snd.sfx(name_, at)
	tell(tree, "sfx", [name_, at])

# Are all of them in a game? (solo: jobs.busy)
static func all_busy() -> bool:
	var all: Array = Net.players()
	return not all.is_empty() and all.all(func(p: Node) -> bool: return Net.state(p).busy)

# Co-op: is p blacked out? What they carry is dropped, their task let go.
static func down(p: Node) -> bool:
	return Net.running and Net.state(p).stage == "blackout"

# Sectional door driver: panels are AnimatableBody3D (sync_to_physics) so collision follows.
class Opener extends Node3D:
	const PANELS := 4
	const PH := 0.6          # panel height along the track
	const VERT := 2.22       # vertical run of the track (panel centre y)
	const R := 0.5           # arc radius
	const U_MAX := 3.0       # track travel: the lowest panel ends past the curve, so all four lie flat under the ceiling
	const DIST := 3.2
	const TIME := 2.2
	var panels: Array[AnimatableBody3D] = []
	var centre := Vector3.ZERO
	var tz := 0.0            # door plane z (local = world, node sits at the origin)
	var t := 0.0
	var open := false
	var inside := AABB()     # garage interior: the door stays open while the player is in here

	func _physics_process(dt: float) -> void:
		var all: Array = Net.players()
		if not all.is_empty():   # any of them; every computer works it out by itself
			open = all.any(func(pl: Node3D) -> bool: return pl.global_position.distance_to(centre) < DIST or inside.has_point(pl.global_position))
		t = move_toward(t, 1.0 if open else 0.0, dt / TIME)
		var u := U_MAX * smoothstep(0.0, 1.0, t)
		for i in panels.size():
			place(panels[i], u + (i + 0.5) * PH)

	# position + tilt of a panel whose centre is at track length s
	func place(p: AnimatableBody3D, s: float) -> void:
		var arc := PI * 0.5 * R
		var y := s
		var z := tz
		var phi := 0.0
		if s > VERT + arc:
			y = VERT + R
			z = tz - R - (s - VERT - arc)
			phi = PI * 0.5
		elif s > VERT:
			phi = (s - VERT) / R
			y = VERT + R * sin(phi)
			z = tz - R + R * cos(phi)
		# one transform write: with sync_to_physics, setting position then rotation separately dropped the position
		p.transform = Transform3D(Basis(Vector3.RIGHT, -phi), Vector3(centre.x, y, z))

static func build(h) -> void:
	if not Engine.is_editor_hint():
		h.add_child(Echo.new())
	var x0: float = L.X0
	var gx0 := x0 - 5.675
	var gx1 := x0 - 0.075   # east face tucked 5 cm into the house wall: no crack
	var cx := (gx0 + gx1) * 0.5
	var dx0 := cx - OPEN_W * 0.5
	var dx1 := cx + OPEN_W * 0.5
	var zf := Z1 - FRONT
	# walls, floor slab, ceiling slab, flat roof cap
	h._box(Vector3(gx0, 0, Z0), Vector3(gx0 + WALL, H, Z1), "stucco")
	h._box(Vector3(gx1 - WALL, 0, Z0), Vector3(gx1, H, Z1), "stucco")
	h._box(Vector3(gx0, 0, Z0), Vector3(gx1, H, Z0 + WALL), "stucco")
	h._box(Vector3(gx0, 0, zf), Vector3(dx0, H, Z1), "stucco")
	h._box(Vector3(dx1, 0, zf), Vector3(gx1, H, Z1), "stucco")
	h._box(Vector3(dx0 - 0.1, OPEN_H, zf), Vector3(dx1 + 0.1, H, Z1), "stucco")
	h._box(Vector3(gx0 + 0.1, -0.05, Z0 + 0.1), Vector3(gx1 - 0.1, 0.02, zf + 0.05), "concrete")
	h._box(Vector3(gx0 + 0.1, H - 0.2, Z0 + 0.1), Vector3(gx1 - 0.1, H + 0.05, Z1 - 0.1), "plaster", false)
	h._box(Vector3(x0 - 5.975, H, -4.8), Vector3(gx1, H + 0.15, 6.45), "dark")
	# interior light
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(cx, H - 0.4, 0.5)
	lamp.omni_range = 8.0
	lamp.light_energy = 1.3
	lamp.light_color = Color(1.0, 0.9, 0.7)
	lamp.shadow_enabled = false
	h.add_child(lamp)
	h._box(Vector3(cx - 0.4, H - 0.27, 0.1), Vector3(cx + 0.4, H - 0.2, 0.9), "lampglow" if h.mats.has("lampglow") else "plaster", false)
	# sectional door, hanging just behind the front wall
	var op := Opener.new()
	op.tz = zf - 0.06
	op.centre = Vector3(cx, 1.0, Z1)
	op.inside = AABB(Vector3(gx0, -1.0, Z0), Vector3(gx1 - gx0, H + 2.0, Z1 - Z0))
	var pw := OPEN_W + 0.1 - 0.02
	for i in Opener.PANELS:
		var body := AnimatableBody3D.new()
		body.sync_to_physics = true
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(pw, Opener.PH - 0.02, 0.06)
		cs.shape = sh
		body.add_child(cs)
		var bm := BoxMesh.new()
		bm.size = sh.size
		bm.subdivide_width = int(pw / 1.2)
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = h.decal_mat("garage_panel", Vector2(sh.size.x, sh.size.y))
		body.add_child(mi)
		op.add_child(body)
		op.panels.append(body)
		op.place(body, (i + 0.5) * Opener.PH)
	h.add_child(op)
	op.position = Vector3.ZERO
	for i in Opener.PANELS:
		op.place(op.panels[i], (i + 0.5) * Opener.PH)
