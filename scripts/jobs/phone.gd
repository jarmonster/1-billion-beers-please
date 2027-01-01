# The player's phone (module of jobs.gd). The phone key (Settings "phone", Tab): the left hand lifts it into view (player.gd). Not with both hands full.
# This draws the screen, between the two pictures of the hand.
# One group chat, "The House": every started job and every "too loud" arrives there, from a random flatmate. Under it the
# same two steps every time: 1. what needs doing, 2. who does it (whoever is free, the best one first).
# In the tutorial there is a second chat, Nico's (pin()): the phone opens there, its answers come from the coach.
# Back from a chat leads to the chat list (show_list), back from the list closes. The list's rows are rows like any other.
# There a row counts only once it has been on the screen for LOCK s, one answer per question (_locked), and `allow` says
# what may be handed out: mashing keys gets nobody anywhere.
# Shut while jobs.locked; each order costs stress (party "text"). Texts: data/messages.json.
# A new message while the phone is away slides in below the notes as a banner (_draw_toast), then a small "n new" pill stays.
# Public: message(from, text), typing(who), announce(job id), show_chat(who), show_list(), on_list(), chat_opened(who),
# use_app(), open, close().
# Arrows or wheel choose, Enter / click sends, Left/Right scroll, Backspace/Esc back, the phone key closes. The game runs
# on, and the walking keys stay the player's: the phone never takes them.
# Somebody who has done the tutorial before (use_app) gets the pinned contact's rows as the FLATTASTIC chore app
# (chore_app.gd) instead of his chat.
extends Node

