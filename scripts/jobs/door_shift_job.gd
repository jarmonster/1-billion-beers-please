# Job "door_shift" (shot shift): starts at the table with the shot tray outside. 2..6 guests come up from the street one by
# one: the profile card (minigames/door_check.gd): let them in (a shot together, then they come in) or turn them away
# (no shot). Every shift the player works has one or two underage guests, 15 to 17 (profile "kid"), never first
# in line: never a shot, turn them away. In the tutorial: three guests, the underage one last. Once
# started the player is fixed to the spot (player.pinned, jobs.locked) until all are judged; only the end of the party breaks it off.
# The guests of a shift (at least one troublemaker and one nice one) queue at the table as soon as the job comes up. Not
# started within WAIT_IN s x party.patience() (the clock stands while the player is busy), or given up in the middle:
# everybody still in line walks in and the job has failed.
# The game opens with this shift (scripts/intro/loader.gd): prepare_opening() puts OPENING guests in a line at the table,
# open_night() starts it. A flatmate can take it over (helper_tasks) and judges most of them right; now and then an underage one gets past them (never in
# the tutorial).
extends Node

const Sfx = preload("res://scripts/sfx.gd")

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Check := preload("res://scripts/minigames/door_check.gd")
const Character := preload("res://scripts/character/character.gd")
const Templates := preload("res://scripts/character/templates.gd")
const Catalog := preload("res://scripts/props/catalog.gd")
const L := preload("res://scripts/house_layout.gd")

const COUNT := Vector2i(3, 6)                  # guests per shift
const OPENING := Vector2i(4, 7)                # the first shift of the night: they already stand in line
const LINE := 0.95                             # m between two people in the line
const STREET := Vector3(-3.0, 0.0, 20.0)
const WALK_T := 25.0                           # then the guest is simply there
const WAIT_IN := 75.0                          # s the line waits for somebody to start the shift
const HELPER_RIGHT := 0.8
const HELPER_KID_RIGHT := 0.75                 # a flatmate turns an underage guest away this often
const SECOND_KID_P := 0.25                     # chance of a second underage guest in a line of four or more
const KID_HEAD := 1.04                         # as kids_job.gd: a teenager's head is slightly bigger
const BAD := 4                                 # aggressive meter from here on = troublemaker
const EAGER := {4: 1.5, 5: 2.0}                # how badly a turned-away troublemaker wants a fight (party.fight_wanted)
const SWEAR := ["Screw you and your shots.", "Your party is crap anyway.", "Up yours, doorman.",
	"Damn you. Damn your table.", "Shove your list, mate.", "Piss off then. I'm going."]

# Names still to come this time round, troublemakers (true) and the others apart: nobody comes twice before all of
# their kind have been. Static: it lasts over the shifts of a night and into the next night.
static var _bag := {true: [], false: []}
static var _kid_bag: Array = []     # underage apart: they count for neither kind

var random := true
var jobs: Node
var running := false          # the player is working the shot table
var _out := false        # passed out during the shift
var stats := {}               # {"judged", "right", "unchecked"} of the last shift
var _marker: Node3D
var _spot := {}               # {"table", "player", "guest", "post", "centre", "size"} derived from the furniture
var _line: Array[Dictionary] = []   # {"profile", "t", "h" (null: not spawned yet)} of the coming shift, in order
var _left := 0.0             # s of patience of the line
var _fidget := 0.0
var _rng := RandomNumberGenerator.new()

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()
	jobs.register("door_shift", self)

func can_start(_id: String) -> bool:
	return not running and _table() != null and not Check.load_profiles().is_empty()

func start(_id: String) -> void:
	_left = WAIT_IN
	_fidget = 6.0
	_offer()
	if _line.is_empty() and _crowd() != null and _nav_ready():
		_queue_up(COUNT)
		_move_line(0)

# ---------- the table ----------

# The dining table under the tray of shots on the ground floor, or null.
func _table() -> Node3D:
	var tables: Array = []
	var trays: Array = []
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.is_queued_for_deletion() or not n is Node3D or (n as Node3D).global_position.y > L.base(1) - 0.3:
			continue
		match str(n.get_meta("type", "")):
			"table_dining":
				tables.append(n)
			"shots_tray":
				trays.append(n)
	for tray: Node3D in trays:
		for t: Node3D in tables:
			var d := tray.global_position - t.global_position
			if Vector2(d.x, d.z).length() < 1.0:
				return t
	return null

