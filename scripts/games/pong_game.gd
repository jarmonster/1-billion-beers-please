# Beer pong: seat 0 (+x end) shoots at Cup0..9, seat 1 (-x end) at Cup10..19. Two balls a turn, thrown one after the
# other; both in = balls back (the same side throws two again), else the other side's turn. A sunk cup disappears at
# once, the defender drinks the turn's cups when the turn ends; the first to clear all 10 wins.
# `streak` counts a side's sunk throws in a row, across turns: fire.gd's HEAT makes each step harder.
extends "res://scripts/games/table_game.gd"

const Fire = preload("res://scripts/games/fire.gd")

const NPC_SKILL := 0.45
const NPC_RUN := [1.0, 1.0, 0.5, 0.2]   # ... times this after 0, 1, 2, 3+ sunk in a row: no endless runs
const HARD := 4             # so many in a row and the rival gets sour (danger)
const CLOSE := 0.1          # m from the cup: a miss worth some shit talk
const PAUSE := 0.8          # breather before the other side throws
const SECOND_PAUSE := 0.3   # between the two balls
const BACK_PAUSE := 1.0     # "BALLS BACK!" sinks in
const SIP := 1.45           # player.drink_anim has no busy flag: this long per cup
const WIN_PAUSE := 4.0      # NPC match: before the next one starts
const TRICK_FROM := 6       # sunk in a row: the player's throws become trick shots (looks and timing only)
const FADE_FLIGHT := 0.45   # s in the air
const LOB_FLIGHT := 1.25    # (player.gd TRICKS times its camera to this)
const LOB_MAX := 2.65       # m above the floor: the arc's top under a full storey
const TRICK_WORDS := {"fade": ["FADEAWAY!", "FROM DOWNTOWN!"], "lob": ["LOB CITY!", "FROM DOWNTOWN!"]}

var turn := 0
var balls_left := 2
var streak: Array[int] = [0, 0]
var ready_to_throw := false   # the throw of `turn` may start (or is under way)
var _hits := 0                # sunk with the current two balls
var _owed := 0                # cups the defender drinks when the turn ends
var _sips := 0                # cups still in front of the player
var _sip_t := 0.0
var _new_turn := true
var _awaiting := false        # that throw is on its way; a ball of an abandoned match is ignored
var _over := false
var _played := false
var _wait := 0.0
var _stuck := 0.0
var _spares: Array = []       # per seat: the two balls lying by its edge
var trick := ""               # the player's trick shot under way: "fade", "lob" or ""
var _last_trick := ""

func _seats() -> Array:
	var x := size.x / 2 + 0.45
	return [[Vector3(x, 0, 0), Vector3(-0.5, 0, 0)], [Vector3(-x, 0, 0), Vector3(0.5, 0, 0)]]

func targets(seat: int) -> Array:
	var out: Array = []
	for i in 10:
		var c: Node3D = table.get_node("Cup%d" % (i + seat * 10))
		if c.visible:
			out.append(c)
	return out

func _begin() -> void:
	npc_skill = NPC_SKILL
	for i in 20:
		(table.get_node("Cup%d" % i) as Node3D).visible = true
	if _spares.is_empty():
		_make_spares()
	turn = HUMAN_SEAT
	balls_left = 2
	streak = [0, 0]
	ready_to_throw = false
	_hits = 0
	_owed = 0
	_sips = 0
	_sip_t = 0.0
	_new_turn = true
	_awaiting = false
	_over = false
	_played = false
	_wait = 1.0
	_stuck = 0.0
	trick = ""
	_last_trick = ""
	_show_spares()

func _make_spares() -> void:
	for seat in 2:
		var side := 1.0 if seat == 0 else -1.0
		var pair: Array = []
		for i in 2:
			var b: Node3D = Ball.new()
			add_child(b)
			b.global_position = table.to_global(Vector3(side * (size.x / 2 - 0.1), size.y + Ball.R, side * (0.27 + 0.055 * i)))
			pair.append(b)
		_spares.append(pair)

func _show_spares() -> void:
	var lying := balls_left - (1 if ready_to_throw else 0)   # one is in the hand
	for seat in _spares.size():
		for i in 2:
			(_spares[seat][i] as Node3D).visible = not _over and seat == turn and i < lying

func _tick(dt: float) -> void:
	_show_spares()
	_sip_t -= dt
	if _sips > 0 and _sip_t <= 0.0:
		_sips -= 1
		_sip_t = SIP
		drink(HUMAN_SEAT)
	if _over:
		if not human:
			_wait -= dt
			if _wait <= 0.0:
				restart()
		return
	if _awaiting:
		# a throw animation that got interrupted never releases the ball: drop it and throw again
		_stuck = _stuck + dt if _pending[turn] != null and not npcs[turn].busy() else 0.0
		if _stuck > 1.0:
			_pending[turn] = null
			_awaiting = false
		return
	if not ready_to_throw:
		# a new turn waits for the drinking to end, the second ball only for the thrower's arm
		if not idle(turn) or (_new_turn and (not idle(1 - turn) or _sips > 0 or _sip_t > 0.0)):
			return
		_wait -= dt
		if _wait > 0.0:
			return
		ready_to_throw = true
		if is_human(turn) and _played and _new_turn:   # not over the rules text of the first throw
			message.emit("Your turn")
		_new_turn = false
	if not is_human(turn) and not throwing(turn):
		npc_throw(turn)
		_awaiting = throwing(turn)

