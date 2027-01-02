# Job "duo_bar" (co-op): the big bar shift, 90 s, two bartenders, about ten guests pressed round both open sides of the
# bar, each with their order in a cloud; any bartender serves anyone. It replaces the mandatory solo shift (bar_shift_job.gd,
# which also owns the counter hotspots and forwards them to counter()): one a night with 2 players, two with 3+, PRO one
# every PRO_SLOT. One player may start it, the second joins at the counter; once both stand behind the bar all clocks run
# at SLOW (party.slow_time) until the shift ends or one of them drops out. Flatmates never work it.
# Stock as in the solo shift (its _beer / _long), 8 + 8 at the start: an empty kind cannot be served until a crate is on the
# counter. Any crate fills its kind up, at any time: brought by anybody, by a flatmate sent by phone, or by a bartender,
# whom the counter lets go (from FETCH_AT left) and takes back.
# Friends see it through the mirror: guests, hotspots, the ticket, pour/bar_sign.gd (clouds), pour/bar_board.gd.
# Shot table (opening): open_for(players). Tests: `-- --host=2 --job=duo_bar` (+ `-- --join=127.0.0.1`) starts it for two.
extends Node

const ID := "duo_bar"
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Bubble = preload("res://scripts/jobs/thought_bubble.gd")
const Sign = preload("res://scripts/minigames/pour/bar_sign.gd")
const Board = preload("res://scripts/minigames/pour/bar_board.gd")

const DURATION := 90.0
const SLOW := 0.4
const SLOTS_2 := [270.0]                   # s of play (jobs._clock) with 2 players ...
const SLOTS_3 := [240.0, 540.0]            # ... with 3 or 4 ...
const SLOTS_3_BABY := [210.0, 420.0]       # ... BABY. PRO: every bar_shift.PRO_SLOT
const WARN := 20.0
const REMIND := 30.0
const QUICK_T := 6.5                       # s since the bartender's last drink: still quick (streak)
const PATIENCE := Vector2(55.0, 75.0)      # s a guest waits: two decent players serve ten in about 35 s
const LEAVE_GAP := 6.0                     # s: never two walking off together
const REFILL := Vector2(1.0, 3.0)          # s until somebody takes a free place
const FIRST_GAP := 0.35                    # ... while the crowd gathers
const CALL_EVERY := 2.0
const GATHER := 10
const NEAR_R := 7.0
const KINDS := ["beer", "long"]
const FETCH_AT := 2                        # that few left: a bartender may go for a crate
const FUN := [0.75, 0.5, 0.5]                # fun per drink, times that of the solo shift, by difficulty (user, 2026-12-24)
const SAME_WAY := 12.0                     # degrees, see _meant()
const AURA := Vector2(0.5, 1.0)            # per served guest of one's own: slow, quick
# bar-local places of the guests: two rows in front, the rest along the return leg
const SPOTS := [Vector3(0.74, 0, 1.31), Vector3(0.09, 0, 1.33), Vector3(-0.61, 0, 1.31), Vector3(-1.26, 0, 1.2),
	Vector3(0.5, 0, 1.95), Vector3(-0.3, 0, 1.95), Vector3(-1.56, 0, 0.46), Vector3(-1.54, 0, -0.24),
	Vector3(-2.1, 0, 0.15), Vector3(-1.75, 0, 1.45)]
const POSTS := [[Vector3(0.3, 0.0, -0.1), Vector3.BACK], [Vector3(-0.25, 0.0, -0.4), Vector3(-1, 0, 1)]]   # the two bartenders
const KEG_HINT := "Pour a long drink"

signal began                               # posts_job.gd

