# Job "couple": two guests lock themselves in a bathroom. They come out after 3 to 5 knocks. The bathrooms are taken half of
# the time, so the two wait for the next free one (_hunt) instead of giving up.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Rooms := preload("res://scripts/rooms.gd")
const L := preload("res://scripts/house_layout.gd")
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
	return _key == "" and not _hunt and c != null and c.has_method("couple_start") \
		and c.toilets().any(func(t: Dictionary) -> bool: return not c.clogged(t.key))

func _where() -> String:
	return ["ground floor", "1st floor", "attic"][clampi(Rooms.level_of(_key), 0, 2)]

func start(_id: String) -> void:
	var c := _crowd()
	if not _linked and c.has_signal("couple_ready"):
		_linked = true
		c.couple_ready.connect(_ready_in)
	_locked = false
	_time = 0.0
	_try_t = 0.0
	_hunt = true
	jobs.set_step(ID, "Two guests are sneaking off", Vector3.INF)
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
			jobs.set_step(ID, "Two guests are sneaking off (%s)" % _where(), c.bathroom_door(key))
			return
	_key = ""

func _ready_in(key: String) -> void:
	if key != _key or _locked or not jobs.active.has(ID):
		return
	_locked = true
	_time = 0.0
	_knocks = 0
	_need = randi_range(3, 5)
	_last = -100.0
	jobs.active[ID].at = jobs.get("_clock")   # it counts from when the door is locked
	_door = _crowd().bathroom_door(_key)
	_offer()
	jobs.set_step(ID, "Knock on the bathroom door (%s)" % _where(), _door)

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
	var party := get_tree().get_first_node_in_group("party")
	var snd: Node = party.get_node_or_null("sound") if party != null else null
	if snd != null:
		snd.sfx("knock", _door + Vector3(0, 1.2, 0))

func _say(text: String, secs := 2.2) -> void:
	var hud: Node = jobs.get_node_or_null("hud")
	if hud != null:
		hud.flash(text, secs)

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
	jobs.complete(ID, ok)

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
	if _hunt and not jobs.busy:
		_time += dt
		_try_t -= dt
		if _time > NO_SHOW:
			_end(false)
		elif _try_t <= 0.0:
			_try_t = 0.3
			_seek()
	if _key == "" or jobs.busy:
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
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _door)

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
		jobs.set_step(ID, "Knock on the bathroom door (%s)" % _where(), _door)
