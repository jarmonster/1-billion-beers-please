# Door shift profile card, a dating-app parody, overlay over the running game. Swipe right = come in, left = not tonight:
# hold the left button, drag the card until it tilts 30 degrees (rim lights up) and let go; or the left / right actions,
# arrow left/right, or the two round buttons. Two pages (forward / back actions, up/down, wheel). Visible cursor; the previous mouse mode comes back when the card closes. The drunker, the
# harder to read (card sways, double vision, swapped letters).
# ctx:    {"profile": entry of data/profiles.json, "template": Character look, "index": 1.., "count": n,
#          "time": s (default 25), "drunk": 0..1 (default: player.drunk_k()), "locked": bool (the shot shift)}
# A profile with "kid" (or "age" under ADULT): underage, 15 to 17 ("age" is the real one; "moustache": true = one
# drawn on with a marker). Only the number gives them away for sure.
# Esc asks whether to give up (minigame.gd ask_give_up); giving up = result.quit, the shift ends.
#          (empty / test ctx: random ones).
# Tags on the photo say what stands out about them ("meters", the same numbers their brain gets). They have to be READ: every
# face is neutral, and tags and photos have the same colours for everybody (user, 2026-12-25).
# A profile carries its own questions: "p1" (2, under the quote) and "p2" (4, above the flatmate's comment), each
# [{"q", "a"}]. Without them the old fields (known, drink, invited, with, brings, last) are asked.
# result: {"choice": 0 come in / 1 not tonight, "timeout": bool, "quit": bool (Esc: card closed)}
#         finished(true) = let in. No decision in time = they walk in.
extends "res://scripts/minigames/minigame.gd"

const Templates := preload("res://scripts/character/templates.gd")
const PATH := "res://data/profiles.json"
const TIME := 25.0
const ADULT := 18                          # under this: turn away
const ARM_T := 0.2                         # keys and buttons are ignored this long (dragging is not)
const CARD := Rect2(116, 8, 200, 224)      # the guest stays visible to the left
const PIVOT := 232.0                       # the card swings round a point this far below its top
const RADIUS := PIVOT - 112.0              # ... and this far below its middle
const DRAG := 1.65                         # the card moves this much further than the mouse
const SWIPE := RADIUS * 0.5                # px: let go here or beyond = decided (0.5 = sin 30 degrees of tilt)
const FLY_T := 0.3
const HINT_T := 0.9
const BOXES_END := 198.0                   # prompt boxes stay above the buttons
const IN := Vector2(178, 211)              # button centres, card space
const OUT := Vector2(22, 211)
const BUTTON_R := 11.0
const INK := Color(0.1, 0.08, 0.1)
const GREY := Color(0.42, 0.39, 0.45)
const CREAM := Color(0.96, 0.93, 0.87)
const GREEN := Color(0.1, 0.62, 0.28)
const RED := Color(0.82, 0.16, 0.2)
# meter -> value -> tag on the photo; at most TAGS of them, the strongest first
const TAGS := 2
const TAG_COL := Color(0.12, 0.1, 0.16)
const TAG := {
	"aggressive": {5: "short fuse"},
	"party": {5: "party animal", 4: "loves to dance", 1: "wallflower"},
	"alcoholic": {5: "drinks a lot", 4: "thirsty", 1: "barely drinks"},
	"smoking": {5: "chain smoker", 4: "smoker"},
	"chatty": {5: "chatterbox", 4: "talkative", 1: "hardly talks"},
}

