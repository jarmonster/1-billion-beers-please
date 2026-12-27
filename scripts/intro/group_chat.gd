# Loading screen: a phone showing the flatmates' group chat (320x240, opaque, needs nothing from main.tscn).
# start(), set_progress(0..1), set_ready() -> "PRESS ANY KEY", a fresh key/click/button then emits closed once.
# Before ready a key/click only shows the next message. Texts: data/group_chat.json.
# Second mode, the morning after (ending.gd): start_recap(recap.gd build()) instead of start(); no backdrop (the grey
# world shows through), a card with the night's figures, then "Play again" / "Menu" (signal picked "again" / "menu").
# A key/click shows the next message, Esc or holding one shows all; afterwards wheel / arrows / forward / back scroll.
# The recap may bring its own "buttons": [[text, action], ...] (co-op, ending.gd).
extends Control

signal closed
signal picked(action: String)

const Templates = preload("res://scripts/character/templates.gd")
const SoundGen = preload("res://scripts/party/sound.gd")

const PHONE := Rect2(62, 1, 196, 238)
const SCREEN := Rect2(66, 8, 188, 222)
const CHAT := Rect2(66, 52, 188, 158)
const TEXT_W := 136.0       # widest message line
const MEMBERS := ["Juan, Sophia, Katharina, Sophie,", "Caro, Johannes, Pia, You"]
const NAME_COL := {"Juan": Color(0.80, 0.30, 0.05), "Sophia": Color(0.45, 0.20, 0.70), "Katharina": Color(0.05, 0.45, 0.55),
	"Sophie": Color(0.78, 0.10, 0.45), "Caro": Color(0.15, 0.50, 0.15), "Johannes": Color(0.12, 0.30, 0.75), "Pia": Color(0.65, 0.12, 0.10)}
const TEAL := Color(0.10, 0.36, 0.40)
const INK := Color(0.08, 0.09, 0.11)
const GREY := Color(0.42, 0.45, 0.48)
const PAPER := Color(0.91, 0.87, 0.80)
const MINE := Color(0.80, 0.96, 0.68)
const GREEN := Color(0.16, 0.62, 0.28)
const KEEP := 12
const MAX_DT := 0.1         # loading hitches must not skip messages
const GAP := 0.25           # pause before the typing dots
const CARD := Vector2(180, 54)
const HOLD := 0.6           # recap: a key held this long shows everything
const ARM := 0.5            # recap: s without a press before the buttons react

static var _last_script := -1

var _data := {}
var _queue: Array = []      # [who, text] still to come
var _bag: Array = []        # fillers not used yet
var _msgs: Array = []       # {"who", "text", "t", "size"}
var _next: Array = []       # message being typed
var _wait := 0.0
var _dur := 1.0
var _t := 0.0
var _progress := 0.0
var waiting := ""            # co-op: whom the night still waits for, in the message field
var _ready_t := -1.0        # s since set_ready, -1 = still loading
var _done := false
var _running := false
var _offset := 0.0          # px the list still has to slide up
var _height := 0.0
var _list: Control
var _blip: AudioStreamPlayer
var _recap := false
var _card: Array = []       # [[label, value], ...]
var _card_title := ""
var _choices: Array = [["Play again", "again"], ["Menu", "menu"]]
var _held := -1.0           # recap: s the last press has been held, -1 = nothing held
var _quiet := 0.0           # recap: s since the last press, once all is shown
var _scroll := 0.0          # recap: px scrolled back
var _buttons: Array[Button] = []

func _ready() -> void:
	_build()

func _build() -> void:
	if _list != null:
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list = Control.new()
	_list.position = CHAT.position
	_list.size = CHAT.size
	_list.clip_contents = true
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.draw.connect(_draw_list)
	add_child(_list)
	var gen: Node = SoundGen.new()
	_blip = AudioStreamPlayer.new()
	_blip.stream = gen._effect("message")
	_blip.volume_db = -24.0
	add_child(_blip)
	gen.free()

