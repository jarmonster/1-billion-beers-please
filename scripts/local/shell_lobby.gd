# The shell's lobby: the house's front door at night (doorstep.gd, drawn 240 px high in its own viewport) with the players walking
# up to it, and a doorbell panel with the QR code and the name plates; drawn in 320x240-like units (the window is `wide` x 240).
# All ready: the door swings open. H or no network: the help page. The whole thing is freed before the night starts.
extends Control

const Doorstep = preload("res://scripts/local/doorstep.gd")
const Look = preload("res://scripts/local/shell_look.gd")
const Looks = preload("res://scripts/net/looks.gd")
const PadServer = preload("res://scripts/local/pad_server.gd")
const Tape = preload("res://scripts/menu/tape.gd")
const LEVELS := ["BABY", "NORMAL", "PRO", "QUICK LOBBY"]
const SIDE := 104.0        # the QR code
const PANEL := 134.0       # the doorbell panel's width
const INK := Color(0.1, 0.07, 0.09)

var shell: Node
var help := false          # H
var _font: Font
var _view := SubViewport.new()
var _set := Doorstep.new()
var _bg := TextureRect.new()
var _ui := Control.new()
var _title: Tape
var _note: Tape
var _levels: Array[Tape] = []
var _acts: Tape              # three acts or just the party (the boss's phone picks)
var _tags: Array[Tape] = []
var _wide := 320.0
var _xs: Array[float] = []   # picture x of each place
var _shown: Array = []        # the places at the door: who is there, and one ring for the next one (nobody there: two rings)
var _gap := 126.0             # between two of them
var _was_ready := {}

func setup(s: Node) -> void:
	shell = s
	_font = Look.marker()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.size = Vector2i(384, 240)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_view.add_child(_set)
	_bg.texture = _view.get_texture()
	_bg.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.mouse_filter = MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_bg)
	_ui.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	_title = Look.tape(_ui, _font, 15, Vector2.ZERO, "ONE SCREEN")
	_note = Look.tape(_ui, _font, 9)
	for text: String in LEVELS:
		_levels.append(Look.tape(_ui, _font, 8, Vector2.ZERO, text))
	_acts = Look.tape(_ui, _font, 9)
	for i: int in shell.PLACES:
		_tags.append(Look.tape(_ui, _font, 8))
		_xs.append(0.0)

func _process(_dt: float) -> void:
	var u := size.y / 240.0
	if u <= 0.0:
		return
	_wide = size.x / u
	_ui.scale = Vector2(u, u)
	var want := Vector2i(roundi(_wide), 240)
	if _view.size != want:
		_view.size = want
	var paging: bool = help or shell.qr.is_empty()
	_bg.modulate = Color(0.25, 0.22, 0.3) if paging else Color.WHITE
	var free := _free()
	var there: Array = shell.pads.here()
	_shown = there.duplicate()
	var most: int = 2 if there.is_empty() else mini(there.size() + 1, shell.PLACES)
	while _shown.size() < most:
		_shown.append(shell.pads.next_free(_shown))
	_shown.sort()
	_gap = minf(126.0, (free - 64.0) / maxi(1, _shown.size() - 1))
	_set.frame(float(want.x), free * 0.5)
	for i in range(1, shell.PLACES + 1):
		var k := _shown.find(i)
		if k >= 0:
			_xs[i - 1] = free * 0.5 + (k - (_shown.size() - 1) * 0.5) * _gap
		var p: Dictionary = shell.pads.phones.get(i, {})
		var on := there.has(i)
		var is_in: bool = on and shell.ready_.get(i, false)
		_set.set_player(i, posmod(int(p.look), Looks.COUNT) if on else -1, _set.z_at(_xs[i - 1], float(want.x)), Color(PadServer.COLORS[i - 1]))
		if is_in and not _was_ready.get(i, false):
			_set.cheer(i)
		_was_ready[i] = is_in
		var t := _tags[i - 1]
		t.visible = on and not paging
		t.text = "READY" if is_in else "not ready"
		t.hot = is_in
		Look.move(t, Vector2(_xs[i - 1], 72))
	var all_in: bool = shell.all_ready()
	_set.open(all_in)
	_title.visible = not paging
	Look.move(_title, Vector2(62, 15))
	var line := "The party is waiting inside"
	if all_in:
		line = "%s: press START on your phone" % _name(shell.pads.boss())
	elif there.size() > 1:
		line = "Press READY on your phone"
	elif there.size() == 1:
		line = "%s is at the door" % _name(there[0])
	_note.text = shell.note if shell.note != "" else line
	_note.hot = shell.note != "" or all_in
	_note.visible = not paging
	while _note.px > 6 and Look.width(_font, _note.text, _note.px) > free - 24.0:
		_note.px -= 1
	Look.move(_note, Vector2(free * 0.5, 36))
	for i in _levels.size():
		var t := _levels[i]
		t.visible = not paging
		t.hot = i == shell.level
		var px := 9 if t.hot else 8
		if t.px != px:
			t.px = px
			t.queue_redraw()
		Look.move(t, Vector2(_wide - PANEL - 4.0 + [27.0, 67.0, 108.0, 67.0][i], 199 if i < 3 else 212))
	_acts.visible = not paging and shell.level < 2   # PRO and the quick lobby have no acts
	_acts.text = "THREE ACTS" if Settings.acts else "JUST THE PARTY"
	Look.move(_acts, Vector2(free * 0.5, 221))
	_ui.queue_redraw()

