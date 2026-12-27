# Marc, the landlord, comes to see whether there was a party (end of act 3, after.gd). Built on the films' base (film.gd).
#   var evicted: bool = await load("res://scripts/acts/marc.gd").inspect(acts, found)
# found: {"bottles": n, "pieces": n, "puke": bool, "smoke": bool, "trash": bool, "spots": [{"kind", "at": Vector3, "text"}]},
# kinds "bottle", "piece", "puke", "smoke", "trash". The danger he adds is settled before the first picture, so skipping
# (any key or button) changes nothing. True = evicted (danger 100). At most 30 s. Player, HUD and camera are put back.
# Co-op: the host's visit sends finds, views, lines and verdict; every computer plays it (score_screen.gd net_marc). Only the
# host can skip, and inspect() returns once everybody is through.
extends "res://scripts/acts/films/film.gd"

const Splash = preload("res://scripts/party/splash/kit.gd")
const Evicted = preload("res://scripts/party/splash/evicted_1.gd")
const DOOR := Vector3(0.0, 0.0, 10.875)
const WORTH := {"piece": 6, "puke": 10, "smoke": 5, "trash": 5}
const BOTTLES := 20                                          # bottles count 1 each, together at most this
const ORDER := ["piece", "puke", "smoke", "trash", "bottle"]   # one of each first, then more
const SHOTS := 7
const RING := 3.4      # s: the door ...
const EACH := 2.6      # ... every find ...
const LOOK := 4.0      # ... looking round when there is nothing ...
const END := 3.6       # ... and what he says at the end

var lines := {}
var found := {}
var before := 0.0
var after := 0.0
var evicted := false
var finds: Array = []      # {"kind", "at", "text", "add"}
var shown := 0.0           # what the meter shows
var target := 0.0
var marc: CharacterBody3D
var _used := {}
var _bar: ColorRect
var _num: Label
var _what: Label
var _line: Label
var _black: ColorRect
var _end_at := 0.0
var _look_at := -1.0       # nothing found: from when he looks round
var _point := Vector3.ZERO   # where his arm points when he throws them out (his own space)
var _cut := Callable()     # ends the splash
var _told := {}            # co-op client: the host's visit
var _said: Array = []      # his lines, in the order they were picked
var _next_said := 0
var _cut_asked := false    # co-op client: the host has cut the splash
var _hud: Array = []       # layers hidden while he is here

# ---------- the numbers ----------

# The finds of the tour with their share of the danger; the shares add up to everything that was found.
static func plan(found_: Dictionary, before_: float) -> Dictionary:
	var by := {}
	for s: Dictionary in found_.get("spots", []):
		by[s.kind] = by.get(s.kind, []) + [s]
	var total := {"bottle": mini(int(found_.get("bottles", by.get("bottle", []).size())), BOTTLES),
		"piece": WORTH.piece * int(found_.get("pieces", by.get("piece", []).size()))}
	for k: String in ["puke", "smoke", "trash"]:
		total[k] = WORTH[k] if bool(found_.get(k, by.has(k))) else 0
	var picked: Array = []
	var round_ := 0
	var more := true
	while picked.size() < SHOTS and more:
		more = false
		for k: String in ORDER:
			if picked.size() < SHOTS and round_ < by.get(k, []).size():
				picked.append((by[k][round_] as Dictionary).duplicate())
				more = true
		round_ += 1
	var sum := 0
	var rest := 0
	for k: String in ORDER:
		sum += int(total[k])
		var mine := picked.filter(func(f: Dictionary) -> bool: return f.kind == k)
		if mine.is_empty():
			rest += int(total[k])
		for i in mine.size():
			mine[i]["add"] = int(total[k]) / mine.size() + (1 if i < int(total[k]) % mine.size() else 0)
	if not picked.is_empty():
		picked[-1]["add"] = int(picked[-1].get("add", 0)) + rest
	var end := minf(before_ + sum, 100.0)
	var run := before_
	for i in picked.size():   # at 100 he has seen enough
		run += int(picked[i].add)
		if run >= 100.0:
			picked.resize(i + 1)
			break
	return {"finds": picked, "after": end, "evicted": end >= 100.0}

# ---------- the visit ----------

static func inspect(acts: Node, found_: Dictionary, told := {}) -> bool:
	var m: Node = load("res://scripts/acts/marc.gd").new()
	m.name = "Marc"
	m._told = told
	acts.add_child(m)
	var out: bool = await m._visit(acts, found_)
	m.queue_free()
	return out