var _card: Control
var _pages: Array = []     # one Control per page
var _boxes: Array = [[], []]   # prompt boxes per page (Rect2)
var _marks: Control
var _fx: Control           # stamps and swipe arrows, screen space
var _parent: Control      # where _text puts its labels
var _page := 0
var _texts: Array = []      # [label, ghost, plain text]
var _t := 0.0
var _time := TIME
var _k := 0.0               # drunk 0..1
var _scramble_t := 0.0
var _look := {}
var _kid := false
var _stache := false
var _tags: Array = []       # texts
var _rng := RandomNumberGenerator.new()
var _bold: FontVariation
var _photo := Rect2(4, 8, 192, 86)   # card space; as tall as the prompts leave room for
var _dx := 0.0              # swipe: how far the card is from its place
var _dy := 0.0
var _dragging := false
var _grab := Vector2.ZERO   # mouse position minus (_dx, _dy)
var _early := -1            # choice of a button clicked before ARM_T, carried out then
var _fly := -1.0            # >= 0: decided, the card is flying off
var _fly_from := Vector2.ZERO
var _hint := 0.0            # >= HINT_T: hint over
var _first := true
var _mouse_before := Input.MOUSE_MODE_VISIBLE

static var _checked := false

static func load_profiles() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Array:
		return []
	if not _checked:   # data and rule must not drift apart
		_checked = true
		for p: Dictionary in d:
			var age := int(p.get("age", 0))
			var kid := bool(p.get("kid", false))
			if age < (15 if kid else ADULT) or age > (ADULT - 1 if kid else 30):
				push_warning("profiles.json: %s, age %d does not fit (guest 18-30, underage 15-17)" % [p.name, age])
	return d

static func is_underage(p: Dictionary) -> bool:
	return bool(p.get("kid", false)) or int(p.get("age", ADULT)) < ADULT

func _init() -> void:
	super()
	overlay = true

func _ready() -> void:
	_mouse_before = Settings.mouse_mode
	super()

func _exit_tree() -> void:
	super()
	Settings.mouse_mode = _mouse_before

func begin(c: Dictionary) -> void:
	super.begin(c)
	_rng.randomize()
	var p: Dictionary = ctx.get("profile", {})
	if p.is_empty():
		p = load_profiles().pick_random()
	_kid = is_underage(p)
	_stache = bool(p.get("moustache", false))
	_tags = tags_of(p.get("meters", {}))
	_look = ctx.get("template", {})
	if _look.is_empty():
		_look = Templates.kid(_rng) if _kid else Templates.guest(_rng, bool(p.female))
	_time = float(ctx.get("time", TIME))
	var pl := Net.who()
	_k = float(ctx.get("drunk", pl.drunk_k() if pl != null and pl.has_method("drunk_k") else 0.0))
	for a: String in OS.get_cmdline_user_args():   # test menu
		if a.begins_with("--drunk="):
			_k = float(a.get_slice("=", 1))
	result = {"choice": 0, "timeout": false, "quit": false}
	_first = int(ctx.get("index", 1)) <= 1
	_bold = FontVariation.new()
	_bold.base_font = ThemeDB.fallback_font
	_bold.variation_embolden = 0.35
	_card = Control.new()
	_card.size = CARD.size
	_card.pivot_offset = Vector2(CARD.size.x * 0.5, PIVOT)
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	_card.draw.connect(_draw_card)
	add_child(_card)
	for i in 2:
		var page := Control.new()
		page.size = CARD.size
		page.mouse_filter = MOUSE_FILTER_IGNORE
		page.visible = i == 0
		page.draw.connect(_draw_page.bind(i))
		_card.add_child(page)
		_pages.append(page)
	# page 1: photo with name, age and job over it, then the prompts
	_parent = _pages[0]
	var about := [["My party line", "\"%s\"" % p.quote]]
	about.append_array(_pairs(p, "p1", [["Known for", "known"], ["Drinks", "drink"]]))
	var need := 0.0
	for f: Array in about:
		need += _answer_h(f[1]) + 16.0
	_photo.size.y = BOXES_END - need - 2.0 - _photo.position.y
	_text("%s, %d" % [p.name, int(p.age)], Rect2(9, _photo.end.y - 32.0, 120, 17), 12, Color.WHITE, true, true)
	_text(str(p.job), Rect2(9, _photo.end.y - 15.0, 120, 12), 8, Color.WHITE)
	_prompts(0, _photo.end.y + 2.0, about)
	# page 2
	_parent = _pages[1]
	_text("More about %s" % p.name, Rect2(9, 9, 182, 12), 8, INK, true, true)
	var more := _pairs(p, "p2", [["Invited by", "invited"], ["Came with", "with"], ["Brings along", "brings"], ["Last party", "last"]])
	more.append(["%s says" % p.get("by", "Juan"), "\"%s\"" % p.get("says", "-")])
	_prompts(1, 23.0, more)
	_parent = _card
	var n := _text("guest %d of %d" % [int(ctx.get("index", 1)), int(ctx.get("count", 6))], Rect2(50, 199, 100, 12), 8, INK, false)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text(Settings.pad("%s/%s more" % [Settings.key_name("forward"), Settings.key_name("back")], "MORE: page 2"), Rect2(78, 210, 90, 12), 8, GREY, false)
	_scramble()
	_marks = Control.new()
	_marks.size = CARD.size
	_marks.mouse_filter = MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	_card.add_child(_marks)
	_fx = Control.new()
	_fx.set_anchors_preset(PRESET_FULL_RECT)
	_fx.mouse_filter = MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	_place()

