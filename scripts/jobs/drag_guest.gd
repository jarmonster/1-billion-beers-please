# The player takes a drunk out by dragging them by the wrists (fresh_air_job.gd owns this; a flatmate still uses the
# shoulder). The body is towed, not tied to the view: the player holds the wrists (grip) a little way towards the
# hips, and the hips follow like a trailer (tractrix), in the player's track round corners and through doors. The body
# itself is a ragdoll (character/ragdoll.gd) hanging on the wrists, whose hips the trailer drags along: trunk, head, arms
# and legs fall, bump and trail by themselves. The guest's own processing is off meanwhile; the player's hands go to
# where the wrists really are, as long as the view is turned to them.
extends Node

const Character := preload("res://scripts/character/character.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Ragdoll := preload("res://scripts/character/ragdoll.gd")
const SELF := "res://scripts/jobs/drag_guest.gd"
const SEND := 0.05           # co-op: s between two pictures of the body for the clients
const ALL := ["pelvis", "spine", "neck", "shoulder_l", "elbow_l", "shoulder_r", "elbow_r",
	"hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r"]
const SOLID := 1 | 1 << 11   # walls, furniture, shut and open door leaves
const GRIP := 0.55           # player -> wrists, level
const L := 0.9               # wrists -> hips, level
const L_UP := 0.68           # ... pulled up the stairs: the arms reach down to them
const SLACK := 0.35          # the grip gives this much: nearer to them the player stops, further they are stuck
const STUCK_T := 1.5
const PICK_T := 1.4
const TRACK := 3.0           # m of the player's own path that is kept

var job: Node
var p: CharacterBody3D
var g: CharacterBody3D
var puck: CharacterBody3D     # the hips: what really collides
var ph := "pick"
var t := 0.0
var stuck := 0                # times put back on the track
var _stuck_t := 0.0
var _push_t := 0.0
var _follows := false         # pulled along the track, not straight
var _track: Array[Vector3] = []
var doll: Ragdoll
var _l := L
var _from_hands := []
var _held := []               # palm targets as they are, eased
var _u := Vector3.FORWARD     # level, wrists -> hips
var _stand := Vector3.ZERO
var _from := {}
var _phase := 0.0
var _go := 0.0
var _hip_y := 0.0
var _thud_t := 0.0
var _way_t := 0.0
var _clock := 0.0
var _way := false
var _travel := 0.0
var _depth := {}              # arm mesh -> its own material
var _shoe: Node
var mine := true              # the dragger sits at this computer: their arms are moved (else the arms of their body)
var player_id := 0            # co-op: the body is a stand-in for this blacked-out player, 0 = a guest
var drop_after := true        # end(): let the body sink to the floor (not a stand-in's)
var _share: Node3D            # co-op host: what the clients are shown (Shown)
var _send_t := 0.0
var _hu := 0.0                # the last _hands()
var _take := 0.0

# The shoe that came off stays on the floor until they are on their feet again (or gone).
class Shoe extends Node:
	var guest: Node3D
	var foot: MeshInstance3D
	var sock: MeshInstance3D
	var shoe: MeshInstance3D
	var off := false

	func _process(_dt: float) -> void:
		if is_instance_valid(guest) and guest.visible:
			var b := guest.get_node_or_null("Brain")
			if b == null or b.down:
				return
		if is_instance_valid(foot):
			foot.visible = true
		if is_instance_valid(sock):
			sock.queue_free()
		if is_instance_valid(guest):
			guest.remove_meta("shoe")
		queue_free()   # with the shoe

	func come_off(floor_y: float) -> void:
		off = true
		var at := foot.global_position
		shoe = MeshInstance3D.new()
		shoe.mesh = foot.mesh
		shoe.material_override = foot.material_override
		add_child(shoe)
		shoe.global_transform = Transform3D(Basis.from_euler(Vector3(0, randf() * TAU, 1.4)).scaled(foot.global_basis.get_scale()),
			Vector3(at.x, floor_y + 0.06, at.z))
		foot.visible = false
		sock = MeshInstance3D.new()
		var m := CapsuleMesh.new()
		m.radius = 0.045
		m.height = 0.2
		m.radial_segments = 6
		m.rings = 2
		sock.mesh = m
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.83, 0.76)
		sock.material_override = mat
		foot.get_parent().add_child(sock)
		sock.position = Vector3(0, -0.035, 0.05)
		sock.rotation.x = PI * 0.5