func _visit(acts: Node, found_: Dictionary) -> bool:
	var m: Node3D = acts.main
	var party := m.get_node("Party")
	found = found_
	before = _told.get("before", party.danger)
	var p: Dictionary = _told if not _told.is_empty() else plan(found, before)
	finds = p.finds
	_said = _told.get("said", [])
	after = p.after
	evicted = p.evicted
	shown = before
	target = before
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/acts.json"))
	lines = data.marc

	var haul: Node = acts.get("haul")
	if haul != null and not Net.client():
		haul.put_all()
	var pl: Node3D = m.get_node("Player")
	if bool(pl.get("_sitting")):
		pl.stand()
	var was_frozen: bool = pl.frozen
	pl.frozen = true
	pl.show_arms(false)
	var layers: Array = m.find_children("*", "CanvasLayer", true, false)   # every HUD of the game and the act
	var jobs := m.get_node_or_null("Jobs")
	if jobs != null:
		var phone := jobs.get_node_or_null("phone")
		if phone != null and bool(phone.get("open")):
			phone.call("close")
	layers.append(Feedback.layer)
	_hud = layers.filter(func(l: CanvasLayer) -> bool: return l.visible)
	_hide_hud()

	var old := m.get_viewport().get_camera_3d()
	var mine := Camera3D.new()
	m.add_child(mine)
	_overlay()
	play(m, mine, _caption, _dark)
	if Net.running:
		print("marc ", finds.map(func(f: Dictionary) -> String: return "%s +%d" % [f.text, f.get("add", 0)]), " ", before, " -> ", after, " ", _said)
	if _told.is_empty():   # (play has built the scene: the views and lines are picked)
		Net.tell(null, "Finale", "net_marc", [{"found": found, "before": before, "finds": finds, "after": after, "evicted": evicted, "said": _said}])
	await finished
	_show_meter(after)
	party.danger = after

	if evicted:
		await _throw_out()
	await Net.meet("marc")   # (alone: at once)
	clean_up()
	_black.get_parent().queue_free()
	mine.queue_free()
	if is_instance_valid(old):
		old.current = true
	pl.show_arms(true)
	pl.frozen = was_frozen
	for l: Variant in _hud:
		if is_instance_valid(l):
			l.visible = true
	return evicted

func _hide_hud() -> void:   # again every frame: some of them show themselves
	for l: Variant in _hud:
		if is_instance_valid(l):
			l.visible = false

func build() -> void:
	marc = person(Marc.LOOKS[1], DOOR + Vector3(-1.3, 0, 0), 90)
	var door := take_door(DOOR + Vector3(0, 1, 0))
	var entry := Vector3(1.6, 0, 10.8)
	var eye := Vector3(3.9, 1.5, 11.35)
	# 1: he rings and comes in
	shot(0, RING, eye, eye + Vector3(-0.25, 0, -0.05), Vector3(0.4, 1.2, 10.85), Vector3(1.0, 1.2, 10.8), 46)
	sound(0.15, "clink", -4.0, 0.62)
	sound(0.55, "clink", -4.0, 0.5)
	cue(0.9, func() -> void:
		swing(door, DOOR_ANGLE)
		sound(0.0, "door"))
	walk(marc, 1.1, 2.7, [DOOR + Vector3(-1.3, 0, 0), DOOR, entry])
	_say_line(0.5, "ring")
	var at := RING
	# 2: what he finds
	for f: Dictionary in finds:
		_find_shot(at, f)
		at += EACH
	if finds.is_empty():
		_look_at = at
		var hall := Vector3(6.8, 0, 7.7)
		cue(at, func() -> void:
			marc.global_position = hall
			marc.rotation.y = deg_to_rad(-75))
		shot(at, at + LOOK, Vector3(4.6, 1.55, 8.5), Vector3(4.9, 1.55, 8.4), hall + Vector3(0, 1.25, 0), hall + Vector3(0, 1.3, 0), 46)
		_say_line(at + 0.3, "clean")
		at += LOOK
	# 3: at the door again
	_end_at = at
	shot(at, at + END, eye, eye + Vector3(-0.2, -0.02, 0), Vector3(1.2, 1.15, 10.7), Vector3(1.3, 1.2, 10.7), 44)
	var yaw := atan2(eye.x - entry.x, eye.z - entry.z) - 0.35
	var to_door := (DOOR + Vector3(0, 1.3, 0.1) - entry - Vector3(0, 1.3, 0)).normalized()
	_point = Basis(Vector3.UP, yaw).inverse() * to_door
	cue(at, func() -> void:
		_what.text = ""
		marc.global_position = entry
		marc.rotation.y = yaw)
	_say_line(at + 0.15, "evicted" if evicted else "bye")
	if evicted:
		sound(at + 0.7, "thud_soft", -4.0, 0.8)
	length = at + END