# Length (local x) and depth (local z) of the table, from its colliders.
func _table_size(t: Node3D) -> Vector2:
	var out := Vector2.ZERO
	for cs: Node in t.find_children("*", "CollisionShape3D", true, false):
		var box := (cs as CollisionShape3D).shape as BoxShape3D
		if box != null and not cs.get_parent() is Area3D:
			out = out.max(Vector2(box.size.x, box.size.z))
	if out == Vector2.ZERO:
		var s: Vector3 = Catalog.items()["table_dining"].size
		out = Vector2(s.x, s.z)
	return out

func _nav_ready() -> bool:
	var crowd := _crowd()
	return crowd != null and crowd.get("ready_nav") == true

# Guests walk here: on the navmesh, and reachable from the street.
func _walkable(p: Vector3) -> bool:
	if not _nav_ready():
		return true
	var crowd := _crowd()
	var q: Vector3 = crowd.closest(p)
	return Vector2(q.x - p.x, q.z - p.z).length() < 0.25 and absf(q.y - p.y) < 0.4 and crowd.reachable(q, crowd.closest(STREET))

# Room for the player's capsule at p.
func _clear(p: Vector3) -> bool:
	var pl := _player() as CollisionObject3D
	if pl == null:
		return true
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), p + Vector3(0, 0.95, 0))
	q.collision_mask = pl.collision_mask
	q.exclude = [pl.get_rid()]
	return pl.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# Player at one short end, the guest at the other (the street end first), the flatmate off a corner by the player.
func _spots() -> Dictionary:
	var t := _table()
	if t == null:
		return {}
	if _spot.get("table") == t and _spot.get("xf") == t.global_transform:
		return _spot
	var size := _table_size(t)
	var c := t.global_position
	var axis := Vector3(t.global_basis.x.x, 0, t.global_basis.x.z).normalized()
	if axis.dot(STREET - c) < 0.0:
		axis = -axis
	var half := size.x * 0.5
	var out := {"table": t, "xf": t.global_transform, "centre": c, "size": size,
		"guest": c + axis * (half + 0.45), "player": c - axis * (half + 0.5), "axis": axis}
	var found := false
	for s: float in [1.0, -1.0]:
		for dg: float in [0.45, 0.65, 0.9]:
			var g := c + axis * s * (half + dg)
			if found or not _walkable(g):
				continue
			for dp: float in [0.45, 0.6, 0.75]:
				var p := c - axis * s * (half + dp)
				if _clear(p):
					out.guest = g
					out.player = p
					out.axis = axis * s
					found = true
					break
	var a: Vector3 = out.axis
	var side := a.cross(Vector3.UP)
	out.post = out.player + side * (size.y * 0.5 + 0.55)
	var best := false
	for along: float in [0.25, 0.55, -0.1, -0.5]:
		for w: float in [0.55, 0.75, 1.0]:
			for s: float in [1.0, -1.0]:
				var p := c - a * (half + along) + side * s * (size.y * 0.5 + w)
				if not best and _walkable(p) and p.distance_to(out.player) > 0.75 and p.distance_to(out.guest) > 1.0:
					out.post = p
					best = true
	if _nav_ready():
		_spot = out
	return out

# Where a flatmate stands at the table (world): {"at", "face"}; {} without a shot table.
func post_spot() -> Dictionary:
	var s := _spots()
	return {} if s.is_empty() else {"at": s.post, "face": s.centre}

# ---------- the offer ----------

func _offer() -> void:
	_remove_marker()
	var s := _spots()
	if s.is_empty():
		return
	var t: Node3D = s.table
	var size: Vector2 = s.size
	_marker = Node3D.new()
	get_tree().current_scene.add_child(_marker)
	_marker.global_position = s.centre
	_marker.global_rotation.y = t.global_rotation.y
	var l := Label3D.new()
	l.text = "SHOT SHIFT"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.006
	l.font_size = 32
	l.outline_size = 8
	l.modulate = Color(1.0, 0.85, 0.3)
	l.position.y = 2.15
	_marker.add_child(l)
	Hotspot.make(_marker, Vector3(size.x + 0.1, 0.8, size.y + 0.1), Vector3(0, 1.18, 0), begin_shift, "Start the shot shift")
	jobs.set_step("door_shift", _waiting_step(), s.centre)