func start(j: Node, player: CharacterBody3D, guest: CharacterBody3D) -> void:
	job = j
	p = player
	g = guest
	mine = Net.is_local(player)
	process_physics_priority = 100   # after the player has moved and posed the arms
	g.set_process(false)
	g.velocity = Vector3.ZERO
	g.set("arm_over", 1.0)   # (player.gd _lean_view: no kneeling view, no stumble)
	g.set("_hips", 0.93)
	g.set("_stum", 1.0)
	_from = _snap()
	doll = Ragdoll.new()
	doll.setup(g, job._tread)
	var hips: Vector3 = (g.joints["pelvis"] as Node3D).global_position
	hips.y = _floor(hips, g.global_position.y)
	puck = CharacterBody3D.new()
	puck.collision_layer = 0
	puck.collision_mask = SOLID
	puck.floor_snap_length = 0.5
	puck.floor_max_angle = deg_to_rad(50.0)
	puck.floor_constant_speed = true
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.2
	cap.height = 0.5
	col.shape = cap
	col.position.y = 0.26
	puck.add_child(col)
	add_child(puck)
	puck.global_position = hips
	_hip_y = hips.y
	_stand = _stand_spot(hips)
	_u = _flat(hips - _stand).normalized()
	p.lean_lock = true
	p.lean_to = _stand
	p.look_at_point(hips + Vector3(0, 0.3, 0), 0.5)
	_track = [p.global_position]
	if mine:
		_real_depth()
	_shoe = g.get_meta("shoe") if g.has_meta("shoe") else null

# Free floor to pull from: at the head end if it can be, else the nearest free way round.
func _stand_spot(hips: Vector3) -> Vector3:
	var head := _flat(-g.global_basis.z).normalized()
	var prefer := hips + head * (GRIP + _l)
	for r: float in [GRIP + _l, 1.2, 1.0]:
		var best := INF
		var out := Vector3.INF
		for k in 24:
			var dir := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * k / 24.0)
			var q := hips + dir * r
			q.y = _floor(q, hips.y)
			if absf(q.y - hips.y) > 0.4 or _hit(hips + Vector3(0, 0.3, 0), q + dir * 0.3 + Vector3(0, 0.3, 0)) \
					or _hit(hips + Vector3(0, 1.1, 0), q + dir * 0.3 + Vector3(0, 1.1, 0)):
				continue
			var d := _flat(q - p.global_position).length() * 1.5 + _flat(q - prefer).length() * 1.5
			if d < best:
				best = d
				out = q
		if out != Vector3.INF:
			return out
	return p.global_position

# May they be set down at `at` from where they are now (nothing in between)?
func near(at: Vector3) -> bool:
	return ph == "walk" and _flat(at - puck.global_position).length() < 3.0 and absf(at.y - puck.global_position.y) < 0.4 \
		and not _hit(puck.global_position + Vector3(0, 0.35, 0), at + Vector3(0, 0.35, 0))

# Into the seated end pose of sit_wall().
func _sit() -> void:
	g.set("_action", "")
	g.set("_down", false)
	g.set("_leaning", false)
	var rest: Dictionary = g.get("_rest")
	var lx: float = (rest["l"]["A"] as Vector3).x
	g.set("_feet", [Vector3(lx, 0.075, 0), Vector3(-lx, 0.075, 0)])
	g.set_process(true)
	g.call("sit_wall")
	g.set("_at", 2.1)
	g.call("_process", 0.001)
	g.set("_snap_w", 0.0)
	g.call("_process", 0.001)
	g.set_process(false)

