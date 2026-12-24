# The tutorial (group "tutorial", child of main): Nico in the phone sets the empty house up for one task after another,
# watches how it goes and judges. It opens with a lesson about the phone itself: a chat, step by step (data "lesson").
# Its first question: "Teach me" = the lesson, the meters, then every task in data "order" without choosing (_run); "I've
# done this before" (asked twice) = the flat list in the FLATTASTIC app (phone.use_app). Texts: data/tutorial.json, key
# names as {phone} etc.
# "Teach me" cannot be rushed, skipped or broken, whatever is pressed:
#   - Nico writes at his own pace; answers only show up once his last line has been read (talking()) and nothing else is
#     about to be said, and then stay until they are answered. Hints meanwhile (_whisper) leave them alone.
#   - The House is opened through the phone's chat list (_to_house); picking Nico there instead: _chat_opened.
#   - A failed task starts again by itself (_tries): 1 a short word, 2 simpler words and an easier game (_ease), 3 Nico does
#     it himself (phase "demo"). One that cannot go on is set up anew (_broken).
#   - Whoever stands around gets ever clearer hints (_watch, _nag), whoever tries but gets nowhere for WORK s a demo.
#   - Everything that does not belong to the task is switched off (_fence, _allowed); there is nothing to skip with.
#   - "Give up" in the Esc menu, also in a minigame, is the way to the main menu (on_give_up).
extends Node

