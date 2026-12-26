# Scenes of several Characters that belong together (co-op):
#   beat_up()  2-4 mates against one challenger, about 5.5 s, always a win; he is left lying (get_up() is up to the owner)
#   brawl()    two guests in a scuffle, for as long as it takes: hold() each of them from behind, then they calm down
#   pass_over() a drink from a first-person hand into somebody's
# The bodies are driven from here (character.gd `staged`): no physics, and nothing of it goes over the net. In co-op every computer
# starts the same scene with the same arguments; it has no chance in it. The node frees itself after `finished`.
extends RefCounted

const Character := preload("res://scripts/character/character.gd")
const Sfx := preload("res://scripts/sfx.gd")

# at = where the foe stands (floor), dir = level, from the first mate to him. The first mate is in the fight already, the others
# charge in from where they are. `cam` = a good camera at any moment.
static func beat_up(world: Node3D, foe: Node3D, mates: Array, at: Vector3, dir: Vector3) -> Node:
	var s := BeatUp.new()
	s.name = "BeatUp"
	world.add_child(s)
	s.begin(foe, mates, at, dir)
	return s

static func brawl(world: Node3D, a: Node3D, b: Node3D, at: Vector3) -> Node:
	var s := Brawl.new()
	s.name = "Brawl"
	world.add_child(s)
	s.begin(a, b, at)
	return s

