# Rage cage, "real race": 6 seats, two stacks starting at opposite seats, both bouncing at once. Sink your cup and the
# stack moves to your left (seat i + 1, clockwise from above). If that seat still has its stack, you stack them: they
# drink, take a new middle cup (a Cup<i> of the table is hidden) and the merged stack moves on. Sunk at the first try, the
# stack goes to the seat right of the other stack instead (straight onto their heels). Cups land on a slightly random
# (gaussian) place in front of a seat, so every cup has to be aimed at anew. The round ends when a new
# middle cup is needed and none is left. Nobody wins or loses: the player gets fun for every second of playing (from the
# first throw on, party.gd CAGE_FUN), aura for close calls, and drunk from being stacked.
# The player as the victim gets a last chance: the neighbour's stack takes STACK_T to arrive, and sinking before it lands
# is a close call (nothing is booked, both stacks just move on).
extends "res://scripts/games/table_game.gd"

const Prop = preload("res://scripts/props/prop.gd")
const SEATS := 6
const MIDDLE := 12
const STEP := 0.022          # height added per nested cup in a stack
const MOVE_T := 0.45         # s a cup takes to travel to the next seat
const STACK_T := 0.9         # s the neighbour's stack takes to reach the player's cup: the close-call window
const SPREAD := Vector2(0.13, 0.035)     # sigma (m) of a cup's place: along the table edge, toward the middle
const SPREAD_MAX := Vector2(0.3, 0.06)
const HUMAN_DRINK := 1.8     # the player's rig gives no "done" signal
const GRACE := 0.7           # co-op: a friend's victim cup waits this much longer for their throw to arrive

var stacked: Array[int] = []   # times each seat got stacked
var _at: Array = []            # per seat: its stack Node3D or null. Origin = base of the top cup
var _tries: Array[int] = []    # per seat: throws at the cup in front of it
var _wait: Array[float] = []   # per seat: idle time left before its NPC throws
var _incoming: Node3D = null   # the stack on its way onto the player's cup (in no seat of _at until it lands)
var played: bool:              # this computer's player has thrown in this round
	get: return _played[mine] or (replica and _sent > _sent_from)
var fun_got: float:            # ... and the fun that gave so far
	get: return _fun[mine]
var _played: Array = []        # per seat
var _fun: Array = []
var _sent_from := 0
var _victim := -1              # the seat _incoming is for
var _inc_left := 0.0           # s until it lands
var _claimed := false          # a friend got away on their own screen: it waits for their ball
var _copies := {}              # replica: host's stack id -> node
var _over := false
var _pause := 0.0
var _drinking: Array = []      # per seat, players only

func _init() -> void:
	needs_bounce = true
	npc_skill = 0.65

func _seats() -> Array:
	var x := size.x / 2 + 0.35
	var z := size.z / 2 + 0.35
	return [
		[Vector3(0, 0, z), Vector3.ZERO],   # the player: middle of the long side
		[Vector3(-x, 0, 0), Vector3.ZERO],
		[Vector3(-0.8, 0, -z), Vector3(-0.8, 0, 0)],
		[Vector3(0, 0, -z), Vector3.ZERO],
		[Vector3(0.8, 0, -z), Vector3(0.8, 0, 0)],
		[Vector3(x, 0, 0), Vector3.ZERO],
	]

# Table-local base position of the stack in front of a seat.
func _spot(seat: int) -> Vector3:
	var x := size.x / 2 - 0.16
	var z := size.z / 2 - 0.14
	var spots: Array[Vector3] = [Vector3(0, 0, z), Vector3(-x, 0, 0), Vector3(-0.8, 0, -z), Vector3(0, 0, -z),
		Vector3(0.8, 0, -z), Vector3(x, 0, 0)]
	return spots[seat] + Vector3(0, size.y, 0)

func targets(seat: int) -> Array:
	return [] if _at[seat] == null or _moving(_at[seat]) else [_at[seat]]

