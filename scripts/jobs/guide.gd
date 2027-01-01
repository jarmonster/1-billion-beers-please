# The tutorial's guide (module of jobs.gd, only awake with Settings.practice): glowing arrows on the floor that run towards
# the next goal (along the navmesh), a pulsing outline on the thing to use and a label saying which button does it.
# Goals: what `goals` (set by tutorial/coach.gd) returns; else the running job's guide_targets(id), else the enabled hotspot
# nearest its `where`. A goal is a Hotspot, a Node3D carrying hotspots, or {"node": either, "label": text} / {"label": text}.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")

const GLOW := Color(0.25, 1.0, 0.35)
const GAP := 0.55          # m between two arrows
const MAX_ARROWS := 48
const L = preload("res://scripts/house_layout.gd")
const NEAR := 1.8          # m (flat) a hotspot may be from the job's `where`

const OVERLAY := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
void vertex() { VERTEX += NORMAL * 0.012; }
void fragment() { ALBEDO = vec3(0.1, 0.75, 0.15) * (0.25 + 0.25 * sin(TIME * 6.0)); }"

var random := false
var jobs: Node
var goals := Callable()      # -> Array, see above
var targets: Array = []      # resolved: [{"spot": Area3D or null, "label": String}]
var _spots := {}             # every hotspot in the world
var _arrows: MultiMeshInstance3D
var _frames: Array[MeshInstance3D] = []
var _lit: Array = []         # [mesh, its overlay before]
var _lit_for: Area3D = null
var _overlay: ShaderMaterial
var _layer: CanvasLayer
var _label: Label
var _path := PackedVector3Array()
var _t := 0.0
var _clock := 0.0

func setup(j: Node) -> void:
	jobs = j
	if not Settings.practice or Settings.quick or Settings.act != 0:   # (acts 1 and 3 have a list of their own)
		set_process(false)
		return
	get_tree().node_added.connect(_added)
	_scan.call_deferred()
	var sh := Shader.new()
	sh.code = OVERLAY
	_overlay = ShaderMaterial.new()
	_overlay.shader = sh
	_build()

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

# Metres to walk to the current target, INF = there is none (coach.gd: is the player getting anywhere?).
func distance() -> float:
	if _path.size() < 2:
		return INF
	var d := 0.0
	for i in range(1, _path.size()):
		d += _path[i - 1].distance_to(_path[i])
	return d

# Every living hotspot in the world.
func all_spots() -> Array:
	for s: Variant in _spots.keys():
		if not is_instance_valid(s):
			_spots.erase(s)
	return _spots.keys()

func _scan() -> void:
	for n: Node in get_tree().root.find_children("*", "Area3D", true, false):
		_added(n)

func _added(n: Node) -> void:
	if n is Area3D and n.get_script() == Hotspot:
		_spots[n] = true

func _build() -> void:
	var mesh := ArrayMesh.new()   # a flat arrow head pointing -z
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(0, 0, -0.14), Vector3(0.12, 0, 0.08), Vector3(0, 0, 0.01),
		Vector3(0, 0, -0.14), Vector3(0, 0, 0.01), Vector3(-0.12, 0, 0.08)])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var m := _flat(GLOW)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, m)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = MAX_ARROWS
	mm.visible_instance_count = 0
	_arrows = MultiMeshInstance3D.new()
	_arrows.multimesh = mm
	_arrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrows.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 20, 120))
	add_child(_arrows)
	for i in 3:
		var f := MeshInstance3D.new()
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		add_child(f)
		_frames.append(f)
	_layer = CanvasLayer.new()
	_layer.layer = 19
	add_child(_layer)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.7))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.02, 0.08, 0.03, 0.85)
	box.set_content_margin_all(2)
	box.content_margin_left = 4
	box.content_margin_right = 4
	_label.add_theme_stylebox_override("normal", box)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	_layer.add_child(_label)

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# ---------- what to point at ----------

func _player() -> Node3D:
	return Net.who()

# The running job that is the player's to do ("" = none).
func _job() -> String:
	for id: String in jobs.active:
		if not jobs.claimed.has(id):
			return id
	return ""

func _usable(s: Variant) -> bool:
	return is_instance_valid(s) and s.is_inside_tree() and not s.is_queued_for_deletion() and s.collision_layer & Hotspot.LAYER != 0 \
		and (s.get_parent() as Node3D).is_visible_in_tree()

# The enabled hotspot closest to `where`.
func _near(where: Vector3) -> Array:
	var best: Area3D = null
	var bd := INF
	for s: Variant in _spots.keys():
		if not is_instance_valid(s):
			_spots.erase(s)
			continue
		if not _usable(s):
			continue
		var p: Vector3 = _box(s)[0].origin
		var d := Vector2(p.x - where.x, p.z - where.z).length()
		var dy := p.y - where.y
		if d <= NEAR and dy > -0.6 and dy < 2.4 and d + absf(dy) * 0.1 < bd:
			best = s
			bd = d + absf(dy) * 0.1
	return [best] if best != null else []