func human_throw(point: Vector3) -> void:
	if not human or _over or turn != HUMAN_SEAT or not ready_to_throw or throwing(HUMAN_SEAT):
		return
	trick = ""
	if _player != null and streak[HUMAN_SEAT] >= TRICK_FROM:
		trick = "lob" if _last_trick == "fade" else "fade"   # in turns, now and then the same again
		if _last_trick != "" and rng.randf() < 0.25:
			trick = _last_trick
		_last_trick = trick
		_player.trick_next = trick
	super.human_throw(point)
	_awaiting = true

# The highest a lob from `a` to `b` may go: under whatever is overhead (attic slopes), never through a ceiling.
func _apex(a: Vector3, b: Vector3) -> float:
	var ground := table.global_position.y
	var top := ground + LOB_MAX
	var space := get_world_3d().direct_space_state
	for i in 5:
		var p := a.lerp(b, i / 4.0)
		p.y = ground + 1.0
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p, Vector3(p.x, ground + LOB_MAX + 0.2, p.z), 1))
		if not hit.is_empty():
			top = minf(top, (hit.position as Vector3).y - 0.15)
	return top

func _npc_form(seat: int) -> float:
	return NPC_RUN[mini(streak[seat], NPC_RUN.size() - 1)]

# A hot ball drags flames: full size for the player, small ones for an NPC from 3 in a row.
func _launched(seat: int, ball: Node3D) -> void:
	if is_human(seat) and trick == "fade":
		ball.retarget(FADE_FLIGHT)
		ball.backspin()
	elif is_human(seat) and trick == "lob":
		ball.retarget(LOB_FLIGHT, _apex(ball._legs[0][0], ball._legs[-1][3]))
	var k: float = Fire.heat(streak[seat])[3]
	if not is_human(seat):
		k = 0.5 if streak[seat] >= 3 else 0.0
	if k <= 0.0:
		return
	var f: Node3D = Fire.new()
	f.size = k
	f.trail = true
	ball.add_child(f)
	ball.landed.connect(func(_p: Vector3) -> void: f.queue_free())

func _drink(seat: int, cups: int) -> void:
	if is_human(seat):
		_sips += cups
	else:
		for i in cups:
			drink(seat)

func _resolved(seat: int, cup: Node3D) -> void:
	if not _awaiting or seat != turn:
		return
	_awaiting = false
	ready_to_throw = false
	_played = true
	balls_left -= 1
	var other := 1 - seat
	if cup != null:
		_hits += 1
		_owed += 1
		streak[seat] += 1
		if is_human(seat) and streak[seat] >= 2:
			Fire.sparks(self, cup.global_position + Vector3(0, Games.CUP_H, 0), Fire.heat(streak[seat])[3])
		cup_to_seat(cup, other)
		cup.visible = false
	else:
		if is_human(seat) and streak[seat] >= 2:
			Fire.smoke(self, table.to_global(Vector3(-0.3, size.y + 0.05, 0)))
		streak[seat] = 0
	var won := cup != null and targets(seat).is_empty()
	var back := not won and balls_left == 0 and _hits == 2
	if cup != null and is_human(seat):
		cheer(won or back or streak[seat] >= 3)
		var party := get_tree().get_first_node_in_group("party")
		if party != null and streak[seat] >= 2:
			party.event("combo")
			if streak[seat] >= HARD:
				party.event("combo_hard")
		if streak[seat] >= 3:
			voice("combo")
	elif cup != null:   # one of the player's cups
		voice("moan")
	elif not is_human(seat) and near_miss < CLOSE:   # they only just missed
		voice("shit_talk")
	if human:
		var sunk := "SUNK!"
		if is_human(seat) and trick != "":
			var words: Array = TRICK_WORDS[trick]
			sunk = words[rng.randi() % words.size()]
		message.emit("BALLS BACK!" if back else (sunk if cup != null else "MISS"))
	if is_human(seat):
		trick = ""
	if won:
		_over = true
		_wait = WIN_PAUSE
		_drink(other, _owed)
		_show_spares()
		if human:
			game_over.emit(seat == HUMAN_SEAT)
		else:
			npcs[seat].cheers()
		return
	if balls_left > 0:
		_wait = SECOND_PAUSE
		return
	_hits = 0
	balls_left = 2
	if back:
		_wait = BACK_PAUSE
		return
	_drink(other, _owed)
	_owed = 0
	turn = other
	_new_turn = true
	_wait = PAUSE
