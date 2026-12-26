# Posts (looks only, no meters, no stock): one flatmate stands behind the bar mixing drinks, another at the shot
# table toasting. They leave when the player (or a flatmate) takes that shift over, or when they are sent on an errand
# (flatmates.post_left), and somebody comes back afterwards. Also swapped every few minutes.
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Props = preload("res://scripts/props/jobs.gd")

const MIX_EVERY := Vector2(8.0, 15.0)
const MIX_T := 2.5
const TOAST_EVERY := Vector2(6.0, 14.0)
const BACK := Vector2(5.0, 10.0)       # s until somebody takes over after the last one left
const ROTATE := Vector2(120.0, 240.0)
const ARRIVE_T := 60.0                 # still not there: try somebody else
const GUEST_R := 2.6                   # guests this close to the counter get looked at

var random := false
var jobs: Node
var _posts := {}       # "bar" / "table" -> state
var _linked: Node = null

func setup(j: Node) -> void:
	jobs = j
	for slot: String in ["bar", "table"]:
		_posts[slot] = {"who": "", "wait": 2.0, "here": false, "from": Vector3.INF, "t": 0.0, "mix": 0.0, "life": 0.0,
			"last": ""}
	if j.modules.has("bar_shift"):   # at once: the player (or a takeover) needs the place
		j.modules.bar_shift.began.connect(_leave.bind("bar"))
	if j.modules.has("duo_bar"):
		j.modules.duo_bar.began.connect(_leave.bind("bar"))

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

# Who holds the post ("" = nobody).
func who(slot: String) -> String:
	return _posts[slot].who

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _flatmates() -> Node:
	var crowd := _crowd()
	return crowd.flatmates if crowd != null else null

func _shift() -> Node:
	return jobs.modules.get("bar_shift")

func _door() -> Node:
	return jobs.get_node_or_null("door_shift_job")

func _blocked(slot: String) -> bool:
	if slot == "bar":
		return _shift() == null or _shift()._on or _shift()._find_bar() == null \
			or (jobs.modules.has("duo_bar") and jobs.modules.duo_bar._on)
	var door := _door()
	return door == null or not door.has_method("post_spot") or bool(door.get("running")) or jobs.claimed.has("door_shift") \
		or door.post_spot().is_empty()

# {"at", "face"} in the world.
func _spot(slot: String) -> Dictionary:
	if slot == "table":
		return _door().post_spot()
	var shift := _shift()
	var bar: Node3D = shift._find_bar()
	var at := bar.to_global(shift.MATE_AT)
	return {"at": at, "face": at + bar.global_basis.z}

func _process(dt: float) -> void:
	var crowd := _crowd()
	var f := _flatmates()
	if f == null or not f.has_method("post") or not f.has_method("pick_post"):
		return
	if _linked != f:
		_linked = f
		if f.has_signal("post_left"):
			f.post_left.connect(_taken)
	var party := get_tree().get_first_node_in_group("party")
	var over: bool = party != null and party.stage == "ending"
	for slot: String in _posts:
		var s: Dictionary = _posts[slot]
		if over or _blocked(slot):
			_leave(slot)
			if not over:
				s.wait = maxf(float(s.wait), randf_range(BACK.x, BACK.y))
		elif s.who == "":
			s.wait -= dt
			if s.wait <= 0.0 and crowd.ready_nav:
				_fill(slot, f)
		else:
			_tick(slot, f, dt)

func _fill(slot: String, f: Node) -> void:
	var s: Dictionary = _posts[slot]
	var mate: String = f.pick_post()
	if mate == "" or mate == str(s.last):   # not straight back to the one who was just swapped out
		s.last = ""
		s.wait = 3.0
		return
	var spot := _spot(slot)
	s.who = mate
	s.here = false
	s.from = Vector3.INF
	s.t = 2.0
	s.mix = 0.0
	s.life = randf_range(ROTATE.x, ROTATE.y)
	if not f.post(mate, spot.at, spot.face, _arrived.bind(slot, mate)):
		s.who = ""
		s.wait = 5.0