# What stands out about them, the strongest first.
static func tags_of(m: Dictionary) -> Array:
	var out: Array = []
	for v: int in [5, 4, 1]:
		for k: String in TAG:
			if int(m.get(k, 3)) == v and TAG[k].has(v) and out.size() < TAGS:
				out.append(TAG[k][v])
	return out if not out.is_empty() else ["easygoing"]

# The guest's questions under `key` as [prompt, answer]; `old` = [prompt, field] for an entry without them.
func _pairs(p: Dictionary, key: String, old: Array) -> Array:
	if p.has(key):
		return p[key].map(func(f: Dictionary) -> Array: return [str(f.q), str(f.a)])
	return old.map(func(f: Array) -> Array: return [f[0], str(p.get(f[1], "-"))])

func _answer_h(text: String) -> float:
	var h := _bold.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, 180, 8).y
	return maxi(1, roundi(h / _bold.get_height(8))) * 12.0

# Boxes with a small grey prompt line and the answer in bold, as tall as their text, from y down.
func _prompts(page: int, y: float, list: Array) -> void:
	var rows: Array = []
	var used := 0.0
	for f: Array in list:
		rows.append(_answer_h(f[1]))
		used += rows.back() + 13.0
	var gap := clampf((BOXES_END - y - used) / list.size(), 0.0, 3.0)
	for i in list.size():
		var h: float = rows[i]
		var box := Rect2(4, y, 192, h + 13.0)
		_boxes[page].append(box)
		_text(list[i][0], Rect2(10, y, 180, 12), 8, GREY, false)
		_text(list[i][1], Rect2(10, y + 11, 180, h), 8, INK, true, true)
		y += box.size.y + gap

func _draw_marks() -> void:
	for i in 2:
		_marks.draw_rect(Rect2(61 + i * 7, 214, 5, 5), RED if i == _page else Color(GREY, 0.5))
	if absf(_dx) >= SWIPE:   # let go now and it counts
		var rim := StyleBoxFlat.new()
		rim.draw_center = false
		rim.set_border_width_all(4)
		rim.border_color = GREEN if _dx > 0.0 else RED
		rim.set_corner_radius_all(10)
		rim.anti_aliasing = false
		_marks.draw_style_box(rim, Rect2(Vector2.ZERO, CARD.size))

# The phone's MORE button.
func other_page() -> void:
	_hint = HINT_T
	_turn(1 - _page)

func _turn(to: int) -> void:
	if to == _page:
		return
	_page = to
	for i in 2:
		(_pages[i] as Control).visible = i == _page
	_marks.queue_redraw()