var random := false
var jobs: Node
var _on := false                           # (party._on_it reads it)
var _duty := false                         # the open ticket / shift is the mandatory one
var _crew: Array[Node] = []                # the bartenders
var _tied := {}                            # bartender -> behind the bar (false: fetching a crate)
var _slowed := false
var _left := 0.0
var _orders: Array[Dictionary] = []        # {i, want, wait, patience, anchor, bubble, spot, place, sent}
var _spots: Array[Node] = []               # crate and kegs
var _shelves: Array[Node] = []             # crates to take, the whole shift (meta "kind")
var _served := 0
var _by := {}                              # bartender -> [served, streak, ms of the last drink]
var _join_t := 0.0
var _call_t := 0.0
var _leave_t := 0.0
var _gather_t := 0.0
var _slot := INF                           # jobs._clock of the next mandatory one
var _slot_for := 0                         # ... computed for so many players
var _warned := false
var _remind_at := 0.0
var _shown := ""
var _board: Node3D
var _acts := 0
var _act: Array = []
var _debug := false

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id != ID:
			return
		if _on:   # closed from outside (F6)
			_close()
		_restore_counter()
		_duty = false)
	Net.friend_left.connect(_friend_left)
	_debug = OS.get_cmdline_user_args().has("--job=" + ID)

func _shift() -> Node:
	return jobs.modules.get("bar_shift")

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _field():
	return _shift()._field()

func can_start(_id: String) -> bool:
	var s := _shift()
	return Net.count() >= 2 and not _on and s != null and not s.closed() and not s._on and s._find_bar() != null

# The ticket only.
func start(_id: String) -> void:
	var s := _shift()
	s._bar = s._find_bar()
	s._ensure_counter()
	_gather_t = 0.0
	_shown = ""
	_ticket_step()

func _ticket_step() -> void:
	var s := _shift()
	jobs.set_step(ID, "Your shift: two behind the bar" if _duty else "The crowd wants two bartenders", s._bar.to_global(s.FRONT))

func on_duty() -> bool:
	return _duty and jobs.active.has(ID)

func missed() -> bool:
	return on_duty() and not _on

# Announced or due: no solo shift from here on.
func soon() -> bool:
	return Net.count() >= 2 and jobs.events and not Settings.practice and jobs._clock >= _slot - WARN

# party.long_scene() (through bar_shift.working()): the player being served works it.
func working() -> bool:
	return _on and Net.who() in _crew and _tied.get(Net.who(), false)

# Start it at once for these players (the opening: shot_table). One player: a solo shift for them.
func open_for(players: Array) -> bool:
	if players.is_empty() or _shift() == null:
		return false
	if players.size() == 1:
		return _shift().open_for(players[0])
	if not can_start(ID):
		return false
	_duty = false
	if not jobs.active.has(ID) and not jobs.start(ID):
		return false
	_begin()
	for p: Node in players.slice(0, 2):
		_join(p)
	return true

# ---------- when ----------

# The first mandatory shift after time `after`, INF = none left.
func _next_slot(after: float) -> float:
	if Settings.difficulty == 2:
		var every: float = _shift().PRO_SLOT
		return every * (floorf(after / every) + 1.0)
	var slots: Array = SLOTS_2 if Net.count() == 2 else (SLOTS_3_BABY if Settings.difficulty == 0 else SLOTS_3)
	for t: float in slots:
		if t > after:
			return t
	return INF

func _tick_slot() -> void:
	if Net.count() < 2:
		_slot_for = 0
		if not _on and jobs.active.has(ID):   # alone again: the solo shift takes over
			jobs.active.erase(ID)
			_duty = false
			_restore_counter()
			jobs.changed.emit()
		return
	if _slot_for != Net.count():   # a slot already dealt with stays behind
		_slot = _next_slot(jobs._clock if _slot_for > 0 else 0.0)
		_slot_for = Net.count()
	if not jobs.events or Settings.practice:
		return
	if missed() and jobs._clock >= _remind_at:
		_remind_at = jobs._clock + REMIND
		Net.flash(null, "DUO BAR SHIFT! Nobody is behind the bar, the party is dying.", 5.0)
	var left: float = _slot - jobs._clock
	if left > 0.0:
		if left <= WARN and not _warned:
			_warned = true
			Net.flash(null, "The duo bar shift starts in %d s" % ceili(left), 3.5)
		return
	if not _duty:
		var s := _shift()
		if _on or s._on or jobs.active.has("restock_bar"):
			return   # finished / restocked first
		if Settings.difficulty == 2 and jobs.mandatory_open() >= jobs.PRO_MANDATORY:
			return
		_duty = true
		if jobs.active.has(ID):
			jobs.renew(ID)
			_ticket_step()
		elif not jobs.start(ID):
			_duty = false
			return
		_remind_at = jobs._clock + REMIND
	_warned = false
	_slot = _next_slot(maxf(jobs._clock, _slot))