# Modules of other owners whose default would point at the wrong thing.
func _special(id: String, m: Node) -> Variant:
	match id:
		"restock_bar":
			var s: Node = jobs.modules.get("bar_shift")
			if s != null and s._held_item().begins_with("crate_"):
				return s._counter_spots.slice(0, 1)
		"fridge":
			if m._carrying():
				return [m._spot]
			return m._shelves.slice(0, 1)
		"door_shift":
			if m.running or not is_instance_valid(m._marker):
				return []
			return [m._marker]
	return null

func _wanted() -> Array:
	if goals.is_valid():
		var g: Array = goals.call()
		if not g.is_empty():
			return g
	var id := _job()
	if id == "" or not jobs.modules.has(id):
		return []
	var m: Node = jobs.modules[id]
	var special: Variant = _special(id, m)
	if special != null:
		return special
	if m.has_method("guide_targets"):
		return m.guide_targets(id)
	var where: Vector3 = jobs.active[id].where
	return [] if where == Vector3.INF else _near(where)

# A goal -> {"spot": hotspot or null, "label"}; [] entries for what is gone.
func _resolve(g: Variant) -> Dictionary:
	var label := ""
	var node: Variant = g
	if g is Dictionary:
		label = str(g.get("label", ""))
		node = g.get("node")
	var spot: Area3D = null
	if is_instance_valid(node):
		if node is Area3D and node.get_script() == Hotspot:
			spot = node
		else:
			for c: Node in (node as Node).find_children("*", "Area3D", true, false):
				if c.get_script() == Hotspot and _usable(c):
					spot = c
					break
	if spot != null and not _usable(spot):
		spot = null
	if spot != null and label == "":
		var hint := str(spot.hint)
		if hint.begins_with("Hands full"):
			spot = null
			label = Settings.pad("%s: put down what you carry" % Settings.key_name("drop"), "SWIPE DOWN: put away what you carry")
		elif hint.ends_with("(hold click)"):
			label = Settings.pad("HOLD LEFT CLICK: ", "HOLD STILL: ") + hint.trim_suffix(" (hold click)")
		else:
			label = Settings.pad("LEFT CLICK", "TAP") + (": " + hint if hint != "" else "")
	return {} if spot == null and label == "" else {"spot": spot, "label": label}

# [global transform of the click box (centre), size]
func _box(s: Area3D) -> Array:
	for c: Node in s.get_children():
		if c is CollisionShape3D and c.shape is BoxShape3D:
			return [(c as CollisionShape3D).global_transform, (c.shape as BoxShape3D).size]
	return [s.global_transform, Vector3.ONE * 0.4]

# ---------- highlight ----------

# Corner brackets round the click box.
func _frame(f: MeshInstance3D, s: Area3D) -> void:
	var box := _box(s)
	var size: Vector3 = box[1]
	if f.get_meta("size", Vector3.ZERO) != size:
		f.set_meta("size", size)
		var st := preload("res://scripts/merge.gd").new()
		var h := size * 0.5 + Vector3.ONE * 0.02
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var at := Vector3(sx, sy, sz) * h
					for axis in 3:
						var d := Vector3.ONE * 0.018
						d[axis] = minf(size[axis] * 0.3, 0.14)
						var mid := at
						mid[axis] -= signf(at[axis]) * d[axis] * 0.5
						var bm := BoxMesh.new()
						bm.size = d
						st.add(bm, Transform3D(Basis(), mid))
		var mesh := st.commit()
		var m := _flat(GLOW)
		m.no_depth_test = true
		m.render_priority = 10
		mesh.surface_set_material(0, m)
		f.mesh = mesh
	f.global_transform = box[0]
	f.scale = Vector3.ONE * (1.0 + 0.04 * sin(_clock * 6.0))
	f.visible = true

func _unlight() -> void:
	for e: Array in _lit:
		if is_instance_valid(e[0]):
			e[0].material_overlay = e[1]
	_lit.clear()
	_lit_for = null

