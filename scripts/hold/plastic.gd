# The better-looking bag a hand holds instead of the model (bag_empty.gd, bag_full.gd): a skin of plastic built anew every
# frame from rings, a short rope or pendulum it hangs on, and the thumb of the grip. All of it hangs on the item itself, so it
# is gone with it.
extends RefCounted

const SHADER := preload("res://shaders/plastic.gdshader")
static var _mats := {}

var skin: MeshInstance3D
var at := Vector3.ZERO          # where the bag hangs, world space; the mesh lives in world axes from there
var turn := 0.0                 # yaw of the hand ...
var trail := 0.0                # ... and of the lower end, which follows later
var load := 0.0                 # how hard it pulls on the hand: 0 hanging still, + pulled down, - weightless
var speed := 0.0                # of the hand, m/s
var rope: PackedVector3Array = []
var _was: PackedVector3Array = []
var _hidden: Array[MeshInstance3D] = []
var _thumb: MeshInstance3D
var _own: Node3D                # the thumb of the open hand
var _v := Vector3.ZERO
var _spin := 0.0
var _load_v := 0.0
var _fresh := true
var _dt := 0.0
var _w := Transform3D.IDENTITY  # arms space -> world
var _vs := PackedVector3Array()
var _uv := PackedVector2Array()
var _ix := PackedInt32Array()

func on(n: Node3D, crease := 5.0, gloss := 1.0) -> void:
	off()
	for c: Node in n.find_children("*", "MeshInstance3D", true, false):
		if (c as MeshInstance3D).visible:
			_hidden.append(c)
			(c as MeshInstance3D).visible = false
	var key := Vector2(crease, gloss)
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("crease", crease)
		m.set_shader_parameter("gloss", gloss)
		_mats[key] = m
	skin = MeshInstance3D.new()
	skin.mesh = ArrayMesh.new()
	skin.material_override = _mats[key]
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skin.extra_cull_margin = 2.0
	n.add_child(skin)
	_fresh = true
	rope = []

func off() -> void:
	for mi: MeshInstance3D in _hidden:
		if is_instance_valid(mi):
			mi.visible = true
	_hidden.clear()
	for n: Node in [skin, _thumb]:
		if n != null and is_instance_valid(n):
			n.free()
	skin = null
	_thumb = null
	if _own != null and is_instance_valid(_own):   # the hand has its own thumb again
		_own.visible = true
	_own = null

func tick(dt: float) -> void:
	_dt = dt

# ---------- hanging ----------

# The hand's grip point is at `grip` (arms space) now. `parts` pieces of `piece` m hang from it; `drag` = the air on them,
# `stiff` = how much each piece keeps the direction of the one above it, `calm` = how soon the swinging dies away.
func hang(p: Node3D, grip: Vector3, parts: int, piece: float, drag: float, stiff: float, calm: float) -> void:
	_w = p.cam.global_transform * p.arms.transform
	var now := _w * grip
	var e: Vector3 = p.cam.global_basis.get_euler()
	# looking up, "down" turns along: a bag hanging straight down would swing into the face; looking down a little, or only its top shows
	var down := (Basis(Vector3.UP, e.y) * Basis(Vector3.RIGHT, maxf(e.x - 0.1, 0.0) + minf(e.x + 0.2, 0.0) * 0.4)) * Vector3.DOWN
	if _fresh or now.distance_to(at) > 0.6 or rope.size() != parts + 1:
		_fresh = false
		rope.resize(parts + 1)
		for i in parts + 1:
			rope[i] = down * piece * i
		_was = rope.duplicate()
		_v = Vector3.ZERO
		turn = e.y
		trail = e.y
		_spin = 0.0
		_dt = 0.0
	if _dt > 0.0:
		var v := (now - at) / _dt
		var push := (v - _v).limit_length(0.5) / _dt   # what a step or a turn does to it
		_v = v
		speed = v.length()
		var air := (v * drag).limit_length(9.0)
		for i in range(1, parts + 1):
			var old := rope[i]
			rope[i] += (old - _was[i]) * exp(-calm * _dt) + (down * 9.8 - push * 0.5 - air) * _dt * _dt
			_was[i] = old
		for k in 4:
			for i in range(1, parts + 1):
				if i > 1 and stiff > 0.0:
					rope[i] = rope[i].lerp(rope[i - 1] + (rope[i - 1] - rope[i - 2]), stiff)
				rope[i] = rope[i - 1] + (rope[i] - rope[i - 1]).normalized() * piece
		turn = e.y
		_spin += (angle_difference(trail, turn) * 60.0 - _spin * 7.0) * _dt
		trail += _spin * _dt
		trail = turn - clampf(angle_difference(trail, turn), -1.1, 1.1)
		_load_v += (clampf(push.y * 0.06, -0.8, 0.8) * 160.0 - load * 160.0 - _load_v * 11.0) * _dt
		load = clampf(load + _load_v * _dt, -1.0, 1.0)
		_dt = 0.0
	at = now

