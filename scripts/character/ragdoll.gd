# A limp body: 14 points (joints, head, palms) with weight, held together by the lengths of the bones, that fall, bump
# and drag over floors, stair treads and walls (Verlet). Nothing here is keyframed. character.gd's joints are rigid parts
# on pivots, so pose() can put them exactly where the points are; the guest's own processing is off meanwhile, or
# something later in the frame lays this pose over it (drag_guest.gd).
#   var r := Ragdoll.new(); r.setup(guest, floor_at); each physics step: r.step(dt); r.pose()
extends RefCounted

const Character := preload("res://scripts/character/character.gd")
const L := preload("res://scripts/house_layout.gd")
enum { HL, HR, SL, SR, N, T, EL, ER, WL, WR, KL, KR, AL, AR }   # hips, shoulders, neck, head, elbows, palms, knees, ankles
const R := [0.125, 0.125, 0.10, 0.10, 0.07, 0.115, 0.05, 0.05, 0.04, 0.04, 0.065, 0.065, 0.075, 0.075]   # m, how thick there
const LIGHT := [0.5, 0.5, 0.55, 0.55, 0.7, 0.8, 1.3, 1.3, 1.4, 1.4, 1.0, 1.0, 1.2, 1.2]   # 1 / weight
const BONES := [[HL, HR], [SL, SR], [HL, SL], [HR, SR], [HL, SR], [HR, SL], [N, SL], [N, SR], [N, HL], [N, HR], [T, N],
	[SL, EL], [SR, ER], [EL, WL], [ER, WR], [HL, KL], [HR, KR], [KL, AL], [KR, AR]]
const SOFT := [4, 5, 8, 9]          # of BONES: the trunk twists and gives a little
# no nearer than this share of the rest pose's distance: how far head, elbows, knees and legs bend
const LEAST := [[T, SL, 0.86], [T, SR, 0.86], [T, HL, 0.84], [T, HR, 0.84], [SL, WL, 0.4], [SR, WR, 0.4],
	[HL, AL, 0.45], [HR, AR, 0.45], [SL, KL, 0.76], [SR, KR, 0.76], [KL, KR, 0.7], [AL, AR, 0.7]]
const MOST := [[KL, KR, 0.5], [AL, AR, 0.62]]   # m, how far the legs fall apart
const CHAIN := [[N, T], [HL, KL], [HR, KR], [KL, AL], [KR, AR]]   # nothing solid in between (trunk and arms go where they are dragged)
const WIDE := [SL, SR, T, KL, KR, AL, AR]
const TRUNK := [SL, SR, N, T]
const SOLID := 1 | 1 << 11
const SUB := 4
const GRAVITY := 9.8
const NONE := -1000.0

var at := PackedVector3Array()
var was := PackedVector3Array()
var hands: Array = [null, null]     # where somebody holds the palms (Vector3), null = free
var hips: Variant = null            # Vector3: the hips are dragged along to there (level only)
var heading := Vector3.ZERO         # level, hips -> head: the trunk comes round to it
var keep := 0.992                   # of the speed, 240 times a second: less = calmer (nobody pulls)
var hit := 0.0                      # m/s, the hardest bump of the last step
var hit_at := HL
var g: CharacterBody3D

var _tread: Callable                # (point) -> height of a stair tread, NAN off the stairs
var _floor := PackedFloat32Array()
var _len := PackedFloat32Array()
var _least := PackedFloat32Array()
var _rest: Dictionary
var _h := 1.0
var _space: PhysicsDirectSpaceState3D
var _query := PhysicsShapeQueryParameters3D.new()
var _ball := SphereShape3D.new()

