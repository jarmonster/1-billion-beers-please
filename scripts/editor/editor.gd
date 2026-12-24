# Runtime house editor: walls (drag lines), ceiling heights, furniture. Data lives in L.* / Furniture.items statics.
extends Node3D

const L = preload("res://scripts/house_layout.gd")
const Ops = preload("res://scripts/layout_ops.gd")
const Furniture = preload("res://scripts/furniture.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const HouseBuilder = preload("res://scripts/house_builder.gd")
const EdTheme = preload("res://scripts/editor/editor_theme.gd")
const PreviewPanel = preload("res://scripts/editor/preview_panel.gd")
const SNAP := 0.05
const PICK_PX := 14.0

var house: Node3D
var ground: MeshInstance3D
var cam: Camera3D
var level := 1                  # 0..2 floor mode, -1 whole building
var target := Vector3(9, 3, 6.5)
var yaw := 25.0
var pitch := 55.0
var dist := 30.0

var undo: Array = []
var dirty := false
var handles: Array = []         # {"line", "node", "pos"}
var overlay: Node3D             # handles, ghost, selection box (not part of the house)
var ghost: MeshInstance3D
var sel_box: MeshInstance3D
var show_handles := true

var drag_handle := -1
var drag_start_hit := Vector3.ZERO
var drag_to := 0.0
var drag_fid := -1
var drag_off := Vector2.ZERO
var drag_moved := false
var cam_drag := ""              # "orbit" / "pan" when started in 3D
var last_mouse := Vector2.ZERO

var place_type := ""
var place_color: Variant = null
var place_size: Variant = null
var edit_id := -1
var preview: Control
var roof_rows: Array = []        # {"ang": SpinBox, "off": SpinBox}
var roof_mirror: CheckBox
var ui_sel_btns: Array = []
var ui_hint: Label
var last_hint := ""
var sel_id := -1
var color_dirty := false

var ui_level_btns: Array = []
var ui_height: Array = []
var ui_tree: Tree
var ui_color: ColorPickerButton
var ui_info: Label
var ui_msg: Label
var msg_t := 0.0
var saved_scale := {}

func _ready() -> void:
	L.load_data()
	Furniture.load_data()
	var w := get_window()
	saved_scale = {"mode": w.content_scale_mode, "size": w.content_scale_size, "aspect": w.content_scale_aspect}
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	_build_world()
	_build_ui()
	overlay = Node3D.new()
	add_child(overlay)
	set_level(1)

func _exit_tree() -> void:
	var w := get_window()
	if not saved_scale.is_empty():
		w.content_scale_mode = saved_scale.mode
		w.content_scale_size = saved_scale.size
		w.content_scale_aspect = saved_scale.aspect

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_if_dirty()

# ---------- world ----------

func _build_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/night_sky.gdshader")
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.95)
	env.ambient_light_energy = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, -35, 0)
	sun.light_energy = 0.8
	add_child(sun)
	ground = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.16, 0.24, 0.14)
	ground.material_override = gm
	ground.position = Vector3(9, -0.06, 6.5)
	add_child(ground)
	cam = Camera3D.new()
	cam.far = 400.0
	add_child(cam)
	cam.make_current()
	_update_cam()

func rebuild() -> void:
	if house:
		house.queue_free()
		remove_child(house)
	house = HouseBuilder.new()
	house.only_level = level
	house.outdoors = false
	add_child(house)
	for i in ui_height.size():
		ui_height[i].set_value_no_signal(float(L.HEIGHTS[i]))
	_build_overlay()
	_refresh_sel()
	_roof_refresh()

func set_level(l: int) -> void:
	level = l
	target.y = L.base(l) if l >= 0 else 3.0
	_update_cam()
	for i in ui_level_btns.size():
		ui_level_btns[i].set_pressed_no_signal(i == (l if l >= 0 else 3))
	rebuild()

# ---------- camera ----------

func _update_cam() -> void:
	var p := deg_to_rad(pitch)
	var y := deg_to_rad(yaw)
	var dir := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p))
	cam.position = target + dir * dist
	cam.look_at(target, Vector3.UP)

func _ray() -> Array:
	var mp := get_viewport().get_mouse_position()
	return [cam.project_ray_origin(mp), cam.project_ray_normal(mp)]

func _plane_hit(y: float) -> Variant:
	var r := _ray()
	return Plane(Vector3.UP, y).intersects_ray(r[0], r[1])

