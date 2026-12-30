# Two people carry one piece. The one who grabs it leads; the other end follows exactly in their track, so whatever way the
# leader walked, the piece fits, through doors and on stairs. Walking back rewinds the track. No collisions of its own.
# On the stairs a wide piece lies on its side, its top towards the railing, and is led round the ends of the railing (guided()).
# That hangs only on where everybody is, not on a clock: standing still and walking back look right, too.
#   var pc := PairCarry.new(); main.add_child(pc); pc.start(piece, player, mate)     mate: a Character, moved as a puppet meanwhile
#   pc.put() -> bool     false = not here (stairs, doorway), said to the player; else signal down(piece) once it stands
# The leader is anything with global_position and hold_two_handed() / take().
# Co-op: every computer runs its own (haul.gd starts and ends them together). Leader and mate may be players: a friend's body only gets
# its hands full, this computer's own player is led as the mate (meta "led", player.gd). swap(mate) = somebody else takes the other end.
extends Node3D

signal down(piece: Node3D)

const L = preload("res://scripts/house_layout.gd")

const LIFT := 0.32       # m off the floor
const LIFT_T := 0.45
const HAND := 0.42       # from the leader's middle to their end of the piece
const MATE := 0.42       # ... and from the other end to the mate's middle
const STEP := 0.06       # m between two points of the track
const PACE := 0.8        # walking speed times this (player.gd spd, meta "pace")
# the stairwell (house_builder.gd _build_stairs)
const LANDING := 0.27    # share of its length that is landing
const RAIL := 0.11       # from the middle between the flights to the piece: railing, posts, a little air
const WALLS := Vector2(0.14, 0.08)   # the walls' inner faces inside L.STAIRWELL: west, north / south
const TURN := Vector2(1.6, 1.0)      # m from the stairs: starts to turn on its side .. lies on it
const REACH := 0.35      # this much before a piece gets to the end of the railing it starts to give way
const ROUND := Vector3(0.45, 1.3, 2.3)   # m of the track before and after the middle of the landing: slides across .. swings round .. is still being led

const FAST := Vector2(7.0, 9.0)         # on the stairs: at most so many m/s, radians/s

var piece: Node3D
var lead: Node3D
var mate: Node3D
var long := 1.0          # length of the piece along the way it is carried
var track: Array[Vector3] = []   # where the leader's feet were, oldest first
var _turn := 0.0         # yaw of the piece's own length axis
var _flip := 0.0
var _t := 0.0
var _from := Transform3D.IDENTITY
var _mate_from := Transform3D.IDENTITY
var _mate_t := 0.0
var _mate_layers := Vector2i.ZERO
var _putting := false
var _size := Vector3.ONE
var _last := Vector2(0, 1)   # guided(): the last direction of the piece
var _side := 0.0         # which way round it lies on its side: 1 = the railing is where it is on the way up, 0 = not chosen yet
var _layers := {}

func start(p: Node3D, who: Node3D, helper: Node3D) -> void:
	piece = p
	lead = who
	mate = helper
	_from = p.global_transform
	var size: Vector3 = load("res://scripts/props/catalog.gd").items()[p.get_meta("type")].size
	_size = size
	_turn = 0.0 if size.z >= size.x else PI * 0.5
	long = maxf(size.x, size.z)
	for b: Node in p.find_children("*", "CollisionObject3D", true, false):
		_layers[b] = (b as CollisionObject3D).collision_layer
		(b as CollisionObject3D).collision_layer = 0
	var axis := (p.global_basis * Basis(Vector3.UP, _turn)).z.normalized()   # along its length, towards the leader
	var mid := p.global_position
	if (who.global_position - mid).dot(axis) < 0.0:
		axis = -axis
		_flip = PI
	var feet := who.global_position
	var far := mid - axis * (long * 0.5 + MATE)
	for pt: Vector3 in [far - axis * STEP, far, mid - axis * long * 0.5, mid, mid + axis * long * 0.5, feet]:
		_add(pt)
	into_hands(who, _bar())
	who.set_meta("pace", PACE)
	mate = null
	swap(helper)

