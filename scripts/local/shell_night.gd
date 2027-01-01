# The shell during the night, all 2D: the players' pictures with their colour and name (meters and clock are in each picture, as in single
# player), one big picture for shared moments, a note where a phone is missing and the "End the night?" question.
# 2 players side by side, 3 two above and one below in the middle, 4 in a 2x2: these are half the window wide.
extends Control

const Look = preload("res://scripts/local/shell_look.gd")
const PadServer = preload("res://scripts/local/pad_server.gd")
const Tape = preload("res://scripts/menu/tape.gd")
const Film = preload("res://scripts/local/house_film.gd")
const FADE := 0.35
const NAME := 0.6          # size of the name tapes
const TALLEST := 1.3       # height / width of a picture
const WIDEST := 2.0        # width / height
const BG := Color(0.055, 0.035, 0.08)

var shell: Node
var dirty := true          # a new picture came
var _font: Font
var _ui := Control.new()   # the name tapes, in 240-high units
var _over := Control.new() # above them: missing phones and the question
var _names: Array[Tape] = []
var _ask: Array[Tape] = []
var _k := 1.0              # 0 split .. 1 one big picture
var _film: Film            # while the copies load
var _sig := []

func setup(s: Node) -> void:
	shell = s
	_font = Look.marker()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for c: Control in [_ui, _over]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(c)
	_film = Film.new(_font, shell.film)
	add_child(_film)
	move_child(_over, -1)
	_over.draw.connect(_draw_over)
	for i: int in shell.places:
		_names.append(Look.tape(_ui, _font, 11))
		_names[i].hot = false
	_ask = [Look.tape(_over, _font, 18, Vector2.ZERO, "END THE NIGHT?"), Look.tape(_over, _font, 11, Vector2.ZERO, "Enter: yes     Esc: play on")]
	_ask[0].hot = true

# Player 1 sees what everybody should see (pane.gd shared()).
func _shared() -> bool:
	return shell.copies.has(1) and shell.copies[1].state.get("shared", true)

func _process(dt: float) -> void:
	if is_instance_valid(_film):
		var c: RefCounted = shell.copies.get(1)
		_film.ready_now = c != null and c.tex != null and bool(c.state.get("up", false))
	var to := 1.0 if _shared() else 0.0
	if _k != to:
		_k = move_toward(_k, to, dt / FADE)
		dirty = true
	var sig := [size, shell.asking, _gone(), range(1, shell.places + 1).map(_reading)]
	if sig != _sig:
		_sig = sig
		dirty = true
	if not dirty:
		return
	dirty = false
	_place_tapes()
	queue_redraw()
	_over.queue_redraw()

func _reading(i: int) -> bool:   # their phone or pockets are open: they lie where the name tape is
	return shell.copies.has(i) and shell.copies[i].state.get("layout", "") == "list"

func _gone() -> Array:
	var out := []
	for i in range(1, shell.places + 1):
		var p: Dictionary = shell.pads.phones.get(i, {})
		if p.is_empty() or p.ws == null:
			out.append(i)
	return out

# How large a pane's picture has to be to fill its place: 320 wide and taller, or 240 high and wider.
func room() -> Vector2i:
	if size.x < 1.0:
		return Vector2i(320, 240)
	var r := _pictures()[0]
	if shell.places > 2:
		return Vector2i(clampi(roundi(120.0 * r.size.x / r.size.y) * 2, 320, int(240 * WIDEST)), 240)
	return Vector2i(320, clampi(roundi(160.0 * r.size.y / r.size.x) * 2, 240, int(320 * TALLEST)))

# Where each player's picture goes when split.
func _pictures() -> Array[Rect2]:
	var n: int = shell.places
	var u := size.y / 240.0
	var gap := 3.0 * u
	var out: Array[Rect2] = []
	if n <= 2:
		var h := size.y - gap * 2.0
		var w := minf((size.x - gap * 3.0) * 0.5, h * 4.0 / 3.0)
		h = minf(h, w * TALLEST)
		for i in n:
			out.append(Rect2(size.x * 0.5 + (gap * 0.5 if i == 1 else -gap * 0.5 - w), (size.y - h) * 0.5, w, h))
		return out
	var s4 := (size - Vector2(gap, gap) * 3.0) * 0.5
	s4.x = minf(s4.x, s4.y * WIDEST)
	s4.y = minf(s4.y, s4.x * 0.75)
	var at := Vector2(size.x * 0.5 - s4.x - gap * 0.5, (size.y - s4.y * 2.0 - gap) * 0.5)
	for i in n:
		var cell := Rect2(at + Vector2(i % 2, i / 2) * (s4 + Vector2(gap, gap)), s4)
		if n == 3 and i == 2:
			cell.position.x = (size.x - s4.x) * 0.5
		out.append(cell)
	return out