func _free() -> float:     # the picture's width left of the panel
	return _wide - PANEL - 8.0

func _name(i: int) -> String:
	var called: String = shell.pads.phones[i].name
	return called if called != "" else "Player %d" % i

func _draw_ui() -> void:
	var paging: bool = help or shell.qr.is_empty()
	_ui.draw_rect(Rect2(0, 229, _wide, 11), Color(0.03, 0.015, 0.04, 0.85))
	var keys := "H: phones cannot connect?     Esc: back to the menu"
	if help and not shell.qr.is_empty():
		keys = "H: back to the code     Esc: back to the menu"
	Look.say(_ui, _font, Vector2(_wide * 0.5, 237.5), keys, 8, Color(1.0, 0.95, 0.85))
	if paging:
		_draw_help()
		return
	var room := minf(80.0, _gap - 3.0)
	for i: int in _shown:
		var x := _xs[i - 1]
		var col := Color(PadServer.COLORS[i - 1])
		if not shell.pads.here().has(i):
			var foot := _set.ground_at(_set.z_at(x, float(_view.size.x))).y
			for k in 12:   # a dashed ring on the step
				var ring := PackedVector2Array()
				for j in 4:
					var a := (k + j / 5.0) * TAU / 12.0
					ring.append(Vector2(x + cos(a) * minf(23.0, room * 0.5), foot - 2.0 + sin(a) * 7.0))
				_ui.draw_polyline(ring, col, 1.5)
			Look.say(_ui, _font, Vector2(x, 191), "?", 32, col)
			_fit(Vector2(x, 207), "scan to join", 8, room + 6.0)
		else:
			_fit(Vector2(x, 61), _name(i), 13, room, col)
	_draw_panel()