func setup(guest: CharacterBody3D, tread: Callable) -> void:
	g = guest
	_tread = tread
	_space = g.get_world_3d().direct_space_state
	_query.shape = _ball
	_query.collision_mask = SOLID
	_rest = g.get("_rest")
	_h = g.model.scale.y
	var l: Dictionary = _rest["l"]
	var r: Dictionary = _rest["r"]
	var top := Character.NECK_POS + Vector3(0, 0.2, 0.0)
	var rest := [l.H, r.H, l.S, r.S, Character.NECK_POS, top, l.E, r.E, l.P, r.P, l.K, r.K, l.A, r.A]
	for b: Array in BONES:
		_len.append((rest[b[0]] as Vector3).distance_to(rest[b[1]]) * _h)
	for b: Array in LEAST:
		_least.append((rest[b[0]] as Vector3).distance_to(rest[b[1]]) * _h * float(b[2]))
	# where they are now
	var j: Dictionary = g.joints
	for i in rest.size():
		at.append(Vector3.ZERO)
	for i in 2:
		var n: String = "l" if i == 0 else "r"
		at[HL + i] = (j["hip_" + n] as Node3D).global_position
		at[SL + i] = (j["shoulder_" + n] as Node3D).global_position
		at[EL + i] = (j["elbow_" + n] as Node3D).global_position
		at[WL + i] = (j["elbow_" + n] as Node3D).global_transform * ((_rest[n].P as Vector3) - (_rest[n].E as Vector3))
		at[KL + i] = (j["knee_" + n] as Node3D).global_position
		at[AL + i] = (j["ankle_" + n] as Node3D).global_position
	at[N] = (j["neck"] as Node3D).global_position
	at[T] = (j["neck"] as Node3D).global_transform * Vector3(0, 0.2, 0)
	was = at.duplicate()
	_floor.resize(at.size())

func middle(a: int) -> Vector3:   # of a pair
	return (at[a] + at[a + 1]) * 0.5

func shift(by: Vector3) -> void:
	for i in at.size():
		at[i] += by
		was[i] = at[i]

func _nudge(i: int, by: Vector3) -> void:   # moved without gaining speed
	at[i] += by
	was[i] += by

# ---------- the physics ----------

func step(dt: float) -> void:
	hit = 0.0
	var s0: Array = L.STAIRWELL
	var mid := (float(s0[1]) + float(s0[3])) * 0.5
	var land := lerpf(s0[0], s0[2], 0.27)
	var hip := middle(HL)
	for i in at.size():
		var p := at[i]
		if hip.x > land and p.x > land and hip.x < float(s0[2]) and hip.z > float(s0[1]) and hip.z < float(s0[3]):   # leaning over the railing: still this flight
			p.z = minf(p.z, mid - 0.05) if hip.z < mid else maxf(p.z, mid + 0.05)
		_floor[i] = _ground(p, R[i])
	_walls()
	var h := dt / SUB
	var fall := Vector3(0, -GRAVITY * h * h, 0)
	for s in SUB:
		for i in at.size():
			var v := (at[i] - was[i]) * keep
			if v.length() > 7.0 * h:
				v = v.normalized() * 7.0 * h
			elif v.length() < 0.3 * h:   # comes to rest
				v *= 0.9
			was[i] = at[i]
			at[i] += v + fall
		_guide(h)
		for k in 3:
			_hold()
			_bones()
		_limits()
		_land(h)

func _hold() -> void:
	for i in 2:
		if hands[i] != null:
			at[WL + i] = hands[i]

func _guide(h: float) -> void:
	var m := middle(HL)
	if hips != null:
		var d: Vector3 = (hips as Vector3) - m
		d.y = 0.0
		d = (d * 0.3).limit_length(4.0 * h)
		for i: int in at.size():   # the whole trunk; the legs mostly trail
			_nudge(i, d * (1.0 if i <= T else 0.5 if i in [KL, KR] else 0.0))
	var up := middle(SL) - m
	var level := Vector3(up.x, 0, up.z)
	if heading != Vector3.ZERO and level.length() > 0.08:
		var turn := clampf(level.signed_angle_to(heading, Vector3.UP) * 0.15, -5.0 * h, 5.0 * h)
		for i: int in TRUNK:
			var rel := at[i] - m
			_nudge(i, rel.rotated(Vector3.UP, turn) - rel)
	# the back is flat and the shoulder blades broad: it comes to lie face up
	up = up.normalized()
	var way := 0.0
	for a: int in [SL, HL]:
		var x := (at[a] - at[a + 1]).slide(up).normalized()
		var front := x.cross(up)
		var roll := atan2(x.y, front.y)
		if a == SL:
			way = signf(roll)
		elif absf(roll) > 2.0:   # face down: over the same side as the shoulders
			roll = absf(roll) * way
		var by := front * clampf(roll * 0.05, -3.0 * h, 3.0 * h) * 0.16
		_nudge(a, -by)
		_nudge(a + 1, by)

func _bones() -> void:
	for i in BONES.size():
		_pull(BONES[i][0], BONES[i][1], _len[i], 0.35 if i in SOFT else 1.0)