const Templates = preload("res://scripts/character/templates.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Fried = preload("res://scripts/fried.gd")
const ChoreApp = preload("res://scripts/jobs/chore_app.gd")

# Co-op: the flatmates and the errands are the host's. A friend's phone asks for them (net_watch -> net_state), sends its
# orders there (net_order) and gets the answers of whom it sent (net_say).
const NET := ["net_watch", "net_order", "net_state", "net_say", "close"]
const HOUSE := "The House"
const NAMES := ["Juan", "Sophia", "Katharina", "Sophie", "Caro", "Johannes", "Pia"]
const STATE_COL := {"sober": Color(0.16, 0.62, 0.28), "tipsy": Color(0.85, 0.55, 0.05), "drunk": Color(0.82, 0.15, 0.12)}
const NOTE := {"sober": "free", "tipsy": "tipsy, slower", "drunk": "drunk, may fail"}   # beside a name (they fit a 136 px screen)
const SIZE := Vector2(150, 204)   # player.gd PH_RECT models the hand around this
const X := 100.0
const Y_UP := 24.0
const SCREEN := Rect2(7, 8, 136, 188)
const ROWS := 5             # reply rows in sight
const BUBBLE_W := 100.0
const FACE_W := 18.0        # the sender's face left of a bubble in the group
const KEEP := 30            # messages kept per chat
const MINUTE := 4.0         # s of play per in-game minute
const START := 22 * 60
const TOAST_T := 2.5
const NAG_T := 60.0          # s: from the NAGS-th order to a flatmate within this long, each costs aura (party "nagged")
const NAGS := 3
const BANNER_W := 190.0
const BANNER_X := 4.0
const SLIDE_T := 0.25       # s the banner takes to slide in and to leave
const LOCK := 0.5           # tutorial: s new rows are up before a press counts
const CALM := 0.6           # ... a "careful" row: s without any other key before it, so nobody hits it by accident
const HEAD_COL := Color(0.10, 0.42, 0.40)
const TEAL := Color(0.10, 0.36, 0.40)
const INK := Color(0.08, 0.09, 0.11)
const GREY := Color(0.42, 0.45, 0.48)
const PAPER := Color(0.91, 0.87, 0.80)
const MINE := Color(0.80, 0.96, 0.68)

signal chat_opened(who: String)   # the user picked that chat in the list

var jobs: Node
var open := false
var _list := false        # the chat list is up, not _chat
var _chats := {}          # name -> {"msgs": [{"who", "me", "text", "t"}], "unread": int}
var _chat := HOUSE
var _todo := {}           # step 2: the chosen job (see _todos) with "names" (who, best first); {} = step 1
var _pick := 0            # row
var _scroll := 0.0        # px above the newest message
var _opts: Array = []     # rows of the open chat [{"text", "cb", "quiet": no message of mine, "say": my message, "state", "head"}]
var _clock := 0.0
var _ordered: Array[float] = []   # _clock of this player's latest orders
var _t := 0.0
var _closing := false     # a flatmate is shutting the windows
var _bar_who := ""
var _toast_t := 0.0
var _toast_who := ""
var _toast_text := ""
var _toast_age := 0.0     # s since the banner started to drop
var _old := {}            # the banner it slides over: {"who", "text"}
var _toast_y := 0.0       # its upper edge, below the notes
var _text := {}
var _looks := {}
var _layer: CanvasLayer
var _body: Control
var _msgs: Control
var _toast: Control
var _hand: Array[TextureRect] = []   # behind / in front of the panel
var _flatmates: Node
var _sound: Node
var _pinned := ""             # the tutorial's contact (Nico): on top, its replies come from _pinned_options
var _pinned_options: Callable
var _pinned_status := Callable()   # -> the heading while there are no rows
var allow := Callable()       # the tutorial: (key of a todo) -> bool, may it be handed out now?
var _question := ""           # what the rows in sight are about ...
var _question_t := 0.0        # ... and how long they have been up
var _calm_t := 0.0            # s since a key other than Enter
var _app := false             # the pinned chat is drawn as FLATTASTIC
var _typing := ""             # who is writing right now ("" = nobody)
var _watch := {}              # host: peer ids of the friends whose phone is up
var _watch_t := 0.0
var _far := {}                # client: {"mates": [...], "todos": [...]} as the host said

func setup(j: Node) -> void:
	jobs = j
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/messages.json"))
	if data is Dictionary:
		_text = data
	else:
		push_warning("phone: cannot read data/messages.json")
	_looks = (Templates as Script).get_script_constant_map().get("FLATMATES", {})
	_chats[HOUSE] = _new_chat()
	_layer = CanvasLayer.new()
	_layer.layer = 21
	add_child(_layer)
	_toast = _control(_layer, Vector2.ZERO, Vector2(320, 240), _draw_toast)
	_body = _control(_layer, Vector2(X, Y_UP), SIZE, _draw)
	_body.visible = false
	_msgs = _control(_body, SCREEN.position, SCREEN.size, _draw_messages)
	_msgs.clip_contents = true
	_msgs.visible = false
	jobs.started.connect(_job_started)

func _control(on: Node, pos: Vector2, size: Vector2, drawer: Callable) -> Control:
	var c := Control.new()
	c.position = pos
	c.size = size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(drawer)
	on.add_child(c)
	return c

func _new_chat() -> Dictionary:
	return {"msgs": [], "unread": 0}

# The tutorial's contact. options() -> rows (see _opts); the first one's "head" is the heading over them, status() the
# heading while there are none.
func pin(who: String, options: Callable, status := Callable()) -> void:
	_pinned = who
	_pinned_options = options
	_pinned_status = status
	_chats[who] = _new_chat()
	_chat = who

# The pinned contact's rows as the chore app from now on.
func use_app() -> void:
	_app = true
	if _chat == _pinned and not _list:   # not out of The House under somebody's thumb
		show_chat(_pinned)

func _app_on() -> bool:
	return not _list and _app and _chat == _pinned

# New rows start the clock again: a question is its chat, its step and its answers.
func _note_question() -> void:
	var q := "" if _opts.is_empty() else _chat + "|" + str(_todo.get("key", ""))
	if _list:
		q = "list"
	elif q != "" and _chat == _pinned:
		for o: Dictionary in _opts:
			q += "|" + str(o.text)
	if q != _question:
		_question = q
		_question_t = 0.0

func _locked() -> bool:
	return _pinned != "" and _question_t < LOCK

# ---------- messages ----------

# `who` is writing: three dots in the chat, or a banner of dots that the next message() turns into the text. "" = stopped.
func typing(who: String) -> void:
	if who == _typing:
		return
	_typing = who
	if who != "" and not open:
		_push_banner(who, "")
		_toast_t = 10.0
	elif who == "" and _toast_text == "":
		_toast_t = 0.0
		_old = {}
	_refresh()

# A new banner slides in over the one in sight.
func _push_banner(from: String, text: String) -> void:
	_old = {"who": _toast_who, "text": _toast_text} if _toast_t > SLIDE_T and not open and _toast_text != "" else {}
	_toast_who = from
	_toast_text = text
	_toast_age = 0.0

func message(from: String, text: String) -> void:
	var chat := from if from == _pinned else HOUSE
	_add(chat, from, text)
	if open and _chat == chat and not _list:
		_scroll = 0.0
	else:
		_chats[chat].unread += 1
		if _toast_who == from and _toast_text == "" and _toast_t > 0.0:   # the dots are already down
			_toast_text = text
		else:
			_push_banner(from, text)
		_toast_t = maxf(TOAST_T, 1.8 + text.length() * 0.048)
		if from == _pinned:   # the tutorial keeps its times
			_toast_t = maxf(8.0, 3.0 + text.length() * 0.08)
	if _typing == from:
		_typing = ""
	var party := get_tree().get_first_node_in_group("party")
	var sound := party.get_node_or_null("sound") if party != null else null
	if sound != null and sound.has_method("sfx"):
		sound.sfx("message")
	_refresh()

# who "" = the player
func _add(chat: String, who: String, text: String) -> void:
	var msgs: Array = _chats[chat].msgs
	msgs.append({"who": who, "me": who == "", "text": text, "t": _time()})
	if msgs.size() > KEEP:
		msgs.pop_front()

func _time() -> String:
	var m := START + int(_clock / MINUTE)
	return "%02d:%02d" % [(m / 60) % 24, m % 60]

func _line(key: String, sub := "") -> String:
	var v: Variant = _text.get(key)
	if v is Dictionary:
		v = v.get(sub, v.get("default"))
	if v is Array and not v.is_empty():
		return str(v.pick_random())
	return str(v) if v != null else key

# A line in that flatmate's way of writing.
func _styled(who: String, line: String) -> String:
	var s: Dictionary = _text.get("styles", {}).get(who, {})
	if s.is_empty():
		return line
	var head := str(s.open.pick_random())
	var tail := str(s.close.pick_random())
	if tail != "" and line.ends_with("."):
		if not tail.begins_with(" ") or tail == " Over.":
			line = line.trim_suffix(".")
		if tail == " Over.":
			tail = ". Over."
	var out := head + line
	if bool(s.lower):
		return out.to_lower() + tail
	return out.left(1).to_upper() + out.substr(1) + tail

func _say(who: String, key: String, sub := "") -> void:
	if _away():   # they ordered it: it goes to their phone
		Net.tell(Net.who(), "phone", "net_say", [who, key, sub])
		return
	message(who, _styled(who, _line(key, sub)))

# Where job `id` is: the module knows (place()), else its marker.
func _at_job(id: String) -> Vector3:
	if not jobs.active.has(id):
		return Vector3.INF
	if jobs.modules.has(id) and jobs.modules[id].has_method("place"):
		return jobs.modules[id].place()
	return jobs.active[id].where

# `line` about job `id` with the place in it: at {place}, else before the full stop.
func _placed(line: String, id: String) -> String:
	var words := Rooms.place_beside(line, _at_job(id))
	var add := "" if words == "" else " (%s)" % words
	if line.contains("{place}"):
		return line.replace("{place}", add)
	var end := line.right(1) if line.right(1) in [".", "!", "?"] else ""
	return line.trim_suffix(end) + add + end

func _job_started(id: String) -> void:
	if not Settings.practice:   # in the tutorial Nico does the talking
		announce(id)

# Somebody writes that job `id` has come up.
func announce(id: String) -> void:
	var who: String = _here().pick_random()
	var table: Dictionary = _text.get("jobs", {})
	var line := str(table.get(id, table.get("default", ["{title}"])).pick_random())
	message(who, _styled(who, _placed(line.replace("{title}", jobs.title(id)), id)))

func _too_loud(key: String) -> void:
	var who: String = _here().pick_random()
	var room := str(_text.get("rooms", {}).get("room5" if key == "1:Room 5" else "attic", key))
	message(who, _styled(who, _line("too_loud").replace("{room}", room)))

func _report(who: String, task: String, what: String) -> void:
	if what != "gave_up":   # they already wrote why
		var sub := who if what.ends_with("_drunk") else task   # drunk lines: each their own
		if what == "own":   # nobody sent them: everybody hears it
			Net.tell(null, "phone", "net_say", [who, what, sub])
			message(who, _styled(who, _line(what, sub)))
			return
		_say(who, what, sub)

# Who is at the party tonight (co-op: some are missing).
func _here() -> Array:
	return NAMES.filter(func(n: String) -> bool: return not n in Net.missing)

# ---------- co-op ----------

# The one being served is on another computer.
func _away() -> bool:
	return Net.running and not Net.is_local(Net.who())

func net_say(who: String, key: String, sub: String) -> void:
	_say(who, key, sub)

func net_watch(on: bool) -> void:
	if not _away():
		return
	if on:
		_watch[Net.id_of(Net.who())] = true
		_watch_t = 0.0
	else:
		_watch.erase(Net.id_of(Net.who()))

func net_order(key: String, who: String) -> void:
	if not _away() or not who in _here() or not Net.state().stage == "" and not Net.state().easy:
		return
	for t: Dictionary in _todos():
		if t.key == key:
			t.go.call(who)
			return
	_say(who, "no")

func net_state(d: Dictionary) -> void:
	_far = d
	_refresh()

# What a friend's phone needs: plain values.
func _pack() -> Dictionary:
	var mates := _mates_list().map(func(m: Dictionary) -> Dictionary:
		return {"name": m.name, "busy": m.busy, "state": m.state, "at": _at(m)})
	var todos := _todos().map(func(t: Dictionary) -> Dictionary:
		var out := {"key": t.key, "text": t.text, "at": t.at, "place": t.get("place", "")}
		if t.has("who"):
			out["who"] = t.who
		return out)
	return {"mates": mates, "todos": todos}

func _send_watched(dt: float) -> void:
	for id: int in _watch.keys():
		if not Net.roster.has(id):
			_watch.erase(id)
	_watch_t -= dt
	if _watch.is_empty() or _watch_t > 0.0:
		return
	_watch_t = 0.5
	for id: int in _watch:
		var p := Net.player(id)
		if p != null:
			Net.tell(p, "phone", "net_state", [Net.as_player(p, _pack)])

# ---------- orders ----------

func _bar() -> Node:
	var m: Node = jobs.modules.get("bar_shift")
	return m if m != null and m.has_method("bar_help") else null

# What to call a task on the list; my message is "Juan, can you <that>?".
func _todo_text(t: Dictionary) -> String:
	return str(_text.get("todo", {}).get(t.id, t.get("label", t.id)))

# The flatmates there are, as flatmates.list() gives them; on a client as the host said.
func _mates_list() -> Array:
	if Net.client():
		return _far.get("mates", [])
	var f := _mates_node()
	return f.list() if f != null else []

func _at(m: Dictionary) -> Vector3:
	if m.has("at"):
		return m.at
	var c: Node3D = m.char
	return c.global_position if is_instance_valid(c) else Vector3.INF

func _mate(who: String) -> Dictionary:
	for m: Dictionary in _mates_list():
		if m.name == who:
			return m
	return {}

# Sends `who` on `task`; false (and they say why) if they cannot.
func _send(who: String, task: Dictionary) -> bool:
	var m := _mate(who)
	if not m.is_empty() and m.busy:
		_say(who, "busy")
		return false
	if m.is_empty() or not _mates_node().send(who, task):
		_say(who, "no")
		return false
	return true

func _bar_order(who: String, mode: String) -> bool:
	var m := _mate(who)
	if mode != "stop" and not m.is_empty() and m.busy:
		_say(who, "busy")
		return false
	var bar := _bar()
	if bar == null or not bar.bar_help(who, mode):
		_say(who, "no")
		return false
	_bar_who = "" if mode == "stop" else who
	_say(who, "bar_" + ("help" if mode == "help" else mode))
	return true

func _open_windows() -> Array:
	return get_tree().get_nodes_in_group("windows").filter(func(w: Node) -> bool: return w.get("open") == true and w.has_method("set_open"))

# The kitchen's only while its door is unlocked: nobody fetches the key for a window.
func _windows_to_close() -> Array:
	var door := get_tree().get_first_node_in_group("kitchen_door")
	return _open_windows().filter(func(w: Node) -> bool:
		return str(w.get("key")) != "0:Kitchen" or door == null or bool(door.unlocked))

func _close_windows(who: String) -> void:
	var windows := _windows_to_close()
	if windows.is_empty():
		_say(who, "no")
		return
	var stops := []
	for w: Node3D in windows:
		stops.append({"at": w.get("at"), "secs": 2.0, "carry": ""})
	var task := {"id": "close_windows", "label": "Close the windows", "stops": stops,
		"on_stop": func(i: int) -> void:
			if i < windows.size() and is_instance_valid(windows[i]):
				windows[i].set_open(false),
		"on_done": func(_ok: bool) -> void: _closing = false}
	_closing = true   # before send: on_done may run inside it
	if not _send(who, task):
		_closing = false

# The job behind a helper task, "" = none.
func _job_of(task: String) -> String:
	if jobs.active.has(task):
		return task
	for id: String in jobs.active:
		if jobs.modules.has(id) and jobs.get("_helper_of").get(task) == jobs.modules[id]:
			return id
	return ""

# Seconds since the job behind this task started.
func _age(t: Dictionary) -> float:
	var job := _job_of(str(t.id))
	return jobs.age(job) if job != "" else INF

# Everything that can be handed out now, newest job first:
# [{"key", "text", "at": Vector3 or INF, "go": Callable(who), "who": only this one}]
func _todos() -> Array:
	var out := []
	if Net.client():
		for t: Dictionary in _far.get("todos", []):
			var row := t.duplicate()
			var key := str(t.key)
			row["go"] = func(who: String) -> void: Net.ask("phone", "net_order", [key, who])
			out.append(row)
		return out
	var f := _mates_node()
	if f == null:
		return out
	var tasks: Array = jobs.helper_tasks()
	tasks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _age(a) < _age(b))
	for t: Dictionary in tasks:
		var stops: Array = t.get("stops", [])
		var at: Vector3 = stops[0].at if not stops.is_empty() else Vector3.INF
		var text := _todo_text(t)
		var job := _job_of(str(t.id))
		var there := _at_job(job)
		out.append({"key": str(t.id), "text": text, "at": at, "place": Rooms.place_beside(text, there if there != Vector3.INF else at),
			"go": func(who: String) -> void: _send(who, t)})
	var table: Dictionary = _text.get("todo", {})
	if not _closing and not _windows_to_close().is_empty():
		out.append({"key": "close_windows", "text": table.close_windows, "at": Vector3.INF, "go": _close_windows})
	var bar := _bar()
	if bar != null and jobs.active.has("bar_shift") and not jobs.active.has("restock_bar"):
		if str(bar.helper_mode()) != "":
			if _bar_who != "":
				out.append({"key": "bar_stop", "text": table.bar_stop, "at": Vector3.INF, "who": _bar_who, "go": _bar_order.bind("stop")})
		elif bar.can_help():
			for md: String in (["help", "takeover"] if bar.get("_on") else ["takeover"]):   # a mere ticket: nobody to help yet
				out.append({"key": "bar_" + md, "text": table["bar_" + md], "at": Vector3.INF, "go": _bar_order.bind(md)})
	return out.filter(func(t: Dictionary) -> bool: return allow.call(t.key)) if allow.is_valid() else out

