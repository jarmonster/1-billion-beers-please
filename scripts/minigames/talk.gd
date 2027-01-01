# Conversation overlay (played by talk_job.gd and the police).
# ctx: {"npc": Character, "name": String, "intro": String, "rounds": [{"line", "q", "answers": [4], "right": int, "good", "bad"}],
#       "stop_on_wrong": bool, "time": answer seconds, number or one per round (default TIMES; police 8)}
#                                                   -> result {"right": int, "wrong": int}; finished(all right)
# or   {"npc", "name", "intro", "ask": {"line", "answers": [2], "good", "bad"}} -> result {"choice": 0 yes / 1 no}; finished(yes)
# The answer time is longer for a calm player and shrinks with stress (party.answer_time).
# "cool": true = they let the player off lightly: no growl, a mild line instead of "bad".
# or   {"npc", "name", "intro", "ramble": {"parts": [2-3 strings], "q"?, "answers": [4], "reactions": [4]}}: typed slowly, no
#       skipping, no right answer -> result {"choice": 0..3, -1 none}; finished(true)
# Esc asks to give up (minigame.gd); giving up = walking away: finished(false), result.quit.
# pick_set(kind) builds a ctx from data/talk.json.
extends "res://scripts/minigames/minigame.gd"

const Sfx = preload("res://scripts/sfx.gd")

const PATH := "res://data/talk.json"
const TIMES := [7.0, 6.0, 5.0]   # answer seconds per round
const POLICE_T := 8.0
const TYPE_SPEED := 70.0   # characters per second
const HOLD_T := 0.5        # after a typed line
const RAMBLE_SPEED := 35.0
const RAMBLE_HOLD := 0.9   # between the parts of a ramble
const RAMBLE_T := 12.0     # answer seconds
const RESULT_T := 1.3
const COLORS := [Color(0.82, 0.16, 0.2), Color(0.1, 0.42, 0.82), Color(0.85, 0.6, 0.0), Color(0.15, 0.55, 0.15)]
enum P { INTRO, LINE, ASK, RESULT }

static var _data := {}   # data/talk.json, read once
static var _bags := {}   # kind -> entries not used yet

var _rounds: Array = []
var _ask := false
var _ramble := false
var _part := 0       # of the ramble
var _i := 0
var _phase := P.INTRO
var _t := 0.0
var _limit := 7.0    # answer time of this round
var _pick := -1
var _art: Control
var _name: Label
var _count: Label
var _speech: Label
var _q: Label
var _answers: Array[Label] = []
var _npc: Node = null

static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if d is Dictionary:
			_data = d
	return _data

# A fresh random ctx of that kind (answers shuffled). friend also has "want" ("beer" / "cig"); drunk lines hold "{game}".
static func pick_set(kind: String) -> Dictionary:
	var bag: Array = _bags.get(kind, [])
	if bag.is_empty():
		if not data().has(kind):
			return {}
		bag = (data()[kind] as Array).duplicate(true)
		bag.shuffle()
	var s: Dictionary = bag.pop_back()
	_bags[kind] = bag
	if s.has("rounds"):
		for r: Dictionary in s.rounds:
			var a: Array = (r.answers as Array).duplicate()
			var right: String = a[int(r.right)]
			a.shuffle()
			r.answers = a
			r.right = a.find(right)
		if kind == "aggressive":
			s["stop_on_wrong"] = true
		elif kind == "police":
			s["time"] = POLICE_T
		return s
	if s.has("parts"):
		return {"intro": "", "ramble": s}
	var c := {"intro": "", "ask": s}
	if s.has("want"):
		c["want"] = s.want
	return c

# A line from a plain list in data/talk.json ("cool": they won't fight a cool player, "cool_bad": a wrong answer of one).
static func cool_line(kind: String) -> String:
	return str((data()[kind] as Array).pick_random()) if data().has(kind) else ""

func _init() -> void:
	super()
	overlay = true

