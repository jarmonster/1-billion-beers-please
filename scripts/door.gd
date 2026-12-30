# Framed hinged door. Origin = start of the wall opening, on the wall centreline, at floor level.
# The opening runs along local +x (0..opening), the wall normal is local z.
# The leaf is itself the AnimatableBody3D and rotates about its own origin (the hinge): a body with
# sync_to_physics only follows changes to ITS OWN transform, so rotating a parent left the collider shut.
class_name Door
extends Node3D

const T = preload("res://scripts/psx_textures.gd")
const OPEN_DIST := 1.8
const SWING := 1.3       # m from the middle of the opening: a player there would be hit by the closing leaf
const OPEN_ANGLE := deg_to_rad(95.0)
const OPEN_TIME := 0.35
const JAMB := 0.03     # jamb lining inside the opening
const CASING := 0.06   # trim width on the wall faces
const PROUD := 0.015   # trim stands off the wall faces (never coplanar with the plaster)
const LEAF_T := 0.045
const CLEAR := 0.005   # gap between the leaf and the jambs / floor
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Rooms = preload("res://scripts/rooms.gd")

static var handle_mat: ShaderMaterial

var leaf := AnimatableBody3D.new()
var centre := Vector3.ZERO   # middle of the opening, 1 m up (world space once in the tree)
var open := false
var sign_ := 1.0   # swing direction
var t := 0.0       # 0 closed .. 1 open

static func leaf_size(opening: float, height: float) -> Vector2:
	return Vector2(opening - 2.0 * (JAMB + CLEAR), height - JAMB - CLEAR - 0.012)

# glass: when given, the leaf is a slim frame in `mat` around a see-through pane. face: painted leaf (h.decal_mat).
func setup(opening: float, height: float, wall_th: float, mat: Material, glass: Material = null, face: Material = null) -> void:
	# frame: left jamb, right jamb, head; each box lines the opening and laps over both wall faces
	var fz := wall_th * 0.5 + PROUD
	for b in [[-CASING, 0.0, JAMB, height + CASING], [opening - JAMB, 0.0, opening + CASING, height + CASING],
			[-CASING, height - JAMB, opening + CASING, height + CASING]]:
		_box(self, Vector3(b[0], b[1], -fz), Vector3(b[2], b[3], fz), mat)
	# leaf (hinge at the left jamb)
	var w := opening - 2.0 * (JAMB + CLEAR)
	var y0 := 0.012
	var h := height - JAMB - CLEAR - y0
	leaf.sync_to_physics = true
	leaf.position = Vector3(JAMB + CLEAR, y0, 0)
	add_child(leaf)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(w, h, LEAF_T)
	shape.shape = box
	shape.position = Vector3(w * 0.5, h * 0.5, 0)
	leaf.add_child(shape)
	if glass == null:
		_box(leaf, Vector3(0, 0, -LEAF_T * 0.5), Vector3(w, h, LEAF_T * 0.5), face if face != null else mat)
	else:   # stiles + rails (overlapping, same material: no cracks) around a thinner pane
		var f := 0.07
		var zt := LEAF_T * 0.5
		for b in [[0.0, 0.0, f, h], [w - f, 0.0, w, h], [0.0, h - f, w, h], [0.0, 0.0, w, 0.14]]:
			_box(leaf, Vector3(b[0], b[1], -zt), Vector3(b[2], b[3], zt), mat)
		_box(leaf, Vector3(f - 0.01, 0.13, -zt * 0.4), Vector3(w - f + 0.01, h - f + 0.01, zt * 0.4), glass)
	# lever handle + rose plate on both faces, 1 m above the floor, near the free edge
	if handle_mat == null:
		handle_mat = ShaderMaterial.new()
		handle_mat.shader = load("res://shaders/psx.gdshader")
		handle_mat.set_shader_parameter("tex", T.make("metal"))
		handle_mat.set_shader_parameter("density", T.DENSITY["metal"])
		handle_mat.set_shader_parameter("tint", Vector3(6.2, 4.9, 2.6))
		handle_mat.set_shader_parameter("exact_depth", false)
	var hx := w - 0.07
	var hy := 1.0 - y0
	for s in [-1.0, 1.0]:
		var z0 := LEAF_T * 0.5
		_box(leaf, Vector3(hx - 0.025, hy - 0.04, s * z0), Vector3(hx + 0.025, hy + 0.04, s * (z0 + 0.01)), handle_mat)
		_box(leaf, Vector3(hx - 0.13, hy - 0.011, s * (z0 + 0.03)), Vector3(hx + 0.012, hy + 0.011, s * (z0 + 0.052)), handle_mat)
		_box(leaf, Vector3(hx - 0.011, hy - 0.011, s * (z0 + 0.005)), Vector3(hx + 0.011, hy + 0.011, s * (z0 + 0.035)), handle_mat)
	centre = Vector3(opening * 0.5, 1.0, 0)