func _arrived(ok: bool, slot: String, mate: String) -> void:
	var s: Dictionary = _posts[slot]
	if s.who != mate or s.here:
		return
	var c: CharacterBody3D = _flatmates().character(mate)
	if c == null or _blocked(slot):
		_leave(slot)
		return
	if not ok and c.global_position.distance_to(_spot(slot).at) > 4.0:
		_leave(slot)
		s.wait = 8.0
		return
	s.here = true
	s.life = maxf(float(s.life), ROTATE.x)
	if slot == "bar":
		s.from = _shift().step_behind(c, _shift()._find_bar())

# Sent elsewhere: emitted before they are taken away, so they are out of the bar when the walk starts.
func _taken(mate: String) -> void:
	for slot: String in _posts:
		if _posts[slot].who == mate:
			_leave(slot, false)
			_posts[slot].wait = randf_range(BACK.x, BACK.y)

func _leave(slot: String, unpost := true) -> void:
	var s: Dictionary = _posts[slot]
	var mate: String = s.who
	if mate == "":
		return
	s.who = ""
	s.here = false
	var f := _flatmates()
	var c: CharacterBody3D = f.character(mate) if f != null else null
	if c != null:
		if float(s.mix) > 0.0:
			c.carry(null)
		var b := c.get_node_or_null("Brain")
		if s.from != Vector3.INF:
			_shift().step_out(c, s.from)
			if b != null:
				b.hold_still(false)
	s.from = Vector3.INF
	s.mix = 0.0
	if unpost and f != null and f.has_method("unpost"):
		f.unpost(mate)

func _tick(slot: String, f: Node, dt: float) -> void:
	var s: Dictionary = _posts[slot]
	var mate: String = s.who
	var c: CharacterBody3D = f.character(mate)
	if c == null or _crowd().is_gone(c) or f.busy(mate):   # taken without a word
		_leave(slot, false)
		s.wait = randf_range(BACK.x, BACK.y)
		return
	s.life -= dt
	if not s.here:
		if s.life < ROTATE.x - ARRIVE_T:
			_leave(slot)
			s.wait = 8.0
		return
	if s.life <= 0.0:
		_leave(slot)
		s.last = mate
		s.wait = 2.0
		return
	if slot == "bar":
		_mix(s, c, dt)
	else:
		_toast(s, c, dt)

func _mix(s: Dictionary, c: CharacterBody3D, dt: float) -> void:
	var bar: Node3D = _shift()._find_bar()
	var at: Vector3 = bar.to_global(_shift().MATE_AT)
	c.global_position = at   # nobody shoves them out of their place
	var front: Vector3 = bar.to_global(_shift().FRONT)
	if float(s.mix) > 0.0:
		s.mix -= dt
		if s.mix <= 0.0:   # done: hand it over to somebody at the counter
			s.mix = 0.0
			c.carry(null)
			var near: Array = _crowd().guests.filter(func(g: Node3D) -> bool:
				return g != c and g.visible and g.global_position.distance_to(front) < GUEST_R)
			c.face((near.pick_random() as Node3D).global_position if not near.is_empty() else front)
			c.hand_over()
		return
	s.t -= dt
	if s.t <= 0.0 and not c.busy():
		s.t = randf_range(MIX_EVERY.x, MIX_EVERY.y)
		s.mix = MIX_T
		c.face(at + bar.global_basis * Vector3(randf_range(-0.6, 0.6), 0, 1.0))
		c.carry(Catalog.make("beer_bottle") if randf() < 0.5 else Catalog.make("long_drink", [Props.COLA, Props.CLEAR].pick_random()))

func _toast(s: Dictionary, c: CharacterBody3D, dt: float) -> void:
	s.t -= dt
	if s.t > 0.0 or c.busy() or c.velocity.length() > 0.2:
		return
	s.t = randf_range(TOAST_EVERY.x, TOAST_EVERY.y)
	var out: Vector3 = _crowd().STREET   # towards the street
	c.face(Vector3(out.x, c.global_position.y, out.z))
	if randf() < 0.25:
		c.laugh()
		return
	c.shot()
	var party := get_tree().get_first_node_in_group("party")
	var snd: Node = party.get_node_or_null("sound") if party != null else null
	if snd != null and snd.has_method("sfx"):
		snd.sfx("clink", c.global_position + Vector3(0, 1.3, 0))