func _waiting_step() -> String:
	if Settings.practice:
		return "Guests want in: shot shift at the outside table"
	var p := _party()
	var secs := ceili(_left * (p.patience() if p != null else 1.0) / 5.0) * 5
	return "Guests want in: shot table (%d s more waiting)" % secs

func _remove_marker() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()
	_marker = null

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _player() -> Node3D:
	return Net.who()

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _flash(text: String, secs := 4.0) -> void:
	var hud: Node = jobs.get_node_or_null("hud")
	if hud != null and hud.has_method("flash"):
		hud.flash(text, secs)

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, false).timeout

func _ending() -> bool:
	var p := _party()
	return p != null and p.stage == "ending"

# ---------- guests ----------

# The guests of one shift, at least one to kick out and one to let in. The two bags are taken from in proportion,
# so that they run out together and everybody has been at the door before the first one comes again.
func _draw_profiles(count := COUNT) -> Array:
	if Settings.practice:   # the lesson: one of each kind, then an underage one
		count = Vector2i(2, 2)
	var all := Check.load_profiles().filter(func(p: Dictionary) -> bool: return not _is_kid(p))
	var total := {true: 0, false: 0}
	for p: Dictionary in all:
		total[_is_bad(p)] += 1
	if _bag[true].is_empty() and _bag[false].is_empty():
		for bad: bool in [true, false]:
			_refill(all, bad, [])
	var b: int = _bag[true].size()
	var g: int = _bag[false].size()
	var n := _rng.randi_range(count.x, count.y)
	if g > 4 * b:          # the troublemakers are running short: a long line to catch up
		n = count.y
	if b + g >= count.x and b + g <= count.y:
		n = b + g          # the last of this round
	elif b + g - n == 1:   # never leave one behind on their own
		n += 1 if n < count.y else -1
	var k := clampi(int(float(n * b) / maxi(b + g, 1) + _rng.randf()), 1, n - 1)
	if k >= b and n - k < g:       # would use up the troublemakers and strand the others
		k = maxi(1, b - 1)
	elif n - k >= g and k < b:     # ... or the other way round
		k = clampi(n - g + 1, 1, n - 1)
	if (b == 0) != (g == 0):        # one kind has all been: take the rest of the other, with one from a new round
		n = clampi(b + g + 1, count.x, count.y)
		k = 1 if b == 0 else n - 1
	var names: Array = []
	for i in n:
		var bad := i < k
		if _bag[bad].is_empty():
			_refill(all, bad, names)
		names.append(_bag[bad].pop_back())
	var out: Array = all.filter(func(p: Dictionary) -> bool: return p.name in names)
	out.shuffle()
	if Settings.practice:
		out.append(_next_kid(out))
	else:
		_sneak_in_kids(out)
	return out

# One or two underage guests take an adult's place (who goes back into the bag): never the first of the line, and at least
# one adult of each kind stays.
func _sneak_in_kids(out: Array) -> void:
	var places: Array = range(1, out.size())
	places.shuffle()
	var want := 2 if out.size() >= 4 and _rng.randf() < SECOND_KID_P else 1
	for i: int in places:
		var bad := _is_bad(out[i])
		if want == 0 or out.filter(func(p: Dictionary) -> bool: return not _is_kid(p) and _is_bad(p) == bad).size() < 2:
			continue
		_bag[bad].erase(out[i].name)
		_bag[bad].push_back(out[i].name)
		out[i] = _next_kid(out)
		want -= 1

# The next underage card, nobody who is in `line` already.
func _next_kid(line: Array) -> Dictionary:
	var cards: Array = Check.load_profiles().filter(_is_kid)
	if _kid_bag.is_empty():
		var here: Array = line.map(func(p: Dictionary) -> String: return p.name)
		_kid_bag = cards.map(func(p: Dictionary) -> String: return p.name).filter(
			func(x: String) -> bool: return not x in here)
		_kid_bag.shuffle()
	var who: String = _kid_bag.pop_back()
	return cards.filter(func(p: Dictionary) -> bool: return p.name == who)[0]

