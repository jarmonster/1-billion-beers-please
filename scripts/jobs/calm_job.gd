# Job "calm": a playing room has reached volume 10 (BLAST), so the neighbours come and the player is told what to do about
# it: turn the music down to GOAL, close the windows. The step always names what is still open; done when every playing room
# is at GOAL or lower and the windows are shut. The police end it.
# The job begins with the neighbours at the front door (neighbours_job.gd). Phases: "door" (talk to them, WAIT s),
# "down" (they wait there for the house to be quiet, DOWN s), "plain" (nobody at the door: they were here a moment ago,
# or left angry; no clock). All times x party.patience(); they stand still while the player is tied up or a flatmate is on it.
extends Node

const Sfx = preload("res://scripts/sfx.gd")

const Rooms := preload("res://scripts/rooms.gd")
const Garage := preload("res://scripts/garage.gd")
const NET := ["knob"]        # what a client may call (minigames/volume.gd)
const ID := "calm"
const MUSIC := "calm_music"  # helper task
const TALK := "calm_talk"    # helper task while nobody has spoken to the neighbours
const WAIT := 45.0           # s they wait at the door to be talked to
const DOWN := 90.0           # s they give you to turn it down ...
const CHEEKY := 0.6          # ... times this after a cheeky answer
const CHEEKY_DANGER := 4.0
const ANGRY_DANGER := 12.0
const DANGER_CAP := 85.0     # their anger alone never fetches the police
const BLAST := 9.95          # volume (0-10) that fetches them
const PAUSE := 30.0          # s after a visit before they can come again
const GOAL := 5.0            # volume to get back down to
const SLACK := 0.05          # it creeps up by itself: still "5.0" on the knob
const AGAIN := 7.0           # _todo_rooms()
const HELPER_SETS := 4.0     # a flatmate turns it lower, so it stays done while the windows are shut
const NAMES := {"2:Living room": "attic", "1:Room 5": "Nico's room"}

var random := false
var jobs: Node
var _quiet := {}             # rooms turned down in this visit
var _on := false
var _wait := 0.0
var _t := 0.0
var _todo: Array = []        # the helper's rooms, one per stop
var _linked := false
var _phase := ""
var _left := 0.0             # s of patience left ("door" / "down")
var _nagged := false
var _by: Node                # who did something about it last: their aura

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_on = false
			_wait = PAUSE
			_phase = ""
			var nb := _neighbours()
			if nb != null and nb.is_here():
				if _ok:
					_flash("Neighbours: Thank you. Good night.", 4.0)
				nb.leave(_ok))

func _neighbours() -> Node:
	return jobs.get_node_or_null("neighbours_job")

func _flash(text: String, secs := 4.0) -> void:
	Net.flash(null, text, secs)

# A knob turned or a window clicked, by the one who did it.
func acted_by(p: Node) -> void:
	_by = p

func knob(key: String, v: float) -> void:
	if not NAMES.has(key) or _sound() == null or not is_finite(v):
		return
	_by = Net.who()
	if not Net.is_local(_by):
		_sound().set_volume(key, v)

func at_door() -> bool:   # the neighbours stand there
	return _phase in ["door", "down"]

func _add_danger(amount: float) -> void:
	_party().add("danger", clampf(DANGER_CAP - _party().danger, 0.0, amount))

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _sound() -> Node:
	var p := _party()
	return p.get_node_or_null("sound") if p != null else null

# The playing rooms (a dead receiver is silent) above `volume`.
func _loud(volume := GOAL + SLACK) -> Array:
	var s := _sound()
	return [] if s == null else NAMES.keys().filter(func(k: String) -> bool: return s.loud(k) > 0.0 and s.volume[k] >= volume)

# The rooms still to be turned down. One that was at GOAL counts as done until it has crept up to AGAIN: there is time
# to walk to the other room and the windows.
func _todo_rooms() -> Array:
	var loud := _loud()
	for k: String in NAMES:
		if not loud.has(k):
			_quiet[k] = true
		elif float(_sound().volume[k]) > AGAIN:
			_quiet.erase(k)
	return loud.filter(func(k: String) -> bool: return not _quiet.has(k))

# The kitchen's only while its door is unlocked: nobody fetches the key for a window.
func _windows() -> Array:
	var door := get_tree().get_first_node_in_group("kitchen_door")
	return get_tree().get_nodes_in_group("windows").filter(func(w: Node) -> bool:
		return w.open and (w.key != "0:Kitchen" or door == null or bool(door.unlocked)))

func can_start(_id: String) -> bool:
	return not _on and not (_windows().is_empty() and _loud().is_empty())

func start(_id: String) -> void:
	_on = true
	_by = null
	_quiet = {}
	var nb := _neighbours()
	if nb != null:
		_phase = "door"
		_left = WAIT
		_nagged = false
		if not nb.talked.is_connected(_talked):
			nb.talked.connect(_talked)
		nb.visit()
	else:
		_phase = "plain"
		jobs.active[ID].title = "Calm the house down"
	_step()

func _talked(cheeky: bool) -> void:
	if not _on or _phase != "door":
		return
	_by = Net.who()
	_phase = "down"
	_left = DOWN * (CHEEKY if cheeky else 1.0)
	_nagged = false
	if cheeky:
		_add_danger(CHEEKY_DANGER)
	_step()