func _label(text: String, r: Rect2, size: int, col: Color, bold: bool) -> Label:
	var l := make_label(text, r.position, size, r.size.x)
	l.reparent(_parent, false)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.clip_text = true
	if bold:
		l.add_theme_font_override("font", _bold)
	l.size = r.size
	l.add_theme_constant_override("outline_size", 3 if col == Color(Color.WHITE, col.a) else 0)
	l.add_theme_constant_override("line_spacing", 0)
	l.add_theme_color_override("font_color", col)
	return l

# blurry = gets double and jumbled when drunk (prompts, guest number and hints stay readable).
func _text(text: String, r: Rect2, size := 8, col := INK, blurry := true, bold := false) -> Label:
	var ghost: Label = null
	if blurry and _k > 0.05:
		ghost = _label(text, Rect2(r.position + Vector2(4.0, 1.5) * _k, r.size), size, Color(col, 0.6 * _k), bold)
	var l := _label(text, r, size, Color(col, 1.0 - 0.3 * _k if blurry else 1.0), bold)
	if blurry:
		_texts.append([l, ghost, text])
	return l

# Swaps neighbouring letters inside words, more of them the drunker.
func jumble(text: String) -> String:
	var words := text.split(" ")
	for i in words.size():
		var w: String = words[i]
		if w.length() > 3 and _rng.randf() < _k * 0.7:
			var j := _rng.randi_range(1, w.length() - 3)
			words[i] = w.substr(0, j) + w[j + 1] + w[j] + w.substr(j + 2)
	return " ".join(words)

func _scramble() -> void:
	for t: Array in _texts:
		var s := jumble(t[2])
		(t[0] as Label).text = s
		if t[1] != null:
			(t[1] as Label).text = s

func _process(dt: float) -> void:
	if _done or _card == null:
		return
	_scramble_t += dt
	if _scramble_t > 2.2:
		_scramble_t = 0.0
		_scramble()
	if _fly >= 0.0:
		_fly += dt
		var k := clampf(_fly / FLY_T, 0.0, 1.0)
		var side := 1.0 if int(result.choice) == 0 else -1.0
		_dx = lerpf(_fly_from.x, side * 450.0, k * k)
		_dy = _fly_from.y - 40.0 * sin(PI * k * 0.8)
		_place()
		if _fly >= FLY_T:
			end(_won)
		return
	_t += dt
	if _early >= 0 and _t > ARM_T:
		_swipe(_early)
		return
	_hint += dt
	if not _dragging and (_dx != 0.0 or _dy != 0.0):   # spring back
		var f := exp(-dt * 14.0)
		_dx = _dx * f if absf(_dx) > 0.5 else 0.0
		_dy = _dy * f if absf(_dy) > 0.5 else 0.0
	_place()
	if _t >= _time and not (_dragging and absf(_dx) >= SWIPE):
		result.timeout = true
		_decide(0)

# The hint at the start: up from below, a tilt right, a tilt left, settle.
func _hint_offset() -> Vector2:
	if _hint >= HINT_T:
		return Vector2.ZERO
	var up := pow(1.0 - clampf(_hint / 0.3, 0.0, 1.0), 2.0) * 90.0
	var k := clampf((_hint - 0.28) / (HINT_T - 0.28), 0.0, 1.0)
	return Vector2(sin(TAU * k) * (20.0 if _first else 10.0), up)

# Where the card is: swipe, hint and drunk sway together.
func _place() -> void:
	var h := _hint_offset()
	_card.position = CARD.position + Vector2(sin(_t * 2.3) * 5.0, sin(_t * 3.1) * 3.0) * _k + Vector2(0, _dy + h.y)
	_card.rotation = asin(clampf((_dx + h.x) / RADIUS, -0.99, 0.99)) if _fly < 0.0 else clampf((_dx) / RADIUS, -1.4, 1.4)
	_card.queue_redraw()
	_marks.queue_redraw()
	_fx.queue_redraw()