func _is_kid(p: Dictionary) -> bool:
	return Check.is_underage(p)

# Everybody of one kind back in the bag; who is in this shift already (`here`) is drawn last (the back is drawn first).
func _refill(all: Array, bad: bool, here: Array) -> void:
	var names: Array = all.filter(func(p: Dictionary) -> bool: return _is_bad(p) == bad).map(
		func(p: Dictionary) -> String: return p.name)
	names.shuffle()
	var first: Array = names.filter(func(x: String) -> bool: return x in here)
	_bag[bad] = first + names.filter(func(x: String) -> bool: return not x in here)

func _is_bad(p: Dictionary) -> bool:
	return int(p.meters.aggressive) >= BAD

# Draws the guests of the next shift and, with a crowd to walk in, spawns them at the street.
func _queue_up(count: Vector2i) -> void:
	_line.clear()
	var street := _crowd() != null and _nav_ready()
	for profile: Dictionary in _draw_profiles(count):
		var t := _template(profile)
		_line.append({"profile": profile, "t": t, "h": _spawn(profile, t) if street else null})

# Everybody from _line[from] on walks in unjudged: troublemakers are booked, the others are no credit to anybody.
func _all_in(from: int) -> void:
	for i in range(from, _line.size()):
		var g: Dictionary = _line[i]
		var h: Node3D = g.h if is_instance_valid(g.h) else _spawn(g.profile, g.t)
		if _is_kid(g.profile):
			_book_kid(true)
		elif _is_bad(g.profile):
			_book(true, true)
		_come_in(h)
	_line.clear()

# The look: for an underage guest Templates.kid, of the card's gender (its "girl"; "female" is false for all of them).
func _template(p: Dictionary) -> Dictionary:
	if not _is_kid(p):
		return Templates.guest(_rng, bool(p.female))
	var t := Templates.kid(_rng)
	while bool(t.girl) != bool(p.female):
		t = Templates.kid(_rng)
	return t

func _meters(p: Dictionary) -> Dictionary:
	var m := {}
	for k: String in p.meters:
		m[k] = int(p.meters[k])
	return m

# A guest at the street. Without the crowd's add_guest (test scenes) a bare Character at the table.
func _spawn(p: Dictionary, t: Dictionary) -> Node3D:
	var crowd := _crowd()
	var h: Node3D = null
	if crowd != null and crowd.has_method("add_guest") and crowd.get("ready_nav"):
		h = crowd.add_guest(t, _meters(p))
	if h == null:
		h = Character.new()
		get_tree().current_scene.add_child(h)
		h.setup(t)
		h.position = _spots().get("guest", STREET)
	var b := h.get_node_or_null("Brain")
	if b != null:
		b.meters = _meters(p)   # exact: the card must not lie
	h.set_meta("door_guest", true)
	h.set_meta("guest_name", str(p.name))
	if _is_kid(p):   # a touch younger than the adults in line
		h.joints["neck"].scale = Character.HEAD_S * KID_HEAD
	return h

func _come_in(h: Node3D) -> void:
	if not is_instance_valid(h):
		return
	h.remove_meta("door_guest")
	var b := h.get_node_or_null("Brain")
	if b != null and b.has_method("free_mind"):
		b.free_mind()
	elif b == null:
		h.queue_free()

func _send_away(h: Node3D) -> void:
	if not is_instance_valid(h):
		return
	h.remove_meta("door_guest")
	var crowd := _crowd()
	var b := h.get_node_or_null("Brain")
	if b == null:
		h.queue_free()
	elif crowd != null and crowd.has_method("kick_out"):
		crowd.kick_out(h)
	elif b.has_method("go_home"):
		b.go_home()

# Waits until the guest stands at the other end of the table. False: the party is ending or the guest is gone.
func _arrive(h: Node3D) -> bool:
	var s := _spots()
	if s.is_empty():
		return is_instance_valid(h)
	var at: Vector3 = s.guest
	var state := {"there": false, "ok": true}
	var b := h.get_node_or_null("Brain")
	if b != null and b.has_method("walk_to"):
		b.walk_to(at, func(ok: bool) -> void:
			state.there = true
			state.ok = ok, s.player)
	else:
		h.global_position = at
		state.there = true
	var t := 0.0
	while t < 1.0 or not state.there:
		if _ending() or _out or not is_instance_valid(h):
			return false
		if t > WALK_T:
			break
		await _wait(0.2)
		t += 0.2
	if not is_instance_valid(h):
		return false
	if not state.there or not state.ok:
		h.global_position = at
	return true