func _box(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = hi - lo
	if bm.size.x > 0.4 and bm.size.y > 1.0:   # painted leaf: small cells against the affine warp
		bm.subdivide_width = 2
		bm.subdivide_height = 5
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (lo + hi) * 0.5
	if mat is StandardMaterial3D:   # glass: no shadow
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------- the kitchen door (locked with a key) ----------
# house_builder sets `blocker` (the solid body filling the doorway, also the navmesh obstacle) on this one door: it joins
# group "kitchen_door" and gets E spots on the leaf and beside the lock.
var blocker: StaticBody3D
var unlocked := false
var _spots: Array[Area3D] = []

func _ready() -> void:
	add_to_group("house_doors")
	var w: float = centre.x * 2.0
	centre = global_transform * centre
	if blocker == null:
		return
	add_to_group("kitchen_door")
	Net.mirror.thing("kitchen_door", self)
	var lw := w - 2.0 * (JAMB + CLEAR)
	_spots.append(Hotspot.make(leaf, Vector3(lw, 2.0, 0.17), Vector3(lw * 0.5, 1.05, 0), _use_key))
	_spots.append(Hotspot.make(self, Vector3(0.16, 0.4, 0.3), Vector3(w + 0.03, 1.1, 0), _use_key))
	_hints()

func _use_key() -> void:
	var pl := Net.who()
	if pl == null:
		return
	if not pl.keys.has("kitchen"):
		if not unlocked:
			Net.flash(pl, "Locked. You need the key", 1.5)
		return
	var who := inside_name() if unlocked else ""
	if who != "":   # never lock anybody in
		Net.flash(pl, "%s is still in there" % who, 2.0)
		return
	set_unlocked(not unlocked)

# Who would be locked into the kitchen now ("" = nobody). `except`: the flatmate doing the locking.
func inside_name(except := "") -> String:
	var cr := get_tree().get_first_node_in_group("crowd")
	if cr == null:
		return ""
	var mates: Node = cr.get("flatmates")
	if mates != null:
		var n: String = mates.kitchen_user(Vector3(centre.x, global_position.y, centre.z), except)
		if n != "":
			return n
	for g: Node3D in get_tree().get_nodes_in_group("guests"):
		if str(g.name) != except and not cr.is_gone(g) and cr.in_kitchen(g.global_position):
			return "Somebody"
	return ""

func set_unlocked(on: bool) -> void:
	if blocker == null or on == unlocked:
		return
	if not on and _doorway_taken():
		Net.flash(Net.who(), "Somebody is in the doorway", 2.0)
		return
	_apply_lock(on)
	Net.mirror.push("kitchen_door", [on])

func net_apply(d: Array) -> void:
	if bool(d[0]) != unlocked and blocker != null:
		_apply_lock(d[0])

func _apply_lock(on: bool) -> void:
	unlocked = on
	locked = not on
	blocker.collision_layer = 0 if on else 1
	_hints()
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_node("sound"):
		party.get_node("sound").sfx("lock", centre)

# Anyone standing in the opening itself (locking would trap them in the blocker).
func _doorway_taken() -> bool:
	var people: Array = get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("guests")
	var at: Array = people.map(func(n: Node3D) -> Vector3: return n.global_position)
	var cr := get_tree().get_first_node_in_group("crowd")
	if cr != null and cr.get("field") != null:
		at.append(cr.field.nearest_extra(centre, 1.0))
	var half := centre.distance_to(global_position * Vector3(1, 0, 1) + Vector3(0, centre.y, 0))
	for p: Vector3 in at:
		if p == Vector3.INF:
			continue
		var q := to_local(p)
		if absf(q.x - half) < half + 0.1 and absf(q.z) < 0.45 and absf(q.y) < 1.8:
			return true
	return false

func _hints() -> void:
	var pl := Net.who() if is_inside_tree() else null
	var has: bool = pl != null and pl.get("keys") != null and pl.keys.has("kitchen")
	if Net.running:   # one hint for every screen: does any of them have it
		has = Net.players().any(func(p: Node) -> bool: return p.keys.has("kitchen"))
	var text := "Locked. Where is the key?" if not has else ("Lock the kitchen" if unlocked else "Unlock the kitchen")
	if unlocked and not has:
		text = ""
	for s in _spots:
		s.set("hint", text)

var _extra := Vector3.INF   # nearest crowd extra (refreshed every 4th physics frame)
var locked := false   # set by house_builder: a locked room is on one side (stays shut)
var rooms: Array = []   # room keys on both sides ("" = outside)
var bath_key := ""    # room key of the bathroom on one side: stays shut while the crowd has it locked
var _crowd: Node

func _physics_process(dt: float) -> void:
	if blocker != null:
		_hints()
	if locked:
		if t > 0.0:   # just locked: swing shut through whoever stands in the arc (the doorway itself was free)
			t = move_toward(t, 0.0, dt / OPEN_TIME)
			leaf.rotation.y = sign_ * OPEN_ANGLE * smoothstep(0.0, 1.0, t)
			leaf.collision_layer = 0 if t > 0.0 else 1
		return
	if bath_key != "":
		if _crowd == null:
			_crowd = get_tree().get_first_node_in_group("crowd")
		if _crowd != null and _crowd.bathroom_locked(bath_key) and not (t > 0.0 and _in_the_way()):
			open = false
			t = move_toward(t, 0.0, dt / OPEN_TIME)
			leaf.rotation.y = sign_ * OPEN_ANGLE * smoothstep(0.0, 1.0, t)
			_solid()
			return
	# opens for the player and for guests; swings away from whoever is nearest
	var c := centre
	var who := Vector3.INF   # position of whoever is nearest
	var best := OPEN_DIST
	for n: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("guests"):
		var d := n.global_position.distance_to(c)
		if d < best:
			best = d
			who = n.global_position
	if (Engine.get_physics_frames() + get_instance_id()) % 4 == 0:   # extras (crowd field, no nodes): every 4th frame
		var cr := get_tree().get_first_node_in_group("crowd")
		_extra = cr.field.nearest_extra(c, OPEN_DIST) if cr != null and cr.field != null else Vector3.INF
	if who == Vector3.INF:
		who = _extra
	if who != Vector3.INF and not open:
		sign_ = 1.0 if to_local(who).z > 0.0 else -1.0
	open = who != Vector3.INF
	t = move_toward(t, 1.0 if open else 0.0, dt / OPEN_TIME)
	# +angle about y swings local +x toward -z: player on the +z side => positive (leaf swings away)
	leaf.rotation.y = sign_ * OPEN_ANGLE * smoothstep(0.0, 1.0, t)
	_solid()

# A player on the threshold: a bathroom's door does not lock itself against them.
func _in_the_way() -> bool:
	return Net.players().any(func(p: Node3D) -> bool: return p.global_position.distance_to(centre) < SWING)

# An open leaf blocks only the player (layer 12): the navmesh does not know open leaves, guests got wedged behind them.
func _solid() -> void:
	var l := 1 if t < 0.15 else (0 if Rooms.open_all else 1 << 11)   # (nor the player while the furniture is carried, acts 1 and 3)
	if leaf.collision_layer != l:
		leaf.collision_layer = l