# The meshes inside the click box glow.
func _light(s: Area3D) -> void:
	if s == _lit_for:
		return
	_unlight()
	_lit_for = s
	if s == null:
		return
	var box := _box(s)
	var inv: Transform3D = (box[0] as Transform3D).affine_inverse()
	var half: Vector3 = (box[1] as Vector3) * 0.5 + Vector3.ONE * 0.12
	var longest: float = maxf((box[1] as Vector3).x, maxf((box[1] as Vector3).y, (box[1] as Vector3).z)) * 1.5
	var root := s.get_parent()
	for _up in 2:
		var list: Array = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			list.append(root)
		for mi: MeshInstance3D in list:
			if mi.mesh == null or not mi.is_visible_in_tree():
				continue
			var bb := mi.global_transform * mi.get_aabb()
			var c := inv * bb.get_center()
			if absf(c.x) <= half.x and absf(c.y) <= half.y and absf(c.z) <= half.z and bb.get_longest_axis_size() <= longest:
				_lit.append([mi, mi.material_overlay])
				mi.material_overlay = _overlay
		if not _lit.is_empty() or _up == 1:
			return
		root = root.get_parent()

# ---------- the path ----------

func _find_path(to: Vector3) -> void:
	var p := _player()
	var map: RID = (p as Node3D).get_world_3d().navigation_map
	_path = NavigationServer3D.map_get_path(map, NavigationServer3D.map_get_closest_point(map, p.global_position),
		NavigationServer3D.map_get_closest_point(map, to), true)

func _draw_path() -> void:
	var mm := _arrows.multimesh
	var n := 0
	var next := 0.8 + fposmod(_clock * 1.1, GAP)   # none right at the feet
	var walked := 0.0
	for i in range(1, _path.size()):
		var a := _path[i - 1]
		var b := _path[i]
		var d := a.distance_to(b)
		var flat := Vector3(b.x - a.x, 0, b.z - a.z)
		while d > 0.001 and next <= walked + d and n < MAX_ARROWS and flat.length() > 0.01:
			var at := a.lerp(b, (next - walked) / d) + Vector3(0, 0.12, 0)
			mm.set_instance_transform(n, Transform3D(Basis.looking_at(b - a, Vector3.UP), at))
			n += 1
			next += GAP
		walked += d
	mm.visible_instance_count = n

# ---------- every frame ----------

func _hide() -> void:
	_arrows.multimesh.visible_instance_count = 0
	for f in _frames:
		f.visible = false
	_label.visible = false
	_unlight()

func _process(dt: float) -> void:
	_clock += dt
	var p := _player()
	var party := get_tree().get_first_node_in_group("party")
	if p == null or jobs.busy or (party != null and party.stage != ""):
		_hide()
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.25
		targets = []
		var where := Vector3.INF
		for g: Variant in _wanted():
			var r := _resolve(g)
			if not r.is_empty():
				targets.append(r)
		if not targets.is_empty() and targets[0].spot != null:
			where = (_box(targets[0].spot)[0] as Transform3D).origin
		elif _job() != "" and (targets.is_empty() or targets[0].label == ""):
			where = jobs.active[_job()].where
		if where == Vector3.INF:
			_path = PackedVector3Array()
		else:
			where.y = L.base(L.level_at(where.y)) + 0.1   # the floor the thing is on, never the player's: else no stairs
			_find_path(where)
	_draw_path()
	var spot: Area3D = null
	for i in _frames.size():
		var s: Variant = targets[i].spot if i < targets.size() else null
		if is_instance_valid(s) and _usable(s):
			_frame(_frames[i], s)
			if spot == null:
				spot = s
		else:
			_frames[i].visible = false
	_light(spot)
	_place_label(p)

func _place_label(p: Node3D) -> void:
	var phone := jobs.get_node_or_null("phone")
	var cam := p.get("cam") as Camera3D
	if targets.is_empty() or cam == null or not cam.current or (phone != null and phone.open):
		_label.visible = false
		return
	var t: Dictionary = targets[0]
	var text := str(t.label)
	var at := Vector2(160, 150)   # no object: under the crosshair
	var view := Settings.picture(19)
	if is_instance_valid(t.spot):
		var box := _box(t.spot)
		var top: Vector3 = (box[0] as Transform3D).origin + Vector3(0, (box[1] as Vector3).y * 0.5 + 0.12, 0)
		var local := cam.global_transform.affine_inverse() * top
		var seen := Settings.on_frame(cam.unproject_position(top), 19) if local.z < -0.1 else Vector2(-1, -999)
		if Rect2(view.position.x + 20, view.position.y + 20, view.size.x - 40, view.size.y - 50).has_point(seen):
			at = seen
		else:   # out of view: at the edge it is beyond
			text = ("< " + text) if local.x < 0.0 else (text + " >")
			at = Vector2(view.position.x if local.x < 0.0 else view.end.x, 150)
	_label.text = text
	_label.reset_size()
	var size := _label.get_minimum_size()
	_label.position = Vector2(clampf(at.x - size.x * 0.5, view.position.x + 2, view.end.x - 2 - size.x), clampf(at.y - size.y, view.position.y + 48, view.end.y - 52)).floor()
	_label.visible = true

func _exit_tree() -> void:
	_unlight()
