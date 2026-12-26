# The seven flatmates: heroes (Character + Brain, in crowd.guests, so they party like anyone else when free) with a
# name tag. All take errands from the phone (jobs/phone.gd). Added by crowd.gd after the bake (crowd.flatmates).
# They share the player's ONE kitchen key (jobs.key_at). They get drunk over the night (level 0..100, state()):
# nobody declines, tipsy ones are slower, drunk ones are as slow and fail half the time (DRUNK_FAIL).
# While one carries a crate or a receiver the player can take it off them (and finishes the job themself).
# BABY: now and then a free one takes an open job by themself (_pitch_in).
# A job = {"id", "label", "stops": [{"at", "secs", "carry"}]} from jobs.helper_tasks(); the walking is tasks.gd Errand.
# A job with its own "on_stop": func(i) / "on_done": func(ok) is not reported to jobs.gd.
# Optional: "plan": func(who) -> stops (built when sent). Stop extras: "face" (point), "skip": func() -> bool,
# "wait": func(dt) -> int (0 stay, 1 go on, -1 give up, -2 give up, already said why), "do": func() -> stop index to
# jump to or null, "report": true (the job counts as done / failed here, the rest of the route is their own).
# A POST is soft (not busy): send() / station() first emit post_left(who), then take them away.
# Co-op: Net.missing are not there at all. An errand remembers who ordered it (e.boss): its report, on_done and
# helper_end run with Net.who() = that player (the local one once they have left).
extends Node

signal report(name: String, task_id: String, what: String)   # "going..." / "done" / "failed" / "failed_drunk" / "gave_up" (already told)
signal post_left(who: String)   # a posted flatmate is being taken away (emitted before they move)