func _tick_sound(name_: String) -> void:
	var party := get_tree().get_first_node_in_group("party")
	var snd: Node = party.get_node_or_null("sound") if party != null else null
	if snd != null and snd.has_method("sfx"):
		snd.sfx(name_)

# Decided: the card flies off, then the minigame ends.
func _swipe(choice: int) -> void:
	_hint = HINT_T
	_dragging = false
	result.choice = choice
	_won = choice == 0
	_fly_from = Vector2(_dx, _dy)
	_fly = 0.0
	_tick_sound("lock")

func _decide(choice: int) -> void:
	result.choice = choice
	_won = choice == 0
	end(_won)

func _release(at: Vector2) -> void:
	_drag_to(at)
	_dragging = false
	if absf(_dx) >= SWIPE:
		_swipe(0 if _dx > 0.0 else 1)

func _drag_to(at: Vector2) -> void:
	_dx = clampf((at.x - _grab.x) * DRAG, -RADIUS * 0.9, RADIUS * 0.9)
	_dy = clampf((at.y - _grab.y) * 0.3, -30.0, 30.0)

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ESCAPE:
			if _fly >= 0.0 or has_method("ask_give_up"):
				get_viewport().set_input_as_handled()
				if _fly < 0.0:
					_dragging = false
					call("ask_give_up")
				return
			if ctx.get("locked", false):   # no menu to ask with
				get_viewport().set_input_as_handled()
				return
			result.quit = true
		elif e.keycode in [Settings.code("forward"), KEY_UP, Settings.code("back"), KEY_DOWN]:
			get_viewport().set_input_as_handled()
			_hint = HINT_T
			_turn(0 if e.keycode in [Settings.code("forward"), KEY_UP] else 1)
			return
		elif e.keycode in [Settings.code("left"), KEY_LEFT, Settings.code("right"), KEY_RIGHT]:
			get_viewport().set_input_as_handled()
			_hint = HINT_T
			var choice := 0 if e.keycode in [Settings.code("right"), KEY_RIGHT] else 1
			if _t > ARM_T and _fly < 0.0 and not _dragging:
				_swipe(choice)
			elif Settings.pane and _t <= ARM_T:   # the phone has these buttons only while a card is up: it is meant
				_early = choice
			return
	super(e)

# Overrides minigame.gd's.
func give_up() -> void:
	result.quit = true
	end(false)

