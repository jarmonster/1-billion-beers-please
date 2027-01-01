# Job "bar_shift": only available while a bar_l is placed. Two kinds, one code path (`_duty`):
# Optional: a random event only opens the ticket (guests drift to the counter, it never expires); the shift runs (`_on`)
# from a click on the counter (with or without a ticket) or a flatmate (bar_help "help" / "takeover"). The player may leave.
# Mandatory (`_duty`), at fixed times of the night (jobs._clock): BABY / NORMAL exactly one (SLOT), PRO one every PRO_SLOT
# (skipped while the last ticket is still open). Only the player works it: a click on the counter ties them behind the bar
# (player.pinned, jobs.locked) until the time is up; only the end of the party, passing out or the bar being gone breaks it
# off. From its announcement (WARN s before) on no optional one comes up or starts; an open optional ticket becomes the
# mandatory one, a running optional shift is finished first.
# In a shift the player stands behind the bar for DURATION s. Guests queue in a line (up to MAX_QUEUE) in front of the bar,
# with a lull now and then (whoever already waits there joins at once); only the first is served (beer from a crate behind
# the bar, long drink from a keg: pour minigame). Orders are thought bubbles (thought_bubble.gd). About every third guest
# asks something when they get their drink (data/bar_talk.json through the talk overlay); fast serves in a row build a
# streak (more fun each, party.bar_serve), right answers give tips. After a shift the bar is shut for BREAK s (not for the
# mandatory one).
# Nobody fails the shift: after GIVE_UP s (full speed only first in line) a guest walks off ("unserved"). Now and then a
# hero queues too; an aggressive one confronts the player after ANGRY s.
# Each drink costs 1 of STOCK (kept between shifts; the mandatory shift never runs out); refill by carrying a crate / box
# from the garage shelves to the counter (or send a flatmate: helper tasks restock_beer / restock_long).
# restock_job.gd reuses the counter hotspots, the shelf code (_shelf_spots, _shelf) and the stock look (_look);
# fridge_job.gd the shelf code, posts_job.gd step_behind / step_out.
# Quick lobby (Settings.quick, an empty house): a tap always starts the solo shift; the other player's tap turns it into
# the duo shift. Its guests come for it (field.bar_summon) and go home with it. Nobody behind the bar for AWAY s (and no
# restock run): closed. leave_bar() / leave_all() for quick_list.gd and the swipe.
# Co-op: the shift belongs to one player (_worker), who may be a friend; the mandatory one is duo_bar_job.gd's then, and the
# counter goes to it while its ticket is open.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Rooms = preload("res://scripts/rooms.gd")
const L = preload("res://scripts/house_layout.gd")
const Bubble = preload("res://scripts/jobs/thought_bubble.gd")
const WarmUp = preload("res://scripts/warm_up.gd")
const Sign = preload("res://scripts/minigames/pour/bar_sign.gd")
const Board = preload("res://scripts/minigames/pour/bar_board.gd")

const QUESTIONS := "res://data/bar_talk.json"
const QUICK_T := 5.5                       # s from first in line: quick enough for the streak (beer ~3 s, pouring ~5 s)
const OKAY := 0.25          # of the fun (duo shift: and the aura) for a long drink poured into the yellow
const ASK_CHANCE := 0.5                    # after a guest without one: about every third asks
const ASK_T := 9.0                         # answer seconds (before stress)

const ID := "bar_shift"
const DURATION := 60.0
const BREAK := 60.0                        # s between two optional shifts
const SLOT := 270.0                        # s of play: the mandatory shift of the night (BABY / NORMAL)
const PRO_SLOT := 420.0                    # PRO: a mandatory one every so many s of play
const WARN := 20.0                         # announced this long before
const REMIND := 30.0                       # s between two reminders while the mandatory one is open and nobody goes
const REST := 90.0                         # a mandatory one starts this long after an optional one the player worked, at the earliest
const MAX_QUEUE := 4
const GIVE_UP := 90.0                      # s of patience before a guest walks off
const ANGRY := 45.0                        # ... before an aggressive hero confronts the player
const BEHIND_K := 0.5                      # patience runs this fast behind the first in line
const LEAVE_GAP := 8.0                     # s: never two walking off together
const MATE_QUEUE := 2                      # a flatmate alone behind the bar: no more than this many come
const HERO_EVERY := Vector2(30.0, 60.0)
const START := Vector2i(1, 2)              # guests in line when a shift starts
const NEXT := Vector2(7.0, 9.0)            # s between two guests joining a line (short when the house is full)
const LULL := Vector2(6.0, 11.0)           # s with nobody new ...
const LULL_AFTER := Vector2i(2, 4)         # ... after every so many who joined
const EMPTY_T := 3.0                       # an empty line does not wait longer for the next one
const RESERVE := 3                         # guests kept waiting at the counter, else more are called over
const PASSER_R := 6.0                      # nobody there: an empty line takes a guest from this close, same room
const HELP_T := {"help": 10.0, "takeover": 16.0}   # s per guest for a flatmate
const POUR_T := 3.0                        # of which they visibly mix the drink
const STOCK := 8
const LOW := 3
const CALL_EVERY := 3.0
const GATHER := 3                           # guests sent to the counter while the ticket waits ...
const GATHER_EVERY := 20.0                 # ... every so many s
const FRONT := Vector3(0.1, 0.0, 1.3)      # bar-local: where guests stand (and the player after leaving)
const BEHIND := Vector3(0.3, 0.0, -0.1)    # bar-local: the bartender's spot
const CUSTOMER_R := 3.5                    # drinkers this close to FRONT can join the line
const QUEUE_HEAD := Vector3(-0.45, 0, 1.2) # bar-local: first in line; it runs along +z (clear of the balcony door)
const QUEUE_STEP := 0.55
const MATE_AT := Vector3(0.78, 0.0, -0.25) # bar-local: the helping flatmate, next to the player
const SHELF_ITEMS := {"shelf_beer": ["beer_crate", "crate_beer", "Take a crate of beer"],
	"shelf_bottles": ["bottle_box", "crate_long", "Take a long drink crate"]}
const CARRY_AT := Vector3(0.28, -0.22, -0.5)
const AWAY := 2.0                          # quick lobby: s with nobody behind the bar until the shift closes
const QUICK_GUESTS := MAX_QUEUE + 2        # ... and the guests who come for a solo shift
const BRING_GAP := 0.6                     # ... one more every so many s

static var _questions := []              # data/bar_talk.json, read once

signal began                             # the shift itself, not just its ticket (posts_job.gd)