func _pull(a: int, b: int, long: float, k: float) -> void:
	var wa: float = 0.0 if a in [WL, WR] and hands[a - WL] != null else LIGHT[a]
	var wb: float = 0.0 if b in [WL, WR] and hands[b - WL] != null else LIGHT[b]
	var d := at[b] - at[a]
	var now := d.length()
	if now < 0.0001 or wa + wb == 0.0:
		return
	d *= (now - long) / now / (wa + wb) * k
	at[a] += d * wa
	at[b] -= d * wb

func _limits() -> void:
	for i in LEAST.size():
		var b: Array = LEAST[i]
		if at[b[0]].distance_squared_to(at[b[1]]) < _least[i] * _least[i]:
			_pull(b[0], b[1], _least[i], 0.5)
	for b: Array in MOST:
		if at[b[0]].distance_squared_to(at[b[1]]) > float(b[2]) * float(b[2]):
			_pull(b[0], b[1], b[2], 0.3)
	# knees only bend one way
	var x := (at[HL] - at[HR]).normalized()
	for i in 2:
		var leg := (at[AL + i] - at[HL + i]).normalized()
		var fore := leg.cross(x).normalized()
		var out := (at[KL + i] - at[HL + i]).dot(fore)
		if out < 0.015:
			var by := fore * (0.015 - out)
			at[KL + i] += by * 0.5
			at[HL + i] -= by * 0.15
			at[AL + i] -= by * 0.5

func _land(h: float) -> void:
	for i in at.size():
		if hands[0] != null and i == WL or hands[1] != null and i == WR:
			continue
		var deep: float = _floor[i] + R[i] - at[i].y
		if deep <= 0.0:
			continue
		var speed := (was[i].y - at[i].y) / h
		if speed > hit:
			hit = speed
			hit_at = i
		at[i].y += maxf(deep * 0.35, minf(deep, 0.006))
		was[i].y = at[i].y + speed * h * 0.12   # hardly any bounce
		was[i] = Vector3(lerpf(was[i].x, at[i].x, 0.16), was[i].y, lerpf(was[i].z, at[i].z, 0.16))
	for i in 2:   # shins and back over the edge of a step
		_edge(KL + i, AL + i, 0.06)
		_edge(HL + i, SL + i, 0.11)

func _edge(a: int, b: int, r: float) -> void:
	var m := (at[a] + at[b]) * 0.5
	var y: float = _tread.call(m)
	if not is_nan(y) and y + r > m.y:
		var by := Vector3(0, (y + r - m.y) * 0.3, 0)
		_nudge(a, by)
		_nudge(b, by)

# Floor under a point; on the stairs only the treads count (what is solid there is a ramp, and a
# railing as high as a wall).
func _ground(p: Vector3, r: float) -> float:
	var out := NONE
	for d: float in [-0.9, -0.6, -0.3, 0.0, 0.3, 0.6, 0.9]:   # round, so that it rolls over the edges
		var t: float = _tread.call(Vector3(p.x + d * r, p.y - r, p.z))
		if not is_nan(t):
			out = maxf(out, t - r * (1.0 - sqrt(1.0 - d * d)))
	if out != NONE:
		return out
	var s: Array = L.STAIRWELL
	if p.x > lerpf(s[0], s[2], 0.27) and p.x < float(s[2]) and p.z > float(s[1]) and p.z < float(s[3]):
		return NONE
	var hit_ := _space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.45, 0), p - Vector3(0, 1.6, 0), 1))
	if hit_.is_empty() or (hit_.normal as Vector3).y < 0.7 or (hit_.position as Vector3).y > p.y + 0.33:   # (a table top)
		return NONE
	return (hit_.position as Vector3).y