# The player is free for the table (no other minigame, talk or police).
func _free() -> bool:
	var party := _party()
	var p := _player()
	return not jobs.busy and (party == null or party.hands_free()) and (p == null or (not p.frozen and p.get("_sitting") != true))

# ---------- the opening ----------

# Place k of the line: k * LINE metres from the guest's spot along the way to the street.
func _line_place(k: int) -> Vector3:
	var s := _spots()
	var crowd := _crowd()
	var at: Vector3 = s.guest
	var left := k * LINE
	var path := NavigationServer3D.map_get_path(crowd.get_world_3d().navigation_map, crowd.closest(at), crowd.closest(STREET), true)
	for p: Vector3 in path:
		var d := at.distance_to(p)
		if d >= left:
			return at.move_toward(p, left)
		left -= d
		at = p
	return at

# Puts the first guests of the night in line. Needs the crowd (ready_nav). False: no shot table.
func prepare_opening() -> bool:
	if _spots().is_empty() or not can_start("door_shift"):
		return false
	_queue_up(OPENING)
	_move_line(0, true)
	return true

# Everybody from _line[from] on to their place: _line[from] at the table.
func _move_line(from: int, now := false) -> void:
	for k in range(from, _line.size()):
		if not is_instance_valid(_line[k].h):
			continue
		var h: Node3D = _line[k].h
		var at := _line_place(k - from)
		var face: Vector3 = _line_place(k - from - 1) if k > from else (_spots().player as Vector3)
		if now:
			h.global_position = at + Vector3(0, 0.05, 0)
			if h.has_method("face"):
				h.face(face)
		var b := h.get_node_or_null("Brain")
		if b != null and b.has_method("walk_to"):
			b.walk_to(at, Callable(), face)

func open_night() -> void:
	if jobs.start("door_shift"):
		begin_shift()

# ---------- the shift ----------

# Fixes the player to the spot (and puts them back there after a fight).
func _pin() -> void:
	jobs.locked = true
	var p := _player()
	var s := _spots()
	if p == null or s.is_empty():
		return
	var at: Vector3 = s.player
	p.global_position = at + Vector3(0, 0.02, 0)
	p.set("velocity", Vector3.ZERO)
	p.set("pinned", true)

# The one way out: always unlocks.
func _release() -> void:
	if not running:
		return
	running = false
	jobs.locked = false
	var p := _player()
	if p != null:
		p.set("pinned", false)

func _process(dt: float) -> void:
	if running:
		if _ending():
			_release()
		return
	var party := _party()
	if Settings.practice or not jobs.active.has("door_shift") or jobs.claimed.has("door_shift") or jobs.busy or jobs.locked \
			or (party != null and party.stage != ""):
		return
	_left -= dt / (party.patience() if party != null else 1.0)
	if _left <= 0.0:
		_remove_marker()
		_all_in(0)
		_flash("Too slow: everybody just walked in", 6.0)
		jobs.complete("door_shift", false)
		return
	var step := _waiting_step()
	if jobs.active.door_shift.step != step:
		jobs.set_step("door_shift", step, jobs.active.door_shift.where)
	_fidget -= dt
	if _fidget <= 0.0 and not _line.is_empty():   # impatient, more so towards the end
		_fidget = lerpf(2.0, 7.0, clampf(_left / WAIT_IN, 0.0, 1.0))
		var g: Dictionary = _line[_rng.randi() % _line.size()]
		if is_instance_valid(g.h):
			var h: Node3D = g.h
			if _is_bad(g.profile) and _left < WAIT_IN * 0.5 and h.has_method("threaten"):
				h.threaten()
			elif h.has_method("shrug"):
				h.shrug()

func _look_guest(off := 0.0) -> void:
	var p := _player()
	var s := _spots()
	if p == null or s.is_empty() or not p.has_method("look_at_point"):
		return
	var eye: Vector3 = p.global_position + Vector3(0, 1.6, 0)
	var to: Vector3 = (s.guest as Vector3) + Vector3(0, 1.4, 0) - eye
	p.look_at_point(eye + to.rotated(Vector3.UP, off))

