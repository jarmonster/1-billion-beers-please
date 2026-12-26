# Not a job: shots. A full glass comes from the bottle on a bar_l or from a "shots_tray"; a click on a guest (hero or one of
# the crowd) with it in the hand = a shot together (party "shot"), at most once per COOLDOWN per guest. C / right click at
# nothing drinks it alone. The guests' hotspots only exist while the glass is held.
# Co-op: host code for every player (Net.who() = who clicked). Cooldown per player and guest.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Shots = preload("res://scripts/props/shots.gd")
const Bar = preload("res://scripts/props/bar.gd")

const COOLDOWN := 120.0
const HOLD := Vector3(0.2, -0.2, -0.45)
const EXTRA_SPOTS := 4
const EXTRA_R := 2.6
const SELF := "res://scripts/jobs/shots_job.gd"
const NET := ["drink_alone"]         # a friend's player asks for it (Net.ask)
const STATION := Vector3(0.36, Bar.TOP, 0.5)   # bar-local, clear of the take-drink spots and the cigarettes
const LINES := ["Prost!", "To the landlord!", "That was antifreeze.", "Again! No, wait.", "My eyes!", "Tastes like Monday.",
	"Best idea all night.", "I felt that in my knees.", "Smooth. Like gravel."]
const NOT_AGAIN := ["Later, I am still burning.", "One more and I see two of you.", "My liver says no. For now."]

var random := false
var jobs: Node
var _t := 0.0
var _scan := 0.0
var _last := {}                      # guest key -> _clock of their last shot
var _clock := 0.0
var _hero_spots := {}                # hero -> Area3D
var _extra_spots: Array[Node3D] = [] # anchors following the nearest extras
var _extra_ids: Array[int] = []

func setup(j: Node) -> void:
	jobs = j

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _player() -> Node:
	return Net.who()

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func holding(p: Node = null) -> bool:
	if p == null:
		p = _player()
	return p != null and p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")) == "shot"

func _process(dt: float) -> void:
	_clock += dt
	_scan -= dt
	if _scan <= 0.0:
		_scan = 1.0
		_place_sources()
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.15
	var with: Array = (Net.players() if Net.running else [_player()]).filter(func(p: Node) -> bool: return p != null and holding(p))
	_heroes(not with.is_empty())
	_extras(with)

# ---------- sources ----------

func _place_sources() -> void:
	if Net.running and not Net.going:   # the friends would not get the bar station yet
		return
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if not is_instance_valid(n) or n.has_meta("shots"):
			continue
		match n.get_meta("type", ""):
			"shots_tray":
				Hotspot.make(n as Node3D, Vector3(0.5, 0.2, 0.36), Vector3(0, 0.07, 0), _take, "Take a shot")
			"bar_l":
				_station(n as Node3D)
		n.set_meta("shots", true)

# A bottle and a few full glasses on the counter.
func _station(bar: Node3D) -> void:
	var s := net_make({})
	s.position = STATION
	bar.add_child(s)
	Net.mirror.add(s, SELF, {})
	Hotspot.make(s, Vector3(0.28, 0.24, 0.18), Vector3(0.01, 0.12, 0), _take, "Take a shot")

static func net_make(_data: Dictionary) -> Node3D:
	var s := Node3D.new()
	s.name = "ShotStation"
	var p := Bar.Prop.new(s, Color.WHITE, Vector3(0.24, 0.22, 0.14), false)
	p.cyl(Vector3(-0.07, 0, 0), 0.034, 0.034, 0.14, "bottle", Color(0.55, 0.9, 0.5), 6, false)
	p.cyl(Vector3(-0.07, 0.14, 0), 0.034, 0.012, 0.035, "bottle", Color(0.55, 0.9, 0.5), 6, false)
	p.cyl(Vector3(-0.07, 0.17, 0), 0.012, 0.012, 0.05, "bottle", Color(0.55, 0.9, 0.5), 6, false)
	for i in 3:
		var g := Catalog.make("shot_glass", Shots.CLEAR if i == 1 else Shots.BROWN)
		g.position = Vector3(0.0 + 0.06 * i, 0, 0.035 * (i % 2))
		s.add_child(g)
	return s

# Take a full glass (or put the held one back).
func _take() -> void:
	var p := _player()
	if p == null or jobs.busy:
		return
	if holding():
		p.take().queue_free()
		return
	if p.held != null:
		Net.flash(p, "Hands full", 1.5)
		return
	var n := Catalog.make("shot_glass", Shots.BROWN if randf() < 0.6 else Shots.CLEAR)
	n.set_meta("item", "shot")
	p.hold(n, HOLD)