# Give the body back. seated: it sits against the wall; else it sinks to the floor where it is.
func end(seated := false) -> void:
	set_physics_process(false)
	if not mine and p != null and is_instance_valid(p):
		p.body.drag_pose(false)
	if _share != null and is_instance_valid(_share):
		_share.queue_free()
	if g != null and is_instance_valid(g):
		if seated:
			if g.get("_action") != "sit_wall":
				_sit()
		elif drop_after:
			var yaw := atan2(_u.x, _u.z)
			var at := puck.global_position
			at.y = _floor(at, at.y)
			g.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
			g.set("_action", "lie_down")
			g.set("_down", false)
			g.set("_leaning", false)
			g.set("_at", 2.2)
			g.rotation.y = g.call("_free_yaw")
			var drop := Drop.new()
			drop.g = g
			drop.doll = doll
			drop.process_priority = 100
			doll.hands = [null, null]
			doll.hips = null
			doll.keep = 0.99
			doll.heading = Vector3.ZERO
			job.add_child(drop)
		g.set_process(true)
	for mi in _depth:   # untyped: one may be gone meanwhile
		if is_instance_valid(mi):
			mi.material_override = _depth[mi]
	_make_way(PackedVector3Array())
	queue_free()

# ---------- every step ----------

func _physics_process(dt: float) -> void:
	if g == null or not is_instance_valid(g):
		return
	_clock += dt
	t += dt
	_thud_t -= dt
	match ph:
		"pick":
			_pick(dt)
		"walk":
			_walk(dt)
	if not mine and t > 0.35:   # their body pulls, on the wrists
		p.body.drag_pose(true)
		p.body.drag_hands(doll.at[Ragdoll.WL], doll.at[Ragdoll.WR])
	if Net.running:
		_send(dt)

# ---------- co-op: the same picture on the other computers ----------

func _send(dt: float) -> void:
	_send_t -= dt
	if _send_t > 0.0:
		return
	_send_t = SEND
	var pose := [g.global_transform]
	for n: String in ALL:
		pose.append((g.joints[n] as Node3D).transform)
	var data := {"g": null if player_id != 0 else g, "pid": player_id, "by": Net.id_of(p), "pose": pose,
		"w": [doll.at[Ragdoll.WL], doll.at[Ragdoll.WR]], "u": _u, "hu": _hu, "take": _take,
		"eye": (g.joints["neck"] as Node3D).global_position, "hips": puck.global_position}
	if _share == null:
		_share = Node3D.new()
		add_child(_share)
		Net.mirror.add(_share, SELF, data)
	else:
		Net.mirror.update(_share, data)

static func net_make(data: Dictionary) -> Node3D:
	var n := Shown.new()
	n.data = data
	return n

static func net_update(n: Node3D, data: Dictionary) -> void:
	n.data = data

# The dragged player's own view: from their eyes, looking at whoever pulls them.
static func own_view(player: Node3D, hips: Vector3, eye: Vector3, by: Vector3) -> void:
	player.global_position = hips
	player.velocity = Vector3.ZERO
	var cam: Camera3D = player.cam
	cam.global_position = eye + Vector3(0, 0.14, 0)
	if cam.global_position.distance_to(by + Vector3(0, 1.3, 0)) > 0.1:
		cam.look_at(by + Vector3(0, 1.3, 0), Vector3.UP)