const L = preload("res://scripts/house_layout.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Brain = preload("res://scripts/crowd/brain.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const TIMEOUT := 260.0   # per leg of a route, waiting not counted
const TIPSY := 45.0
const DRUNK := 70.0
const MAX_DRUNK := 3     # never more than this many "drunk" at once
const RISE := Vector2(0.02, 0.025)   # level per second: base + per point of the alcoholic meter
const SOBERING := 0.1    # level per second while on an errand
const TIPSY_SPEED := 0.85  # from TIPSY on: walking speed times this ...
const TIPSY_WORK := 1.25   # ... and work takes this much longer
const DRUNK_FAIL := 0.5    # chance that a drunk one botches it (instead of their own "fail")
const OWN_AGE := 20.0              # BABY: a job must be this old before someone takes it by themself
const OWN_PAUSE := Vector2(40.0, 70.0)   # s between two such jobs (one at a time)
# speed (m/s), work time factor, chance to fail; meters: aggressive 1 = they never start fights
const MATES := {
	"Juan": {"speed": Character.RUN_SPEED * 0.8, "slow": 1.0, "fail": 0.2, "note": "fast, drops things",
		"meters": {"chatty": 3, "party": 4, "alcoholic": 3, "smoking": 2}},
	"Sophia": {"speed": Character.WALK_SPEED, "slow": 1.3, "fail": 0.0, "note": "slow, never fails",
		"meters": {"chatty": 4, "party": 3, "alcoholic": 2, "smoking": 1}},
	"Katharina": {"speed": Character.WALK_SPEED * 1.35, "slow": 1.0, "fail": 0.1, "note": "usually gets it done",
		"meters": {"chatty": 2, "party": 3, "alcoholic": 4, "smoking": 4}},
	"Sophie": {"speed": Character.WALK_SPEED * 1.15, "slow": 1.1, "fail": 0.15, "note": "easily distracted",
		"meters": {"chatty": 5, "party": 4, "alcoholic": 2, "smoking": 1}},
	"Caro": {"speed": Character.RUN_SPEED * 0.7, "slow": 0.9, "fail": 0.25, "note": "quick, parties hard",
		"meters": {"chatty": 3, "party": 5, "alcoholic": 3, "smoking": 2}},
	"Johannes": {"speed": Character.WALK_SPEED * 0.9, "slow": 1.15, "fail": 0.03, "note": "careful, by the book",
		"meters": {"chatty": 2, "party": 2, "alcoholic": 4, "smoking": 3}},
	"Pia": {"speed": Character.WALK_SPEED * 1.2, "slow": 1.1, "fail": 0.1, "note": "reliable enough",
		"meters": {"chatty": 4, "party": 3, "alcoholic": 3, "smoking": 2}},
}

var rng := RandomNumberGenerator.new()
var _mates := {}        # name -> {"c": Character, "b": Brain, "station", "posted", "taking": bool, "level": float}
var _crowd: Node3D
var _opener: Node = null   # the garage door (garage.gd Opener): it only opens for the player by itself
var _own := ""             # BABY: who is on a job they took by themself ...
var _own_errand := {}      # ... and that errand
var _own_t := 0.0          # until the next one
var _own_look := 0.0
var _seen := {}            # job id -> its step when it could first be delegated (changed: the player is on it)
var _loose: Node3D = null  # a taken-over crate of a bar order without job or shift ...
var _loose_id := ""        # ... its task id ...
var _loose_by: Node = null # ... who took it ...
var _loose_spots: Array[Area3D] = []   # ... and where it goes

const Pace = preload("res://scripts/pace.gd")
var built := false

func _ready() -> void:
	_crowd = get_parent()
	rng.randomize()
	_own_t = rng.randf_range(OWN_PAUSE.x, OWN_PAUSE.y)
	var looks: Dictionary = (Templates as Script).get_script_constant_map().get("FLATMATES", {})
	for n: String in MATES:
		if n in Net.missing:
			continue
		var c: CharacterBody3D = Character.new()
		c.setup(looks[n] if looks.has(n) else Templates.random_guest(rng))
		c.name = n
		c.add_to_group("guests")
		c.position = _crowd.random_point(0) + Vector3(0, 0.05, 0)
		_crowd.add_child(c)
		var b: Node = Brain.new()
		b.name = "Brain"
		c.add_child(b)
		b.setup(_crowd, MATES[n].meters, rng)
		b.meters["aggressive"] = 1   # they never start fights
		b.is_flatmate = true
		_crowd.guests.append(c)
		var tag := Label3D.new()
		tag.text = n
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.pixel_size = 0.003
		tag.font_size = 40
		tag.outline_size = 10
		tag.position = Vector3(0, 2.05, 0)
		c.add_child(tag)
		_mates[n] = {"c": c, "b": b, "station": false, "posted": false, "taking": false,
			"level": rng.randf_range(0.0, 12.0) + 4.0 * float(MATES[n].meters.alcoholic)}
		if Pace.due(): await Pace.rest(self)
	var house := _crowd.get_parent().get_node_or_null("House")
	if house != null:
		for n: Node in house.get_children():
			if "panels" in n and "inside" in n:
				_opener = n
	built = true

# [{"name", "note", "busy": bool, "char", "state"}], all who are there tonight.
func list() -> Array:
	var out := []
	for n: String in _mates:
		out.append({"name": n, "note": MATES[n].note, "busy": busy(n), "char": _mates[n].c, "state": state(n)})
	return out

func state(who: String) -> String:
	var l: float = _mates[who].level if _mates.has(who) else 0.0
	return "drunk" if l >= DRUNK else ("tipsy" if l >= TIPSY else "sober")

func fail_chance(who: String) -> float:
	return DRUNK_FAIL if state(who) == "drunk" else float(MATES[who].fail)

# Does this one go wrong?
func botches(who: String) -> bool:
	return rng.randf() < fail_chance(who)

# The names of all who are there tonight.
func everybody() -> Array:
	return _mates.keys()

func character(who: String) -> Character:
	return _mates[who].c if _mates.has(who) else null

func busy(who: String) -> bool:
	return _mates.has(who) and (bool(_mates[who].station) or not _mates[who].b.errand.is_empty())

# Where they can stand for `at`, or INF.
func _spot_for(at: Vector3) -> Vector3:
	var q: Vector3 = _crowd.closest(at)
	if Vector2(q.x - at.x, q.z - at.z).length() > 0.4 or absf(q.y - at.y) > 0.4 or not _crowd.reachable(q):
		q = _stand(at)
	return q

func _walk_there(who: String, q: Vector3, face: Vector3, cb: Callable) -> void:
	_empty_hands(_mates[who])
	_mates[who].b.walk_to(q, cb, face)
	_mates[who].b.speed = MATES[who].speed

# Puts a free flatmate at `at`, facing `face`, until unstation(); cb(true/false) on arrival. False if they cannot.
func station(who: String, at: Vector3, face: Vector3, cb: Callable) -> bool:
	if not _mates.has(who) or busy(who) or _crowd.is_gone(_mates[who].c):
		return false
	var q := _spot_for(at)
	if q == Vector3.INF:
		return false
	_take(who)
	_mates[who].station = true
	_walk_there(who, q, face, cb)
	return true

func unstation(who: String) -> void:
	if _mates.has(who) and _mates[who].station:
		_mates[who].station = false
		_mates[who].b.free_mind()

# ---------- posts (bar, shot table): soft, they are not busy ----------

# A random free flatmate without a post who is not too drunk, "" if none.
func pick_post() -> String:
	var free := []
	for n: String in _mates:
		var m: Dictionary = _mates[n]
		if not busy(n) and not m.posted and not m.taking and state(n) != "drunk" and not _crowd.is_gone(m.c):
			free.append(n)
	return "" if free.is_empty() else str(free[rng.randi() % free.size()])

# Like station(), but send() / station() may take them away (post_left).
func post(who: String, at: Vector3, face: Vector3, cb: Callable) -> bool:
	if not _mates.has(who) or busy(who) or _mates[who].posted or _mates[who].taking or _crowd.is_gone(_mates[who].c):
		return false
	var q := _spot_for(at)
	if q == Vector3.INF:
		return false
	_mates[who].posted = true
	_walk_there(who, q, face, cb)
	return true

func unpost(who: String) -> void:
	if _mates.has(who) and _mates[who].posted:
		_mates[who].posted = false
		_mates[who].b.free_mind()

# About to get an order: give up the post.
func _take(who: String) -> void:
	if not _mates[who].posted:
		return
	_mates[who].taking = true   # pick_post() / post() from inside the signal must not take them again
	post_left.emit(who)
	unpost(who)
	_mates[who].taking = false

# ---------- kitchen ----------

# Who of them is in the kitchen, at its door (`door`) or still on the way in ("" = nobody).
func kitchen_user(door: Vector3, except := "") -> String:
	for n: String in _mates:
		var c: CharacterBody3D = _mates[n].c
		if n == except or _crowd.is_gone(c):
			continue
		var b: Node = _mates[n].b
		if _crowd.in_kitchen(c.global_position) or c.global_position.distance_to(door) < 1.2 or _crowd.in_kitchen(b.heading()):
			return n
		var e: Dictionary = b.errand
		if not e.is_empty() and int(e.i) < (e.goal as Array).size() and _crowd.in_kitchen(e.goal[e.i]):
			return n
	return ""

func needs_kitchen(door: Vector3, except := "") -> bool:
	return kitchen_user(door, except) != ""

func _empty_hands(m: Dictionary) -> void:
	if m.c.held != null:
		m.c.held.queue_free()
		m.c.held = null
	m.b.beer_sips = -1

# Sends a free flatmate to do `task` (one of jobs.helper_tasks(), or one with its own callables). False if they cannot go.
func send(who: String, task: Dictionary, say := "") -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var own := task.has("on_stop") or task.has("on_done")
	if (jobs == null and not own) or not _mates.has(who):
		return false
	var c: CharacterBody3D = _mates[who].c
	var b: Node = _mates[who].b
	if busy(who) or _crowd.is_gone(c):
		return false
	var stops: Array = (task.plan as Callable).call(who) if task.has("plan") else task.get("stops", [])
	if stops.is_empty():
		return false
	var id := str(task.get("id", ""))
	_take(who)
	b.free_mind()
	if not own:
		jobs.helper_begin(id, who)
	if say == "":
		say = "going" if state(who) == "sober" else "going_" + state(who)
	report.emit(who, id, say)   # the phone's line (data/messages.json)
	var goals: Array = []
	for s: Dictionary in stops:
		var q := _stand(s.at)
		if q == Vector3.INF:   # nowhere to stand: give up at once
			if Brain.log_tasks:
				print("crowd: %s cannot reach %s of %s" % [who, s.at, id])
			_finish(who, task, false)
			return true
		goals.append(q)
	_empty_hands(_mates[who])
	b.errand = {"task": task, "stops": stops, "i": 0, "goal": goals, "fails": botches(who), "drunk": state(who) == "drunk", "t": 0.0,
		"speed": MATES[who].speed, "slow": MATES[who].slow,
		"boss": Net.who(),
		"report": func(ok: bool) -> void: _report(who, task, ok),
		"done": func(ok: bool) -> void: _finish(who, task, ok),
		"carry": func(type: String) -> void: _carry(c, type)}
	_woozy(who)
	return true

# Everybody drops what they are doing (the party is over).
func abort_all() -> void:
	for n: String in _mates:
		unstation(n)
		unpost(n)
		if not _mates[n].b.errand.is_empty():
			_finish(n, _mates[n].b.errand.task, false)

# Book the job (once per errand).
func _report(who: String, task: Dictionary, ok: bool) -> void:
	var e: Dictionary = _mates[who].b.errand
	if e.get("reported", false):
		return
	e["reported"] = true
	var boss: Variant = e.get("boss")
	Net.as_player(boss if is_instance_valid(boss) else Net.local(), _book.bind(who, task, ok))

func _book(who: String, task: Dictionary, ok: bool) -> void:
	var e: Dictionary = _mates[who].b.errand
	var id := str(task.get("id", ""))
	var quiet: bool = e.get("quiet", false)
	if task.has("on_stop") or task.has("on_done"):
		if task.has("on_done"):
			(task.on_done as Callable).call(ok)
	else:
		var jobs := get_tree().get_first_node_in_group("jobs")
		if jobs != null:
			jobs.helper_end(id, ok)
	report.emit(who, id, "done" if ok else ("gave_up" if quiet else ("failed_drunk" if e.get("drunk", false) else "failed")))

func _finish(who: String, task: Dictionary, ok: bool) -> void:
	var m: Dictionary = _mates[who]
	if Brain.log_tasks:
		print("crowd: %s errand %s %s" % [who, task.get("id", ""), "done" if ok else "failed"])
	_report(who, task, ok)
	m.b.errand = {}
	_carry(m.c, "")
	_return_key(who)

# The key is never lost: whoever stops with it puts it back.
func _return_key(who: String) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and jobs.key_at == who:
		jobs.move_key("fridge")

func _carry(c: CharacterBody3D, type: String) -> void:
	var item: Node3D = null
	if Catalog.items().has(type):
		item = Catalog.make(type)
		for body: Node in item.find_children("*", "CollisionObject3D", true, false):
			body.free()   # a carried crate must not push anyone
	c.carry(item)
	c.set_meta("carrying", type if item != null else "")

# Tipsy (or worse) on an errand: slower on the way and at work. Also when it changes under way.
func _woozy(who: String) -> void:
	var m: Dictionary = _mates[who]
	var woozy := float(m.level) >= TIPSY
	m.b.errand["speed"] = float(MATES[who].speed) * (TIPSY_SPEED if woozy else 1.0)
	m.b.errand["pace"] = TIPSY_WORK if woozy else 1.0

# ---------- taking it off them ----------

# The hotspot's text while `who` carries something the player can take over, else "".
func _takeable(who: String, jobs: Node) -> String:
	var m: Dictionary = _mates[who]
	var e: Dictionary = m.b.errand
	if e.is_empty() or jobs == null or _crowd.is_gone(m.c):
		return ""
	var id := str(e.task.get("id", ""))
	if jobs.claimed.get(id, "") != who:
		return ""
	var item := str(m.c.get_meta("carrying", ""))
	match id:
		"restock_beer", "restock_long":
			if jobs.get("_helper_of").get(id) == jobs.modules.get("restock_bar") and not jobs.active.has("restock_bar"):
				return ""   # done without them
			if item == "beer_crate":   # the catalogue types they carry
				return "Take the beer crate"
			if item == "bottle_box":
				return "Take the long drink crate"
		"fridge":
			if item == "beer_crate" and jobs.active.has(id):
				return "Take the beer crate"
		"dj_overheat", "room5_overheat":
			if item.ends_with("receiver") and jobs.active.has(id):
				return "Take the receiver (I'll do it)"
	return ""

# The item goes from their hands into the player's, the job with it; they are free again, nothing has failed.
func _take_over(who: String) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var p := Net.who()
	if jobs == null or p == null or jobs.busy or _takeable(who, jobs) == "":
		return
	if p.held != null and is_instance_valid(p.held):
		var hud := jobs.get_node_or_null("hud")
		if hud != null:
			Net.flash(p, "Hands full", 1.5)
		return
	var m: Dictionary = _mates[who]
	var id := str(m.b.errand.task.id)
	m.b.errand = {}
	_carry(m.c, "")
	_return_key(who)
	m.b.free_mind()
	if not jobs.helper_takeover(id):   # an order for the bar without the restock job (bar_shift_job.gd)
		jobs.helper_end(id, false)     # its shelf spots come back
		_loose = jobs.modules["restock_bar"].give(id.trim_prefix("restock_"))
		_loose_id = id
		_loose_by = p
		Net.flash(p, "Put it on the bar counter", 3.0)
	m.c.face((p as Node3D).global_position)
	m.c.shrug()
	report.emit(who, id, "taken")

func _take_spots(jobs: Node) -> void:
	for n: String in _mates:
		var m: Dictionary = _mates[n]
		var hint := _takeable(n, jobs)
		if not m.has("spot"):
			if hint == "":
				continue
			m["spot"] = Hotspot.make(m.c, Vector3(0.8, 1.3, 0.8), Vector3(0, 1.05, 0), _take_over.bind(n))
		m.spot.set("hint", hint)
		m.spot.collision_layer = 0 if hint == "" else Hotspot.LAYER

# A taken-over bar order with no job and no shift running: the counter takes the crate and the bar is stocked.
func _loose_crate(jobs: Node) -> void:
	if _loose == null:
		return
	var p: Node = _loose_by if is_instance_valid(_loose_by) else null
	var bar: Node = jobs.modules.get("bar_shift") if jobs != null else null
	if bar == null or p == null or not is_instance_valid(_loose) or p.held != _loose:
		_drop_loose_spots()
		_loose = null
		return
	var live: bool = not bar.get("_on") and not jobs.active.has("restock_bar")
	var counter: Node3D = bar._find_bar()
	if live and _loose_spots.is_empty() and counter != null:   # over the "Start the bar shift" spots, a bit larger
		var use := func() -> void:
			if Net.who() == p and p.held == _loose:
				p.take().queue_free()
				_loose = null
				_drop_loose_spots()
				bar.helper_finish(_loose_id)
		_loose_spots = [
			Hotspot.make(counter, Vector3(2.28, 1.11, 0.66), Vector3(0.0, 0.525, 0.6075), use, "Restock the bar"),
			Hotspot.make(counter, Vector3(0.65, 1.11, 1.28), Vector3(-0.825, 0.525, -0.2775), use, "Restock the bar")]
	elif not live:
		_drop_loose_spots()

func _drop_loose_spots() -> void:
	for s: Area3D in _loose_spots:
		if is_instance_valid(s):
			s.collision_layer = 0
			s.queue_free()
	_loose_spots.clear()

# ---------- BABY: they pitch in ----------

# The open job a delegable task belongs to, "" for a plain order (bar stock).
func _job_of(jobs: Node, task_id: String) -> String:
	if jobs.active.has(task_id):
		return task_id
	for id: String in jobs.active:
		if id != "bar_shift" and jobs.modules.has(id) and jobs.get("_helper_of").get(task_id) == jobs.modules[id]:
			return id
	return ""

# Old enough, nobody's, and the player has not started on it.
func _untouched(jobs: Node, id: String) -> bool:
	if jobs.claimed.has(id) or jobs.age(id) < OWN_AGE:
		return false
	if (id == "door_shift" and float(jobs.active[id].at) < 5.0) or (id == "puke" and jobs.key_at == "player"):
		return false   # the opening shift; the player is on the way with the key
	if jobs.modules[id].has_method("untouched"):
		return jobs.modules[id].untouched(id)
	return str(jobs.active[id].step) == str(_seen[id])

func _pitch_in(dt: float, jobs: Node) -> void:
	if Settings.difficulty != 0 or Settings.practice or jobs == null:
		return
	if _own != "":
		if is_same(_mates[_own].b.errand, _own_errand):   # not busy(): they may be stationed again at once
			return
		_own = ""
		_own_t = rng.randf_range(OWN_PAUSE.x, OWN_PAUSE.y)
	_own_t -= dt
	_own_look -= dt
	var party := get_tree().get_first_node_in_group("party")
	if _own_look > 0.0 or jobs.busy or (party != null and party.stage != ""):
		return
	_own_look = 1.0
	for id: String in _seen.keys():
		if not jobs.active.has(id):
			_seen.erase(id)
	var open := []
	for t: Dictionary in jobs.helper_tasks():
		var id := _job_of(jobs, str(t.id))
		if id == "":
			continue
		if not _seen.has(id):
			_seen[id] = jobs.active[id].step
		if _own_t <= 0.0 and _untouched(jobs, id):
			open.append(t)
	if open.is_empty():
		return
	var task: Dictionary = open[rng.randi() % open.size()]
	var free := []
	for n: String in _mates:
		var m: Dictionary = _mates[n]
		if not busy(n) and not m.posted and not m.taking and state(n) != "drunk" and not _crowd.is_gone(m.c):
			free.append(n)
	if free.is_empty():
		return
	var who := str(free[rng.randi() % free.size()])
	if send(who, task, "own"):
		_own = who
		_own_errand = _mates[who].b.errand

# Walkable point next to `at` (which may be on a shelf or a table), reachable from the entrance. In the kitchen:
# reachable from just inside its door.
func _stand(at: Vector3) -> Vector3:
	var y := L.base(L.level_at(at.y + 0.1))
	var kitchen: bool = _crowd.in_kitchen(Vector3(at.x, y, at.z))
	var from := Vector3.INF
	if kitchen:
		if _crowd._find_kitchen().is_empty():
			return Vector3.INF
		from = _crowd._kitchen.inner
	for r: float in [0.0, 0.5, 0.8, 1.1, 1.4, 1.8, 2.2]:   # the last two: something big stands in front (attic window)
		for k in (1 if r == 0.0 else 8):
			var p := Vector3(at.x, y, at.z) + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 8.0)
			var q: Vector3 = _crowd.closest(p)
			if absf(q.y - y) < 0.3 and Vector2(q.x - at.x, q.z - at.z).length() < maxf(1.6, r + 0.2) and _crowd.in_kitchen(q) == kitchen \
					and _crowd.reachable(q, from):
				return q
	return Vector3.INF

