# Two people carry one piece. The one who grabs it leads; the other end follows exactly in their track, so whatever way the
# leader walked, the piece fits, through doors and on stairs. Walking back rewinds the track. No collisions of its own.
#   var pc := PairCarry.new(); main.add_child(pc); pc.start(piece, player, mate)     mate: a Character, moved as a puppet meanwhile
#   pc.put() -> bool     false = not here (stairs, doorway), said to the player; else signal down(piece) once it stands
# The leader is anything with global_position and hold_two_handed() / take() (co-op: a friend's body as well).
extends Node3D

signal down(piece: Node3D)

const LIFT := 0.32       # m off the floor
const LIFT_T := 0.45
const HAND := 0.42       # from the leader's middle to their end of the piece
const MATE := 0.42       # ... and from the other end to the mate's middle
const STEP := 0.06       # m between two points of the track
const PACE := 0.8        # walking speed times this (player.gd spd, meta "pace")

var piece: Node3D
var lead: Node3D
var mate: Node3D
var long := 1.0          # length of the piece along the way it is carried
var track: Array[Vector3] = []   # where the leader's feet were, oldest first
var _dummy: Node3D       # what the leader's hands hold on to
var _turn := 0.0         # yaw of the piece's own length axis
var _flip := 0.0
var _t := 0.0
var _from := Transform3D.IDENTITY
var _mate_from := Transform3D.IDENTITY
var _mate_layers := Vector2i.ZERO
var _putting := false
var _layers := {}

func start(p: Node3D, who: Node3D, helper: Node3D) -> void:
	piece = p
	lead = who
	mate = helper
	_from = p.global_transform
	var size: Vector3 = load("res://scripts/props/catalog.gd").items()[p.get_meta("type")].size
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
	_dummy = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 0.06, 0.12)
	(_dummy as MeshInstance3D).mesh = bm
	(_dummy as MeshInstance3D).transparency = 1.0
	_dummy.set_meta("item", "heavy_piece")
	who.hold_two_handed(_dummy, true)
	who.set_meta("pace", PACE)
	if mate != null:
		_mate_from = mate.global_transform
		_mate_layers = Vector2i(mate.collision_layer, mate.collision_mask)
		mate.puppet = true
		var grip := MeshInstance3D.new()
		grip.mesh = bm
		grip.visible = false
		mate.carry(grip)

# Fills the track up to `to` in steps of STEP.
func _add(to: Vector3) -> void:
	if track.is_empty():
		track.append(to)
		return
	var a := track[track.size() - 1]
	var n := int(a.distance_to(to) / STEP)
	for i in range(1, n + 1):
		track.append(a.lerp(to, float(i) / n))

func _follow() -> void:
	var p := lead.global_position
	var last := track[track.size() - 1]
	if last.distance_to(p) < STEP:
		return
	# walking back over the last stretch: rewind (what lies further back than the piece itself is another round trip)
	var span := int((long + HAND + MATE) / STEP)
	var best := -1
	var bd := 0.5
	for i in range(maxi(0, track.size() - span), track.size() - 6):
		var d := track[i].distance_to(p)
		if d < bd:
			bd = d
			best = i
	if best > span + 2:
		track.resize(best + 1)
	_add(p)
	if track.size() > 900:
		track = track.slice(track.size() - 700)

# The point `back` metres behind the leader, along the track.
func at(back: float) -> Vector3:
	var i := track.size() - 1 - back / STEP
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

func _physics_process(dt: float) -> void:
	if piece == null or _putting or not is_instance_valid(lead):
		return
	_follow()
	_t += dt
	var k := smoothstep(0.0, 1.0, minf(_t / LIFT_T, 1.0))
	var x := pose()
	piece.global_transform = x if k >= 1.0 else _from.orthonormalized().interpolate_with(x, k)
	if mate == null or not is_instance_valid(mate):
		return
	var m := at(HAND + long + MATE)
	var d := at(HAND + long) - m
	var yaw := atan2(-d.x, -d.z)
	if k < 1.0:
		m = _mate_from.origin.lerp(m, k)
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
	var n: Node3D = lead.take()
	if n != null:
		n.queue_free()
	lead.remove_meta("pace")
	var from := piece.global_transform.orthonormalized()
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void: piece.global_transform = from.interpolate_with(x, k), 0.0, 1.0, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		piece.global_transform = x
		for b: Variant in _layers:
			if is_instance_valid(b):
				b.collision_layer = _layers[b]
		if mate != null and is_instance_valid(mate):
			mate.carry(null)
			mate.puppet = false
			mate.collision_layer = _mate_layers.x
			mate.collision_mask = _mate_layers.y
		down.emit(piece)
		queue_free())
	return true