# A client's picture of a drag: the body as the host's ragdoll has it, the dragger's hands on its wrists.
class Shown extends Node3D:
	var data := {}
	var _body: Node3D            # posed here, its own processing off
	var _friend: Node3D          # ... a blacked-out friend's: their node stands still meanwhile
	var _by: Node3D              # the dragger's body, hauling
	var _hands: Node             # ... or my own arms
	var _me: Node                # my player, while dragger or dragged

	func _init() -> void:
		process_physics_priority = 100

	func _physics_process(dt: float) -> void:
		var pid := int(data.pid)
		var me: Node3D = Net.local()
		var dragger: Node3D = Net.player(int(data.by))
		if pid == Net.me():
			_me = me
			if dragger != null:
				load(SELF).own_view(me, data.hips, data.eye, dragger.global_position)
		elif _body == null:
			var friend: Node3D = Net.player(pid) if pid != 0 else null
			var body: Variant = friend.body if friend != null else data.get("g")
			if body == null or not is_instance_valid(body):
				return
			_friend = friend
			_body = body
			if _friend != null:
				_friend.set_physics_process(false)
			_body.set_process(false)
			_body.set_physics_process(false)
		if _body != null and is_instance_valid(_body):
			var w := 1.0 - exp(-25.0 * dt)
			var pose: Array = data.pose
			_body.global_transform = _body.global_transform.interpolate_with(pose[0], w)
			var names: Array = load(SELF).get_script_constant_map()["ALL"]
			for i in names.size():
				var j: Node3D = _body.joints[names[i]]
				j.transform = j.transform.interpolate_with(pose[i + 1], w)
			_body.set("arm_over", 1.0)
			_body.set("_hips", 0.93)
			_body.set("_stum", 1.0)
			if _friend != null:
				_friend.global_position = data.hips
		if int(data.by) != Net.me():
			if dragger != null:
				_by = dragger.body
				_by.drag_pose(true)
				_by.drag_hands(data.w[0], data.w[1])
		elif me != null:
			_me = me
			me.lean_off = func() -> void: Net.ask("fresh_air_job", "net_let_go")
			if _body != null:
				if _hands == null:
					_hands = load(SELF).new()
					_hands.p = me
					_hands.g = _body
					_hands._real_depth()
				_hands._u = data.u
				_hands._hands(float(data.hu), float(data.take))

	func _exit_tree() -> void:
		if _body != null and is_instance_valid(_body):
			_body.set_process(true)
			_body.set_physics_process(true)
		if _friend != null and is_instance_valid(_friend):
			_friend.set_physics_process(true)
		if _by != null and is_instance_valid(_by):
			_by.drag_pose(false)
		if _hands != null:
			for mi in _hands._depth:
				if is_instance_valid(mi):
					mi.material_override = _hands._depth[mi]
			_hands.free()
		if _me != null and is_instance_valid(_me):
			_me.cam.position = Vector3(0, 1.6, 0)
			_me.cam.rotation.z = 0.0

func _pick(dt: float) -> void:
	var u := smoothstep(0.35, PICK_T, t)
	var hips := puck.global_position
	_u = _flat(hips - _stand).normalized()
	if t > 0.35:   # taken by the wrists
		doll.heading = -_u
		_pull(dt, _stand, u)
		doll.pose(_body())
		_blend(_from, _snap(), smoothstep(0.35, 0.75, t))
	_hands(smoothstep(0.55, PICK_T, t), smoothstep(0.1, 0.7, t))
	if t >= PICK_T:
		ph = "walk"
		t = 0.0
		p.lean_lock = false
		job._ph = "walk"
		p.look_at_point(puck.global_position + _u * -0.4 + Vector3(0, 0.3, 0), 0.4)
		job._flash(Settings.pad("Click: let them lie down", "Tap: let them lie down"), 2.0)

func _walk(dt: float) -> void:
	_steer(dt)
	var was := puck.global_position
	_tow(dt)
	var moved := _flat(puck.global_position - was).length()
	_travel += moved
	_go = lerpf(_go, clampf(moved / maxf(dt, 0.001) / 1.2, 0.0, 1.0), 1.0 - exp(-7.0 * dt))
	_phase = fposmod(_phase + minf(moved, 0.1) / 1.15, 1.0)
	g.set("_phase", _phase)
	_hip_y = lerpf(_hip_y, _floor(puck.global_position, puck.global_position.y), 1.0 - exp(-20.0 * dt))
	doll.hips = puck.global_position
	doll.heading = -_u
	doll.keep = lerpf(0.975, 0.992, _go)
	_pull(dt, p.global_position, 1.0)
	_thuds()
	doll.pose(_body())
	_hands(1.0, 1.0)
	_extras()
	job._antics(dt)
	_way_t -= dt
	if _way_t <= 0.0:   # bystanders step aside
		_way_t = 0.3
		var at := puck.global_position
		var on := _flat(p.velocity).limit_length(1.0)   # and out of the player's way
		_make_way(PackedVector3Array([at + _u * 0.9, at + _u * 0.45, at, at - _u * 0.45, at - _u * 0.9,
			p.global_position, p.global_position + on]))

