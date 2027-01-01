# Jobs HUD (module of jobs.gd): active jobs as order tickets on a rail along the top (tickets.gd), hint of the hotspot
# under the crosshair, the bar shift's numbers on its ticket (set_bar), a short result message (flash) and the
# party meters bottom-left (organs.gd: boombox = fun, liver = drunk, head = danger) with "+8 fun" notes. Stress stays hidden.
# PRO: the line to stay above on the liver and the too-sober countdown.
# Bottom right: what is in the pockets (beers, cigarettes), and the kitchen key while the hand with it is out of sight.
extends Node

const Tickets := preload("res://scripts/jobs/tickets.gd")
const Meters := preload("res://scripts/jobs/organs.gd")
const Sfx := preload("res://scripts/sfx.gd")
const POINT_X := {"fun": 29.0, "drunk": 80.0, "danger": 124.0}   # middles of the meters on screen
const NOTE_T := 2.0
const NET := ["set_bar", "point_out", "unpoint", "net_on", "job_over"]   # co-op: what the host may call on a client's HUD
const GAME_JOB := {"beer_pong": "beer_pong", "rage_cage": "rage_cage", "unclog": "unclog", "door_check": "door_shift"}   # minigame -> job
var _on_t := 0.0
var _on_sent: Array = []   # host: what the clients were told about who is on which job
var jobs: Node
var layer: CanvasLayer
var _front: CanvasLayer
var tickets: Control
var hint: Label
var _keys: Label   # what C and P do with the item in hand
var _player: Node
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
var _floating := false   # _party_bars has something drawn on it
var _carried: Array = []   # what _pockets was drawn from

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
		if not Settings.own_sound_only():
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
	if Net.running:
		_coop()

# Co-op: who left, what failed (the tickets of a client only learn that a job is gone), and the host is gone.
func _coop() -> void:
	var lost := func() -> void:   # a running game would stay on top of the main menu
		load("res://scripts/menu/together.gd").note = "The host has left"   # the menu says so (ending.gd, loader.gd do the same)
		if jobs.current != null:
			jobs.current.end(false)
	var left := func(_id: int, n: String) -> void: flash("%s left the night" % n, 3.0)
	var over := func(id: String, ok: bool) -> void:
		if not ok:
			Net.tell(null, "hud", "job_over", [id])
	Net.host_lost.connect(lost)
	Net.friend_left.connect(left)
	jobs.completed.connect(over)
	tree_exiting.connect(func() -> void:
		Net.host_lost.disconnect(lost)
		Net.friend_left.disconnect(left))

# client: job `id` failed.
func job_over(id: String) -> void:
	tickets._completed(id, false)

# client: the players on each job ({id: [peer ids]}), and is the bar shift the mandatory one.
func net_on(on: Dictionary, duty: bool) -> void:
	tickets.set_on(on, duty)

# host: the jobs player p is busy with, as far as their hands, game and place tell.
func _jobs_of(p: Node) -> Array:
	var out := []
	var s: RefCounted = Net.state(p)
	var m: Dictionary = jobs.modules
	if s.current != null and is_instance_valid(s.current):
		out.append(GAME_JOB.get(str(s.current.get("id")), ""))
	var held: Node = p.held if p.held != null and is_instance_valid(p.held) else null
	var item := str(held.get_meta("item", "")) if held != null else ""
	if item.begins_with("trash_bag"):
		out.append("puke")
	elif item.begins_with("crate_"):
		out.append("restock_bar")
		if m.has("fridge") and bool(Net.as_player(p, m.fridge._carrying)):
			out.append("fridge")
	for id: String in ["dj_overheat", "room5_overheat"]:
		if m.has(id) and held != null:
			var st: Variant = m[id].get("_st")
			if (held == m[id].get("_fresh") and str(m[id].get("_fresh_id")) == id) or (st is Dictionary and st.has(id) and held == st[id].get("node")):
				out.append(id)
	if m.has("bar_shift") and bool(m.bar_shift.get("_on")) and m.bar_shift.get("_worker") == p and str(m.bar_shift.get("_mode")) != "takeover":
		out.append("bar_shift")
	for id: String in ["duo_bar", "brawl", "dance"]:
		var who: Variant = m[id].get("_crew" if id == "duo_bar" else "_who") if m.has(id) else null
		if who is Array and p in who:
			out.append(id)
	if s.locked and m.has("door_shift") and bool(m.door_shift.get("running")):
		out.append("door_shift")
	var drag: Variant = m.fresh_air.get("_drag") if m.has("fresh_air") else null
	if drag != null and is_instance_valid(drag) and drag.get("p") == p:
		out.append("fresh_air")
	return out

