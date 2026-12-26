# Base of the party table games (pong_game.gd, cage_game.gd): one node per placed table, running in the real world.
# NPCs (full Characters, group "table_players") play all the time; join() puts the player on HUMAN_SEAT and that
# seat's NPC steps aside, leave() gives the seat back.
#
# Co-op: the host runs the one real game; up to seat_order().size() players hold seats (`people`). The others have a copy of the
# node (`replica`, made through the mirror: share() / net_make()): no NPCs, no rules, only what the host pushes (_state /
# _set_state: cups, turn, stacks) and tells (events: balls, messages, sounds). A friend's aim and timing are judged on their
# own computer, their ball flies there at once; the host gets where it went (net_throw) and books it.
# A subclass overrides:
#   _seats() -> Array                 table-local [Vector3 floor position, Vector3 look-at point] per seat
#   targets(seat) -> Array[Node3D]    the cups `seat` may hit now (origin = base centre, Games.CUP_H high)
#   _begin()                          (re)start a match: reset cups and state. Called by setup() and restart()
#   _tick(dt)                         turn logic: call npc_throw(seat) when an NPC should throw
#   _resolved(seat, cup)              a throw of `seat` ended: cup = the Node3D it sank in, or null (miss)
#   _launched(seat, ball)             a ball just left the seat (effects)
#   _npc_form(seat) -> float          factor on npc_skill
#   seat_order()                      the seats players take, the first one first
#   _joined(seat, first) / _left(seat)   a player sat down / gets up (host)
#   _may_throw(seat) / _hit_cup(seat, point) / _remote_throw(seat, trick, claim) / _claim(seat, ball)   a friend's throw
#   _state() -> Array / _set_state(a) / _view(dt) / _local_thrown()   what the copy shows
#   needs_bounce                      rage cage: throws bounce on the table first
# The subclass emits game_over(human_won) when a match ends while the player is in (rage cage: always true), and restarts NPC matches itself.
extends Node3D