# ---------- overlay: wall handles, ghost, selection ----------

func _unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.no_depth_test = true
	m.render_priority = 10
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _line_box(ln: Dictionary, value: float, y: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var len: float = float(ln.b) - float(ln.a)
	bm.size = Vector3(0.08, 0.08, len) if ln.axis == "x" else Vector3(len, 0.08, 0.08)
	mi.mesh = bm
	mi.material_override = mat
	var mid: float = (float(ln.a) + float(ln.b)) / 2.0
	mi.position = Vector3(value, y, mid) if ln.axis == "x" else Vector3(mid, y, value)
	return mi

func _handle_y() -> float:
	return L.base(level) + L.wall_h(level) + 0.2 if level >= 0 else 0.4

func _build_overlay() -> void:
	for c in overlay.get_children():
		c.queue_free()
	handles.clear()
	ghost = null
	sel_box = null
	var y := _handle_y()
	if show_handles:
		for ln: Dictionary in Ops.lines(level):
			var col := Color(1.0, 0.55, 0.1) if ln.axis == "x" else Color(0.2, 0.8, 1.0)
			if ln.outer:
				col = Color(1.0, 0.25, 0.25)
			var line_mat := _unshaded(Color(col.r, col.g, col.b, 0.35))
			overlay.add_child(_line_box(ln, ln.value, y, line_mat))
			var mid: float = (float(ln.a) + float(ln.b)) / 2.0
			var pos := Vector3(ln.value, y, mid) if ln.axis == "x" else Vector3(mid, y, ln.value)
			var h := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.2
			sm.height = 0.4
			h.mesh = sm
			h.material_override = _unshaded(col)
			h.position = pos
			overlay.add_child(h)
			handles.append({"line": ln, "node": h, "pos": pos})
	ghost = MeshInstance3D.new()
	ghost.visible = false
	overlay.add_child(ghost)
	sel_box = MeshInstance3D.new()
	var bm := BoxMesh.new()
	sel_box.mesh = bm
	sel_box.material_override = _unshaded(Color(1, 1, 0.2, 0.3))
	sel_box.visible = false
	overlay.add_child(sel_box)

func _pick_handle() -> int:
	var mp := get_viewport().get_mouse_position()
	var best := -1
	var bd := PICK_PX
	for i in handles.size():
		var p: Vector3 = handles[i].pos
		if cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(mp)
		if d < bd:
			bd = d
			best = i
	return best

# ---------- furniture helpers ----------

func _entry(id: int) -> Dictionary:
	for e: Dictionary in Furniture.items:
		if int(e.id) == id:
			return e
	return {}

func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)

func _local_aabb(n: Node3D) -> AABB:
	var ms: Array = []
	_meshes(n, ms)
	var inv := n.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for m: MeshInstance3D in ms:
		var a: AABB = (inv * m.global_transform) * m.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return box

func _refresh_sel() -> void:
	if sel_box == null:
		return
	var n: Node3D = house.furniture.get(sel_id) if house else null
	if sel_id < 0 or n == null or not is_instance_valid(n) or _entry(sel_id).is_empty():
		sel_box.visible = false
		if sel_id >= 0 and (n == null or _entry(sel_id).is_empty()):
			sel_id = -1
		_update_info()
		return
	var a := _local_aabb(n).grow(0.03)
	(sel_box.mesh as BoxMesh).size = a.size
	sel_box.global_transform = n.global_transform * Transform3D(Basis(), a.get_center())
	sel_box.visible = true
	_update_info()

func _update_info() -> void:
	if ui_info == null:
		return
	var e := _entry(sel_id)
	for b: Button in ui_sel_btns:
		b.disabled = e.is_empty()
	if e.is_empty():
		ui_info.text = "Placing: " + str(Catalog.items().get(place_type, {}).get("name", place_type)) if place_type != "" else "Nothing selected"
		ui_color.disabled = true
		return
	var it: Dictionary = Catalog.items().get(e.type, {})
	ui_info.text = "%s  #%d  rot %d" % [it.get("name", e.type), sel_id, int(round(float(e.get("rot_y", 0.0))))]
	ui_color.disabled = not it.get("colorable", false)
	var c: Variant = e.get("color")
	ui_color.color = Color(str(c)) if c != null else it.get("color", Color.WHITE)
	color_dirty = false