var random := true
var jobs: Node
var _bar: Node3D
var _counter_spots: Array[Area3D] = []   # permanent (start / leave / get behind)
var _spots: Array[Node] = []             # only during a shift
var _shelves := {}                       # shelf type -> its hotspots, during a shift
var _orders: Array[Dictionary] = []      # the line: {i (extra, -1 = hero), hero, want, wait, front, anchor, bubble, spot, slot}
var _served := 0
var _wave_t := 0.0                       # until the next guest joins
var _leave_t := 0.0                      # until the next guest may walk off
var _break_t := 0.0                      # the bar is shut after a shift
var _hero_t := 0.0
var _lull := false                       # nobody new until _wave_t is up
var _lull_in := 0                        # joins until the next one
var _remind_at := 0.0                    # jobs._clock of the next reminder
var _duty := false                       # the open ticket / shift is the mandatory one
var _tied := false                       # the player is fixed behind the bar
var _slot := SLOT                        # jobs._clock of the next mandatory shift (INF: none left tonight)
var _warned := false
var _coming: CharacterBody3D = null      # hero walking to the line
var _coming_t := 0.0
var _coming_angry := false
var _arrived := false                    # the hero is at the line, waiting for a lull to pass
var _want_line: Array[Vector3] = []      # world spots of the line
var _mate := ""                          # flatmate behind the bar
var _mate_tries := 0
var _mode := ""                          # "" / "help" / "takeover"
var _mate_here := false
var _mate_from := Vector3.INF            # where they stepped behind the (closed) bar from
var _mate_t := 0.0
var _pouring := false
var _remote := false                     # bar_help() is starting the shift: leave the player where they are
var _beer := STOCK
var _long := STOCK
var _left := 0.0
var _next_long := false
var _shown := ""                         # last step text
var _call_t := 0.0
var _on := false
var _scan := 0.0
var _gather_t := 0.0
var _views := {}                         # the bubbles' drink viewports
var _talk: Node = null                   # the question being asked (a friend's: net/remote_game.gd)
var _serial := 0                         # a closed shift forgets its question
var _streak := 0                         # fast serves in a row
var _best := 0
var _tips := 0
var _since_q := 0                        # drinks since the last question
var _asked := 0
var _used := {}                          # question index -> true: none twice a night
var _history := {}                       # guest -> the drink they had last
var _prev := ""                          # the last drink that went over the counter
var _worker: Node = null                  # who works the running shift
var _away_t := 0.0                        # quick lobby: how long nobody has been behind the bar
var _bring_t := 0.0                       # ... until the next guest of the shift appears
var _keep := false                        # ... solo turns duo: the guests stay
var _board: Node3D                        # co-op: what the other computers show of it
var _acts := 0
var _act: Array = []

func setup(j: Node) -> void:
	jobs = j
	_slot = PRO_SLOT if Settings.difficulty == 2 else SLOT
	Net.mirror.thing("bar_stock", self)
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id != ID:
			return
		if _on:   # closed from outside (F6)
			Net.as_player(_worker, _close)
		_duty = false)
	Net.friend_left.connect(func(peer: int, _name: String) -> void:
		if _on and _worker == Net.player(peer):   # the ticket stays open
			Net.as_player(_worker, _close))
	_bank()
	_views = Bubble.studio(self)
	_draw_studio(true)   # a few frames, see warm_up.gd
	var warm := WarmUp.new()
	warm.views = _views
	add_child(warm)
	for i in 8:
		await get_tree().process_frame
	if not _on:
		_draw_studio(false)

func _find_bar() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "bar_l" and n.is_inside_tree():
			return n as Node3D
	return null

# Before and after the party nobody works the bar.
static func closed() -> bool:
	return Settings.act in [1, 3]

func can_start(_id: String) -> bool:
	return not closed() and _find_bar() != null and not _on and not _duo_open() and (_duty or (_break_t <= 0.0 and not _soon()))

func _player() -> Node:
	return _worker if _on and is_instance_valid(_worker) else Net.who()

func _duo() -> Node:
	return jobs.modules.get("duo_bar")

func _duo_open() -> bool:
	var d := _duo()
	return d != null and d.wants_counter()

# A shift at once for one player of a co-op night (duo_bar_job.open_for: the opening).
func open_for(p: Node) -> bool:
	if _on or _duo_open() or _find_bar() == null:
		return false
	return Net.as_player(p, func() -> bool:
		_duty = true
		var ok: bool = jobs.active.has(ID) or jobs.start(ID)
		if ok:
			_begin()
		else:
			_duty = false
		return ok)

func _field():
	var crowd := get_tree().get_first_node_in_group("crowd")
	return crowd.field if crowd != null else null

# The ticket only.
func start(_id: String) -> void:
	_bar = _find_bar()
	_ensure_counter()
	_gather_t = 0.0
	_ticket_step()

func _ticket_step() -> void:
	jobs.set_step(ID, "Your shift: get behind the bar" if _duty else "People are queueing at the bar", _bar.to_global(FRONT))

# Starts the shift, opening the ticket first if there is none. A dry bar has to be restocked before.
func _open() -> bool:
	if (not _duty and not Settings.quick and (_break_t > 0.0 or _soon())) or _duo_open():
		return false
	var p := _player()
	if _duty and p != null and p.get("_mode") == "two":
		_say_why("Put that down first")
		return false
	if jobs.active.has("restock_bar") or (not jobs.active.has(ID) and not jobs.start(ID)) or _find_bar() == null:
		return false
	_begin()
	return true

# ---------- the mandatory shift ----------

func on_duty() -> bool:   # the mandatory shift is open or running (co-op: the duo shift)
	return (_duty and jobs.active.has(ID)) or (_duo() != null and _duo().on_duty())

func missed() -> bool:   # ... and nobody is behind the bar: costs as much fun as a dead receiver (party.gd fun_rate)
	return (_duty and jobs.active.has(ID) and not _on) or (_duo() != null and _duo().missed())

# Announced or due, not opened yet: no optional shift from here on.
func _soon() -> bool:
	if Net.count() > 1:
		return _duo() != null and _duo().soon()
	return jobs.events and not Settings.practice and jobs._clock >= _slot - WARN

# The mandatory shift is open and the bar empty: say so again and again, it costs as much as a dead receiver.
func _remind() -> void:
	if not (_duty and jobs.active.has(ID) and not _on):
		_remind_at = jobs._clock + REMIND
		return
	var party := get_tree().get_first_node_in_group("party")
	if jobs._clock < _remind_at or jobs.busy or (party != null and not party.hands_free()):
		return
	_remind_at = jobs._clock + REMIND
	_say_why("YOUR BAR SHIFT! Nobody is behind the bar, the party is dying.", 5.0)

# Announces the slot, then opens its ticket (or claims the open one) as soon as it can.
func _tick_slot() -> void:
	_remind()
	if not jobs.events or Settings.practice:
		return
	if Net.count() > 1:   # the duo shift takes its place (duo_bar_job.gd)
		if jobs._clock >= _slot - WARN:
			_slot = _slot + PRO_SLOT if Settings.difficulty == 2 else INF
		return
	var left: float = _slot - jobs._clock
	if left > 0.0:
		if left <= WARN and not _warned and not _duty:
			_warned = true
			_say_why("Your bar shift starts in %d s" % ceili(left), 3.5)
		return
	if not _duty:   # else: still open from the last slot, this one is skipped
		if _on:
			return   # the optional shift is finished first
		if Settings.difficulty == 2 and jobs.mandatory_open() >= jobs.PRO_MANDATORY:
			return   # two receivers are dead: when one of them is back
		if jobs.active.has(ID):
			_duty = true
			jobs.renew(ID)
			_bar = _find_bar()
			if _bar != null:
				_ticket_step()
			var phone: Node = jobs.get_node_or_null("phone")
			if phone != null:
				phone.announce(ID)
		else:
			var party := get_tree().get_first_node_in_group("party")
			if jobs.busy or jobs.locked or jobs.active.has("restock_bar") or (party != null and not party.hands_free()):
				return
			_duty = true
			if not jobs.start(ID):
				_duty = false
				return
	_warned = false
	if Settings.difficulty != 2:
		_slot = INF
	while _slot <= jobs._clock:
		_slot += PRO_SLOT

func _pin() -> void:
	for n: String in ["inventory", "phone"]:
		var mod: Node = jobs.get_node_or_null(n)
		if mod != null and mod.get("open") == true:
			mod.close()
	_tied = true
	jobs.locked = true
	var p := _player()
	if p != null:
		_behind()
		p.set("pinned", true)

func _unpin() -> void:
	if not _tied:
		return
	_tied = false
	jobs.locked = false
	var p := _player()
	if p != null:
		p.set("pinned", false)