# What hands hold on to at one end of the piece.
static func _bar() -> MeshInstance3D:
	var bar := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.06, 0.12)
	bar.mesh = bm
	bar.transparency = 1.0
	bar.set_meta("item", "heavy_piece")
	return bar

# ... for a Character.carry(): only the arms show it.
static func handle() -> MeshInstance3D:
	var bar := _bar()
	bar.visible = false
	return bar

static func into_hands(who: Node3D, n: Node3D) -> void:
	n.set_meta("no_hands", true)   # player.gd: furniture is carried without the first-person hands
	if who.has_method("grip"):   # a friend's body
		who.grip(n)
	else:
		who.hold_two_handed(n, true)

static func out_of_hands(who: Node3D) -> Node3D:
	if who == null or not is_instance_valid(who):
		return null
	return who.gave_up() if who.has_method("grip") else who.take()

# Somebody else (or nobody: null) at the other end.
func swap(who: Node3D) -> void:
	_mate_goes()
	mate = who
	_mate_t = 0.0
	if mate == null:
		return
	_mate_from = mate.global_transform
	if mate.is_in_group("player"):
		into_hands(mate, _bar())
		if not mate.has_method("grip"):
			mate.pinned = true
			mate.set_meta("led", true)
		return
	_mate_layers = Vector2i(mate.collision_layer, mate.collision_mask)
	mate.puppet = true
	mate.carry(handle())

func _mate_goes() -> void:
	if mate == null or not is_instance_valid(mate):
		return
	if mate.is_in_group("player"):
		var n := out_of_hands(mate)
		if n != null:
			n.queue_free()
		if mate.has_meta("led"):
			mate.pinned = false
			mate.remove_meta("led")
	else:
		mate.carry(null)
		mate.puppet = false
		mate.collision_layer = _mate_layers.x
		mate.collision_mask = _mate_layers.y
	mate = null

# Where somebody stands who takes the other end.
func far_end() -> Vector3:
	return at(HAND + long + MATE)

# Fills the track up to `to` in steps of STEP.
func _add(to: Vector3) -> void:
	if track.is_empty():
		track.append(to)
		return
	var a := track[track.size() - 1]
	var n := int(a.distance_to(to) / STEP)
	for i in range(1, n + 1):   # exactly STEP apart: at() counts them
		track.append(a.move_toward(to, i * STEP))

func _follow() -> void:
	var p := lead.global_position
	var last := track[track.size() - 1]
	if last.distance_to(p) < STEP:
		return
	# walking back over the last stretch: rewind (what lies further back than the piece itself is another round trip)
	var span := int((long + HAND + MATE) / STEP)
	var best := -1
	var bd := 0.5
	var sw: Array = L.STAIRWELL
	var rail: float = (float(sw[1]) + float(sw[3])) * 0.5
	var stairs := p.x > float(sw[0]) and p.x < float(sw[2]) + 0.6 and p.z > float(sw[1]) and p.z < float(sw[3])
	for i in range(maxi(0, track.size() - span), track.size() - 6):
		var d := track[i].distance_to(p)
		if d < bd and (not stairs or d < 0.25 and (track[i].z < rail) == (p.z < rail)):   # (the other flight is no way back)
			bd = d
			best = i
	if best > span + 2:
		track.resize(best + 1)
	_add(p)
	if track.size() > 900:
		track = track.slice(track.size() - 700)

# The point `back` metres behind the leader, along the track.
func at(back: float) -> Vector3:
	var rest := track[track.size() - 1].distance_to(lead.global_position) if is_instance_valid(lead) else 0.0   # not on the track yet
	var i := track.size() - 1 - (back - minf(rest, STEP)) / STEP
	if i >= track.size() - 1:
		return track[track.size() - 1]
	if i <= 0.0:
		return track[0]
	var k := int(i)
	return track[k].lerp(track[mini(k + 1, track.size() - 1)], i - k)