func _moving(s: Node3D) -> bool:
	return bool(s.get_meta("moving", false))

func can_human_throw() -> bool:
	if replica and _victim == mine and _inc_left <= 0.0:   # it has landed on this screen
		return false
	return _can(mine)

func _can(seat: int) -> bool:
	return not _over and not targets(seat).is_empty() and _drinking[seat] <= 0.0

# Seats players take: opposite first, then the two ends.
func seat_order() -> Array:
	return [HUMAN_SEAT, 3, 1, 5]

# Joining never stops a round that somebody is playing; an NPC gets up and the player takes over their cup.
func _joined(seat: int, first: bool) -> void:
	if first or _over:
		restart()
		return
	stacked[seat] = 0
	_played[seat] = false
	_fun[seat] = 0.0
	_drinking[seat] = 0.0

func _left(seat: int) -> void:
	# got up before the first throw: the stacks of that time cost nothing (rage_cage.gd does it for the local player)
	var party := get_tree().get_first_node_in_group("party")
	if party != null and _remote(seat) and not _played[seat] and is_instance_valid(people[seat]):
		var st := Net.state(people[seat])
		st.aura = minf(st.aura + party.AURA_LOSS.stacked * stacked[seat], 100.0)
	_drinking[seat] = 0.0
	_wait[seat] = rng.randf_range(0.6, 1.2)
	# got up with a stack on the way while others play on: it lands now, on the NPC (alone, the round restarts anyway)
	if _incoming != null and seat == _victim and people.size() > 1:
		people.erase(seat)
		_claimed = false
		_land()

# A friend's aim is judged on their screen; here only that the cup really is about there.
func _hit_cup(seat: int, point: Vector3) -> Node3D:
	if not _remote(seat):
		return cup_at(seat, point)
	var s: Node3D = _at[seat]
	if s == null:
		return null
	var to: Vector3 = s.get_meta("to", s.global_position)
	return s if Vector2(to.x - point.x, to.z - point.z).length() <= CUP_CATCH + 0.02 else null

func _still_there(seat: int, cup: Node3D) -> bool:
	return _at[seat] == cup

func _may_throw(seat: int) -> bool:
	return not _over and _at[seat] != null

# claim: -1 = they saw nothing coming, 1 = their ball beats it, 0 = too late.
func _remote_throw(seat: int, _trick_: String, claim: int) -> void:
	if _incoming != null and seat == _victim and claim != 0:
		_claimed = true

func _claim(seat: int, ball: Node3D) -> int:
	if _victim != seat:
		return -1
	var secs := 0.0
	for leg: Array in ball._legs:
		secs += float(leg[2])
	return 1 if _inc_left > secs else 0

func _local_thrown() -> void:
	_played[mine] = true

func _state() -> Array:
	var stacks := []
	for c: Node in get_children():
		if c.has_meta("count") and not c.is_queued_for_deletion():
			var s := c as Node3D
			var moving := _moving(s)
			stacks.append([s.get_instance_id(), int(s.get_meta("count")), s.global_position.snapped(Vector3.ONE * 0.005), _at.find(s), moving or s == _incoming])
	return [stacks, stacked.duplicate(), _drinking.map(func(d: float) -> bool: return d > 0.0), _played.duplicate(),
		_fun.map(func(f: float) -> float: return snappedf(f, 0.1)), _over, _victim if _incoming != null else -1,
		snappedf(maxf(_inc_left, 0.0), 0.05)]