func _tell_on(dt: float) -> void:
	_on_t -= dt
	if _on_t > 0.0 or not Net.going:
		return
	_on_t = 0.4
	var on := {}
	for p: Node in Net.players():
		for id: String in _jobs_of(p):
			if jobs.active.has(id):
				if not on.has(id):
					on[id] = []
				if not Net.id_of(p) in on[id]:
					on[id].append(Net.id_of(p))
	var duty: bool = jobs.modules.has("bar_shift") and jobs.modules.bar_shift.on_duty()
	var now := [on, duty, Net.count()]
	if now != _on_sent:
		_on_sent = now
		tickets.set_on(on, duty)
		Net.tell(null, "hud", "net_on", [on, duty])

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

# Bar shift: {"job", "beer", "long", "max", "served", "time", ("tips", "streak")} onto that job's ticket; {} takes it off.
func set_bar(state: Dictionary) -> void:
	tickets.set_bar(state)

func flash(text: String, secs := 5.0) -> void:
	_msg.text = text
	var tutorial := Settings.practice and Settings.act == 0 and not Settings.quick
	_msg_t = secs if tutorial else maxf(minf(secs, 1.5), secs * 0.6)   # shorter: it is in the way

func _text(at: Vector2, text: String, col: Color, on: Control) -> void:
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