func _make_way(points: PackedVector3Array) -> void:
	var crowd: Node = job._crowd()
	if crowd == null or (points.is_empty() and not _way):
		return
	_way = not points.is_empty()
	# (looked at from far below: nobody stops to watch and stands in the way)
	crowd.make_way(points, Vector3.ZERO if points.is_empty() else points[2] + Vector3(0, -50, 0))

# The player does not walk over them, and cannot run off while they are stuck.
func _steer(dt: float) -> void:
	_l = lerpf(_l, lerpf(L, L_UP, smoothstep(0.15, 0.6, p.global_position.y - puck.global_position.y)), 1.0 - exp(-5.0 * dt))
	var d := _flat(p.global_position - puck.global_position)
	var flat := d.length()
	var out := d / flat if flat > 0.01 else -_u
	var least := GRIP + _l - SLACK
	var most := GRIP + _l + SLACK
	var pushing := flat < least + 0.08 and _flat(p.velocity).dot(out) < -0.5 and absf(p.global_position.y - puck.global_position.y) < 0.45
	_push_t = _push_t + dt if pushing else maxf(_push_t - dt * 3.0, 0.0)
	if flat < least and absf(p.global_position.y - puck.global_position.y) < 0.45:
		p.move_and_collide(out * (least - flat))
	else:
		var way := _way_back()
		if way[0] > most:
			_stuck_t += dt * 2.0   # (held back: also when it is only now and then)
			var to: Vector3 = _track[maxi(_track.size() - 3, 0)] if _follows else puck.global_position   # back the way they came
			p.move_and_collide(_flat(to - p.global_position).normalized() * minf(way[0] - most, 0.2))

# The trailer: the hips keep their distance to the wrists, pulled where they came from. With something between the two
# (a corner, a door frame, the stairs) they go along the player's own track instead.
func _tow(dt: float) -> void:
	var at := puck.global_position
	if _track.is_empty() or _flat(p.global_position - _track[-1]).length() > 0.12 or absf(p.global_position.y - _track[-1].y) > 0.12:
		_track.append(p.global_position)
		var long := 0.0
		for i in range(_track.size() - 1, 0, -1):
			long += _track[i].distance_to(_track[i - 1])
			if long > TRACK:
				_track = _track.slice(i - 1)
				break
	var from := _flat(p.global_position - at)
	var grip := at + from.normalized() * maxf(from.length() - GRIP, 0.0)
	var up := Vector3(0, 0.45, 0)
	_follows = absf(p.global_position.y - at.y) > 0.45 or _hit(at + up, Vector3(grip.x, p.global_position.y, grip.z) + up)
	var way := _way_back()
	var need: float = way[0] - GRIP - _l
	var move := _flat(way[1] as Vector3 - at).normalized() * maxf(need, 0.0)
	if _push_t > 0.35:   # walked at: the body swings round out of the way
		var away := -from
		var side := signf(_flat(p.velocity).signed_angle_to(away, Vector3.UP))
		move = away.rotated(Vector3.UP, (side if side != 0.0 else 1.0) * 2.5 * dt) - away
	puck.velocity = Vector3(move.x / dt, puck.velocity.y - 9.8 * dt, move.z / dt).limit_length(8.0)
	puck.move_and_slide()
	if puck.is_on_floor():
		puck.velocity.y = 0.0
	_stuck_t = _stuck_t + dt if way[0] - GRIP - _l > 0.25 else maxf(_stuck_t - dt * 0.3, 0.0)
	if _stuck_t > STUCK_T or _push_t > 1.8 or absf(puck.global_position.y - p.global_position.y) > 1.8:
		_to_track()
	# the upper body points at the hands, or back along the track where that would be through something
	var want := _flat(puck.global_position - p.global_position)
	if _follows or _hit(puck.global_position + up, puck.global_position - want.normalized() * 0.85 + up):
		want = _flat(puck.global_position - (_way_back()[1] as Vector3))
	if want.length() > 0.1:
		_u = _u.slerp(want.normalized(), 1.0 - exp(-12.0 * dt)).normalized()
	_push_out(puck.global_position - _u * 0.35, 0.17)   # chest
	_push_out(puck.global_position - _u * 0.72, 0.12)   # head