func begin_shift() -> void:
	if running or not jobs.active.has("door_shift") or jobs.claimed.has("door_shift") or _spots().is_empty():
		return
	var p := _player()
	if p != null and p.get("_mode") == "two":
		_flash("Put that down first", 2.5)
		return
	running = true
	_out = false
	_remove_marker()
	var where: Vector3 = _spots().centre
	# a police visit or a talk that is already going on: finish that first, then you are tied to the table
	if not _free():
		jobs.set_step("door_shift", "Finish this first, then the shot table", where)
		while running and not _free():
			await _wait(0.3)
	if running and not _ending():
		await _run_shift(where)
	_release()

func _run_shift(where: Vector3) -> void:
	var inv: Node = jobs.get_node_or_null("inventory")
	if inv != null and inv.has_method("close"):
		inv.close()
	_pin()
	_look_guest()
	if _line.is_empty():
		_queue_up(COUNT)
	stats = {"judged": 0, "right": 0, "unchecked": 0}
	var total := _line.size()
	for i in total:
		var profile: Dictionary = _line[i].profile
		var t: Dictionary = _line[i].t
		if _line[i].h == null:
			_line[i].h = _spawn(profile, t)
		_move_line(i)
		var step := "Shot table: guest %d of %d" % [i + 1, total]
		if Settings.practice and _is_kid(profile):
			step = Settings.fill("Shot table: under 18. Turn them away: {left}")
		jobs.set_step("door_shift", step, where)
		if not is_instance_valid(_line[i].h):
			continue   # that guest vanished
		var h: Node3D = _line[i].h
		var here: bool = await _arrive(h)
		if not here and not _out:
			if _ending() or not running:
				return
			continue
		while running and not _out and not _free():
			await _wait(0.3)
		if not running or _ending():
			return
		if not _out:
			_pin()
		if _out or not await _judge(profile, t, h, i + 1, total):
			if not running or _ending():
				return
			_release()   # given up
			_all_in(i)
			_flash("You passed out: everybody just walks in" if _out else "You walked off: everybody just walks in", 6.0)
			jobs.complete("door_shift", false)
			return
		if not running or _ending():
			return
		await _wait(0.8)
	_line.clear()
	_release()
	_flash("Shot shift over: %d of %d judged right" % [stats.right, stats.judged], 7.0)
	jobs.complete("door_shift", stats.judged * 2 >= total)

# Blackout in the middle of the shift (party/drunk_fx.gd): it is over.
func pass_out() -> void:
	_out = true

# Card, decision, outcome.
# False: given up at the card (or the shift is over).
func _judge(profile: Dictionary, t: Dictionary, h: Node3D, i: int, n: int) -> bool:
	var p := _player()
	var party := _party()
	if p != null:
		p.frozen = true
		_look_guest(-0.5)   # a bit right of the guest: they stay visible left of the card
	if h.has_method("face") and p != null:
		h.face(p.global_position)
	await _wait(0.5)
	var mg: Node = null
	while mg == null:
		if not running or _ending() or _out:
			return false
		mg = jobs.play("door_check", {"profile": profile, "template": t, "index": i, "count": n, "locked": true})
		if mg == null:
			await _wait(0.3)
	await mg.finished
	var r: Dictionary = mg.result
	if r.get("quit", false):
		return false
	var aggr := int(profile.meters.aggressive)
	var bad := aggr >= BAD
	var kid := _is_kid(profile)
	var let_in := int(r.choice) == 0
	var wrong := let_in == (bad or kid)
	stats.judged += 1
	stats.right += int(not wrong)
	if kid:        # their own sounds: the growl would talk over them
		Sfx.play_any(self, "kid_yes" if let_in else "kid_reject")
		_book_kid(let_in)
	else:
		if wrong:
			Sfx.growl(self)
		_book(bad, let_in)
	if not is_instance_valid(h):
		return true
	if kid:
		if let_in:     # no shot: they slip past in a hurry
			_flash("You just let someone underage in.", 3.5)
			_come_in(h)
		else:
			_flash("%s: \"Seriously? It's one number!\"" % profile.name, 3.5)
			if h.has_method("shrug"):
				h.shrug()
			await _wait(1.2)
			_send_away(h)
	elif let_in:
		await _toast(h)
		if not is_instance_valid(h):
			return true
		if h.has_method("laugh"):
			h.laugh()
		_come_in(h)
	elif bad and party != null and party.has_method("fight_wanted") and party.fight_wanted(float(EAGER.get(aggr, 1.0)), aggr):
		await _fight(h)
	else:
		if bad:
			if h.has_method("threaten"):
				h.threaten()
			_flash("%s: \"%s\"" % [profile.name, SWEAR[_rng.randi() % SWEAR.size()]], 3.5)
		elif h.has_method("shrug"):
			h.shrug()
		await _wait(1.2)
		_send_away(h)
	return true