# All names, sober, tipsy, drunk, each the nearest first: fixed while step 2 is open, so the rows don't jump about.
func _ranked(at: Vector3) -> Array:
	var rank := {}
	for m: Dictionary in _mates_list():
		var there := _at(m)
		rank[m.name] = {"sober": 0.0, "tipsy": 1000.0, "drunk": 2000.0}[m.state] + (there.distance_to(at) if at != Vector3.INF and there != Vector3.INF else 0.0)
	var names: Array = rank.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return rank[a] < rank[b])
	return names

func _ask(todo: Dictionary, who: String) -> String:
	var what := str(todo.text)
	return "%s, %s" % [who, str(_text.ask).replace("{what}", what.left(1).to_lower() + what.substr(1))]

# The chats, the tutorial's contact on top.
func _chat_names() -> Array:
	return [HOUSE] if _pinned == "" else [_pinned, HOUSE]

func _options() -> Array:
	if _list:
		return _chat_names().map(func(who: String) -> Dictionary: return {"text": who, "quiet": true, "cb": _open_chat.bind(who)})
	if _chat == _pinned:
		return _pinned_options.call()
	var out := []
	var list := _todos()
	if not _todo.is_empty():
		var still := list.filter(func(t: Dictionary) -> bool: return t.key == _todo.key)
		if still.is_empty():
			_todo = {}   # done or taken meanwhile
			_pick = 0
		else:
			var t: Dictionary = still[0]
			for who: String in _todo.names:
				var m := _mate(who)
				if m.is_empty() or m.busy:
					continue
				out.append({"text": who, "state": m.state, "order": true, "say": _ask(t, who), "cb": func() -> void:
					_todo = {}
					t.go.call(who)})
			out.append({"text": "< Another job", "quiet": true, "cb": func() -> void: _todo = {}})
			out[0]["head"] = "2. Who should do it?" if out.size() > 1 else "Nobody can. Do it yourself!"
			return out
	for t: Dictionary in list:
		if t.has("who"):
			out.append({"text": t.text, "say": "%s, %s" % [t.who, _text.bar_stop_say], "cb": t.go.bind(t.who)})
		else:
			out.append({"text": t.text, "place": t.get("place", ""), "quiet": true, "cb": func() -> void:
				_todo = t
				_todo["names"] = _ranked(t.at)})
	if not out.is_empty():
		out[0]["head"] = "1. What needs doing?"
		out[0]["rows"] = 8   # rows with a place under them are two high
	if _pinned != "":
		out.append({"text": "< Chats" + (" (%d new)" % _chats[_pinned].unread if _chats[_pinned].unread > 0 else ""), "head": "Nothing to hand out." if out.is_empty() else "", "quiet": true, "cb": show_list})
	return out

