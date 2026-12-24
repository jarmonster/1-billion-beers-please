# Jobs HUD (module of jobs.gd): active jobs as order tickets on a rail along the top (tickets.gd), hint of the hotspot
# under the crosshair, bar shift meters below the rail on the right (set_bar), a short result message (flash) and the
# party meters bottom-left (organs.gd: boombox = fun, liver = drunk, head = danger) with "+8 fun" notes. Stress stays hidden.
# PRO: the line to stay above on the liver and the too-sober countdown.
# Bottom right: what is in the pockets (beers, cigarettes), and the kitchen key while the hand with it is out of sight.
extends Node

const Tickets := preload("res://scripts/jobs/tickets.gd")
const Meters := preload("res://scripts/jobs/organs.gd")
const Sfx := preload("res://scripts/sfx.gd")
const POINT_X := {"fun": 29.0, "drunk": 80.0, "danger": 124.0}   # middles of the meters on screen
const NOTE_T := 2.0
var jobs: Node
var layer: CanvasLayer
var _front: CanvasLayer
var tickets: Control
var hint: Label
var _keys: Label   # what C and P do with the item in hand
var _player: Node
var _meters: Control
var _bar := {}
var _msg: Label
var _msg_t := 0.0
var _party_bars: Control
var _organs: Control   # boombox, liver and head
var _point := ""
var _point_t := 0.0
var _pockets: Control
var _party: Node
var _sober: Control   # PRO: the countdown under the tickets
var _pro_told := false
var _notes: Array[Dictionary] = []   # {text, col, t}

func setup(j: Node) -> void:
	jobs = j
	layer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	tickets = Tickets.new()
	layer.add_child(tickets)
	tickets.setup(jobs)
	process_priority = 1   # after phone.gd: its toast goes under the tickets
	hint = _label(Vector2(0, 132), Vector2(320, 12))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_meters = Control.new()
	_meters.position = Vector2(208, 4)
	_meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meters.draw.connect(_draw_meters)
	layer.add_child(_meters)
	_party_bars = Control.new()
	_party_bars.position = Vector2(4, 190)
	_party_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party_bars.draw.connect(_draw_party)
	_front = CanvasLayer.new()   # before the arm that holds the phone (layer 21)
	_front.layer = 22
	add_child(_front)
	layer.visibility_changed.connect(func() -> void: _front.visible = layer.visible)   # police and the ending hide the HUD, too
	_front.add_child(_party_bars)
	_organs = Meters.new()
	_organs.position = Vector2(2, 192)
	_organs.boomed.connect(func() -> void:
		Sfx.smash(self)
		Sfx.thud(self))
	_front.add_child(_organs)
	_pockets = Control.new()
	_pockets.position = Vector2(316, 212)   # right edge; drawn leftwards, above the key hints
	_pockets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pockets.draw.connect(_draw_pockets)
	layer.add_child(_pockets)
	_msg = _label(Vector2(0, 100), Vector2(320, 12))
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_keys = _label(Vector2(142, 226), Vector2(176, 12))   # right of the head
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sober = Control.new()
	_sober.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sober.visible = false
	_sober.draw.connect(_draw_sober)
	layer.add_child(_sober)

func _label(pos: Vector2, size: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.size = size
	l.add_theme_font_size_override("font_size", 8)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.add_theme_constant_override("line_spacing", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(l)
	return l

# Bar shift panel: {"beer", "long", "max", "served", "time"}; {} hides it.
func set_bar(state: Dictionary) -> void:
	_bar = state
	_meters.queue_redraw()

func flash(text: String, secs := 5.0) -> void:
	_msg.text = text
	_msg_t = secs

func _text(at: Vector2, text: String, col := Color.WHITE, on: Control = _meters) -> void:
	var f := ThemeDB.fallback_font
	on.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color.BLACK)
	on.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)

# Small changes (sips, a served drink) only move the bar.
func _party_changed(meter: String, amount: float) -> void:
	if meter == "stress" or absf(amount) < (4.0 if meter == "drunk" else 3.0):
		return
	var good: bool = (amount > 0.0) == (meter == "fun")
	_notes.append({"text": "%+d %s" % [roundi(amount), meter], "col": Color(0.5, 1.0, 0.5) if good else Color(1.0, 0.45, 0.35), "t": NOTE_T})
	if _notes.size() > 3:
		_notes.pop_front()

func _draw_party() -> void:
	for i in _notes.size():   # float up above the meters, newest at the bottom
		var n: Dictionary = _notes[i]
		var rise: float = (NOTE_T - float(n.t)) * 5.0
		_text(Vector2(0, -3.0 + Meters.LIFT["danger"].y * _organs.apart - (_notes.size() - 1 - i) * 9.0 - rise), n.text, n.col, _party_bars)
	if _point_t > 0.0:   # a hopping arrow over the meter somebody talks about
		var at := Vector2(float(POINT_X[_point]) - _party_bars.position.x, -6.0 - 4.0 * absf(sin(_point_t * 6.0)))
		at += (Meters.LIFT[_point] as Vector2) * _organs.apart
		_party_bars.draw_colored_polygon(PackedVector2Array([at + Vector2(-9, -9), at + Vector2(9, -9), at + Vector2(0, 3)]), Color.BLACK)
		_party_bars.draw_colored_polygon(PackedVector2Array([at + Vector2(-6, -7), at + Vector2(6, -7), at + Vector2(0, 1)]), Color(1.0, 0.85, 0.2))