# [how far the hips are behind the player, the point they are pulled to]: straight, or along the track.
func _way_back() -> Array:
	var at := puck.global_position
	if not _follows or _track.is_empty():
		return [_flat(p.global_position - at).length(), p.global_position]
	var k := 0
	for i in _track.size():
		if _track[i].distance_to(at) < _track[k].distance_to(at):
			k = i
	var long := _track[-1].distance_to(p.global_position)
	for i in range(k + 1, _track.size()):
		long += _track[i].distance_to(_track[i - 1])
	var next := k
	while next < _track.size() - 1 and _flat(_track[next] - at).length() < 0.25:
		next += 1
	long += at.distance_to(_track[k])
	return [long, _track[next]]

# Put them down on the player's own path, behind the player.
func _to_track() -> void:
	_stuck_t = 0.0
	_push_t = 0.0
	stuck += 1
	var long := 0.0
	var last := p.global_position
	for i in range(_track.size() - 1, -1, -1):
		long += _track[i].distance_to(last)
		last = _track[i]
		if long >= GRIP + _l - 0.1:
			doll.shift(last - puck.global_position)
			puck.global_position = last
			puck.velocity = Vector3.ZERO
			return
	var back := _flat(-p.velocity).normalized() if _flat(p.velocity).length() > 0.3 else _flat(p.global_basis.z).normalized()
	var old := puck.global_position
	puck.move_and_collide(p.global_position + back * (GRIP + _l) - old)
	doll.shift(puck.global_position - old)

func _push_out(at: Vector3, r: float) -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform3D(Basis.IDENTITY, Vector3(at.x, _floor(at, puck.global_position.y) + 0.36, at.z))
	q.collision_mask = SOLID
	var pairs := puck.get_world_3d().direct_space_state.collide_shape(q, 4)
	var push := Vector3.ZERO
	for i in range(0, pairs.size(), 2):
		var d: Vector3 = pairs[i + 1] - pairs[i]
		if absf(d.y) < Vector2(d.x, d.z).length():
			push += _flat(d)
	if push != Vector3.ZERO:
		puck.move_and_collide(push.limit_length(0.08))

# The body one step on, with the palms where the player has them: in front of the player, low when they are pulled up a stair.
# u: 0 = where they lie .. 1 = there.
func _pull(dt: float, player_at: Vector3, u: float) -> void:
	var hip := doll.middle(Ragdoll.HL)
	var grip := player_at + _u * GRIP
	if _follows:   # round the corner: on the track, behind the player
		var left := GRIP
		var last := player_at
		for i in range(_track.size() - 1, -1, -1):
			var d := _flat(_track[i] - last).length()
			if d >= left:
				last = last.lerp(_track[i], left / d)
				break
			left -= d
			last = _track[i]
		grip = last
	var y := player_at.y + lerpf(0.68, 0.36, smoothstep(0.15, 0.7, player_at.y - (hip.y - 0.12)))
	grip.y = maxf(y, _floor(grip, player_at.y) + 0.3)
	var right := _u.cross(Vector3.UP)
	if _held.is_empty():
		_held = [doll.at[Ragdoll.WL], doll.at[Ragdoll.WR]]
		_from_hands = _held.duplicate()
	for i in 2:
		var want: Vector3 = (_from_hands[i] as Vector3).lerp(grip + right * (0.15 if i == 1 else -0.15), u)
		var now: Vector3 = _held[i]
		now += ((want - now) * (1.0 - exp(-18.0 * dt))).limit_length(5.0 * dt)
		var sh: Vector3 = doll.at[Ragdoll.SL + i]   # the arm is only so long: it slides through the hands
		_held[i] = now
		doll.hands[i] = sh + (now - sh).limit_length(0.62 * float(g.model.scale.y))
	doll.step(dt)

func _body() -> Transform3D:
	var at := puck.global_position if ph == "walk" else doll.middle(Ragdoll.HL)
	return Transform3D(Basis(Vector3.UP, atan2(_u.x, _u.z)), Vector3(at.x, _hip_y, at.z))