# ---------- the counter ----------

func wants_counter() -> bool:
	return _on or jobs.active.has(ID)

# A click on the counter (bar_shift_job.gd forwards it).
func counter() -> void:
	var s := _shift()
	var p := Net.who()
	var item: String = s._held_item()
	if item.begins_with("crate_"):
		p.take().queue_free()
		_deliver(item.trim_prefix("crate_"))
		if p in _crew:
			_tie(p)
		return
	if not _on:
		if s._on or p.get("_mode") == "two":
			s._say_why("Somebody is working the bar" if s._on else "Put that down first")
			return
		_begin()
		_join(p)
	elif not p in _crew:
		_join(p)
	elif not _tied[p]:
		_tie(p)
	elif _low():
		_release(p)

func _join(p: Node) -> void:
	if p in _crew or _crew.size() >= 2:
		if not p in _crew:
			Net.flash(p, "Two are behind the bar already", 1.5)
		return
	_crew.append(p)
	_by[p] = [0, 0, -100000]
	_tie(p)
	Net.flash(p, "DUO SHIFT - serve whoever you can", 3.0)
	if _crew.size() == 2 and not _slowed:
		_slowed = true
		_party().slow_time(ID, SLOW)

func _tie(p: Node) -> void:
	_tied[p] = true
	Net.as_player(p, func() -> void:
		for n: String in ["inventory", "phone"]:
			var mod: Node = jobs.get_node_or_null(n)
			if Net.is_local(p) and mod != null and mod.get("open") == true:
				mod.close()
		jobs.locked = true
		_behind(p)
		p.set("pinned", true))

func _behind(p: Node) -> void:
	var post: Array = POSTS[_crew.find(p)]
	Net.as_player(p, func() -> void: _shift()._place(post[0], post[1], -0.25))

func _untie(p: Node) -> void:
	_tied[p] = false
	Net.as_player(p, func() -> void:
		jobs.locked = false
		p.set("pinned", false))

# The restock run: they may go; the counter takes them back.
func _release(p: Node) -> void:
	_drop_drink(p)
	_untie(p)
	Net.as_player(p, func() -> void: _shift()._in_front())
	Net.flash(p, Settings.pad("Go! Click the counter to get back behind it", "Go! Tap the counter to get back behind it"), 3.0)

func _drop_drink(p: Node) -> void:
	if p.held != null and is_instance_valid(p.held) and p.held.has_meta("shift") and str(p.held.get_meta("item", "")) in ["beer", "long"]:
		p.take().queue_free()

# Gone, passed out: the other one goes on alone, at full speed.
func _drop(p: Node) -> void:
	_drop_drink(p)
	_untie(p)
	_crew.erase(p)
	_tied.erase(p)
	_by.erase(p)
	_slowed = false
	_party().slow_time(ID, 1.0)
	if _crew.size() == 1 and _tied[_crew[0]]:
		_behind(_crew[0])
	if _crew.is_empty():
		if Settings.quick:
			stop()
		else:
			_finish(false)

# ---------- quick lobby ----------

# A bartender steps out (bar_shift.leave_bar); the other goes on alone. True if they were behind the bar.
func leave(p: Node) -> bool:
	if not p in _crew or not _tied.get(p, false):
		return false
	Net.as_player(p, func() -> void:
		if jobs.busy and jobs.current != null and str(jobs.current.id) == "pour":
			jobs.current.end(false))
	if p.held != null and is_instance_valid(p.held) and p.held.has_meta("shift"):
		p.take().queue_free()
	_drop(p)
	Net.as_player(p, _shift()._in_front)
	return true

# Close the shift and its ticket silently: no result, no "shift over".
func stop() -> void:
	if _on:
		_close()
	drop_ticket()

func drop_ticket() -> void:
	_duty = false
	if jobs.active.erase(ID):
		_restore_counter()
		jobs.changed.emit()

func _friend_left(id: int, _name: String) -> void:
	var p := Net.player(id)
	if _on and p in _crew:
		_drop(p)