const Templates = preload("res://scripts/character/templates.gd")
const MENU := "res://scenes/menu.tscn"
const DATA := "res://data/tutorial.json"
const WHO := "Nico"
const ROOMS := ["2:Living room", "1:Room 5"]
const RECEIVERS := ["dj_overheat", "room5_overheat"]
const PauseMenu = preload("res://scripts/pause_menu.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Rooms = preload("res://scripts/rooms.gd")
const ShowStates = preload("res://scripts/tutorial/show_states.gd")
const GAMES := ["beer_pong", "rage_cage"]
const OPEN_SET := ["volume", "pour"]          # minigames whose "Give up" only closes them
const HANDS := ["fresh_air", "puke", "fridge", "restock_bar", "bar_shift", "dj_overheat", "room5_overheat"]   # free hands needed
const TALKED := ["talk_good", "talk_okay", "talk_wrong", "talk_angry", "gift", "refuse", "too_late", "challenge", "fight_won", "fight_lost"]
const NAG := [18.0, 40.0, 70.0]   # s without progress until the 1st, 2nd, 3rd hint ...
const NAG_MORE := 40.0            # ... then every so many
const NAG_MOST := 90.0            # never longer than this without a word
const WORK := 150.0               # s of trying without progress, then Nico does it
const WORK_ALL := 480.0           # ... or this long on one task
const MATE_T := 35.0              # a flatmate's work in the lesson takes no longer
const SLOW := {"unclog": 150.0, "beer_pong": 480.0, "rage_cage": 480.0, "punchout": 240.0}   # s, the longest game
const ASLEEP := 70.0              # s without touching anything in one of them
const TICK := 0.2
const FAILS := 3                  # so many failures and Nico does it
const TIPSY := 45.0               # nobody starts a task drunker than this
const BOZOS := 3                  # so often in the wrong chat and he opens The House himself

var data := {}
var jobs: Node
var party: Node
var crowd: Node
var player: Node3D
var phone: Node
var cur := {}              # {"id", "job", "t", "phase": "pending" / "run", "base": tally before}
var done := {}             # id -> true
var _run := false          # the run-through: the next task starts by itself
var _queue: Array = []     # its tasks still to come
var _n := 0                # number of the current one
var _gap := 0.0            # s after Nico's last message until the next one starts
var _redo := ""            # the task to start again instead of the next one
var _tries := 0            # how often the current one has failed
var _redos := 0            # ... had to be set up anew without anybody's fault
var _read_t := 0.0         # s until his last line has been read
var _ask: Array = []       # answers in place of the step's own ("Really?")
var _opened := false       # the phone has been up in this step
var _idle := 0.0           # s without progress
var _work := 0.0           # ... of them with the player busy
var _work_all := 0.0       # s busy on this task
var _since := 0.0          # s since Nico's last word
var _nags := 0
var _sig := ""             # what counts as progress when it changes
var _near := INF           # shortest way to the target so far
var _was := Vector3.ZERO
var _moved := 0.0
var _tick := 0.0
var _fenced := {}          # hotspots switched off
var _leaving := false
var _gone := 0.0           # s the running task has had nothing to aim at
var _say: Array = []       # [{"t", "text"}] Nico's messages to come
var _last := {}            # pool -> last line used
var _sweep_t := -1.0       # s until the guests are sent home
var _retry := 0.0
var _feed := 0.0
var _volume := {}
var _final := false
var _marker: Area3D        # task "fresh_air": where to take them
var _step := -1            # step of the phone lesson (data.lesson), -1 = over
var _next_t := 0.0         # s until the lesson goes on after the order went out
var _told := false         # the house has written about the empties
var _guide: Node
var _shows: Node           # the showing of the meters and the aura
var _show_next := ""       # the set to show once the line about it has been read

func _ready() -> void:
	_shows = ShowStates.new()
	add_child(_shows)
	add_to_group("tutorial")
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var main := get_parent()
	jobs = main.get_node("Jobs")
	for id: String in data.tasks.keys():   # a job this house does not have
		if jobs.JOBS.has(id) and not jobs.modules.has(id):
			data.tasks.erase(id)
			data.order.erase(id)
	party = main.get_node("Party")
	crowd = main.get_node("Crowd")
	player = main.get_node("Player")
	phone = jobs.get_node("phone")
	phone.pin(WHO, options, _status)
	phone.allow = _allowed
	phone.chat_opened.connect(_chat_opened)
	_guide = jobs.get_node("guide")
	_guide.goals = goals
	get_tree().node_added.connect(_node_added)
	jobs.completed.connect(_completed)
	var snd := party.get_node_or_null("sound")
	if snd != null:
		_volume = snd.volume.duplicate()
	_shows.data = data.shows
	_shows.jobs = jobs
	_shows.party = party
	_shows.phone = phone
	_begin_step(0, [], 0.5)

func _exit_tree() -> void:
	Settings.practice = false

# ---------- the phone lesson ----------

# Nico's lines of step i (after `before`, his answer to mine), then he waits for an answer or for what "until" says:
# "open" = the phone has been up, "sent" = a flatmate is on the empties. A step with neither ends the lesson.
func _begin_step(i: int, before := [], delay := 0.4) -> void:
	_step = i
	_ask = []
	_opened = false
	_progress()
	var s: Dictionary = data.lesson[i]
	_tell(before + s.say, delay)
	if not s.has("answers") and not s.has("until"):
		_step = -1
		_run = true
		_queue = (data.order as Array).duplicate()
		_gap = 0.5

# Is this the step where a flatmate has to be sent?
func _sending() -> bool:
	return _step >= 0 and str(data.lesson[_step].get("until", "")) == "sent"

func _lesson_options() -> Array:
	if talking() or cur.has("bozo") or _sending() and (jobs.claimed.has("tidy") or done.has("mate")):
		return []   # (somebody is on the way: the next step comes by itself)
	var out := []
	for a: Dictionary in (_ask if not _ask.is_empty() else data.lesson[_step].get("answers", [])):
		out.append({"text": a.text, "quiet": a.get("do") == "house", "careful": a.get("do", "") in ["sure", "skip"], "cb": _answer.bind(a)})
	if not out.is_empty():
		out[0]["head"] = "Answer Nico:"
	return out

func _answer(a: Dictionary) -> void:
	if talking():
		return
	match str(a.get("do", "")):
		"sure":
			_ask = data.lesson_sure.answers
			_progress()
			_tell(data.lesson_sure.say, 0.3)
		"skip":   # done this before: the chore app
			_step = -1
			_ask = []
			phone.use_app()
			_tell(data.lesson_skip, 0.3)
		"house":
			if cur.is_empty():
				choose("mate", true)
				if not cur.is_empty():
					cur["lesson"] = true
			_to_house()
		_:
			_begin_step(_step + 1, a.get("them", []))

func _lesson(dt: float) -> void:
	var until := str(data.lesson[_step].get("until", ""))
	_opened = _opened or phone.open
	if until == "open" and _opened and not talking():
		_begin_step(_step + 1)
	elif until == "sent":
		if not _told and jobs.active.has("tidy"):
			_told = true
			phone.announce("tidy")
		if jobs.claimed.has("tidy") or done.has("mate"):
			_next_t += dt
			if _next_t > 2.5:   # their "on my way" first
				_begin_step(_step + 1)   # the way back to his chat is the player's: nothing is pulled from under a thumb
		else:
			_next_t = 0.0

# Off to the chat list, to pick The House there.
func _to_house() -> void:
	if not cur.is_empty():
		cur["list"] = true
	phone.show_list()

# In the list, on the way to The House, they picked him.
func _chat_opened(who: String) -> void:
	if who != WHO or not _guarded() or not cur.has("list") or cur.has("bozo") or jobs.claimed.has("tidy"):
		return
	cur["bozo"] = true
	cur["bozos"] = int(cur.get("bozos", 0)) + 1
	_tell([data.bozo_last if cur.bozos >= BOZOS else _pick("bozo", data.bozo)], 0.2)

# He has said it and it has been read: the list again.
func _after_bozo() -> void:
	cur.erase("bozo")
	if not phone.open or phone.on_list() or phone._chat != WHO:
		return
	if jobs.claimed.has("tidy"):
		return
	if cur.bozos >= BOZOS:
		phone.show_chat(phone.HOUSE)
	else:
		phone.show_list()

# ---------- Nico talks ----------

# A line is a string, or {"text", "point": the HUD meter it is about, "show": the set of data "shows" played after it}.
func _tell(lines: Array, delay := 0.0) -> void:
	var at := delay
	for m: Dictionary in _say:
		at = maxf(at, float(m.t) + _reading(m.text))
	for line: Variant in lines:   # the next one only when this one has been read
		var d: Dictionary = line if line is Dictionary else {"text": line}
		var text := Settings.fill(str(d.text))
		at = maxf(at, _typing_time(text))   # the dots come first and are part of the wait
		_say.append({"t": at, "text": text, "point": str(d.get("point", "")), "show": str(d.get("show", ""))})
		at += _reading(text)

func _typing_time(text: String) -> float:
	return clampf(0.5 + text.length() * 0.01, 0.6, 1.5)

# Is he writing, or has his last line only just arrived?
func talking() -> bool:
	return not _say.is_empty() or _read_t > 0.0 or _showing()

func _showing() -> bool:
	return _show_next != "" or _shows.running()

# The line about it has been read: show it. What he says next comes right after.
func _start_show() -> void:
	_shows.start([_show_next])
	_show_next = ""
	if not _say.is_empty():
		var early := maxf(float(_say[0].t) - _typing_time(_say[0].text), 0.0)
		for m: Dictionary in _say:
			m.t -= early

func _meters_again() -> void:
	_shows.start.call_deferred(data.shows.keys())   # after the phone is done with the click

func _hush() -> void:
	_say.clear()
	_show_next = ""
	_shows.stop()

# At once, without the dots and without hiding any answers.
func _whisper(text: String) -> void:
	phone.message(WHO, text)
	_since = 0.0

func _point_out(meter: String) -> void:
	var hud := jobs.get_node_or_null("hud")
	if meter != "" and hud != null and hud.has_method("point_out"):
		hud.point_out(meter)

func _reading(text: String) -> float:
	return clampf(0.9 + text.length() * 0.045, 1.6, 6.5)

func _pick(pool: String, list: Array) -> String:
	var wrong := "Atta boy" if Templates.avatar().get("female", false) else "Good girl"   # as the avatar looks
	var rest := list.filter(func(s: String) -> bool: return s != _last.get(pool, "") and not s.begins_with(wrong))
	var s: String = (rest if not rest.is_empty() else list).pick_random()
	_last[pool] = s
	return s

# grade: great / ok / late / failed / gave_up / mate / shown
func _rate(id: String, grade: String) -> void:
	var key := "brawl" if id == "talk_aggressive" else id.get_slice("_", 0) if id.begins_with("talk_") else id
	var text := _pick("line", data.lines[grade])
	var jokes: Dictionary = data.jokes.get(key, {})
	var side := "good" if grade in ["great", "ok"] or id == "mate" and grade == "mate" else "bad"
	if not grade in ["gave_up", "shown"] and jokes.has(side):
		text += " " + _pick("joke", jokes[side])
	_tell([text], 0.6)

# ---------- the menu in his chat ----------

func _label(id: String) -> String:
	return str(data.tasks[id].label)

func options() -> Array:
	if _step >= 0:
		return _lesson_options()
	return _run_options() if _run else _list_options()

func _send_row() -> Dictionary:
	return {"text": "Send somebody (%s)" % phone.HOUSE, "cb": _to_house if _run else phone.show_chat.bind(phone.HOUSE), "quiet": true}

# The run-through: nothing to choose, but one task is done in the other chat.
func _run_options() -> Array:
	if talking() or cur.has("bozo") or str(cur.get("id", "")) != "mate" or cur.has("lesson") or str(cur.phase) != "run" or jobs.claimed.has("tidy"):
		return []
	var row := _send_row()
	row["head"] = _status()
	return [row]

# The heading in his chat while there is nothing to answer.
func _status() -> String:
	if not _run or cur.is_empty() or cur.has("lesson"):
		return ""
	return "Now: %s\n%d of %d" % [_label(cur.id), _n, data.order.size()]

# Choosing: every task in one list, ticks for the done ones, the first one still open preselected.
func _list_options() -> Array:
	var out := []
	if not cur.is_empty():
		out.append({"text": "Drop: " + _label(cur.id), "cb": give_up_task})
	if not jobs.helper_tasks().is_empty():
		out.append(_send_row())
	if cur.is_empty():
		out.append({"text": "Meters again", "cb": _meters_again, "quiet": true})
	var ticked := 0
	var preset := false
	for id: String in data.order:
		var row := {"text": ("[x] " if done.has(id) else "[ ] ") + _label(id), "say": _label(id), "cb": choose.bind(id),
			"label": _label(id), "done": done.has(id)}   # the last two: chore_app.gd draws its own checkbox
		if data.headings.has(id):
			row["section"] = data.headings[id]
		if done.has(id):
			ticked += 1
		elif not preset and str(cur.get("id", "")) != id:
			preset = true
			row["default"] = true
		out.append(row)
	if _final:
		out.append({"text": "Back to the main menu", "cb": _leave, "default": not preset})
	out[0]["head"] = "Pick something to try\n(%d of %d done)" % [ticked, data.order.size()]
	out[0]["rows"] = 8
	return out

# ---------- the run-through ----------

func _run_tick(dt: float) -> void:
	if talking() or jobs.busy or jobs.locked or party.stage != "" or player.frozen:
		return
	_gap -= dt
	if _gap > 0.0:
		return
	if _redo != "":
		_again()
	else:
		_advance()

func _advance() -> void:
	_tries = 0
	_redos = 0
	_work_all = 0.0
	if _queue.is_empty():
		_run = false
		_final = true
		_reset()
		_unfence()
		phone.use_app()
		_tell(data.final)
		return
	var id: String = _queue.pop_front()
	_n = data.order.size() - _queue.size()
	choose(id, false, str(data.run.first if _n == 1 else data.run.next) % [_label(id), _n, data.order.size()])

func _again() -> void:
	var id := _redo
	_redo = ""
	choose(id)

# What he says at the start of a task: the more often it has failed, the simpler.
func _intro(id: String, lead: String) -> Array:
	var t: Dictionary = data.tasks[id]
	if not _run or _tries + _redos == 0:
		return ([lead] if lead != "" else []) + t.intro
	match _tries:
		0:   # set up anew: he has said so already
			return []
		1:
			return [_pick("redo", data.run.redo) % _label(id)]
		2:
			return [_pick("easier", data.run.easier)] + t.simple
	return [_pick("demo", data.run.demo)]

# Where they stood in line: everybody goes.
func _clear_line() -> void:
	var d: Node = jobs.modules.door_shift
	for g: Dictionary in d._line:
		if is_instance_valid(g.h):
			g.h.remove_meta("door_guest")
			crowd.vanish(g.h)
	d._line.clear()

# The running task cannot go on and nobody is to blame: the same one again, from scratch.
func _broken() -> void:
	var id: String = cur.id
	if _step >= 0:   # the flatmate lesson: ask again, at the third go let it be
		_abort()
		_told = false
		_redos += 1
		if _redos > 2:
			done["mate"] = true
		elif _sending():   # later on it no longer matters
			_tell([_pick("broken", data.run.broken)])
		return
	_abort()
	_reset()
	_say.clear()
	if not _run:
		_tell([data.cant])
		return
	_redos += 1
	_gap = 0.5
	if _redos > 90:   # not in this house
		done[id] = true
		_tell([data.run.never])
		return
	_redo = id
	if _redos > 3:
		_tries = FAILS
	else:
		_tell([_pick("broken", data.run.broken)])

# Nico does it himself.
func _demo() -> void:
	_say.clear()
	cur["wait"] = 1.5
	cur["demo"] = true
	_under_way()
	_tell([_pick("demo", data.run.demo)])

func _demo_tick(dt: float) -> void:
	if talking() or jobs.busy or jobs.locked or party.stage != "" or player.frozen:
		return
	cur.wait -= dt
	if cur.wait > 0.0:
		return
	var id: String = cur.id
	var job: String = cur.job
	if id.begins_with("talk_"):
		_quit_talk()
		if is_instance_valid(cur.get("hero")):
			cur.hero.get_hit(player.global_position)
			crowd.kick_out(cur.hero)
	elif id == "mate" and jobs.active.has(job):
		_mate_done()
	elif jobs.active.has(job):
		_do_job(job)
	_finished("shown")

# The work of a job as its module would book it, without the player.
func _do_job(job: String) -> void:
	var m: Node = jobs.modules[job]
	jobs.by_helper = true   # not the player's merit
	match job:
		"tidy", "unclog", "couple", "door_shift":
			m.helper_finish(job)
		"dj_overheat", "room5_overheat":
			if player.held != null and is_instance_valid(player.held):
				var n: Node3D = player.take()
				if n != m._st[job].node:
					n.queue_free()
			m.helper_finish(job)
		"fresh_air":   # he is quick: they sit in the fresh air already
			if m.state == "player":
				m._let_go()
			m.guest.global_position = m.goal
			m.state = "helper"
			m.helper_finish(job)
		"puke":
			m._wipe_up()
			m.helper_finish(job)
			jobs.move_key("fridge")
		"restock_bar":
			for kind: String in m._missing.duplicate():
				m._deliver(kind)
		"calm":
			jobs.get_node("neighbours_job").hush()
	if jobs.active.has(job):
		jobs.complete(job, true)
	jobs.by_helper = false

# Whoever is on the empties has them.
func _mate_done() -> void:
	var f: Node = crowd.flatmates
	var who := str(jobs.claimed.get("tidy", ""))
	var e: Dictionary = f._mates[who].b.errand if who != "" else {}
	if not e.is_empty():
		f._finish(who, e.task, true)
	if jobs.active.has("tidy"):   # nobody was free
		_do_job("tidy")

# ---------- keeping the task in one piece ----------

func _guarded() -> bool:
	return (_run or _step >= 0) and not _leaving

# May this be handed out to a flatmate now?
func _allowed(todo: String) -> bool:
	return not _guarded() or todo == "tidy" and not cur.is_empty() and str(cur.id) == "mate"

# Does this hotspot fit the running task? By the module it belongs to.
func _fits(s: Area3D) -> bool:
	var cb: Callable = s.on_interact
	var owner_: Object = cb.get_object()
	if owner_ == null:
		return true
	if str(cur.get("phase", "")) == "demo":
		return false
	var id := str(cur.get("id", ""))
	var job := str(cur.get("job", ""))
	if owner_ == jobs.get_node_or_null("pickups_job"):
		return not job in HANDS
	if owner_ == jobs.get_node_or_null("shots_job"):
		return false
	if owner_ == jobs.modules.get("bar_shift") and cb.get_method() == &"_counter":
		return job in ["bar_shift", "restock_bar"]
	for g: String in GAMES:
		if owner_ == jobs.modules.get(g):
			return id == g
	if owner_ == party.get_node_or_null("sound"):
		return id == "calm"
	if s.get_parent() is Node3D and s.get_parent().get_parent() != null \
			and str(s.get_parent().get_parent().get_meta("type", "")) == "kitchen_key":
		return true   # always: a key that cannot be picked up again looks broken; _reset() puts it back
	return true

func _fence() -> void:
	for s: Area3D in _guide.all_spots():
		var fits := _fits(s)
		if fits and _fenced.has(s):
			_fenced.erase(s)
			s.collision_layer = Hotspot.LAYER
		elif not fits and s.collision_layer != 0:
			_fenced[s] = true
			s.collision_layer = 0

func _unfence() -> void:
	for s: Variant in _fenced:
		if is_instance_valid(s):
			s.collision_layer = Hotspot.LAYER
	_fenced.clear()

func _guard() -> void:
	_fence()
	for s: Variant in _fenced.keys():
		if not is_instance_valid(s):
			_fenced.erase(s)
	for h: CharacterBody3D in _heroes():   # running into somebody starts no fight here
		h.get_node("Brain").clear_bumps()
	if jobs.busy:
		return
	var door := get_tree().get_first_node_in_group("kitchen_door")
	if door != null and not door.unlocked and jobs.key_at != "player" and crowd._player_in("0:Kitchen"):
		door.set_unlocked(true)   # locked in, without the key
	for job: String in jobs.active.keys():
		if job != str(cur.get("job", "")):
			_end_job(job)
	if player.held != null and is_instance_valid(player.held) and player._act == "" \
			and str(player.held.get_meta("item", "")) in ["beer", "long"] and int(player.held.get_meta("sips", 1)) <= 0:
		player.take().queue_free()   # an empty bottle is only in the way
	if str(cur.get("id", "")) == "mate" and jobs.active.has("tidy"):
		var who := str(jobs.claimed.get("tidy", ""))
		if who == "":   # not by hand
			jobs.modules.tidy._drop_spots()
		elif not crowd.flatmates._mates[who].b.errand.is_empty():
			crowd.flatmates._mates[who].b.errand["fails"] = false

# A minigame's second failure on: an easier one. After its begin().
func _ease(g: Node, now := false) -> void:
	if (_tries < 2 and not now) or not _run or not is_instance_valid(g) or jobs.current != g:
		return
	match str(g.id):
		"talk":
			g.ctx["time"] = 25.0
			if g.ctx.has("rounds"):
				for r: Dictionary in g.ctx.rounds:
					if not str(r.answers[int(r.right)]).begins_with("* "):
						r.answers[int(r.right)] = "* " + str(r.answers[int(r.right)])
			elif g.ctx.has("ask"):
				g.ctx.ask.answers[0] = "* " + str(g.ctx.ask.answers[0])
		"beer_pong":
			g.game.npc_skill = 0.12
			for c: Node3D in g.game.targets(g.game.HUMAN_SEAT).slice(2):
				c.visible = false
		"rage_cage":
			g.game.npc_skill = 0.2
			for i in range(4, g.game.MIDDLE):
				var c: Node3D = g.game._middle_cup(i)
				if c != null:
					c.visible = false
		"punchout":
			g._style = g._style.duplicate(true)
			g._style.merge({"gap": Vector2(2.5, 3.5), "guard": 0.0, "combo": 0.0, "feint": 0.0, "hold": 0.0}, true)
			for m: Array in g._style.moves:
				m[4] = float(m[4]) * 0.35
			g._need = 1
			g._foe_max = 30.0
			g._foe_hp = 30.0
		"pour":
			g._half = 0.13
		"unclog":   # it falls back to this whenever it starts over
			if g._hits < 2 and g._width >= g.WIDTH0:
				g._width = g.WIDTH0 * 1.5
				g._speed = g.SPEED0 * 0.6
				g._hits = 2
		"door_check":
			g._time = 90.0

# No game lasts for ever: whoever falls asleep in it, or cannot win it, watches Nico do it.
func _long_game(g: Node) -> void:
	var id := str(g.id)
	if not SLOW.has(id) or not _run or cur.is_empty():
		return
	var mine := cur
	var t := 0.0
	var still := 0.0
	while is_instance_valid(g) and jobs.current == g and is_same(cur, mine) and not _leaving:
		var dt := get_tree().root.get_process_delta_time()
		t += dt
		still = 0.0 if Input.is_anything_pressed() else still + dt
		if id == "unclog" and t > 40.0:
			_ease(g, true)
		if t > SLOW[id] or still > ASLEEP:
			_demo()
			g.end(false)
			return
		await get_tree().process_frame

func _node_added(n: Node) -> void:
	if not _guarded() or not jobs.busy or not is_instance_valid(jobs.current):
		return
	if n == jobs.current:
		_ease.call_deferred(n)
		_long_game.call_deferred(n)
	elif n.get_script() == PauseMenu and not str(jobs.current.id) in OPEN_SET:
		n._on_give_up = _leave   # giving up a game would be a way to skip it

# ---------- hints ----------

func _progress() -> void:
	_idle = 0.0
	_work = 0.0
	_nags = 0
	_near = INF

# Somebody has to do something: is anything happening?
func _watch(dt: float) -> void:
	_since += dt
	var free: bool = not jobs.busy and not jobs.locked and party.stage == "" and not player.frozen
	if not free or talking() or (cur.is_empty() and _step < 0) or str(cur.get("phase", "")) == "demo":
		return
	if _sending() and jobs.claimed.has("tidy"):
		return
	var held := str(player.held.get_meta("item", "x")) if player.held != null and is_instance_valid(player.held) else ""
	var job := str(cur.get("job", ""))
	var sig := "%s|%s|%s|%s|%s|%s" % [_step, cur.get("id", ""), cur.get("phase", ""), held, player.cig != null,
		jobs.active[job].step if jobs.active.has(job) and job != "bar_shift" else ""]
	var d: float = _guide.distance()
	if sig != _sig:
		_sig = sig
		_progress()
	elif d < _near - 1.0:
		_near = d
		_idle = 0.0
		_work = 0.0
	_moved = maxf(_moved - dt, 0.0)
	if Input.is_anything_pressed() or player.global_position.distance_to(_was) > 0.3:
		_was = player.global_position
		_moved = 3.0
	_idle += dt
	if _moved > 0.0:
		_work += dt
		_work_all += dt
	if _idle > (NAG[_nags] if _nags < NAG.size() else NAG[-1] + NAG_MORE * (_nags - NAG.size() + 1)) or _since > NAG_MOST:
		_nag()
	if _sending() and cur.has("lesson") and _work > WORK:   # the lesson: he sends somebody
		_tell([_pick("demo", data.run.demo)])
		_mate_done()
	elif _run and not cur.is_empty() and not cur.has("lesson") and not jobs.claimed.has(job) \
			and not (job == "bar_shift" and jobs.active.has(job)) and (_work > WORK or _work_all > WORK_ALL):
		_demo()

func _nag() -> void:
	var level := _nags
	_nags += 1
	_since = 0.0
	var words := {"what": "", "where": "", "key": ""}
	var pool := "wait"
	if _step >= 0 and not phone.open:
		pool = "closed"
	elif (_step >= 0 or str(cur.get("id", "")) == "mate") and phone.open:
		var orders: bool = not cur.is_empty() and not jobs.claimed.has("tidy")   # is there anything to do in The House?
		if _step < 0 and not orders:
			pool = "wait"
		elif phone.on_list():
			pool = "list" if orders else "back"
		elif phone._chat == phone.HOUSE:
			pool = "house" if orders else "back"
		else:
			pool = "answer" if not options().is_empty() else "wait"
	elif str(cur.get("phase", "")) == "pending" and str(cur.job) == "":
		pool = "away" if phone.open else "wait"
	elif not _guide.targets.is_empty() and not str(_guide.targets[0].label).begins_with("Wait"):
		var t: Dictionary = _guide.targets[0]
		var label := str(t.label)
		var key := label.get_slice(": ", 0)
		words.what = label.substr(key.length() + 2) if label.contains(": ") else ""
		words.key = {"LEFT CLICK": "left click", "HOLD LEFT CLICK": "hold the left mouse button"}.get(key, "press " + key)
		if words.what == "":
			words.what = str(jobs.active[cur.job].step) if jobs.active.has(cur.job) else _label(cur.id)
		words.what = words.what.left(1).to_upper() + words.what.substr(1)
		if not label.contains(": "):   # somewhere to go, nothing to press
			words.what = label
			pool = "soft" if level == 0 else "walk"
		elif is_instance_valid(t.spot):
			words.where = _where(t.spot)
			pool = ["soft", "where", "how"][mini(level, 2)]
			if words.where == "" and level > 0:   # right in front of them
				pool = "key"
		else:
			pool = "soft" if level == 0 else "key"
	_whisper(Settings.fill(_pick("remind_" + pool, data.remind[pool]).format(words)))

# "on the first floor, in the bathroom", "" = right here
func _where(s: Area3D) -> String:
	var at := s.global_position
	if at.distance_to(player.global_position) < 3.0:
		return ""
	for n: Node in [s.get_parent(), s.get_parent().get_parent()]:
		if n != null and str(n.get_meta("type", "")).get_slice("_", 0) in ["shelf", "receiver"]:
			return "in the garage"
	var key := Rooms.room_at(at + Vector3(0, 0.1, 0))
	if key == "":
		return "outside"
	var room := "in the %s" % Rooms.name_of(key).to_lower()
	if Rooms.name_of(key).begins_with("Room"):
		room = "in my room" if key == "1:Room 5" else "in " + Rooms.name_of(key)
	if Rooms.is_balcony(key):
		room = "on the balcony"
	return "%s, %s" % [["on the ground floor", "on the first floor", "in the attic"][Rooms.level_of(key)], room]

# ---------- starting ----------

# lead: the run-through's "Next: ..." line before the intro.
func choose(id: String, quiet := false, lead := "") -> void:
	if jobs.locked or jobs.busy or party.stage == "item_get":
		if _say.is_empty():
			_tell([data.busy_shift])
		return
	if not cur.is_empty():
		_abort()
	_say.clear()
	_reset()
	cur = {"id": id, "job": "", "t": 0.0, "phase": "pending", "base": party.tally.duplicate()}
	_retry = 1.0
	_feed = 0.0
	_gone = 0.0
	if _run and _tries >= FAILS:
		cur["demo"] = true
		cur["wait"] = 1.5
	_progress()
	if not quiet:
		_tell(_intro(id, lead))
	if jobs.JOBS.has(id):
		_start_job(id)
	elif id == "mate":
		_start_job("tidy")
	elif id in ["drink", "smoke"] or cur.has("demo"):
		_under_way()

# The task is set up: the player's turn, or Nico's.
func _under_way() -> void:
	cur.phase = "demo" if cur.has("demo") else "run"

func _cannot() -> void:
	if _run and _tries >= FAILS:
		_redos = 99
	_broken()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _start_job(id: String) -> void:
	var mine := cur
	cur.job = id
	match id:
		"bar_shift":   # starts when the player clicks the counter
			if cur.has("demo"):
				_under_way()
			return
		"calm":
			var snd := party.get_node_or_null("sound")
			if snd != null:
				for k: String in ROOMS:
					snd.set_volume(k, 10.0)
		"puke":
			var at: Vector3 = crowd.point_in("0:Hallway")
			if at != Vector3.INF:
				_guest(at, {"alcoholic": 5, "aggressive": 1})
				_sweep_t = 6.0
		"couple":
			_guest(_ahead(2.0), {"aggressive": 1})
			_guest(_ahead(3.0), {"aggressive": 1})
	await _frames(3)
	if not is_same(cur, mine):
		return
	if not jobs.start(id):
		_cannot()
		return
	_under_way()
	if id == "couple":   # no long walk: to the door
		var m: Node = jobs.modules.couple
		var near: Array = _heroes()
		if m._key != "" and near.size() >= 2:
			var door: Vector3 = crowd.bathroom_door(m._key)
			for i in 2:
				near[near.size() - 1 - i].global_position = crowd.closest(door) + Vector3(i * 0.4 - 0.2, 0.05, 0)

# A spot `d` metres in front of the player.
func _ahead(d: float) -> Vector3:
	return crowd.closest(player.global_position - player.global_basis.z * d)

func _heroes() -> Array:
	return crowd.guests.filter(func(g: Node) -> bool:
		return is_instance_valid(g) and not crowd.is_gone(g) and not g.get_node("Brain").is_flatmate \
			and g.get_node("Brain").task_name() != "leave")

# male: the texts about them say "he"
func _guest(at: Vector3, meters: Dictionary, male := false) -> CharacterBody3D:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var h: CharacterBody3D = crowd.add_guest(Templates.guest(rng, false) if male else {}, meters)
	h.global_position = crowd.closest(at) + Vector3(0, 0.05, 0)
	var b: Node = h.get_node("Brain")
	b.bladder = 100.0   # no toilet run in the middle of a lesson
	b.free_mind()
	return h

# Everybody who is not a host goes home.
func _sweep() -> void:
	_sweep_t = -1.0
	for h: CharacterBody3D in _heroes():
		h.remove_meta("door_guest")
		crowd.kick_out(h)

# Meters, noise, windows, hands, kitchen: as at the start.
func _reset() -> void:
	for job: String in jobs.active.keys():
		_end_job(job)
	party.calm_down()
	party.drunk = minf(party.drunk, TIPSY)
	party.fun = 60.0
	party.danger = 10.0
	party.aura = 0.0
	party._hit.clear()
	party._fight_at = -1000.0
	for h: CharacterBody3D in crowd.guests:   # those still walking home are simply gone
		if is_instance_valid(h) and not crowd.is_gone(h) and h.get_node("Brain").task_name() == "leave":
			crowd.vanish(h)
	_sweep()
	var snd := party.get_node_or_null("sound")
	if snd != null:
		for k: String in _volume:
			snd.set_volume(k, _volume[k])
	for w: Node in get_tree().get_nodes_in_group("windows"):
		if w.open and w.has_method("set_open"):
			w.set_open(false)
	if player.held != null and is_instance_valid(player.held):
		player.take().queue_free()
	player._drop_cig()
	for n: Node in get_tree().get_nodes_in_group("trash_bags"):
		n.queue_free()
	var door := get_tree().get_first_node_in_group("kitchen_door")
	if door != null and door.unlocked and door.inside_name() == "" and not crowd._player_in("0:Kitchen"):
		door.set_unlocked(false)
	jobs.move_key("fridge")
	var inv := jobs.get_node_or_null("inventory")
	if inv != null:
		inv.close()
		inv.beers = 0
		inv.cigs = 0
		for t: Node in inv.things:
			t.free()
		inv.things.clear()
	for who: String in crowd.flatmates._mates:   # sober enough to be sent
		var m: Dictionary = crowd.flatmates._mates[who]
		m.level = minf(float(m.level), 35.0)

# ---------- watching ----------

func _process(dt: float) -> void:
	if _leaving:
		return
	if not jobs.busy and not _shows.running():   # nobody reads the phone in the middle of a game
		_read_t = maxf(_read_t - dt, 0.0)
		if _show_next != "" and _read_t <= 0.0:
			_start_show()
		for m: Dictionary in (_say.duplicate() if _show_next == "" and not _shows.running() else []):
			m.t -= dt
			if m.t <= 0.0:
				_say.erase(m)
				_read_t = _reading(m.text)   # first: message() asks for the rows at once
				phone.message(WHO, m.text)
				_since = 0.0
				_point_out(m.point)
				_show_next = m.show
				if _show_next != "":
					break
	var writing: bool = not jobs.busy and not _showing() and not _say.is_empty() and float(_say[0].t) <= _typing_time(_say[0].text)
	phone.typing(WHO if writing else "")
	if _sweep_t > 0.0:
		_sweep_t -= dt
		if _sweep_t <= 0.0:
			_sweep()
	_tick -= dt
	if _tick <= 0.0:
		_tick = TICK
		if _guarded():
			_guard()
			_watch(TICK)
		elif not _fenced.is_empty():
			_unfence()
	if _step >= 0:
		_lesson(dt)
	if _run and cur.is_empty():
		_run_tick(dt)
	if cur.is_empty():
		return
	cur.t += dt
	if cur.has("bozo") and not talking():
		_after_bozo()
	var id: String = cur.id
	if id == "smoke" and cur.phase == "run" and jobs.key_at == "player" and not cur.has("keytold"):
		cur["keytold"] = true
		_tell(data.tasks.smoke.key)
	if cur.phase == "demo":
		_demo_tick(dt)
		return
	if id == "mate":
		_mate(dt)
	elif cur.phase == "key":
		if jobs.key_at != "player":
			_finished(cur.grade)
		return
	if cur.is_empty():
		return
	if _run and id != "mate" and _lost(dt):
		_broken()
	elif id == "bar_shift":
		_bar(dt)
	elif id in GAMES:
		if not jobs.busy and _count("lost_" + id) > 0 and jobs.active.has(id):
			jobs.complete(id, false)
	elif id.begins_with("talk_"):
		_talk(dt)
	elif id == "drink" and _count("beer_sip") + _count("long_sip") >= 2:
		_finished("great" if cur.t <= float(data.tasks[id].par) * 0.6 else "ok")
	elif id == "smoke" and _count("puff") >= 2:
		_finished("great" if cur.t <= float(data.tasks[id].par) * 0.6 else "ok")

# The job of the running task has vanished, or there has been nothing to aim at for long?
func _lost(dt: float) -> bool:
	var job: String = cur.job
	if job == "" or cur.phase != "run" or jobs.busy or jobs.locked or party.stage != "" or player.frozen:
		_gone = 0.0
	elif not jobs.active.has(job):
		_gone += dt * 20.0
	elif job in ["bar_shift", "couple"] or not _guide.targets.is_empty():
		_gone = 0.0
	else:
		_gone += dt
	return _gone > 45.0

# The empties and the flatmate on them: they never take long, and never fail.
func _mate(dt: float) -> void:
	if jobs.claimed.has("tidy"):
		cur["sent"] = float(cur.get("sent", 0.0)) + dt
		if _guarded() and cur.sent > MATE_T:
			_mate_done()
	elif cur.has("lesson") and _run:   # they gave up, and the lesson is over
		_mate_done()

# How often `what` happened since this task began.
func _count(what: String) -> int:
	return int(party.tally.get(what, 0)) - int(cur.base.get(what, 0))

func _by_time(id: String) -> String:
	var par := float(data.tasks[id].par)
	return "great" if cur.t <= par * 0.6 else ("ok" if cur.t <= par else "late")

func _finished(grade: String, tick := true) -> void:
	if _leaving:
		return
	var id: String = cur.id
	cur = {}
	_say.clear()
	_rate(id, grade)
	if _sweep_t < 0.0:
		_sweep_t = 7.0
	if tick:
		done[id] = true
	if _run:
		_after(id, grade == "failed")
		return
	var all: Array = data.tasks.keys()
	if not _final and all.all(func(k: String) -> bool: return done.has(k)):
		_final = true
		_tell(data.final, 4.0)

# Run-through: a short pause after the verdict, then the next one, or this one again.
func _after(id: String, failed: bool) -> void:
	_gap = 1.0
	if failed:
		done.erase(id)
		_tries += 1
		_redo = id

func _completed(job: String, ok: bool) -> void:
	if cur.is_empty() or cur.job != job or cur.phase == "demo" or _leaving:
		return
	if cur.id == "mate":
		if cur.has("lesson") and jobs.by_helper:   # the lesson talks on, the verdict comes after it
			cur = {}
			done["mate"] = true
			_sweep_t = 7.0
			if _step < 0:
				_rate("mate", "mate")
		elif jobs.by_helper:
			_finished("mate")
		elif _guarded():   # not by hand
			_broken()
		else:
			_finished("failed", false)
		return
	if job == "couple" and not ok and _run:   # they never turned up, or had enough
		_broken()
		return
	var grade := _by_time(cur.id) if ok else "failed"
	if job == "bar_shift":
		var served: int = jobs.modules.bar_shift._served
		grade = "great" if served >= 3 else ("ok" if served >= 1 else "failed")
	elif job == "door_shift" and ok and not jobs.by_helper:
		var st: Dictionary = jobs.modules.door_shift.stats
		grade = "great" if not st.is_empty() and st.right == st.judged else "ok"
	if jobs.by_helper:
		grade = "mate"
	if job == "puke" and ok and jobs.key_at == "player":   # the key goes back first
		cur.phase = "key"
		cur["grade"] = grade
		_say.clear()
		_tell(data.tasks.puke.key, 0.3)
		return
	_finished(grade)

# The shift needs customers: two guests take turns in the line.
func _bar(dt: float) -> void:
	if not jobs.active.has("bar_shift"):
		return
	var m: Node = jobs.modules.bar_shift
	if cur.phase != "run":
		cur.phase = "run"
		if _run and _tries == 2:   # more time
			m._left = 100.0
	_feed -= dt
	if _feed > 0.0 or not m._on or m._orders.size() >= 2 or m._want_line.is_empty():
		return
	_feed = 4.0
	var h := _guest(m._want_line[m._orders.size() + 1], {"aggressive": 1})
	m._join(-1, h)

func _clear_to_act() -> bool:
	return not phone.open and not jobs.busy and not jobs.locked and party.stage == "" and not player.frozen \
		and not (_run and talking())   # they walk up by themselves: read first

func _talk(dt: float) -> void:
	var t: Node = jobs.get_node("talk_job")
	if cur.phase == "pending":
		_retry -= dt
		if _retry > 0.0 or not _clear_to_act():
			return
		_retry = 1.0
		var kind: String = cur.id.trim_prefix("talk_")
		if not cur.has("hero") or not is_instance_valid(cur.hero):
			cur["hero"] = _guest(_ahead(2.5), {"aggressive": 4 if kind == "aggressive" else 1, "chatty": 5})
			_retry = 0.2
			return
		t.brawl = "light" if kind == "aggressive" else ""
		if t.force(kind):
			cur.phase = "run"
			cur.t = 0.0
		return
	if t._on or not t._fetch.is_empty() or jobs.busy:
		return
	if _run and not TALKED.any(func(e: String) -> bool: return _count(e) > 0):   # never got to it
		_broken()
		return
	var good: bool = _count("fight_won") > 0 or _count("talk_good") > 0 or _count("talk_okay") > 0
	if _count("fight_lost") > 0 or not good:
		_finished("failed")
	else:
		_finished(_by_time(cur.id))

# ---------- where the guide points (beyond what the running job says) ----------

func _spot_on(type: String, hint: String) -> Variant:
	var door := get_tree().get_first_node_in_group("kitchen_door")   # nothing behind it while it is locked
	var shut: bool = door != null and not door.unlocked and not crowd._player_in("0:Kitchen")
	var best: Node3D = null
	var bd := INF
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") != type:
			continue
		var d := (n as Node3D).global_position.distance_to(player.global_position)
		if d >= bd or shut and Rooms.room_at((n as Node3D).global_position + Vector3(0, 0.1, 0)) == "0:Kitchen":
			continue
		for c: Node in n.get_children():
			if c is Area3D and str(c.get("hint")) == hint:
				best = c
				bd = d
	return best

func _key_spot() -> Variant:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "kitchen_key":
			for c: Node in n.get_children():
				if c.has_method("_use"):
					return c._spot
	return null

# The place to take the drunk to: green brackets, and the arrows lead there.
func _air_goal() -> Dictionary:
	var m: Node = jobs.modules.fresh_air
	if not is_instance_valid(_marker):
		var n := Node3D.new()
		add_child(n)
		_marker = Hotspot.make(n, Vector3(1.2, 1.2, 1.2), Vector3(0, 0.65, 0), func() -> void: pass, "")
		_marker.set_meta("glow", [])
	(_marker.get_parent() as Node3D).global_position = m.goal
	return {"node": _marker, "label": "Walk them to %s" % m.goal_name}

func goals() -> Array:
	if _shows.running():
		return []   # nothing over the captions
	if _step >= 0 and not phone.open:
		return [{"label": Settings.fill("{phone}: open your phone" if _step == 0 else "{phone}: back to your phone")}]
	var led: bool = str(cur.get("id", "")) == "fresh_air" and jobs.modules.fresh_air.state == "player"
	if is_instance_valid(_marker) and not led:
		_marker.get_parent().queue_free()
	if cur.is_empty():
		return []
	var held := ""
	if player.held != null and is_instance_valid(player.held):
		held = str(player.held.get_meta("item", ""))
	var beer: Variant = _spot_on("hall_fridge", "Take a beer")
	var cig: Variant = _spot_on("cig_pack", "Take a cigarette")
	if cur.phase == "key":
		return [_key_spot()]
	if cur.phase == "demo":
		return []
	if led:
		return [_air_goal()]
	match str(cur.id):
		"bar_shift":
			if not jobs.active.has("bar_shift"):
				return jobs.modules.bar_shift._counter_spots.slice(0, 1)
		"drink":
			return [{"label": Settings.fill("{sip}: take a sip")}] if held in ["beer", "long"] else [beer]
		"smoke":
			if jobs.key_at == "player":   # no hand for it: the key first
				return [_key_spot()]
			return [{"label": Settings.fill("{smoke}: take a drag")}] if player.cig != null else [cig]
		"mate":
			if not jobs.claimed.has("tidy"):
				return [{"label": Settings.fill("{phone}: send a flatmate to collect the empties")}]
		_:
			var t: Node = jobs.get_node("talk_job")
			if str(cur.id).begins_with("talk_") and not t._fetch.is_empty():
				if t._has_item(t._fetch.want):
					return [t._fetch.spot]
				if t._fetch.want == "beer" and held != "":
					return [{"label": Settings.fill("{drop}: put down what you carry")}]
				return [cig if t._fetch.want == "cig" else beer]
	return []

# ---------- giving up ----------

# Ends the running task without judging it.
func _abort() -> void:
	var c := cur
	cur = {}   # first: what ends below is not judged
	_sweep_t = -1.0
	var id: String = c.id
	var job: String = c.job
	if not jobs.claimed.is_empty():
		crowd.flatmates.abort_all()
		jobs.claimed.clear()
	if id.begins_with("talk_"):
		_quit_talk()
	if job != "" and jobs.active.has(job):
		_end_job(job)

func _quit_talk() -> void:
	var t: Node = jobs.get_node("talk_job")
	t._drop_fetch()
	t.brawl = ""
	if t._on:
		t._finish()

# Closes a running job and puts back what it moved.
func _end_job(job: String) -> void:
	if job in RECEIVERS:
		_drop_receiver(job)
	elif job == "door_shift":
		var d: Node = jobs.modules.door_shift
		d._release()
		d._remove_marker()
		_clear_line()
		player.frozen = false
	jobs.complete(job, false)

# receiver_job.gd has no way back of its own: a fresh unit goes into the set's place.
func _drop_receiver(id: String) -> void:
	var m: Node = jobs.modules[id]
	var s: Dictionary = m._st.get(id, {})
	if s.is_empty():
		return
	if player.held != null and is_instance_valid(player.held):
		var n: Node3D = player.take()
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

# Only while choosing.
func give_up_task() -> void:
	if cur.is_empty():
		return
	if jobs.busy or jobs.locked or party.stage == "item_get":
		return
	_abort()
	_hush()
	_tell([_pick("drop", data.drop)], 0.3)
	_rate("", "gave_up")
	_reset()

# The Esc menu's "Give up": out of the lesson and the run-through, or off the task that was picked.
func on_give_up() -> void:
	if _guarded() or cur.is_empty():
		_leave()
	else:
		give_up_task()

func _leave() -> void:
	_leaving = true
	if jobs.busy and is_instance_valid(jobs.current):   # it lives beside the scene
		jobs.current.give_up()
	Settings.practice = false
	get_tree().paused = false
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file.call_deferred(MENU)