# The doorbell panel: brushed metal, screws, the code, the name plates and the difficulty under it.
func _draw_panel() -> void:
	var r := Rect2(roundf(_wide - PANEL - 4.0), 4, PANEL, 224)
	var mid := r.position.x + PANEL * 0.5
	_box(Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0, 0, 0.55))
	_box(r.grow(1.5), Color(0.23, 0.22, 0.21))
	var light := r.position.x + PANEL * 0.45
	for half: Array in [[r.position.x, light, Color(0.54, 0.53, 0.51), Color(0.79, 0.77, 0.74)], [light, r.end.x, Color(0.79, 0.77, 0.74), Color(0.52, 0.51, 0.5)]]:
		_ui.draw_polygon(PackedVector2Array([Vector2(half[0], r.position.y), Vector2(half[1], r.position.y), Vector2(half[1], r.end.y), Vector2(half[0], r.end.y)]),
			PackedColorArray([half[2], half[3], half[3], half[2]]))
	for at: Vector2 in [r.position + Vector2(5, 5), Vector2(r.end.x - 5, r.position.y + 5), Vector2(r.position.x + 5, r.end.y - 5), r.end - Vector2(5, 5)]:
		_ui.draw_circle(at, 2.0, Color(0.29, 0.28, 0.27))
	_write(Vector2(mid, 17), "RING WITH YOUR PHONE", 10)
	var code := Rect2(roundf(mid - SIDE * 0.5), 26, SIDE, SIDE)
	_box(code.grow(6), Color(0.16, 0.15, 0.14))
	_box(code.grow(4), Color.WHITE)
	_ui.draw_texture_rect(shell.qr[0][1], code, false)
	var two: bool = shell.qr.size() > 1
	_write(Vector2(mid, 144 if two else 146), str(shell.qr[0][0]), 10)
	var y := 152.0 if two else 155.0
	if two:
		_write(Vector2(mid, y), "or " + str(shell.qr[1][0]), 7)
		y += 8.5
	_write(Vector2(mid, y), "Same Wi-Fi as this Mac", 7 if two else 8, Color(0.23, 0.2, 0.18))
	for i in range(1, shell.PLACES + 1):   # two by two
		_draw_plate(Rect2(r.position.x + 5 + ((i - 1) % 2) * 63.0, 160 + ((i - 1) / 2) * 15.5, 61.0, 13.5), i)
	var boss: int = shell.pads.boss()
	_write(Vector2(mid, 225.5), "%s picks and starts" % (_name(boss) if boss > 0 else "Player 1"), 7)

func _draw_plate(r: Rect2, i: int) -> void:
	var on: bool = shell.pads.here().has(i)
	var col := Color(PadServer.COLORS[i - 1])
	_box(r.grow(1), Color(0.18, 0.17, 0.16))
	_box(r, Color(0.98, 0.96, 0.9) if on else Color(0.34, 0.32, 0.3))
	var lamp := r.position + Vector2(6, r.size.y * 0.5)
	if on:
		_ui.draw_circle(lamp, 5.0, Color(col, 0.35))
	_ui.draw_circle(lamp, 3.8, Color(0.18, 0.17, 0.16))
	_ui.draw_circle(lamp, 2.8, col if on else col.darkened(0.25))
	var px := 8
	var text := _name(i) if on else "Player %d" % i
	while px > 5 and Look.width(_font, text, px) > r.size.x - 13.0:
		px -= 1
	_ui.draw_string(_font, Vector2(r.position.x + 11.5, r.position.y + r.size.y * 0.5 + px * 0.4).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px,
		INK if on else Color(0.91, 0.89, 0.82))

func _box(r: Rect2, col: Color) -> void:
	_ui.draw_rect(r, col)

# Dark writing on the metal: no outline, centred on at.x.
func _write(at: Vector2, text: String, px: int, col := INK) -> void:
	while px > 5 and Look.width(_font, text, px) > PANEL - 8.0:
		px -= 1
	_ui.draw_string(_font, (at - Vector2(Look.width(_font, text, px) * 0.5, 0)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

func _fit(at: Vector2, text: String, px: int, most: float, col := Color.WHITE) -> void:
	while px > 6 and Look.width(_font, text, px) > most:
		px -= 1
	Look.say(_ui, _font, at, text, px, col)

func _draw_help() -> void:
	var mid := _wide * 0.5
	var none: bool = shell.qr.is_empty()
	Look.say(_ui, _font, Vector2(mid, 46), "NO NETWORK" if none else "PHONES CANNOT CONNECT?", 17, Tape.YELLOW)
	Look.say(_ui, _font, Vector2(mid, 68), "Use one player's phone as the Wi-Fi:", 11)
	var lines := ["1.  Open the hotspot on that phone.",
		"2.  This Mac and the other phones join its Wi-Fi.",
		"3.  Scan the code. No internet is needed."]
	for i in lines.size():
		Look.say(_ui, _font, Vector2(mid, 92 + i * 18), lines[i], 12)
	Look.say(_ui, _font, Vector2(mid, 154), "iPhone hotspot: mobile data has to stay on.", 10, Color(1.0, 0.75, 0.5))
	Look.say(_ui, _font, Vector2(mid, 170), "University and guest Wi-Fi often do not work.", 10, Color(1.0, 0.75, 0.5))
	Look.say(_ui, _font, Vector2(mid, 196), "Waiting for a network..." if none else "Then press H and scan.", 10, Color(0.8, 0.8, 0.9))
