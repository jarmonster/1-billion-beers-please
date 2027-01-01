# FLATTASTIC in the quick lobby (child of quick.gd, host only): what player 1's phone can send into the house, and "everybody home".
# The models are tutorial/coach.gd _start_job(), _guest(), _drop_receiver() and _reset(); no lesson and no lines from anybody here.
extends Node

const Templates = preload("res://scripts/character/templates.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const WHO := "Flattastic"            # the pinned chat
const RECEIVERS := ["dj_overheat", "room5_overheat"]
const ROOMS := ["2:Living room", "1:Room 5"]   # their music
const LINGER := 30.0                 # s after their job until a guest walks home
const FAR := 10.0                    # everybody home: further from every player than this = gone at once
const GAME_JOBS := {"unclog": ["unclog"], "beer_pong": ["beer_pong"], "rage_cage": ["rage_cage"], "pour": ["bar_shift", "duo_bar"],
	"dance_a": ["dance"], "dance_c": ["dance"], "door_check": ["door_shift"], "volume": ["calm"]}   # minigame -> the job it must not lose
const ROWS := [["drunk", "Drunk guest"], ["angry", "Aggressive guest"], ["brawl", "Brawl (two of you)"], ["fresh_air", "Passed-out guest"],
	["puke", "Puke"], ["couple", "Blocked bathroom"], ["calm", "Neighbours"], ["fire", "Burning receiver"]]

var jobs: Node
var party: Node
var crowd: Node
var phone: Node
var _sent: Array = []      # {"h" guest, "kind" row, "job" ("" = a talk), "t" s since it was over}
var _pending := ""         # row that is being set up
var _volume := {}
var _brawl_guest: Node = null   # the hothead whose talk is to end in a fight
var _t := 0.0

func _process(dt: float) -> void:
	if phone == null:
		_hook()
		return
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.5
	_watch(0.5)

func _hook() -> void:
	var main := get_tree().current_scene
	if main == null:
		return
	var j := main.get_node_or_null("Jobs")
	if j == null or not j.built:
		return
	jobs = j
	party = main.get_node("Party")
	crowd = main.get_node("Crowd")
	phone = jobs.get_node("phone")
	phone.pin(WHO, options)
	phone.use_app()
	var snd := party.get_node_or_null("sound")
	if snd != null:
		_volume = snd.volume.duplicate()

# ---------- the rows ----------

func options() -> Array:
	var out := []
	for r: Array in ROWS:
		var why := _why(r[0])
		var row := {"text": r[1] if why == "" else "%s: %s" % [r[1], why], "quiet": true, "off": why != "", "cb": _choose.bind(r[0])}
		out.append(row)
	out[0]["section"] = "Send in:"
	out[0]["head"] = "Send in:"
	out.append({"text": "Everybody home", "quiet": true, "section": "Enough?", "cb": _choose.bind("home")})
	return out

# "" = can go now, else why not, short.
func _why(key: String) -> String:
	if _pending == key:
		return "on the way"
	if not crowd.ready_nav or _pending != "":
		return "wait"
	match key:
		"drunk", "angry":
			if _sent.any(func(e: Dictionary) -> bool: return e.kind == key and _here(e.h)):
				return "already here"
			var t: Node = jobs.get_node("talk_job")
			return "" if not t._on and party.stage == "" else "not now"
		"brawl":
			if jobs.active.has("brawl"):
				return "already here"
			return "needs two" if Net.count() < 2 else ""
		"fire":
			if RECEIVERS.any(func(id: String) -> bool: return jobs.can_start(id)):
				return ""
			return "already burning" if RECEIVERS.any(func(id: String) -> bool: return jobs.active.has(id)) else "not now"
		"calm":
			if jobs.active.has("calm"):
				return "already here"
			var nb: Node = jobs.get_node_or_null("neighbours_job")
			return "they are leaving" if nb != null and nb.is_here() else ""
		_:
			if jobs.active.has(key):
				return "already here"
			if key == "couple" and jobs.modules.couple.under_way():
				return "on the way"
			return "" if jobs.can_start(key) else ("no bathroom free" if key == "couple" else "not now")

func _choose(key: String) -> void:
	_go.call_deferred(key)   # after the phone has finished with the press

func _go(key: String) -> void:
	if key == "home":
		phone.close()
		_home()
		return
	var why := _why(key)
	if why != "":
		Net.flash(Net.who(), why.capitalize(), 2.0)
		return
	phone.close()
	_pending = key
	await _send(key)
	_pending = ""

# ---------- sending in ----------

func _send(key: String) -> void:
	match key:
		"drunk", "angry":
			var angry := key == "angry"
			var h := _guest(_near(2.5), {"aggressive": 5 if angry else 1, "alcoholic": 3 if angry else 5, "chatty": 5})
			if not angry:
				h.get_node("Brain").drunk = 70.0
			_track(h, key, "")
			await _frames(3)
			var t: Node = jobs.get_node("talk_job")
			if is_instance_valid(h) and not t._on and party.stage == "":
				if angry:   # one question, then they swing whatever is said (as in the lesson)
					t.brawl = "light"
					_brawl_guest = h
				t._begin(h, "aggressive" if angry else "drunk")
		"brawl":
			var at := _room_near()
			var two := [_guest(at, {"aggressive": 5}), _guest(at, {"aggressive": 5})]
			for h: CharacterBody3D in two:
				_track(h, key, "brawl")
			# brawl_job.gd takes any two guests in the house: at once, and with everybody else out of its sight for that moment
			var hidden: Array = crowd.guests.filter(func(g: Node) -> bool: return not g in two and not g.has_meta("door_guest"))
			for g: Node in hidden:
				g.set_meta("door_guest", true)
			var ok: bool = jobs.start("brawl")
			for g: Node in hidden:
				g.remove_meta("door_guest")
			if not ok:
				_failed(two)
		"fresh_air":
			await _frames(1)
			if jobs.start("fresh_air"):
				_track(jobs.modules.fresh_air.guest, key, "fresh_air")
		"puke":
			var h := _guest(_near(2.5), {"alcoholic": 5, "aggressive": 1})
			_track(h, key, "puke")
			await _frames(3)
			if not jobs.start("puke"):
				_failed([h])
				return
			_puke_close(jobs.modules.puke)
		"couple":
			var two := [_guest(_near(2.0), {"aggressive": 1}), _guest(_near(3.0), {"aggressive": 1})]
			for h: CharacterBody3D in two:
				_track(h, key, "couple")
			await _frames(3)
			if not jobs.start("couple"):
				_failed(two)
				return
			var m: Node = jobs.modules.couple
			if m._key != "" and not crowd._couple.is_empty():   # no long walk: to the door
				var door: Vector3 = crowd.bathroom_door(m._key)
				var who: Array = crowd._couple.who
				for i in 2:
					if not _sent.any(func(e: Dictionary) -> bool: return e.h == who[i]):
						_track(who[i], key, "couple")
					who[i].global_position = crowd.closest(door) + Vector3(i * 0.4 - 0.2, 0.05, 0)
					who[i].reset_physics_interpolation()
					crowd._couple_walk(i)   # a new way from here: the old one starts where they came in
		"calm":
			var snd := party.get_node_or_null("sound")
			if snd != null:
				for k: String in ROOMS:
					snd.set_volume(k, 10.0)
			if not jobs.start("calm"):
				_restore_volume()
				Net.flash(Net.who(), "No music to complain about", 3.0)
		"fire":
			var free: Array = RECEIVERS.filter(func(id: String) -> bool: return jobs.can_start(id))
			if free.is_empty():
				return
			var here := L.level_at((Net.local() as Node3D).global_position.y + 0.3)
			free.sort_custom(func(a: String, _b: String) -> bool: return here == (2 if a == "dj_overheat" else 1))
			jobs.start(free[0])

func _failed(guests: Array) -> void:
	Net.flash(Net.who(), "Not now", 2.0)
	for h: CharacterBody3D in guests:
		crowd.kick_out(h)

# A new guest, standing at `at`.
func _guest(at: Vector3, meters: Dictionary) -> CharacterBody3D:
	var h: CharacterBody3D = crowd.add_guest({}, meters)
	h.global_position = crowd.closest(at) + Vector3(0, 0.05, 0)
	h.reset_physics_interpolation()
	var b: Node = h.get_node("Brain")
	b.bladder = 100.0
	b.free_mind()
	return h

# A spot about `d` metres from player 1 on their floor, in front if there is room: never through a wall.
func _near(d: float) -> Vector3:
	var p := Net.local() as CharacterBody3D
	var from := p.global_position
	var space := p.get_world_3d().direct_space_state
	var ahead := -p.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	for a: float in [0.0, 35.0, -35.0, 75.0, -75.0, 125.0, -125.0, 180.0]:
		var dir := ahead.rotated(Vector3.UP, deg_to_rad(a))
		var eye := from + Vector3(0, 1.0, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * (d + 0.45), 1)
		q.exclude = [p.get_rid()]
		var hit := space.intersect_ray(q)
		var far := d if hit.is_empty() else eye.distance_to(hit.position) - 0.45
		if far < 1.1:
			continue
		var at: Vector3 = crowd.closest(from + dir * far)
		if absf(at.y - from.y) < 0.5 and at.distance_to(from) > 0.8:
			return at
	return crowd.closest(from)

# The nearest floor point on player 1's level that passes `good` (round them in a widening spiral), or INF.
# The entrance they start in is small and all doors: the next fit place may be some metres down the hallway.
func _nearest(good: Callable) -> Vector3:
	var from := (Net.local() as Node3D).global_position
	var indoors := Rooms.room_at(from) != ""
	for k in 700:
		var q: Vector3 = crowd.closest(from + Vector3(1.6 + k * 0.03, 0, 0).rotated(Vector3.UP, k * 2.4))
		if absf(q.y - from.y) < 0.5 and q.distance_to(from) > 1.4 \
				and (not indoors or Rooms.room_at(q) != "") and good.call(q) and crowd.reachable(q, from):
			return q
	return Vector3.INF

# Room for a scuffle and two behind them (brawl_job.gd), else just near.
func _room_near() -> Vector3:
	var at := _nearest(jobs.modules.brawl._room)
	return at if at != Vector3.INF else _near(2.5)

# The module may pick any floor in the house: bring the puddle near player 1.
func _puke_close(m: Node) -> void:
	var at := _nearest(func(p: Vector3) -> bool: return m._valid(p) != Vector3.INF)
	if at != Vector3.INF:
		m._anchor.global_position = m._valid(at)
		m._text = ""
		m._update()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

# ---------- going home by themselves ----------

func _track(h: CharacterBody3D, kind: String, job: String) -> void:
	if h != null:
		_sent.append({"h": h, "kind": kind, "job": job, "t": 0.0})

# At the party and not on the way out.
func _here(h: Variant) -> bool:
	return is_instance_valid(h) and not crowd.is_gone(h) and h.get_node("Brain").task_name() != "leave"

# Somebody is talking to them, fighting them or still busy with them.
func _engaged(h: CharacterBody3D) -> bool:
	for s: Node in jobs.get_node("talk_job")._sessions():
		if s._hero == h or s.confronting(h) or s._fetch.get("hero") == h:
			return true
	var air: Node = jobs.modules.get("fresh_air")
	return crowd.in_couple(h) or h.has_meta("brawling") or (air != null and air.state != "" and air.guest == h)

func _watch(dt: float) -> void:
	var t: Node = jobs.get_node("talk_job")
	if t.brawl != "" and (not is_instance_valid(_brawl_guest) or (t._hero != _brawl_guest and not t.confronting(_brawl_guest))):
		t.brawl = ""
		_brawl_guest = null
	for e: Dictionary in _sent.duplicate():
		if not _here(e.h):
			_sent.erase(e)
			continue
		if (e.job != "" and jobs.active.has(e.job)) or _engaged(e.h):
			e.t = 0.0
			continue
		e.t += dt
		if e.t >= LINGER:
			crowd.kick_out(e.h)
			_sent.erase(e)

# ---------- everybody home ----------

func _busy_with(p: Node) -> String:
	return str(Net.as_player(p, func() -> String:
		if not jobs.busy:
			return ""
		var g: Node = jobs.current
		return str(g.get("id")) if g != null else "?"))

func _home() -> void:
	# what somebody is in the middle of stays
	var keep: Array = []
	for p: Node in Net.players():
		keep.append_array(GAME_JOBS.get(_busy_with(p), []))
	if jobs.locked or Net.players().any(func(p: Node) -> bool: return Net.state(p).locked):
		keep.append("door_shift")
	var air: Node = jobs.modules.get("fresh_air")
	if air != null and air.state == "player":
		keep.append("fresh_air")
	var t: Node = jobs.get_node("talk_job")
	var talking: Array = []   # guests in a talk or a fight that is being played
	for s: Node in t._sessions():
		if s._on and _busy_with(s._me()) != "":
			talking.append(s._hero)
			continue
		s._drop_fetch()
		if s._queued != null:
			var q: Node = s._queued
			s._queued = null
			s._done_confront(q)
		if s._on:
			s._finish()
	if talking.is_empty():
		t.brawl = ""
	if not jobs.claimed.is_empty():
		crowd.flatmates.abort_all()
		jobs.claimed.clear()
	var bar: Node = jobs.modules.get("bar_shift")
	if bar != null and bar.has_method("leave_all") and not keep.has("bar_shift"):
		bar.leave_all()
	for job: String in jobs.active.keys():
		if not keep.has(job):
			_end(job)
	jobs.modules.couple.call_off()
	# guests
	for h: CharacterBody3D in crowd.guests.duplicate():
		if not is_instance_valid(h) or crowd.is_gone(h) or talking.has(h) or h.get_node("Brain").is_flatmate:
			continue
		if (keep.has("door_shift") and h.has_meta("door_guest")) or (keep.has("fresh_air") and air.guest == h):
			continue
		h.remove_meta("door_guest")
		crowd.kick_out(h)
		if Net.players().all(func(p: Node3D) -> bool: return p.global_position.distance_to(h.global_position) > FAR):
			crowd.vanish(h)
	_sent = _sent.filter(func(e: Dictionary) -> bool: return _here(e.h))
	# meters
	party.fun = 60.0
	party.danger = 10.0
	party._hit.clear()
	party._fight_at = -1000.0
	for p: Node in Net.players():
		Net.as_player(p, func() -> void:
			party.calm_down()
			party.drunk = 0.0
			party.aura = 0.0)
	# the mess
	for p: Node in Net.players():
		if p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")).begins_with("trash_bag"):
			p.take().queue_free()
	var inv := jobs.get_node_or_null("inventory")
	if inv != null:
		for thing: Node in inv.things.duplicate():
			if str(thing.get_meta("item", "")).begins_with("trash_bag"):
				inv.things.erase(thing)
				thing.free()
	for g: String in ["trash_bags", "empties"]:
		for n: Node in get_tree().get_nodes_in_group(g):
			if n.get_parent() != null and not n.get_parent().is_in_group("player"):
				n.queue_free()
	# the house
	_restore_volume()
	for w: Node in get_tree().get_nodes_in_group("windows"):
		if w.open and w.has_method("set_open"):
			w.set_open(false)
	jobs.move_key("fridge")
	var door := get_tree().get_first_node_in_group("kitchen_door")
	if door != null and door.unlocked and door.inside_name() == "" and not crowd._player_in("0:Kitchen"):
		door.set_unlocked(false)
	Net.flash(null, "Everybody went home" if keep.is_empty() and talking.is_empty() else "Everybody else went home", 3.0)

func _restore_volume() -> void:
	var snd := party.get_node_or_null("sound")
	if snd != null:
		for k: String in _volume:
			snd.set_volume(k, _volume[k])

func _end(job: String) -> void:
	if job in RECEIVERS:
		_drop_receiver(job)
	elif job == "door_shift":
		var d: Node = jobs.modules.door_shift
		d._release()
		d._remove_marker()
	jobs.complete(job, false)

# receiver_job.gd has no way back of its own: a fresh unit goes into the set's place (coach.gd, here for every player).
func _drop_receiver(id: String) -> void:
	var m: Node = jobs.modules[id]
	var s: Dictionary = m._st.get(id, {})
	if s.is_empty():
		return
	for p: Node in Net.players():
		var held: Node3D = m._held(p)
		if held != null and (held == s.node or str(held.get_meta("fresh_receiver", "")) == id):
			var n: Node3D = p.take()
			if n != s.node:
				n.queue_free()
	if not s.done:
		if s.old == "in":
			m._unplug(s)
		if is_instance_valid(s.node):
			s.node.queue_free()
		m._install(id)
	for k: String in ["spot", "floor_spot", "mark"]:
		if s.has(k) and is_instance_valid(s[k]):
			s[k].queue_free()
	m._st.erase(id)
	m._sync()