func _furniture_hit(from: Vector3, dir: Vector3) -> int:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 500.0)
	var hit := space.intersect_ray(q)
	var best_id := -1
	var best_d := INF
	var block := INF
	if not hit.is_empty():
		var d: float = from.distance_to(hit.position)
		var n: Node = hit.collider
		while n != null and not n.has_meta("fid"):
			n = n.get_parent()
		if n != null:
			best_id = n.get_meta("fid")
			best_d = d
		else:
			block = d
	for id: int in house.furniture:   # decor has no colliders: test mesh AABBs
		var fn: Node3D = house.furniture[id]
		if not is_instance_valid(fn):
			continue
		var ms: Array = []
		_meshes(fn, ms)
		for m: MeshInstance3D in ms:
			var inv := m.global_transform.affine_inverse()
			var lo: Vector3 = inv * from
			var ld: Vector3 = (inv.basis * dir).normalized()
			var p: Variant = m.get_aabb().intersects_ray(lo, ld)
			if p != null:
				var d2: float = from.distance_to(m.global_transform * (p as Vector3))
				if d2 < best_d:
					best_d = d2
					best_id = id
	if best_id >= 0 and best_d <= block + 0.02:
		return best_id
	return -1

func _hit_pos_level() -> Variant:
	# floor mode: point on the level's floor plane; whole mode: physics hit
	if level >= 0:
		var p: Variant = _plane_hit(L.base(level))
		if p == null:
			return null
		return {"pos": p, "level": level}
	var r := _ray()
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(r[0], r[0] + r[1] * 500.0))
	if hit.is_empty():
		return null
	var hp: Vector3 = hit.position
	return {"pos": hp, "level": L.level_at(hp.y)}

func _snap(v: float) -> float:
	return snappedf(v, SNAP)

# Nearest wall face on the level to (x, z): {"x", "z", "rot"} with the item's back flush (3 mm proud) and facing out, or null.
func _wall_snap(x: float, z: float, lvl: int) -> Variant:
	var best: Variant = null
	var best_d := INF
	for w: Array in L.LEVELS[clampi(lvl, 0, L.LEVELS.size() - 1)].walls:
		var th := 0.25 if w[4] == "stucco" else 0.12
		var along_x := absf(float(w[3]) - float(w[1])) < 0.001
		var a := minf(float(w[0]), float(w[2])) if along_x else minf(float(w[1]), float(w[3]))
		var b := maxf(float(w[0]), float(w[2])) if along_x else maxf(float(w[1]), float(w[3]))
		var wc := float(w[1]) if along_x else float(w[0])
		var u := x if along_x else z
		var v := z if along_x else x
		var uc := clampf(u, a, b)
		var d := Vector2(u - uc, v - wc).length()
		if d >= best_d:
			continue
		best_d = d
		var sgn := 1.0 if v >= wc else -1.0
		var off := wc + sgn * (th * 0.5 + 0.003)
		uc = clampf(_snap(u), a, b)
		if along_x:
			best = {"x": uc, "z": off, "rot": 0.0 if sgn > 0.0 else 180.0}
		else:
			best = {"x": off, "z": uc, "rot": 90.0 if sgn > 0.0 else 270.0}
	return best

# ---------- undo / save ----------

func _push() -> void:
	undo.append({"layout": L.to_dict(), "furniture": Furniture.items.duplicate(true)})
	if undo.size() > 100:
		undo.pop_front()
	dirty = true

func _undo() -> void:
	if undo.is_empty():
		_msg("Nothing to undo")
		return
	var s: Dictionary = undo.pop_back()
	L.from_dict(s.layout)
	Furniture.items = s.furniture.duplicate(true)
	rebuild()
	_msg("Undone")

func _save() -> void:
	L.save_data()
	Furniture.save_data()
	dirty = false
	_msg("Saved")

func _save_if_dirty() -> void:
	if dirty:
		_save()

func _leave() -> void:
	_save_if_dirty()
	get_tree().change_scene_to_file("res://scenes/menu.tscn")

func _msg(t: String) -> void:
	if ui_msg:
		ui_msg.text = t
		msg_t = 3.0

# ---------- input ----------

func _zoom(f: float) -> void:
	dist = clampf(dist * f, 3.0, 120.0)
	_update_cam()

func _orbit(d: Vector2) -> void:
	yaw -= d.x * 0.35
	pitch = clampf(pitch + d.y * 0.35, 8.0, 89.0)
	_update_cam()

