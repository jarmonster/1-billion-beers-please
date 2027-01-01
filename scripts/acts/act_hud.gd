# HUD of acts 1 and 3 (acts.gd adds it): time left (loud in the last LAST s), the todo list of acts.part, and for the furniture
# (haul.gd) what is carried and where it goes, a meter at the door of a flatmate's room and an outline of the carried piece's place.
# Layer 20: the phone's banner (21) slides over the left side, the list keeps to the right of it.
extends Node

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Catalog = preload("res://scripts/props/catalog.gd")

const TITLES := {1: "GET READY", 3: "CLEAN UP"}
const LIST := Rect2(196, 19, 120, 0)   # under the phone's "n new" pill
const METER := Rect2(4, 46, 116, 0)    # under the phone's banner
const DOOR_R := 2.2                    # m from a store's door: its meter shows
const YELLOW := Color(1.0, 0.82, 0.2)
const GREEN := Color(0.5, 1.0, 0.5)
const RED := Color(1.0, 0.35, 0.28)
const GREY := Color(0.72, 0.72, 0.76)
const PANEL := Color(0.04, 0.02, 0.06, 0.78)

var acts: Node
var layer := CanvasLayer.new()
var _draw_on := Control.new()
var _outline := MeshInstance3D.new()
var _outlined := 0          # id of the piece whose place is shown
var _goal := Vector3.ZERO   # middle of that place
var _todo: Array = []
var _todo_t := 0.0

func setup(a: Node) -> void:
	acts = a
	layer.layer = 20
	add_child(layer)
	_draw_on.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw_on.draw.connect(_paint)
	layer.add_child(_draw_on)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = YELLOW
	m.no_depth_test = true
	m.disable_fog = true
	_outline.material_override = m
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_outline.visible = false
	acts.main.add_child(_outline)
	acts.changed.connect(func() -> void: _todo_t = 0.0)

func _process(dt: float) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	var seen := bool(acts.running)
	if hud != null and hud.get("layer") != null:
		(hud.tickets as Control).visible = false   # no kitchen tickets in these acts
		seen = seen and (hud.layer as CanvasLayer).visible
	layer.visible = seen
	_todo_t -= dt
	if _todo_t <= 0.0:
		_todo_t = 0.25
		_todo = acts.todo()
	_aim_outline()
	_outline.visible = seen and _outlined != 0
	if seen:
		_draw_on.queue_redraw()

# The piece this player carries: leading it, or (co-op) at the other end. 0 = none.
func _mine() -> int:
	var haul: Node = acts.haul
	var lead: int = haul._led_by(Net.me())
	return int(haul.carries[lead].id) if lead != 0 else int(haul.carrying)

func _aim_outline() -> void:
	var haul: Node = acts.haul
	var id := _mine()
	if id != 0 and (haul.pieces[id].goal as Dictionary).is_empty():
		id = 0
	if id == _outlined:
		return
	_outlined = id
	if id == 0:
		return
	var x: Transform3D = haul._goal_xf(haul.pieces[id].goal)
	var s: Vector3 = Catalog.items()[haul.pieces[id].type].size
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for grow: float in [0.0, 0.025]:   # twice: one line is thin at 320x240
		var box := AABB(Vector3(-s.x * 0.5, 0.02, -s.z * 0.5), s).grow(grow)
		for a in 8:
			for bit: int in [1, 2, 4]:
				if a & bit == 0:
					im.surface_add_vertex(box.get_endpoint(a))
					im.surface_add_vertex(box.get_endpoint(a | bit))
	im.surface_end()
	_outline.mesh = im
	_outline.global_transform = x
	_goal = x.origin + Vector3(0, s.y * 0.5, 0)

# ---------- drawing ----------