func _big() -> Rect2:
	var k := minf(size.x / 320.0, size.y / 240.0)
	return Rect2((size - Vector2(320, 240) * k) * 0.5, Vector2(320, 240) * k)

func _name(i: int) -> String:
	return str(shell.night_names.get(i, "Player %d" % i))

func _place_tapes() -> void:
	var u := size.y / 240.0
	var small: float = NAME if shell.places <= 2 else NAME * 0.75   # three and four: smaller pictures
	_ui.scale = Vector2(u, u) * small
	_over.scale = Vector2.ONE
	_ui.modulate.a = 1.0 - _k
	var at := _pictures()
	for i: int in shell.places:
		var r := at[i]
		_names[i].text = _name(i + 1)
		_names[i].visible = not _reading(i + 1)
		var foot := Vector2(r.end.x, r.end.y - minf(r.size.x / 320.0, r.size.y / 240.0) * 53.0) / (u * small)   # right, above the clock: the tickets need the whole top
		Look.move(_names[i], foot - Vector2(_names[i].rect().size.x * 0.5 + 3.0, 0))
	for i in 2:
		_ask[i].visible = shell.asking
		_ask[i].scale = Vector2(u, u)
		Look.move(_ask[i], Vector2(size.x * 0.5 / u, 108.0 + i * 24.0))

# ---------- the pictures ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	if _k < 1.0:
		var at := _pictures()
		var u := size.y / 240.0
		for i: int in shell.places:
			var col := Color(PadServer.COLORS[i])
			draw_rect(at[i].grow((2.0 if shell.places <= 2 else 1.5) * u), col)
			_picture(i + 1, at[i])
	if _k > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.01, 0.03, _k))
		_picture(1, _big(), _k)

func _picture(i: int, r: Rect2, a := 1.0) -> void:
	var c: RefCounted = shell.copies.get(i)
	if c != null and c.tex != null:
		var s: Vector2 = c.tex.get_size()
		if shell.places > 2 and s.y > 240.0 and a >= 1.0:   # an open WG board (pane.gd): all of it, a bit narrower
			var w := r.size.y * s.x / s.y
			draw_rect(r, BG)
			draw_texture_rect(c.tex, Rect2(r.position.x + (r.size.x - w) * 0.5, r.position.y, w, r.size.y), false)
			return
		var k := maxf(r.size.x / s.x, r.size.y / s.y)   # for a moment it may still have the other height: cut, never stretched
		var part := r.size / k
		draw_texture_rect_region(c.tex, r, Rect2((s - part) * 0.5, part), Color(1, 1, 1, a))

# ---------- missing phones, the question ----------

func _draw_over() -> void:
	var at := _pictures()
	var gone := _gone()
	var big := _big()
	for k in gone.size():
		var i: int = gone[k]
		var r := at[i - 1]
		if _k > 0.5:   # one picture for all: the notes side by side at its foot
			r = Rect2(big.position.x + big.size.x * k / gone.size(), big.position.y, big.size.x / gone.size(), big.size.y)
		var h := clampf(r.size.x * 0.17, 40.0, size.y * 0.16)
		var w := minf(r.size.x - 8.0, h * 3.8)
		var box := Rect2(r.get_center().x - w * 0.5, r.end.y - h - 6.0, w, h)
		_over.draw_rect(box.grow(2.0), Color(PadServer.COLORS[i - 1]))
		_over.draw_rect(box, Color(0.05, 0.03, 0.07, 0.94))
		var text_w := w - (h if not shell.qr.is_empty() else 0.0)
		var lines := ["%s's phone is gone" % _name(i), "scan to come back"]
		for n in 2:
			var px := int(h * (0.26 if n == 0 else 0.2))
			while px > 6 and Look.width(_font, lines[n], px) > text_w - 8.0:
				px -= 1
			Look.say(_over, _font, Vector2(box.position.x + text_w * 0.5, box.position.y + h * (0.43 if n == 0 else 0.76)), lines[n], px,
				Color(PadServer.COLORS[i - 1]) if n == 0 else Color.WHITE)
		if not shell.qr.is_empty():
			_over.draw_texture_rect(shell.qr[0][1], Rect2(box.end - Vector2(h, h), Vector2(h, h)), false)
	if shell.asking:
		_over.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