# ---------- together ----------

func _heroes(on: bool) -> void:
	var crowd := _crowd()
	if not on or crowd == null:
		for h: Variant in _hero_spots:
			if is_instance_valid(_hero_spots[h]):
				_hero_spots[h].queue_free()
		_hero_spots.clear()
		return
	for h: CharacterBody3D in crowd.guests:
		if not _hero_spots.has(h) and not crowd.is_gone(h):
			# wider than the body, so the ray meets it first
			_hero_spots[h] = Hotspot.make(h, Vector3(0.8, 1.1, 0.8), Vector3(0, 1.25, 0), _with_hero.bind(h), "Do a shot together")

func _extras(with: Array) -> void:
	var crowd := _crowd()
	var near: Array[int] = []
	if crowd != null and crowd.field != null:
		for p: Node3D in with:
			for id: int in crowd.field.near(p.global_position, EXTRA_R).slice(0, EXTRA_SPOTS):
				if not id in near:
					near.append(id)
	var most := EXTRA_SPOTS * maxi(with.size(), 1)
	while _extra_spots.size() < mini(near.size(), most):
		var a := Node3D.new()
		add_child(a)
		var k := _extra_spots.size()
		Hotspot.make(a, Vector3(0.45, 0.9, 0.45), Vector3(0, 1.3, 0), _with_extra.bind(k), "Do a shot together")
		_extra_spots.append(a)
		_extra_ids.append(-1)
	for k in _extra_spots.size():
		var used := k < near.size()
		_extra_ids[k] = near[k] if used else -1
		_extra_spots[k].global_position = crowd.field.extra_pos(near[k]) if used else Vector3(0, -50, 0)

func _with_hero(h: CharacterBody3D) -> void:
	if not holding() or jobs.busy:
		return
	var crowd := _crowd()
	var who := str(h.name) if h.get_node_or_null("Brain") != null and h.get_node("Brain").is_flatmate else "Guest"
	if not _together(str(h.get_instance_id()), who, h.global_position + Vector3(0, 1.4, 0)):
		return
	if crowd != null and h.has_method("shot"):
		h.face(_player().global_position)
		h.shot()

func _with_extra(k: int) -> void:
	var crowd := _crowd()
	if not holding() or jobs.busy or _extra_ids[k] < 0 or crowd == null:
		return
	_together("extra %d" % _extra_ids[k], "Guest", crowd.field.extra_pos(_extra_ids[k]) + Vector3(0, 1.4, 0))

# False (and the glass stays full) if that guest had one with this player not long ago.
func _together(key: String, who: String, at: Vector3) -> bool:
	var p := _player()
	key = "%d %s" % [Net.id_of(p), key]
	if _last.has(key) and _clock - float(_last[key]) < COOLDOWN:
		Net.flash(p, "%s: %s" % [who, NOT_AGAIN.pick_random()], 2.0)
		return false
	_last[key] = _clock
	_drink("shot", at)
	Net.flash(p, "%s: %s" % [who, LINES.pick_random()], 2.0)
	return true

# A friend's drink key with a full glass at nothing.
func drink_alone() -> void:
	if holding() and not jobs.busy:
		_drink("door_shot", _player().global_position + Vector3(0, 1.4, 0))

# Empty the glass: the player's toast, the clink, the meters.
func _drink(what: String, at: Vector3) -> void:
	var p := _player()
	p.take().queue_free()
	if p.has_method("drink_shot"):
		p.drink_shot()
	var party := get_tree().get_first_node_in_group("party")
	if party == null:
		return
	party.event(what)
	var snd: Node = party.get_node_or_null("sound")
	if snd != null:
		snd.sfx("clink", at)

# Before the player sees it, so the drink key does not also puff.
func _input(e: InputEvent) -> void:
	var p := _player()
	if p == null or p.frozen or jobs.busy or not holding() or Settings.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var key: bool = Settings.hit(e, "sip")
	var click: bool = e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT
	if click and p.aimed(true) != null:
		return   # right click on a guest or the tray: the player interacts
	if key or click:
		get_viewport().set_input_as_handled()
		_drink("door_shot", p.global_position + Vector3(0, 1.4, 0))   # alone: drunk only, no fun
