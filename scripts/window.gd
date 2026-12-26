# A window that opens: wooden sashes swinging into the room, hinged at the frame (wide windows: a double casement, the
# centre strip rides on the left sash). house_builder makes one per window of a room people can get into (usable(),
# never bathrooms: their windows stay fixed panes);
# the frame and sill stay with trim.gd, which hands over the outside glow (hidden while open) and the curtains
# (gathered aside while open, clear of the sashes). Group "windows". E toggles it, guests open it (set_open).
# Open windows let the music out: party.gd multiplies the danger from loud music by their number.
extends Node3D

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const ANGLE := deg_to_rad(80.0)
const TIME := 0.5

var key := ""        # room inside
var open := false
var at := Vector3.ZERO   # floor point inside, in front of the sash
var id: Array = []   # [level, wall, opening], so trim.gd finds its window
var _t := 0.0
var _swing := 1.0
var _q := 1.0        # local z towards the room
var _width := 0.0
var _hgt := 0.0
var _sashes: Array = []     # [node (at its hinge), direction along x (1 / -1), length]
var _angles: Array = []     # per sash, how far it can go
var _curtains: Array = []   # [node at the curtain's outer edge, scale.x when gathered]
var _glow: MeshInstance3D = null
var _body := StaticBody3D.new()
var _spot: Area3D

# [inside sign on the world axis across the wall, room key]
static func inside_of(lvl: int, w: Array, o: Array) -> Array:
	var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
	var c := Vector3(w[0] + (float(o[0]) if ax else 0.0), L.base(lvl) + 0.5, w[1] + (0.0 if ax else float(o[0])))
	var n := Vector3(0, 0, 0.7) if ax else Vector3(0.7, 0, 0)
	var k := Rooms.room_at(c + n)
	if k != "" and not Rooms.is_balcony(k):
		return [1.0, k]
	return [-1.0, Rooms.room_at(c - n)]

static func usable(key_: String) -> bool:
	return key_ != "" and not Rooms.is_bathroom(key_) and (key_ == "0:Kitchen" or not Rooms.is_locked(key_))

func setup(h: Node, lvl: int, w: Array, o: Array) -> void:
	add_to_group("windows")
	var ins := inside_of(lvl, w, o)
	key = ins[1]
	var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
	var r: Array = L.OPEN[o[2]]
	var width: float = o[1]
	var hgt: float = float(r[1]) - float(r[0])
	var t0: float = float(o[0]) - width * 0.5
	position = Vector3(w[0] + (t0 if ax else 0.0), L.base(lvl) + float(r[0]), w[1] + (0.0 if ax else t0))
	rotation.y = 0.0 if ax else -PI * 0.5       # local +x along the wall
	var q: float = ins[0] if ax else -float(ins[0])   # local z towards the room
	_q = q
	_swing = -q
	_width = width
	_hgt = hgt
	id = [lvl, w, o]
	var wood: Material = h.mats[h.tint("door", Color(0.62, 0.55, 0.55))]
	var glass: Material = h.mats["glass"]
	var x0 := 0.06
	var x1 := width - 0.06
	var wide := width > 1.4
	var length := (x1 - x0) * 0.5 if wide else x1 - x0
	for d: int in ([1, -1] if wide else [1]):
		var sash := Node3D.new()
		sash.position.x = x0 if d > 0 else x1
		add_child(sash)
		_pane(sash, 0.002 if d > 0 else -length + 0.002, length - 0.002 if d > 0 else -0.002, 0.064, hgt - 0.064, wood, glass)
		_sashes.append([sash, d, length])
		_angles.append(ANGLE)
	if wide:   # the centre strip (the gable's is dark underside wood)
		var strip: Material = h.mats["soffit"] if (w as Array).size() < 5 else wood
		_box(_sashes[0][0], Vector3(length - 0.045, 0.064, -0.035), Vector3(length + 0.045, hgt - 0.064, 0.035), strip)
	var hs: Array = _sashes.back()   # handle near the free edge
	var d_: float = hs[1]
	_box(hs[0], Vector3(d_ * (hs[2] - 0.06), hgt * 0.45, q * 0.02), Vector3(d_ * (hs[2] - 0.035), hgt * 0.45 + 0.13, q * 0.06), h.mats[h.tint("metal", Color(4, 4, 4))])
	# nobody climbs out: the whole opening stays solid
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(width, hgt, 0.04)
	cs.shape = bs
	cs.position = Vector3(width * 0.5, hgt * 0.5, 0)
	_body.add_child(cs)
	add_child(_body)
	_spot = Hotspot.make(self, Vector3(width, hgt, 0.34), Vector3(width * 0.5, hgt * 0.5, q * 0.12), _clicked, "Open the window")
	var p := transform * Vector3(width * 0.5 if wide else (x0 + x1) * 0.5, 0, q * 0.75)
	at = Vector3(p.x, L.base(lvl), p.z)
	Net.mirror.thing(_key(), self)