func _begin() -> void:
	_bar = _find_bar()
	_ensure_counter()
	_worker = Net.who()
	_on = true
	_shown = ""
	jobs.renew(ID)   # the ticket turns fresh again
	_served = 0
	_wave_t = 0.0
	_leave_t = 0.0
	_hero_t = randf_range(HERO_EVERY.x * 0.6, HERO_EVERY.y * 0.6)
	_left = DURATION
	_next_long = false
	_call_t = 0.0
	_orders.clear()
	_streak = 0
	_best = 0
	_tips = 0
	_since_q = 0
	_asked = 0
	_history.clear()
	_prev = ""
	_away_t = 0.0
	_bring_t = 0.0
	_draw_studio(true)
	if Net.running:
		_act = []
		_board = Node3D.new()
		_bar.get_parent().add_child(_board)
		Net.mirror.add(_board, Board.PATH, {})
	_build_line()
	# one hotspot over the crates against the back wall, a bit larger than their colliders
	_spots.append(Hotspot.make(_bar, Vector3(1.1, 0.62, 0.4), Vector3(-0.02, 0.31, -0.69), _crate, "Take a beer"))
	for k: Node3D in _bar.find_children("Keg*", "Node3D", false, false):
		_spots.append(Hotspot.make(k, Vector3(0.2, 0.32, 0.26), Vector3(0, 0.15, 0.02), _keg.bind(k), "Pour a long drink"))
	for type: String in SHELF_ITEMS:
		_add_shelf(type)
	_stock_changed()
	_lull = false
	_lull_in = randi_range(LULL_AFTER.x, LULL_AFTER.y)
	_join_waiting()
	if not _orders.is_empty() and not _lull:
		_wave_t = _next_gap()
	began.emit()
	if _duty:
		_pin()
	elif not _remote:
		_behind()

# Hotspots on every placed shelf of that type.
func _shelf_spots(type: String) -> Array[Node]:
	var out: Array[Node] = []
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == type:
			out.append(Hotspot.make(n as Node3D, Vector3(1.24, 2.0, 0.5), Vector3(0, 1.0, 0.02), _shelf.bind(type), SHELF_ITEMS[type][2]))
	return out

func _add_shelf(type: String) -> void:
	_drop_shelf(type)
	if _duty:   # tied: nothing to fetch
		return
	_shelves[type] = _shelf_spots(type)
	_spots.append_array(_shelves[type])

func _drop_shelf(type: String) -> void:
	for n in _shelves.get(type, []):
		if is_instance_valid(n):
			_spots.erase(n)
			n.queue_free()
	_shelves.erase(type)