func pose() -> Transform3D:
	var a := at(HAND)
	var b := at(HAND + long)
	var z := a - b
	if z.length() < 0.1:
		return piece.global_transform
	var basis_ := Basis.looking_at(-z.normalized(), Vector3.UP)   # its +z towards the leader
	return Transform3D(basis_ * Basis(Vector3.UP, _flip - _turn if _flip == 0.0 else PI - _turn), (a + b) * 0.5 + Vector3(0, LIFT, 0))

# The stairs' floor at (x, z) of the stairwell, the storey nearest to height `near`.
func _floor(x: float, z: float, near: float) -> float:
	var sw: Array = L.STAIRWELL
	if z > float(sw[3]) + 0.1:   # the entrance
		return near
	var land: float = lerpf(sw[0], sw[2], LANDING)
	var up := clampf((float(sw[2]) - x) / (float(sw[2]) - land), 0.0, 1.0) * 0.5   # share of the storey climbed
	if z < (float(sw[1]) + float(sw[3])) * 0.5:
		up = 1.0 - up
	var best := INF
	for i in L.LEVELS.size() - 1:
		var y := L.base(i) + float(L.HEIGHTS[i]) * up
		if absf(y - near) < absf(best - near):
			best = y
	return best

# How far the piece's middle is past the middle of the landing, along the track (< 0: not there yet).
func _past(up: float, land: float, mz: float) -> float:
	var p := lead.global_position
	var here := (track.size() - 1) * STEP + minf(track[track.size() - 1].distance_to(p), STEP) - HAND - long * 0.5
	for i in range(track.size() - 1, maxi(track.size() - int((ROUND.z + HAND + long * 0.5) / STEP), 0), -1):
		if track[i].x < land + 0.1 and (track[i].z < mz) != (track[i - 1].z < mz):
			return here - (i - 0.5) * STEP
	if p.x > float(L.STAIRWELL[2]) or (p.z - mz) * up < -2.0 * STEP:   # (the track is a step behind)
		return INF
	return -HAND - long * 0.5 - maxf(p.x - land, 0.0) - maxf((p.z - mz) * up, 0.0)

# Round the post on the landing, on the way up: [middle of the piece from the post, its direction]. e = _past(), hw = half its width.
# In three moves, its side always at the post: into the landing and round, across it, round again and out. A few cm of the
# corners go into the plaster where there is too little room.
func _swing(e: float, hw: float) -> Array:
	var sw: Array = L.STAIRWELL
	var hl := long * 0.5
	var deep := 2.0 * hw + RAIL
	var west := maxf(lerpf(sw[0], sw[2], LANDING) - float(sw[0]) - WALLS.x, deep)   # from the post to the wall
	var side := (float(sw[3]) - float(sw[1])) * 0.5 - WALLS.y
	var g := smoothstep(ROUND.y, ROUND.x, absf(e)) * PI * 0.5
	var co := cos(g)
	var si := sin(g)
	var along := 0.0
	if absf(e) > ROUND.x:   # the way out is the way in, mirrored
		var hi := (west - si * deep - co * hl) / maxf(co, 0.0001)
		var lo := -(side - co * deep - si * hl) / maxf(si, 0.0001)
		along = lerpf(west - hl, hl - side, si)
		along = clampf(along, lo, hi) if lo <= hi else (hi * co + lo * si) / (co + si)
		along = (along - maxf(absf(e) - ROUND.y, 0.0)) * -signf(e)
	else:
		along = (side - hl) * e / ROUND.x
	var out := e > 0.0
	return [Vector2(-si, -co if out else co) * (hw + RAIL) + Vector2(co if out else -co, -si) * along, Vector2(co if out else -co, -si)]