# The warm glow seen from outside; `xf` in house space.
func add_glow(mesh: Mesh, mat: Material, xf: Transform3D) -> void:
	_glow = MeshInstance3D.new()
	_glow.mesh = mesh
	_glow.material_override = mat
	_glow.transform = transform.affine_inverse() * xf
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glow)

# Curtains drawn `shut` m in from 0.16 m outside each side of the opening.
func add_curtains(mat: Material, shut: float) -> void:
	for d: int in [1, -1]:
		var c := Node3D.new()
		c.position.x = -0.16 if d > 0 else _width + 0.16
		add_child(c)
		_box(c, Vector3(0, -0.12, _q * 0.15), Vector3(d * shut, _hgt + 0.13, _q * 0.215), mat)
		_curtains.append([c, minf(1.0, 0.2 / shut)])

# Widest angle (up to ANGLE) the sash can swing to without going through a wall or furniture.
func _clear_angle(sash: Node3D, d: float, length: float) -> float:
	if not is_inside_tree():
		return ANGLE
	var shape := BoxShape3D.new()
	shape.size = Vector3(length - 0.2, _hgt - 0.2, 0.04)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 0xFFFFF & ~(Hotspot.LAYER | (1 << 12) | (1 << 13))   # not hotspots, people, the player
	query.exclude = [_body.get_rid()]
	var space := get_world_3d().direct_space_state
	var best := 0.0
	for deg in range(20, int(rad_to_deg(ANGLE)) + 1, 10):
		var turn := Basis(Vector3.UP, _swing * d * deg_to_rad(deg))
		query.transform = global_transform * Transform3D(turn, sash.position) * Transform3D(Basis(), Vector3(d * (length * 0.5 + 0.1), _hgt * 0.5, 0))
		if not space.intersect_shape(query, 1).is_empty():
			break
		best = deg_to_rad(deg)
	return best

func _pane(parent: Node3D, a: float, b: float, y0: float, y1: float, wood: Material, glass: Material) -> void:
	var f := 0.055
	for e: Array in [[a, y0, a + f, y1], [b - f, y0, b, y1], [a, y0, b, y0 + f], [a, y1 - f, b, y1]]:
		_box(parent, Vector3(e[0], e[1], -0.022), Vector3(e[2], e[3], 0.022), wood)
	_box(parent, Vector3(a + f - 0.01, y0 + f - 0.01, -0.006), Vector3(b - f + 0.01, y1 - f + 0.01, 0.006), glass)

func _box(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# Room for the sashes to swing? (physics frame)
func can_open() -> bool:
	for i in _sashes.size():
		_angles[i] = _clear_angle(_sashes[i][0], _sashes[i][1], _sashes[i][2])
	return _angles.max() > 0.0

func _key() -> String:
	return "window %s" % position.snapped(Vector3.ONE * 0.01)

func _clicked() -> void:
	var was := open
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and jobs.has_node("calm_job"):
		jobs.get_node("calm_job").acted_by(Net.who())
	set_open(not open)
	if open == was:
		Net.flash(Net.who(), "Something is in the way", 1.5)

func set_open(on: bool) -> void:
	if on == open:
		return
	if on:
		if not can_open():
			return   # boarded up by furniture (the attic's LED wall): stays shut, so it lets no noise out either
	_apply(on)
	Net.mirror.push(_key(), [on])

# Co-op client: as the host has it.
func net_apply(d: Array) -> void:
	var on: bool = d[0]
	if on == open:
		return
	if on and not can_open():
		_angles.fill(ANGLE)
	_apply(on)

func _apply(on: bool) -> void:
	open = on
	_spot.set("hint", "Close the window" if on else "Open the window")
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_node("sound"):
		party.get_node("sound").sfx("window", global_position)

func _process(dt: float) -> void:
	var goal := 1.0 if open else 0.0
	if _t != goal:
		_t = move_toward(_t, goal, dt / TIME)
		var e := smoothstep(0.0, 1.0, _t)
		for i in _sashes.size():
			(_sashes[i][0] as Node3D).rotation.y = _swing * float(_sashes[i][1]) * float(_angles[i]) * e
		for c: Array in _curtains:   # out of the way before the sashes reach them
			(c[0] as Node3D).scale.x = lerpf(1.0, c[1], minf(1.0, e * 2.0))
		if _glow != null:
			_glow.visible = _t == 0.0