func _shelf_node(type: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == type:
			return n as Node3D
	return null

# Where a flatmate stands at a shelf.
func _shelf_front(type: String) -> Vector3:
	var n := _shelf_node(type)
	return n.global_position + n.global_basis.z * 0.65

# ---------- flatmates ----------

const HELP := {"restock_beer": ["shelf_beer", "crate_beer", "Get beer"],
	"restock_long": ["shelf_bottles", "crate_long", "Get long drinks"]}

func helper_tasks() -> Array:
	var out := []
	if jobs.active.has("restock_bar") or (_duo() != null and _duo()._on):
		return out
	var bar := _find_bar()
	if bar == null:
		return out
	for id: String in HELP:
		var type: String = HELP[id][0]
		var stock := _beer if id == "restock_beer" else _long
		if stock >= STOCK or _held_item() == HELP[id][1] or _shelf_node(type) == null:
			continue
		out.append({"id": id, "label": HELP[id][2], "stops": [
			{"at": _shelf_front(type), "secs": 3.0, "carry": SHELF_ITEMS[type][0]},
			{"at": bar.to_global(FRONT), "secs": 2.0, "carry": ""}]})
	return out

func helper_begin(id: String) -> void:
	if _on:
		_drop_shelf(HELP[id][0])
		_step()

func helper_finish(id: String) -> void:
	if id == "restock_beer":
		_beer = STOCK
	else:
		_long = STOCK
	_bar = _find_bar()
	if _bar == null:
		return
	if _on:
		_add_shelf(HELP[id][0])
		_stock_changed()
	else:
		_look(_beer, _long)

func helper_fail(id: String) -> void:
	if not _on:
		return
	_add_shelf(HELP[id][0])
	_step()

# ---------- a flatmate at the bar ----------

func helper_mode() -> String:
	return _mode

# Seconds the first guest in line has waited.
func queue_wait() -> float:
	return float(_orders[0].wait) if _on and _talk == null and not _orders.is_empty() else 0.0

func _flatmates() -> Node:
	var crowd := get_tree().get_first_node_in_group("crowd")
	return crowd.flatmates if crowd != null else null

func _mate_char() -> CharacterBody3D:
	var f := _flatmates()
	if f == null or _mate == "":
		return null
	if f.has_method("character"):
		return f.character(_mate)
	for m: Dictionary in f.list():
		if m.name == _mate:
			return m.char
	return null

# Not the mandatory one, and none about to begin.
func can_help() -> bool:
	return not _duty and not _duo_open() and (_on or not _soon())

# mode "help" (next to the player), "takeover" (the shift runs without the player) or "stop".
func bar_help(who: String, mode: String) -> bool:
	if mode == "stop":
		_send_off()
		if _on:
			_step()
		return true
	if _duty or _duo_open() or not HELP_T.has(mode):
		return false
	if not _on:
		_remote = true
		var started := _open()
		_remote = false
		if not started:
			return false
	if who != _mate:
		var f := _flatmates()
		if f == null:
			return false
		_send_off()
		_mate = who
		_mate_here = false
		_mate_tries = 0
		_mate_t = 0.0
		if f.has_method("station"):
			var at := _bar.to_global(MATE_AT)
			if not f.station(who, at, at + _bar.global_basis.z, _mate_arrived.bind(who)):
				_mate = ""
				return false
		else:
			_mate_here = true
	_mode = mode
	_step()
	return true

func _mate_arrived(ok := true, who := "") -> void:
	if who != _mate:
		return
	var near := _mate_char()
	if not ok and near != null and near.global_position.distance_to(_bar.to_global(MATE_AT)) < 4.0:
		ok = true   # the queue is in the way: squeeze through
	if ok:   # the closed bar cannot be walked into: step over it, freeze the mind there
		_mate_here = true
		var c := _mate_char()
		if c != null and _brain(c) != null:
			_mate_from = step_behind(c, _bar)
	else:
		var f := _flatmates()
		var at := _bar.to_global(MATE_AT)
		_mate_tries += 1
		if f != null and f.has_method("station") and _mate_tries < 3:
			f.unstation(who)
			if f.station(who, at, at + _bar.global_basis.z, _mate_arrived.bind(who)):
				return
		bar_help(who, "stop")

# Also used by posts_job.gd: a flatmate who has walked up steps over the closed bar and stands there, mind frozen.
# Returns where they stood (give it back to step_out).
func step_behind(c: CharacterBody3D, bar: Node3D) -> Vector3:
	var from := c.global_position
	_brain(c).hold_still(true)
	c.move_dir = Vector3.ZERO
	c.global_position = bar.to_global(MATE_AT)
	c.face(bar.to_global(MATE_AT + Vector3.BACK))
	return from

func step_out(c: CharacterBody3D, from: Vector3) -> void:
	if c != null and from != Vector3.INF:
		c.global_position = from

func _send_off() -> void:
	if _mate == "":
		return
	var f := _flatmates()
	var c := _mate_char()
	if c != null and _pouring:
		c.carry(null)
	step_out(c, _mate_from)
	_mate_from = Vector3.INF
	if f != null and f.has_method("unstation"):
		f.unstation(_mate)
	_mate = ""
	_mode = ""
	_pouring = false

# The flatmate serves the first in line every HELP_T s (pours, then hands it over).
func _mate_works(dt: float) -> void:
	if _mate == "" or not _mate_here:
		return
	var c := _mate_char()
	if c != null and _mate_from != Vector3.INF:   # nobody shoves them out of their place
		c.global_position = _bar.to_global(MATE_AT)
	var head: Dictionary = {} if _orders.is_empty() or _orders[0].get("got", false) else _orders[0]
	var out := not head.is_empty() and _mode == "help" and (_beer if head.want == "beer" else _long) <= 0
	if head.is_empty() or out:
		_mate_t = 0.0
		if _pouring and c != null:
			c.carry(null)
		_pouring = false
		return
	_mate_t += dt
	var f := _flatmates()
	var state: String = f.state(_mate) if f != null and f.has_method("state") else ""
	var need: float = HELP_T[_mode] * (f.TIPSY_WORK if state in ["tipsy", "drunk"] else 1.0)
	if _mate_t >= need - POUR_T and not _pouring and c != null:
		_pouring = true
		var drink: Node3D = Catalog.make("beer_bottle" if head.want == "beer" else "long_drink")
		c.carry(drink)
	if _mate_t < need:
		return
	_mate_t = 0.0
	_pouring = false
	if state == "drunk" and f.botches(_mate):   # botched: the order stays, they pour again
		if c != null:
			c.carry(null)
			c.shrug()
		return
	if c != null:
		c.carry(null)
		c.face(head.anchor.global_position)
		c.hand_over()
	if _mode == "help":   # taking over, they fetch their own supplies (that is why they are slower)
		if head.want == "beer":
			_beer -= 1
		else:
			_long -= 1
		_stock_changed()
	_remember(head)
	_done(head)
	_served += 1
	var party := get_tree().get_first_node_in_group("party")
	if party != null:   # their work: the fun of a served drink without the player's stress or streak
		party.bar_serve(0)
		party.stats["served"] += 1

# ---------- moving the player ----------

func _place(local: Vector3, look_local: Vector3, pitch: float) -> void:
	var p := _player()
	if p == null or not is_instance_valid(_bar):
		return
	var d := _bar.global_basis * look_local
	if not Net.is_local(p):
		p.teleport(_bar.to_global(local) + Vector3(0, 0.02, 0), atan2(-d.x, -d.z))
		return
	p.global_position = _bar.to_global(local) + Vector3(0, 0.02, 0)
	p.rotation.y = atan2(-d.x, -d.z)
	p.cam.rotation.x = pitch
	p.velocity = Vector3.ZERO
	p.kb = Vector3.ZERO

func _behind() -> void:
	_place(BEHIND, Vector3.BACK, -0.25)

func _in_front() -> void:
	_place(FRONT, Vector3.FORWARD, -0.25)

func _inside() -> bool:
	var p := _player()
	return p != null and at_bar(_bar, p)

# p stands behind `bar` (static: a co-op client has no bar module, inventory.gd's swipe down asks here).
static func at_bar(bar: Node3D, p: Node) -> bool:
	var l := bar.to_local(p.global_position)
	return l.x > -0.55 and l.x < 1.1 and l.z > -0.885 and l.z < 0.33 and absf(l.y) < 1.0

# ---------- the counter ----------

# Both legs, 2 cm proud of the bar's colliders and up to y 1.05, so the things on top stay free.
func _ensure_counter() -> void:
	if _counter_spots.size() == 2 and is_instance_valid(_counter_spots[0]) and _counter_spots[0].get_parent() == _bar:
		return
	_counter_spots = [
		Hotspot.make(_bar, Vector3(2.22, 1.05, 0.595), Vector3(0.0, 0.525, 0.6075), _counter, "Start the bar shift"),
		Hotspot.make(_bar, Vector3(0.59, 1.05, 1.215), Vector3(-0.825, 0.525, -0.2775), _counter, "Start the bar shift")]

func _held_item() -> String:
	var p := _player()
	if p == null or p.held == null or not is_instance_valid(p.held):
		return ""
	return str(p.held.get_meta("item", ""))

func _counter() -> void:
	if jobs.busy:
		return
	if jobs.active.has("restock_bar"):
		jobs.modules["restock_bar"].counter()
		return
	if closed():
		return
	if Settings.quick and _duo() != null and not _duo()._on and jobs.active.has("duo_bar"):
		_duo().drop_ticket()   # quick lobby: the solo shift comes first
	if _duo_open():
		_duo().counter()
		return
	if _on and Net.who() != _worker:
		var other := Net.who()
		var crate: String = str(other.held.get_meta("item", "")) if other.held != null and is_instance_valid(other.held) else ""
		if crate.begins_with("crate_"):   # somebody else brings it
			other.take().queue_free()
			_refill(crate)
		elif Settings.quick:
			_join_duo(other)
		elif not _tied and (_mode == "takeover" or not Net.as_player(_worker, _inside)):
			_worker = other   # nobody there: theirs now
			_behind()
		else:
			Net.flash(other, "%s is working the bar" % Net.name_of(_worker), 1.5)
		return
	if not _on:
		if Settings.quick:
			var full := _held_item()
			if full.begins_with("crate_"):   # filling up without a shift
				_player().take().queue_free()
				_refill(full)
			else:
				_open()
		elif not _duty and _soon():
			_say_why("Your bar shift starts in a moment")
		elif not _duty and _break_t > 0.0:
			_say_why("Bar's on a break, %d s" % ceili(_break_t))
		else:
			_open()
		return
	var item := _held_item()
	if item.begins_with("crate_"):
		_player().take().queue_free()
		_refill(item)
		_behind()
	elif _tied:
		return
	elif _inside():
		_in_front()
	else:
		_behind()

# ---------- quick lobby ----------

# The second one at the counter: the solo shift closes without a word, the duo shift opens for both; who waited, waits on.
func _join_duo(other: Node) -> void:
	var first := _worker
	var waiting: Array = _orders.filter(func(o: Dictionary) -> bool: return o.i >= 0).map(func(o: Dictionary) -> int: return o.i)
	_keep = true
	_stop()
	_keep = false
	var d := _duo()
	if d == null or not d.open_for([first, other]):
		return
	var field = _field()
	if field != null:
		for i: int in waiting:
			if field.at_party(i):
				d._add(field, i)

# Close the solo shift and its ticket silently: no result, no "shift over".
func _stop() -> void:
	if _on:
		Net.as_player(_worker, _close)
	_duty = false
	if jobs.active.erase(ID):
		jobs.changed.emit()

# The guests of the running shift (solo and duo): `need` of them in the house.
func bring(dt: float, need: int) -> void:
	_bring_t -= dt
	var field = _field()
	if _bring_t > 0.0 or field == null:
		return
	_bring_t = BRING_GAP
	field.bar_summon(_bar.to_global(FRONT), need, Net.players(), 2 if field.bar_count() < 2 else 1)

func _send_home() -> void:
	var field = _field()
	if field != null and not _keep:
		field.bar_dismiss()

# Somebody is behind the bar, or the shift is left alone for a reason (a crate to be fetched, a flatmate, a game).
func _manned() -> bool:
	if _inside() or _mate != "" or jobs.busy or _beer <= 0 or _long <= 0 or jobs.active.has("restock_bar"):
		return true
	return Net.players().any(func(p: Node) -> bool:
		return p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")).begins_with("crate_"))

# Host, for the player being served: out from behind the bar, whichever shift it is. True if they were behind it.
func leave_bar() -> bool:
	var p := Net.who()
	var d := _duo()
	if d != null and d._on:
		return d.leave(p)
	if not _on or p != _worker or not _inside():
		return false
	if _mate != "":   # the flatmate carries on
		_end_pour()
		if p.held != null and is_instance_valid(p.held) and p.held.has_meta("shift"):
			p.take().queue_free()
		_in_front()
	else:
		_stop()
	return true

# Out of the bar while pouring: the glass goes with it (else the game stays open behind a shift that is gone).
func _end_pour() -> void:
	if jobs.busy and jobs.current != null and str(jobs.current.id) == "pour":
		jobs.current.end(false)

# "Everybody home": every shift closes, its guests leave.
func leave_all() -> void:
	_stop()
	if _duo() != null:
		_duo().stop()

func _refill(crate: String) -> void:
	if crate == "crate_beer":
		_beer = STOCK
	else:
		_long = STOCK
	_stock_changed()

func _process(dt: float) -> void:
	_tick_slot()
	if not _on:
		_break_t = maxf(_break_t - dt, 0.0)
		_scan -= dt
		if _scan <= 0.0:   # offer the shift on a placed bar
			_scan = 1.0
			_bar = _find_bar()
			if _bar != null:
				_ensure_counter()
				if Settings.act == 3:   # (act 1 fills it up here; before.gd switches them off after that)
					for s: Area3D in _counter_spots:
						s.collision_layer = 0
		if jobs.active.has(ID):
			_gather(dt)
		return
	if not is_instance_valid(_worker):
		_close()
		return
	Net.as_player(_worker, _work.bind(dt))

func _work(dt: float) -> void:
	if not is_instance_valid(_bar):
		_finish(false)
		return
	var crate: bool = Net.players().any(func(p: Node) -> bool:
		return p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")).begins_with("crate_"))
	var hint := "Get behind the bar"
	if crate:
		hint = "Restock the bar"
	elif _inside():
		hint = "Leave the bar"
	for s: Area3D in _counter_spots:
		s.set("hint", hint)
		s.collision_layer = 0 if _tied and not crate else Hotspot.LAYER   # tied: in nobody's way
	if _tied:
		var party := get_tree().get_first_node_in_group("party")
		if party != null and party.stage == "ending":
			_unpin()
			return
		if party != null and party.stage == "blackout":
			_finish(false)
			return
		var p := _player()
		# after a confrontation or a fight: back behind the bar
		if p != null and not jobs.busy and not p.frozen and (party == null or party.hands_free()) and not _inside():
			_behind()
	if Settings.quick:
		_away_t = 0.0 if _manned() else _away_t + dt
		if _away_t >= AWAY:
			_stop()
			return
		bring(dt, QUICK_GUESTS)
	if _talk == null:   # a question costs no shift time
		_left = maxf(_left - dt, 0.0)
	if _left <= 0.0 and _talk == null:   # a question at closing time is heard out
		_finish(true)
		return
	var field = _field()
	if field != null:
		_tick_line(field, dt)
		_waves(field, dt)
	_tick_hero(dt)
	_mate_works(dt)
	_step()
	_hud()

# A few guests wait around the counter while the ticket is open.
func _gather(dt: float) -> void:
	_gather_t -= dt
	var field = _field()
	if _gather_t > 0.0 or field == null or not is_instance_valid(_bar):
		return
	_gather_t = GATHER_EVERY
	var front := _bar.to_global(FRONT)
	var n: int = GATHER - field.customers(front, CUSTOMER_R).size()
	if n > 0:
		field.call_to_bar(front, n)

# ---------- the line ----------

# MAX_QUEUE walkable spots from the counter outwards; one that is not walkable is nudged sideways.
func _build_line() -> void:
	_want_line.clear()
	var field = _field()
	for k in MAX_QUEUE:
		var p := _bar.to_global(QUEUE_HEAD + Vector3(0, 0, QUEUE_STEP * k))
		if field != null:
			var grid = field.grids[L.level_at(p.y + 0.1)]
			for dx: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05]:
				var q := _bar.to_global(QUEUE_HEAD + Vector3(dx, 0, QUEUE_STEP * k))
				if grid.walkable(q):
					p = q
					break
		_want_line.append(p)

func _hero_ok(hero: CharacterBody3D) -> bool:
	if hero == null or not is_instance_valid(hero):
		return false
	var crowd := get_tree().get_first_node_in_group("crowd")
	return crowd != null and not crowd.is_gone(hero)

func _brain(hero: Node) -> Node:
	return hero.get_node_or_null("Brain")

# Someone else (a talk, a fight) has taken the hero over.
func _taken(hero: CharacterBody3D) -> bool:
	var b := _brain(hero)
	return b == null or b.talk_on

func _tick_line(field, dt: float) -> void:
	if _talk == null:
		_leave_t -= dt
	for o: Dictionary in _orders.duplicate():
		var gone: bool = not field.at_party(o.i) if o.i >= 0 else (not _hero_ok(o.hero) or _taken(o.hero))
		if gone:
			_drop(o)
			continue
		o.anchor.global_position = field.extra_pos(o.i) if o.i >= 0 else o.hero.global_position
		_tell_sign(o)
		if _talk != null:   # patience stands still during a question
			continue
		o.wait += dt * (1.0 if is_same(o, _orders[0]) else BEHIND_K)
		var angry: bool = o.i < 0 and o.angry
		var bubble: Node = o.bubble
		if is_instance_valid(bubble):
			bubble.urgency = clampf((o.wait / (ANGRY if angry else GIVE_UP) - 0.4) / 0.6, 0.0, 1.0)
		if _leave_t > 0.0:
			continue
		if angry and o.wait >= ANGRY:
			_leave_t = LEAVE_GAP
			_streak_break()
			_angry(o)
		elif o.wait >= GIVE_UP * (2.0 if Settings.practice else 1.0):
			_leave_t = LEAVE_GAP
			_streak_break()
			_done(o)
			_event("unserved")

# Who waits at the counter and can join the line.
func _waiting(field) -> Array:
	var here := Rooms.room_at(_bar.to_global(FRONT))
	return field.customers(_bar.to_global(FRONT), CUSTOMER_R).filter(func(i: int) -> bool:   # not through the balcony wall
		var room := Rooms.room_at(field.extra_pos(i))
		return room == here or not Rooms.is_balcony(room))

func _join_waiting() -> void:
	var field = _field()
	if field == null:
		return
	for i: int in _waiting(field).slice(0, randi_range(START.x, START.y)):
		_join(i, null)

# The nearest free guest in the bar's room, -1: none.
func _passer_by(field) -> int:
	var front := _bar.to_global(FRONT)
	for i: int in field.near(front, PASSER_R):
		if not field._held.has(i) and Rooms.room_at(field.extra_pos(i)) == Rooms.room_at(front):
			return i
	return -1

# One guest after the other joins; a reserve is called over so the line does not run dry.
func _waves(field, dt: float) -> void:
	var here := _waiting(field)
	_call_t -= dt
	if _call_t <= 0.0 and here.size() < RESERVE:
		_call_t = CALL_EVERY
		field.call_to_bar(_bar.to_global(FRONT), RESERVE - here.size())
	if _orders.is_empty() and not _lull:
		_wave_t = minf(_wave_t, EMPTY_T)
	_wave_t -= dt
	var alone := _mate != "" and not working()   # fewer come, the flatmate is not faster
	if _wave_t > 0.0:
		return
	_lull = false
	if _orders.size() >= (MATE_QUEUE if alone else MAX_QUEUE):
		return
	var i: int = here[0] if not here.is_empty() else (_passer_by(field) if _orders.is_empty() else -1)
	if i < 0:
		return
	_join(i, null)
	if not _lull:
		_wave_t = _next_gap()

func _next_gap() -> float:
	var crowd := get_tree().get_first_node_in_group("crowd")
	var full := clampf(float(crowd.head_count()) / 90.0, 0.0, 1.0) if crowd != null else 0.0
	return lerpf(NEXT.y, NEXT.x, full) * randf_range(0.8, 1.2)

# Join the end of the line: extra i, or a hero (i = -1).
func _join(i: int, hero: CharacterBody3D, angry := false) -> void:
	var want := "long" if _next_long else "beer"
	_next_long = not _next_long
	var a: Node3D = Sign.new()
	a.data = {"want": want, "rank": _orders.size(), "urgency": 0.0}
	_bar.get_parent().add_child(a)
	var o := {"i": i, "hero": hero, "want": want, "wait": 0.0, "front": -1.0, "anchor": a, "bubble": null, "spot": null,
		"slot": -1, "angry": angry, "got": false}
	a.global_position = _field().extra_pos(i) if i >= 0 else hero.global_position
	Net.mirror.add(a, Sign.PATH, a.data)
	var bubble := Bubble.new()
	bubble.rank = _orders.size()
	_bar.get_parent().add_child(bubble)
	bubble.setup(want, _views, a)
	o.bubble = bubble
	_orders.append(o)
	_line_up()
	_lull_in -= 1
	if _lull_in <= 0:   # a breather for the player
		_lull_in = randi_range(LULL_AFTER.x, LULL_AFTER.y)
		_lull = true
		_wave_t = randf_range(LULL.x, LULL.y)

# Co-op: the guest's cloud on the other computers.
func _tell_sign(o: Dictionary) -> void:
	if not Net.running or not is_instance_valid(o.bubble):
		return
	var data := {"want": o.want, "rank": o.bubble.rank, "urgency": snappedf(o.bubble.urgency, 0.1)}
	var now := [data, o.anchor.global_position.snapped(Vector3.ONE * 0.1)]
	if now != o.get("sent"):
		o["sent"] = now
		o.anchor.data = data
		Net.mirror.update(o.anchor, data)

# Everyone to their place; only the first can be served.
func _line_up() -> void:
	var field = _field()
	for k in _orders.size():
		var o: Dictionary = _orders[k]
		if is_instance_valid(o.bubble):
			o.bubble.set_rank(k)
		if k == 0 and o.front < 0.0:
			o.front = o.wait
		if k == 0 and o.spot == null and not o.got:
			# only above counter height, so it never steals the counter's ray
			o.spot = Hotspot.make(o.anchor, Vector3(0.65, 0.95, 0.65), Vector3(0, 1.55, 0), _serve.bind(o),
				"Serve " + ("a beer" if o.want == "beer" else "a long drink"))
		if o.slot == k:
			continue
		o.slot = k
		var at: Vector3 = _want_line[k]
		var look := at - _bar.global_basis.z
		if o.i >= 0:
			if field != null:
				field.pin(o.i, at, look)
		elif _hero_ok(o.hero) and _brain(o.hero).has_method("walk_to"):
			_brain(o.hero).walk_to(at, func(_ok: bool) -> void: pass, look)

# Out of the line, without touching the guest.
func _drop(o: Dictionary) -> void:
	_orders.erase(o)
	_pop(o)
	if is_instance_valid(o.anchor):
		o.anchor.queue_free()
	_line_up()

# Out of the line and back to the party.
func _done(o: Dictionary) -> void:
	_drop(o)
	_let_go(o.i, o.hero)

func _let_go(i: int, hero: CharacterBody3D) -> void:
	if i >= 0:
		var field = _field()
		if field != null:
			field.release(i)
	elif _hero_ok(hero):
		var b := _brain(hero)
		if b != null and b.has_method("free_mind"):
			b.free_mind()

func _event(what: String) -> void:
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		party.event(what)

# ---------- heroes in the line ----------

func _tick_hero(dt: float) -> void:
	if _coming != null:
		_coming_t += dt
		if not _hero_ok(_coming) or _taken(_coming):
			_coming = null
		elif _arrived and not _lull and _orders.size() < MAX_QUEUE:
			var h := _coming
			_coming = null
			_join(-1, h, _coming_angry)
		elif _coming_t > 60.0:
			_let_go(-1, _coming)
			_coming = null
		return
	_hero_t -= dt
	if Settings.practice or _lull or _hero_t > 0.0 or _orders.size() >= MAX_QUEUE or _orders.any(func(o: Dictionary) -> bool: return o.i < 0):
		return
	_hero_t = randf_range(HERO_EVERY.x, HERO_EVERY.y)
	call_hero("aggressive" if randf() < 0.5 else "any")

# A hero walks over and joins the line.
func call_hero(kind: String) -> bool:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if not _on or crowd == null or not crowd.has_method("pick_hero"):
		return false
	var hero: CharacterBody3D = crowd.pick_hero(kind)
	if hero == null or _brain(hero) == null or not _brain(hero).has_method("walk_to"):
		return false
	_coming = hero
	_coming_t = 0.0
	_arrived = false
	var at := _want_line[mini(_orders.size(), MAX_QUEUE - 1)]
	_coming_angry = int(_brain(hero).meters.get("aggressive", 1)) >= 4
	_brain(hero).walk_to(at, func(ok: bool) -> void:
		if _coming != hero:
			return
		if not _on:
			return
		if ok:
			_arrived = true   # joins in _tick_hero
		else:
			_coming = null
			_let_go(-1, hero), at - _bar.global_basis.z)
	return true

# Not served: they come round the bar for a word.
func _angry(o: Dictionary) -> void:
	_done(o)   # back to their own mind first, else they return to their place in the line afterwards
	_event("unserved")
	var talk: Node = jobs.get_node_or_null("talk_job")
	if talk != null and talk.has_method("confront"):
		talk.confront(o.hero)

# Only drinks from the shift's own stock count (the free ones on the counter would bypass the meters).
func _serve(o: Dictionary) -> void:
	if _on and Net.who() != _worker:
		Net.flash(Net.who(), "%s is working the bar" % Net.name_of(_worker), 1.5)
		return
	if _held_item().begins_with("crate_"):
		_counter()
		return
	var p := _player()
	if not _orders.has(o):
		return
	if o.got:
		return
	if _held_item() != o.want or not p.held.has_meta("shift"):
		if _held_item() in ["beer", "long"] and _held_item() != o.want:
			_streak_break()
		_say_why("Take one from the bar" if _held_item() == o.want else "They want " + ("a beer" if o.want == "beer" else "a long drink"))
		return
	var okay: bool = p.held.has_meta("okay")
	p.take().queue_free()
	_perform("give", o.anchor.global_position)
	var quick: bool = o.wait - o.front <= QUICK_T
	_served += 1
	_event("served")
	_pay(quick, okay)
	var last: String = _history.get(_who(o), "")
	var prev := _prev
	_remember(o)
	if _wants_question():
		_ask(o, last, prev)
	else:
		_since_q += 1
		_done(o)

# ---------- streak and tips ----------

# The player's own serve: the faster in a row, the more fun and tips. okay: a long drink poured into the yellow, OKAY of the
# fun, no tip, and the streak does not grow.
func _pay(quick: bool, okay := false) -> void:
	var party := get_tree().get_first_node_in_group("party")
	var got: float = party.bar_serve(_streak if quick else 0, OKAY if okay else 1.0) if party != null else 0.0
	_streak = _streak + int(not okay) if quick else floori(_streak / 2.0)
	_best = maxi(_best, _streak)
	var tip := (2 if _streak >= 3 else 1) if quick and not okay else 0
	_tips += tip
	var text := "+%.1f fun" % got
	if _streak > 0:
		text = "x%d  %s" % [_streak, text]
	if okay:
		text = "Just okay.  " + text
	else:
		text = text + "  +%d tip%s" % [tip, "" if tip == 1 else "s"] if quick else "Slow!  " + text
	_say_why(text)
	_hud()

func _streak_break() -> void:
	_streak = 0
	_hud()

# ---------- questions over the counter ----------

func _who(o: Dictionary) -> int:
	return int(o.i) if o.i >= 0 else int(o.hero.get_instance_id())

func _remember(o: Dictionary) -> void:
	_history[_who(o)] = o.want
	_prev = o.want

func _wants_question() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	if _mode == "takeover" or jobs.busy or (party != null and party.stage != ""):
		return false
	if ["restock_beer", "restock_long", "fridge"].any(func(id: String) -> bool: return jobs.claimed.has(id)):
		return false   # somebody is lugging a crate
	if _served < 2:
		return false
	if Settings.practice:
		return _asked == 0
	return _since_q >= 1 and randf() < ASK_CHANCE

static func _bank() -> Array:
	if _questions.is_empty():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUESTIONS))
		if data is Dictionary:
			_questions = data.bar
	return _questions