func _gui_input(e: InputEvent) -> void:
	if _fly >= 0.0 or _card == null:
		return
	if e is InputEventMouseMotion:
		if _dragging:
			if e.button_mask & MOUSE_BUTTON_MASK_LEFT:
				_drag_to(e.position)
				_place()
			else:          # the release got lost (pause, window)
				_dragging = false
	elif e is InputEventMouseButton:
		if not e.pressed:
			if e.button_index == MOUSE_BUTTON_LEFT and _dragging:
				_release(e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_hint = HINT_T
			_turn(0)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_hint = HINT_T
			_turn(1)
		elif e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_hint = HINT_T
			_place()
			var at: Vector2 = _card.get_transform().affine_inverse() * e.position
			if at.distance_to(IN) <= BUTTON_R + 2.0 or at.distance_to(OUT) <= BUTTON_R + 2.0:
				var choice := 0 if at.distance_to(IN) <= BUTTON_R + 2.0 else 1
				if _t > ARM_T:
					_swipe(choice)
				elif not e.double_click:   # the second half of a double click was meant for the card before
					_early = choice
			elif e.button_index == MOUSE_BUTTON_LEFT:
				_dragging = true
				_grab = e.position - Vector2(_dx / DRAG, _dy)

func _round(on: Control, r: Rect2, col: Color, radius: int, border := Color(0, 0, 0, 0)) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.anti_aliasing = false
	if border.a > 0.0:
		sb.set_border_width_all(1)
		sb.border_color = border
	on.draw_style_box(sb, r)

func _draw_card() -> void:
	_round(_card, Rect2(Vector2(3, 3), CARD.size), Color(0, 0, 0, 0.45), 10)
	_round(_card, Rect2(Vector2.ZERO, CARD.size), CREAM, 10, Color(0.55, 0.5, 0.5))
	var left := clampf(1.0 - _t / _time, 0.0, 1.0)     # time, like a story bar
	_card.draw_rect(Rect2(8, 3, 184, 3), Color(0, 0, 0, 0.15))
	_card.draw_rect(Rect2(8, 3, 184.0 * left, 3), RED if _t > _time - 3.0 else INK)
	for b: Array in [[OUT, RED], [IN, GREEN]]:
		var c: Vector2 = b[0]
		_card.draw_circle(c + Vector2(1, 1), BUTTON_R, Color(0, 0, 0, 0.3))
		_card.draw_circle(c, BUTTON_R, Color.WHITE)
		_card.draw_arc(c, BUTTON_R, 0.0, TAU, 20, b[1], 1.0)
	for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1)]:
		_card.draw_line(OUT - d * 5.0, OUT + d * 5.0, RED, 3.0)
	_card.draw_polyline(PackedVector2Array([IN + Vector2(-6, 0), IN + Vector2(-2, 4), IN + Vector2(6, -4)]), GREEN, 3.0)

func _draw_page(i: int) -> void:
	var on: Control = _pages[i]
	if i == 0:
		_portrait(on)
	for r: Rect2 in _boxes[i]:
		_round(on, r, Color.WHITE, 5, Color(0.85, 0.8, 0.76))