func _unhandled_input(ev: InputEvent) -> void:
	if preview.visible:
		return
	if ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		get_viewport().gui_release_focus()
		if mb.pressed:
			match mb.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_zoom(0.9)
				MOUSE_BUTTON_WHEEL_DOWN:
					_zoom(1.1)
				MOUSE_BUTTON_RIGHT:
					cam_drag = "orbit"
					last_mouse = mb.position
				MOUSE_BUTTON_MIDDLE:
					cam_drag = "pan"
					last_mouse = mb.position
				MOUSE_BUTTON_LEFT:
					_left_press(mb.double_click)
	elif ev is InputEventMouseMotion:
		var mm: InputEventMouseMotion = ev
		if mm.shift_pressed and cam_drag == "" and drag_handle < 0 and drag_fid < 0:
			_orbit(mm.relative)
	elif ev is InputEventPanGesture:       # trackpad two-finger scroll
		var pg: InputEventPanGesture = ev
		if pg.shift_pressed:
			_orbit(pg.delta * 3.0)
		else:
			_zoom(clampf(1.0 + pg.delta.y * 0.03, 0.7, 1.4))
	elif ev is InputEventMagnifyGesture:   # trackpad pinch
		_zoom(1.0 / clampf((ev as InputEventMagnifyGesture).factor, 0.5, 2.0))
	elif ev is InputEventKey:
		var k: InputEventKey = ev
		if not k.pressed:
			return
		if k.keycode == KEY_EQUAL or k.keycode == KEY_PLUS or k.keycode == KEY_KP_ADD:
			_zoom(0.9)
			return
		if k.keycode == KEY_MINUS or k.keycode == KEY_KP_SUBTRACT:
			_zoom(1.1)
			return
		if k.echo:
			return
		if k.ctrl_pressed or k.meta_pressed:
			if k.keycode == KEY_S:
				_save()
			elif k.keycode == KEY_Z:
				_undo()
			return
		match k.keycode:
			KEY_ESCAPE:
				if place_type != "":
					place_type = ""
					ui_tree.deselect_all()
					_update_info()
				else:
					_leave()
			KEY_Q:
				_rotate_sel(-15.0)
			KEY_E:
				_rotate_sel(15.0)
			KEY_ENTER, KEY_KP_ENTER:
				_edit_sel()
			KEY_DELETE, KEY_BACKSPACE:
				_delete_sel()

func _left_press(double := false) -> void:
	var h := _pick_handle()
	if h >= 0 and place_type == "":
		drag_handle = h
		var hp: Variant = _plane_hit(handles[h].pos.y)
		drag_start_hit = hp if hp != null else handles[h].pos
		drag_to = handles[h].line.value
		return
	if place_type != "":
		_place_at_mouse()
		return
	var r := _ray()
	var id := _furniture_hit(r[0], r[1])
	sel_id = id
	_refresh_sel()
	if id >= 0 and double:
		_edit_sel()
		return
	if id >= 0:
		var e := _entry(id)
		var hp2: Variant = _plane_hit(L.base(int(e.level)))
		if hp2 != null:
			drag_fid = id
			drag_off = Vector2(float(e.pos[0]) - hp2.x, float(e.pos[2]) - hp2.z)
			drag_moved = false

func _place_at_mouse() -> void:
	var hl: Variant = _hit_pos_level()
	if hl == null:
		return
	var p: Vector3 = hl.pos
	_push()
	var e := {"id": Furniture.next_id(), "type": place_type, "level": int(hl.level),
		"pos": [_snap(p.x), 0.0, _snap(p.z)], "rot_y": 0.0, "color": place_color, "size": place_size}
	if Catalog.is_wall(place_type):
		e.pos[1] = Catalog.wall_y(place_type)
		var ws: Variant = _wall_snap(p.x, p.z, int(hl.level))
		if ws != null:
			e.pos[0] = ws.x
			e.pos[2] = ws.z
			e.rot_y = ws.rot
	Furniture.items.append(e)
	Furniture.place(house, e)
	sel_id = int(e.id)
	place_type = ""
	place_color = null
	place_size = null
	ui_tree.deselect_all()
	_refresh_sel()

func _rotate_sel(deg: float) -> void:
	var e := _entry(sel_id)
	if e.is_empty() or Catalog.is_wall(str(e.type)):   # wall items face out of their wall
		return
	_push()
	e["rot_y"] = fposmod(float(e.get("rot_y", 0.0)) + deg, 360.0)
	Furniture.apply_transform(house.furniture[sel_id], e)
	_refresh_sel()