# A question nobody has heard tonight that fits what has happened; the right answer is shuffled in.
func _question(o: Dictionary, last: String, prev: String) -> Dictionary:
	var all := _bank()
	var waiting := _orders.size() - 1
	var has := {"": true, "last": last != "", "prev": prev != "", "mate": _mode == "help" and _mate != "", "count": true}
	var fits := []
	for k in all.size():
		var e: Dictionary = all[k]
		if has[str(e.get("needs", ""))] and (not Settings.practice or e.get("easy", false)):
			fits.append(k)
	if fits.is_empty():
		return {}
	var open := fits.filter(func(k: int) -> bool: return not _used.has(k))
	if open.is_empty():
		for k: int in fits:
			_used.erase(k)
		open = fits
	# the ones that need a memory only fit now and then: ask them when they can be
	var memory := open.filter(func(k: int) -> bool: return str(all[k].get("needs", "")) in ["last", "prev", "mate"])
	var pick: int = (memory if not memory.is_empty() and randf() < 0.4 else open).pick_random()
	_used[pick] = true
	return _fill_in(all[pick], o.want, last, prev, waiting)

func _fill_in(e: Dictionary, want: String, last: String, prev: String, waiting: int) -> Dictionary:
	var name_of := func(w: String) -> String: return "A beer" if w == "beer" else "A long drink"
	var other := func(w: String) -> String: return "long" if w == "beer" else "beer"
	var wrong_n := range(MAX_QUEUE + 2).filter(func(n: int) -> bool: return n != waiting and absi(n - waiting) <= 3)
	wrong_n.shuffle()
	var words := {"a_drink": name_of.call(want), "an_other": name_of.call(other.call(want)),
		"a_last": name_of.call(last), "a_lastother": name_of.call(other.call(last)),
		"a_prev": name_of.call(prev), "a_prevother": name_of.call(other.call(prev)), "mate": _mate,
		"n": str(waiting), "n1": str(wrong_n[0]), "n2": str(wrong_n[1]), "n3": str(wrong_n[2])}
	var answers: Array = (e.answers as Array).map(func(a: String) -> String: return a.format(words))
	var right: String = answers[0]
	answers.shuffle()
	return {"line": str(e.line).format(words), "q": str(e.q), "answers": answers, "right": answers.find(right),
		"good": str(e.good).format(words), "bad": str(e.bad).format(words)}