# ---------- the shift ----------

func _begin() -> void:
	var s := _shift()
	s._bar = s._find_bar()
	s._ensure_counter()
	_on = true
	_left = DURATION
	_crew.clear()
	_tied.clear()
	_by.clear()
	_orders.clear()
	_served = 0
	s._beer = s.STOCK
	s._long = s.STOCK
	_join_t = 0.0
	_call_t = 0.0
	_leave_t = 0.0
	_shown = ""
	_act = []
	s._bring_t = 0.0
	jobs.renew(ID)
	s._away_t = 0.0
	s._draw_studio(true)
	s._look(s.STOCK, s.STOCK)
	var bar: Node3D = s._bar
	_spots.append(Hotspot.make(bar, Vector3(1.1, 0.62, 0.4), Vector3(-0.02, 0.31, -0.69), _crate, "Take a beer"))
	for k: Node3D in bar.find_children("Keg*", "Node3D", false, false):
		_spots.append(Hotspot.make(k, Vector3(0.2, 0.32, 0.26), Vector3(0, 0.15, 0.02), _keg.bind(k), KEG_HINT))
	_offer_shelves()
	_board = Board.new()
	bar.get_parent().add_child(_board)
	Net.mirror.add(_board, Board.PATH, _board_data())
	var field = _field()
	if field != null:
		field.call_to_bar(bar.to_global(s.FRONT), GATHER)
	began.emit()

func _process(dt: float) -> void:
	_tick_slot()
	if _debug and not _on and Net.going and jobs.active.has(ID) and Net.players().size() >= 2:
		_debug = false
		open_for(Net.players())
	if not _on:
		if jobs.active.has(ID):
			_wait_for_crew(dt)
		return
	var s := _shift()
	var party := _party()
	if not is_instance_valid(s._bar):
		_finish(false)
		return
	if party.everybody == "ending" or party.over or party.survived:
		_close()
		return
	for p: Node in _crew.duplicate():
		if not is_instance_valid(p) or Net.state(p).stage == "blackout":
			_drop(p)
			if not _on:
				return
	for p: Node in _crew:
		Net.as_player(p, func() -> void:
			if _tied[p] and not jobs.busy and not p.frozen and party.hands_free() and not s._inside():
				_behind(p))
	_left = maxf(_left - dt, 0.0)
	if _left <= 0.0:
		_finish(true)
		return
	if Settings.quick:   # nobody behind the bar, nothing to fetch: closed (as the solo shift)
		var run := _low() or _crate_held() or _crew.any(func(p: Node) -> bool: return _tied[p])
		s._away_t = 0.0 if run else s._away_t + dt
		if s._away_t >= s.AWAY:
			stop()
			return
		s.bring(dt, SPOTS.size() + 3)
	var field = _field()
	if field != null:
		_tick_crowd(field, dt)
	_counter_hint()
	_step()
	_show()

# The ticket is open: a few wait around the counter, and it says what a click does.
func _wait_for_crew(dt: float) -> void:
	var s := _shift()
	for c: Area3D in s._counter_spots:
		if is_instance_valid(c) and not jobs.active.has("restock_bar"):
			c.set("hint", "Start the duo bar shift")
	_gather_t -= dt
	var field = _field()
	if _gather_t > 0.0 or field == null or not is_instance_valid(s._bar):
		return
	_gather_t = 15.0
	var front: Vector3 = s._bar.to_global(s.FRONT)
	var n: int = GATHER - field.customers(front, s.CUSTOMER_R).size()
	if n > 0:
		field.call_to_bar(front, n)

func _counter_hint() -> void:
	var s := _shift()
	var crate := _crate_held()
	var away := _crew.any(func(p: Node) -> bool: return not _tied[p])
	var hint := "Join the bar shift"
	if crate:
		hint = "Restock the bar"
	elif away:
		hint = "Get behind the bar"
	elif _low() and _crew.size() == 2:
		hint = "Go and fetch a crate"
	for c: Area3D in s._counter_spots:
		c.set("hint", hint)
		c.collision_layer = Hotspot.LAYER if crate or away or _low() or _crew.size() < 2 else 0