func _delete_sel() -> void:
	var e := _entry(sel_id)
	if e.is_empty():
		return
	_push()
	Furniture.items.erase(e)
	var n: Node = house.furniture.get(sel_id)
	if n and is_instance_valid(n):
		n.queue_free()
	house.furniture.erase(sel_id)
	sel_id = -1
	_refresh_sel()

func _process(dt: float) -> void:
	if msg_t > 0.0:
		msg_t -= dt
		if msg_t <= 0.0:
			ui_msg.text = ""
	var hint := _hint()
	if hint != last_hint:
		last_hint = hint
		ui_hint.text = hint
	var mp := get_viewport().get_mouse_position()
	# camera drags
	if cam_drag != "":
		var btn := MOUSE_BUTTON_RIGHT if cam_drag == "orbit" else MOUSE_BUTTON_MIDDLE
		if Input.is_mouse_button_pressed(btn):
			var d := mp - last_mouse
			last_mouse = mp
			if cam_drag == "orbit":
				yaw -= d.x * 0.35
				pitch = clampf(pitch + d.y * 0.35, 8.0, 89.0)
			else:
				_pan(-d.x * dist * 0.0012, -d.y * dist * 0.0012)
			_update_cam()
		else:
			cam_drag = ""
	# keyboard pan
	var fo := get_viewport().gui_get_focus_owner()
	if not (fo is LineEdit) and not Input.is_key_pressed(KEY_CTRL) and not Input.is_key_pressed(KEY_META):
		var mv := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
		if mv != Vector2.ZERO and not preview.visible:
			_pan(mv.x * dt * dist * 0.6, mv.y * dt * dist * 0.6)
			_update_cam()
	# left drags
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if drag_handle >= 0:
			_finish_wall_drag()
		drag_handle = -1
		drag_fid = -1
	elif drag_handle >= 0:
		_update_wall_drag()
	elif drag_fid >= 0:
		_update_furn_drag()
	if sel_box and sel_box.visible and sel_id >= 0 and house.furniture.has(sel_id) and drag_fid >= 0:
		_refresh_sel()

func _pan(right: float, back: float) -> void:
	var f := Vector3(sin(deg_to_rad(yaw)), 0, cos(deg_to_rad(yaw)))   # horizontal direction from target towards camera
	var r := Vector3(f.z, 0, -f.x)
	target += r * right + f * back
	target.x = clampf(target.x, -30.0, 50.0)
	target.z = clampf(target.z, -30.0, 50.0)

func _update_wall_drag() -> void:
	var hd: Dictionary = handles[drag_handle]
	var ln: Dictionary = hd.line
	var hp: Variant = _plane_hit(hd.pos.y)
	if hp == null:
		return
	var delta: float = (hp.x - drag_start_hit.x) if ln.axis == "x" else (hp.z - drag_start_hit.z)
	drag_to = float(ln.value) + _snap(delta)
	for c in ghost.get_children():
		c.queue_free()
	var g := _line_box(ln, drag_to, hd.pos.y, _unshaded(Color(1, 1, 1, 0.7)))
	ghost.add_child(g)
	ghost.position = Vector3.ZERO
	ghost.visible = true

func _finish_wall_drag() -> void:
	var ln: Dictionary = handles[drag_handle].line
	ghost.visible = false
	var from: float = ln.value
	if absf(drag_to - from) < 0.001:
		return
	_push()
	if Ops.move_line(ln.axis, from, drag_to, level):
		rebuild()
	else:
		undo.pop_back()
		_msg("Rejected: a room or wall would get too small")

func _update_furn_drag() -> void:
	var e := _entry(drag_fid)
	if e.is_empty():
		return
	var hp: Variant = _plane_hit(L.base(int(e.level)))
	if hp == null:
		return
	var nx := _snap(hp.x + drag_off.x)
	var nz := _snap(hp.z + drag_off.y)
	var nrot := float(e.get("rot_y", 0.0))
	if Catalog.is_wall(str(e.type)):
		var ws: Variant = _wall_snap(hp.x, hp.z, int(e.level))
		if ws != null:
			nx = ws.x
			nz = ws.z
			nrot = ws.rot
	if absf(nx - float(e.pos[0])) < 0.001 and absf(nz - float(e.pos[2])) < 0.001 and absf(nrot - float(e.get("rot_y", 0.0))) < 0.01:
		return
	if not drag_moved:
		_push()
		drag_moved = true
	e.pos[0] = nx
	e.pos[2] = nz
	e["rot_y"] = nrot
	Furniture.apply_transform(house.furniture[drag_fid], e)

