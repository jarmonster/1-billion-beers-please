# How the kitchen key is held in the left hand (player.gd), what lies under key.gd: the key, its ring and its tag as loose parts, a thumb made
# for the grip, and small pendulums, so everything hangs, lags and settles by its weight. Points of the hand are in the units of
# player.gd `_build_arms` for the RIGHT hand (-x thumb side, -y palm, -z fingers), `at()` mirrors and scales them.
extends RefCounted

const Kitchen := preload("res://scripts/props/kitchen.gd")
const DOWN_T := 0.17   # s: the hand is below the view, now the key is in it ...
const UP_T := 0.55     # ... and back up
const KP := [Vector3(-0.027, 0.006, -0.1), Vector3(-0.009, 0.006, -0.104), Vector3(0.009, 0.006, -0.104), Vector3(0.027, 0.006, -0.1)]
const LEN := [0.086, 0.094, 0.088, 0.070]
const BENT := [[8, 26, 40], [12, 32, 46], [16, 38, 52], [22, 44, 58]]

# A weight on a hinge: x = swing to the right, y = swing away from the eye (rad).
class Pend:
	var a := Vector2.ZERO
	var v := Vector2.ZERO
	var rest := Vector2.ZERO
	var w: float     # rad/s
	var d: float     # damping, 1 = none left
	var len: float   # m to the middle of the weight
	var lo := -1.2   # how far it can go to the left (the hand) and to the right
	var hi := 1.2

	func _init(omega: float, damp: float, length: float, at := 0.0) -> void:
		w = omega
		d = damp
		len = length
		rest.x = at
		a.x = at

	func step(acc: Vector3, tilt: float, dt: float) -> void:
		var to := rest + Vector2(0, tilt)
		v += ((to - a) * w * w - v * 2.0 * d * w + Vector2(-acc.x, acc.z) / len) * dt
		a += v * dt
		if a.x < lo or a.x > hi:   # knocks against the hand
			a.x = clampf(a.x, lo, hi)
			v.x *= -0.3
		a.y = clampf(a.y, -0.9, 0.9)

	func basis() -> Basis:   # for a part that hangs along -y
		return Basis(Vector3.BACK, a.x) * Basis(Vector3.RIGHT, a.y)

var t := 0.0           # runs while it is held
var _dt := 0.0
var _key: Node3D
var _thumb: MeshInstance3D
var _p: Node3D
var _last := Vector3.INF
var _vel := Vector3.ZERO
var _acc := Vector3.ZERO

# ---------- what key.gd fills in ----------

func _parts(_root: Node3D) -> void:
	pass

func _pose_xf(_p: Node3D) -> Transform3D:   # the RIGHT hand's pose, see player.gd _xf()
	return Transform3D.IDENTITY

func _grip() -> Dictionary:   # {"curl", "tip", "thumb": 5 points, "side": [4] sideways turn of the fingers}
	return {}

func _hang(_p: Node3D, _hand: Transform3D, _acc: Vector3, _tilt: float, _dt: float) -> void:   # places the parts (arms space)
	pass

# ---------- the interface ----------

func make() -> Node3D:
	t = 0.0
	_last = Vector3.INF
	_vel = Vector3.ZERO
	_acc = Vector3.ZERO
	_key = Node3D.new()
	_parts(_key)
	_key.tree_exited.connect(_let_go)
	return _key

func tick(p: Node3D, dt: float) -> void:
	t += dt
	_dt = dt
	_p = p

func pose(p: Node3D, _step: float, _ph: float) -> Transform3D:
	var x := _pose_xf(p)
	x.origin.y -= 0.42 * (1.0 - smoothstep(DOWN_T, UP_T, t))   # fetches it from below the view
	return p._mirror(x)

func fingers(p: Node3D) -> Dictionary:
	if p._mode == "two" or p._ghost != null:   # both hands carry: the fingers belong to the crate
		var g: Dictionary = p.Grips.hand(p._two_kind, -1, p._two_size)
		var curl: Array = []
		var tip: Array = []
		for j in 4:
			curl.append(float(g.curl[j]) * lerpf(1.0, g.open_curl, p._two_open))
			tip.append(lerpf(g.tip[j], g.open_tip, p._two_open) if g.open_tip != 0.0 else float(g.tip[j]))
		return {"curl": curl, "tip": tip, "wrap": false}
	var g := _grip()
	return {"curl": g.curl, "tip": g.tip, "wrap": false}

