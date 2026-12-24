# Order rail (part of hud.gd): every active job hangs as a paper kitchen ticket from a metal rail along the top.
# The newest / last changed ticket hangs lower and wider with its whole step; the others are tucked up with a short
# one. Done = rubber stamp and pulled up, failed = red cross and crumpled. Only moving tickets are redrawn.
extends Control

const FOCUS_T := 6.0      # s a changed ticket stays down
const FOCUS_MIN := 3.0    # ... at least, when others are waiting for their turn
const WIDE := 112.0
const NARROW := 72.0
const GAP := 2.0
const TINY := 44.0       # narrower than this a title no longer fits: number and one short word
const TOP := 3.0          # paper starts under the rail
const LINE := 9.0
const INK := Color(0.13, 0.1, 0.09)
const RED := Color(0.78, 0.1, 0.08)
# short titles; puke is not here, its own one says where
const TITLES := {"unclog": "Unclog", "dj_overheat": "DJ set hot", "room5_overheat": "Nico's room hot",
	"beer_pong": "Beer pong", "rage_cage": "Rage cage", "bar_shift": "Bar shift", "garage_key": "Find key",
	"restock_bar": "Stock bar", "couple": "Bathroom", "door_shift": "Shot shift",
	"tidy": "Empties", "fridge": "Fill fridge", "calm": "Noise", "fresh_air": "Fresh air"}
const WORDS := {"unclog": "Clog", "dj_overheat": "DJ", "room5_overheat": "Nico", "beer_pong": "Pong",
	"rage_cage": "Cage", "bar_shift": "Bar", "garage_key": "Key", "restock_bar": "Beer", "puke": "Puke",
	"couple": "WC", "door_shift": "Shot", "tidy": "Cups", "fridge": "Cold", "calm": "Shh", "fresh_air": "Air"}
# part of a step -> what a tucked ticket says instead (first match wins)
const SHORT := [["is on it", ""], ["Turn the music", "Music down"], ["Close ", "Windows"],
	["hot receiver", "Get receiver"], ["to the garage", "To garage"], ["fresh receiver", "New receiver"],
	["Plug it back", "Plug it in"], ["Guests want in", "Shot table"], ["Finish this", "Table next"],
	["sneaking off", "Stop them"], ["Knock on", "Knock!"], ["ground floor", "Ground floor"],
	["1st floor", "1st floor"], ["the attic", "Attic"], ["full bag", "Bin the bag"], ["full trash", "Get the bag"],
	["Clean up the puke (", "Mop it up"], ["Free your hands", "Hands full"], ["Pick up the trash", "Get the bag"],
	["Unlock the", "Unlock it"], ["has the kitchen key", "Ask for key"], ["Get the kitchen key", "Get key"],
	["Take a trash bag", "Get a bag"], ["on the bar counter", "To the bar"], ["No beer", "No beer!"],
	["No long", "No drinks!"], ["from the garage", "To garage"], ["Fill the hallway", "Fill it"],
	["Join the table", "Join table"], ["at the shot table", "Covered"]]


const SOLO := ["dj_overheat", "room5_overheat"]   # no flatmate can do these: stamped