# ---------- furniture preview / edit ----------

func _edit_sel() -> void:
	var e := _entry(sel_id)
	if e.is_empty():
		return
	edit_id = sel_id
	preview.open(str(e.type), e.get("color"), e.get("size"), "Apply", "Edit")

func _on_preview_ok(type: String, col: Variant, sz: Vector3) -> void:
	var def: Vector3 = Catalog.items().get(type, {}).get("size", sz)
	var size_v: Variant = null if sz.is_equal_approx(def) else [sz.x, sz.y, sz.z]
	var col_v: Variant = null if col == null else "#" + (col as Color).to_html(false)
	if edit_id >= 0:
		var e := _entry(edit_id)
		if not e.is_empty():
			_push()
			e["color"] = col_v
			e["size"] = size_v
			Furniture.place(house, e)
			_refresh_sel()
		edit_id = -1
	else:
		place_type = type
		place_color = col_v
		place_size = size_v
		sel_id = -1
		_refresh_sel()

func _on_preview_cancel() -> void:
	edit_id = -1
	ui_tree.deselect_all()

func _hint() -> String:
	if place_type != "":
		return "Placing %s: click to put it down  |  Esc cancel" % Catalog.items().get(place_type, {}).get("name", place_type)
	if sel_id >= 0:
		return "Selected: drag to move  |  Q/E rotate  |  Enter or double-click to edit  |  Del delete"
	return "Drag a handle to move a wall  |  Right-drag or Shift+move to orbit  |  Scroll, pinch or +/- to zoom  |  WASD pan"

# ---------- roof tab ----------

func _roof_refresh() -> void:
	for i in roof_rows.size():
		var s: Dictionary = Ops.roof_surface(i)
		roof_rows[i].ang.set_value_no_signal(snappedf(float(s.angle), 0.01))
		roof_rows[i].off.set_value_no_signal(snappedf(float(s.offset), 0.01))

func _roof_change(i: int) -> void:
	var was := dirty
	_push()
	if Ops.set_roof_surface(i, roof_rows[i].ang.value, roof_rows[i].off.value, roof_mirror.button_pressed):
		rebuild()
	else:
		undo.pop_back()
		dirty = was
		_roof_refresh()
		_msg("Rejected: that roof shape is not possible")

func _on_tab(idx: int) -> void:
	if idx == 2 and level != -1:
		set_level(-1)    # the roof only builds in the whole-building view

# ---------- UI ----------

func _section(t: String) -> Label:
	var l := Label.new()
	l.text = t.to_upper()
	l.theme_type_variation = "HeadingLabel"
	return l