func place(p: Node3D, hand: Transform3D) -> Transform3D:
	_p = p
	var mine: bool = p._mode != "two" and p._ghost == null and t > DOWN_T * 0.8
	_take_hand(p, mine)
	for n: Node3D in _key.get_children():
		n.visible = t > DOWN_T
	var cam: Camera3D = p.cam
	if _dt > 0.0:
		var now: Vector3 = cam.global_transform * p.arms.transform * at(hand, Vector3(-0.02, -0.03, -0.1))
		if _last == Vector3.INF or now.distance_to(_last) > 0.6:   # just taken, or set down somewhere else
			_vel = Vector3.ZERO
			_acc = Vector3.ZERO
		else:
			var v := (now - _last) / _dt
			var k := 1.0 - exp(-22.0 * _dt)
			var was := _vel
			_vel = _vel.lerp(v, k)
			_acc = (cam.global_basis.inverse() * ((_vel - was) / _dt)).limit_length(9.0)
		_last = now
	_hang(p, hand, _acc, -cam.rotation.x * 0.4, _dt)   # looking down it hangs away from the eye, but stays readable
	_dt = 0.0   # placed twice in one tick: no second step
	return Transform3D.IDENTITY

# ---------- the hand ----------

static func at(hand: Transform3D, q: Vector3) -> Vector3:
	return hand * (Vector3(-q.x, q.y, q.z) * 1.3)

static func dir(hand: Transform3D, q: Vector3) -> Vector3:
	return (hand.basis * Vector3(-q.x, q.y, q.z)).normalized()

# The joints of a bent finger, knuckle to tip.
static func joints(j: int, curl: float, tip: float) -> Array[Vector3]:
	var kp: Vector3 = KP[j]
	var out: Array[Vector3] = [kp]
	var q := kp
	for i in 3:
		var a := -deg_to_rad(BENT[j][i]) + curl + (tip if i > 0 else 0.0)
		q += Vector3(sin(deg_to_rad(j * 2.0 - 2.0)), sin(a), -cos(a)).normalized() * float(LEN[j]) * [0.45, 0.31, 0.24][i]
		out.append(q)
	return out

# The grip's own thumb instead of the ones in player.gd, and fingers turned sideways; off = everything back.
func _take_hand(p: Node3D, on: bool) -> void:
	var a: Node3D = p.arm_l
	var thumbs: Array = a.get_meta("thumbs")
	var fl: Array = a.get_meta("fingers")
	var g := _grip()
	if _thumb == null:
		var rad := [Vector2(0.015, 0.012), Vector2(0.0135, 0.012), Vector2(0.0118, 0.0108), Vector2(0.0108, 0.0096), Vector2(0.007, 0.0062)]
		_thumb = p._loft(g.thumb, rad, p.skin_mats[1], -1.0)
		a.add_child(_thumb)
	_thumb.visible = on
	if on:
		for n: Node3D in thumbs:
			n.visible = false
	for j in 4:
		(fl[j] as Node3D).rotation.y = -float(g.side[j]) if on and g.has("side") else 0.0

func _let_go() -> void:   # the key left the hand (pocket, fridge)
	if _thumb != null and is_instance_valid(_thumb):
		_thumb.visible = false   # kept for next time: drag_guest.gd holds on to the arm meshes, a freed one breaks its end()
	if _p != null and is_instance_valid(_p) and is_instance_valid(_p.arm_l):
		for f: Node3D in _p.arm_l.get_meta("fingers"):
			f.rotation.y = 0.0
		if _p._mode != "two" and _p._ghost == null:
			(_p.arm_l.get_meta("thumbs")[0] as Node3D).visible = true

# ---------- the parts, metres ----------