func _choose() -> void:
	_refresh()
	if _pick >= _opts.size() or _locked():
		return
	var o: Dictionary = _opts[_pick]
	if o.get("careful", false) and _calm_t < CALM:
		return
	if not o.get("quiet", false):
		_add(_chat, "", o.get("say", o.text))
		var party := get_tree().get_first_node_in_group("party")
		if party != null and _chat != _pinned:
			party.event("text")
			if o.get("order", false) and not Settings.practice:
				_ordered = _ordered.filter(func(t: float) -> bool: return _clock - t < NAG_T)
				_ordered.append(_clock)
				if _ordered.size() >= NAGS:
					party.event("nagged")
	_scroll = 0.0
	_pick = 0
	_opts = []   # the next rows are others: start at the top
	_question = ""
	o.cb.call()
	_tap(2)
	_refresh()

# ---------- state ----------

# Null while there are no flatmates (no crowd yet).
func _mates_node() -> Node:
	if _flatmates != null and is_instance_valid(_flatmates):
		return _flatmates
	var crowd := get_tree().get_first_node_in_group("crowd")
	var f: Variant = crowd.get("flatmates") if crowd != null else null
	if f == null:
		return null
	_flatmates = f
	if _flatmates.has_signal("report") and not _flatmates.is_connected("report", _report):
		_flatmates.connect("report", _report)
	return _flatmates

func _usable() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	return not jobs.busy and not jobs.locked and (party == null or party.hands_free())

func close() -> void:
	if _away():   # a module of the host shuts theirs
		Net.tell(Net.who(), "phone", "close")
		return
	_set_open(false)

func _set_open(on: bool) -> void:
	if on == open or (on and _full()):
		return
	open = on
	if Net.client():
		_far = {}
		Net.ask("phone", "net_watch", [on])
	var inv := jobs.get_node_or_null("inventory")
	if on and inv != null and inv.get("open") == true:
		inv.close()
	var p := Net.local()
	if p != null and p.has_method("phone"):
		p.phone(on)
	if on:
		_toast_t = 0.0
		_question = ""
		show_chat(_pinned if _pinned != "" else HOUSE)
	_refresh()

func _player() -> Node:
	var p := Net.who()
	return p if p != null and p.has_method("phone_k") else null

func _full() -> bool:
	var p := _player()
	return p != null and p.hands_full()

func _tap(n: int) -> void:
	var p := _player()
	if p != null:
		p.phone_tap(n)

