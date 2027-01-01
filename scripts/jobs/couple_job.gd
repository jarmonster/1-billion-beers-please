# Job "couple": two guests lock themselves in a bathroom. They come out after 3 to 5 knocks. The bathrooms are taken half of
# the time, so the two wait for the next free one (_hunt) instead of giving up. Until both are in there with the door locked
# there is no task yet (hold_back); only the tutorial shows it from the start.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Rooms := preload("res://scripts/rooms.gd")
const L := preload("res://scripts/house_layout.gd")
const Garage := preload("res://scripts/garage.gd")
const ID := "couple"
const KNOCK_T := 1.1   # s one knock takes
const GIVE_UP := 300.0 # s after locking: they come out on their own
const NO_SHOW := 90.0  # s to get there and lock
const LINES := ["Occupied!", "Two minutes!", "Is that the queue again?", "*muffled giggling*", "We're... fixing the tap!",
	"Go away, Kevin!", "*shh!* ... *giggle*", "Almost done... brushing our hair!"]

var random := true
var jobs: Node
var _key := ""
var _hunt := false      # started, still without a bathroom
var _try_t := 0.0
var _locked := false
var _spot: Node3D       # anchor at the door, holds the hotspot
var _hint: Node
var _door := Vector3.ZERO   # floor point outside the door
var _knocks := 0
var _need := 4
var _last := -100.0
var _time := 0.0
var _said := -1
var _linked := false
var _knock_t := 0.0     # flatmate knocking

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_clear())

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _free_rooms() -> Array:
	var c := _crowd()
	var out := []
	if c == null or not c.has_method("couple_start") or not c.has_method("bathroom_door"):
		return out
	var party := get_tree().get_first_node_in_group("party")
	var crying: bool = party != null and party.meltdown
	for t: Dictionary in c.toilets():
		if not c.clogged(t.key) and not c.bathroom_occupied(t.key) and not (crying and t.key == "1:Bathroom"):   # the shower is there
			out.append(t.key)
	return out

func can_start(_id: String) -> bool:
	var c := _crowd()
	if _locked:   # they are in: now it is a task
		return not jobs.active.has(ID)
	return _key == "" and not _hunt and c != null and c.has_method("couple_start") \
		and c.toilets().any(func(t: Dictionary) -> bool: return not c.clogged(t.key))

func _where() -> String:
	return ["ground floor", "1st floor", "attic"][clampi(Rooms.level_of(_key), 0, 2)]

# Two are looking for a bathroom or on their way in.
func under_way() -> bool:
	return (_hunt or _key != "") and not _locked

func call_off() -> void:
	if under_way() and not jobs.active.has(ID):
		_clear()

func _set_off() -> void:
	var c := _crowd()
	if not _linked and c.has_signal("couple_ready"):
		_linked = true
		c.couple_ready.connect(_ready_in)
	_locked = false
	_time = 0.0
	_try_t = 0.0
	_hunt = true

func hold_back(_id: String) -> bool:
	if _locked or (Settings.practice and Settings.act == 0 and not Settings.quick):
		return false
	_set_off()
	_seek()
	return true

func start(_id: String) -> void:
	if _locked:
		_lock_in()
		return
	_set_off()
	var c := _crowd()
	var at := Vector3.INF   # a place from the start, also while every bathroom is taken
	for t: Dictionary in c.toilets():
		if not c.clogged(t.key):
			at = _inside(str(t.key))
			break
	jobs.set_step(ID, "Two guests are sneaking off", at)
	_seek()

func _seek() -> void:
	var c := _crowd()
	var rooms := _free_rooms()
	rooms.shuffle()
	for key: String in rooms:
		_key = key
		if c.couple_start(key):
			_hunt = false
			_time = 0.0
			jobs.set_step(ID, "Two guests are sneaking off (%s)" % _where(), _inside(key))
			return
	_key = ""

func _ready_in(key: String) -> void:
	if key != _key or _locked:
		return
	_locked = true
	if jobs.active.has(ID):
		_lock_in()
	elif not jobs.start(ID):
		_clear()

func _lock_in() -> void:
	_time = 0.0
	_knocks = 0
	_need = randi_range(3, 5)
	_last = -100.0
	jobs.active[ID].at = jobs.get("_clock")   # it counts from when the door is locked
	_door = _crowd().bathroom_door(_key)
	_offer()
	jobs.set_step(ID, "Knock on the bathroom door (%s)" % _where(), _inside(_key))