# ---------- the crowd ----------

func _tick_crowd(field, dt: float) -> void:
	var s := _shift()
	_leave_t -= dt
	for o: Dictionary in _orders.duplicate():
		if not field.at_party(o.i):
			_remove(o)
			continue
		o.anchor.global_position = field.extra_pos(o.i)
		o.wait += dt * (0.5 if _stock(o.want) <= 0 else 1.0)   # nobody's fault
		if o.wait >= o.patience * (2.0 if Settings.practice else 1.0) and _leave_t <= 0.0:
			_leave_t = LEAVE_GAP
			_remove(o)
			_party().event("unserved", _crew[0])
	# the longest waiting have the big clouds
	var order := _orders.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.wait > b.wait)
	for k in order.size():
		var o: Dictionary = order[k]
		var data := {"want": o.want, "rank": 0 if k < 3 else 1,
			"urgency": snappedf(clampf((o.wait / o.patience - 0.4) / 0.6, 0.0, 1.0), 0.1)}
		if is_instance_valid(o.bubble):
			o.bubble.set_rank(data.rank)
			o.bubble.urgency = data.urgency
		var now := [data, o.anchor.global_position.snapped(Vector3.ONE * 0.1)]
		if now != o.sent:
			o.sent = now
			o.anchor.data = data
			Net.mirror.update(o.anchor, data)
	var front: Vector3 = s._bar.to_global(s.FRONT)
	_call_t -= dt
	if _call_t <= 0.0 and _orders.size() < SPOTS.size():
		_call_t = CALL_EVERY
		var waiting: int = field.customers(front, s.CUSTOMER_R).size()
		if waiting < SPOTS.size() - _orders.size():
			field.call_to_bar(front, SPOTS.size() - _orders.size() - waiting)
	_join_t -= dt
	if _join_t > 0.0 or _orders.size() >= SPOTS.size():
		return
	var i := _newcomer(field, front)
	if i >= 0:
		_add(field, i)
		_join_t = FIRST_GAP if _served == 0 else randf_range(REFILL.x, REFILL.y)

# A free guest in the bar's room: who came for a drink first, then whoever is close. -1: nobody.
func _newcomer(field, front: Vector3) -> int:
	var here := Rooms.room_at(front)
	var taken: Array = _orders.map(func(o: Dictionary) -> int: return o.i)
	for i: int in field.customers(front, NEAR_R) + field.near(front, NEAR_R):
		if not field._held.has(i) and not i in taken and Rooms.room_at(field.extra_pos(i)) == here:
			return i
	return -1

func _add(field, i: int) -> void:
	var s := _shift()
	var at: Vector3 = field.extra_pos(i)
	var place := -1
	var best := INF
	var used: Array = _orders.map(func(o: Dictionary) -> int: return o.place)
	for k in SPOTS.size():
		var d: float = s._bar.to_global(SPOTS[k]).distance_to(at)
		if not k in used and d < best:
			best = d
			place = k
	var want: String = ["beer", "long"].pick_random()
	var a: Node3D = Sign.new()
	a.data = {"want": want, "rank": 1, "urgency": 0.0}
	s._bar.get_parent().add_child(a)
	a.global_position = at
	Net.mirror.add(a, Sign.PATH, a.data)
	var bubble := Bubble.new()
	bubble.rank = 1
	s._bar.get_parent().add_child(bubble)
	bubble.setup(want, s._views, a)
	var o := {"i": i, "want": want, "wait": 0.0, "patience": randf_range(PATIENCE.x, PATIENCE.y), "anchor": a, "bubble": bubble,
		"spot": null, "place": place, "sent": []}
	o.spot = Hotspot.make(a, Vector3(0.5, 1.6, 0.5), Vector3(0, 1.85, 0),   # with the cloud above the head
		 _serve.bind(o), "Serve " + ("a beer" if want == "beer" else "a long drink"))
	_orders.append(o)
	field.pin(i, s._bar.to_global(SPOTS[place]), s._bar.to_global(Vector3(0.1, 0.0, -0.2)))

