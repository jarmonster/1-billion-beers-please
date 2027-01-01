# Order rail (part of hud.gd): every active job hangs as a paper kitchen ticket from a metal rail along the top.
# The newest / last changed ticket hangs lower and wider with its whole step; the others are tucked up with a short
# one. Done = rubber stamp and pulled up, failed = red cross and crumpled. Only moving tickets are redrawn.
# While this player works the bar, its ticket stays long: the drinks left, served and the time (hud.set_bar, set_bar()).
extends Control

const FOCUS_T := 3.5      # s a changed ticket stays down
const FOCUS_MIN := 2.0    # ... at least, when others are waiting for their turn
const WIDE := 112.0
const NARROW := 72.0
const GAP := 2.0
const TINY := 44.0       # narrower than this a title no longer fits: number and one short word
const TOP := 3.0          # paper starts under the rail
const LINE := 9.0
const INK := Color(0.13, 0.1, 0.09)
const RED := Color(0.78, 0.1, 0.08)
const PLACE := Color(0.05, 0.33, 0.36)
const Rooms := preload("res://scripts/rooms.gd")
const BAR_JOBS := ["bar_shift", "duo_bar"]
const BAR_W := 72.0      # the drinks block (design D, docs/designs/bar_meter.html): 8 in a row, two rows, served and time
const BAR_H := 43.0
const BAR_LOW := 2       # red line under the row
const BEER := [".cc.", ".oo.", ".oo.", ".oo.", "oooh", "oooh", "rrrr", "rwwr", "rrrr", "oooh", "dooh"]
const LONG := ["...s.", "...s.", "g.sig", "gKsKg", "giKKg", "gKKig", "gkKkg", "gkkkg", ".ggg."]
const PAL := {"o": "ffa21c", "h": "ffd277", "d": "c96a10", "c": "d8d8d0", "r": "d8342c", "w": "fff3dc", "g": "d9eef2",
	"k": "7d2320", "K": "a83a2c", "i": "f0cfc0", "s": "ff4438"}
# short titles; puke and brawl are not here, their own ones say where
const TITLES := {"unclog": "Unclog", "dj_overheat": "DJ set hot", "room5_overheat": "Nico's room hot",
	"beer_pong": "Beer pong", "rage_cage": "Rage cage", "bar_shift": "Bar shift", "garage_key": "Find key",
	"restock_bar": "Stock bar", "couple": "Bathroom", "door_shift": "Shot shift",
	"tidy": "Empties", "fridge": "Fill fridge", "calm": "Noise", "fresh_air": "Fresh air",
	"duo_bar": "Duo bar shift", "dance": "Dance duet"}
const WORDS := {"unclog": "Clog", "dj_overheat": "DJ", "room5_overheat": "Nico", "beer_pong": "Pong",
	"rage_cage": "Cage", "bar_shift": "Bar", "garage_key": "Key", "restock_bar": "Beer", "puke": "Puke",
	"couple": "WC", "door_shift": "Shot", "tidy": "Cups", "fridge": "Cold", "calm": "Shh", "fresh_air": "Air",
	"duo_bar": "Duo bar", "brawl": "Brawl", "dance": "Dance"}
# part of a step -> what a tucked ticket says instead (first match wins)
const SHORT := [["is on it", ""], ["Turn the music", "Music down"], ["Close ", "Windows"],
	["hot receiver", "Get receiver"], ["to the garage", "To garage"], ["fresh receiver", "New receiver"],
	["Plug it back", "Plug it in"], ["Guests want in", "Shot table"], ["Finish this", "Table next"],
	["sneaking off", "Stop them"], ["Knock on", "Knock!"], ["ground floor", "Ground floor"],
	["1st floor", "1st floor"], ["the attic", "Attic"], ["full bag", "Bin the bag"], ["full trash", "Get the bag"],
	["Clean up the puke (", "Mop it up"], ["Free your hands", "Hands full"], ["Pick up the trash", "Get the bag"],
	["Unlock the", "Unlock it"], ["has the kitchen key", "Ask for key"], ["Get the kitchen key", "Get key"],
	["Take a trash bag", "Get a bag"], ["on the bar counter", "To the bar"], ["No beer", "No beer!"],
	["No long", "No drinks!"], ["Out of beer", "No beer!"], ["Out of long", "No drinks!"], ["Out of both", "All out!"],
	["second one", "Need a 2nd"], ["from the garage", "To garage"], ["Fill the hallway", "Fill it"],
	["Join the table", "Join table"], ["at the shot table", "Covered"]]