func _dim(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "DimLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _btn(t: String, cb: Callable, variation := "") -> Button:
	var b := Button.new()
	b.text = t
	if variation != "":
		b.theme_type_variation = variation
	b.pressed.connect(cb)
	return b

func _spin(mn: float, mx: float, arrow: float, suffix: String) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = mn
	sp.max_value = mx
	sp.step = 0.01
	sp.custom_arrow_step = arrow
	sp.suffix = suffix
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return sp

func _tab(tabs: TabContainer, name: String, scroll := true) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var holder: Control = vb
	if scroll:
		var sc := ScrollContainer.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.add_child(vb)
		holder = sc
	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_top", 10)
	mc.add_child(holder)
	mc.name = name
	tabs.add_child(mc)
	return vb

func _build_ui() -> void:
	var cl := CanvasLayer.new()
	add_child(cl)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = EdTheme.build()
	cl.add_child(root)
	# --- top bar
	var top := PanelContainer.new()
	top.anchor_right = 1.0
	top.offset_left = 10
	top.offset_right = -10
	top.offset_top = 10
	root.add_child(top)
	var tb := HBoxContainer.new()
	top.add_child(tb)
	var title := Label.new()
	title.text = "House Editor"
	title.theme_type_variation = "TitleLabel"
	tb.add_child(title)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	tb.add_child(gap)
	var names := ["Ground", "1st floor", "2nd floor", "Whole"]
	for i in 4:
		var b := Button.new()
		b.text = names[i]
		b.toggle_mode = true
		b.pressed.connect(func(): set_level(i if i < 3 else -1))
		tb.add_child(b)
		ui_level_btns.append(b)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb.add_child(sp)
	tb.add_child(_btn("Undo", _undo))
	tb.add_child(_btn("Save", _save, "AccentButton"))
	tb.add_child(_btn("Exit", _leave))
	# --- left panel
	var lp := PanelContainer.new()
	lp.anchor_bottom = 1.0
	lp.offset_left = 10
	lp.offset_right = 372
	lp.offset_top = 74
	lp.offset_bottom = -54
	root.add_child(lp)
	var tabs := TabContainer.new()
	tabs.tab_changed.connect(_on_tab)
	lp.add_child(tabs)
	# Build tab
	var bt := _tab(tabs, "Build")
	bt.add_child(_section("Walls"))
	var hc := CheckButton.new()
	hc.text = "Show wall handles"
	hc.button_pressed = true
	hc.toggled.connect(func(on: bool): show_handles = on; _build_overlay(); _refresh_sel())
	bt.add_child(hc)
	bt.add_child(_dim("Drag a coloured handle to move a wall line. Doors and windows follow."))
	bt.add_child(HSeparator.new())
	bt.add_child(_section("Floor-to-floor height"))
	for i in L.LEVELS.size():
		var hb := HBoxContainer.new()
		var lb := Label.new()
		lb.text = str(L.LEVELS[i].name)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(lb)
		var s2 := _spin(2.2, 6.0, 0.05, " m")
		s2.custom_minimum_size = Vector2(130, 0)
		s2.size_flags_horizontal = Control.SIZE_SHRINK_END
		s2.set_value_no_signal(float(L.HEIGHTS[i]))
		s2.value_changed.connect(func(v: float):
			_push()
			Ops.set_height(i, v)
			rebuild())
		hb.add_child(s2)
		bt.add_child(hb)
		ui_height.append(s2)
	# Furniture tab
	var ft := _tab(tabs, "Furniture", false)
	ft.add_child(_dim("Pick an item to preview it, set size and colour, then click the floor to place it."))
	ui_tree = Tree.new()
	ui_tree.hide_root = true
	ui_tree.columns = 2
	ui_tree.set_column_expand(1, false)
	ui_tree.set_column_custom_minimum_width(1, 125)
	ui_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui_tree.item_selected.connect(func():
		var ti: TreeItem = ui_tree.get_selected()
		ui_tree.deselect_all.call_deferred()
		var t: Variant = ti.get_metadata(0)
		if t == null:
			ti.collapsed = not ti.collapsed
		else:
			_open_new(str(t)))
	ft.add_child(ui_tree)
	var root_item := ui_tree.create_item()
	var cats := {}
	var counts := {}
	var its := Catalog.items()
	for type: String in its:
		var cat: String = its[type].category
		if not cats.has(cat):
			var ci := ui_tree.create_item(root_item)
			ci.set_custom_color(0, EdTheme.ACCENT)
			ci.collapsed = cats.size() > 0
			cats[cat] = ci
			counts[cat] = 0
		counts[cat] += 1
		var ti := ui_tree.create_item(cats[cat])
		ti.set_text(0, str(its[type].name))
		ti.set_metadata(0, type)
		var sz: Vector3 = its[type].size
		ti.set_text(1, "%s×%s×%s" % [snappedf(sz.x, 0.01), snappedf(sz.y, 0.01), snappedf(sz.z, 0.01)])
		ti.set_text_alignment(1, HORIZONTAL_ALIGNMENT_RIGHT)
		ti.set_custom_color(1, EdTheme.TEXT_DIM)
	for cat: String in cats:
		(cats[cat] as TreeItem).set_text(0, "%s  (%d)" % [cat.capitalize(), counts[cat]])
	ft.add_child(_section("Selection"))
	ui_info = Label.new()
	ui_info.text = "Nothing selected"
	ft.add_child(ui_info)
	var crow := HBoxContainer.new()
	ft.add_child(crow)
	ui_color = ColorPickerButton.new()
	ui_color.custom_minimum_size = Vector2(70, 30)
	ui_color.edit_alpha = false
	ui_color.disabled = true
	ui_color.color_changed.connect(_on_color)
	ui_color.popup_closed.connect(func(): color_dirty = false)
	crow.add_child(ui_color)
	crow.add_child(_btn("Default colour", func(): _set_color(null)))
	var arow := HBoxContainer.new()
	ft.add_child(arow)
	for spec: Array in [["Edit", _edit_sel], ["Rotate Q", func(): _rotate_sel(-15.0)], ["Rotate E", func(): _rotate_sel(15.0)], ["Delete", _delete_sel]]:
		var ab := _btn(spec[0], spec[1])
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arow.add_child(ab)
		ui_sel_btns.append(ab)
		ab.disabled = true
	# Roof tab
	var rt := _tab(tabs, "Roof")
	rt.add_child(_dim("Shape each roof surface. Angle is measured from horizontal, offset is the distance from the roof centre."))
	roof_mirror = CheckBox.new()
	roof_mirror.text = "Mirror sides"
	roof_mirror.button_pressed = true
	rt.add_child(roof_mirror)
	var rnames := ["West eave", "West upper", "East upper", "East eave"]
	var cnt: int = Ops.roof_surface_count()
	for i in cnt:
		var card := PanelContainer.new()
		card.theme_type_variation = "Card"
		rt.add_child(card)
		var cv := VBoxContainer.new()
		card.add_child(cv)
		var nl := Label.new()
		nl.text = rnames[i] if cnt == 4 else "Surface %d" % (i + 1)
		nl.theme_type_variation = "HeadingLabel"
		cv.add_child(nl)
		var g := GridContainer.new()
		g.columns = 2
		cv.add_child(g)
		var al := Label.new()
		al.text = "Angle"
		g.add_child(al)
		var asp := _spin(-85.0, 85.0, 0.5, " °")
		g.add_child(asp)
		var ol := Label.new()
		ol.text = "Offset"
		g.add_child(ol)
		var osp := _spin(0.0, 30.0, 0.02, " m")
		g.add_child(osp)
		asp.value_changed.connect(func(_v: float): _roof_change(i))
		osp.value_changed.connect(func(_v: float): _roof_change(i))
		roof_rows.append({"ang": asp, "off": osp})
	rt.add_child(_dim("The roof is only visible in the Whole view, which opens automatically."))
	_roof_refresh()
	# Help tab
	var ht := _tab(tabs, "Help")
	ht.add_child(_section("Camera"))
	ht.add_child(_dim("Right-drag, or hold Shift and move the mouse: orbit\nMiddle-drag or WASD: pan\nScroll wheel, two-finger scroll, pinch or +/-: zoom\nShift + two-finger scroll: orbit"))
	ht.add_child(_section("Editing"))
	ht.add_child(_dim("Drag handles: move walls\nClick furniture: select, drag to move\nQ / E: rotate 15 degrees\nEnter or double-click: edit size and colour\nDel: delete selected"))
	ht.add_child(_section("General"))
	ht.add_child(_dim("Ctrl+Z: undo\nCtrl+S: save\nEsc: cancel placing / leave editor"))
	# --- status bar
	var sbar := PanelContainer.new()
	sbar.anchor_top = 1.0
	sbar.anchor_bottom = 1.0
	sbar.anchor_right = 1.0
	sbar.offset_left = 10
	sbar.offset_right = -10
	sbar.offset_top = -44
	sbar.offset_bottom = -10
	root.add_child(sbar)
	var sh := HBoxContainer.new()
	sbar.add_child(sh)
	ui_hint = Label.new()
	ui_hint.theme_type_variation = "DimLabel"
	ui_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui_hint.clip_text = true
	sh.add_child(ui_hint)
	ui_msg = Label.new()
	ui_msg.add_theme_color_override("font_color", EdTheme.ACCENT)
	sh.add_child(ui_msg)
	# --- preview modal (on top)
	preview = PreviewPanel.new()
	preview.confirmed.connect(_on_preview_ok)
	preview.cancelled.connect(_on_preview_cancel)
	root.add_child(preview)

func _open_new(type: String) -> void:
	edit_id = -1
	place_type = ""
	preview.open(type, null, null, "Place", "New")

func _on_color(c: Color) -> void:
	_set_color("#" + c.to_html(false))

func _set_color(c: Variant) -> void:
	var e := _entry(sel_id)
	if e.is_empty():
		return
	if not color_dirty:
		_push()
		color_dirty = true
	e["color"] = c
	Furniture.place(house, e)
	_refresh_sel()
	color_dirty = true