# PRO: under the tickets, left of the phone toast (x < 200); the flash message makes way.
func _place_sober() -> void:
	var phone := jobs.get_node_or_null("phone")   # its message banner hangs under the notes: the flash goes below
	var banner: float = phone.banner_end() + 2.0 if phone != null else 0.0
	var mid := 100.0 + Settings.drop(20, 50)   # over the crosshair, in the middle of a tall picture too
	_msg.position.y = maxf(mid, banner)
	_sober.visible = _party != null and _party.drunk_needed() > 0.0 and float(_party.sober_left) >= 0.0 \
		and str(_party.lost_by) == ""
	if not _sober.visible:
		return
	var w := ceilf(ThemeDB.fallback_font.get_string_size("TOO SOBER! DRINK!", HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x) + 10.0
	_sober.size = Vector2(w, 36 if Net.count() > 1 else 27)
	var x := floorf(minf(160.0 - w * 0.5, 199.0 - w))
	if _organs.apart > 0.0:   # the phone is up: beside it, not under it
		x = 98.0 - w
	var under: float = tickets.bottom(x - tickets.position.x)
	_sober.position = Vector2(x, under + 3.0 if under > 0.0 else 9.0)
	_msg.position.y = maxf(maxf(mid, banner), _sober.position.y + _sober.size.y + 1.0)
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
	if Net.count() > 1:   # one countdown for all: what everybody has had together
		var team := "TOGETHER %d/%d" % [floori(_party.team_drunk()), roundi(_party.drunk_needed())]
		_sober.draw_string_outline(f, Vector2(0, 33), team, HORIZONTAL_ALIGNMENT_CENTER, w, 8, 3, Color.BLACK)
		_sober.draw_string(f, Vector2(0, 33), team, HORIZONTAL_ALIGNMENT_CENTER, w, 8, Color.WHITE)

# Long key names do not fit beside the head: break between hints, growing upwards, the pockets above.
# The label gets its text once, so it is only shaped again when the words change.
func _wrap_keys(text: String) -> void:
	var lines: Array[String] = [""]
	for part in text.split("   "):
		var more := part if lines[-1] == "" else lines[-1] + "   " + part
		if lines[-1] != "" and ThemeDB.fallback_font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > _keys.size.x:
			lines.append(part)
		else:
			lines[-1] = more
	_keys.text = "\n".join(lines)
	var up := 11.0 * (lines.size() - 1)
	var low := Settings.drop(20, 22)   # the bottom of a tall picture
	_keys.position.y = 226.0 - up + low
	_pockets.position = Vector2(Settings.picture(20).end.x - 4.0, 212.0 - up + low)

func _process(dt: float) -> void:
	layer.visible = not jobs.busy
	if _party == null or not is_instance_valid(_party):
		_party = get_tree().get_first_node_in_group("party")
		if _party != null:
			_party.changed.connect(_party_changed)
	if Net.running and not Net.client():
		_tell_on(dt)
	if not _pro_told and not jobs.busy and _party != null and _party.drunk_needed() > 0.0 and (bool(_party.get("_pro_on")) or (Net.client() and float(_party.sober_left) >= 0.0)):
		_pro_told = true
		flash("PRO: stay above %d together or the party is over" % roundi(_party.drunk_needed()) if Net.count() > 1 else "PRO: stay above the line or the party is over", 6.0)
	_place_sober()
	if _party != null and not jobs.busy:   # busy: the head waits, so the explosion is seen
		_organs.tick(_party, dt)
		_organs.apart = smoothstep(0.0, 1.0, _player.phone_k()) if _player != null and is_instance_valid(_player) and _player.has_method("phone_k") else 0.0
		_point_t = maxf(_point_t - dt, 0.0)
	for n: Dictionary in _notes.duplicate():
		n.t -= dt
		if n.t <= 0.0:
			_notes.erase(n)
	var floating := not _notes.is_empty() or _point_t > 0.0
	if floating or _floating:   # once more when the last one is gone
		_party_bars.queue_redraw()
	_floating = floating
	var inv: Node = jobs.get_node_or_null("inventory")
	var carried: Array = [int(inv.cigs), int(inv.beers)] if inv != null else []
	carried.append(jobs.key_at == "player" and _player != null and is_instance_valid(_player) and _player.key_hidden())
	if carried != _carried:
		_carried = carried
		_pockets.queue_redraw()
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg.text = ""
	hint.position.y = 132.0 + Settings.drop(20, 50)
	if jobs.busy:
		hint.text = ""
		return
	if _player == null or not is_instance_valid(_player):
		_player = Net.local()
		hint.text = ""
		return
	var it := ""
	if _player.held != null and is_instance_valid(_player.held):
		it = str(_player.held.get_meta("item", ""))
	var smoke: bool = _player.cig != null
	if Settings.pane:
		_phone_hints(it, smoke)
		return
	var keys := ""
	match it:
		"beer", "long":
			var full := int(_player.held.get_meta("sips", 1)) > 0
			keys = ("{sip} drink" if full else "Empty") + ("   {smoke} smoke" if smoke else "") + "   {drop} put down"
		"crate_beer", "crate_long":
			keys = "{drop} get rid of it"
		_:
			keys = "{sip} smoke   {drop} drop" if smoke else ""
	var does: String = inv.action() if not jobs.locked and inv != null else ""
	if does != "":
		keys += ("   " if keys != "" else "") + "{bag} " + does
	_wrap_keys(Settings.fill(keys))
	var cam := _player.get("cam") as Camera3D
	if cam == null or Settings.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		hint.text = ""
		return
	var n: Node = _player.aimed()
	hint.text = str(n.get("hint")) if n != null and n.get("hint") != null else ""

# Local co-op: what a tap and a swipe down do right now (player.gd tap_consumes(), inventory.gd swipe_down()).
func _phone_hints(it: String, smoke: bool) -> void:
	var drinks: bool = _player.tap_consumes()
	var out: Array[String] = []
	if not _player.pinned:
		if drinks:
			out.append("Tap or hold: smoke" if it == "" else "Tap or hold: drink")
		elif it in ["beer", "long"] and int(_player.held.get_meta("sips", 1)) <= 0:
			out.append("Empty")
		if it.begins_with("crate_"):
			out.append("Swipe down: get rid of it")
		elif it in ["beer", "long"] and int(_player.held.get_meta("sips", 1)) <= 0:
			out.append("Swipe down: put down")
		elif not jobs.locked and _player.get("_mode") != "two" and (it != "" or smoke):
			out.append("Swipe down: pocket")
	elif Settings.quick and jobs.locked:
		out.append("Swipe down: leave")
	_wrap_keys("   ".join(out))
	var n: Node = null if drinks or Settings.mouse_mode != Input.MOUSE_MODE_CAPTURED else _player.aimed()
	hint.text = str(n.get("hint")).replace("(hold click)", "(hold still)") if n != null and n.get("hint") != null else ""