# The hand's two pictures, graded like the rest of the 3D world (they are drawn above fried.gd's layer).
func _build_hand(p: Node) -> void:
	var sh := Shader.new()
	sh.code = Fried.SHADER.code.replace("hint_screen_texture, ", "").replace("SCREEN_PIXEL_SIZE", "TEXTURE_PIXEL_SIZE") \
		.replace("SCREEN_UV", "UV").replace("vec4(clamp(o, 0.0, 1.0), 1.0)", "vec4(clamp(o, 0.0, 1.0), texture(screen, UV).a)")
	for tex: Texture2D in p.phone_views():
		var r := TextureRect.new()
		r.texture = tex
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("screen", tex)
		m.set_shader_parameter("k", Fried.STRENGTH)
		r.material = m
		_layer.add_child(r)
		_hand.append(r)
	_layer.move_child(_hand[0], _body.get_index())

# The panel takes over from the 3D phone once it is fully up, and moves with the hand.
func _follow_hand() -> void:
	var p := _player()
	if p == null:
		_body.visible = open
		return
	if _hand.is_empty():
		_build_hand(p)
	var k: float = p.phone_k()
	var off: Vector2 = p.phone_offset() if k >= 1.0 else Vector2.ZERO
	_body.visible = open and k >= 1.0
	_body.position = Vector2(X, Y_UP) + off
	for r: TextureRect in _hand:
		r.visible = k > 0.0
		r.position = off

# The list, on the chat that has something new, else on the one just left.
func show_list() -> void:
	var names := _chat_names()
	_pick = maxi(names.find(_chat), 0)
	for i in names.size():
		if _chats[names[i]].unread > 0:
			_pick = i
			break
	_list = true
	_todo = {}
	_opts = []
	_refresh()

func on_list() -> bool:
	return open and _list

func _open_chat(who: String) -> void:
	show_chat(who)
	chat_opened.emit(who)

func show_chat(who: String) -> void:
	_list = false
	_chat = who
	_todo = {}
	_pick = 0
	_opts = []
	_scroll = 0.0
	if open:
		_chats[who].unread = 0
	_refresh()

func _refresh() -> void:
	if _body == null:
		return
	if open:
		var was := str(_opts[_pick].text) if _pick < _opts.size() else ""
		_opts = _options()
		_pick = clampi(_pick, 0, maxi(_opts.size() - 1, 0))
		var found := false
		for i in (0 if _pick == 0 and was.begins_with("<") else _opts.size()):   # keep the row, but not a lone "back" on top
			if _opts[i].text == was:
				_pick = i
				found = true
				break
		for i in (0 if found else _opts.size()):
			if _opts[i].get("default", false):
				_pick = i
				break
		_note_question()
		_msgs.position = SCREEN.position + Vector2(0, 19)
		_msgs.size = Vector2(SCREEN.size.x, SCREEN.size.y - 19 - _reply_h())
	_msgs.visible = not _app_on() and not _list
	_body.queue_redraw()
	_msgs.queue_redraw()
	_toast.queue_redraw()

func _move(d: int) -> void:
	if not _opts.is_empty():
		_pick = posmod(_pick + d, _opts.size())
	_body.queue_redraw()

func _scroll_by(px: float) -> void:
	_scroll = maxf(_scroll + px, 0.0)
	_msgs.queue_redraw()

func _back() -> void:
	if _list:
		_set_open(false)
	elif _chat == HOUSE and not _todo.is_empty():
		_todo = {}
		_opts = []
		_pick = 0
		_refresh()
	else:
		show_list()