# Points at the "fun" / "drunk" / "danger" meter for a while (the tutorial explains them).
func point_out(meter: String, secs := 5.0) -> void:
	if POINT_X.has(meter):
		_point = meter
		_point_t = secs

func unpoint() -> void:
	_point_t = 0.0

# The boombox, liver and head.
func meters() -> Control:
	return _organs

func _draw_pockets() -> void:
	var x := 0.0
	var inv: Node = jobs.get_node_or_null("inventory")
	if inv != null:
		for row: Array in [["cig", int(inv.cigs)], ["beer", int(inv.beers)]]:
			if row[1] <= 0:
				continue
			x -= 14.0
			_text(Vector2(x, 9), "x%d" % row[1], Color.WHITE, _pockets)
			x -= 9.0
			if row[0] == "beer":
				_pockets.draw_rect(Rect2(x + 1, 3, 5, 8), Color.BLACK)
				_pockets.draw_rect(Rect2(x + 2, 4, 3, 6), Color(0.62, 0.36, 0.08))
				_pockets.draw_rect(Rect2(x + 2, 0, 3, 4), Color.BLACK)
				_pockets.draw_rect(Rect2(x + 3, 1, 1, 3), Color(0.62, 0.36, 0.08))
				_pockets.draw_rect(Rect2(x + 2, 6, 3, 2), Color(0.92, 0.88, 0.7))
			else:
				_pockets.draw_rect(Rect2(x - 1, 4, 10, 4), Color.BLACK)
				_pockets.draw_rect(Rect2(x, 5, 5, 2), Color(0.95, 0.95, 0.92))
				_pockets.draw_rect(Rect2(x + 5, 5, 3, 2), Color(0.85, 0.55, 0.2))
			x -= 4.0
	if jobs.key_at == "player" and _player != null and is_instance_valid(_player) and _player.key_hidden():
		x -= 15.0
		var gold := Color(1.0, 0.82, 0.25)
		for part: Rect2 in [Rect2(0, 2, 6, 6), Rect2(6, 4, 8, 2), Rect2(10, 6, 2, 2), Rect2(13, 6, 1, 3)]:
			_pockets.draw_rect(Rect2(part.position + Vector2(x, 0), part.size).grow(1), Color.BLACK)
		for part: Rect2 in [Rect2(0, 2, 6, 6), Rect2(6, 4, 8, 2), Rect2(10, 6, 2, 2), Rect2(13, 6, 1, 3)]:
			_pockets.draw_rect(Rect2(part.position + Vector2(x, 0), part.size), gold)
		_pockets.draw_rect(Rect2(x + 2, 4, 2, 2), Color.BLACK)

func _draw_meters() -> void:
	if _bar.is_empty():
		return
	var blink := (Time.get_ticks_msec() / 300) % 2 == 0
	var max_n: int = _bar["max"]
	var rows := [["BEER", int(_bar["beer"]), Color(1.0, 0.75, 0.2)], ["LONG DRINK", int(_bar["long"]), Color(0.4, 0.85, 1.0)]]
	for r in rows.size():
		var y := r * 10.0
		var n: int = rows[r][1]
		var red := Color(1.0, 0.2, 0.15)
		_text(Vector2(0, y + 7), rows[r][0], (red if blink else Color(0.5, 0.1, 0.1)) if n == 0 else Color.WHITE)
		for i in max_n:
			var seg := Rect2(58 + i * 6.0, y + 1, 5, 7)
			_meters.draw_rect(seg.grow(1), Color.BLACK)
			var col: Color = rows[r][2] if i < n else Color(0.18, 0.18, 0.2)
			if n == 0 and blink:
				col = red
			_meters.draw_rect(seg, col)
	var t := ceili(float(_bar["time"]))
	_text(Vector2(0, 28), "SERVED %d" % int(_bar["served"]))
	_text(Vector2(80, 28), "%d:%02d" % [t / 60, t % 60])