func _set_state(a: Array) -> void:
	var here := {}
	_at.fill(null)
	for d: Array in a[0]:
		var id: int = d[0]
		var s: Node3D = _copies.get(id)
		if s == null:
			s = Node3D.new()
			add_child(s)
			s.global_position = d[2]
			_copies[id] = s
		if int(s.get_meta("count", 0)) != int(d[1]):
			_set_count(s, d[1])
		s.set_meta("to", d[2])
		s.set_meta("moving", d[4])
		here[s] = true
		if int(d[3]) >= 0:
			_at[d[3]] = s
	for c: Node in get_children():
		if c.has_meta("count") and not here.has(c):
			_copies.erase(_copies.find_key(c))
			c.queue_free()
	stacked.assign(a[1])
	for i in SEATS:
		_drinking[i] = HUMAN_DRINK if a[2][i] else 0.0
	_played = a[3]
	_fun = a[4]
	_over = a[5]
	if int(a[6]) != _victim or float(a[7]) < _inc_left:
		_inc_left = a[7]
	_victim = a[6]

func take_seat(player: Node, cam: Camera3D) -> int:
	var seat: int = await super.take_seat(player, cam)
	_sent_from = _sent
	return seat

func _view(dt: float) -> void:
	_inc_left -= dt
	for c: Node in get_children():
		if c.has_meta("count"):
			var s := c as Node3D
			s.global_position = s.global_position.lerp(s.get_meta("to"), 1.0 - exp(-25.0 * dt))

func middle_left() -> int:
	var n := 0
	for i in MIDDLE:
		var c := _middle_cup(i)
		if c != null and c.visible:
			n += 1
	return n

func _middle_cup(i: int) -> Node3D:
	return table.get_node_or_null("Cup%d" % i) as Node3D

func _begin() -> void:
	# balls of the previous match must not land in this one
	for c: Node in get_children():
		if c.get_script() == Ball or c.has_meta("ghost"):
			c.free()
	for n: Variant in _at:
		if n != null:
			remove_child(n)
			(n as Node).queue_free()
	if _incoming != null:
		remove_child(_incoming)
		_incoming.queue_free()
		_incoming = null
	for i in MIDDLE:
		var c := _middle_cup(i)
		if c != null:
			c.visible = true
	_over = false
	_played = []
	_fun = []
	_drinking = []
	_victim = -1
	_claimed = false
	_at = []
	_wait = []
	stacked = []
	_tries = []
	for i in SEATS:
		_flying[i] = 0
		_at.append(null)
		_wait.append(rng.randf_range(0.8, 1.6))
		stacked.append(0)
		_tries.append(0)
		_played.append(false)
		_fun.append(0.0)
		_drinking.append(0.0)
	for seat: int in [0, 3]:
		var s := Node3D.new()
		s.name = "Stack%d" % seat
		add_child(s)
		_set_count(s, 1)
		_place(s, seat, 0.0, 0, true)

# A stack of n nested cups; the origin stays on the top one (that is what gets aimed at).
func _set_count(s: Node3D, n: int) -> void:
	for c: Node in s.get_children():
		s.remove_child(c)
		c.queue_free()
	var cm := CylinderMesh.new()
	cm.bottom_radius = Games.CUP_R_BOT
	cm.top_radius = Games.CUP_R_TOP
	cm.height = Games.CUP_H
	cm.radial_segments = 8
	cm.rings = 1
	for k in n:
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = Prop.mat("ceramic", Color(0.9, 0.08, 0.08))
		mi.position.y = Games.CUP_H / 2 - k * STEP
		s.add_child(mi)
	s.set_meta("count", n)