class Ticket extends Control:
	var id := ""
	var number := 0
	var title := ""
	var step := ""
	var helper := ""
	var heat := 0.0         # 0 fresh .. 1 all red: how hard it drains (party.gd heat)
	var state := ""         # "", "done", "fail"
	var focus := false
	var t := 0.0            # s since state changed
	var swing := 0.0        # s since the last knock
	var amp := 0.0
	var tilt := 0.0
	var h := 20.0
	var gw := 72.0          # width it is sliding to; the text is set for this one
	var goal_x := 0.0
	var drop := -60.0

	func knock(a: float) -> void:
		amp = a
		swing = 0.0

	func angle() -> float:
		return tilt + amp * sin(swing * 11.0) * exp(-swing * 3.0)

	static func wrap_words(text: String, w: float) -> PackedStringArray:
		var f := ThemeDB.fallback_font
		var out := PackedStringArray()
		var line := ""
		for word: String in text.split(" ", false):
			var next := word if line == "" else line + " " + word
			if f.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x <= w:
				line = next
				continue
			if line != "":
				out.append(line)
			line = word
		if line != "":
			out.append(line)
		return out

	func body() -> String:
		var rail: Node = get_parent()
		if focus:
			return "" if helper != "" and step.ends_with("is on it") else step
		return str(rail.call("short", step))

	func stamp() -> String:
		return helper if helper != "" else ("ONLY YOU" if id in SOLO or id == "bar_shift" and _duty() else "")

	func _duty() -> bool:
		var jobs := get_tree().get_first_node_in_group("jobs") if is_inside_tree() else null
		return jobs != null and jobs.modules.has("bar_shift") and jobs.modules.bar_shift.on_duty()

	func tiny() -> bool:
		return not focus and gw < TINY

	func title_lines() -> PackedStringArray:
		return wrap_words(title if focus else str(TITLES.get(id, title)), gw - 7.0)

	func full_height() -> float:
		if tiny():
			return 28.0
		var steps := wrap_words(body(), gw - 7.0)
		if not focus:
			steps = steps.slice(0, 2)
		return 16.0 + title_lines().size() * LINE + (3.0 + steps.size() * LINE if not steps.is_empty() else 0.0) \
			+ (11.0 if stamp() != "" else 0.0) + 5.0

	# paper space -> control space: a slight rotation about the clip (text stays upright and crisp)
	func at(x: float, y: float) -> Vector2:
		var a := angle()
		return Vector2(roundf(x - a * y), roundf(y + a * (x - size.x * 0.5)))

	func _line(y: float, col: Color) -> void:
		draw_line(at(3, y), at(size.x - 3, y), col, 1.0)

	func _write(x: float, y: float, text: String, col := INK, margin := 1.0) -> void:
		draw_string(ThemeDB.fallback_font, at(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, maxf(size.x - x - margin, 1.0), 8, col)

	func _width(text: String, s := 8) -> float:
		return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x

	func _draw() -> void:
		if h < 6.0:
			return   # just rolling out: lower than its own teeth, not a shape that can be filled
		var w := size.x
		var paper := Color(0.95, 0.93, 0.85).lerp(Color(0.97, 0.62, 0.52), heat)
		var pts := PackedVector2Array([at(0, 0), at(w, 0)])
		var teeth := maxi(int(w / 6.0), 3)
		for i in range(teeth * 2, -1, -1):
			pts.append(at(w * i / (teeth * 2), h - (3.0 if i % 2 == 1 else 0.0)))
		var shadow := PackedVector2Array()
		for p in pts:
			shadow.append(p + Vector2(2, 2))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
		draw_colored_polygon(pts, paper)
		draw_line(at(1, 0), at(1, h - 4), paper.darkened(0.14), 1.0)
		draw_line(at(w - 1, 0), at(w - 1, h - 4), paper.darkened(0.14), 1.0)
		if tiny():
			_draw_tiny()
		else:
			_draw_text()
		# clip on the rail
		var cx := roundf(w * 0.5)
		draw_rect(Rect2(cx - 6, -2, 12, 6), Color(0.12, 0.12, 0.14))
		draw_rect(Rect2(cx - 5, -2, 10, 4), Color(0.62, 0.64, 0.68))
		draw_rect(Rect2(cx - 5, -2, 10, 1), Color(0.9, 0.92, 0.95))
		if state == "done":
			var k := 1.0 + maxf(0.15 - t, 0.0) * 5.0   # slammed on
			var green := Color(0.05, 0.45, 0.15)
			var tw := _width("DONE", 12)
			k *= minf(w / (tw + 8.0), 1.0)
			draw_set_transform(Vector2(w * 0.5, h * 0.55), -0.22, Vector2(k, k))
			draw_rect(Rect2(-tw * 0.5 - 3, -8, tw + 6, 15), Color(paper, 0.85))
			draw_rect(Rect2(-tw * 0.5 - 3, -8, tw + 6, 15), green, false, 2.0)
			draw_string(ThemeDB.fallback_font, Vector2(-tw * 0.5, 4), "DONE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, green)
			draw_set_transform(Vector2.ZERO)
		elif state == "fail":
			var r := minf(w, h) * 0.35
			var c := Vector2(w * 0.5, h * 0.55)
			draw_line(c - Vector2(r, r), c + Vector2(r, r), RED, 4.0)
			draw_line(c - Vector2(r, -r), c + Vector2(r, -r), RED, 4.0)

	func _draw_text() -> void:
		var w := size.x
		_write(4, 12, "No. %d" % number, INK.lightened(0.2))
		var box := at(w - 11, 5)
		draw_rect(Rect2(box, Vector2(6, 6)), INK, false, 1.0)
		if state == "done":
			draw_polyline(PackedVector2Array([box + Vector2(1, 3), box + Vector2(3, 5), box + Vector2(8, -1)]), INK, 1.0)
		var y := 14.0
		_line(y, INK.lightened(0.35))
		for l in title_lines():
			y += LINE
			if y > h - 3.0:
				break
			_write(4, y, l)
			_write(4.5 if focus else 4.0, y, l)   # heavier print
		var steps := wrap_words(body(), gw - 7.0)
		if not focus:
			steps = steps.slice(0, 2)
		if not steps.is_empty():
			y += 3.0
			for x in range(4, int(w) - 4, 4):
				draw_rect(Rect2(at(x, y), Vector2(2, 1)), INK.lightened(0.5))
			for l in steps:
				y += LINE
				if y > h - 3.0:
					break
				_write(4, y, l, Color(0.2, 0.15, 0.13))
		if stamp() != "" and y + 11.0 <= h:   # pen stamp: who is on it, or that only the player can do it
			var blue := Color(0.1, 0.2, 0.7) if helper != "" else RED
			var sw := minf(_width(stamp()) + 6.0, w - 6.0)
			draw_set_transform(at((w - sw) * 0.5, y + 4.0), -0.05)
			draw_rect(Rect2(0, 0, sw, 10), blue, false, 1.0)
			draw_string(ThemeDB.fallback_font, Vector2(3, 8), stamp(), HORIZONTAL_ALIGNMENT_LEFT, sw - 4, 8, blue)
			draw_set_transform(Vector2.ZERO)

	# number over one short word; a blue bar: a flatmate is on it
	func _draw_tiny() -> void:
		var n := str(number)
		_write(roundf((size.x - _width(n)) * 0.5), 12, n, INK.lightened(0.2))
		_line(14, INK.lightened(0.35))
		var word := str(WORDS.get(id, "Job"))
		_write(maxf(floorf((size.x - _width(word)) * 0.5), 0.0), 23, word, INK, 0.0)
		if helper != "":
			draw_line(at(3, h - 4), at(size.x - 3, h - 4), Color(0.1, 0.2, 0.7), 2.0)


var jobs: Node
var _list: Array[Ticket] = []
var _queue: Array[Ticket] = []   # waiting to hang down
var _focus: Ticket
var _focus_t := 0.0
var _clock := 0.0
var _rng := RandomNumberGenerator.new()

func setup(j: Node) -> void:
	jobs = j
	size = Vector2(320, 80)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	jobs.changed.connect(_sync)
	jobs.completed.connect(_completed)
	_sync()

func short(step: String) -> String:
	if step.begins_with("Shot table: guest "):
		return "Guest " + step.trim_prefix("Shot table: guest ").replace(" of ", "/")
	if step.ends_with(" waiting)"):
		return step.get_slice("(", 1).trim_suffix(")")
	if step.begins_with("Empties "):
		return step.get_slice(" ", 1).trim_suffix(":")
	if step.begins_with("Take them to "):   # fresh_air: where to is the point
		return "To " + step.trim_prefix("Take them to ")
	for s: Array in SHORT:
		if step.contains(s[0]):
			return s[1]
	var words := step.split(" ", false)
	return step if words.size() <= 3 else "%s %s..." % [words[0], words[1]]

# Bottom edge (screen y) of the tickets between x and `to`; 0 if there are none.
func bottom(x: float, to := INF) -> float:
	var y := 0.0
	for k in _list:
		if k.position.x + k.size.x > x and k.position.x < to:
			y = maxf(y, k.position.y + k.h)
	return y

func _find(id: String) -> Ticket:
	for k in _list:
		if k.id == id and k.state == "":
			return k
	return null

# The flatmate on job `id`. Helper task ids are not always job ids: the module that offered the task tells.
func _helper(id: String) -> String:
	for task: String in jobs.claimed:
		if task == id or (not jobs.active.has(task) and jobs._helper_of.get(task) == jobs.modules.get(id)):
			return str(jobs.claimed[task])
	return ""

func _wants_focus(k: Ticket) -> void:
	if k != _focus and not _queue.has(k):
		_queue.append(k)
	elif k == _focus:
		_focus_t = 0.0

func _sync() -> void:
	for id: String in jobs.active:
		var a: Dictionary = jobs.active[id]
		var k := _find(id)
		var fresh := k == null
		if fresh:
			k = Ticket.new()
			k.id = id
			k.number = a.number
			k.title = a.title
			k.tilt = _rng.randf_range(0.015, 0.035) * (-1.0 if _list.size() % 2 == 0 else 1.0)
			k.mouse_filter = Control.MOUSE_FILTER_IGNORE
			k.size = Vector2(NARROW, 80)
			k.goal_x = -1.0
			add_child(k)
			_list.append(k)
			k.knock(0.12)
		var step := str(a.step)
		var who := _helper(id)
		# a counter going up or down is no news
		var news: bool = fresh or who != k.helper or _words(step) != _words(k.step)
		if step != k.step or who != k.helper:
			k.step = step
			k.helper = who
			k.queue_redraw()
		if news:
			if not fresh:
				k.knock(0.06)
			_wants_focus(k)
	_layout()

func _words(s: String) -> String:
	for d in 10:
		s = s.replace(str(d), "")
	return s

func _completed(id: String, ok: bool) -> void:
	var k := _find(id)
	if k == null:
		return
	k.state = "done" if ok else "fail"
	k.t = 0.0
	k.knock(0.08)
	k.move_to_front()
	_queue.erase(k)
	if _focus == k:
		_focus_t = FOCUS_T - 1.3   # stays down while it is stamped
	k.queue_redraw()

func _layout() -> void:
	visible = not _list.is_empty()
	if not visible:
		return
	var n := _list.size()
	var wide := _focus != null
	var rest := n - (1 if wide else 0)
	var w := NARROW
	var gap := GAP
	if rest > 0:
		var room := 316.0 - (WIDE + GAP if wide else 0.0)
		w = minf(NARROW, floorf((room - (rest - 1) * gap) / rest))
		if w < TINY:
			gap = 1.0
			w = floorf((room - (rest - 1) * gap) / rest)
	var x := 2.0
	for k in _list:
		var kw := WIDE if k == _focus else w
		if k.gw != kw or k.focus != (k == _focus):
			k.gw = kw
			k.focus = k == _focus
			k.queue_redraw()
		if k.goal_x < 0.0:   # a new one drops in at its place, already at its width
			k.size.x = kw
			k.position = Vector2(x, -60)
		k.goal_x = x
		x += kw + gap
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0, 0, 320, 5), Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(0, 1, 320, 3), Color(0.45, 0.47, 0.52))
	draw_rect(Rect2(0, 1, 320, 1), Color(0.82, 0.85, 0.9))
	for x: int in [1, 317]:
		draw_rect(Rect2(x, 0, 2, 6), Color(0.25, 0.26, 0.3))