# Out of the crowd and back to the party.
func _remove(o: Dictionary) -> void:
	_orders.erase(o)
	if is_instance_valid(o.bubble):
		o.bubble.pop()
	if is_instance_valid(o.anchor):
		o.anchor.queue_free()
	_shift()._let_go(o.i, null)

# ---------- serving ----------

# They stand in two rows: a click hits the front one, though the cloud above may be somebody else's. Who wants `item` in the same direction?
func _meant(o: Dictionary, item: String, p: Node3D) -> Dictionary:
	if o.want == item:
		return o
	var way := func(q: Dictionary) -> Vector2:
		var d: Vector3 = q.anchor.global_position - p.global_position
		return Vector2(d.x, d.z)
	var aim: Vector2 = way.call(o)
	var best := o
	var near := deg_to_rad(SAME_WAY)
	for q: Dictionary in _orders:
		var off := absf(aim.angle_to(way.call(q)))
		if q.want == item and off < near:
			near = off
			best = q
	return best

func _serve(o: Dictionary) -> void:
	var s := _shift()
	var p := Net.who()
	if not _on or not _orders.has(o):
		return
	if not p in _crew:
		s._say_why("Get behind the bar first")
		return
	var item: String = s._held_item()
	o = _meant(o, item, p)
	if item != o.want or not p.held.has_meta("shift"):
		if item in ["beer", "long"] and item != o.want:
			_by[p][1] = 0
		s._say_why("Take one from the bar" if item == o.want else "They want " + ("a beer" if o.want == "beer" else "a long drink"))
		return
	_perform("give", p, o.anchor.global_position)   # first: it shows the drink leaving the hand
	var okay: bool = p.held.has_meta("okay")   # (bar_shift_job.gd _pay)
	var share: float = s.OKAY if okay else 1.0
	p.take().queue_free()
	var mine: Array = _by[p]
	var now := Time.get_ticks_msec()
	var quick: bool = now - int(mine[2]) <= QUICK_T * 1000.0 or mine[0] == 0
	var party := _party()
	_served += 1
	party.event("served")
	var got: float = party.bar_serve(mine[1] if quick else 0, FUN[Settings.difficulty] * share)
	party.gain_aura((AURA.y if quick else AURA.x) * share)
	mine[0] += 1
	mine[1] = mine[1] + int(not okay) if quick else floori(mine[1] / 2.0)
	mine[2] = now
	Net.flash(p, ("Just okay.  " if okay else "") + ("x%d  " % mine[1] if mine[1] > 1 else "") + "+%.1f fun" % got, 1.2)
	_remove(o)

# Pouring and handing over, seen by the others: here at once, on their computers through the board.
func _perform(kind: String, p: Node, at: Vector3) -> void:
	if not Net.running:
		return
	Board.act(get_tree(), kind, Net.id_of(p), at)
	_acts += 1
	_act = [_acts, kind, Net.id_of(p), at]
	_show()

# ---------- sources ----------

func _worker() -> bool:
	if _on and Net.who() in _crew:
		return true
	_shift()._say_why("Get behind the bar first")
	return false

func _crate() -> void:
	var s := _shift()
	var p := Net.who()
	if not _worker():
		return
	if s._held_item() == "beer" and p.held.has_meta("shift"):   # put it back
		p.take().queue_free()
		_change("beer", 1)
		return
	if _stock("beer") <= 0:
		s._say_why("No beer left, somebody get a crate")
	elif s._free_hands():
		_change("beer", -1)
		s._give(Catalog.make("beer_bottle"), "beer")

func _keg(k: Node) -> void:
	var s := _shift()
	var p := Net.who()
	if not _worker():
		return
	if s._held_item() == "long" and p.held.has_meta("shift"):   # pour it away
		p.take().queue_free()
		return
	if _stock("long") <= 0:
		s._say_why("No long drinks left, somebody get a crate")
		return
	if not s._free_hands():
		return
	var g: Node = jobs.play("pour", {"colour": k.colour})
	if g == null:
		return
	_perform("pour", p, (k as Node3D).global_position)
	var ok: bool = await g.finished
	if not _on or not p in _crew or not is_instance_valid(k) or _stock("long") <= 0:   # (the other one had the last)
		return
	if ok or float(g.result.get("amount", 0.0)) > 0.0:   # a spill costs a serving too
		_change("long", -1)
	if ok and p.held == null:
		Net.as_player(p, func() -> void: s._give(s.long_drink(k.colour, g.result), "long"))