func _find_shot(at: float, f: Dictionary) -> void:
	if not f.has("view"):
		f["view"] = view_of(f.at, f.kind)
	var v: Array = f.view
	var from: Vector3 = v[0]
	var to: Vector3 = v[1]
	shot(at, at + EACH, from, from.lerp(to, 0.12), to, to, 50.0 if f.kind == "piece" else 42.0)
	var add: int = f.get("add", 0)
	_say_line(at + 0.05, f.kind)
	cue(at, func() -> void: _what.text = "")
	cue(at + 0.7, func() -> void:
		target = minf(target + add, 100.0)
		_what.text = "+%d  %s" % [add, f.get("text", f.kind)]
		sound(0.0, "thud_soft", -10.0, 1.2))

# Where to stand for a look at `at`: [camera, target]. In the same room, nothing in between, not inside a wall or a thing.
func view_of(at: Vector3, kind: String) -> Array:
	var floor_y := 3.0 * Rooms.level_at(at.y + 0.3)
	var big := kind == "piece"
	var aim := at
	if at.y - floor_y < 1.0:
		aim.y += 0.45 if big else 0.08
	var space := main.get_world_3d().direct_space_state
	var ball := SphereShape3D.new()
	ball.radius = 0.18
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = ball
	sq.collision_mask = 0xFFFFFFFF & ~((1 << 12) | (1 << 13))   # people are hidden
	var room := Rooms.room_at(Vector3(at.x, floor_y + 0.3, at.z))
	var mid := Rooms.centre(room) if room != "" else at + Vector3(1, 0, 0)
	var first := atan2(mid.x - at.x, mid.z - at.z)
	for dist: float in ([2.6, 2.1, 1.7, 1.3] if big else [1.5, 1.2, 0.9, 0.65]):
		for up: float in [1.55, 1.25, 1.9, 0.8, 0.5]:
			for i in 16:
				var a := first + (i + 1) / 2 * (1.0 if i % 2 else -1.0) * TAU / 16.0
				var c := Vector3(at.x + sin(a) * dist, maxf(floor_y + up, aim.y + 0.35), at.z + cos(a) * dist)
				var here := Rooms.room_at(Vector3(c.x, floor_y + 0.3, c.z))
				if here == "" or (room != "" and here != room):
					continue
				sq.transform = Transform3D(Basis.IDENTITY, c)
				if not space.intersect_shape(sq, 1).is_empty() or in_thing(c):
					continue
				var ray := PhysicsRayQueryParameters3D.create(c, aim, sq.collision_mask)
				var hit := space.intersect_ray(ray)
				if hit.is_empty() or (hit.position as Vector3).distance_to(aim) < (1.0 if big else 0.2):
					return [c, aim]
	return [aim + Vector3(0.05, 1.3, 0.05), aim]   # from above

# Inside a piece of furniture, solid or not.
func in_thing(p: Vector3) -> bool:
	for n: Node3D in get_tree().get_nodes_in_group("catalog"):
		if not n.is_visible_in_tree() or not main.is_ancestor_of(n):
			continue
		var s: Vector3 = Catalog.items().get(str(n.get_meta("type", "")), {}).get("size", Vector3.ZERO)
		var q := n.global_transform.affine_inverse() * p
		if absf(q.x) < s.x * 0.5 + 0.12 and absf(q.z) < s.z * 0.5 + 0.12 and q.y > -0.1 and q.y < s.y + 0.12:
			return true
	return false

# ---------- every frame ----------