func _physics_process(dt: float) -> void:
	var drunk := 0
	for n: String in _mates:
		drunk += int(state(n) == "drunk")
	var jobs := get_tree().get_first_node_in_group("jobs")
	for n: String in _mates:
		var m: Dictionary = _mates[n]
		var e: Dictionary = m.b.errand
		var was: float = m.level
		if e.is_empty():
			var l := minf(was + (RISE.x + RISE.y * float(MATES[n].meters.alcoholic)) * dt, 100.0)
			if was < DRUNK and l >= DRUNK:
				if drunk >= MAX_DRUNK:
					l = DRUNK - 0.1
				else:
					drunk += 1
			m.level = l
			if jobs != null and jobs.key_at == n:
				_return_key(n)
			continue
		m.level = maxf(was - SOBERING * dt, 0.0)
		if was >= DRUNK and float(m.level) < DRUNK:
			drunk -= 1
		_woozy(n)
		if e.get("waiting", false):
			continue
		e.t = float(e.t) + dt
		if float(e.t) > TIMEOUT:
			_finish(n, e.task, false)
	_garage_door(dt)
	_take_spots(jobs)
	_loose_crate(jobs)
	_pitch_in(dt, jobs)

# Guests are solid against the shut garage door: take it over while one is at it or inside.
func _garage_door(dt: float) -> void:
	if _opener == null or not is_instance_valid(_opener):
		return
	var near := false
	for g: Node3D in _crowd.guests:
		if not _crowd.is_gone(g) and (g.global_position.distance_to(_opener.centre) < _opener.DIST or _opener.inside.has_point(g.global_position)):
			near = true
			break
	_opener.set_physics_process(not near)
	if near:
		_opener.t = move_toward(_opener.t, 1.0, dt / _opener.TIME)
		var u: float = _opener.U_MAX * smoothstep(0.0, 1.0, _opener.t)
		for i in _opener.panels.size():
			_opener.place(_opener.panels[i], u + (i + 0.5) * _opener.PH)