# The photo: a 2x pixel mugshot from the look's colours in front of the party lights, right of the name.
func _portrait(on: Control) -> void:
	var skin: Color = _look.get("skin", Color(0.85, 0.65, 0.5))
	var hair: Color = _look.get("hair", Color(0.25, 0.15, 0.08))
	var style := int(_look.get("hair_style", 0))
	var hat := int(_look.get("hat", 0))
	var o := Vector2(_photo.end.x - 96.0 - 2.0, _photo.end.y - 100.0)
	var r := func(x: float, y: float, w: float, h: float, c: Color) -> void:
		var q := Rect2(o + Vector2(x, y) * 2.0, Vector2(w, h) * 2.0).intersection(_photo)
		if q.has_area():
			on.draw_rect(q, c)
	on.draw_rect(_photo, Color(0.24, 0.2, 0.36))
	on.draw_rect(Rect2(_photo.position, Vector2(_photo.size.x, 30)), Color(0.32, 0.24, 0.45))
	var lights := [Color(1.0, 0.55, 0.3), Color(0.4, 0.8, 1.0), Color(1.0, 0.85, 0.4), Color(0.95, 0.4, 0.7)]
	for n in 12:
		on.draw_rect(Rect2(_photo.position + Vector2(6 + n * 16, 5 + (n * 7) % 11), Vector2(3, 3)), lights[n % 4])
	if style in [2, 7, 8, 9]:   # long, bob, curls, shoulder length
		r.call(9, 12, 30, 34 if style == 2 else 28, hair)
	if style == 4:
		r.call(36, 16, 6, 22, hair)
	r.call(5, 46, 38, 12, _look.get("top", Color(0.3, 0.3, 0.4)))
	r.call(19, 46, 10, 4, _look.get("top2", Color(0.9, 0.9, 0.85)))
	r.call(20, 38, 8, 9, skin.darkened(0.15))
	r.call(13, 14, 22, 27, skin)
	r.call(11, 25, 2, 6, skin)
	r.call(35, 25, 2, 6, skin)
	if style != 1:
		r.call(12, 11 if style != 3 else 13, 24, 7 if style != 3 else 4, hair)
	if style in [5, 11]:
		for x: int in [15, 21, 27]:
			r.call(x, 6, 5, 6, hair)
	if style == 10:
		r.call(19, 5, 10, 7, hair)
	if style in [6, 8, 9, 2, 7]:
		r.call(12, 17, 4, 8, hair)
		r.call(32, 17, 4, 8, hair)
	for x: int in [17, 27]:
		r.call(x, 24, 4, 3, Color.WHITE)
		r.call(x + 1, 24, 2, 3, _look.get("eyes", INK))
		r.call(x - 1, 21, 6, 1, hair.darkened(0.2))
	r.call(23, 28, 2, 5, skin.darkened(0.2))
	r.call(20, 36, 8, 2, Color(0.55, 0.22, 0.2))
	if _stache:   # marker pen: crooked, one end curled up too high
		for q: Array in [[17, 35], [18, 34], [19, 34], [20, 34], [21, 34], [22, 33], [23, 34], [24, 34], [25, 34], [26, 33], [27, 33], [28, 33], [29, 32], [30, 31], [30, 30], [29, 30]]:
			r.call(q[0], q[1], 1, 1, Color.BLACK)
	if hat != 0:
		var hc: Color = _look.get("hatc", _look.get("accent", Color(0.2, 0.2, 0.25)))
		r.call(12, 8, 24, 10, hc)
		r.call(9 if hat in [3, 4, 5] else (30 if hat == 1 else 6), 16, 30 if hat in [3, 4, 5] else 12, 3, hc.darkened(0.2))
	on.draw_rect(Rect2(_photo.position.x, _photo.end.y - 32.0, _photo.size.x, 32), Color(0, 0, 0, 0.35))
	var f := ThemeDB.fallback_font
	var y := _photo.end.y - 34.0 - 12.0 * _tags.size()
	for t: String in _tags:
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
		_round(on, Rect2(8, y, w + 8.0, 11), TAG_COL, 4)
		on.draw_string(f, Vector2(12, y + 8.5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color.WHITE)
		y += 12.0

func _stamp(text: String, at: Vector2, angle: float, col: Color, a: float) -> void:
	if a <= 0.01:
		return
	var w := _bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 10.0
	_fx.draw_set_transform(at, angle)
	_fx.draw_rect(Rect2(-w * 0.5, -10, w, 20), Color(1, 1, 1, 0.85 * a))
	_fx.draw_rect(Rect2(-w * 0.5, -10, w, 20), Color(col, a), false, 2.0)
	_fx.draw_string(_bold, Vector2(-w * 0.5 + 5.0, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(col, a))
	_fx.draw_set_transform(Vector2.ZERO)

# Stamps stay on screen (the card leaves it); on the first card, arrows while the hint runs.
func _draw_fx() -> void:
	var h := _hint_offset()
	var x := _dx + h.x
	var full := SWIPE if _hint >= HINT_T else 28.0
	_stamp("COME IN", Vector2(270, 40), 0.22, GREEN, clampf(x / full, 0.0, 1.0))
	_stamp("NOT TONIGHT", Vector2(164, 40), -0.22, RED, clampf(-x / full, 0.0, 1.0))
	if _first and _hint < HINT_T:
		var push := absf(sin(_hint * 9.0)) * 4.0
		for side: float in [-1.0, 1.0]:
			var c := Vector2(216.0 + side * (80.0 + push), 130)
			var col := GREEN if side > 0.0 else RED
			_fx.draw_rect(Rect2(c - Vector2(22, 9), Vector2(44, 18)), col)
			_fx.draw_colored_polygon(PackedVector2Array([c + Vector2(side * 22, -13), c + Vector2(side * 34, 0), c + Vector2(side * 22, 13)]), col)
			_fx.draw_string(_bold, c + Vector2(-22, 3), "swipe", HORIZONTAL_ALIGNMENT_CENTER, 44, 8, Color.WHITE)