const Sfx = preload("res://scripts/sfx.gd")

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Ball = preload("res://scripts/games/ball.gd")
const Games = preload("res://scripts/props/games.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const CUP_CATCH := 0.045   # a throw landing this close to a cup's centre sinks
const HUMAN_SEAT := 0
const RIVAL_SEAT := 1      # beer pong: opposite the player; rage cage: the neighbour
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Zone = preload("res://scripts/games/zone.gd")
const Fire = preload("res://scripts/games/fire.gd")
const SCRIPTS := {"beer_pong": "res://scripts/games/pong_game.gd", "rage_cage": "res://scripts/games/cage_game.gd"}
const NET_JOB := "beer_pong_job"   # the module that hears a friend, for both games
const PUSH := 0.05                 # s between two states for the copies

signal game_over(human_won: bool)
signal message(text: String)   # shown by the minigame HUD while the player is in

var table: Node3D
var size := Vector3(2.4, 0.76, 1.2)
var needs_bounce := false
var npc_skill := 0.35          # chance that an NPC throw goes in
var seats: Array = []          # [world floor position, world look-at]
var npcs: Array = []           # Character per seat
var human: bool:               # a player sits at the table
	get: return not (_owners if replica else people).is_empty()
var people := {}               # host: seat -> the player's body (null in the test menu)
var mine := HUMAN_SEAT         # the seat of this computer's player
var replica := false           # a client's copy
var key := ""                  # co-op: the name the copies listen to
var _owners := {}              # replica: seat -> peer id
var _counts := {}              # seat -> throws of a friend that reached the host
var _sent := 0                 # replica: ... and how many this computer has made
var _hthrow: Array = []        # replica: the host says this seat is throwing
var _data := {}                # replica: from net_make
var _seq := 0
var _push_t := 0.0
var _late := 0.0               # replica: s the own throw has been in the arm
var rng := RandomNumberGenerator.new()

var _cam: Camera3D
var _queue: Array = []         # per seat: Array of [action, args...] waiting for the rig to be free
var _pending: Array = []       # per seat: target of the throw being animated, or null
var _flying: Array = []        # per seat: balls in the air
var _gen := 0                  # match number
var _home: Array = []          # per seat: where its NPC should stand
var _regular := {}             # RIVAL_SEAT's own look while a challenger() stands there
var _yes: Node = null          # the player's cheer that is playing
var _said: Node = null         # voice()
var near_miss := INF           # m from the last missed throw to the nearest cup it could have sunk in
var _sunk := 0                 # cheer() calls

# Call once this node and `table_` are in the tree. parent space = world.
func setup(table_: Node3D) -> void:
	table = table_
	rng.randomize()
	size = Catalog.items()[table.get_meta("type")].size
	for s: Array in _seats():
		var p: Vector3 = table.global_transform * (s[0] as Vector3)
		seats.append([p, table.global_transform * (s[1] as Vector3)])
		_queue.append([])
		_pending.append(null)
		_flying.append(0)
		_hthrow.append(false)
		_home.append(p)
		if replica:
			continue
		var c: CharacterBody3D = Character.new()
		c.setup(Templates.random_guest(rng))
		c.name = "Player%d" % npcs.size()
		c.add_to_group("table_players")
		add_child(c)
		c.global_position = p + Vector3(0, 0.05, 0)
		c.face(seats[-1][1])
		c.ball_released.connect(_released.bind(npcs.size()))
		npcs.append(c)
	_begin()
	if replica:
		Net.mirror.thing(key + "s", self)
		Net.mirror.thing(key + "e", self)

func restart() -> void:
	_gen += 1   # balls still in the air belong to the old match: they no longer count
	for i in seats.size():
		_flying[i] = 0
		_queue[i].clear()
		_pending[i] = null
	_begin()

# A guest who challenged the player takes RIVAL_SEAT: its NPC is rebuilt with `template`; {} brings the old one back.
func challenger(template: Dictionary) -> void:
	if template.is_empty():
		if _regular.is_empty():
			return
		template = _regular
		_regular = {}
	elif _regular.is_empty():
		_regular = npcs[RIVAL_SEAT].template
	var old: CharacterBody3D = npcs[RIVAL_SEAT]
	var c: CharacterBody3D = Character.new()
	c.setup(template)
	var nm := old.name
	old.name = "Gone"
	c.name = nm
	c.add_to_group("table_players")
	add_child(c)
	c.global_transform = old.global_transform
	c.ball_released.connect(_released.bind(RIVAL_SEAT))
	for h: Node in old.get_children():   # the job's "join the table" hotspot
		if h.get_script() == Hotspot:
			old.remove_child(h)
			c.add_child(h)
	npcs[RIVAL_SEAT] = c
	if _pending[RIVAL_SEAT] != null:   # the old rig was mid-throw: throw again
		(_queue[RIVAL_SEAT] as Array).push_front(["throw", _pending[RIVAL_SEAT]])
		_pending[RIVAL_SEAT] = null
	old.remove_from_group("table_players")
	old.remove_from_group("characters")
	remove_child(old)
	old.queue_free()

# ---------- overridden ----------

func _joined(_seat: int, _first: bool) -> void:
	restart()

func _left(_seat: int) -> void:
	pass

func _may_throw(_seat: int) -> bool:
	return true

func _hit_cup(seat: int, point: Vector3) -> Node3D:
	return cup_at(seat, point)

func _still_there(seat: int, cup: Node3D) -> bool:
	return targets(seat).has(cup)

func _remote_throw(_seat: int, _trick_: String, _claim_: int) -> void:
	pass

func _claim(_seat: int, _ball: Node3D) -> int:
	return -1

func _trick_name() -> String:
	return ""

func _set_trick(_name_: String) -> void:
	pass

func _local_thrown() -> void:
	pass

func _state() -> Array:
	return []

func _set_state(_a: Array) -> void:
	pass

func _view(_dt: float) -> void:
	pass

func _seats() -> Array:
	return []

func targets(_seat: int) -> Array:
	return []

func _begin() -> void:
	pass

func _tick(_dt: float) -> void:
	pass

func _resolved(_seat: int, _cup: Node3D) -> void:
	pass

func _launched(_seat: int, _ball: Node3D) -> void:
	pass

func _npc_form(_seat: int) -> float:
	return 1.0

# The player sank one: a "yes!" for every second time, and whenever `always`. Never two at once.
func cheer(always := false) -> void:
	_sunk += 1
	if (not always and _sunk % 2 == 0) or (_yes != null and is_instance_valid(_yes)):
		return
	_yes = Sfx.play_any(self, "yes")

# The player says something: "combo", "shit_talk" or "moan". Goes over a "yes", never over another of these.
func voice(group: String) -> void:
	if not _here(mine) or (_said != null and is_instance_valid(_said)):
		return
	if _yes != null and is_instance_valid(_yes):
		_yes.queue_free()
	_said = Sfx.play_any(self, group)

# ---------- the player ----------

# A seat for this computer's player (player: player.gd, null in the test menu), -1 = none free. A client's copy asks the host
# and waits for it; call with await.
func take_seat(player: Node, cam: Camera3D) -> int:
	if not replica:
		var seat := free_seat()
		if seat >= 0:
			join(player, cam, seat)
		return seat
	_cam = cam
	Net.ask(NET_JOB, "net_join", [table.global_position])
	for i in 400:
		await get_tree().process_frame
		for s: int in _owners:
			if int(_owners[s]) == Net.me():
				mine = s
				_sent = int(_counts.get(s, 0))
				_pending[s] = null
				return s
	return -1

func seat_order() -> Array:
	return [HUMAN_SEAT, RIVAL_SEAT]

func free_seat() -> int:
	for s: int in seat_order():
		if not is_human(s):
			return s
	return -1

func seat_of(p: Node) -> int:
	for s: int in people:
		if people[s] == p:
			return s
	return -1

# Host. player: player.gd / friend.gd, or null in the test menu; cam: the camera the ball leaves from (local player only).
func join(player: Node, cam: Camera3D, seat := HUMAN_SEAT) -> void:
	var first := people.is_empty()
	if Net.is_local(player):
		mine = seat
		_cam = cam
	people[seat] = player
	Zone.clear(table)
	_queue[seat].clear()
	_pending[seat] = null
	var p: Vector3 = seats[seat][0]
	var look: Vector3 = seats[seat][1]
	var back := (p - look) * Vector3(1, 0, 1)
	back = back.normalized()
	_home[seat] = p + back.cross(Vector3.UP) * 0.95 + back * 0.15   # the NPC watches from beside the seat
	if player != null:
		npcs[seat].global_position = _home[seat] + Vector3(0, 0.05, 0)   # out of the way at once: the player lands there
		player.sit(p, look)
	_joined(seat, first)

func leave(seat := -1) -> void:
	seat = mine if seat < 0 else seat
	if replica:
		_pending[seat] = null
		if Net.running:
			Net.ask(NET_JOB, "net_leave", [table.global_position])
		return
	if not people.has(seat):
		return
	var p: Variant = people[seat]
	_left(seat)
	people.erase(seat)
	_pending[seat] = null
	if is_instance_valid(p):
		p.stand()
	if seat == mine:
		_cam = null
	_home[seat] = seats[seat][0]
	if people.is_empty():
		restart()

func is_human(seat: int) -> bool:
	return (_owners if replica else people).has(seat)

# This computer's player holds it.
func _here(seat: int) -> bool:
	if replica:
		return int(_owners.get(seat, 0)) == Net.me()
	return people.has(seat) and (people[seat] == null or (is_instance_valid(people[seat]) and Net.is_local(people[seat])))

func _remote(seat: int) -> bool:
	return not replica and people.has(seat) and is_instance_valid(people[seat]) and not Net.is_local(people[seat])

# The body of the player on `seat`, null without one.
func _body(seat: int) -> Node:
	if replica:
		return Net.player(int(_owners[seat])) if _owners.has(seat) else null
	var p: Variant = people.get(seat)
	return p if is_instance_valid(p) else null

# A friend who is gone, blacked out or was pulled away: their game on the host is over, the seat is free.
func _watch() -> void:
	for s: int in people.keys():
		var p: Variant = people[s]
		if typeof(p) != TYPE_NIL and (not is_instance_valid(p) or (Net.running and not Net.is_local(p) and not is_instance_valid(Net.state(p).current))):
			leave(s)

# ---------- throwing, drinking ----------

# A throw of `seat` is queued, being animated, or in the air.
func throwing(seat: int) -> bool:
	if replica and (bool(_hthrow[seat]) or (seat == mine and _sent > int(_counts.get(seat, 0)))):
		return true
	return int(_flying[seat]) > 0 or _pending[seat] != null or \
		(_queue[seat] as Array).any(func(a: Array) -> bool: return a[0] == "throw")

# Nothing left to do for this seat (no throw, no drink, rig idle).
func idle(seat: int) -> bool:
	if throwing(seat) or not (_queue[seat] as Array).is_empty():
		return false
	return is_human(seat) or not npcs[seat].busy()

func npc_throw(seat: int) -> void:
	var ts := targets(seat)
	if ts.is_empty() or throwing(seat):
		return
	var cup: Node3D = ts[rng.randi() % ts.size()]
	var p := cup.global_position
	if rng.randf() > npc_skill * _npc_form(seat):   # a believable miss: just outside the rim, and not in the cup next to it
		for i in 40:
			p = cup.global_position + Vector3(rng.randf_range(0.07, 0.2 + 0.01 * i), 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
			if cup_at(seat, p) == null:
				break
	(_queue[seat] as Array).append(["throw", p])

# Called by the minigame's aim UI: world point the player's ball goes to.
func human_throw(point: Vector3) -> void:
	var seat := mine
	if not _here(seat) or throwing(seat):
		return
	var p := _body(seat)
	if p != null:   # the ball leaves the hand in the middle of the throw (_released)
		_pending[seat] = point
		_late = 0.0
		p.throw_anim(_released.bind(seat))
		if replica:
			Net.ask(NET_JOB, "net_wind", [table.global_position])
		else:
			_event("wind", [seat])
		return
	var b := _cam.global_basis
	_launch(seat, _cam.global_position - b.z * 0.35 + b.x * 0.16 - b.y * 0.12, point)

# The seat drinks a cup (NPC: character.drink_cup, player: drink_anim).
func drink(seat: int) -> void:
	if is_human(seat):
		var p := _body(seat)
		if p != null:
			p.drink_anim("cup")
	else:
		(_queue[seat] as Array).append(["drink"])

func _released(from: Vector3, seat: int) -> void:
	if _pending[seat] == null:
		return
	var p: Vector3 = _pending[seat]
	_pending[seat] = null
	_launch(seat, from, p)

func _launch(seat: int, from: Vector3, point: Vector3) -> void:
	var cup := _hit_cup(seat, point)
	near_miss = INF
	for c: Node3D in targets(seat):
		near_miss = minf(near_miss, Vector2(c.global_position.x - point.x, c.global_position.z - point.z).length())
	var top := table.global_position.y + size.y
	var to := Vector3(point.x, top + Ball.R, point.z)
	if cup != null:
		to = cup.global_position + Vector3(0, 0.05, 0)
	elif not over_table(point):
		to.y = table.global_position.y + Ball.R
	var bounce := Vector3.INF
	if needs_bounce:   # two thirds of the way from the hand, but always on the table
		bounce = from.lerp(to, 0.62)
		var l := table.to_local(bounce)
		bounce = table.to_global(Vector3(clampf(l.x, -size.x / 2 + 0.05, size.x / 2 - 0.05), 0, clampf(l.z, -size.z / 2 + 0.05, size.z / 2 - 0.05)))
		bounce.y = top + Ball.R
	var ball := _make_ball(from)
	_flying[seat] += 1
	var gen := _gen
	ball.landed.connect(func(_p: Vector3) -> void:
		if gen != _gen:
			ball.fall()
			return
		_flying[seat] -= 1
		var hit: Node3D = cup if cup != null and is_instance_valid(cup) and (replica or _still_there(seat, cup)) else null
		if hit != null:
			ball.queue_free()
		else:
			ball.fall()
			if is_human(seat):
				_growl(seat)
		if not replica:
			_resolved(seat, hit))
	ball.throw(from, to, bounce)
	_launched(seat, ball)
	if replica:   # the host books it
		_sent += 1
		var claim := _claim(seat, ball)
		_local_thrown()
		Net.ask(NET_JOB, "net_throw", [table.global_position, from, point, _trick_name(), claim])
	else:
		_event("ball", [seat, from, to, bounce, cup != null, _trick_name()])

func _make_ball(_from: Vector3) -> Node3D:
	var ball: Node3D = Ball.new()
	ball.top_y = table.global_position.y + size.y
	ball.floor_y = table.global_position.y
	ball.over_table = over_table
	add_child(ball)
	return ball

# Host: a friend's ball left their hand (beer_pong_job.gd net_throw).
func net_throw(who: Node, from: Vector3, point: Vector3, trick_: String, claim: int) -> void:
	var seat := seat_of(who)
	if seat < 0:
		return
	_counts[seat] = int(_counts.get(seat, 0)) + 1
	if throwing(seat) or not _may_throw(seat) or not point.is_finite() or point.distance_to(table.global_position) > 6.0:
		return
	if not from.is_finite() or from.distance_to((who as Node3D).global_position) > 3.0:
		from = (who as Node3D).global_position + Vector3(0, 1.4, 0)
	_remote_throw(seat, trick_, claim)
	var game_: Variant = Net.state(who).current
	if game_ != null and is_instance_valid(game_):
		game_.set("threw", true)
	_launch(seat, from, point)

# Host: their arm starts.
func net_wind(who: Node) -> void:
	var seat := seat_of(who)
	if seat >= 0:
		_wind(who)
		_event("wind", [seat])

func _wind(p: Node) -> void:
	if p != null and not Net.is_local(p) and p.get("body") != null:
		p.body.net_act("throw", [])

# The cup `seat` would sink in with a ball landing at world point p, or null.
func cup_at(seat: int, p: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := CUP_CATCH
	for c: Node3D in targets(seat):
		var d := Vector2(c.global_position.x - p.x, c.global_position.z - p.z).length()
		if d <= bd:
			bd = d
			best = c
	return best

# Visual only: a copy of `cup` is picked up and glides to the seat (call it before hiding the cup).
func cup_to_seat(cup: Node3D, seat: int) -> void:
	_event("glide", [str(cup.name), seat])
	var c := cup.duplicate() as Node3D
	add_child(c)
	c.visible = true
	c.global_position = cup.global_position
	var to := cup.global_position.lerp(seats[seat][0], 0.8)
	to.y = table.global_position.y + 1.15
	var tw := c.create_tween()
	tw.tween_method(func(u: float) -> void: c.global_position = cup.global_position.lerp(to, u) + Vector3(0, 0.12 * sin(PI * u), 0),
		0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(c.queue_free)

func over_table(p: Vector3) -> bool:
	var l := table.to_local(p)
	return absf(l.x) <= size.x / 2 and absf(l.z) <= size.z / 2

# ---------- messages and sounds for one seat ----------

func say(seat: int, text: String) -> void:
	if _here(seat):
		message.emit(text)
	elif _remote(seat):
		_event("msg", [seat, text])

func _cheer(seat: int, always: bool) -> void:
	if _here(seat):
		cheer(always)
	elif _remote(seat):
		_event("cheer", [seat, always])

func _voice(seat: int, group: String) -> void:
	if _here(seat):
		voice(group)
	elif _remote(seat):
		_event("voice", [seat, group])

func _growl(seat: int) -> void:
	if _here(seat):
		Sfx.growl(self)

# The match is over, seat `winner` took it.
func _game_is_over(winner: int) -> void:
	_event("over", [winner])
	for s: int in people:
		if _here(s):
			game_over.emit(needs_bounce or s == winner)   # rage cage: nobody wins or loses

func _sparks(at: Vector3, size_: float) -> void:
	_event("sparks", [at, size_])
	Fire.sparks(self, at, size_)

func _smoke(at: Vector3) -> void:
	_event("smoke", [at])
	Fire.smoke(self, at)

# ---------- co-op: the copies ----------

# Host: from now on the clients have this game too.
func share(key_: String) -> void:
	key = key_
	Net.mirror.add(self, str((get_script() as Script).resource_path),
		{"table": table.global_position, "type": str(table.get_meta("type")), "key": key})

static func net_make(data: Dictionary) -> Node3D:
	var g: Node3D = load(SCRIPTS[data.type]).new()
	g.replica = true
	g.key = data.key
	g._data = data
	return g

func _ready() -> void:
	if replica:
		_find_table.call_deferred()

func _find_table() -> void:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == _data.type and (n as Node3D).global_position.distance_to(_data.table) < 0.3:
			setup(n as Node3D)
			return
	push_warning("table game: no table for the copy")

func _event(kind: String, args: Array) -> void:
	if key != "" and Net.running and Net.is_host():
		_seq += 1
		Net.mirror.push(key + "e", [_seq, kind] + args)

func _push_state() -> void:
	var owners := {}
	for s: int in people:
		owners[s] = Net.id_of(people[s])
	var busy_: Array = range(seats.size()).map(func(i: int) -> bool: return throwing(i))
	var cups := 0
	for i in 20:
		var c := table.get_node_or_null("Cup%d" % i) as Node3D
		if c != null and c.visible:
			cups |= 1 << i
	Net.mirror.push(key + "s", ["s", owners, _counts.duplicate(), busy_, cups, _state()])

# Replica: a state or an event of the host.
func net_apply(d: Array) -> void:
	if str(d[0]) == "s":
		_owners = d[1]
		_counts = d[2]
		_hthrow = d[3]
		for i in 20:
			var c := table.get_node_or_null("Cup%d" % i) as Node3D
			if c != null:
				c.visible = int(d[4]) & (1 << i) != 0
		_set_state(d[5])
		return
	var a := d.slice(2)
	match str(d[1]):
		"ball":
			if not _here(a[0]):
				_show_ball(a[0], a[1], a[2], a[3], a[4], a[5])
		"wind":
			if not _here(a[0]):
				_wind(_body(a[0]))
		"msg":
			if _here(a[0]):
				message.emit(a[1])
		"cheer":
			if _here(a[0]):
				cheer(a[1])
		"voice":
			if _here(a[0]):
				voice(a[1])
		"over":
			if _here(mine):
				game_over.emit(needs_bounce or int(a[0]) == mine)
		"glide":
			var cup := table.get_node_or_null(str(a[0])) as Node3D
			if cup != null:
				cup_to_seat(cup, a[1])
		"sparks":
			Fire.sparks(self, a[0], a[1])
		"smoke":
			Fire.smoke(self, a[0])

func _show_ball(seat: int, from: Vector3, to: Vector3, bounce: Vector3, hit: bool, trick_: String) -> void:
	var ball := _make_ball(from)
	ball.landed.connect(func(_p: Vector3) -> void:
		if hit:
			ball.queue_free()
		else:
			ball.fall())
	ball.throw(from, to, bounce)
	_set_trick(trick_)
	_launched(seat, ball)
	_set_trick("")

# ---------- per tick ----------

func _physics_process(dt: float) -> void:
	if table == null:
		return
	if not is_instance_valid(table) or not table.is_inside_tree():   # removed in the editor
		queue_free()
		return
	if replica:
		if _pending[mine] != null:   # an arm that was interrupted never releases the ball
			_late += dt
			if _late > 1.5:
				_pending[mine] = null
		_view(dt)
		return
	_watch()
	for i in npcs.size():
		_steer(i)
		var q: Array = _queue[i]
		if not q.is_empty() and not npcs[i].busy() and _pending[i] == null and _at_home(i):
			var a: Array = q.pop_front()
			if a[0] == "throw":
				_pending[i] = a[1]
				npcs[i].throw_ball(a[1])
			else:
				npcs[i].drink_cup()
	_tick(dt)
	if key != "" and Net.running:
		_push_t -= dt
		if _push_t <= 0.0:
			_push_t = PUSH
			_push_state()

func _at_home(i: int) -> bool:
	var d: Vector3 = _home[i] - npcs[i].global_position
	return Vector2(d.x, d.z).length() < 0.25

# Walk back to the seat after a shove or a seat change; otherwise face the table.
func _steer(i: int) -> void:
	var c: CharacterBody3D = npcs[i]
	var d: Vector3 = _home[i] - c.global_position
	d.y = 0.0
	if d.length() > (0.08 if c.move_dir != Vector3.ZERO else 0.25):
		c.move_dir = d.normalized() * minf(1.1, d.length() * 3.0)
	else:
		c.move_dir = Vector3.ZERO
		if not c.busy():
			c.face(seats[i][1])