func _process(dt: float) -> void:
	if _list.is_empty() or jobs.busy:
		return
	dt = minf(dt, 0.1)
	_clock += dt
	# whose turn to hang down
	_focus_t += dt
	var relayout := false
	if not _queue.is_empty() and (_focus == null or _focus_t >= FOCUS_MIN):
		_focus = _queue.pop_front()
		_focus_t = 0.0
		relayout = true
	elif _focus != null and _focus_t >= FOCUS_T:
		_focus = null
		relayout = true
	for k: Ticket in _list.duplicate():
		if k.state == "" and not jobs.active.has(k.id):
			k.state = "gone"   # dropped without a result
			k.t = 1.0
		if k.state != "":
			k.t += dt
			if k.t > 1.5 or (k.state == "gone" and k.t > 1.3):
				_list.erase(k)
				_queue.erase(k)
				if _focus == k:
					_focus = null
				k.queue_free()
				relayout = true
				continue
		elif Engine.get_process_frames() % 30 == 0:
			var party := get_tree().get_first_node_in_group("party")
			var hot: float = snappedf(party.heat(k.id), 0.05) if party != null else 0.0
			if hot != k.heat:
				if floorf(hot * 3.0) > floorf(k.heat * 3.0):
					k.knock(0.05)
				k.heat = hot
				k.queue_redraw()
	if relayout:
		_layout()
	for k in _list:
		var moving := false
		if k.swing < 1.6:
			k.swing += dt
			moving = true
		var h := k.full_height()
		if k.h != h:
			k.h = move_toward(k.h, h, 160.0 * dt)
			moving = true
		var ease_k := 1.0 - exp(-12.0 * dt)
		k.position.x = k.goal_x if absf(k.goal_x - k.position.x) < 0.6 else lerpf(k.position.x, k.goal_x, ease_k)
		if k.size.x != k.gw:   # widths slide like the places do, so nothing pops
			k.size.x = k.gw if absf(k.gw - k.size.x) < 0.6 else lerpf(k.size.x, k.gw, ease_k)
			moving = true
		var y := TOP
		if k.state == "fail" and k.t > 0.7:   # crumpled and torn off
			var c := (k.t - 0.7) / 0.8
			k.pivot_offset = Vector2(k.size.x * 0.5, k.h * 0.5)
			k.scale = Vector2.ONE * maxf(1.0 - c, 0.05)
			k.rotation = c * 2.5
			y += c * 18.0
		elif k.state != "" and k.t > 1.1:   # pulled up
			y -= (k.t - 1.1) / 0.35 * (k.h + 8.0)
		if k.state == "":
			k.drop = minf(k.drop + 260.0 * dt, TOP)
			y = k.drop
		k.position.y = roundf(y)
		if moving or (k.state == "done" and k.t < 0.3) or (k.state != "" and k.t <= dt):
			k.queue_redraw()