const SOLO := ["dj_overheat", "room5_overheat"]   # no flatmate can do these: stamped
const DUO := ["duo_bar", "brawl", "dance"]        # co-op, two players: stamped "NEEDS 2"
const JOB_OF := {"restock_beer": "restock_bar", "restock_long": "restock_bar", "calm_music": "calm", "calm_talk": "calm"}   # co-op client: it has no modules to ask

class Ticket extends Control:
	var id := ""
	var number := 0
	var title := ""
	var step := ""
	var helper := ""
	var spot := Vector3.INF   # where the step is done (jobs `where`)
	var players := 0        # co-op: players on it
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
	var bar := {}           # the shift's numbers (hud.set_bar), {} = no drinks on this ticket
	var rows := {}          # "beer" / "long" -> {n, from, up, age}
	var beat := 0.0         # s, for the blinking
	var _key := []
	static var _art := {}   # sprites, made once

	# New numbers, every frame while the shift runs: true if the ticket has to be drawn again.
	func set_bar(d: Dictionary, dt: float) -> bool:
		beat += dt
		var moved := d.is_empty() != bar.is_empty()
		bar = d
		if d.is_empty():
			rows.clear()
			_key = []
			return moved
		var key := [ceili(float(d.time)), int(d.served), int(d.get("tips", 0)), int(d.get("streak", 0))]
		if float(d.time) < 10.0:
			key.append(blink(0.3))
		for kind: String in ["beer", "long"]:
			var n := clampi(int(d[kind]), 0, int(d.max))
			if not rows.has(kind):
				rows[kind] = {"n": n, "from": n, "up": false, "age": 9.0}
			var r: Dictionary = rows[kind]
			r.age += dt
			if n != r.n:
				r.from = r.n
				r.up = n > r.n
				r.n = n
				r.age = 0.0
				moved = true
			moved = moved or r.age < 0.7   # crossed out, or appearing one after the other
			if n == 0:
				key.append(blink(0.5))
			elif n <= BAR_LOW:
				key.append(blink(0.4))
		if key != _key:
			_key = key
			moved = true
		return moved

	func blink(p: float) -> bool:
		return int(beat / p) % 2 == 0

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
		if id in DUO and players < 2:
			return "NEEDS 2" if helper == "" else "JOIN " + helper
		if helper != "":
			return helper
		if not (id in SOLO or id == "bar_shift" and _duty()):
			return ""
		return "PLAYERS" if Net.running else "ONLY YOU"

	func _duty() -> bool:
		var jobs := get_tree().get_first_node_in_group("jobs") if is_inside_tree() else null
		if Net.client():
			return bool(get_parent().get("duty"))
		return jobs != null and jobs.modules.has("bar_shift") and jobs.modules.bar_shift.on_duty()

	# Where to go, as far as the ticket does not say it already. [] = nothing to add.
	func place_lines() -> PackedStringArray:
		var said := (title if focus else str(TITLES.get(id, title))) + " " + body()
		return wrap_words(Rooms.place_beside(said, spot, not focus), gw - 7.0)

	func tiny() -> bool:
		return not focus and gw < TINY

	func title_lines() -> PackedStringArray:
		return wrap_words(title if focus else str(TITLES.get(id, title)), gw - 7.0)

	func full_height() -> float:
		if tiny():
			return 28.0
		if not bar.is_empty():
			return _text_height() + BAR_H + (9.0 if _extra() else 0.0) + 3.0
		return _text_height() + 5.0

	func _text_height() -> float:
		var steps := wrap_words(body(), gw - 7.0)
		if not focus:
			steps = steps.slice(0, 2)
		return 16.0 + title_lines().size() * LINE + (3.0 + steps.size() * LINE if not steps.is_empty() else 0.0) \
			+ place_lines().size() * LINE + (11.0 if stamp() != "" else 0.0)

	func _extra() -> bool:   # tips or a streak: one more line
		return int(bar.get("tips", 0)) > 0 or int(bar.get("streak", 0)) >= 2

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
			if not bar.is_empty():
				_draw_bar(_text_height(), paper)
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
		for l in place_lines():
			y += LINE
			if y > h - 3.0:
				break
			_write(4, y, l, PLACE)
		if stamp() != "" and y + 11.0 <= h:   # pen stamp: who is on it, or that only the player can do it
			var blue := Color(0.1, 0.2, 0.7) if helper != "" else RED
			var sw := minf(_width(stamp()) + 6.0, w - 6.0)
			draw_set_transform(at((w - sw) * 0.5, y + 4.0), -0.05)
			draw_rect(Rect2(0, 0, sw, 10), blue, false, 1.0)
			draw_string(ThemeDB.fallback_font, Vector2(3, 8), stamp(), HORIZONTAL_ALIGNMENT_LEFT, sw - 4, 8, blue)
			draw_set_transform(Vector2.ZERO)

	static func art(name: String) -> Texture2D:
		if _art.is_empty():
			for a: Array in [["beer", BEER], ["long", LONG]]:
				_art[a[0]] = _sprite(a[1], true)
				_art[str(a[0]) + "_gone"] = _sprite(a[1], false)
		return _art[name]

	# One pixel of room around the rows: the outline, or (gone) a pale ghost without one.
	static func _sprite(px: Array, full: bool) -> Texture2D:
		var w: int = str(px[0]).length()
		var img := Image.create_empty(w + 2, px.size() + 2, false, Image.FORMAT_RGBA8)
		var on := func(x: int, y: int) -> bool: return x >= 0 and x < w and y >= 0 and y < px.size() and str(px[y])[x] != "."
		for y in range(-1, px.size() + 1):
			for x in range(-1, w + 1):
				if on.call(x, y):
					img.set_pixel(x + 1, y + 1, Color(str(PAL[str(px[y])[x]])) if full else Color("d9cba6"))
				elif full and (on.call(x - 1, y) or on.call(x + 1, y) or on.call(x, y - 1) or on.call(x, y + 1)):
					img.set_pixel(x + 1, y + 1, Color("3a2a22"))
		return ImageTexture.create_from_image(img)

	# Below the step, design D: a row of bottles, a row of glasses, served and the time left (tips, streak).
	func _draw_bar(top: float, paper: Color) -> void:
		var x := floorf((size.x - BAR_W) * 0.5)
		if top + 5.0 > h:
			return
		for i in 34:
			draw_rect(Rect2(at(x + 2 + i * 2, top + 3), Vector2.ONE), Color("a8977a"))
		for r in 2:
			var kind: String = ["beer", "long"][r]
			var row: Dictionary = rows[kind]
			var n: int = row.n
			var y := top + 5.0 + r * 14.0
			if y + 14.0 > h:
				return
			for i in int(bar.max):
				if row.up and i >= row.from and row.age < (i - row.from) * 0.06:
					continue
				var p := at(x + 2 + i * 8 + (1 - r), y + r)
				if i < n:
					draw_texture(art(kind), p)
					continue
				draw_texture(art(kind + "_gone"), p)
				# crossed out with a blue pen, one stroke after the other
				var u := 1.0 if row.up or i >= row.from else clampf((row.age - (row.from - 1 - i) * 0.05) / 0.25, 0.0, 1.0)
				var ink := Color("2b48c8")
				for j in floori(u * 7.0):
					draw_rect(Rect2(p + Vector2(j, 3 + j), Vector2.ONE), ink)
				for j in floori((u * 2.0 - 1.0) * 7.0):
					draw_rect(Rect2(p + Vector2(6 - j, 3 + j), Vector2.ONE), ink)
			if n == 0:   # the stamp lands big, then small
				var big: bool = row.age < 0.12
				var px := 21 if big else 14
				var tw := _width("OUT", px)
				var box := Vector2(tw + 8.0, 21.0 if big else 16.0)
				var c := at(x + BAR_W * 0.5, y + 6.0)
				var corner := (c - box * 0.5).round()
				var red := Color("d8241c") if blink(0.5) else Color("a81812")
				draw_rect(Rect2(corner - Vector2.ONE, box + Vector2(2, 2)), paper)
				draw_rect(Rect2(corner, box), red)
				draw_rect(Rect2(corner + Vector2.ONE, box - Vector2(2, 2)), paper)
				draw_string(ThemeDB.fallback_font, corner + Vector2(4, box.y - (5.0 if big else 3.0)), "OUT", HORIZONTAL_ALIGNMENT_LEFT, -1, px, red)
			elif n <= BAR_LOW and blink(0.4):
				draw_line(at(x + 3, y + 13.5), at(x + BAR_W - 3, y + 13.5), Color("d8241c"), 1.0)
		if top + BAR_H > h:
			return
		var t := ceili(float(bar.time))
		var clock := "%d:%02d" % [t / 60, t % 60]
		_write(x + 4, top + 41, "SERVED %d" % int(bar.served), Color("5a4a3a"))
		_write(x + BAR_W - 4 - _width(clock), top + 41, clock, Color("d8241c") if t < 10 and blink(0.3) else Color("2a1a1c"))
		if not _extra() or top + BAR_H + 9.0 > h:
			return
		var tips := int(bar.get("tips", 0))
		if tips > 0:
			_write(x + 4, top + 50, "TIPS %d" % tips, Color("5a4a3a"))
		var streak := int(bar.get("streak", 0))
		if streak >= 2:
			var s := "x%d" % streak
			_write(x + BAR_W - 4 - _width(s), top + 50, s, Color("a85a00"))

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
var on := {}        # co-op: job id -> [peer ids] of the players on it (hud.gd)
var duty := false   # ... client: the bar shift is the mandatory one
var bar := {}       # this player's bar shift (hud.set_bar), "job" says whose ticket shows it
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