# How far a piece (middle c, direction d) has to go along n to stay `gap` off the line p0 - p1.
func _off(c: Vector2, d: Vector2, n: Vector2, p0: Vector2, p1: Vector2, gap: float) -> Vector2:
	var s0 := (p0 - c).dot(d)
	var s1 := (p1 - c).dot(d)
	var far := long * 0.5 + REACH
	var near := clampf(minf(far - minf(s0, s1), far + maxf(s0, s1)) / REACH, 0.0, 1.0)   # 0 = the line is not beside the piece
	var reach := -INF   # of the part beside it the point that reaches furthest
	for q: float in [clampf(s0, -far, far), clampf(s1, -far, far)]:
		var k := clampf((q - s0) / (s1 - s0), 0.0, 1.0) if absf(s1 - s0) > 0.01 else 1.0
		reach = maxf(reach, (p0.lerp(p1, k) - c).dot(n))
	return n * maxf(reach + gap, 0.0) * near

# pose() as it is shown. Away from the stairs the same.
func guided() -> Transform3D:
	var flat_ := pose()
	var sw: Array = L.STAIRWELL
	var mid := at(HAND + long * 0.5)
	var out := maxf(maxf(float(sw[1]) - mid.z, mid.z - float(sw[3])), 0.0)
	var off := maxf(mid.x - float(sw[2]), 0.0) + out
	if out > 0.0 and mid.x < float(sw[2]):   # beside the stairs are walls; on the ground floor the entrance, one comes round the wall's end
		off = (off + float(sw[2]) - mid.x) * 0.55
	if off >= TURN.x or mid.x < float(sw[0]) or (out > 0.0 and (mid.y > 1.0 or mid.z < float(sw[1]))):
		_side = 0.0
		return flat_
	var a := at(HAND)
	var b := at(HAND + long)
	var d := Vector2(a.x - b.x, a.z - b.z)
	var mz: float = (float(sw[1]) + float(sw[3])) * 0.5
	var land: float = lerpf(sw[0], sw[2], LANDING)
	if _side == 0.0:   # the leader is on the first steps: the south flight goes up, the north one down
		_side = 1.0 if track[track.size() - 1].z > mz else -1.0
	if d.length() < 0.05:
		d = _last
	d = d.normalized()
	_last = d
	var wide := _size.z if _turn != 0.0 else _size.x
	var roll := (1.0 - smoothstep(TURN.y, TURN.x, off)) * PI * 0.5 if wide > _size.y else 0.0
	var hw := (absf(cos(roll)) * wide + absf(sin(roll)) * _size.y) * 0.5
	var hh := (absf(cos(roll)) * _size.y + absf(sin(roll)) * wide) * 0.5
	var hl := long * 0.5
	var c := Vector2(a.x + b.x, a.z + b.z) * 0.5
	var e := _past(_side, land, mz)
	var led := 1.0 - smoothstep(ROUND.y, ROUND.z, absf(e))
	if led > 0.0:
		var s := _swing(e, hw)
		var sd := Vector2(s[1].x, s[1].y * _side)
		c = c.lerp(Vector2(land, mz) + Vector2(s[0].x, s[0].y * _side), led)
		d = Vector2.from_angle(lerp_angle(d.angle(), sd.angle(), led))
	if led < 1.0:
		var n := Vector2(d.y, -d.x) * _side
		var gap := hw + RAIL
		var by := smoothstep(float(sw[2]) - 2.7, float(sw[2]) - 1.7, mid.x) * smoothstep(1.6, 1.2, mid.y)   # only at the foot of the stairs ..
		by = maxf(by, smoothstep(0.0, 0.3, out))   # .. and in the entrance
		var fade := 1.0 - smoothstep(TURN.y, TURN.x, off)   # nothing left of it where it starts
		# coming round the wall's end the railing is ahead, not beside: only once the piece points along the stairs
		var rail := smoothstep(0.6, 0.1, out) * lerpf(1.0, smoothstep(0.3, 0.8, -d.x * _side), by)
		for i in 2:
			if by > 0.0:   # the wall on the other side, up to its end
				c += _off(c, d, -n, Vector2(sw[0], sw[3]), Vector2(sw[2], sw[3]), gap) * by * fade
			c += _off(c, d, n, Vector2(land, mz), Vector2(sw[2], mz), gap) * rail
	# height: every end over the floor it is really above
	var ea := c + d * hl * 0.8
	var eb := c - d * hl * 0.8
	var k_ := smoothstep(0.6, 0.0, maxf(mid.x - float(sw[2]), 0.0))
	var ya := lerpf(a.y, _floor(ea.x, ea.y, a.y), k_)
	var yb := lerpf(b.y, _floor(eb.x, eb.y, b.y), k_)
	var along := Vector3(d.x * hl * 1.6, ya - yb, d.y * hl * 1.6).normalized()
	var basis_ := Basis.looking_at(-along, Vector3.UP) * Basis(Vector3.UP, _flip - _turn if _flip == 0.0 else PI - _turn)
	basis_ = Basis(along, roll * _side) * basis_
	var centre := Vector3(c.x, (ya + yb) * 0.5 + LIFT + hh, c.y)
	return Transform3D(basis_, centre - basis_.y * _size.y * 0.5)

