# Act 1, "before": the flat is made ready (see acts.gd). Tasks: the furniture (haul.gd), the two game tables, the bar stock
# (the restock job as at the party) and the locked rooms. Beside them the DJs build their gear (dj_setup.gd) and flatmates clear
# the small things away (crew.gd) and now and then take a chair. Everything done: the front door ends the act early.
# Co-op: the rules run on the host; a client only builds what is seen (DJ gear, decor).
extends Node

const DjSetup = preload("res://scripts/acts/dj_setup.gd")
const Crew = preload("res://scripts/acts/crew.gd")
const ToClear = preload("res://scripts/acts/to_clear.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Rooms = preload("res://scripts/rooms.gd")

const W := {"furniture": 0.4, "tables": 0.2, "stock": 0.2, "locks": 0.2}
const CREW_SECS := 130.0                 # the small things are gone by then
const CHAIRS := 2                        # at most so many chairs does a flatmate take over
const CHAIR_AT := Vector2(45.0, 50.0)    # s: the first try, then every ...

var acts: Node
var dj: Node
var crew: Node
var to_clear: Node
var _door: Area3D
var _seen := ""
var _t := 0.0
var _poll := 0.0
var _chair_t := CHAIR_AT.x
var _chairs := 0

func setup(a: Node) -> void:
	acts = a
	dj = DjSetup.new()
	dj.name = "DjSetup"
	add_child(dj)
	dj.setup(acts)   # in this very frame: the opening's last picture has no DJ gear and no show
	crew = Crew.new()
	crew.name = "Crew"
	add_child(crew)
	crew.setup(acts, false, CREW_SECS)
	to_clear = ToClear.new()
	to_clear.name = "ToClear"
	add_child(to_clear)
	to_clear.setup(acts)
	if Net.client():
		return
	var jobs: Node = acts.main.get_node("Jobs")
	var bar: Node = jobs.modules.get("bar_shift")
	if bar != null:
		bar._beer = 0
		bar._long = 0
		jobs.start("restock_bar")
	acts.haul.refused.connect(_clear_room)
	for d: Node in get_tree().get_nodes_in_group("house_doors"):
		if "" in d.rooms and "0:Entrance" in d.rooms:
			var w: float = absf(d.to_local(d.centre).x) * 2.0
			_door = Hotspot.make(d, Vector3(w - 0.1, 1.9, 0.4), Vector3(w * 0.5, 1.0, 0), _ready_now, "Ready for the party")
			_door.set_meta("glow", [])
			_door.collision_layer = 0
			break

# Bar crates still to bring: "beer", "long".
func _missing() -> Array:
	var jobs: Node = acts.main.get_node("Jobs")
	return jobs.modules["restock_bar"]._missing if jobs.active.has("restock_bar") else []

# [[units done, units of all], tables done {id: bool}, rooms locked, rooms]
func _state() -> Dictionary:
	var out := {"n": 0, "of": 0, "units": 0, "all": 0, "locked": 0}
	for id: int in acts.haul.pieces:
		if id in acts.haul.TABLES:
			continue
		var p: Dictionary = acts.haul.pieces[id]
		out.of += 1
		out.all += int(p.units)
		if p.done:
			out.n += 1
			out.units += int(p.units)
	var rooms: Array = acts.haul.lockable()
	out.rooms = rooms.size()
	out.locked = rooms.filter(func(k: String) -> bool: return acts.haul.locked(k)).size()
	return out

func _table(id: int) -> int:
	return int(acts.haul.pieces.has(id) and acts.haul.pieces[id].done and not acts.haul.in_hands(id))

func todo() -> Array:
	var s := _state()
	var out := [
		{"id": "furniture", "text": "Clear the living room (attic)", "n": s.n, "of": s.of},
		{"id": "pong", "text": "Beer pong table: living room to ground floor hallway", "n": _table(430), "of": 1},
		{"id": "cage", "text": "Rage cage table: garage to 1st floor hallway", "n": _table(431), "of": 1},
		{"id": "stock", "text": "Stock the bar: garage to balcony, 1st floor", "n": 2 - _missing().size(), "of": 2},
		{"id": "locks", "text": "Lock the rooms: all floors", "n": s.locked, "of": s.rooms}]
	if out.all(func(t: Dictionary) -> bool: return t.n >= t.of):
		out.append({"id": "ready", "text": "Ready for the party: front door", "n": 0, "of": 1})
	return out

func done() -> float:
	var s := _state()
	return W.furniture * float(s.units) / maxf(s.all, 1.0) + W.tables * (_table(430) + _table(431)) * 0.5 \
		+ W.stock * (2 - _missing().size()) * 0.5 + W.locks * float(s.locked) / maxf(s.rooms, 1.0)

# The front door offers "ready". Alone not with something in the hands; in co-op the click says so.
func _all_done() -> bool:
	return (Net.running or acts.haul.carrying == 0) and todo().back().id == "ready"

func _ready_now() -> void:
	if not _all_done():
		return
	if not acts.haul.carries.is_empty():
		Net.flash(Net.who(), "Somebody is still carrying something", 2.0)
		return
	acts.end()

func _process(dt: float) -> void:
	if not acts.running or Net.client():
		return
	_t += dt
	_poll -= dt
	if _t >= _chair_t and _chairs < CHAIRS:
		_chair_t += CHAIR_AT.y
		_offer_chair()
	if _poll > 0.0:
		return
	_poll = 0.4
	var now := str(todo())
	if now != _seen:
		_seen = now
		acts.changed.emit()
	if _door != null:
		_door.collision_layer = Hotspot.LAYER if _all_done() else 0
	if _missing().is_empty():   # no bar shift before the party
		var bar: Node = acts.main.get_node("Jobs").modules.get("bar_shift")
		if bar != null:
			for s: Area3D in bar._counter_spots:
				if is_instance_valid(s):
					s.collision_layer = 0

func _offer_chair() -> void:
	for id: int in acts.haul.pieces:
		var p: Dictionary = acts.haul.pieces[id]
		if not p.heavy and not p.done and not acts.haul.in_hands(id) and crew.take_piece(id):
			_chairs += 1
			return

# A door does not lock while somebody is in there: idle flatmates walk out of the rooms.
func _clear_room(why: String) -> void:
	var fm: Node = acts.main.get_node("Crowd").flatmates
	if fm == null or why != "Somebody is still in there":
		return
	for who: String in fm.everybody():
		var c: Node3D = fm.character(who)
		for key: String in acts.haul.lockable():
			if fm.busy(who) or acts.is_busy(who):
				break
			if Rooms.room_at(c.global_position) == key or c.global_position.distance_to(acts.haul._doors[key][0].centre) < 1.6:
				var to := Rooms.centre("%d:Hallway" % Rooms.level_of(key))
				if fm.station(who, to, to, func(_ok: bool) -> void: fm.unstation(who)):
					break

func finish() -> void:
	to_clear.finish()
	dj.finish()
	crew.finish()
	for id: int in acts.haul.pieces:
		if acts.haul.in_hands(id):   # still in somebody's hands when time is up: not brought anywhere
			acts.haul.pieces[id].room = ""
			acts.haul.pieces[id].done = false
	var missing := _missing()
	acts.to_party(done(), {"beer": not "beer" in missing, "long": not "long" in missing})