# The ticket's place: just inside the door, so it says the bathroom and not the hallway before it.
func _inside(key: String) -> Vector3:
	var at: Vector3 = _crowd().bathroom_door(key)
	var r := Rooms.rect(key)
	return Vector3(clampf(at.x, r[0] + 0.1, r[2] - 0.1), at.y, clampf(at.z, r[1] + 0.1, r[3] - 0.1))

# The door itself: the nearest point of the bathroom's edge to the point outside it.
func _offer() -> void:
	_drop()
	var r := Rooms.rect(_key)
	var edge := Vector2(clampf(_door.x, r[0], r[2]), clampf(_door.z, r[1], r[3]))
	var out := Vector2(_door.x, _door.z) - edge
	_spot = Node3D.new()
	jobs.get_parent().add_child(_spot)
	_spot.global_position = Vector3(edge.x, L.base(Rooms.level_of(_key)), edge.y)
	var size := Vector3(0.5, 2.0, 1.2) if absf(out.x) > absf(out.y) else Vector3(1.2, 2.0, 0.5)
	_hint = Hotspot.make(_spot, size, Vector3(0, 1.1, 0), _knock, "Knock")

func _drop() -> void:
	if _spot != null and is_instance_valid(_spot):
		_spot.queue_free()
	_spot = null

func _knock_sound() -> void:
	Garage.sfx(get_tree(), "knock", _door + Vector3(0, 1.2, 0))

func _say(text: String, secs := 2.2) -> void:
	Net.flash(Net.who(), text, secs)

func _line() -> String:
	var i := randi() % LINES.size()
	if i == _said:
		i = (i + 1) % LINES.size()
	_said = i
	return LINES[i]

func _knock() -> void:
	if not _locked or _time - _last < KNOCK_T:   # still knocking
		return
	var p := Net.who()
	if p != null and p.has_method("knock"):
		p.knock()
	_knock_sound()
	_last = _time
	_knocks += 1
	if _knocks >= _need:
		_say("\"Okay, okay... we're coming out.\"", 3.0)
		_end(true)
	else:
		_say("\"%s\"" % _line())

func _end(ok: bool) -> void:
	if jobs.active.has(ID):
		jobs.complete(ID, ok)
	else:   # never got there: nobody knew
		_clear()

func _clear() -> void:
	_drop()
	var c := _crowd()
	if _key != "" and c != null and c.has_method("couple_end"):
		c.couple_end()
	_key = ""
	_hunt = false
	_locked = false

func _process(dt: float) -> void:
	if is_instance_valid(_hint):   # no hint while a knock is still going: a click does nothing then
		_hint.set("hint", "" if _time - _last < KNOCK_T else "Knock")
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		dt *= party.time_k
	var tied: bool = Garage.all_busy()
	if _hunt and not tied:
		_time += dt
		_try_t -= dt
		if _time > NO_SHOW:
			_end(false)
		elif _try_t <= 0.0:
			_try_t = 0.3
			_seek()
	if _key == "" or tied:
		return
	_time += dt
	if not _locked:
		if _time > NO_SHOW:
			_end(false)
		return
	if _time > GIVE_UP:
		_end(false)
		return
	if jobs.claimed.has(ID):
		_helper_knocks(dt)

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if _key == "" or not _locked:
		return []
	return [{"id": ID, "label": "Knock on the bathroom", "stops": [{"at": _door, "secs": 18.0, "carry": ""}]}]

func helper_begin(id: String) -> void:
	_drop()
	_knock_t = 0.0
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _inside(_key))

func _helper_knocks(dt: float) -> void:
	var c := _crowd()
	if c.get("flatmates") == null or not c.flatmates.has_method("character"):
		return
	var who: CharacterBody3D = c.flatmates.character(str(jobs.claimed[ID]))
	if who == null or who.velocity.length() > 0.1 or who.global_position.distance_to(_door) > 1.6:
		return
	_knock_t -= dt
	if _knock_t <= 0.0 and who.has_method("knock") and not who.busy():
		_knock_t = 4.0
		who.knock()
		_knock_sound()

func helper_finish(_id: String) -> void:
	if _key != "":
		_end(true)

func helper_fail(_id: String) -> void:
	if _key != "" and _locked:
		_offer()
		jobs.set_step(ID, "Knock on the bathroom door (%s)" % _where(), _inside(_key))