# PRO: under the tickets, left of the bar meters and the phone toast (x < 200); the flash message makes way.
func _place_sober() -> void:
	var phone := jobs.get_node_or_null("phone")   # its message banner hangs under the notes: the flash goes below
	var banner: float = phone.banner_end() + 2.0 if phone != null else 0.0
	_msg.position.y = maxf(100.0, banner)
	_sober.visible = _party != null and _party.drunk_needed() > 0.0 and float(_party.sober_left) >= 0.0 \
		and str(_party.lost_by) == ""
	if not _sober.visible:
		return
	var w := ceilf(ThemeDB.fallback_font.get_string_size("TOO SOBER! DRINK!", HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x) + 10.0
	_sober.size = Vector2(w, 27)
	var x := floorf(minf(160.0 - w * 0.5, 199.0 - w))
	if _organs.apart > 0.0:   # the phone is up: beside it, not under it
		x = 98.0 - w
	var under: float = tickets.bottom(x)
	_sober.position = Vector2(x, under + 3.0 if under > 0.0 else 9.0)
	_msg.position.y = maxf(maxf(100.0, banner), _sober.position.y + _sober.size.y + 1.0)
	_sober.queue_redraw()

func _draw_sober() -> void:
	var left := float(_party.sober_left)
	var last := left <= 10.0
	var beat := (Time.get_ticks_msec() / (150 if last else 300)) % 2 == 0
	var box := Rect2(Vector2.ZERO, _sober.size)
	_sober.draw_rect(box, Color(0.75, 0.04, 0.03, 0.95) if last and beat else Color(0.16, 0.02, 0.02, 0.85))
	_sober.draw_rect(box.grow(-0.5), Color.WHITE if last and beat else Color(1.0, 0.2, 0.15), false, 1.0)
	var f := ThemeDB.fallback_font
	var w := box.size.x
	_sober.draw_string_outline(f, Vector2(0, 10), "TOO SOBER! DRINK!", HORIZONTAL_ALIGNMENT_CENTER, w, 8, 3, Color.BLACK)
	_sober.draw_string(f, Vector2(0, 10), "TOO SOBER! DRINK!", HORIZONTAL_ALIGNMENT_CENTER, w, 8, Color(1.0, 0.85, 0.3))
	var px := (18 if beat else 14) if last else 14
	var n := str(ceili(left))
	_sober.draw_string_outline(f, Vector2(0, 24), n, HORIZONTAL_ALIGNMENT_CENTER, w, px, 4, Color.BLACK)
	_sober.draw_string(f, Vector2(0, 24), n, HORIZONTAL_ALIGNMENT_CENTER, w, px, Color.WHITE)

# Long key names do not fit beside the head: break between hints, growing upwards, the pockets above.
func _wrap_keys() -> void:
	var lines: Array[String] = [""]
	for part in _keys.text.split("   "):
		var more := part if lines[-1] == "" else lines[-1] + "   " + part
		if lines[-1] != "" and ThemeDB.fallback_font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > _keys.size.x:
			lines.append(part)
		else:
			lines[-1] = more
	_keys.text = "\n".join(lines)
	var up := 11.0 * (lines.size() - 1)
	_keys.position.y = 226.0 - up
	_pockets.position.y = 212.0 - up

# The bar shift meters (top right) hang below whatever tickets are there.
func _place_top() -> void:
	var under: float = tickets.bottom(204.0)
	_meters.position.y = under + 6.0 if under > 0.0 else 4.0

func _process(dt: float) -> void:
	layer.visible = not jobs.busy
	_place_top()
	if not _bar.is_empty():
		_meters.queue_redraw()
	if _party == null or not is_instance_valid(_party):
		_party = get_tree().get_first_node_in_group("party")
		if _party != null:
			_party.changed.connect(_party_changed)
	if not _pro_told and not jobs.busy and _party != null and _party.drunk_needed() > 0.0 and bool(_party.get("_pro_on")):
		_pro_told = true
		flash("PRO: stay above the line or the party is over", 6.0)
	_place_sober()
	if _party != null and not jobs.busy:   # busy: the head waits, so the explosion is seen
		_organs.tick(_party, dt)
		_organs.apart = smoothstep(0.0, 1.0, _player.phone_k()) if _player != null and is_instance_valid(_player) and _player.has_method("phone_k") else 0.0
		_point_t = maxf(_point_t - dt, 0.0)
	for n: Dictionary in _notes.duplicate():
		n.t -= dt
		if n.t <= 0.0:
			_notes.erase(n)
	_party_bars.queue_redraw()
	_pockets.queue_redraw()
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg.text = ""
	hint.text = ""
	if jobs.busy:
		return
	if _player == null or not is_instance_valid(_player):
		_player = Net.who()
		return
	var it := ""
	if _player.held != null and is_instance_valid(_player.held):
		it = str(_player.held.get_meta("item", ""))
	var smoke: bool = _player.cig != null
	var inv: Node = jobs.get_node_or_null("inventory")
	match it:
		"beer", "long":
			var full := int(_player.held.get_meta("sips", 1)) > 0
			_keys.text = ("{sip} drink" if full else "Empty") + ("   {smoke} smoke" if smoke else "") + "   {drop} put down"
		"crate_beer", "crate_long":
			_keys.text = "{drop} get rid of it"
		_:
			_keys.text = "{sip} smoke   {drop} drop" if smoke else ""
	var does: String = inv.action() if not jobs.locked and inv != null else ""
	if does != "":
		_keys.text += ("   " if _keys.text != "" else "") + "{bag} " + does
	_keys.text = Settings.fill(_keys.text)
	_wrap_keys()
	var cam := _player.get("cam") as Camera3D
	if cam == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var n: Node = _player.aimed()
	if n != null:
		hint.text = str(n.get("hint")) if n.get("hint") != null else ""
