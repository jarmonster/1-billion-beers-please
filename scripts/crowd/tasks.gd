# Guest tasks for scripts/crowd/brain.gd. A task is one entry of a guest's priority list:
#   wants(b) -> bool   should it run now? (checked every THINK seconds, top of the list first)
#   start(b)           taking over (the brain has already stopped movement)
#   tick(b, dt) -> bool  true = finished (the brain then picks again)
#   stop(b)            finished or interrupted by a higher task: clean up (overlays, props...)
# `b` is the Brain: b.me (Character), b.crowd (crowd.gd), b.rng, b.go_to/stop_moving/moving/near,
# b.wants(name)/satisfy(name)/meter(name).
extends RefCounted

const Zone := preload("res://scripts/games/zone.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const PEE_AT := 20.0

class Task:
	var name := ""
	var _acting := false
	# Issue the one-shot `c` once and wait for it; true once it has finished (or was ignored).
	func run(b: Node, c: Callable) -> bool:
		if _acting:
			if not b.me.busy():
				_acting = false
				return true
			return false
		if b.me.busy():
			return false
		c.call()
		_acting = b.me.busy()
		return not _acting
	func wants(_b: Node) -> bool:
		return false
	func start(_b: Node) -> void:
		_acting = false
	func tick(_b: Node, _dt: float) -> bool:
		return true
	func stop(_b: Node) -> void:
		pass

# Random walking between rooms (mostly on the current floor), with idle pauses. Never finishes by itself.
class Wander extends Task:
	var pause := 0.0
	func _init() -> void:
		name = "wander"
	func wants(_b: Node) -> bool:
		return true
	func start(b: Node) -> void:
		pause = b.rng.randf_range(0.5, 3.0)
	func tick(b: Node, dt: float) -> bool:
		if b.moving():
			return false
		pause -= dt
		if pause <= 0.0:
			var lvl: int = L.level_at(b.me.global_position.y + 0.1) if b.rng.randf() < 0.7 else -1
			b.go_to(b.crowd.random_point(lvl))
			pause = b.rng.randf_range(2.0, 8.0)
		return false

# Walk to the nearest bar/kitchen spot, grab a beer.
class Drink extends Task:
	var spot := {}
	var step := 0
	var t := 0.0
	func _init() -> void:
		name = "drink"
	func wants(b: Node) -> bool:
		return b.wants("drink") and b.me.held == null
	func start(b: Node) -> void:
		super.start(b)
		step = 0
		t = 0.0
		spot = b.crowd.nearest_spot("drink", b.me.global_position)
		if spot.is_empty():
			step = 9
		else:
			b.go_to(spot.stand)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		match step:
			0:
				if not b.moving() or t > 30.0:
					if not b.near(spot.stand, 1.5):
						b.urges["drink"] = 0.3   # unreachable: try again later
						return true
					b.stop_moving()
					b.me.face(spot.at)
					step = 1
			1:
				if run(b, func() -> void: b.me.grab("beer")):
					b.satisfy("drink")
					b.beer_sips = b.rng.randi_range(4, 6)
					b.sip_t = b.rng.randf_range(4.0, 8.0) / (10.0 if b.fast else 1.0)
					return true
			_:
				b.urges["drink"] = 0.3
				return true
		return false

# After the last sip: put the empty on the nearest table (same floor), or on the floor.
class Dispose extends Task:
	var spot := {}
	var step := 0
	var t := 0.0
	func _init() -> void:
		name = "dispose"
	func wants(b: Node) -> bool:
		return b.beer_sips == 0 and b.me.held != null
	func start(b: Node) -> void:
		super.start(b)
		step = 1
		t = 0.0
		spot = b.crowd.nearest_spot("table", b.me.global_position)
		if not spot.is_empty() and absf(float(spot.stand.y) - b.me.global_position.y) < 1.0 \
				and b.me.global_position.distance_to(spot.stand) < 14.0:
			b.go_to(spot.stand)
			step = 0
		else:
			spot = {}
			if Zone.blocks(b.get_tree(), b.me.global_position):   # not among the players' feet
				b.go_to(b.crowd.closest(Zone.out(b.get_tree(), b.me.global_position)))
				step = 0
	func tick(b: Node, dt: float) -> bool:
		t += dt
		if step == 0:
			if not b.moving() or t > 25.0:
				b.stop_moving()
				step = 1
			return false
		var c := Callable()
		if not spot.is_empty() and b.near(spot.stand, 1.5):
			b.me.face(spot.at)
			var j := Vector3(b.rng.randf_range(-0.2, 0.2), 0.0, b.rng.randf_range(-0.2, 0.2))
			c = func() -> void: b.me.put_down(spot.at + j)
		else:
			var at: Vector3 = b.me.global_position
			c = func() -> void: b.me.put_down(Zone.out(b.get_tree(), at) if Zone.blocks(b.get_tree(), at) else Vector3.INF)
		if run(b, c):
			b.beer_sips = -1
			return true
		return false

# Nearest smoke spot outside (free one preferred), face outward, light up, puff, drop. Smoking indoors is
# SmokeInside below.
class Smoke extends Task:
	var spot := {}
	var step := 0
	var t := 0.0
	var puffs := 0
	var pause := 0.0
	var out := Vector3.ZERO
	func _init() -> void:
		name = "smoke"
	func wants(b: Node) -> bool:
		return b.wants("smoke")
	func _free(b: Node, p: Vector3) -> bool:
		for g: Node3D in b.crowd.guests:
			if g != b.me and g.global_position.distance_to(p) < 1.0:
				return false
		return true
	func start(b: Node) -> void:
		super.start(b)
		puffs = b.rng.randi_range(4, 7)
		_go_out(b)
	func _go_out(b: Node) -> void:
		step = 0
		t = 0.0
		spot = {}
		var bd := INF
		var bf := false
		for s: Dictionary in b.crowd.spots("smoke"):
			var f := _free(b, s.stand)
			var d: float = b.me.global_position.distance_to(s.stand)
			if (f and not bf) or (f == bf and d < bd):
				bf = f
				bd = d
				spot = s
		var p: Vector3 = spot.stand if not spot.is_empty() else b.me.global_position
		var c := Vector3((L.X0 + L.W) * 0.5, p.y, (L.N + L.D) * 0.5)
		var dir := p - c
		dir.y = 0.0
		out = p + (dir.normalized() if dir.length() > 0.1 else Vector3.BACK) * 2.0
		if spot.is_empty():
			step = 1
		else:
			b.go_to(spot.stand)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		match step:
			0:
				if not b.moving() or t > 40.0:
					b.stop_moving()
					b.me.face(out)
					step = 2 if b.me.held_l != null else 1
					pause = 1.0
			1:
				if not _acting and b.inside(b.me.global_position):   # never got outside: not in here
					b.satisfy("smoke")
					return true
				if run(b, func() -> void: b.me.light_up()):
					step = 2
					pause = b.rng.randf_range(1.0, 2.5)   # before the first puff
			2:
				if b.me.held_l == null:
					step = 4
				elif not b.me.busy():
					pause -= dt
					if pause <= 0.0:
						step = 3
			3:
				if run(b, func() -> void: b.me.smoke_puff()):
					puffs -= 1
					if puffs <= 0:
						step = 4
					else:
						step = 2
						pause = b.rng.randf_range(3.0, 6.0)
			_:
				b.me.drop_cigarette()
				b.satisfy("smoke")
				return true
		return false
	func stop(b: Node) -> void:
		b.me.drop_cigarette()

# A smoke in the house, sent by crowd.gd (b.smoke_at): walk there, light up, stand about for 40-60 s. Told off
# (brain.scold), they take the cigarette outside.
class SmokeInside extends Task:
	var step := 0   # 0 walk, 1 light up, 2 smoke, 3 puff, 4 told off: on the way out
	var t := 0.0
	var left := 0.0
	var pause := 0.0
	func _init() -> void:
		name = "smoke_in"
	func wants(b: Node) -> bool:
		return b.smoke_at != Vector3.INF
	func start(b: Node) -> void:
		super.start(b)
		step = 0
		t = 0.0
		b.go_to(b.smoke_at)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		left -= dt
		if b.smoke_at == Vector3.INF:   # called off
			return true
		if b.outside_only and step < 4:
			if b.me.busy():   # the shrug first
				return false
			if b.me.held_l == null:
				return true
			step = 4
			t = 0.0
			_acting = false
			var spot: Dictionary = b.crowd.nearest_spot("smoke", b.me.global_position)
			if not spot.is_empty():
				b.go_to(spot.stand)
		match step:
			0:
				if not b.moving() or t > 30.0:
					if not b.inside(b.me.global_position):
						return true
					b.stop_moving()
					var turn: float = b.rng.randf() * TAU
					b.me.face(b.me.global_position + Vector3.BACK.rotated(Vector3.UP, turn))
					step = 1
					t = 0.0
			1:
				if run(b, func() -> void: b.me.light_up()):
					if b.me.held_l == null:
						return t > 5.0
					step = 2
					left = b.rng.randf_range(40.0, 60.0)
					pause = b.rng.randf_range(1.0, 2.5)
			2:
				if left <= 0.0 or b.me.held_l == null:
					return true
				if not b.me.busy():
					pause -= dt
					if pause <= 0.0:
						step = 3
			3:
				if run(b, func() -> void: b.me.smoke_puff()):
					step = 2
					pause = b.rng.randf_range(3.0, 6.0)
			_:
				if not b.moving() or t > 45.0:
					return true
		return false
	func stop(b: Node) -> void:
		b.smoke_at = Vector3.INF
		b.me.drop_cigarette()
		b.satisfy("smoke")

# Dance at the nearest dance spot (or where you stand) for 15-40 s.
class Dance extends Task:
	var step := 0
	var t := 0.0
	var dur := 20.0
	var spot := {}
	func _init() -> void:
		name = "dance"
	func wants(b: Node) -> bool:
		return b.wants("dance") and not b.crowd.spots("dance").is_empty()
	func start(b: Node) -> void:
		super.start(b)
		step = 0
		t = 0.0
		dur = b.rng.randf_range(15.0, 40.0)
		spot = b.crowd.nearest_spot("dance", b.me.global_position)
		if spot.is_empty():
			step = 2
		else:
			b.go_to(spot.stand)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		if step == 2 or not b.crowd.party_on(spot.room):
			return true   # no party (any more): stop
		if step == 0:
			if not b.moving() or t > 30.0:
				b.stop_moving()
				b.me.set_dance(b.meter("dance"))
				t = 0.0
				step = 1
			return false
		if t > dur:
			b.satisfy("dance")
			return true
		return false
	func stop(b: Node) -> void:
		b.me.set_dance(0)

# Two guests meet halfway, face each other and take turns talking. The leader (the chatty one) drives the timing.
class Chat extends Task:
	var other: Node = null     # partner's brain
	var leader := false
	var mid := Vector3.ZERO
	var step := 0              # 0 walk, 1 wait for partner, 2 talk
	var t := 0.0
	var total := 12.0
	var turn := 0.0
	var lead_speaks := true
	func _init() -> void:
		name = "chat"
	static func _ok(o: Node) -> bool:
		return o != null and is_instance_valid(o) and o.me != null
	func wants(b: Node) -> bool:
		return b.wants("chat") and _partner(b) != null
	func _partner(b: Node) -> Node:
		var best: Node = null
		var bd := 12.0
		for g: Node3D in b.crowd.guests:
			if g == b.me:
				continue
			var o: Node = g.get_node_or_null("Brain")
			if o == null or b.crowd.is_gone(g) or o._still or o.talk_on or (o.current != null and o.current.name != "wander"):
				continue
			if absf(g.global_position.y - b.me.global_position.y) > 1.5 or Rooms.room_at(g.global_position) == "0:Kitchen":
				continue
			var d: float = g.global_position.distance_to(b.me.global_position)
			if d < bd:
				bd = d
				best = o
		return best
	# called by the leader on the partner's task (before the brain switches to it)
	func follow(from: Node, m: Vector3) -> void:
		other = from
		leader = false
		mid = m
	func start(b: Node) -> void:
		super.start(b)
		step = 0
		t = 0.0
		turn = 0.0
		lead_speaks = true
		total = b.rng.randf_range(8.0, 20.0)
		if other == null:
			leader = true
			step = -1   # gather in the densest room first, then look for a partner there
			var dn: Dictionary = b.crowd.densest_room_near(b.me.global_position)
			if dn.is_empty() or b.near(dn.pos, 2.0):
				_begin(b)
			else:
				b.go_to(dn.pos)
			return
		_begin(b)
	func _begin(b: Node) -> void:
		step = 0
		t = 0.0
		if leader:
			other = _partner(b)
			if other == null:
				return
			mid = (b.me.global_position + other.me.global_position) * 0.5
			if not other.invite(b, mid):
				other = null
				b.urges["chat"] = 0.7
				return
		var away: Vector3 = b.me.global_position - mid
		away.y = 0.0
		var p: Vector3 = mid + (away.normalized() if away.length() > 0.05 else Vector3.RIGHT) * 0.55
		b.go_to(b.crowd.closest(p))
	func _other_task() -> Chat:
		return other.current as Chat if other.current is Chat else null
	func tick(b: Node, dt: float) -> bool:
		if step == -1:
			t += dt
			if not b.moving() or t > 25.0:
				b.stop_moving()
				_begin(b)
				if other == null:
					return true
			return false
		if not _ok(other):
			return true
		var ot := _other_task()
		if ot == null or ot.other != b:
			return true   # partner was pulled away
		t += dt
		match step:
			0:
				if not b.moving() or t > 15.0:
					b.stop_moving()
					step = 1
					t = 0.0
			1:
				b.me.face(other.me.global_position)
				if (ot.step >= 1 and not other.moving()) or t > 8.0:
					step = 2
					t = 0.0
					turn = 0.0
					lead_speaks = b.rng.randf() < 0.5 if leader else lead_speaks
			_:
				b.me.face(other.me.global_position)
				var talks := lead_speaks if leader else ot.lead_speaks
				talks = talks if leader else not talks
				b.me.set_talking(talks)
				if leader:
					turn -= dt
					if turn <= 0.0:
						lead_speaks = not lead_speaks
						turn = b.rng.randf_range(2.0, 5.0)
					if t > total:
						b.satisfy("chat")
						other.satisfy("chat")
						return true
				elif ot.step < 2 and t > 1.0:
					return true
		return false
	func stop(b: Node) -> void:
		b.me.set_talking(false)
		other = null
		leader = false

# Bladder full: reserve a bathroom, stand at the toilet 8-15 s (the door locks itself), leave. None free: the garden.
# Only counts at the reserved spot: a blocked or too long walk releases the bathroom and tries again a bit later.
class Pee extends Task:
	const NEAR := 0.8
	const WALK_MAX := 60.0
	var step := 0   # 0 walk, 1 relieve
	var t := 0.0
	var dur := 10.0
	var goal := Vector3.ZERO
	var face_at := Vector3.ZERO
	var key := ""          # bathroom key, "" = the garden
	var reserved := false
	var retries := 0
	var _pending := false  # started, not yet done or failed (for the log)
	func _init() -> void:
		name = "pee"
	func wants(b: Node) -> bool:
		return b.bladder <= PEE_AT
	func _say(b: Node, what: String) -> void:
		if b.log_tasks:
			print("%3.0f %s pee: %s" % [Engine.get_physics_frames() / 60.0, b.me.name, what])
	func start(b: Node) -> void:
		super.start(b)
		step = 0
		t = 0.0
		key = ""
		retries = 0
		dur = b.rng.randf_range(8.0, 15.0) / (5.0 if b.fast else 1.0)
		var r: Dictionary = b.crowd.reserve_bathroom(b.me)
		if not r.is_empty():
			reserved = true
			key = r.key
			goal = r.toilet
			face_at = goal
			for tl: Dictionary in b.crowd.toilets():
				if tl.key == r.key:
					face_at = (tl.toilet as Node3D).global_position
		else:
			var g: Dictionary = b.crowd.nearest_spot("garden", b.me.global_position)
			dur = 8.0 / (5.0 if b.fast else 1.0)
			if g.is_empty():
				b.bladder = 40.0   # nowhere to go: hold it
				step = 2
				return
			goal = g.stand
			face_at = g.get("at", goal + Vector3.BACK)
		_pending = true
		_say(b, "start -> " + (key if key != "" else "garden"))
		b.go_to(goal)
	func _there(b: Node) -> bool:
		var d: Vector3 = goal - b.me.global_position
		return Vector2(d.x, d.z).length() < NEAR and absf(d.y) < 0.6 \
			and (key == "" or Rooms.room_at(b.me.global_position) == key)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		if step == 2:
			return true
		if step == 0:
			if b.moving() and t < WALK_MAX:
				return false
			if not _there(b) and retries < 3 and t < WALK_MAX:
				retries += 1   # shoved or wedged in a doorway: path again
				b.go_to(goal)
				return false
			b.stop_moving()
			if not _there(b):
				_say(b, "failed (stopped %.1f m short, %s, at %s)" % [b.me.global_position.distance_to(goal), "timeout" if t >= WALK_MAX else "blocked", b.me.global_position.snapped(Vector3.ONE * 0.1)])
				_pending = false
				b.bladder = PEE_AT + 15.0   # try again a bit later
				return true
			_say(b, "arrived " + (key if key != "" else "garden"))
			step = 1
			t = 0.0
			return false
		b.me.face(face_at)
		if t > dur:
			b.bladder = 100.0
			_pending = false
			_say(b, "done " + (key if key != "" else "garden"))
			return true
		return false
	func stop(b: Node) -> void:
		if _pending:
			_pending = false
			_say(b, "failed (interrupted)")
		if reserved:
			b.crowd.release_bathroom(b.me)
			reserved = false

# Reflex: got hit. Wait out the hit animation, back off a bit.
class Stagger extends Task:
	var step := 0
	var t := 0.0
	func _init() -> void:
		name = "stagger"
	func wants(b: Node) -> bool:
		return b.hit_pending
	func start(b: Node) -> void:
		super.start(b)
		b.hit_pending = false
		step = 0
		t = 0.0
	func tick(b: Node, dt: float) -> bool:
		t += dt
		match step:
			0:
				if not b.me.busy() or t > 3.0:
					step = 1
					t = 0.0
					if b.rng.randf() < 0.6 and b.attacker != null and is_instance_valid(b.attacker):
						var away: Vector3 = b.me.global_position - b.attacker.global_position
						away.y = 0.0
						if away.length() > 0.05:
							b.go_to(b.crowd.closest(b.me.global_position + away.normalized() * b.rng.randf_range(1.0, 2.0)))
							return false
					return true
			_:
				if not b.moving() or t > 3.0:
					return true
		return false

# Walk up to the player (who may keep moving), grab their arm, then stand facing them until brain.end_talk().
class Approach extends Task:
	const REACH := 1.1
	var step := 0   # 0 walk, 1 pull in, 2 talking
	var refresh := 0.0
	func _init() -> void:
		name = "approach"
	func wants(b: Node) -> bool:
		return b.talk_on
	func start(b: Node) -> void:
		super.start(b)
		step = 0 if b._talk_cb.is_valid() else 2
		refresh = 0.0
		b.me.drop_cigarette()
		b.me.set_dance(0)
	func tick(b: Node, dt: float) -> bool:
		if not b.talk_on:
			return true
		if not is_instance_valid(b.talk_to):   # that friend has left
			b.end_talk()
			return true
		var pl: Node3D = b.talk_to
		var d: Vector3 = pl.global_position - b.me.global_position
		var dh := Vector2(d.x, d.z).length()
		match step:
			0:
				if dh <= REACH and absf(d.y) < 1.0:
					b.stop_moving()
					b.me.face(pl.global_position)
					step = 1
				else:
					refresh -= dt
					if refresh <= 0.0 or not b.moving():
						b.go_to(b.crowd.closest(pl.global_position), dh > 4.0)
						refresh = 0.4
			1:
				if not b.may_grab() or run(b, func() -> void: b.me.pull_in(pl)):
					step = 2
					b.answer_talk(true)
			_:
				if not b.me.busy():
					b.me.face(pl.global_position)
		return false
	func stop(b: Node) -> void:
		b.stop_moving()

# A flatmate doing a job from the phone. b.errand (from flatmates.gd, stop keys documented there):
#   {"task", "stops", "i": stop, "goal": Vector3 per stop, "fails": bool, "speed": m/s, "slow": work factor,
#    "pace": work time factor on top (tipsy), "report": Callable(ok), "done": Callable(ok)}
# The state lives in the dictionary, so a hit (stagger) only interrupts it.
class Errand extends Task:
	const NEAR := 0.7
	var step := 0   # 0 walk, 1 wait, 2 work
	var t := 0.0
	var tries := 0
	var was := Vector3.INF   # where they last got to, and s without getting any further
	var jam := 0.0
	func _init() -> void:
		name = "errand"
	func wants(b: Node) -> bool:
		return not b.errand.is_empty()
	func start(b: Node) -> void:
		super.start(b)
		b.me.collision_mask = 1   # squeezes through the crowd, which makes way (avoidance): no jam in a full hallway
		b.agent.avoidance_priority = 1.0
		_walk(b)
	# Nobody on an errand hangs about for minutes: a move that never ended is dropped, a shut door or a jam is passed.
	func _unjam(b: Node, goal: Vector3, dt: float) -> void:
		var at: Vector3 = b.me.global_position
		if was == Vector3.INF or at.distance_to(was) > 0.4:
			was = at
			jam = 0.0
			return
		jam += dt
		if jam < 5.0 or b.me.get("_leaning"):
			return
		jam = 0.0
		if b.me.busy():
			if not str(b.me.get("_action")) in ["knockdown", "lie_down", "sit_up", "sit_wall", "get_on_feet"]:
				b.me.call("_crossfade", 0.3)
				b.me.set("_action", "")
			return
		var d: Vector3 = goal - at
		if Vector2(d.x, d.z).length() < NEAR and absf(d.y) < 0.6:   # there, only fidgeting
			b.stop_moving()
			return
		var way: Vector3 = b.agent.get_next_path_position() - at
		way.y = 0.0
		if way.length() < 0.1:
			return
		var to: Vector3 = b.crowd.closest(at + way.normalized() * 1.2)
		if absf(to.y - at.y) < 0.5 and b.crowd.in_kitchen(to) == b.crowd.in_kitchen(at):   # never through the locked one
			b.me.global_position = to + Vector3(0, 0.03, 0)
			tries = 0
	func _walk(b: Node) -> void:
		step = 0
		tries = 0
		if b.errand.is_empty():
			return
		var e: Dictionary = b.errand
		var stops: Array = e.stops
		e["waiting"] = false
		while int(e.i) < stops.size() and stops[e.i].has("skip") and (stops[e.i].skip as Callable).call():
			e.i = int(e.i) + 1
		if int(e.i) < stops.size():
			b.go_to(e.goal[e.i])
			b.speed = e.speed
	func tick(b: Node, dt: float) -> bool:
		var e: Dictionary = b.errand
		if e.is_empty():
			return true
		var stops: Array = e.stops
		if int(e.i) >= stops.size():   # the rest was skipped
			e.done.call(not e.fails)
			return true
		var goal: Vector3 = e.goal[e.i]
		var stop: Dictionary = stops[e.i]
		if step == 0:
			_unjam(b, goal, dt)
			if b.moving():
				b.speed = e.speed   # may change under way (tipsy)
				return false
			var d: Vector3 = goal - b.me.global_position
			if Vector2(d.x, d.z).length() > NEAR or absf(d.y) > 0.6:
				tries += 1
				if tries > 5:
					e.done.call(false)
					return true
				b.go_to(goal)
				b.speed = e.speed
				return false
			step = 1
			b.me.face(stop.get("face", stop.at))
			return false
		if step == 1:
			if stop.has("wait"):
				var r: int = (stop.wait as Callable).call(dt)
				if not is_same(b.errand, e):
					return true
				e["waiting"] = r == 0
				if r == 0:
					return false
				if r < 0:
					e["quiet"] = r == -2
					e.done.call(false)
					return true
			step = 2
			t = float(stop.secs) * float(e.slow)
			return false
		t -= dt / float(e.get("pace", 1.0))
		b.me.set_talking(true)   # busy hands
		if t > 0.0:
			return false
		b.me.set_talking(false)
		var last := int(e.i) == stops.size() - 1
		if e.task.has("on_stop"):   # the job's own: every stop, the last one too (not the one they botch)
			if not (last and e.fails):
				(e.task.on_stop as Callable).call(e.i)
			if not is_same(b.errand, e):
				return true   # called off from inside on_stop
		var jump: Variant = (stop.do as Callable).call() if stop.has("do") else null
		if not is_same(b.errand, e):
			return true
		if jump != null:
			e.i = int(jump)
			e.t = 0.0
			_walk(b)
			return false
		if stop.get("report", false):
			e.report.call(not e.fails)
		if last:
			e.done.call(not e.fails)
			return true
		e.carry.call(str(stop.get("carry", "")))
		if not (e.task.has("on_stop") or e.task.has("on_done") or e.task.has("plan")):
			b.crowd.get_tree().call_group("jobs", "helper_step", e.task.id, e.i)
		e.i = int(e.i) + 1
		e.t = 0.0
		_walk(b)
		return false
	func stop(b: Node) -> void:
		b.me.set_talking(false)
		b.stop_moving()
		b.me.collision_mask = 1 | b.me.LAYER
		b.agent.avoidance_priority = b.PRIORITY

# Walk to the street end of the driveway and vanish (brain.go_home).
class Leave extends Task:
	var t := 0.0
	var goal := Vector3.ZERO
	var last := Vector3.ZERO
	var check := 0.0
	func _init() -> void:
		name = "leave"
	func wants(_b: Node) -> bool:
		return true
	func start(b: Node) -> void:
		super.start(b)
		t = 0.0
		goal = b.crowd.street_exit()
		last = b.me.global_position
		check = 0.0
		b.me.collision_mask = 1   # everyone squeezes out: no jams on the stairs
	func tick(b: Node, dt: float) -> bool:
		t += dt
		var d: Vector3 = goal - b.me.global_position
		if (Vector2(d.x, d.z).length() < 1.3 and absf(d.y) < 1.0) or t > 100.0:
			if b.log_tasks:
				print("crowd: %s gone %s" % [b.me.name, "stuck at " + str(b.me.global_position.snapped(Vector3.ONE * 0.1)) if t > 100.0 else "home"])
			b.crowd.vanish(b.me)
		elif not b.moving():
			b.go_to(goal)
		check += dt
		if check > 5.0:
			if b.me.global_position.distance_to(last) < 0.5:
				_unstick(b)
			last = b.me.global_position
			check = 0.0
		return false
	# wedged (a corner, behind the DJ table): hop 1 m along the way out, or vanish if there is none
	func _unstick(b: Node) -> void:
		var map: RID = b.me.get_world_3d().navigation_map
		var path := NavigationServer3D.map_get_path(map, b.crowd.closest(b.me.global_position), goal, true)
		for p: Vector3 in path:
			var d: Vector3 = p - b.me.global_position
			if d.length() > 0.3:
				b.me.global_position += d.limit_length(1.0) + Vector3(0, 0.05, 0)
				return
		t = 1000.0

# Stand where walk_to() said (b.post), walking back whenever pushed away. Never finishes by itself.
class Goto extends Task:
	const NEAR := 0.45
	const CLOSE := 0.75   # good enough when somebody stands in the way
	const WALK_MAX := 150.0
	var tries := 0
	func _init() -> void:
		name = "goto"
	func wants(b: Node) -> bool:
		return not b.post.is_empty()
	func start(b: Node) -> void:
		super.start(b)
		tries = 0
		b.agent.target_desired_distance = 0.25   # stop on the spot, not 0.6 m short
		if not b.post.is_empty():
			b.post.t = 0.0
	func tick(b: Node, dt: float) -> bool:
		var p: Dictionary = b.post
		if p.is_empty():
			return true
		var d: Vector3 = p.goal - b.me.global_position
		var there := Vector2(d.x, d.z).length() < (CLOSE if tries >= 2 else NEAR) and absf(d.y) < 0.6
		var cb: Callable = p.cb
		if there:
			b.stop_moving()
			tries = 0
			p.failed = false
			p.t = 0.0
			if p.face != Vector3.INF and not b.me.busy():
				b.me.face(p.face)
			if cb.is_valid():
				p.cb = Callable()
				cb.call(true)   # may give a new order
			return false
		if p.failed:
			return false
		p.t = float(p.t) + dt
		if not b.moving():
			tries += 1
			if tries > 6 or float(p.t) > WALK_MAX:
				p.failed = true
				if cb.is_valid():
					p.cb = Callable()
					cb.call(false)
				return false
			b.go_to(p.goal)
		elif float(p.t) > WALK_MAX:
			b.stop_moving()
			tries = 6
		return false
	func stop(b: Node) -> void:
		b.agent.target_desired_distance = 0.6
		b.stop_moving()

# Walk to the window crowd.gd picked (b.window) and open it.
class OpenWindow extends Task:
	var t := 0.0
	func _init() -> void:
		name = "window"
	func wants(b: Node) -> bool:
		return b.window != null
	func start(b: Node) -> void:
		super.start(b)
		t = 0.0
		b.go_to(b.window_stand)
	func tick(b: Node, dt: float) -> bool:
		t += dt
		if b.window == null:
			return true
		if b.moving() and t < 100.0:
			return false
		var d: Vector3 = b.window_stand - b.me.global_position
		if Vector2(d.x, d.z).length() < 1.2 and absf(d.y) < 0.8:
			b.me.face(b.window.global_position)
			var jobs: Node = b.get_tree().get_first_node_in_group("jobs")
			if jobs == null or not jobs.active.has("calm"):   # not while the house is being calmed down
				b.window.set_open(true)
		b.window = null
		return true
	func stop(b: Node) -> void:
		b.stop_moving()
		b.window = null   # interrupted: forget it

static func make(n: String) -> Task:
	match n:
		"wander":
			return Wander.new()
		"drink":
			return Drink.new()
		"dispose":
			return Dispose.new()
		"smoke":
			return Smoke.new()
		"smoke_in":
			return SmokeInside.new()
		"dance":
			return Dance.new()
		"chat":
			return Chat.new()
		"pee":
			return Pee.new()
		"stagger":
			return Stagger.new()
		"approach":
			return Approach.new()
		"errand":
			return Errand.new()
		"leave":
			return Leave.new()
		"goto":
			return Goto.new()
		"window":
			return OpenWindow.new()
	return Task.new()