# A shot together with somebody just let in.
func _toast(h: Node3D) -> void:
	var p := _player()
	var party := _party()
	if p != null:
		p.frozen = true
		_look_guest()
	if h.has_method("shot"):
		h.shot()
	if p != null and p.has_method("drink_shot"):
		p.drink_shot()
	var snd: Node = party.get_node_or_null("sound") if party != null else null
	if snd != null and snd.has_method("sfx"):
		snd.sfx("clink", h.global_position + Vector3(0, 1.3, 0))
	if party != null:
		party.event("door_shot")
	await _wait(1.6)
	if p != null and not _out and not _ending():   # passed out: party/drunk_fx.gd has the player now
		p.frozen = false

func _book_kid(let_in: bool) -> void:
	var party := _party()
	if party != null:
		party.event("kid_in" if let_in else "kid_out")

func _book(bad: bool, let_in: bool) -> void:
	var party := _party()
	if party != null:
		party.event("door_%s_%s" % ["bad" if bad else "good", "in" if let_in else "out"])

# Turned away and not having it.
func _fight(h: Node3D) -> void:
	var talk: Node = jobs.get_node_or_null("talk_job")
	var b := h.get_node_or_null("Brain")
	if talk == null or b == null or not talk.has_method("confront"):
		_send_away(h)
		return
	h.remove_meta("door_guest")
	if b.has_method("free_mind"):
		b.free_mind()
	h.set_meta("confront_intro", "Not tonight?! Say that to my face.")
	var p := _player()
	var yaw: float = p.rotation.y if p != null else 0.0
	if talk.confront(h):
		while talk.confronting(h) and running and not _ending():
			await _wait(0.3)
	if running and not _ending():
		_pin()   # the fight is out in the garden: back to the table afterwards
		if p != null:
			p.rotation.y = yaw
		_look_guest()
	_send_away(h)

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if running or not jobs.active.has("door_shift"):
		return []
	var post := post_spot()
	if post.is_empty():
		return []
	return [{"id": "door_shift", "label": "Take the shot shift", "stops": [{"at": post.at, "secs": 60.0, "carry": ""}]}]

func helper_begin(id: String) -> void:
	_remove_marker()
	jobs.set_step(id, "%s is at the shot table" % jobs.claimed[id], post_spot().get("at", Vector3.INF))

func helper_finish(_id: String) -> void:
	if _line.is_empty():
		_queue_up(COUNT)
	stats = {"judged": _line.size(), "right": 0, "unchecked": 0}
	var slipped := false
	for g: Dictionary in _line:
		var bad := _is_bad(g.profile)
		var kid := _is_kid(g.profile)
		var right := _rng.randf() < (HELPER_KID_RIGHT if kid else HELPER_RIGHT)
		if kid and Settings.practice:
			right = true
		var let_in := right != (bad or kid)
		stats.right += int(right)
		if kid:
			_book_kid(let_in)
			slipped = slipped or let_in
		else:
			_book(bad, let_in)
		var h: Node3D = g.h if is_instance_valid(g.h) else null
		if let_in:
			_come_in(h if h != null else _spawn(g.profile, g.t))
		elif h != null:
			_send_away(h)
	_line.clear()
	jobs.complete("door_shift", true)
	if slipped:
		var kids: Node = jobs.get_node_or_null("kids_job")
		if kids != null:
			kids._warned = true   # its general warning would cover this line at once
		_flash("%s let someone underage in. Send them home." % jobs.last_helper, 6.0)

func helper_fail(_id: String) -> void:
	if jobs.active.has("door_shift"):
		_offer()