# act: "before" / "after" = the messages of that act (data/acts.json "chats"), "" = the party's.
func start(act := "") -> void:
	_build()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/group_chat.json"))
	if data is Dictionary:
		_data = data
	else:
		push_warning("group chat: cannot read data/group_chat.json")
	var scripts: Array = _data.get("scripts", [])
	if act != "" and FileAccess.file_exists("res://data/acts.json"):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/acts.json"))
		if d is Dictionary and d.has("chats") and d.chats.has(act):
			scripts = d.chats[act].scripts
			_data = d.chats[act]
	if not scripts.is_empty():
		var i := randi() % scripts.size()
		if i == _last_script:
			i = (i + 1 + randi() % maxi(scripts.size() - 1, 1)) % scripts.size()
		_last_script = i
		_queue = scripts[i].duplicate()
	_running = true
	_line_up()
	_wait = 0.6

func start_recap(recap: Dictionary) -> void:
	_build()
	_recap = true
	_data = {"name": "PARTY TONIGHT"}
	_queue = (recap.get("messages", []) as Array).duplicate()
	_card = recap.get("card", [])
	_card_title = str(recap.get("card_title", ""))
	_choices = recap.get("buttons", _choices)
	if not _card.is_empty():
		_queue.insert(mini(1, _queue.size()), ["", ""])   # the card follows the opener
	_running = true
	_line_up()
	_wait = 0.9

# Recap: everything has arrived.
func all_shown() -> bool:
	return _recap and _next.is_empty()

func _show_all() -> void:
	while not _next.is_empty():
		_post()

func set_progress(k: float) -> void:
	_progress = maxf(_progress, clampf(k, 0.0, 1.0))

func set_ready() -> void:
	if _ready_t < 0.0:
		_ready_t = 0.0
		_progress = 1.0

# Picks the next message and how long it takes to be typed.
func _line_up() -> void:
	if _recap:
		_next = [] if _queue.is_empty() else _queue.pop_front()
		_dur = 1.0 if _next.is_empty() else clampf(0.9 + str(_next[1]).length() * 0.005, 0.9, 1.3)
		_wait = _dur
		return
	if _queue.is_empty():
		if _bag.is_empty():
			_bag = (_data.get("fillers", [["Caro", "soo... still loading haha"]]) as Array).duplicate()
			_bag.shuffle()
		_queue.append(_bag.pop_back())
	_next = _queue.pop_front()
	_dur = clampf(0.9 + str(_next[1]).length() * 0.018, 1.2, 2.0)
	_wait = _dur

func _post() -> void:
	if _next.is_empty():
		return
	var m := {"who": _next[0], "text": _next[1], "t": _time()}
	m.size = Vector2(CARD.x, 15.0 + 13.0 * ((_card.size() + 1) / 2)) if m.who == "" else _bubble(m.who, m.text, m.t)
	_msgs.append(m)
	if _scroll > 0.0:
		_scroll += m.size.y + 3
	if _msgs.size() > KEEP and not _recap:
		var old: Dictionary = _msgs.pop_front()
		_height -= old.size.y + 3
	if _blip.is_inside_tree() and not Settings.own_sound_only():
		_blip.play()
	_line_up()

func _typing() -> String:
	return str(_next[0]) if _running and not _next.is_empty() and _dur - _wait >= GAP else ""

func _process(delta: float) -> void:
	if not _running:
		return
	var dt := minf(delta, MAX_DT)
	_t += dt
	if _ready_t >= 0.0:
		_ready_t += dt
	_wait -= dt
	if _wait <= 0.0:
		_post()
	if _recap:
		_recap_tick(dt)
	var h := 0.0
	for m: Dictionary in _msgs:
		h += m.size.y + 3
	if _typing() not in ["", "You"]:
		h += 17.0
	_offset += h - _height
	_height = h
	_offset = lerpf(_offset, 0.0, 1.0 - exp(-10.0 * dt))
	queue_redraw()
	_list.queue_redraw()

func _input(e: InputEvent) -> void:
	if not _running or _done:
		return
	if _recap:
		_recap_input(e)
		return
	var press := false
	if e is InputEventKey:
		press = e.pressed and not e.echo
	elif e is InputEventMouseButton:
		press = e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]
	elif e is InputEventJoypadButton:
		press = e.pressed
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _ready_t < 0.0:
		_post()
	elif _ready_t > 0.35:   # a key mashed to hurry the chat does not skip it by accident
		_done = true
		closed.emit()