# Hands stack s to a seat: after `delay` it hops over the table to a random place in front of it (no target until then).
# grow > 0: it takes that many cups of the stack that just landed on it along.
func _place(s: Node3D, seat: int, delay := 0.0, grow := 0, instant := false) -> void:
	_at[seat] = s
	_tries[seat] = 0
	_wait[seat] = rng.randf_range(0.1, 0.4)
	var total := int(s.get_meta("count")) + grow
	var off := Vector2(clampf(rng.randfn(0.0, SPREAD.x), -SPREAD_MAX.x, SPREAD_MAX.x), clampf(rng.randfn(0.0, SPREAD.y), -SPREAD_MAX.y, SPREAD_MAX.y))
	if seat == 1 or seat == 5:   # the short ends: the edge runs along z
		off = Vector2(off.y, off.x)
	var to := table.to_global(_spot(seat) + Vector3(off.x, (total - 1) * STEP, off.y))
	s.set_meta("to", to)
	if instant:
		s.global_position = to
		return
	s.set_meta("moving", true)
	if s.has_meta("tw"):
		(s.get_meta("tw") as Tween).kill()
	var tw := s.create_tween()
	s.set_meta("tw", tw)
	if delay > 0.0:
		tw.tween_interval(delay)
	if grow > 0:
		tw.tween_callback(func() -> void:
			_set_count(s, total)
			s.global_position.y += grow * STEP)
	_hop(tw, s, to)
	tw.tween_callback(func() -> void: s.set_meta("moving", false))

func _hop(tw: Tween, s: Node3D, to: Vector3) -> void:
	var from: Array[Vector3] = [Vector3.ZERO]
	tw.tween_callback(func() -> void: from[0] = s.global_position)
	tw.tween_method(func(u: float) -> void:
		s.global_position = from[0].lerp(to, u) + Vector3(0, (0.08 + 0.12 * from[0].distance_to(to)) * sin(PI * u), 0),
		0.0, 1.0, MOVE_T).set_trans(Tween.TRANS_SINE)

func _tick(dt: float) -> void:
	for i in SEATS:
		_drinking[i] -= dt
	_inc_left -= dt
	if _over:
		if not human:
			_pause -= dt
			if _pause <= 0.0:
				restart()
		return
	var party := get_tree().get_first_node_in_group("party")
	if party != null:   # fun once for the party, however many play
		var got := -1.0
		for s: int in people:
			if _played[s]:
				if got < 0.0:
					got = Net.as_player(people[s], party.play_fun.bind(dt))
				_fun[s] += got
	for i in SEATS:
		if is_human(i) or _at[i] == null or not idle(i):
			continue
		_wait[i] -= dt
		if _wait[i] <= 0.0:
			npc_throw(i)

func _launched(seat: int, _ball: Node3D) -> void:
	if is_human(seat) and not replica:
		_played[seat] = true

func _resolved(seat: int, cup: Node3D) -> void:
	if _over:
		return
	# a friend's ball while something comes over: their screen says who was first
	if _incoming != null and seat == _victim and _remote(seat) and (cup != null) != _claimed:
		_claimed = false
		_land()
		return
	_wait[seat] = rng.randf_range(0.1, 0.4)
	_tries[seat] += 1
	if cup == null:
		if is_human(seat) and _can(seat):
			say(seat, "MISS")
		return
	var next := (seat + 1) % SEATS
	var close := is_human(seat) and _incoming != null and seat == _victim
	if is_human(seat):   # always for a first try, for stacking them and for a close call
		_cheer(seat, _tries[seat] == 1 or _at[next] != null or close)
	var mine_: Node3D = _at[seat]
	_at[seat] = null
	if _at[next] == null:
		var first := _tries[seat] == 1
		if first:   # first try: to the right of the other stack (in a close call: the one arriving at the player)
			for i in SEATS:
				if _at[i] != null or (close and i == _victim):
					next = (i - 1 + SEATS) % SEATS
					break
		_place(mine_, next)
		if close:
			_close_call()
		else:
			if is_human(seat):
				say(seat, "FIRST TRY!" if first else "SUNK!")
			if is_human(next):
				say(next, "YOUR CUP!")
	elif is_human(next):
		if is_human(seat):
			say(seat, "SUNK!")
		_send_over(mine_, next)
	else:
		if is_human(seat):
			say(seat, "YOU STACKED THEM!")
		_stack(next, mine_)