# The guest has the drink and stays at the head of the line until the question is done.
func _ask(o: Dictionary, last: String, prev: String) -> void:
	var quiz := _question(o, last, prev)
	var ctx := {"name": "Thirsty guest", "intro": "", "rounds": [quiz], "time": ASK_T}
	var hero: CharacterBody3D = o.hero if o.i < 0 else null
	if hero != null:
		ctx["npc"] = hero
		var talk_job: Node = jobs.get_node_or_null("talk_job")
		if talk_job != null:
			ctx["name"] = talk_job._name_of(hero)
	var g: Node = jobs.play("talk", ctx) if not quiz.is_empty() else null
	if g == null:
		_done(o)
		return
	_since_q = 0
	_asked += 1
	_talk = g
	o.got = true
	_pop(o)
	if is_instance_valid(o.spot):
		o.spot.queue_free()
	var serial := _serial
	await g.finished   # walking away (result.quit) or passing out counts as wrong
	if serial == _serial:
		Net.as_player(_worker, _answered.bind(g, o, hero))

func _answered(g: Node, o: Dictionary, hero: CharacterBody3D) -> void:
	_talk = null
	var right: bool = int(g.result.get("right", 0)) > 0
	_event("bar_good" if right else "bar_bad")
	if right:
		_tips += 2
		_say_why("+2 tips")
		_hud()
	else:
		_streak_break()
	if hero != null and is_instance_valid(hero):
		var how := "laugh" if right else "shrug"
		if hero.has_method(how):
			hero.call(how)
	if _orders.has(o):
		_done(o)