# A drink goes from a first-person hand into the right hand of `who` (a Character, or a fixed point as Vector3), then the node is gone. `from` = where it was:
#   var at: Transform3D = player.held.global_transform; Duo.pass_over(world, player.take(), at, guest)
static func pass_over(world: Node, thing: Node3D, from: Transform3D, who: Variant, secs := 0.35) -> void:
	world.add_child(thing)
	thing.global_transform = from
	var size := from.basis.get_scale()
	var turn := from.basis.get_rotation_quaternion()
	var go := func(k: float) -> void:
		var to := Transform3D.IDENTITY
		if who is Vector3:
			to.origin = who
		elif is_instance_valid(who):
			var has: Variant = who.get("held")
			to = Transform3D(Basis(Vector3.UP, (who as Node3D).rotation.y), who.call("_palm") - Vector3(0, 0.08, 0))
			if has != null and is_instance_valid(has):
				to = (has as Node3D).global_transform
		else:
			return
		thing.global_transform = Transform3D(Basis(turn.slerp(to.basis.get_rotation_quaternion(), k)).scaled_local(size.lerp(Vector3.ONE, k)),
			from.origin.lerp(to.origin, k) + Vector3(0, 0.05 * sin(PI * k), 0))
	var tw := thing.create_tween()
	tw.tween_method(go, 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(thing.queue_free)

# ---------------------------------------------------------------- common

class Staged extends Node:
	signal finished
	var t := 0.0
	var at := Vector3.ZERO
	var bodies: Array = []          # everybody the scene moves
	var _hidden: Array = []         # drinks out of the way meanwhile

	func _init() -> void:
		process_priority = -10      # before the rigs

	func take(c: Node3D) -> void:
		if c in bodies:
			return
		bodies.append(c)
		c.set("staged", true)
		if c._action != "":
			c._end_fx()
			c._cut(0.15)
		c._down = false
		c._way_at = Vector3.INF
		c.velocity = Vector3.ZERO
		c.move_dir = Vector3.ZERO
		c.set_talking(false)
		c.set_dance(0)
		c.texting(false)
		c.drag_pose(false)
		c.dance_ready(false)
		if c.held != null and is_instance_valid(c.held):
			c.held.visible = false
			_hidden.append(c.held)

	func drop(c: Node3D) -> void:
		bodies.erase(c)
		if is_instance_valid(c):
			c.let_go()
			c.set("staged", false)

	func over() -> void:
		set_process(false)
		_restore()
		finished.emit()
		queue_free()

	func _restore() -> void:
		for c: Variant in bodies.duplicate():
			if is_instance_valid(c):
				drop(c)
		for h: Variant in _hidden:
			if is_instance_valid(h):
				h.visible = true
		_hidden.clear()

	func _exit_tree() -> void:
		_restore()

	static func flat(v: Vector3) -> Vector3:
		return Vector3(v.x, 0.0, v.z)

	static func yaw_to(from: Vector3, to: Vector3) -> float:
		return atan2(to.x - from.x, to.z - from.z)

	func wall(dir: Vector3, length: float, y := 0.9) -> float:   # free metres that way
		if not is_inside_tree():
			return length
		var from := at + Vector3(0, y, 0)
		var hit := get_viewport().world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * length, 1))
		return length if hit.is_empty() else from.distance_to(hit["position"])

	func stars(p: Vector3, big := false) -> void:   # a comic burst where a fist lands
		var n := 9 if big else 5
		for i in n:
			var q := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3.ONE * (0.055 if big else 0.038)
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.92, 0.35) if i % 2 == 0 else Color(1.0, 1.0, 0.9)
			bm.material = m
			q.mesh = bm
			add_child(q)
			q.global_position = p
			q.rotation = Vector3(i, i * 2.0, 0.6)
			var a := TAU * i / n + 0.4
			var out := Vector3(cos(a), 0.35 + 0.65 * sin(a), sin(a * 1.7)) * (0.55 if big else 0.30)
			var tw := q.create_tween().set_parallel(true)
			tw.tween_property(q, "global_position", p + out, 0.32).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(q, "scale", Vector3.ONE * 0.1, 0.32).set_ease(Tween.EASE_IN)
			tw.chain().tween_callback(q.queue_free)

	static func stand() -> Dictionary:
		return {"hip": 0.88, "pz": 0.0, "sp": 0.12, "np": 0.0, "ny": 0.0, "nz": 0.0, "l": Vector3(0.24, 1.02, 0.22), "r": Vector3(-0.24, 1.02, 0.22),
			"fl": Vector3(0.04, 0, 0.10), "fr": Vector3(-0.05, 0, -0.10), "sy": 0.0, "sz": 0.0, "px": 0.0, "pr": 0.0, "py": 0.0, "pp": 0.0, "ll": 0.4, "el": 0.4}

	static func with(d: Dictionary) -> Dictionary:
		var p := stand()
		p.merge(d, true)
		return p

	static func mix(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
		var out := {}
		for k: String in b:
			out[k] = lerp(a[k], b[k], w)
		return out

	# A windmill of a right hand: s 0 = far back .. 1 = across the body.
	static func swing(s: float) -> Vector3:
		var a := lerpf(-2.0, 0.35, s)
		return Vector3(-0.12 + 0.46 * sin(a), 1.40 + 0.14 * sin(PI * s), 0.06 + 0.48 * cos(a))

# ---------------------------------------------------------------- the beating

class BeatUp extends Staged:
	const RING := 1.05
	const JOINT := 2.75            # everybody at once
	const DOWN := 3.50
	const BUMP := 4.55
	const END := 5.7
	# where each mate stands: degrees round the foe, 0 = the first mate's side, 90 = the camera; he falls across the picture, in front of them
	const SLOTS := {2: [0.0, 180.0], 3: [8.0, 180.0, -46.0], 4: [12.0, 168.0, -44.0, -136.0]}
	# contact time, who, move, hand, at the head
	const COMBO := {
		2: [[0.85, 1, "hook", 1, true], [1.15, 0, "jab", -1, true], [1.37, 0, "hook", 1, true], [1.67, 1, "jab", -1, false], [1.89, 1, "uppercut", 1, true], [2.17, 0, "hook", -1, true]],
		3: [[0.85, 1, "hook", 1, true], [1.13, 0, "jab", -1, true], [1.34, 0, "hook", 1, true], [1.62, 2, "jab", -1, false], [1.83, 2, "uppercut", 1, true], [2.12, 1, "hook", -1, true]],
		4: [[0.85, 1, "hook", 1, true], [1.10, 0, "jab", -1, true], [1.31, 0, "hook", 1, true], [1.56, 3, "jab", -1, false], [1.77, 3, "hook", 1, true], [2.00, 2, "jab", -1, true], [2.21, 2, "uppercut", 1, true]]}
	const REACH := {"jab": 0.84, "hook": 0.64, "uppercut": 0.62}

	var cam := Transform3D.IDENTITY
	var foe: Node3D
	var mates: Array = []
	var _a := Vector3.FORWARD      # level, foe -> first mate
	var _s := 1.0                  # which way round the camera is
	var _far := 3.0                # room for the camera
	var _from: Array = []          # per mate [degrees, radius] at the start
	var _come: Array = []          # ... and when they are there
	var _blows: Array = []         # COMBO, and the last one of everybody
	var _off := Vector3.ZERO       # the foe, off his place
	var _v := Vector3.ZERO
	var _yaw := 0.0
	var _face := 0.0
	var _spin := 0.0
	var _shake := 0.0
	var _done := {}

	func begin(foe_: Node3D, mates_: Array, at_: Vector3, dir: Vector3) -> void:
		foe = foe_
		mates = mates_.slice(0, 4)
		at = at_
		_a = -flat(dir).normalized() if flat(dir).length() > 0.01 else Vector3.BACK
		var n := maxi(mates.size(), 2)
		for c: Node3D in [foe] + mates:
			take(c)
			c.box_stance(true)
		var one := wall(polar(90.0, 1.0), 3.2, 1.3)
		if one < 3.1:   # more room on the other side?
			_s = -1.0
			if wall(polar(90.0, 1.0), 3.2, 1.3) <= one:
				_s = 1.0
		_far = maxf(wall(polar(90.0, 1.0), 3.2, 1.3) - 0.25, 1.5)
		for i in mates.size():
			var slot: float = SLOTS[n][i]
			var real := flat((mates[i] as Node3D).global_position - at)
			var deg := slot
			if real.length() > 0.3:   # roughly from where they are, but nobody crosses anybody's way
				deg += clampf(rad_to_deg(angle_difference(deg_to_rad(slot), _s * _a.signed_angle_to(real.normalized(), Vector3.UP))), -20.0, 20.0)
			_from.append([slot if i == 0 else deg, RING if i == 0 else maxf(minf(3.0, wall(polar(deg, 1.0), 3.4) - 0.4), RING)])
			_come.append([0.0, 0.74, 1.00, 1.12][i])
		_blows = (COMBO[n] as Array).filter(func(b: Array) -> bool: return (b[1] as int) < mates.size())
		for i in mates.size():
			_blows.append([JOINT, i, "uppercut" if i % 2 == 1 else "hook", 1 if i != 0 else -1, true])
		_face = atan2(_a.x, _a.z)
		_yaw = _face
		_process(0.0)

	func polar(deg: float, r: float) -> Vector3:
		return _a.rotated(Vector3.UP, _s * deg_to_rad(deg)) * r

	func _once(k: String, when: float) -> bool:
		if t < when or _done.has(k):
			return false
		_done[k] = true
		return true

	func _process(dt: float) -> void:
		t += dt
		if not is_instance_valid(foe):
			over()
			return
		var front := polar(90.0, 1.0)
		# the foe swings at the first mate, who slips it; then the others are there
		if _once("swing", 0.12):
			foe.box("hook", 1, 0.2, true)
		if _once("slip", 0.24) and _ok(0):
			mates[0].dodge(1)
		for k in _blows.size():
			var b: Array = _blows[k]
			var last := (b[0] as float) == JOINT
			var wind := 0.36 if last else (0.22 if k == 0 else 0.08)
			if _ok(b[1]) and _once("wind%d" % k, (b[0] as float) - wind - Character.STRIKE_T):
				mates[b[1]].box(b[2], b[3], wind, b[4], 0.2 if last else 0.0)
			if not last and _once("hit%d" % k, b[0]) and _ok(b[1]):
				_hit(mates[b[1]], b[4])
		if _once("dizzy", 2.34):
			foe.stunned(true)
			_face = atan2(front.x, front.z)
		if _once("joint", JOINT):
			stars(_head(), true)
			if Sfx.mine(self, at):
				Sfx.thud(self)
			_shake = 0.09
			var side := polar(14.0, 1.0)   # he ends up sideways to the camera
			_spin = _yaw
			_face = atan2(side.x, side.z)
			foe._crossfade(0.08)
			foe.box_stance(false)
		_v *= exp(-dt * 7.0)
		_off += _v * dt
		_off = _off.lerp(Vector3.ZERO, 1.0 - exp(-dt * (2.5 if t < 2.4 else 8.0)))
		var lies := smoothstep(DOWN, DOWN + 0.62, t)   # the middle of him, a little nearer to the camera
		foe.global_position = at + _off + (polar(90.0, 0.46) + polar(14.0, 0.18)) * lies
		if t >= JOINT and t < DOWN:   # round like a top, arms out, comes to a stop
			var u := (t - JOINT) / (DOWN - JOINT)
			var slow := 1.0 - (1.0 - u) * (1.0 - u)
			_yaw = _spin + (_s * TAU * 2.0 + angle_difference(_spin, _face)) * slow
			var out := lerpf(0.62, 0.40, smoothstep(0.55, 1.0, u))
			foe.pose = with({"hip": 0.91, "sp": -0.06, "np": -0.25, "nz": 0.30 * sin(u * 9.0), "sz": 0.14 * sin(u * 11.0), "l": Vector3(out, 1.42 - 0.35 * u, 0.0),
				"r": Vector3(-out, 1.30 - 0.25 * u, 0.0), "fl": Vector3(-0.02, 0.0, 0.03), "fr": Vector3(0.0, 0.12 * (1.0 - u), -0.10), "ll": 0.1, "el": 0.1})
		else:
			_yaw = lerp_angle(_yaw, _face, 1.0 - exp(-dt * 11.0))
		foe.rotation.y = _yaw
		if _once("down", DOWN):
			foe.pose = {}
			foe.knockdown()
		if _once("thud", DOWN + 0.66):
			if Sfx.mine(self, at):
				Sfx.thud(self)
			_shake = 0.07
		for i in mates.size():
			if _ok(i):
				_mate(i, dt)
		if _once("yes", BUMP + 0.1):
			if Sfx.mine(self, at):
				Sfx.play_any(self, "yes")
		_shake *= exp(-dt * 8.0)
		var late := smoothstep(DOWN - 0.2, DOWN + 0.7, t)
		var near := minf(lerpf(lerpf(2.8, 2.35, smoothstep(0.0, 0.9, t)), 2.95, late), _far)
		var eye := at + front * near + polar(180.0, 0.15 * (1.0 - late)) + Vector3(0, lerpf(1.45, 1.85, late), 0)
		var look := at + Vector3(0, lerpf(1.05, 0.80, late), 0) + front * 0.35 * late
		eye += Vector3(sin(t * 71.0), cos(t * 83.0), 0.0) * _shake
		cam = Transform3D(Basis.looking_at(look - eye), eye)
		if t >= END:
			over()

	func _ok(i: int) -> bool:
		return i < mates.size() and is_instance_valid(mates[i])

	func _head() -> Vector3:
		return (foe.joints["neck"] as Node3D).global_position + Vector3(0, 0.14, 0)

	func _hit(who: Node3D, head: bool) -> void:
		var from: Vector3 = foe.to_local(who.global_position)
		foe.box_hit(1 if from.x < 0.0 else -1, head and from.z > -0.2)   # from behind he folds forward
		_v = flat(at - who.global_position).normalized() * 1.7
		_face = yaw_to(foe.global_position, who.global_position)   # always turns to the one who hit him last
		stars(_head().lerp(who.global_position + Vector3(0, 1.5, 0), 0.2) - (Vector3.ZERO if head else Vector3(0, 0.35, 0)))
		if Sfx.mine(self, at):
			Sfx.thud(self, not head)
		_shake = 0.035

	func _mate(i: int, dt: float) -> void:
		var c: Node3D = mates[i]
		var slot: float = SLOTS[maxi(mates.size(), 2)][i]
		var u := clampf(t / (_come[i] as float), 0.0, 1.0) if i > 0 else 1.0
		var deg := lerpf(_from[i][0], slot, u)
		var r := lerpf(_from[i][1], RING, u)
		r = lerpf(r, 1.40, smoothstep(JOINT + 0.12, JOINT + 0.6, t))   # makes room for him to fall
		if i < 2:   # the two at the front come together behind him
			var w := smoothstep(DOWN + 0.35, BUMP - 0.2, t)
			deg = lerpf(deg, -52.0 if i == 0 else 232.0, w)
			r = lerpf(r, 0.90, w)
		var p := at + polar(deg, r)
		for b: Array in _blows:   # in for the punch, out again
			if (b[1] as int) == i:
				var bt: float = b[0]
				var w := smoothstep(bt - 0.18, bt, t) * (1.0 - smoothstep(bt + 0.06, bt + 0.34, t))
				if w > 0.0:
					var out := flat(p - foe.global_position).normalized()
					p = p.lerp(foe.global_position + out * float(REACH[b[2]]) * c.model.scale.x, w)
		c.global_position = p
		var to := yaw_to(p, foe.global_position)
		if _once("rest%d" % i, DOWN - 0.1):
			c.box_stance(false)
		if i < 2 and _ok(1 - i):
			var o: Node3D = mates[1 - i]
			to = lerp_angle(to, yaw_to(p, o.global_position), smoothstep(BUMP - 0.55, BUMP - 0.25, t))
			if t > BUMP - 0.4 and t < BUMP + 0.25:   # fist against fist
				if _once("bump%d" % i, BUMP - 0.4):
					c._crossfade(0.2)
				var mid := (p + o.global_position) * 0.5 + Vector3(0, 1.34, 0)
				var hit := smoothstep(BUMP - 0.14, BUMP, t)
				var fist: Vector3 = c.model.global_transform.affine_inverse() * (mid - (o.global_position - p).normalized() * 0.045)
				c.pose = with({"sp": lerpf(-0.04, 0.14, hit), "sy": lerpf(-0.45, 0.25, hit), "pz": 0.04 * hit, "l": Vector3(0.30, 0.98, 0.02),
					"r": Vector3(-0.30, 1.30, 0.02).lerp(fist, hit), "el": 0.7, "ll": 0.6})
			if i == 0 and _once("clash", BUMP):
				stars((p + o.global_position) * 0.5 + Vector3(0, 1.36, 0))
				if Sfx.mine(self, at):
					Sfx.thud(self, true)
			if _once("won%d" % i, BUMP + 0.25):
				c.pose = {}
				c.victory()
		elif _once("won%d" % i, DOWN + 0.75 + 0.12 * i):
			c.victory()
		if t > BUMP + 0.25:   # to the camera with it
			to = lerp_angle(to, yaw_to(p, at + polar(90.0, 3.0)), smoothstep(BUMP + 0.25, BUMP + 0.6, t))
		c.rotation.y = to if dt <= 0.0 else lerp_angle(c.rotation.y, to, 1.0 - exp(-dt * 16.0))

# ---------------------------------------------------------------- the scuffle

class Brawl extends Staged:
	const NEAR := 0.62             # by the collar
	const WIDE := 1.08             # swinging
	const GAP := 0.36              # a holder's chest behind the back he holds
	const LOOP := 5.2
	const SHOVE := 1.7
	const SWING := 2.05
	const CHARGE := 4.3
	const BOTH_T := 1.3            # both held this long: they give up
	const CALM := 2.8

	var who: Array = [null, null]           # fighters
	var by: Array = [null, null]            # who holds them (or is on the way)
	var _u := [0.0, 0.0]                    # ... 0..1 on the way
	var _dur := [1.0, 1.0]
	var _set_out := [[0.0, 2.0], [0.0, 2.0]]   # angle to the axis, radius where the holder starts
	var _back := [0.0, 0.0]                 # 0..1 pulled back
	var _pose := [{}, {}]
	var _hpose := [{}, {}]
	var _grip := [0.0, 0.0]                 # fighters' hands on the collar
	var _hgrip := [0.0, 0.0]
	var _leave: Array = []                  # [body, from, to, 0..1] let go and stepping back
	var _x := Vector3.RIGHT                 # level, from the first to the second
	var _turn := 0
	var _loop := 0.0
	var _both := 0.0
	var _calm := -1.0
	var _p := [Vector3.ZERO, Vector3.ZERO]
	var _done := {}

	func begin(a: Node3D, b: Node3D, at_: Vector3) -> void:
		at = at_
		who = [a, b]
		var d := flat(b.global_position - a.global_position)
		_x = d.normalized() if d.length() > 0.05 else Vector3.RIGHT
		for i in 2:
			take(who[i])
			_pose[i] = stand()
			who[i]._crossfade(0.3)
			_p[i] = at + _x * _sgn(i) * WIDE * 0.5
		_loop = CHARGE
		_process(0.0)

	func _sgn(i: int) -> float:
		return -1.0 if i == 0 else 1.0

	# `c` comes up behind fighter i and grips him; from then on he only flails.
	func hold(i: int, c: Node3D) -> void:
		if _calm >= 0.0 or by[i] != null or c == null or c in who or c in by:
			return
		by[i] = c
		take(c)
		_leave = _leave.filter(func(l: Array) -> bool: return l[0] != c)
		var goal := 0.0 if i == 1 else PI
		var d := flat(c.global_position - at)
		var a := _x.signed_angle_to(d.normalized(), Vector3.UP) if d.length() > 0.1 else goal
		_set_out[i] = [a, clampf(d.length(), 1.2, 2.6)]
		_u[i] = 0.0
		_dur[i] = 0.40 + 0.38 * absf(angle_difference(a, goal)) + 0.15 * float(_set_out[i][1])
		_hpose[i] = {}
		_hgrip[i] = 0.0

	func release(i: int) -> void:
		var c: Variant = by[i]
		by[i] = null
		_u[i] = 0.0
		if c != null and is_instance_valid(c):
			_step_off(c, i)

	func held(i: int) -> bool:
		return by[i] != null and _u[i] >= 1.0

	func calm() -> void:   # they give up, shake it off
		if _calm < 0.0:
			_calm = 0.0

	func _step_off(c: Node3D, i: int) -> void:
		c.let_go()
		var out := _x * _sgn(i)
		_leave.append([c, c.global_position, c.global_position + (out + out.cross(Vector3.UP) * 0.5) * 0.42, 0.0])

	func _process(dt: float) -> void:
		t += dt
		for i in 2:
			if not is_instance_valid(who[i]):
				over()
				return
			if by[i] != null and not is_instance_valid(by[i]):
				by[i] = null
				_u[i] = 0.0
		if _calm >= 0.0:
			_calm += dt
		var free := not held(0) and not held(1) and _calm < 0.0
		if free:
			_loop += dt
			if _loop >= LOOP:
				_loop -= LOOP
				_turn = 1 - _turn   # the other one shoves next time
			if by[0] == null and by[1] == null and (_loop < SHOVE or _loop > CHARGE):
				_x = _x.rotated(Vector3.UP, dt * 0.35)
		else:
			_loop = SWING   # afterwards they go at it again
		_both = _both + dt if held(0) and held(1) else 0.0
		if _both > BOTH_T:
			calm()
		var k := 1.0 - exp(-dt * 9.0)
		for i in 2:   # where they stand
			_back[i] = move_toward(_back[i], 1.0 if held(i) else 0.0, dt * (1.3 if held(i) else 2.0))
			var d := WIDE * 0.5
			if free:
				if _loop < SHOVE or _loop > CHARGE + 0.25:
					d = NEAR * 0.5 + 0.05 * sin(t * 4.6) * -_sgn(i)   # to and fro
				elif _loop > SWING:
					d += 0.05 * sin(t * 5.0 + 2.0 * i)
			elif not held(i):
				d = 0.50 + 0.10 * sin(t * 4.0)
			d = lerpf(d, 1.02 - 0.10 * maxf(0.0, sin(t * 3.3 + i)) * (1.0 if _calm < 0.0 else 0.0), smoothstep(0.0, 1.0, _back[i]))
			_p[i] = (_p[i] as Vector3).lerp(at + _x * _sgn(i) * d, k if dt > 0.0 else 1.0)
			var c: Node3D = who[i]
			c.global_position = _p[i]
			c.rotation.y = atan2(-_x.x * _sgn(i), -_x.z * _sgn(i))
		for i in 2:
			_fighter(i, dt, free)
		for i in 2:
			if by[i] != null:
				_holder(i, dt)
		for l: Array in _leave.duplicate():
			l[3] = minf((l[3] as float) + dt / 0.5, 1.0)
			if is_instance_valid(l[0]):
				(l[0] as Node3D).global_position = (l[1] as Vector3).lerp(l[2], smoothstep(0.0, 1.0, l[3]))
			if (l[3] as float) >= 1.0:
				_leave.erase(l)
				if is_instance_valid(l[0]):
					drop(l[0])
		if _calm >= CALM:
			over()

	func _chest(c: Node3D, p: Vector3) -> Vector3:   # a point on somebody's chest (rest pose) where it is now
		return (c.joints["spine"] as Node3D).global_transform * (p - Character.SPINE_AT)

	func _fighter(i: int, dt: float, free: bool) -> void:
		var c: Node3D = who[i]
		var o: Node3D = who[1 - i]
		var a := t + 0.37 * i
		var want: Dictionary
		var grip := false
		if _calm >= 0.0:
			if _done.has(i):
				return
			var nod := sin(_calm * 17.0) * smoothstep(0.65, 0.8, _calm) * (1.0 - smoothstep(1.15, 1.3, _calm))   # shakes it off
			want = with({"hip": 0.875, "sp": 0.34 + 0.05 * sin(a * 7.0), "np": 0.30, "ny": 0.45 * nod, "nz": 0.10 * nod, "l": Vector3(0.25, 0.80, 0.20), "r": Vector3(-0.25, 0.80, 0.20), "ll": 0.1, "el": 0.1})
			if _calm > 1.3:
				_done[i] = true
				c.let_go()
				if i == 0:
					c.shrug()
				else:
					c.embarrassed()
				return
		elif not free:   # held, or in front of a held one: arms like windmills
			var fast := 1.9 if held(i) else 1.25
			var s := 0.5 - 0.5 * cos(TAU * a * fast)
			want = with({"hip": 0.87 + 0.015 * sin(a * 11.0), "pz": 0.03, "sp": 0.16, "np": -0.12, "nz": 0.12 * sin(a * 6.0), "sy": lerpf(-0.35, 0.35, s) * (0.4 if held(i) else 1.0),
				"r": swing(s), "l": swing(1.0 - s) * Vector3(-1, 1, 1), "ll": 0.35, "el": 0.35})
			if held(i):   # the legs run without getting anywhere
				var g := TAU * a * 1.6
				want["fl"] = Vector3(0.03, 0.20 * maxf(0.0, sin(g)), 0.16 - 0.16 * cos(g))
				want["fr"] = Vector3(-0.03, 0.20 * maxf(0.0, -sin(g)), 0.16 + 0.16 * cos(g))
				want["pr"] = 0.05 * sin(g)
		elif _loop < SHOVE or _loop > CHARGE:   # by the collar, one pulls, the other pushes
			var e := sin(t * 4.6) * _sgn(i)
			grip = _loop < SHOVE or _loop > CHARGE + 0.35
			var y := 1.40 if i == 0 else 1.27     # one pair of hands above the other
			var x := 0.075 if i == 0 else 0.13
			var inv: Transform3D = c.model.global_transform.affine_inverse()
			want = with({"hip": 0.865 + 0.012 * sin(a * 9.0), "sp": 0.16 - 0.10 * e, "np": -0.02 + 0.10 * e, "nz": 0.14 * sin(t * 2.3 + i), "sz": 0.09 * sin(t * 3.1 + 1.5 * i),
				"sy": 0.14 * sin(t * 3.7), "r": inv * _chest(o, Vector3(x, y, 0.14)), "l": inv * _chest(o, Vector3(-x, y, 0.14)),
				"fl": Vector3(0.05, 0.07 * maxf(0.0, sin(t * 7.0 + 2.0 * i)), 0.14), "fr": Vector3(-0.06, 0.07 * maxf(0.0, -sin(t * 7.0 + 2.0 * i)), -0.16), "ll": 0.5, "el": 0.5})
		elif _loop < SWING:   # one shoves, the other flies
			if i == _turn:
				want = with({"hip": 0.85, "pz": 0.06, "sp": 0.30, "np": -0.2, "r": Vector3(-0.15, 1.33, 0.60), "l": Vector3(0.15, 1.33, 0.60), "fl": Vector3(0.04, 0, 0.22)})
			else:
				want = with({"hip": 0.85, "pz": -0.10, "sp": -0.26, "np": -0.30, "r": Vector3(-0.55, 1.46, 0.10), "l": Vector3(0.58, 1.22, 0.06), "fr": Vector3(-0.08, 0.05, -0.26), "fl": Vector3(0.05, 0.10, 0.08)})
		else:   # wild swings that mostly miss
			var s := 0.5 - 0.5 * cos(TAU * (a * 1.15 + 0.5 * i))
			want = with({"hip": 0.85 + 0.03 * sin(a * 7.0), "pz": 0.05 * (s - 0.5), "sp": 0.18 + 0.12 * sin(a * 7.2), "np": -0.05, "nz": 0.16 * sin(a * 5.0), "sy": lerpf(-0.60, 0.60, s),
				"sz": 0.10 * sin(a * 3.6), "r": swing(s), "l": swing(1.0 - s) * Vector3(-1, 1, 1), "fl": Vector3(0.05, 0.06 * maxf(0.0, sin(a * 8.0)), 0.14),
				"fr": Vector3(-0.06, 0.06 * maxf(0.0, -sin(a * 8.0)), -0.14), "ll": 0.5, "el": 0.5})
		_pose[i] = mix(_pose[i], want, 1.0 - exp(-dt * 13.0) if dt > 0.0 else 1.0)
		_grip[i] = move_toward(_grip[i], 1.0 if grip else 0.0, dt * 5.0)
		if grip:
			for n: String in ["l", "r"]:
				_pose[i][n] = (_pose[i][n] as Vector3).lerp(want[n], _grip[i])
		c.pose = _pose[i]

	func _holder(i: int, dt: float) -> void:
		var c: Node3D = by[i]
		var f: Node3D = who[i]
		var out := _x * _sgn(i)
		var spot: Vector3 = (_p[i] as Vector3) + out * GAP
		if (_u[i] as float) < 1.0:   # round to his back
			_u[i] = minf((_u[i] as float) + dt / (_dur[i] as float), 1.0)
			var u := smoothstep(0.0, 1.0, _u[i])
			var a0: float = _set_out[i][0]
			var turn := angle_difference(a0, 0.0 if i == 1 else PI)
			var r := lerpf(_set_out[i][1], flat(spot - at).length(), u) + (0.55 + 0.35 * i) * sin(PI * u) * minf(absf(turn), 1.0)
			var was := c.global_position
			c.global_position = at + _x.rotated(Vector3.UP, a0 + turn * u) * r
			var go := flat(c.global_position - was)
			var yaw := yaw_to(c.global_position, f.global_position)
			if go.length() > 0.004 and u < 0.7:
				yaw = atan2(go.x, go.z)
			c.rotation.y = lerp_angle(c.rotation.y, yaw, 1.0 - exp(-dt * 12.0))
			return
		if _calm > 0.95:
			release(i)
			return
		c.global_position = spot
		c.rotation.y = lerp_angle(c.rotation.y, atan2(-out.x, -out.z), 1.0 - exp(-dt * 14.0))
		var inv: Transform3D = c.model.global_transform.affine_inverse()
		var e := maxf(0.0, sin(t * 3.3 + i)) * (1.0 if _calm < 0.0 else 0.0)   # he throws himself forward, they pull him back
		var want := with({"hip": 0.85 - 0.03 * e, "pz": 0.03 - 0.03 * e, "sp": 0.20 - 0.06 * e, "np": -0.05, "ny": 0.45 * _sgn(i), "nz": -0.10 * _sgn(i), "sz": 0.05 * sin(t * 6.0),
			"r": inv * _chest(f, Vector3(-0.21, 1.37, 0.07)), "l": inv * _chest(f, Vector3(0.21, 1.37, 0.07)), "fl": Vector3(0.10, 0, 0.12), "fr": Vector3(-0.10, 0, -0.20), "ll": 0.7, "el": 0.7})
		if (_hpose[i] as Dictionary).is_empty():
			_hpose[i] = want
			c._crossfade(0.25)
		_hpose[i] = mix(_hpose[i], want, 1.0 - exp(-dt * 12.0))
		_hgrip[i] = move_toward(_hgrip[i], 1.0, dt * 3.0)
		for n: String in ["l", "r"]:
			_hpose[i][n] = (_hpose[i][n] as Vector3).lerp(want[n], _hgrip[i])
		c.pose = _hpose[i]