# The neighbour's stack travels onto the player's cup, which stays a target until it lands.
func _send_over(s: Node3D, victim: int) -> void:
	_incoming = s
	_victim = victim
	_inc_left = STACK_T
	_claimed = false
	say(victim, "THEY'RE STACKING YOU!")
	var theirs: Node3D = _at[victim]
	var from := s.global_position
	var up := Vector3(0, int(s.get_meta("count")) * STEP, 0)
	var tw := s.create_tween()
	s.set_meta("tw", tw)
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)   # the same clock as the ball
	tw.tween_method(func(u: float) -> void:
		s.global_position = from.lerp((theirs.get_meta("to", theirs.global_position) as Vector3) + up, u) + Vector3(0, 0.3 * sin(PI * u), 0),
		0.0, 1.0, STACK_T).set_trans(Tween.TRANS_SINE)
	if _remote(victim):
		tw.tween_interval(GRACE)
	tw.tween_callback(func() -> void:
		if not _over and not _claimed:
			_land())

func _land() -> void:
	var s := _incoming
	if s == null:
		return
	_incoming = null
	if s.has_meta("tw"):
		(s.get_meta("tw") as Tween).kill()
	var victim := _victim
	_victim = -1
	_stack(victim, s, true)

# The player got away: what was coming over is simply the player's next cup.
func _close_call() -> void:
	var s := _incoming
	var seat := _victim
	_incoming = null
	_victim = -1
	_claimed = false
	_place(s, seat)   # also ends the flight onto the old cup
	say(seat, "CLOSE CALL!")
	_voice(seat, "shit_talk")
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		party.event("close_call", _body(seat))
	var gen := _gen
	s.create_tween().tween_callback(func() -> void:   # dies with the stack (restart, leaving)
		if gen == _gen and not _over and _at[seat] == s:
			say(seat, "YOUR CUP!")).set_delay(1.0)

# `mine` lands on the stack of seat `next`: they drink and start over with a middle cup, both stacks move on as one.
# landed: `mine` is already on top of theirs, otherwise a ghost of it still flies over.
func _stack(next: int, mine: Node3D, landed := false) -> void:
	var theirs: Node3D = _at[next]
	stacked[next] += 1
	if is_human((next + SEATS - 1) % SEATS):   # who sent it
		load("res://scripts/acts/trophies.gd").note("stack", _body((next + SEATS - 1) % SEATS), hash([get_instance_id(), _gen]))
	_queue[next] = (_queue[next] as Array).filter(func(a: Array) -> bool: return a[0] != "throw")
	drink(next)
	if is_human(next):
		_drinking[next] = HUMAN_DRINK
		say(next, "STACKED! DRINK")
		_voice(next, "moan")
		var party := get_tree().get_first_node_in_group("party")
		if party != null:
			party.event("stacked", _body(next))
	var fresh: Node3D = null
	for i in MIDDLE:
		var c := _middle_cup(i)
		if c != null and c.visible:
			fresh = c
			break
	if fresh == null:
		_at[(next - 1 + SEATS) % SEATS] = mine
		_finish()
		return
	fresh.visible = false
	# the node `next` may still have a ball flying at is the one that leaves
	var n := int(mine.get_meta("count"))
	var delay := 0.0
	if not landed:
		delay = MOVE_T
		var ghost := Node3D.new()   # my stack lands on theirs ...
		ghost.set_meta("ghost", true)
		add_child(ghost)
		_set_count(ghost, n)
		ghost.global_position = mine.global_position
		var tw := ghost.create_tween()
		_hop(tw, ghost, theirs.global_position + Vector3(0, n * STEP, 0))
		tw.tween_callback(ghost.queue_free)
	_set_count(mine, 1)   # ... they get a new cup from the middle ...
	mine.global_position = fresh.global_position
	_place(mine, next, delay)
	var on := (next + 1) % SEATS   # ... and both stacks move on as one
	_place(theirs, on, delay, n)
	if is_human(on):
		say(on, "YOUR CUP!")

func _finish() -> void:
	_over = true
	_pause = 4.0
	if human:
		_game_is_over(-1)