func _pop(o: Dictionary) -> void:
	if is_instance_valid(o.bubble):
		o.bubble.pop()
	o.bubble = null

func _draw_studio(on: bool) -> void:
	for vp: SubViewport in _views.values():
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED

# ---------- sources ----------

# True if the hands are free for a new drink; a drink not from the shift's stock is swapped out.
func _free_hands() -> bool:
	var p := _player()
	if p == null or jobs.busy:
		return false
	if p.held != null and is_instance_valid(p.held) and _held_item() in ["beer", "long"] and not p.held.has_meta("shift"):
		p.take().queue_free()
	if p.held != null:
		_say_why("Hands full")
	return p.held == null

func _say_why(text: String, secs := 1.5) -> void:
	Net.flash(_player(), text, secs)

# Pouring and handing over, seen by the others: here at once, on their computers through the board.
func _perform(kind: String, at: Vector3) -> void:
	if not Net.running:
		return
	Board.act(get_tree(), kind, Net.id_of(_worker), at)
	_acts += 1
	_act = [_acts, kind, Net.id_of(_worker), at]
	_hud()

func _give(n: Node3D, item: String) -> void:
	n.set_meta("item", item)
	n.set_meta("shift", true)
	_player().hold(n, CARRY_AT)

func _crate() -> void:
	if _on and Net.who() != _worker:
		return
	var p := _player()
	if p != null and _held_item() == "beer" and p.held.has_meta("shift"):   # put it back
		p.take().queue_free()
		_beer = mini(_beer + 1, STOCK)
		_stock_changed()
		return
	if not _free_hands():
		return
	if _beer <= 0 and not _duty:
		_say_why("No beer left, get more in the garage")
		_step()
		return
	_beer -= 1
	_give(Catalog.make("beer_bottle"), "beer")
	_stock_changed()

func _keg(k: Node) -> void:
	if _on and Net.who() != _worker:
		return
	var p := _player()
	if p != null and _held_item() == "long" and p.held.has_meta("shift"):   # pour it away
		p.take().queue_free()
		return
	if not _free_hands():
		return
	if _long <= 0 and not _duty:
		_say_why("No long drinks left, get more in the garage")
		_step()
		return
	var g: Node = jobs.play("pour", {"colour": k.colour})
	if g == null:
		return
	_perform("pour", (k as Node3D).global_position)
	var who := p
	var ok: bool = await g.finished
	if not _on or not is_instance_valid(k) or who != _worker:
		return
	if ok or float(g.result.get("amount", 0.0)) > 0.0:   # a spill costs a serving too
		_long -= 1
		_stock_changed()
	if ok and p.held == null:
		_give(long_drink(k.colour, g.result), "long")

# poured: the result of minigames/pour.gd. One from the yellow is marked: it pays less.
static func long_drink(colour: Color, poured: Dictionary) -> Node3D:
	var n := Catalog.make("long_drink", colour)
	if poured.get("okay", false):
		n.set_meta("okay", true)
	return n