func begin(c: Dictionary) -> void:
	super.begin(c)
	if not ctx.has("rounds") and not ctx.has("ask") and not ctx.has("ramble"):
		var s := pick_set(["acquaintance", "aggressive", "police", "friend", "drunk"].pick_random())
		if s.has("ask"):
			s.ask.line = str(s.ask.line).replace("{game}", "beer pong")
		ctx = ctx.merged(s)
	_ask = ctx.has("ask")
	_ramble = ctx.has("ramble")
	if _ramble:
		_rounds = [ctx.ramble]
		result = {"choice": -1}
	else:
		_rounds = [ctx.ask] if _ask else ctx.get("rounds", [])
		result = {"choice": 1} if _ask else {"right": 0, "wrong": 0}
	var n: Variant = ctx.get("npc")
	if is_instance_valid(n):
		_npc = n
	elif ctx.get("test", false):
		_test_set()
	_art = Control.new()
	_art.set_anchors_preset(PRESET_FULL_RECT)
	_art.mouse_filter = MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_art)
	add_child(_art)
	_name = make_label(str(ctx.get("name", "???")), Vector2(8, 5), 8, 240.0)
	_name.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_count = make_label("", Vector2(272, 5), 8, 40.0)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speech = _box(Rect2(14, 24, 292, 44))
	_q = _box(Rect2(8, 131, 304, 14))
	for k in 4:
		var l := _box(_tile(k).grow_individual(-22, -2, -4, -2))
		l.add_theme_constant_override("line_spacing", -1)
		_answers.append(l)
	var intro := str(ctx.get("intro", ""))
	if intro != "":
		_say(intro, P.INTRO)
	else:
		_next_line()

# Test menu without a guest: a floor, a light and somebody to talk to.
func _test_set() -> void:
	var vp := make_world(Color(0.12, 0.09, 0.14), 0.9)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.55, 1.5)
	cam.fov = 60.0
	vp.add_child(cam)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 25, 0)
	vp.add_child(light)
	var ch: Node3D = load("res://scripts/character/character.gd").new()
	vp.add_child(ch)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	ch.setup(load("res://scripts/character/templates.gd").random_guest(rng))
	ch.set_physics_process(false)
	_npc = ch

func _box(r: Rect2) -> Label:
	var l := make_label("", r.position, 8, r.size.x)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	l.size = r.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

func _tile(k: int) -> Rect2:
	var row := 1 if _ask else k / 2
	return Rect2(3 + (k % 2) * 158, 152 + row * 40, 156, 38)

func _n_tiles() -> int:
	return (_rounds[_i].answers as Array).size()

# For the phone (local/pane.gd): answers to choose from now.
func choices() -> int:
	return _n_tiles() if _phase == P.ASK else 0

func _talking(on: bool) -> void:
	if is_instance_valid(_npc) and _npc.has_method("set_talking"):
		_npc.set_talking(on)

func _say(text: String, phase: P) -> void:
	_phase = phase
	_t = 0.0
	_speech.text = text
	_speech.visible_characters = 0
	_talking(true)

func _next_line() -> void:
	_pick = -1
	_q.text = ""
	for l: Label in _answers:
		l.text = ""
	_count.text = "" if _ask or _ramble else "%d/%d" % [_i + 1, _rounds.size()]
	_say(str(_rounds[_i].parts[_part] if _ramble else _rounds[_i].line), P.LINE)

func _show_answers() -> void:
	_phase = P.ASK
	_t = 0.0
	var time: Variant = ctx.get("time", TIMES)
	_limit = float(time[mini(_i, time.size() - 1)]) if time is Array else float(time)
	if _ramble:
		_limit = RAMBLE_T
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		_limit = party.answer_time(_limit)
	_q.text = str(_rounds[_i].get("q", "What do you say?"))
	for k in _n_tiles():
		_answers[k].text = str(_rounds[_i].answers[k])

# k = -1: time ran out.
func _answer(k: int) -> void:
	_pick = k
	var r: Dictionary = _rounds[_i]
	var ok := false
	if _ramble:   # no verdict, no sound, no tiles
		result.choice = k
		_won = true
		_q.text = ""
		for l: Label in _answers:
			l.text = ""
		_say(str(r.reactions[k]) if k >= 0 else cool_line("ramble_ignored"), P.RESULT)
		return
	if _ask:
		result.choice = 0 if k == 0 else 1
		ok = k == 0
		_won = ok
	else:
		ok = k == int(r.right)
		result["right" if ok else "wrong"] += 1
		if not ok and not ctx.get("cool", false):
			Sfx.growl(self)
		if _last():
			_won = int(result.wrong) == 0
	_q.text = "" if k >= 0 else "Too slow!"
	var mild: bool = not ok and ctx.get("cool", false)
	_say(cool_line("cool_bad") if mild else str(r.get("good" if ok else "bad", "")), P.RESULT)

func _last() -> bool:
	return _ask or _i == _rounds.size() - 1 or (ctx.get("stop_on_wrong", false) and int(result.wrong) > 0)