# Whatever drops onto a step is heard, the head a little more often than it should.
func _thuds() -> void:
	if doll.hit < 0.9 or _thud_t > 0.0:
		return
	_thud_t = randf_range(0.22, 0.4)
	Sfx.thud(g, doll.hit < 1.8)

# Let go: the body drops as it is and only then goes over into the lying pose of character.gd, which runs again below.
class Drop extends Node:
	var g: CharacterBody3D
	var doll: Ragdoll
	var t := 0.0
	var k := 1.0

	func _physics_process(dt: float) -> void:
		if is_instance_valid(g) and g.is_inside_tree():
			doll.step(dt)

	func _process(dt: float) -> void:
		t += dt
		if not is_instance_valid(g) or not g.is_processing() or k <= 0.0:
			queue_free()
			return
		k -= dt / (0.7 if g.get("_action") == "lie_down" else 0.2) if t > 0.7 or g.get("_action") != "lie_down" else 0.0
		var own := {}
		for n: String in ALL:
			own[n] = (g.joints[n] as Node3D).transform
		doll.pose(g.global_transform)
		for n: String in ALL:
			var j: Node3D = g.joints[n]
			j.transform = (own[n] as Transform3D).interpolate_with(j.transform, smoothstep(0.0, 1.0, k))

# ---------- setting down ----------

# Pulled up by the wrists against the wall: the hips slide there, the back comes up, the head follows late.
# ---------- the body ----------

func _snap() -> Dictionary:
	var out := {"at": g.global_transform}
	for n: String in ALL:
		out[n] = (g.joints[n] as Node3D).transform
	return out

func _put_snap(s: Dictionary) -> void:
	g.global_transform = s.at
	for n: String in ALL:
		(g.joints[n] as Node3D).transform = s[n]

func _blend(a: Dictionary, b: Dictionary, u: float) -> void:
	g.global_transform = (a.at as Transform3D).interpolate_with(b.at, u)
	for n: String in ALL:
		(g.joints[n] as Node3D).transform = (a[n] as Transform3D).interpolate_with(b[n], u)

# One shoe has had enough and stays behind.
func _extras() -> void:
	if _travel < 2.0 or _shoe != null or g.has_meta("shoe"):
		return
	for c: Node in (g.joints["ankle_l"] as Node3D).get_children():
		if c is MeshInstance3D:
			var s := Shoe.new()
			s.guest = g
			s.foot = c
			job.add_child(s)
			s.come_off(_floor((c as Node3D).global_position, _hip_y))
			g.set_meta("shoe", s)
			_shoe = s
			return

# ---------- the player's hands ----------

# u: 0 = taking them by the wrists where they lie .. 1 = the drag grip; take: 0 = the player's own pose .. 1.
func _hands(u: float, take: float) -> void:
	_hu = u
	_take = take
	if not mine or take <= 0.001:
		return
	var face := atan2(-_u.x, -_u.z)   # as if the player faced along the body
	var rb := Basis(Vector3.UP, face)
	var turned := absf(angle_difference(p.rotation.y, face))   # looking away: the arms stay down and behind
	var w := 1.0 - smoothstep(deg_to_rad(28.0), deg_to_rad(62.0), turned)
	var smoking: bool = p.get("cig") != null or p.get("key_prop") != null
	for side in [-1, 1]:
		if side < 0 and (smoking or p.get("_left_away") == true):
			continue
		var n: String = "r" if side > 0 else "l"
		var rest: Dictionary = g.get("_rest")
		var el: Node3D = g.joints["elbow_" + n]
		var palm: Vector3 = el.global_transform * ((rest[n]["P"] as Vector3) - (rest[n]["E"] as Vector3))
		var at := palm.lerp(el.global_position, 0.16) + Vector3(0, 0.035, 0)
		var along := (palm - el.global_position).normalized()
		var fingers := (rb * Vector3(-0.55 * side, lerpf(-0.5, -0.25, u), -0.8)).slide(along).normalized()
		var elbow := p.global_position + rb * Vector3(0.32 * side, lerpf(1.0, 1.08, u), 0.1)
		_hand(side, at, fingers, Vector3.DOWN, elbow, lerpf(1.1, 1.2, u), w, take)