# Waited long enough: off they go, and from here it is the old way towards the police.
func _angry() -> void:
	_phase = "plain"
	_neighbours().leave(false)
	_add_danger(ANGRY_DANGER)
	Sfx.growl(self)
	_flash("Neighbours: That's it. We are not asking again.", 5.0)
	_step()

func _clock(dt: float) -> void:
	var nb := _neighbours()
	if nb == null or not nb.is_here():
		return
	if _on and _phase != "plain" and not _party().raided:   # they are standing there: nobody calls the police yet
		_party().danger = minf(_party().danger, DANGER_CAP)
	if not _on or Net.players().all(func(p: Node) -> bool: return Net.state(p).locked) or jobs.claimed.has(TALK) or jobs.claimed.has(MUSIC) or (_phase == "door" and not nb.arrived()):
		return
	_left -= dt / _party().patience()
	if _left <= 0.0:
		_angry()
	elif not _nagged and _left < (WAIT if _phase == "door" else DOWN) * 0.3:
		_nagged = true
		nb.gesture()
		_flash("The neighbours are losing patience.", 3.0)

# For the tutorial's guide.
func guide_targets(_id: String) -> Array:
	if _phase == "door":
		return _neighbours().targets()
	var out: Array = []
	for k: String in _todo_rooms():
		var spot: Variant = _sound()._spots.get(k)
		if spot != null:
			out.append(spot)
	out.append_array(_windows())
	return out

# The knob of that room (mixer / receiver).
func _knob(key: String) -> Vector3:
	var s := _sound()
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == s.SETS[key][0] and Rooms.room_at((n as Node3D).global_position) == key:
			return (n as Node3D).global_position
	return Rooms.centre(key)

func _step() -> void:
	var loud := _todo_rooms()
	var windows := _windows()
	if loud.is_empty() and windows.is_empty():
		Net.as_player(_by, func() -> void:
			_party().event("calmed")
			jobs.complete(ID, true))
		return
	if _phase == "door":
		var door: Vector3 = _neighbours().DOOR
		if jobs.active[ID].step != "Talk to them" or jobs.active[ID].where != door:
			jobs.set_step(ID, "Talk to them", door)
		return
	var text := ""
	var where := Vector3.INF
	if not loud.is_empty():
		text = "Turn the music down to %d: %s" % [int(GOAL), " and ".join(loud.map(func(k: String) -> String: return NAMES[k]))]
		where = _knob(loud[0])
	if not windows.is_empty():
		var w := "%d window%s" % [windows.size(), "" if windows.size() == 1 else "s"]
		text = "Close %s" % w if text == "" else text + ", close " + w
		if where == Vector3.INF:
			var p := Net.who() as Node3D
			for n: Node3D in windows:
				if where == Vector3.INF or (p != null and n.at.distance_to(p.global_position) < where.distance_to(p.global_position)):
					where = n.at
	if jobs.active[ID].step != text or jobs.active[ID].where != where:
		jobs.set_step(ID, text, where)

func _process(dt: float) -> void:
	var party := _party()
	if party == null or Garage.all_busy():
		return
	if not _linked:
		_linked = true
		party.limit.connect(func(meter: String) -> void:
			if meter == "danger" and _on:   # too late, the police are coming
				jobs.complete(ID, false))
	var idle: bool = Net.players().any(func(p: Node) -> bool: return Net.as_player(p, func() -> bool: return party.stage == ""))
	if idle:
		_clock(dt * party.time_k)
	_t -= dt
	_wait -= dt
	if _t > 0.0 or not Net.players().any(func(p: Node) -> bool: return party.hands_free(p)):
		return
	_t = 0.5
	if _on:
		_step()
	elif idle and jobs.events and _wait <= 0.0 and not jobs.locked and not _loud(BLAST).is_empty():
		jobs.start(ID)

# ---------- flatmates ----------
# One turns the music down (this task), another can shut the windows meanwhile (the phone's own "close the windows" order):
# the whole house is too far for one. The player's step keeps showing what is left.

func helper_tasks() -> Array:
	var stops := []
	var door := _on and _phase == "door"
	if door:
		stops.append({"at": _neighbours().INSIDE, "secs": 4.0, "carry": ""})
	if _on:
		for k: String in _todo_rooms():
			stops.append({"at": _knob(k), "secs": 3.0, "carry": ""})
	if stops.is_empty():
		return []
	return [{"id": TALK, "label": "Talk to the neighbours and turn it down", "stops": stops} if door
		else {"id": MUSIC, "label": "Turn the music down", "stops": stops}]

func helper_begin(_id: String) -> void:
	_todo = _todo_rooms()

# A flatmate at the door is polite.
func _mate_talks() -> void:
	if _on and _phase == "door":
		_neighbours().hush()
		_talked(false)

func helper_step(id: String, i: int) -> void:
	if id == TALK:
		if i == 0:
			_mate_talks()
			return
		i -= 1
	if i < _todo.size():
		_sound().set_volume(_todo[i], minf(_sound().volume[_todo[i]], HELPER_SETS))

func helper_finish(id: String) -> void:
	if id == TALK:
		_mate_talks()
	for i in _todo.size():
		helper_step(MUSIC, i)
	if _on:
		_step()

func helper_fail(_id: String) -> void:
	pass