func _process(dt: float) -> void:
	if _done or _art == null:
		return
	_t += dt
	_name.position.y = 5.0 + Settings.picture(50).position.y
	_count.position.y = _name.position.y
	var typed := true
	var speed := _speed()
	if _phase != P.ASK:
		var n := int(_t * speed)
		typed = n >= _speech.text.length()
		_speech.visible_characters = -1 if typed else n
		if typed:
			_talking(false)
	var done_t := _speech.text.length() / speed
	match _phase:
		P.INTRO:
			if typed and _t > done_t + HOLD_T + 0.3:
				_next_line()
		P.LINE:
			if _ramble and _part < (_rounds[0].parts as Array).size() - 1:
				if typed and _t > done_t + RAMBLE_HOLD:
					_part += 1
					_next_line()
			elif typed and _t > done_t + 0.15:
				_show_answers()
		P.ASK:
			if _t >= _limit:
				_answer(-1)
		P.RESULT:
			if typed and _t > done_t + RESULT_T:
				if _last():
					end(_won)
				else:
					_i += 1
					_next_line()
	_art.queue_redraw()

func _speed() -> float:
	return RAMBLE_SPEED if _ramble and _phase != P.RESULT else TYPE_SPEED

# Click / jump while a line is being typed shows it at once (not a ramble: that one has to be sat through).
func _skip() -> void:
	if not _ramble and _phase != P.ASK and _speech.visible_characters >= 0:
		_t = maxf(_t, _speech.text.length() / TYPE_SPEED)

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if _phase == P.ASK and e.keycode >= KEY_1 and e.keycode < KEY_1 + _n_tiles():
			get_viewport().set_input_as_handled()
			_answer(e.keycode - KEY_1)
			return
		elif Settings.hit(e, "jump"):
			_skip()
	super(e)

# Esc on the last answer's reply ends the talk with that result, without asking (minigame.gd).
func decided() -> bool:
	return _won or (_phase == P.RESULT and _last())

func give_up() -> void:   # walking away
	result["quit"] = true
	end(false)

func _gui_input(e: InputEvent) -> void:
	if not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	if _phase != P.ASK:
		_skip()
		return
	for k in _n_tiles():
		if _tile(k).has_point(e.position):
			_answer(k)
			return

func _exit_tree() -> void:
	_talking(false)
	super()

func _draw_art() -> void:
	var view := Settings.picture(50)   # the bars lie at the edges of the whole picture
	_art.draw_rect(Rect2(view.position.x, view.position.y, view.size.x, 19), Color.BLACK)
	_art.draw_rect(Rect2(view.position.x, view.end.y - 8.0, view.size.x, 8), Color.BLACK)
	_art.draw_rect(Rect2(10, 22, 300, 48), Color(0.0, 0.0, 0.0, 0.7))
	if _phase != P.ASK and (_phase != P.RESULT or _ramble):
		return
	if _q.text != "":
		_art.draw_rect(Rect2(8, 131, 304, 14), Color(0.0, 0.0, 0.0, 0.7))
	if _phase == P.ASK:
		var k_t := clampf(1.0 - _t / _limit, 0.0, 1.0)
		_art.draw_rect(Rect2(3, 147, 314, 3), Color(0.0, 0.0, 0.0, 0.6))
		_art.draw_rect(Rect2(3, 147, 314.0 * k_t, 3), Color(1.0, 0.25, 0.2) if k_t < 0.25 and not _ramble else Color.WHITE)
	var right: int = -1 if _ask or _ramble else int(_rounds[_i].right)
	for k in _n_tiles():
		var r := _tile(k)
		var lit := _phase == P.ASK or k == right or (_ask and k == _pick)
		var col: Color = COLORS[k]
		_art.draw_rect(r, col if lit else col.darkened(0.7))
		_answers[k].modulate.a = 1.0 if lit else 0.45
		if _phase == P.RESULT and (k == right or k == _pick):
			_art.draw_rect(r.grow(-1), Color.WHITE if k == right or _ask else Color.BLACK, false, 2.0)
		_shape(k, r.position + Vector2(12, 19))

# Red triangle, blue diamond, yellow circle, green square (white shapes on the tile colour).
func _shape(k: int, c: Vector2) -> void:
	match k:
		0:
			_art.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7), c + Vector2(7, 6), c + Vector2(-7, 6)]), Color.WHITE)
		1:
			_art.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0)]), Color.WHITE)
		2:
			_art.draw_circle(c, 6.5, Color.WHITE)
		3:
			_art.draw_rect(Rect2(c - Vector2(6, 6), Vector2(12, 12)), Color.WHITE)