func _physics_process(dt: float) -> void:
	if piece == null or _putting or not is_instance_valid(lead):
		return
	_follow()
	_t += dt
	var k := smoothstep(0.0, 1.0, minf(_t / LIFT_T, 1.0))
	var x := guided()
	if _side != 0.0 and k >= 1.0:   # small corrections glide
		var was := piece.global_transform.orthonormalized()
		var far := maxf(was.origin.distance_to(x.origin) / FAST.x, was.basis.get_rotation_quaternion().angle_to(x.basis.get_rotation_quaternion()) / FAST.y)
		x = was.interpolate_with(x, minf(dt / maxf(far, 0.001), 1.0))
	piece.global_transform = x if k >= 1.0 else _from.orthonormalized().interpolate_with(x, k)
	if mate == null or not is_instance_valid(mate) or mate.has_method("grip"):   # (a friend's own computer leads them)
		return
	_mate_t += dt
	k = smoothstep(0.0, 1.0, minf(_mate_t / LIFT_T, 1.0))
	var m := at(HAND + long + MATE)
	var d := at(HAND + long) - m
	var yaw := atan2(-d.x, -d.z)
	if _side != 0.0:   # led round the railing: the mate stays at the end of the piece
		var end := x * Vector3(0, _size.y * 0.5, 0) + (at(HAND + long) - at(HAND)).slide(Vector3.UP).normalized() * (long * 0.5)
		var gap := Vector3(m.x - end.x, 0, m.z - end.z)
		if gap.length() > MATE + 0.1:
			m = Vector3(end.x, m.y, end.z) + gap.normalized() * (MATE + 0.1)
		if m.x < float(L.STAIRWELL[2]):
			m.y = _floor(m.x, m.z, m.y)
	if k < 1.0:
		m = _mate_from.origin.lerp(m, k)
	if mate.has_meta("led"):
		mate.global_position = m
		return
	mate.net_to(m, yaw, (m - mate.global_position) / maxf(dt, 0.001) if k >= 1.0 else Vector3.ZERO)

# Level ground under the whole piece?
func flat() -> bool:
	return absf(at(HAND).y - at(HAND + long).y) < 0.12

func put(spot := Transform3D.IDENTITY, given := false) -> bool:
	if _putting or piece == null:
		return false
	_putting = true
	var x := spot
	if not given:
		x = pose()
		x.origin.y = (at(HAND).y + at(HAND + long).y) * 0.5
		x.basis = Basis(Vector3.UP, x.basis.get_euler().y)
	var n := out_of_hands(lead)
	if n != null:
		n.queue_free()
	if is_instance_valid(lead):
		lead.remove_meta("pace")
	var from := piece.global_transform.orthonormalized()
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: piece.global_transform = from.interpolate_with(x, k), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		piece.global_transform = x
		for b: Variant in _layers:
			if is_instance_valid(b):
				b.collision_layer = _layers[b]
		_mate_goes()
		down.emit(piece)
		queue_free())
	return true