# ---------- the stock ----------

func _stock(kind: String) -> int:
	var s := _shift()
	return s._beer if kind == "beer" else s._long

func _low() -> bool:
	return mini(_stock("beer"), _stock("long")) <= FETCH_AT

func _crate_held() -> bool:
	return Net.players().any(func(p: Node) -> bool:
		return p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")).begins_with("crate_"))

func _change(kind: String, by: int) -> void:
	var s := _shift()
	var was := _stock(kind)
	var n := clampi(was + by, 0, s.STOCK)
	if kind == "beer":
		s._beer = n
	else:
		s._long = n
	for spot: Area3D in _spots:
		if spot.get_parent().name.begins_with("Keg"):
			spot.set("hint", KEG_HINT if s._long > 0 else "The kegs are empty")
		else:
			spot.set("hint", "Take a beer" if s._beer > 0 else "No beer left")
	if is_instance_valid(s._bar):
		s._look(s._beer, s._long)
	if n == 0 and was > 0:
		Net.flash(null, "The bar is out of %s! Bring a crate from the garage, or text a flatmate." % ("beer" if kind == "beer" else "long drinks"), 5.0)

func _deliver(kind: String) -> void:
	var back := _stock(kind) <= 0
	_change(kind, _shift().STOCK)
	Net.flash(null, "%s %s" % ["Beer" if kind == "beer" else "Long drinks", "is back!" if back else "restocked"], 2.0)

func _offer_shelves(kinds: Array = KINDS) -> void:
	var s := _shift()
	for kind: String in kinds:
		_drop_shelves(kind)
		for n: Node in s._shelf_spots(s.HELP["restock_" + kind][0]):
			n.set_meta("kind", kind)
			_shelves.append(n)

# "" = all of them.
func _drop_shelves(kind := "") -> void:
	for n: Variant in _shelves.duplicate():
		if not is_instance_valid(n):
			_shelves.erase(n)
		elif kind == "" or n.get_meta("kind") == kind:
			_shelves.erase(n)
			n.queue_free()

# A flatmate brings a crate (the same orders as for the bar's restock); they never serve.
func helper_tasks() -> Array:
	var out := []
	if not _on:
		return out
	var s := _shift()
	for kind: String in KINDS:
		var id := "restock_" + kind
		var type: String = s.HELP[id][0]
		var item: String = s.HELP[id][1]
		if _stock(kind) >= s.STOCK or s._shelf_node(type) == null or Net.players().any(func(p: Node) -> bool: return p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")) == item):
			continue
		out.append({"id": id, "label": s.HELP[id][2], "stops": [
			{"at": s._shelf_front(type), "secs": 3.0, "carry": s.SHELF_ITEMS[type][0]},
			{"at": s._bar.to_global(s.FRONT), "secs": 2.0, "carry": ""}]})
	return out

func helper_begin(id: String) -> void:
	_drop_shelves(id.trim_prefix("restock_"))

func helper_finish(id: String) -> void:   # (also when the shift is over by then: the crate is there)
	_deliver(id.trim_prefix("restock_"))

func helper_fail(id: String) -> void:
	if _on:
		_offer_shelves([id.trim_prefix("restock_")])

# Somebody takes the crate off the flatmate.
func helper_takeover(id: String) -> void:
	var s := _shift()
	s._give_two(s.HELP[id][0])
	if _on:
		_offer_shelves([id.trim_prefix("restock_")])

# A flatmate of their own accord only once something has run out.
func untouched(_id: String) -> bool:
	return _on and mini(_stock("beer"), _stock("long")) <= 0 and not helper_tasks().is_empty()

# ---------- state ----------

func _step() -> void:
	var s := _shift()
	var text := "Duo shift: serve them all (%d waiting)" % _orders.size()
	var where: Vector3 = s._bar.global_position
	var empty := KINDS.filter(func(k: String) -> bool: return _stock(k) <= 0)
	if not empty.is_empty():
		var open := empty.filter(func(k: String) -> bool: return not jobs.claimed.has("restock_" + k))
		if open.is_empty():
			text = "%s is getting the crate" % jobs.claimed["restock_" + str(empty[0])]
		else:
			text = "Out of both: crates from the garage" if open.size() > 1 else "Out of %s: crate from the garage" % ("beer" if open[0] == "beer" else "long drinks")
			var shelf: Node3D = s._shelf_node(s.HELP["restock_" + str(open[0])][0])
			if shelf != null:
				where = shelf.global_position
	elif _crew.size() < 2:
		text = "Duo shift: a second one at the counter!"
	if text != _shown:
		_shown = text
		jobs.set_step(ID, text, where)

func _bar_meters() -> Dictionary:
	var s := _shift()
	return {"job": ID, "beer": s._beer, "long": s._long, "max": s.STOCK, "served": _served, "time": ceilf(_left)}

func _board_data() -> Dictionary:
	var s := _shift()
	var m := _bar_meters()
	return {"ids": _crew.map(func(p: Node) -> int: return Net.id_of(p)), "bar": m,
		"look": [float(m.beer) / s.STOCK, float(m.long) / s.STOCK], "act": _act}

# The meters: here if this computer's player is behind the bar, on the others through the board.
func _show() -> void:
	var hud := jobs.get_node_or_null("hud")
	if hud != null:
		hud.set_bar(_bar_meters() if Net.local() in _crew else {})
	if is_instance_valid(_board):
		var data := _board_data()
		if data != _board.data:
			_board.data = data
			Net.mirror.update(_board, data)

# For the guide's arrow.
func guide_targets(_id: String) -> Array:
	return _shift()._counter_spots.slice(0, 1) if not _on else []

func _finish(ok: bool) -> void:
	var crew := _crew.duplicate()
	var first: Node = crew[0] if not crew.is_empty() else Net.local()
	var lines := {}
	for p: Node in crew:
		lines[p] = "SHIFT OVER - %d drinks, %d of them yours" % [_served, _by[p][0]]
	_close()
	for p: Node in lines:
		Net.flash(p, lines[p], 3.5)
	var party := _party()
	if not ok:
		party.event("shift_failed", first)
	Net.as_player(first, func() -> void: jobs.complete(ID, ok))
	for p: Node in crew.slice(1):   # the job's own reward goes to the first, the same to the other
		if ok:
			party.event("own_job", p)
			Net.as_player(p, party._quick_work.bind(ID))
		else:
			load("res://scripts/acts/trophies.gd").note("fail", p)

func _close() -> void:
	_on = false
	var s := _shift()
	for p: Node in _crew.duplicate():
		if not is_instance_valid(p):
			continue
		var inside: bool = is_instance_valid(s._bar) and Net.as_player(p, s._inside)
		Net.as_player(p, func() -> void:
			if jobs.busy and jobs.current != null and str(jobs.current.id) == "pour":
				jobs.current.end(false))
		_untie(p)
		if p.held != null and is_instance_valid(p.held) and p.held.has_meta("shift") \
				and not (str(p.held.get_meta("item", "")) == "crate_beer" and jobs.active.has("fridge")):
			p.take().queue_free()
		if inside and not p._sitting and Net.state(p).stage != "blackout":
			Net.as_player(p, s._in_front)
	_crew.clear()
	_tied.clear()
	_by.clear()
	_slowed = false
	_party().slow_time(ID, 1.0)
	for o: Dictionary in _orders.duplicate():
		_remove(o)
	for n: Node in _spots:
		if is_instance_valid(n):
			n.queue_free()
	_spots.clear()
	_drop_shelves()
	if is_instance_valid(_board):
		_board.queue_free()
	_board = null
	var hud := jobs.get_node_or_null("hud")
	if hud != null:
		hud.set_bar({})
	if is_instance_valid(s._bar):
		s._look(s._beer, s._long)
	if Settings.quick:
		s._send_home()
	_restore_counter()
	s._draw_studio(false)

func _restore_counter() -> void:
	for c: Area3D in _shift()._counter_spots:
		if is_instance_valid(c):
			c.set("hint", "Start the bar shift")
			c.collision_layer = Hotspot.LAYER