func _walls() -> void:
	var back := 0   # points already fetched back from behind something
	for c: Array in CHAIN:
		var a := at[c[0]]
		var b := at[c[1]]
		var hit_ := _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b + (b - a).normalized() * R[c[1]], SOLID))
		if hit_.is_empty() or absf((hit_.normal as Vector3).y) > 0.5 or (hit_.position as Vector3).y < _floor[c[1]] + 0.03:   # (the edge of the floor it lies on)
			continue
		var n: Vector3 = hit_.normal
		var deep: float = R[c[1]] - (b - (hit_.position as Vector3)).dot(n)
		if deep > 0.0:
			at[c[1]] += n * minf(deep, 0.12)
			was[c[1]] = at[c[1]]
			back |= 1 << int(c[1])
	for i: int in WIDE:   # along a wall or a railing
		if back & 1 << i:
			continue
		_ball.radius = R[i]
		_query.transform.origin = at[i]
		var pairs := _space.collide_shape(_query, 3)
		var push := Vector3.ZERO
		for k in range(0, pairs.size(), 2):
			var d := pairs[k + 1] - pairs[k]
			if pairs[k + 1].y > _floor[i] + 0.03 and absf(d.y) < Vector2(d.x, d.z).length() and d.length() > push.length():
				push = Vector3(d.x, 0, d.z)
		_nudge(i, push.limit_length(0.05))

# ---------- the body ----------

static func _basis(up: Vector3, x: Vector3) -> Basis:   # +x = their left, +z = front
	var y := up.normalized()
	var z := x.cross(y).normalized()
	return Basis(y.cross(z), y, z)

# The joints to the points. `body`: where the guest's own node stands meanwhile.
func pose(body: Transform3D) -> void:
	g.global_transform = body
	var j: Dictionary = g.joints
	var model: Node3D = g.model
	var inv := model.global_transform.affine_inverse()
	var turn := model.global_basis.orthonormalized().inverse()
	var hip := middle(HL)
	var up := (middle(SL) - hip).normalized()
	var hx := at[HL] - at[HR]
	# the pelvis follows the thighs a little: the waist bends
	var legs := (hip - middle(KL)).normalized()
	var pel := _basis(up.lerp(legs, 0.3) if up.dot(legs) > -0.5 else up, hx)
	var pelvis: Node3D = j["pelvis"]
	var h_rest: Vector3 = ((_rest["l"].H as Vector3) + (_rest["r"].H as Vector3)) * 0.5 - Character.PELVIS_AT
	pelvis.transform = Transform3D(turn * pel, inv * (hip - pel * h_rest * _h))
	var spine: Node3D = j["spine"]
	var s_rest: Vector3 = ((_rest["l"].S as Vector3) + (_rest["r"].S as Vector3)) * 0.5 - Character.SPINE_AT
	var chest := _basis(middle(SL) - pelvis.global_transform * spine.position, at[SL] - at[SR])
	chest = chest * Basis(Vector3.RIGHT, -atan2(s_rest.z, s_rest.y))
	spine.basis = pel.inverse() * chest
	var neck: Node3D = j["neck"]
	neck.quaternion = Quaternion(Vector3.UP, (chest.inverse() * (at[T] - neck.global_position)).normalized())
	for i in 2:
		var n: String = "l" if i == 0 else "r"
		var r: Dictionary = _rest[n]
		var s := 1.0 - 2.0 * i
		var sh: Node3D = j["shoulder_" + n]
		sh.position = (r.S as Vector3) - Character.SPINE_AT
		_limb(sh, j["elbow_" + n], r.S, r.E, r.P, at[WL + i], at[EL + i], chest * Vector3(s, 0, -0.3), -1.0)
		var th: Node3D = j["hip_" + n]
		_limb(th, j["knee_" + n], r.H, r.K, r.A, at[AL + i], at[KL + i], pel.z + pel.x * s * 0.3, 1.0)
		(j["ankle_" + n] as Node3D).basis = Basis(Vector3.UP, 0.35 * s) * Basis(Vector3.RIGHT, 0.45)   # the feet hang

# Two bones to `end`, the middle joint on the side where its point is; `side`: where to while the limb is nearly straight.
func _limb(root: Node3D, mid: Node3D, a: Vector3, b: Vector3, c: Vector3, end: Vector3, joint: Vector3, side: Vector3, bend: float) -> void:
	var inv := (root.get_parent() as Node3D).global_transform.affine_inverse()
	var goal := inv * end
	g.call("_ik", root, mid, a, b, c, goal, bend)
	var ax := (goal - root.position).normalized()
	var now := (root.quaternion * (b - a)).slide(ax)
	var to := (inv * joint - root.position).slide(ax) + (inv.basis.orthonormalized() * side).slide(ax).normalized() * 0.04
	if now.length() > 0.005 and to.length() > 0.01:
		root.quaternion = Quaternion(ax, now.signed_angle_to(to, ax)) * root.quaternion