func tick(dt: float) -> void:
	_hide_hud()
	_show_meter(move_toward(shown, target, dt * 30.0))
	if t < 1.1:
		return
	if _look_at >= 0.0 and t > _look_at and t < _end_at:
		var k := t - _look_at
		put(marc, pose({"ny": 0.95 * sin(k * 1.9), "np": 0.12 * sin(k * 3.1) + 0.45 * step(2.9, 3.4, k), "l": Vector3(0.05, 0.95, -0.17), "r": Vector3(-0.05, 0.95, -0.17)}))
	elif t > _end_at and evicted:
		var k := step(_end_at + 0.2, _end_at + 0.7, t)
		var side := 1.0 if _point.x > 0.0 else -1.0
		var reach := Vector3(0.2 * side, 1.42, 0.0) + _point * 0.66
		var rest := Vector3(0.25 * side, 0.86, 0.06)
		var q := pose({"np": -0.08, "ll": 0.2, "el": 0.2})
		q["l" if side > 0.0 else "r"] = rest.lerp(reach, k)
		put(marc, q)
	elif t > _end_at:
		let_go(marc)

func _input(e: InputEvent) -> void:
	if not (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton) or not e.is_pressed() or e.is_echo():
		return
	get_viewport().set_input_as_handled()
	if Net.client():   # the host skips for everybody
		return
	if _on and t > 0.5:   # (a key still held down from walking does not count)
		Net.tell(null, "Finale", "net_marc_skip")
		skip()
	elif _cut.is_valid() and _cut.call():
		Net.tell(null, "Finale", "net_marc_cut")

func cut() -> void:   # co-op client: the host has cut the splash
	_cut_asked = true

# ---------- what is written over the picture ----------

func _overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 55
	add_child(layer)
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.size = Vector2(320, 240)
	_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_black)
	for r: Array in [[Rect2(84, 9, 152, 12), Color(0, 0, 0, 0.75)], [Rect2(86, 11, 148, 8), Color(0.18, 0.16, 0.16)], [Rect2(86, 11, 0, 8), Color.WHITE]]:
		var c := ColorRect.new()
		c.position = r[0].position
		c.size = r[0].size
		c.color = r[1]
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(c)
		_bar = c
	_label(layer, Rect2(20, 6, 60, 18), 10, HORIZONTAL_ALIGNMENT_RIGHT).text = "DANGER"
	_num = _label(layer, Rect2(240, 6, 60, 18), 10, HORIZONTAL_ALIGNMENT_LEFT)
	_what = _label(layer, Rect2(10, 23, 300, 16), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_what.add_theme_color_override("font_color", Color(1.0, 0.72, 0.25))
	_line = _label(layer, Rect2(14, 188, 292, 46), 12, HORIZONTAL_ALIGNMENT_CENTER)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_show_meter(before)

func _label(layer: CanvasLayer, r: Rect2, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	layer.add_child(l)
	l.position = r.position
	l.size = r.size
	return l

func _show_meter(v: float) -> void:
	shown = v
	_bar.size.x = 148.0 * clampf(v, 0.0, 100.0) / 100.0
	_bar.color = Color(0.95, 0.75, 0.15).lerp(Color(0.95, 0.14, 0.08), v / 100.0)
	_num.text = "%d %%" % roundi(v)

func _say_line(at: float, kind: String) -> void:
	if _told.is_empty():
		var all: Array = lines[kind]
		var left: Array = all.filter(func(x: String) -> bool: return not _used.has(x))
		_said.append((left if not left.is_empty() else all).pick_random())
		_used[_said[-1]] = true
	var s: String = _said[_next_said]
	_next_said += 1
	say(at, "MARC", s)

func _caption(_big: String, small: String) -> void:
	_line.text = "\"%s\"" % small if small != "" else ""

func _dark(a: float, secs: float) -> void:
	if secs <= 0.0:
		_black.color.a = a
	else:
		create_tween().tween_property(_black, "color:a", a, secs)

# ---------- evicted ----------

func _throw_out() -> void:
	var pic: Texture2D = null
	_black.color.a = 0.0
	if DisplayServer.get_name() != "headless":
		_line.get_parent().visible = false
		await RenderingServer.frame_post_draw
		var img := main.get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			pic = ImageTexture.create_from_image(img)
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var s: Control = Evicted.new()
	s.name = "Splash"
	layer.add_child(s)
	s.cue.connect(func(n: String) -> void: Splash.play_cue(s, n))
	s.play(pic)
	var skipped := [false]
	_cut = func() -> bool:   # the key that skipped the visit does not take this too
		skipped[0] = s.t > 0.8
		return skipped[0]
	while not skipped[0] and not _cut_asked and s.t < s.HOLD:
		_hide_hud()
		await get_tree().process_frame
	_cut = Callable()
	layer.queue_free()