# A crate of that shelf straight into the hands (duo_bar_job: taken off a flatmate).
func _give_two(type: String) -> void:
	var p := _player()
	if p == null or (p.held != null and is_instance_valid(p.held)):
		return
	var n := Catalog.make(SHELF_ITEMS[type][0])
	n.set_meta("item", SHELF_ITEMS[type][1])
	n.set_meta("shift", true)
	p.hold_two_handed(n)

func _shelf(type: String) -> void:
	var p := _player()
	if p == null or jobs.busy:
		return
	var item: String = SHELF_ITEMS[type][1]
	var had := _held_item()
	if had.begins_with("crate_"):   # put back; from the other kind of shelf: swap
		p.take().queue_free()
		if had == item:
			return
	elif not _free_hands():
		return
	var n := Catalog.make(SHELF_ITEMS[type][0])
	n.set_meta("item", item)
	n.set_meta("shift", true)
	p.hold_two_handed(n)

# ---------- state ----------

# Kegs filled and beer crates shown according to the stock.
func _look(beer: int, long: int) -> void:
	if Net.running and not Net.client() and _told != [beer, long]:
		_told = [beer, long]
		Net.mirror.push("bar_stock", _told)
	for k: Node in _bar.find_children("Keg*", "Node3D", false, false):
		k.set_level(float(long) / STOCK)
	for c: Node3D in _bar.find_children("BeerCrate*", "Node3D", false, false):
		var idx := int(str(c.name).trim_prefix("BeerCrate"))
		c.visible = beer > idx * 3

func net_apply(d: Array) -> void:   # co-op: what is on a friend's bar
	_bar = _find_bar()
	if _bar != null:
		_look(d[0], d[1])

var _told: Array = []

# The mandatory shift never looks empty (the count may go below 0, _close() levels it).
func _stock_changed() -> void:
	_look(_shown_stock(_beer), _shown_stock(_long))
	_step()
	_hud()

func _shown_stock(n: int) -> int:
	return maxi(n, 1) if _duty else n

func _step() -> void:
	var text := "%s (%d waiting)" % ["Your shift: serve the guests" if _duty else "Serve the guests", _orders.size()]
	if _mode == "takeover":
		text = "%s runs the bar (%d waiting)" % [_mate, _orders.size()]
	elif _mode == "help":
		text = "%s is helping (%d waiting)" % [_mate, _orders.size()]
	var where := _bar.global_position
	var empty := "" if _mode == "takeover" or _duty else ("shelf_beer" if _beer <= 0 else ("shelf_bottles" if _long <= 0 else ""))
	if empty != "":
		text = "No %s left: get more in the garage" % ("beer" if _beer <= 0 else "long drinks")
		for n: Node in get_tree().get_nodes_in_group("furniture"):
			if n.get_meta("type", "") == empty:
				where = (n as Node3D).global_position
				break
	for id: String in HELP:
		if not _duty and jobs.claimed.has(id):
			text = "%s is on it (%s)" % [jobs.claimed[id], "beer" if id == "restock_beer" else "long drinks"]
			where = _bar.global_position
	var shown := "%s %s" % [text, where]
	if shown != _shown or str(jobs.active.get(ID, {}).get("step", "")) != text:
		_shown = shown
		jobs.set_step(ID, text, where)

# For the tutorial's guide: fill up, take what the first in line wants, serve.
func guide_targets(_id: String) -> Array:
	if not _on:
		return _counter_spots.slice(0, 1)
	var item := _held_item()
	if item.begins_with("crate_"):
		return _counter_spots.slice(0, 1)
	if _orders.is_empty() or _orders[0].spot == null or _orders[0].got:
		return [{"label": "Wait for the next customer"}]
	var want: String = _orders[0].want
	if item == want:
		return [_orders[0].spot]
	var type := "shelf_beer" if want == "beer" else "shelf_bottles"
	if not _duty and (_beer if want == "beer" else _long) <= 0:
		return (_shelves.get(type, []) as Array).slice(0, 1)
	var source := "Take a beer" if want == "beer" else "Pour a long drink"
	for s: Node in _spots:
		if is_instance_valid(s) and str(s.get("hint")) == source:
			return [s]
	return []

# party.long_scene(): the player themself is busy behind the bar.
func working() -> bool:
	if _duo() != null and _duo().working():
		return true
	return _on and _mode != "takeover" and is_instance_valid(_bar) and _inside() and (not Net.running or Net.who() == _worker)

func _hud() -> void:
	var meters := {"job": ID, "beer": _shown_stock(_beer), "long": _shown_stock(_long), "max": STOCK, "served": _served,
		"time": _left, "tips": _tips, "streak": _streak} if _on else {}
	var mine := not Net.running or Net.is_local(_worker)
	var hud := jobs.get_node_or_null("hud")
	if hud != null and not (_duo() != null and _duo()._on):
		hud.set_bar(meters if mine else {})
	if _on and is_instance_valid(_board):
		meters.time = ceilf(_left)
		var data := {"ids": [Net.id_of(_worker)], "bar": meters,
			"look": [float(meters.beer) / STOCK, float(meters.long) / STOCK], "act": _act}
		if data != _board.get_meta("sent", {}):
			_board.set_meta("sent", data)
			Net.mirror.update(_board, data)

# Time is up (or the bar is gone). A shift the flatmate took over counts as their work.
func _finish(ok: bool) -> void:
	var by_mate := _mode == "takeover"
	var free := not _duty and not by_mate and ok
	_close()
	if free and _slot < INF:   # not straight from one into the next
		_slot = maxf(_slot, jobs._clock + REST)
		_warned = false
	var extra := "" if _best < 2 else ", best streak x%d" % _best
	_say_why("SHIFT OVER - %d drinks, %d tips%s" % [_served, _tips, extra], 3.5)
	jobs.by_helper = by_mate
	jobs.complete(ID, ok)
	jobs.by_helper = false

func _close() -> void:
	var p := _player()
	var was_inside: bool = p != null and is_instance_valid(_bar) and _inside()
	_on = false
	var passed_out: bool = get_tree().get_first_node_in_group("party") != null \
			and get_tree().get_first_node_in_group("party").stage == "blackout"
	_unpin()
	_beer = maxi(_beer, 0)
	_long = maxi(_long, 0)
	_break_t = 0.0 if Settings.practice else BREAK
	_serial += 1
	var talk := _talk
	_talk = null
	if is_instance_valid(talk):   # cut short in the middle of a question: it goes with the shift
		talk.end(false)
	if Settings.quick:
		_end_pour()
	_send_off()
	for o: Dictionary in _orders.duplicate():
		_done(o)
	if _coming != null:
		_let_go(-1, _coming)
		_coming = null
	if Settings.quick:
		_send_home()
	for n: Node in _spots:
		if is_instance_valid(n):
			n.queue_free()
	_spots.clear()
	_shelves.clear()
	# the shift's drinks go; a crate fetched for the restock or the fridge job stays in the arms
	if p != null and p.held != null and is_instance_valid(p.held) and p.held.has_meta("shift") \
			and not (_held_item() == "crate_beer" and jobs.active.has("fridge")):
		p.take().queue_free()
	if is_instance_valid(_bar):
		_look(_beer, _long)
		for s: Area3D in _counter_spots:
			if is_instance_valid(s):
				s.set("hint", "Start the bar shift")
				s.collision_layer = Hotspot.LAYER
		if was_inside and not p._sitting and not passed_out:
			_in_front()
	_draw_studio(false)
	_hud()
	if is_instance_valid(_board):
		_board.queue_free()
	_board = null
	_scan = 0.0