func item() -> Transform3D:   # what place() has to return
	return _w.affine_inverse() * Transform3D(Basis(), at)

# Along the rope, 0..1: x across (to the right), y up along it, z towards the player.
func along(v: float) -> Transform3D:
	var n := rope.size() - 1
	var f := clampf(v, 0.0, 1.0) * n
	var i := mini(int(f), n - 1)
	var a := rope[i]
	var b := rope[i + 1]
	var d0 := (b - rope[maxi(i - 1, 0)]).normalized()
	var d1 := (rope[mini(i + 2, n)] - a).normalized()
	var y := -d0.lerp(d1, f - i).normalized()
	var x := Vector3(cos(lerpf(turn, trail, v)), 0, -sin(lerpf(turn, trail, v)))
	x = (x - y * x.dot(y)).normalized()
	return Transform3D(Basis(x, y, x.cross(y)), a.lerp(b, f - i))

func hand(h: Transform3D, q: Vector3, s := 1.3) -> Vector3:   # a point of the hand (arm units) in the mesh
	return _w * (h * (q * s)) - at

func arm(q: Vector3) -> Vector3:   # a point in arms space in the mesh
	return _w * q - at

# ---------- skin ----------

func begin() -> void:
	_vs.clear()
	_uv.clear()
	_ix.clear()

# A tube through the rings (all with the same number of points, running clockwise seen from above); `v0`..`v1` = its part of the creases.
func tube(rings: Array, v0 := 0.0, v1 := 1.0, closed := false) -> void:
	var n: int = (rings[0] as PackedVector3Array).size()
	var base := _vs.size()
	for i in rings.size():
		var r: PackedVector3Array = rings[i]
		for k in n + 1:
			_vs.append(r[k % n])
			_uv.append(Vector2(float(k) / n, lerpf(v0, v1, float(i) / (rings.size() - 1))))
	for i in rings.size() - 1:
		for k in n:
			var a := base + i * (n + 1) + k
			var b := a + n + 1
			_ix.append_array([a, b, a + 1, a + 1, b, b + 1])
	if closed:
		var last: PackedVector3Array = rings[-1]
		var mid := Vector3.ZERO
		for q: Vector3 in last:
			mid += q / n
		_vs.append(mid)
		_uv.append(Vector2(0.5, v1))
		for k in n:
			_ix.append_array([base + (rings.size() - 1) * (n + 1) + k + 1, base + (rings.size() - 1) * (n + 1) + k, _vs.size() - 1])

func done() -> void:
	var m := skin.mesh as ArrayMesh
	m.clear_surfaces()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _vs
	arr[Mesh.ARRAY_TEX_UV] = _uv
	arr[Mesh.ARRAY_INDEX] = _ix
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

# ---------- thumb ----------

# The right thumb along `path` (arm units), instead of the ones the hand has.
func thumb(p: Node3D, h: Transform3D, path: Array) -> void:
	if _thumb == null:
		_thumb = p._loft(path, [Vector2(0.015, 0.012), Vector2(0.0135, 0.012), Vector2(0.0115, 0.0105), Vector2(0.0105, 0.0095),
			Vector2(0.006, 0.0055)], p.skin_mats[1])
		skin.get_parent().add_child(_thumb)
	var on_arm := Transform3D(h.basis.orthonormalized().scaled_local(Vector3.ONE * p.ARM_SCALE), h.origin)
	_thumb.transform = item().affine_inverse() * on_arm
	if not p._act in ["cup", "shot", "knock"] and p._ball == null:   # also during a puff of the left hand
		for t: Node3D in p.arm_r.get_meta("thumbs"):
			t.visible = false
		_own = p.arm_r.get_meta("thumbs")[0]

static func rnd(i: int) -> float:   # always the same lumps, -1..1
	return fposmod(sin(i * 127.1 + 3.7) * 43758.5453, 2.0) - 1.0