# Hangs along -y from the middle of the hole in its bow, flat side to the eye.
static func key_part() -> Node3D:
	var n := Node3D.new()
	var o: Array[Vector2] = []
	var i: Array[Vector2] = []
	for k in 10:
		var c := Vector2.from_angle(TAU * k / 10.0)
		o.append(c * Vector2(0.0185, 0.0165) + Vector2(0, -0.004))
		i.append(c * 0.0066)
	_add(n, _plate(o, i, 0.005), "brass")
	_box3(n, Vector3(-0.0042, -0.078, -0.002), Vector3(0.0042, -0.018, 0.002), "brass")
	_box3(n, Vector3(-0.0062, -0.028, -0.003), Vector3(0.0062, -0.0225, 0.003), "brass")   # collar
	_box3(n, Vector3(0.002, -0.0775, -0.0018), Vector3(0.0165, -0.0675, 0.0018), "brass")   # teeth
	_box3(n, Vector3(0.002, -0.0625, -0.0018), Vector3(0.0135, -0.0535, 0.0018), "brass")
	return n

# Hangs along -y from the hole at its top.
static func tag_part() -> Node3D:
	var n := Node3D.new()
	var o: Array[Vector2] = [Vector2(0.007, 0.007), Vector2(0.0175, -0.005), Vector2(0.0175, -0.028), Vector2(0.0155, -0.05),
		Vector2(-0.0155, -0.05), Vector2(-0.0175, -0.028), Vector2(-0.0175, -0.005), Vector2(-0.007, 0.007)]
	var i: Array[Vector2] = []
	for k in 8:
		i.append(Vector2.from_angle(TAU * (0.5 - k) / 8.0 + PI * 0.25) * 0.0036)
	_add(n, _plate(o, i, 0.005), "red")
	_box3(n, Vector3(-0.0125, -0.0405, -0.0036), Vector3(0.0125, -0.017, 0.0036), "top")   # the paper: two lines of writing
	_box3(n, Vector3(-0.0085, -0.0265, -0.0042), Vector3(0.0085, -0.0225, 0.0042), "black")
	_box3(n, Vector3(-0.0085, -0.0355, -0.0042), Vector3(0.002, -0.0315, 0.0042), "black")
	return n

# Lies in the x-y plane round its middle.
static func ring_part(r: float, tube := 0.0019) -> Node3D:
	var n := Node3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r - tube
	tm.outer_radius = r + tube
	tm.rings = 14
	tm.ring_segments = 5
	var mi := _add(n, tm, "steel_dark")
	mi.rotation.x = PI * 0.5
	return n

static func _add(n: Node3D, m: Mesh, mat: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Kitchen._m(mat)
	n.add_child(mi)
	return mi

static func _box3(n: Node3D, a: Vector3, b: Vector3, mat: String) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = b - a
	var mi := _add(n, bm, mat)
	mi.position = (a + b) * 0.5
	return mi

# A flat plate with a hole; both outlines have the same number of points and start on the same side.
static func _plate(o: Array[Vector2], i: Array[Vector2], thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := thick * 0.5
	for k in o.size():
		var k2 := (k + 1) % o.size()
		for s: float in [1.0, -1.0]:
			_quad(st, _v(o[k], h * s), _v(o[k2], h * s), _v(i[k2], h * s), _v(i[k], h * s), Vector3(0, 0, s))
		var out := ((o[k] + o[k2]) * 0.5 - (i[k] + i[k2]) * 0.5).normalized()
		_quad(st, _v(o[k], h), _v(o[k2], h), _v(o[k2], -h), _v(o[k], -h), Vector3(out.x, out.y, 0))
		_quad(st, _v(i[k], h), _v(i[k2], h), _v(i[k2], -h), _v(i[k], -h), -Vector3(out.x, out.y, 0))
	return st.commit()

static func _v(q: Vector2, z: float) -> Vector3:
	return Vector3(q.x, q.y, z)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	var q := [a, b, c, a, c, d] if (b - a).cross(c - a).dot(n) < 0.0 else [a, c, b, a, d, c]   # front = clockwise
	for v: Vector3 in q:
		st.set_normal(n)
		st.add_vertex(v)