func _input(e: InputEvent) -> void:
	var used := false
	if _pinned != "" and e.is_pressed() and not e.is_echo() and not (e is InputEventKey and e.keycode in [KEY_ENTER, KEY_KP_ENTER]) \
			and not (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):   # a click chooses, like Enter
		_calm_t = 0.0
	if e is InputEventKey and e.pressed:
		if e.keycode == Settings.code("phone"):
			used = open or _usable()
			if used and not e.echo:
				if not open and _full():
					var hud := jobs.get_node_or_null("hud")
					if hud != null:
						hud.flash("Hands full", 1.5)
				else:
					_set_open(not open)
		elif open:
			used = true
			match e.keycode:
				KEY_UP:
					_move(-1)
				KEY_DOWN:
					_move(1)
				KEY_ENTER, KEY_KP_ENTER:
					if not e.echo:
						_choose()
				KEY_LEFT:
					_scroll_by(24.0)
				KEY_RIGHT:
					_scroll_by(-24.0)
				KEY_BACKSPACE, KEY_ESCAPE:
					if not e.echo:
						_back()
				_:   # the pockets stay shut; everything else, walking above all, goes on to the world
					used = Settings.action_of(e.keycode) == "bag"
	elif open and e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		used = true
		if e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT:
				_choose()
			else:
				_move(-1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	if used:
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	_clock += dt
	_mates_node()   # connect to the reports as soon as the flatmates exist
	if Net.running and not Net.client():
		_send_watched(dt)
	var party := get_tree().get_first_node_in_group("party")
	if _sound == null and party != null:
		_sound = party.get_node_or_null("sound")
		if _sound != null and _sound.has_signal("too_loud"):
			_sound.connect("too_loud", _too_loud)
	var inv := jobs.get_node_or_null("inventory")
	if open and (not _usable() or _full() or (inv != null and inv.get("open") == true)):
		_set_open(false)
	var on_stage: bool = party != null and party.stage in ["police", "fight", "blackout", "ending"] and not party.easy
	_layer.visible = not jobs.busy and not on_stage
	_toast.position = Vector2(Settings.picture(21).position.x, Settings.drop(21, 20))   # the banner hangs at the top with the tickets (tall picture), the phone at the bottom
	if _layer.visible and _toast_t > 0.0:
		_toast_t = maxf(_toast_t - dt, 0.0)
		_toast_age += dt
		_toast.queue_redraw()
		if _toast_t <= 0.0:
			_old = {}
	_follow_hand()
	_toast.visible = not open and (_unread() > 0 or (_typing != "" and _toast_t > 0.0))
	if open and _typing != "" and _typing == _chat and not _list:   # the dots move
		(_body if _app_on() else _msgs).queue_redraw()
	_calm_t += dt
	if _body.visible and _locked():
		_question_t += dt
		if not _locked():
			_body.queue_redraw()
	_t -= dt
	if _t <= 0.0:
		_t = 0.3
		_refresh()

func _unread() -> int:
	var n := 0
	for who: String in _chats:
		n += int(_chats[who].unread)
	return n

# ---------- drawing ----------

func _box(on: Control, r: Rect2, col: Color, radius: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.anti_aliasing = false
	on.draw_style_box(s, r)

func _width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x

# One line, cut with ".." where it does not fit.
func _put(on: Control, x: float, y: float, text: String, col := INK, w := 200.0) -> void:
	if _width(text) > w:
		while text != "" and _width(text + "..") > w:
			text = text.left(-1)
		text += ".."
	on.draw_string(ThemeDB.fallback_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)

# 16x16 pixel face from the flatmate's template colours.
func _portrait(on: Control, at: Vector2, who: String) -> void:
	var look: Dictionary = _looks.get(who, {})
	var h := float(absi(who.hash()) % 100) / 100.0
	var skin: Color = look.get("skin", Color(0.9, 0.72, 0.6))
	var hair: Color = look.get("hair", Color.from_hsv(h, 0.6, 0.35))
	var top: Color = look.get("top", Color.from_hsv(fposmod(h + 0.4, 1.0), 0.6, 0.7))
	var long: bool = look.get("female", who not in ["Juan", "Johannes", "Nico"])
	if who == "Nico":
		skin = Color(0.86, 0.66, 0.52)
		hair = Color(0.13, 0.09, 0.07)
		top = Color(0.11, 0.11, 0.13)
	var r := func(x: float, y: float, w: float, hh: float, col: Color) -> void:
		on.draw_rect(Rect2(at + Vector2(x, y), Vector2(w, hh)), col)
	r.call(0, 0, 16, 16, Color.from_hsv(fposmod(h + 0.55, 1.0), 0.25, 0.85))
	if long:
		r.call(3, 3, 10, 10, hair)
	r.call(2, 12, 12, 4, top)
	r.call(6, 10, 4, 3, skin.darkened(0.12))
	r.call(5, 4, 6, 7, skin)
	r.call(4, 2, 8, 3, hair)
	r.call(4, 4, 1, 3, hair)
	r.call(11, 4, 1, 3, hair)
	r.call(6, 6, 1, 1, INK)
	r.call(9, 6, 1, 1, INK)
	r.call(7, 9, 2, 1, skin.darkened(0.35))
	if who == "Nico":   # short beard, sunglasses, a gold chain
		r.call(5, 8, 6, 3, hair)
		r.call(7, 9, 2, 1, Color(0.9, 0.55, 0.5))
		r.call(5, 6, 6, 2, Color(0.03, 0.03, 0.05))
		r.call(6, 6, 1, 1, Color(0.55, 0.75, 0.9))
		r.call(5, 13, 6, 1, Color(1.0, 0.8, 0.25))

# The heading over the rows ("\n" = two lines).
func _head() -> PackedStringArray:
	var text := "Nothing to hand out right now."
	if not _opts.is_empty():
		text = str(_opts[0].get("head", ""))
	elif _chat == _pinned:
		text = str(_pinned_status.call()) if _pinned_status.is_valid() else ""
		if text == "":
			return []
	return text.split("\n")

# A row with a "section" carries that little heading above it.
func _row_h(i: int) -> float:
	if str(_opts[i].get("place", "")) != "":
		return 20.0
	return 21.0 if _opts[i].has("section") else 11.0

# Height of the rows in sight: up to ROWS plain rows, more if the first one asks for it ("rows").
func _list_h() -> float:
	var most: float = (int(_opts[0].get("rows", ROWS)) if not _opts.is_empty() else ROWS) * 11.0
	var sum := 0.0
	for i in _opts.size():
		sum += _row_h(i)
	return clampf(sum, 0.0 if _chat == _pinned else 11.0, most)

func _reply_h() -> float:
	return _list_h() + 15.0 + _head().size() * 9.0

func _draw() -> void:
	_box(_body, Rect2(Vector2.ZERO, SIZE), Color(0.05, 0.05, 0.07), 10)
	_box(_body, Rect2(1, 1, SIZE.x - 2, SIZE.y - 2), Color(0.24, 0.26, 0.31), 9)
	_body.draw_rect(Rect2(SIZE.x * 0.5 - 12, 3, 24, 3), Color(0.03, 0.03, 0.04))
	_body.draw_rect(Rect2(SIZE.x * 0.5 - 16, SIZE.y - 5, 32, 2), Color(0.75, 0.77, 0.8))
	var o := SCREEN.position
	var w := SCREEN.size.x
	if _list:
		_draw_list()
		_draw_footer()
		return
	if _app_on():
		ChoreApp.draw(self, _body, SCREEN, _opts, _pick)
		_draw_footer()
		return
	_body.draw_rect(SCREEN, PAPER)
	var now := _time()
	_body.draw_rect(Rect2(o, Vector2(w, 19)), TEAL)
	var x := o.x + 5
	var status := "online"
	if _chat == _pinned:
		_portrait(_body, o + Vector2(4, 2), _chat)
		x += 19
	else:
		var free := 0
		for m: Dictionary in _mates_list():
			free += int(not m.busy)
		status = "%d of %d are free" % [free, _here().size()]
	_put(_body, x, o.y + 9, _chat, Color.WHITE, 80)
	if _typing == _chat:
		status = "typing..."
	_put(_body, x, o.y + 17, status, Color(0.72, 0.86, 0.86), 80)
	_put(_body, o.x + w - _width(now) - 4, o.y + 12, now, Color.WHITE)
	var top := o.y + SCREEN.size.y - _reply_h()
	_body.draw_rect(Rect2(o.x, top, w, _reply_h()), Color(0.95, 0.96, 0.97))
	_body.draw_rect(Rect2(o.x, top, w, 1), Color(0.70, 0.72, 0.75))
	var head := _head()
	for i in head.size():
		_put(_body, o.x + 5, top + 10 + i * 9.0, head[i], HEAD_COL, w - 10)
	_draw_footer()
	top += 1 + head.size() * 9.0
	if _opts.is_empty():
		return
	var room := _list_h()
	var first := _pick   # the chosen row in the middle
	var used := _row_h(_pick)
	while first > 0 and used + _row_h(first - 1) <= room * 0.55:
		first -= 1
		used += _row_h(first)
	var last := _pick
	while last + 1 < _opts.size() and used + _row_h(last + 1) <= room:
		last += 1
		used += _row_h(last)
	while first > 0 and used + _row_h(first - 1) <= room:
		first -= 1
		used += _row_h(first)
	var y := top + 3
	for i in range(first, last + 1):
		if _opts[i].has("section"):
			_put(_body, o.x + 5, y + 8, str(_opts[i].section).to_upper(), HEAD_COL, w - 16)
			_body.draw_rect(Rect2(o.x + 5, y + 9, w - 16, 1), Color(0.70, 0.78, 0.77))
			y += 10.0
		var on := i == _pick and not _locked()
		var under := str(_opts[i].get("place", ""))
		var r := Rect2(o.x + 3, y, w - 12, 10 if under == "" else 19)
		if on:   # a yellow rim round the chosen one
			_box(_body, r.grow(1), Color(1.0, 0.78, 0.15), 5)
		_box(_body, r, Color(0.07, 0.36, 0.34) if on else Color.WHITE, 4)
		_put(_body, o.x + 7, y + 8, str(_opts[i].text), Color.WHITE if on else INK, w - 20)
		if under != "":
			_put(_body, o.x + 13, y + 17, under, Color(0.75, 0.9, 0.88) if on else HEAD_COL, w - 26)
		if _opts[i].has("state"):
			var note: String = NOTE[_opts[i].state]
			_put(_body, o.x + w - 22 - _width(note), y + 8, note, Color.WHITE if on else STATE_COL[_opts[i].state])
			_body.draw_circle(Vector2(o.x + w - 15, y + 5), 3.5, Color.WHITE)
			_body.draw_circle(Vector2(o.x + w - 15, y + 5), 2.5, STATE_COL[_opts[i].state])
		y += 11.0 if under == "" else 20.0
	if first > 0:
		_put(_body, o.x + w - 7, top + 10, "^", GREY)
	if last + 1 < _opts.size():
		_put(_body, o.x + w - 7, top + room + 1, "v", GREY)

# The chat list: picture, name, last message, time, the number of unread ones.
func _draw_list() -> void:
	var o := SCREEN.position
	var w := SCREEN.size.x
	_body.draw_rect(SCREEN, Color.WHITE)
	_body.draw_rect(Rect2(o, Vector2(w, 19)), TEAL)
	var now := _time()
	for dx in 2:   # twice, a pixel apart: bold
		_body.draw_string(ThemeDB.fallback_font, o + Vector2(5 + dx, 13), "Chats", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)
	_put(_body, o.x + w - _width(now) - 4, o.y + 12, now, Color.WHITE)
	var green := Color(0.10, 0.68, 0.32)
	for i in _opts.size():
		var who := str(_opts[i].text)
		var row := Rect2(o.x + 2, o.y + 22 + i * 31.0, w - 4, 29)
		var bg := Color.WHITE
		if i == _pick and not _locked():
			bg = Color(0.84, 0.93, 0.91)
			_box(_body, row.grow(1), Color(1.0, 0.78, 0.15), 5)
			_box(_body, row, bg, 4)
		else:
			_body.draw_rect(Rect2(row.position.x + 30, row.end.y + 1, row.size.x - 30, 1), Color(0.88, 0.89, 0.90))
		_picture(row.position + Vector2(2, 2.5), who, bg)
		var unread: int = _chats[who].unread
		var msgs: Array = _chats[who].msgs
		var x := row.position.x + 30
		var right := row.end.x - 3
		var said := ""
		var time := ""
		if not msgs.is_empty():
			var m: Dictionary = msgs.back()
			time = str(m.t)
			var by := "You" if m.me else ("" if who == _pinned and not _app else str(m.who))
			said = ("" if by == "" else by + ": ") + str(m.text).replace("\n", " ")
		if time != "":
			_put(_body, right - _width(time), row.position.y + 11, time, green if unread > 0 else GREY)
		_put(_body, x, row.position.y + 11, "Flattastic" if _app and who == _pinned else who, INK, right - x - _width(time) - 4)
		var room := right - x - (15.0 if unread > 0 else 0.0)
		if _typing == who:
			_put(_body, x, row.position.y + 23, "typing...", green, room)
		else:
			_put(_body, x, row.position.y + 23, said, GREY, room)
		if unread > 0:
			var at := Vector2(right - 6, row.position.y + 20)
			_body.draw_circle(at, 6.0, green)
			var n := str(mini(unread, 99))
			_put(_body, at.x - floorf(_width(n) * 0.5), at.y + 3, n, Color.WHITE)

# A chat's round picture, 24 px: a face, the chore app's "F", or a house for the group. `bg` = what is around it.
func _picture(at: Vector2, who: String, bg: Color) -> void:
	var mid := at + Vector2(12, 12)
	if who == HOUSE:
		_body.draw_circle(mid, 12.0, Color(0.18, 0.55, 0.50))
		_body.draw_colored_polygon(PackedVector2Array([mid + Vector2(-8, 0), mid + Vector2(0, -7), mid + Vector2(8, 0)]), Color.WHITE)
		_body.draw_rect(Rect2(mid + Vector2(-5, 0), Vector2(10, 7)), Color.WHITE)
		_body.draw_rect(Rect2(mid + Vector2(-1, 2), Vector2(3, 5)), Color(0.18, 0.55, 0.50))
	elif _app and who == _pinned:
		_body.draw_circle(mid, 12.0, ChoreApp.CORAL)
		for dx in 2:
			_body.draw_string(ThemeDB.fallback_font, mid + Vector2(-4 + dx, 5), "F", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	else:
		_body.draw_set_transform(at, 0.0, Vector2(1.5, 1.5))
		_portrait(_body, Vector2.ZERO, who)
		_body.draw_set_transform(Vector2.ZERO)
		_body.draw_arc(mid, 14.75, 0.0, TAU, 32, bg, 5.5)   # cuts the corners off

# The keys, along the bottom of the screen: a smaller font where a long key name needs it.
func _draw_footer() -> void:
	var text := "%s close" % Settings.key_name("phone")
	if _list:
		text = "Up/Down choose  Enter open  " + text
	else:
		text = ("" if _opts.is_empty() else "Up/Down  Enter send  ") + "Bksp back  " + text
	if Settings.pane:
		text = ("Tap: open  Swipe down: close" if _list else ("" if _opts.is_empty() else "Tap: send  ") + "Swipe left: back")
	var f := ThemeDB.fallback_font
	var size := 7
	while size > 5 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > SCREEN.size.x - 2:
		size -= 1
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_body.draw_string(f, Vector2(SCREEN.position.x + floorf((SCREEN.size.x - tw) * 0.5), SCREEN.end.y - 2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, GREY)

# Three dots that light up in turn.
func _dots(on: Control, at: Vector2) -> void:
	var step := int(Time.get_ticks_msec() / 220) % 4
	for i in 3:
		on.draw_circle(at + Vector2(i * 6.0, -1.0 if i == step else 0.0), 2.0, INK if i == step else GREY.lightened(0.3))

func _name_col(who: String) -> Color:
	return Color.from_hsv(float(maxi(NAMES.find(who), 0)) / NAMES.size(), 0.75, 0.6)

func _draw_messages() -> void:
	var w := _msgs.size.x
	var view := _msgs.size.y
	var dot := PAPER.darkened(0.07)
	for y in range(4, int(view), 12):
		for x in range(4 + (6 if (y / 12) % 2 == 1 else 0), int(w), 12):
			_msgs.draw_rect(Rect2(x, y, 2, 2), dot)
	var f := ThemeDB.fallback_font
	var list: Array = _chats[_chat].msgs
	var sizes: Array[Vector2] = []
	var total := 3.0
	var group := _chat != _pinned
	var heads: Array[bool] = []   # name and face: over the first message of each sender
	for i in list.size():
		var m: Dictionary = list[i]
		heads.append(group and not m.me and (i == 0 or list[i - 1].who != m.who))
		var s := f.get_multiline_string_size(m.text, HORIZONTAL_ALIGNMENT_LEFT, BUBBLE_W, 8)
		s = Vector2(ceilf(maxf(s.x, maxf(_width(m.t), _width(m.who) if heads[i] else 0.0))) + 8, ceilf(s.y) + (21 if heads[i] else 12))
		sizes.append(s)
		total += s.y + 3
	var writing := _typing == _chat
	if writing:
		total += 15.0
	_scroll = minf(_scroll, maxf(total - view, 0.0))
	var bottom := view - 3.0 + _scroll
	if writing:
		var bubble := Rect2(4.0 + (FACE_W if group else 0.0), bottom - 12.0, 26, 12)
		_box(_msgs, bubble, Color.WHITE, 4)
		_dots(_msgs, bubble.position + Vector2(7, 6))
		bottom -= 15.0
	for i in range(list.size() - 1, -1, -1):
		var m: Dictionary = list[i]
		var s := sizes[i]
		var r := Rect2(w - s.x - 4 if m.me else (4.0 + FACE_W if group else 4.0), bottom - s.y, s.x, s.y)
		bottom -= s.y + 3
		if r.position.y > view or r.end.y < 0:
			continue
		_box(_msgs, r, MINE if m.me else Color.WHITE, 4)
		if heads[i]:
			_portrait(_msgs, r.position - Vector2(FACE_W, 0), m.who)
			_put(_msgs, r.position.x + 4, r.position.y + 9, m.who, _name_col(m.who))
		_msgs.draw_multiline_string(f, r.position + Vector2(4, 18 if heads[i] else 9), m.text, HORIZONTAL_ALIGNMENT_LEFT, BUBBLE_W, 8, -1, INK)
		_put(_msgs, r.end.x - _width(m.t) - 3, r.end.y - 2, m.t, GREY)

# Sender's face, name, "now" and the whole text on a rounded card; returns its height.
func _card(at: Vector2, who: String, text: String) -> float:
	var h := _card_h(text)
	_box(_toast, Rect2(at - Vector2(1, 1), Vector2(BANNER_W + 2, h + 2)), Color(0.0, 0.0, 0.0, 0.5), 8)
	_box(_toast, Rect2(at, Vector2(BANNER_W, h)), Color(0.93, 0.94, 0.96, 0.97), 7)
	_portrait(_toast, at + Vector2(5, 5), who)
	_put(_toast, at.x + 27, at.y + 11, who, TEAL, BANNER_W - 60)
	_put(_toast, at.x + BANNER_W - _width("now") - 6, at.y + 11, "now", GREY)
	if text == "":
		_dots(_toast, at + Vector2(30, 19))
	else:
		_toast.draw_multiline_string(ThemeDB.fallback_font, at + Vector2(27, 21), text, HORIZONTAL_ALIGNMENT_LEFT, BANNER_W - 33, 8, -1, INK)
	return h

func _card_h(text: String) -> float:
	var th := ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, BANNER_W - 33, 8).y
	return maxf(26.0, ceilf(th) + 17.0)

# Lower edge (screen y) of the message banner, 0 without one.
func banner_end() -> float:
	return _toast_y + _card_h(_toast_text) if _toast.visible and _toast_t > 0.0 else 0.0

func _draw_toast() -> void:
	var hud := jobs.get_node_or_null("hud")
	if _toast_t > 0.0:   # slides in from the left below the notes, which it never covers, rests, goes back
		var k := clampf(minf(_toast_age, _toast_t) / SLIDE_T, 0.0, 1.0)
		k = 1.0 - (1.0 - k) * (1.0 - k)
		_toast_y = 4.0
		if hud != null and hud.get("tickets") != null:
			_toast_y = maxf(_toast_y, hud.tickets.bottom(0.0, BANNER_X + BANNER_W) + 4.0)
			if hud._sober.visible:   # PRO: the countdown hangs there
				_toast_y = maxf(_toast_y, hud._sober.position.y + hud._sober.size.y + 3.0)
		if not _old.is_empty():   # the new one slides over it
			if _toast_age < SLIDE_T:
				_card(Vector2(BANNER_X, _toast_y), _old.who, _old.text)
			else:
				_old = {}
		_card(Vector2(lerpf(-BANNER_W - 2.0, BANNER_X, k), _toast_y), _toast_who, _toast_text)
		return
	if _unread() == 0:
		return
	var t := "%d new (%s)" % [_unread(), Settings.key_name("phone")]
	var tw := _width(t) + 10
	var px := Settings.picture(21).size.x - 2.0 - tw
	var tickets: Variant = hud.get("tickets") if hud != null else null
	var py := 4.0
	if tickets != null:
		py = maxf(py, tickets.bottom(px) + 2.0)
	_box(_toast, Rect2(px, py, tw, 12), Color(0.05, 0.06, 0.08, 0.85), 5)
	_put(_toast, px + 5, py + 9, t, Color(0.55, 0.95, 0.65))