# A hand of the player: `at` is what the inside of the hand touches, `fingers` and `palm` where they point, `elbow`
# where the forearm comes from (all world). curl 0 flat .. 1.2 closed. w: 1 = there; below, the whole arm sinks out of the
# picture as it is (turning it would sweep it across the view), 0 = hanging down and back.
func _hand(side: int, at: Vector3, fingers: Vector3, palm: Vector3, elbow: Vector3, curl: float, w: float, take: float) -> void:
	var a: Node3D = p.arm_l if side < 0 else p.arm_r
	var arms: Node3D = p.arms
	var cam: Camera3D = p.cam
	var scale_: float = p.ARM_SCALE
	var inv := (cam.global_transform * arms.transform).affine_inverse()
	var shoulder := cam.global_position - Vector3(0, 0.45, 0)
	at = shoulder + (at - shoulder).limit_length(0.95)   # an arm is only so long
	var z := -(inv.basis * fingers).normalized()
	var y := (-(inv.basis * palm)).slide(z).normalized()
	var b := Basis(y.cross(z), y, z)
	var origin: Vector3 = inv * at - b * (Vector3(0, -0.026, -0.065) * scale_)
	var low := Transform3D(Basis(Vector3.RIGHT, -1.3), Vector3(0.34 * side, -0.85, 0.15))
	var sink := Vector3(0, -0.95 * (1.0 - w), 0)
	var pose := Transform3D(b, origin + sink) if w > 0.02 else low
	pose = a.transform.orthonormalized().interpolate_with(pose, take)
	a.transform = Transform3D(pose.basis.orthonormalized().scaled_local(Vector3.ONE * scale_), pose.origin)
	var from: Vector3 = inv * elbow + sink if w > 0.02 else low.origin + Vector3(0, -0.3, 0.3)
	var to: Vector3 = pose.basis.orthonormalized().inverse() * (from - pose.origin)
	var long := clampf((to.length() + 0.9) / (0.7 * scale_), 1.0, 2.6)   # its closed end stays behind the eyes
	(a.get_meta("fore") as Node3D).basis = Basis(Quaternion(Vector3.BACK, to.normalized())).scaled_local(Vector3(1, 1, long))
	if w < 0.5:
		return
	var thumbs: Array = a.get_meta("thumbs")
	(thumbs[0] as Node3D).visible = false
	(thumbs[1] as Node3D).visible = true
	for h: Node3D in a.get_meta("hooks", []):
		h.visible = false
	var fl: Array = a.get_meta("fingers")
	for j in fl.size():
		var f: Node3D = fl[j]
		f.rotation.x = -curl * 0.8 - 0.04 * j
		(f.get_meta("tip") as Node3D).rotation.x = -curl - 0.03 * j

# The arms are normally drawn over everything; here the guest has to cover them.
func _real_depth() -> void:
	var sh: Shader = load("res://shaders/psx_viewmodel.gdshader")
	var real := Shader.new()
	real.code = sh.code.replace("clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;", "")
	for arm: Node3D in [p.arm_l, p.arm_r]:
		for mi: MeshInstance3D in arm.find_children("*", "MeshInstance3D", true, false):
			var m := mi.material_override as ShaderMaterial
			if m == null:
				continue
			_depth[mi] = m
			var r := m.duplicate() as ShaderMaterial
			r.shader = real
			for u: String in ["tex", "tint"]:
				r.set_shader_parameter(u, m.get_shader_parameter(u))
			mi.material_override = r

# ---------- the world ----------

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _hit(a: Vector3, b: Vector3) -> bool:
	return not g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, SOLID)).is_empty()

# Height of the floor under `at`, near height y; on the stairs the tread that is seen (the collision is a ramp).
func _floor(at: Vector3, y: float) -> float:
	var from := Vector3(at.x, y + 0.8, at.z)
	var hit := g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 1.8, 0), 1))
	if hit.is_empty():
		return y
	var out: float = (hit.position as Vector3).y
	if out > y + 0.65:   # a table, not a floor
		return y
	var tread: float = job._tread(Vector3(at.x, out, at.z))
	return out if is_nan(tread) else tread