func _text(at: Vector2, text: String, col := Color.WHITE, px := 8, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var f := ThemeDB.fallback_font
	_draw_on.draw_string_outline(f, at, text, align, width, px, 3, Color.BLACK)
	_draw_on.draw_string(f, at, text, align, width, px, col)

func _width(text: String, px := 8) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

# Words into lines of at most `w` px.
func _wrap(text: String, w: float, px := 8) -> Array[String]:
	var out: Array[String] = [""]
	for word: String in text.split(" "):
		var more := word if out[-1] == "" else out[-1] + " " + word
		if out[-1] != "" and _width(more, px) > w:
			out.append(word)
		else:
			out[-1] = more
	return out

func _box(r: Rect2, edge := Color(1, 1, 1, 0.25), fill := PANEL) -> void:
	_draw_on.draw_rect(r, fill)
	_draw_on.draw_rect(r.grow(-0.5), edge, false, 1.0)

func _paint() -> void:
	var pl: Node3D = Net.who()
	if pl == null:
		return
	var id := _mine()
	var menu: bool = pl._menu_open("phone") or pl._menu_open("inventory")   # they need the left and the bottom
	if _outlined != 0 and not menu:
		_paint_marker(pl)   # first: the panels lie on top of it
	_paint_list()
	if menu:
		return
	if id != 0:
		_paint_carried(id)
	_paint_room(pl)

func _paint_list() -> void:
	var secs := ceili(float(acts.left))
	var clock := "%d:%02d" % [secs / 60, secs % 60]
	var loud: bool = float(acts.left) <= acts.LAST
	var head := 28.0 if loud else 14.0
	var rows: Array = []   # [lines, todo entry]
	var high := head + 3.0
	for t: Dictionary in _todo:   # "What: where" -> what, and under it the place in small (not for a row that is done)
		var text := str(t.text)
		var lines := _wrap(text.get_slice(": ", 0), LIST.size.x - 42.0)
		var place: Array[String] = []
		if text.contains(": ") and int(t.n) < int(t.of):
			place = _wrap(text.get_slice(": ", 1), LIST.size.x - 19.0, 7)
		rows.append([lines, t, place])
		high += 10.0 * lines.size() + 8.0 * place.size() + 1.0
	var r := Rect2(LIST.position + Vector2(Settings.picture(20).end.x - 320.0, 0), Vector2(LIST.size.x, high))
	_box(r)
	var x := r.position.x
	var y := r.position.y
	if loud:
		var beat := int(float(acts.left) * 3.0) % 2 == 0
		_draw_on.draw_rect(Rect2(x, y, r.size.x, head), Color(0.85, 0.05, 0.03) if beat else Color(0.25, 0.02, 0.02))
		_text(Vector2(x, y + 22), clock, Color.WHITE if beat else YELLOW, 22, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var frame := Settings.picture(layer.layer)
		_draw_on.draw_rect(frame.grow(-2.0), Color(1.0, 0.1, 0.05, 0.75 if beat else 0.2), false, 3.0)
	else:
		_draw_on.draw_rect(Rect2(x, y, r.size.x, head), Color(0.2, 0.05, 0.25, 0.9))
		_text(Vector2(x + 4, y + 10), TITLES.get(acts.act, ""), YELLOW)
		_text(Vector2(x, y + 11), clock, Color.WHITE, 12, r.size.x - 4.0, HORIZONTAL_ALIGNMENT_RIGHT)
	y += head + 2.0
	for row: Array in rows:
		var t: Dictionary = row[1]
		var done: bool = int(t.n) >= int(t.of)
		var col := GREEN if done else Color.WHITE
		var tick := Rect2(x + 4, y + 2, 7, 7)
		_draw_on.draw_rect(tick.grow(1), Color.BLACK)
		_draw_on.draw_rect(tick.grow(-0.5), col, false, 1.0)
		if done:
			_draw_on.draw_polyline(PackedVector2Array([tick.position + Vector2(1, 3), tick.position + Vector2(3, 6), tick.position + Vector2(8, -1)]), GREEN, 2.0)
		if int(t.of) > 1:
			_text(Vector2(x, y + 9), "%d/%d" % [t.n, t.of], col, 8, r.size.x - 4.0, HORIZONTAL_ALIGNMENT_RIGHT)
		for line: String in row[0]:
			_text(Vector2(x + 15, y + 9), line, col)
			y += 10.0
		for line: String in row[2]:
			_text(Vector2(x + 15, y + 7), line, GREY, 7)
			y += 8.0
		y += 1.0

# Flatmates' rooms that still take piece `id` (act 1).
func _rooms_for(id: int) -> Array:
	var haul: Node = acts.haul
	return haul.lockable().filter(func(k: String) -> bool:
		return haul.is_store(k) and not haul.locked(k) and haul.fill(k) + int(haul.pieces[id].units) <= 100)

func _paint_carried(id: int) -> void:
	var p: Dictionary = acts.haul.pieces[id]
	var goal: Dictionary = p.goal
	var where := ""
	if goal.is_empty():
		var keys := _rooms_for(id)
		keys.sort_custom(func(a: String, b: String) -> bool: return Rooms.name_of(a) < Rooms.name_of(b))
		where = "No flatmate's room has space" if keys.is_empty() else \
			"Into a flatmate's room: " + ", ".join(keys.map(func(k: String) -> String: return Rooms.name_of(k).trim_prefix("Room ")))
	else:
		where = "Goes to: " + Rooms.words_for(acts.haul._goal_xf(goal).origin + Vector3(0, 0.3, 0))
	var lines := _wrap(where, 180.0)
	var high := 27.0 + 10.0 * lines.size()
	var r := Rect2(66, 189.0 - high + Settings.drop(20, 22), 188, high)
	_box(r, YELLOW)
	_text(Vector2(r.position.x, r.position.y + 12), str(p.name), YELLOW, 11, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	var y := r.position.y + 22.0
	for line: String in lines:
		_text(Vector2(r.position.x, y), line, Color.WHITE, 8, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		y += 10.0
	_text(Vector2(r.position.x, y), "%s: put down" % Settings.key_name("drop"), GREY, 8, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)

# A diamond over the carried piece's place, at the edge of the picture when it is out of sight, with the distance.
func _paint_marker(pl: Node3D) -> void:
	var cam := pl.get("cam") as Camera3D
	if cam == null:
		return
	var far := pl.global_position.distance_to(_goal)
	var at := Settings.on_frame(cam.unproject_position(_goal), layer.layer)
	var behind := cam.is_position_behind(_goal)
	var view := Settings.picture(20)
	var off := behind or not Rect2(view.position.x + 8, 24, view.size.x - 16, 150).has_point(at)
	if off:   # an arrow at the side it lies
		var side := (cam.global_transform.affine_inverse() * _goal).x if behind else at.x - 160.0
		var d := 1.0 if side > 0.0 else -1.0
		at = Vector2(160.0 + (view.size.x * 0.5 - 16.0) * d, 142.0)
		var tri := PackedVector2Array([at + Vector2(-4 * d, -6), at + Vector2(5 * d, 0), at + Vector2(-4 * d, 6)])
		_draw_on.draw_colored_polygon(tri, YELLOW)
		tri.append(tri[0])
		_draw_on.draw_polyline(tri, Color.BLACK, 1.0)
	elif far < 3.0:
		return   # the outline says it
	else:
		var gem := PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 0), at + Vector2(0, 5), at + Vector2(-5, 0)])
		_draw_on.draw_colored_polygon(gem, YELLOW)
		gem.append(gem[0])
		_draw_on.draw_polyline(gem, Color.BLACK, 1.0)
	_text(at + Vector2(-20, 15), "%d m" % roundi(far), YELLOW, 8, 40.0, HORIZONTAL_ALIGNMENT_CENTER)

# The nearest flatmate's room whose door (or floor) the player is at, "" = none.
func _store_at(pl: Node3D) -> String:
	var haul: Node = acts.haul
	var at := pl.global_position
	var here := Rooms.room_at(at + Vector3(0, 0.3, 0))
	if haul.is_store(here):
		return here
	var best := ""
	var near := DOOR_R
	for d: Node3D in get_tree().get_nodes_in_group("house_doors"):
		for k: String in d.rooms:
			var c: Vector3 = d.centre
			var far := Vector2(c.x - at.x, c.z - at.z).length()
			if haul.is_store(k) and far < near and Rooms.level_of(k) == L.level_at(at.y + 0.3):
				near = far
				best = k
	return best

func _paint_room(pl: Node3D) -> void:
	var key := _store_at(pl)
	if key == "":
		return
	var haul: Node = acts.haul
	var fill: int = haul.fill(key)
	var inside: Array = haul.stored(key)
	var names: Array = inside.map(func(id: int) -> String: return str(haul.pieces[id].name))
	var lines: Array[String] = []
	for n: String in names:
		var same := "%dx %s" % [names.count(n), n] if names.count(n) > 1 else n
		if not same in lines:
			lines.append(same)
	if lines.size() > 5:
		lines = lines.slice(0, 4) + (["+%d more" % (lines.size() - 4)] as Array[String])
	var head := "Waiting inside:" if acts.act == 3 else "Inside:"
	if lines.is_empty():
		head = "Nothing inside"
	var r := Rect2(METER.position + Vector2(Settings.picture(20).position.x, 0), Vector2(METER.size.x, 38.0 + 10.0 * lines.size()))
	var shut: bool = haul.locked(key)
	_box(r, RED if fill >= 100 else Color(1, 1, 1, 0.25))
	var x := r.position.x + 4.0
	var y := r.position.y
	_text(Vector2(x, y + 10), Rooms.shown(key), YELLOW)
	if shut:
		_text(Vector2(r.position.x, y + 10), "LOCKED", RED, 8, r.size.x - 4.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var bar := Rect2(x, y + 14, r.size.x - 40.0, 9)
	_draw_on.draw_rect(bar.grow(1), Color.BLACK)
	_draw_on.draw_rect(bar, Color(0.25, 0.22, 0.3))
	_draw_on.draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(fill / 100.0, 0.0, 1.0), bar.size.y)),
		RED if fill >= 100 else (YELLOW if fill >= 60 else GREEN))
	_text(Vector2(r.position.x, y + 22), "%d%%" % fill, Color.WHITE, 8, r.size.x - 4.0, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(x, y + 34), head, GREY)
	for i in lines.size():
		_text(Vector2(x, y + 44 + 10 * i), lines[i], Color.WHITE, 8, r.size.x - 6.0)

func _exit_tree() -> void:
	if is_instance_valid(_outline):
		_outline.queue_free()