# ---------- recap ----------

func _recap_tick(dt: float) -> void:
	if not _next.is_empty():
		if _held >= 0.0:
			_held += dt
			if _held >= HOLD:
				_show_all()
		return
	_quiet += dt
	if _buttons.is_empty():
		_add_buttons()
	elif _quiet >= ARM and _buttons[0].disabled:
		for b: Button in _buttons:
			b.disabled = false
		_buttons[0].grab_focus()

func _add_buttons() -> void:
	var count := _choices.size()
	var w := (SCREEN.size.x - 3.0 * (count + 1)) / count
	for i in count:
		var b := Button.new()
		b.text = _choices[i][0]
		b.position = Vector2(SCREEN.position.x + 3 + i * (w + 3), CHAT.end.y + 2)
		b.size = Vector2(w, 16)
		b.disabled = true
		var col: Color = [GREEN, TEAL][i] if count > 1 else TEAL
		for st: String in ["normal", "disabled", "hover", "pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = col.lightened(0.15) if st == "hover" else (col.darkened(0.2) if st == "pressed" else col)
			box.set_corner_radius_all(7)
			box.anti_aliasing = false
			if st == "focus":   # drawn over the others: just the ring
				box.draw_center = false
				box.set_border_width_all(2)
				box.border_color = Color(1.0, 0.82, 0.15)
			b.add_theme_stylebox_override(st, box)
		for st: String in ["font_color", "font_disabled_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(st, Color.WHITE)
		b.add_theme_font_size_override("font_size", 9)
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				b.grab_focus())
		b.pressed.connect(func() -> void:
			if not _done:
				_done = true
				picked.emit(_choices[i][1]))
		add_child(b)
		b.size = Vector2(w, 16)   # again: in the tree the small font counts, not the theme's
		_buttons.append(b)
	for i in count:
		var other := _buttons[i].get_path_to(_buttons[(i + 1) % count])
		_buttons[i].focus_neighbor_left = other
		_buttons[i].focus_neighbor_right = other
		_buttons[i].focus_next = other
		_buttons[i].focus_previous = other

func _max_scroll() -> float:
	return maxf(_height + 24.0 - CHAT.size.y, 0.0)   # 24: the date chip and the margins

func _scroll_by(px: float) -> void:
	_scroll = clampf(_scroll + px, 0.0, _max_scroll())

func _recap_input(e: InputEvent) -> void:
	var key := e as InputEventKey
	var mouse := e as InputEventMouseButton
	if key == null and mouse == null and not e is InputEventJoypadButton:
		return
	if mouse != null and mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if mouse.pressed:
			_scroll_by(14.0 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else -14.0)
		get_viewport().set_input_as_handled()
		return
	if not e.is_pressed():
		_held = -1.0
		if _buttons.is_empty():
			get_viewport().set_input_as_handled()
		return
	var fresh := key == null or not key.echo
	if not _next.is_empty():
		get_viewport().set_input_as_handled()
		if fresh:
			_held = 0.0
			if key != null and key.keycode == KEY_ESCAPE:
				_show_all()
			else:
				_post()
		return
	_quiet = 0.0 if _buttons.is_empty() or _buttons[0].disabled else _quiet
	if key != null:
		var code := key.keycode
		if code in [KEY_UP, KEY_PAGEUP, Settings.code("forward")]:
			_scroll_by(14.0)
		elif code in [KEY_DOWN, KEY_PAGEDOWN, Settings.code("back")]:
			_scroll_by(-14.0)
		elif not _buttons.is_empty() and not _buttons[0].disabled:
			if code in [Settings.code("left"), Settings.code("right")]:
				_buttons[0 if code == Settings.code("left") else _buttons.size() - 1].grab_focus()
			elif code == Settings.code("bag") and fresh:
				for b: Button in _buttons:
					if b.has_focus():
						b.pressed.emit()
			elif code in [KEY_LEFT, KEY_RIGHT, KEY_TAB, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				return   # the focused button's business
		get_viewport().set_input_as_handled()
	elif mouse != null and (_buttons.is_empty() or not _buttons.any(func(b: Button) -> bool: return b.get_global_rect().has_point(mouse.position))):
		get_viewport().set_input_as_handled()

# ---------- layout ----------

func _time() -> String:
	var m := (11 * 60 + 47 if _recap else 21 * 60 + 12) + int(_t / 5.0)
	return "%02d:%02d" % [(m / 60) % 24, m % 60]

func _width(text: String, fs := 8) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

func _text_size(text: String) -> Vector2:
	return ThemeDB.fallback_font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_W, 8).ceil()

func _bubble(who: String, text: String, t: String) -> Vector2:
	var s := _text_size(text)
	if who == "You":
		return Vector2(ceilf(maxf(s.x, _width(t) + 13)) + 8, s.y + 13)
	return Vector2(ceilf(maxf(s.x, _width(who) + _width(t) + 10)) + 8, s.y + 13)

# ---------- drawing ----------

func _box(on: Control, r: Rect2, col: Color, radius: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.anti_aliasing = false
	on.draw_style_box(s, r)

func _put(on: Control, x: float, y: float, text: String, col := INK, fs := 8) -> void:
	on.draw_string(ThemeDB.fallback_font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

# 16x16 pixel face from the flatmate's template colours (same as the in-game phone).
func _portrait(on: Control, at: Vector2, who: String) -> void:
	var look: Dictionary = (Templates as Script).get_script_constant_map().get("FLATMATES", {}).get(who, {})
	var h := float(absi(who.hash()) % 100) / 100.0
	var skin: Color = look.get("skin", Color(0.9, 0.72, 0.6))
	var hair: Color = look.get("hair", Color.from_hsv(h, 0.6, 0.35))
	var top: Color = look.get("top", Color.from_hsv(fposmod(h + 0.4, 1.0), 0.6, 0.7))
	var long: bool = look.get("female", who not in ["Juan", "Johannes"])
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

# Soft blob: stacked faint discs stand in for blur.
func _glow(at: Vector2, radius: float, col: Color) -> void:
	for i in 6:
		draw_circle(at, radius * (1.0 - i * 0.14), col)

func _backdrop() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.03, 0.09))
	var cols := [Color(0.95, 0.15, 0.55), Color(0.15, 0.55, 0.95), Color(0.55, 0.2, 0.9), Color(0.95, 0.6, 0.1), Color(0.1, 0.8, 0.6)]
	for i in 11:
		var x := fposmod(i * 83.0, 340.0) - 10.0 + sin(_t * 0.4 + i) * 12.0
		var y := fposmod(i * 57.0, 190.0) + cos(_t * 0.3 + i * 2.0) * 9.0
		var c: Color = cols[i % cols.size()]
		c.a = 0.04 + 0.025 * sin(_t * 2.2 + i * 1.7)
		_glow(Vector2(x, y), 20.0 + (i % 3) * 9.0, c)
	for i in 10:   # dancers
		var at := Vector2(i * 36.0 - 2.0, 212.0 + (i * 13) % 17 + sin(_t * 5.0 + i * 1.9) * 2.0)
		var dark := Color(0.02, 0.01, 0.04, 0.35)
		for k in 3:
			draw_circle(at, 9.0 + k * 1.5, dark)
			_box(self, Rect2(at.x - 14 - k, at.y + 9 - k, 28 + k * 2, 40), dark, 10)

func _draw() -> void:
	if not _recap:
		_backdrop()
	_box(self, Rect2(PHONE.position + Vector2(3, 2), PHONE.size), Color(0, 0, 0, 0.4), 13)
	_box(self, PHONE, Color(0.05, 0.05, 0.07), 13)
	_box(self, PHONE.grow(-1), Color(0.24, 0.26, 0.31), 12)
	draw_rect(Rect2(148, 3, 24, 3), Color(0.03, 0.03, 0.04))
	draw_rect(Rect2(140, 233, 40, 2), Color(0.75, 0.77, 0.8))
	var o := SCREEN.position
	var w := SCREEN.size.x
	# status bar: the battery is the loading bar
	draw_rect(Rect2(o, Vector2(w, 44)), TEAL)
	draw_rect(Rect2(o, Vector2(w, 11)), TEAL.darkened(0.35))
	_put(self, o.x + 4, o.y + 9, _time(), Color.WHITE)
	var pct := "loading %d%%" % int(_progress * 100.0) if _ready_t < 0.0 else "loaded"
	if _recap:
		pct = "7%"
	_put(self, o.x + w - 23 - _width(pct), o.y + 9, pct, Color.WHITE)
	draw_rect(Rect2(o.x + w - 19, o.y + 2, 14, 7), Color.WHITE, false, 1.0)
	draw_rect(Rect2(o.x + w - 4, o.y + 4, 2, 3), Color.WHITE)
	draw_rect(Rect2(o.x + w - 18, o.y + 3, 1.0 if _recap else 12.0 * _progress, 5), Color(0.95, 0.3, 0.25) if _recap else Color(0.45, 0.95, 0.45))
	# header
	draw_circle(o + Vector2(14, 27), 11.0, Color(0.20, 0.10, 0.35))
	draw_circle(o + Vector2(14, 28), 6.0, Color(0.75, 0.78, 0.85))
	draw_rect(Rect2(o + Vector2(14, 17), Vector2(1, 6)), Color(0.8, 0.8, 0.85))
	for i in 9:
		var lit := (int(_t * 3.0) + i) % 3 == 0
		draw_rect(Rect2(o + Vector2(10 + (i % 3) * 3, 24 + (i / 3) * 3), Vector2(2, 2)), Color(1.0, 0.45, 0.8) if lit else Color(0.45, 0.55, 0.75))
	_put(self, o.x + 29, o.y + 21, str(_data.get("name", "PARTY TONIGHT")), Color.WHITE)
	var soft := Color(0.74, 0.90, 0.90)
	var who := _typing()
	if who != "" and who != "You":
		_put(self, o.x + 29, o.y + 31, who + " is typing...", Color(0.6, 1.0, 0.65))
	else:
		_put(self, o.x + 29, o.y + 31, MEMBERS[0], soft)
		_put(self, o.x + 29, o.y + 40, MEMBERS[1], soft)
	draw_rect(Rect2(o.x, o.y + 42, w, 2), TEAL.darkened(0.5))
	draw_rect(Rect2(o.x, o.y + 42, w * _progress, 2), Color(0.45, 0.95, 0.45))
	# bottom bar
	var y := CHAT.end.y
	draw_rect(Rect2(o.x, y, w, SCREEN.end.y - y), Color(0.86, 0.84, 0.80))
	if _recap and not _buttons.is_empty():
		return
	if _ready_t >= 0.0:
		var pulse := 0.5 + 0.5 * sin(_t * 5.0)
		_box(self, Rect2(o.x + 3, y + 2, w - 6, 16), GREEN.lerp(Color(0.05, 0.42, 0.2), pulse), 7)
		var label := "PRESS ANY KEY"
		_put(self, roundf(o.x + (w - _width(label, 12)) * 0.5), y + 14, label, Color.WHITE, 12)
		return
	if waiting != "":
		_box(self, Rect2(o.x + 3, y + 3, w - 6, 14), Color(1.0, 0.86, 0.3), 7)
		var line := waiting
		while _width(line) > w - 16:
			line = line.left(-4) + "..."
		_put(self, roundf(o.x + (w - _width(line)) * 0.5), y + 13, line, INK)
		return
	_box(self, Rect2(o.x + 3, y + 3, w - 26, 14), Color.WHITE, 7)
	if who == "You":
		var full := str(_next[1])
		var part := full.left(int(full.length() * clampf((_dur - _wait - GAP) / (_dur - GAP - 0.2), 0.0, 1.0)))
		while _width(part) > w - 42:   # the field shows the end of a long line
			part = part.substr(1)
		_put(self, o.x + 9, y + 13, part + "|", INK)
	else:
		_put(self, o.x + 9, y + 13, "Message", GREY)
	var mic := Vector2(o.x + w - 11, y + 10)
	draw_circle(mic, 8.0, GREEN)
	draw_colored_polygon(PackedVector2Array([mic + Vector2(-3, -4), mic + Vector2(5, 0), mic + Vector2(-3, 4)]), Color.WHITE)

func _chip(y: float, text: String, col: Color) -> void:
	var w := _width(text) + 10
	var x := roundf((CHAT.size.x - w) * 0.5)
	_box(_list, Rect2(x, y, w, 12), col, 4)
	_put(_list, x + 5, y + 9, text, INK)

func _tick(at: Vector2) -> void:
	var blue := Color(0.15, 0.55, 0.9)
	for dx: float in [0.0, 4.0]:
		_list.draw_polyline(PackedVector2Array([at + Vector2(dx, -3), at + Vector2(dx + 2, -1), at + Vector2(dx + 6, -6)]), blue, 1.0)

func _draw_list() -> void:
	var w := CHAT.size.x
	var view := CHAT.size.y
	_list.draw_rect(Rect2(Vector2.ZERO, CHAT.size), PAPER)
	for y in range(4, int(view), 12):
		for x in range(4 + (6 if (y / 12) % 2 == 1 else 0), int(w), 12):
			_list.draw_rect(Rect2(x, y, 2, 2), PAPER.darkened(0.07))
	var f := ThemeDB.fallback_font
	var bottom := roundf(view - 3.0 + _offset + _scroll)
	var who := _typing()
	if who != "" and who != "You":
		_portrait(_list, Vector2(3, bottom - 14), who)
		_box(_list, Rect2(22, bottom - 14, 30, 14), Color.WHITE, 5)
		for i in 3:
			var hop := maxf(sin(_t * 9.0 - i * 1.1), 0.0) * 3.0
			_list.draw_rect(Rect2(29 + i * 7, bottom - 7 - hop, 3, 3), GREY)
		bottom -= 17
	for i in range(_msgs.size() - 1, -1, -1):
		var m: Dictionary = _msgs[i]
		var s: Vector2 = m.size
		if m.who == "":
			_draw_card(bottom - s.y)
			bottom -= s.y + 3
			continue
		var me: bool = m.who == "You"
		var r := Rect2(w - s.x - 4 if me else 22.0, bottom - s.y, s.x, s.y)
		bottom -= s.y + 3
		if r.position.y > view or r.end.y < 0:
			continue
		_box(_list, r, MINE if me else Color.WHITE, 4)
		if me:
			_list.draw_multiline_string(f, r.position + Vector2(4, 9), m.text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_W, 8, -1, INK)
			_put(_list, r.end.x - _width(m.t) - 14, r.end.y - 2, m.t, GREY)
			_tick(Vector2(r.end.x - 12, r.end.y - 1))
		else:
			_portrait(_list, Vector2(3, r.position.y), m.who)
			_put(_list, r.position.x + 4, r.position.y + 9, m.who, NAME_COL.get(m.who, TEAL))
			_put(_list, r.end.x - _width(m.t) - 3, r.position.y + 9, m.t, GREY)
			_list.draw_multiline_string(f, r.position + Vector2(4, 20), m.text, HORIZONTAL_ALIGNMENT_LEFT, TEXT_W, 8, -1, INK)
	if _recap:
		_chip(bottom - 15, "NEXT DAY", Color(0.86, 0.93, 0.98))
	elif _msgs.size() < KEEP:
		_chip(bottom - 15, "Juan added you", Color(1.0, 0.95, 0.75))
		_chip(bottom - 30, "TODAY", Color(0.86, 0.93, 0.98))

# Recap: the night in figures, two columns of three.
func _draw_card(y: float) -> void:
	var x := roundf((CHAT.size.x - CARD.x) * 0.5)
	_box(_list, Rect2(x, y, CARD.x, 15.0 + 13.0 * ((_card.size() + 1) / 2)), Color(1.0, 0.95, 0.75), 4)
	_put(_list, x + roundf((CARD.x - _width(_card_title)) * 0.5), y + 10, _card_title, TEAL)
	_list.draw_rect(Rect2(x + 6, y + 13, CARD.x - 12, 1), TEAL)
	for i in _card.size():
		var at := Vector2(x + 7 + (i % 2) * 90, y + 24 + (i / 2) * 13)
		var value := str(_card[i][1])
		_put(_list, at.x, at.y, str(_card[i][0]), GREY)
		_put(_list, at.x + 76 - _width(value), at.y, value)