# The numbers go onto that job's ticket, now or as soon as it hangs (_process).
func set_bar(state: Dictionary) -> void:
	bar = state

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
		if task == id or (not jobs.active.has(task) and (JOB_OF.get(task, "") == id if Net.client() else jobs._helper_of.get(task) == jobs.modules.get(id))):
			return str(jobs.claimed[task])
	return ""

func set_on(players: Dictionary, mandatory: bool) -> void:
	on = players
	duty = mandatory
	_sync()

# Co-op: the friends on job `id`, named like a flatmate (one's own part is not news).
func _friends(id: String) -> String:
	var names: PackedStringArray = []
	for peer: int in on.get(id, []):
		if peer != Net.me() and Net.roster.has(peer):
			names.append(str(Net.roster[peer].name))
	return ", ".join(names)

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
			if id in BAR_JOBS:   # the bar is always far left
				_list.push_front(k)
			else:
				_list.append(k)
			k.knock(0.12)
		var step := str(a.step)
		var who := _helper(id)
		if who == "" and Net.running:
			who = _friends(id)
		var there: int = (on.get(id, []) as Array).size()
		if there != k.players:
			k.players = there
			k.queue_redraw()
		if a.where != k.spot:
			k.spot = a.where
			k.queue_redraw()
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
	var fixed := 0.0   # the hanging one, and a bar ticket with drinks on it: the others tuck up first
	var rest := n
	for k in _list:
		if k == _focus or not k.bar.is_empty():
			fixed += (WIDE if k == _focus else NARROW) + GAP
			rest -= 1
	var w := NARROW
	var gap := GAP
	if rest > 0:
		var room := size.x - 4.0 - fixed
		w = minf(NARROW, floorf((room - (rest - 1) * gap) / rest))
		if w < TINY:
			gap = 1.0
			w = floorf((room - (rest - 1) * gap) / rest)
	var x := 2.0
	for k in _list:
		var kw := WIDE if k == _focus else (NARROW if not k.bar.is_empty() else w)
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
	draw_rect(Rect2(0, 0, size.x, 5), Color(0.1, 0.1, 0.12))
	draw_rect(Rect2(0, 1, size.x, 3), Color(0.45, 0.47, 0.52))
	draw_rect(Rect2(0, 1, size.x, 1), Color(0.82, 0.85, 0.9))
	for x: int in [1, int(size.x) - 3]:
		draw_rect(Rect2(x, 0, 2, 6), Color(0.25, 0.26, 0.3))

func _process(dt: float) -> void:
	if _list.is_empty() or jobs.busy:
		return
	dt = minf(dt, 0.1)
	_clock += dt
	# whose turn to hang down
	_focus_t += dt
	var relayout := false
	var pic := Settings.picture(20)   # the rail runs along the whole picture
	if size.x != pic.size.x:
		position.x = pic.position.x
		size.x = pic.size.x
		relayout = true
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
			var hot: float = snappedf(party.heat(k.id), 0.005) if party != null else 0.0
			if hot != k.heat:
				if floorf(hot * 3.0) > floorf(k.heat * 3.0):
					k.knock(0.05)
				k.heat = hot
				k.queue_redraw()
	for k in _list:
		if k.state == "" and k.id in BAR_JOBS:   # (a stamped one keeps what it showed)
			var had := k.bar.is_empty()
			if k.set_bar(bar if bar.get("job", "") == k.id else {}, dt):
				k.queue_redraw()
			if had != k.bar.is_empty():
				relayout = true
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
