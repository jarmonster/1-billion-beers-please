# "You found an item": the camera swings out of the player's eyes to their own character, who turns round and thrusts
# the thing up over their head; golden rays, sparkles, a small fanfare and a typed line. Full once per night and item,
# then a short version. Jump / Enter / click ends it (not in the first SKIP_FROM s). Lives under the current scene and
# puts everything back when it leaves the tree. No free stage: only the sound and the text.
#   const ItemGet = preload("res://scripts/jobs/item_get.gd")
#   ItemGet.show(get_tree(), prop_node, "KITCHEN KEY", lines)   ItemGet.put_back(get_tree())
# prepare(host, stage) while the house loads: the avatar with the proud face waits hidden under `host` for every show, and
# what has to be compiled for the picture is drawn once in `stage` (warm_up.gd). Without it: made on the spot.
# prop_node: its meshes are copied and enlarged. Optional metas on it: "item_get_basis" (Basis, how it is held up) and
# "item_get_grip" (Vector3, where the hand closes; else bottom middle);
# "item_get_xf" (Transform3D, unfolds or shrinks a part) on a mesh.
extends Node

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Faces = preload("res://scripts/character/faces.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const Sfx = preload("res://scripts/sfx.gd")

const STAGE := "item_get"
const FULL := {"swing": 0.12, "there": 0.8, "thrust": 0.85, "back": 2.85, "end": 3.2, "cps": 55.0, "text": 1.2}
const SHORT := {"swing": 0.0, "there": 0.3, "thrust": 0.3, "back": 0.97, "end": 1.2, "cps": 220.0, "text": 0.34}
const SKIP_FROM := 0.5
const QUIET := 0.3           # s without a press before jump / Enter / click reach the game again
const BIG := 0.6            # longest side of the raised item, m
const RATE := 22050
const DUCK := ["crowd", "attic", "room5"]
const RAYS := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform vec3 star;   // the avatar's feet
uniform vec3 prize;  // the middle of the raised item
uniform float k = 0.0;
uniform float t = 0.0;
void fragment() {
	// over the walls, never over the star (a column round them) or what they hold up (a ball round it)
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	if ((length(w.xz - star.xz) < 0.36 && w.y > star.y + 0.03 && w.y < star.y + 2.0) || distance(w, prize) < 0.36) discard;
	vec2 p = UV - 0.5;
	float r = length(p) * 2.0;
	float a = atan(p.y, p.x);
	float ray = step(0.45, sin(a * 11.0 + t * 1.6)) * 0.75 + step(0.6, sin(a * 7.0 - t * 1.1)) * 0.45;
	float fade = 1.0 - smoothstep(0.25, 1.0, r);
	float glow = 1.0 - smoothstep(0.0, 0.45, r);
	vec3 gold = mix(vec3(1.0, 0.62, 0.08), vec3(1.0, 0.95, 0.62), glow);
	float al = clamp(ray * fade + glow * 0.8, 0.0, 1.0);
	// a ring of dusk round the gold: the rest of the world steps back
	float dusk = smoothstep(0.1, 0.55, r) * (1.0 - smoothstep(0.8, 1.0, r)) * 0.55;
	ALBEDO = mix(vec3(0.03, 0.01, 0.06), gold, al / max(al + dusk, 0.001));
	ALPHA = clamp(al + dusk * (1.0 - al), 0.0, 1.0) * k;
}"

static var _ray_shader: Shader            # kept: a new one would be compiled again at every show
static var _double: CharacterBody3D       # the avatar, waiting

var _tree: SceneTree
var _tl := FULL
var _t := 0.0
var _player: CharacterBody3D
var _party: Node
var _was_frozen := false
var _me: CharacterBody3D
var _cam: Camera3D
var _item: Node3D
var _rays: MeshInstance3D
var _ray_mat: ShaderMaterial
var _light: OmniLight3D
var _layer: CanvasLayer
var _bars: Array[ColorRect] = []
var _box: Panel
var _lines: Array[RichTextLabel] = []
var _spark: Control
var _sound: AudioStreamPlayer
var _hidden: Array = []      # nodes this made invisible
var _ducked := {}            # bus -> its volume before
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _mid := Vector3.ZERO     # bezier control of the swing
var _pivot := Vector3.ZERO
var _fov := 55.0
var _yaw := 0.0              # the avatar facing the camera
var _size := 1.0             # smaller under a low ceiling
var _over := false           # the picture is gone, only the input is still swallowed
var _quiet := 0.0
var _last_press := -9.0

# ---------- entry points ----------

static func show(tree: SceneTree, prop_node: Node3D, item_name: String, lines: Array) -> void:
	var scene := tree.current_scene
	if scene == null:
		return
	var party := tree.get_first_node_in_group("party")
	var night: Node = party if party != null else scene
	var seen := "item_get_" + item_name.validate_node_name().replace(" ", "_")
	var first := not night.has_meta(seen)
	var line: String = "" if lines.is_empty() else str(lines.pick_random())
	var me: Node = load("res://scripts/jobs/item_get.gd").new()
	if not me._may_stage(tree, party):
		me.free()
		_play(scene, "short", -6.0)
		var jobs := tree.get_first_node_in_group("jobs")
		var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
		if hud != null:
			hud.flash("You got the %s!\n%s" % [item_name, line], 3.5)
		return
	night.set_meta(seen, true)   # only a scene that was shown counts
	me.process_priority = 20   # after the avatar has posed
	scene.add_child(me)
	me._begin(tree, party, prop_node, item_name, line, first)

# The small confirmation for giving it back: the jingle backwards.
static func put_back(tree: SceneTree) -> void:
	if tree.current_scene != null:
		_play(tree.current_scene, "back", -9.0)

func _may_stage(tree: SceneTree, party: Node) -> bool:
	var pl: CharacterBody3D = tree.get_first_node_in_group("player")
	if pl == null or bool(pl.get("frozen")) or bool(pl.get("noclip")) or pl.get("cam") == null:
		return false
	var jobs := tree.get_first_node_in_group("jobs")
	if jobs != null and (bool(jobs.get("busy")) or bool(jobs.get("locked"))):
		return false
	return party == null or party.hands_free()

# ---------- ahead of time ----------

static func prepare(host: Node, stage: Node) -> void:
	_cast(host)
	var rays := MeshInstance3D.new()
	rays.mesh = QuadMesh.new()
	rays.material_override = _ray_material()
	(rays.material_override as ShaderMaterial).set_shader_parameter("k", 1.0)
	stage.add_child(rays)
	var box := _text_box()
	stage.add_child(box)
	for l: RichTextLabel in _text_lines(box, "KITCHEN KEY", "..."):
		l.visible_characters = -1

# The avatar of this round, hidden under `host`.
static func _cast(host: Node) -> CharacterBody3D:
	var me: CharacterBody3D = Character.new()
	me.visible = false
	host.add_child(me)
	me.setup(Templates.avatar())
	me.set_physics_process(false)
	me.collision_layer = 0
	me.collision_mask = 0
	me.remove_from_group("characters")
	me.process_mode = Node.PROCESS_MODE_DISABLED
	_proud_face(me)
	_double = me
	return me

static func _ray_material() -> ShaderMaterial:
	if _ray_shader == null:
		_ray_shader = Shader.new()
		_ray_shader.code = RAYS
	var m := ShaderMaterial.new()
	m.shader = _ray_shader
	return m

# ---------- setting up ----------

func _begin(tree: SceneTree, party: Node, prop: Node3D, item_name: String, line: String, first: bool) -> void:
	_tree = tree
	_party = party
	if _party != null:
		_party.take_stage(STAGE)
	_tl = FULL if first else SHORT
	_player = tree.get_first_node_in_group("player")
	_was_frozen = _player.frozen
	_player.frozen = true
	_from = _player.cam.global_transform
	_pivot = _player.global_position
	_make_avatar()
	_make_item(prop)
	_frame()
	_make_stage()
	_make_hud(item_name, line)
	_hide_hud()
	_duck()
	_sound = _play(self, "full" if first else "short", -5.0)
	_cam = Camera3D.new()
	_cam.near = 0.05
	add_child(_cam)
	_cam.global_transform = _from
	_cam.fov = _player.cam.fov
	_cam.current = true
	_player.cam.visible = false   # arms and whatever they carry
	_step()

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	q.exclude = [_player.get_rid()]
	q.hit_from_inside = false
	return _player.get_world_3d().direct_space_state.intersect_ray(q)

# Metres from a towards b before something solid (the whole way if nothing).
func _free_way(a: Vector3, b: Vector3) -> float:
	var hit := _ray(a, b)
	return a.distance_to(b) if hit.is_empty() else a.distance_to(hit.position)

func _make_avatar() -> void:
	# a step off the wall or the fridge, so the arms have room
	var at := _pivot
	for i in 8:
		var dir := Vector3(sin(TAU * i / 8.0), 0, cos(TAU * i / 8.0))
		var from := _pivot + Vector3(0, 1.1, 0)
		var free := _free_way(from, from + dir * 0.5)
		if free < 0.5:
			at -= dir * (0.5 - free) * 0.8
	_pivot = at
	if is_instance_valid(_double) and _double.is_inside_tree() and not _double.is_queued_for_deletion() and is_same(_double.template, Templates.avatar()):
		_me = _double
	else:
		_me = _cast(self)
	_me.process_mode = Node.PROCESS_MODE_INHERIT
	_me.global_position = _pivot
	_me.visible = false

# The avatar's own face with a big grin, one raised brow and smug eyes, painted over a copy of the atlas.
static func _proud_face(me: Node3D) -> void:
	var img := Faces.atlas().get_image()
	var st := img.get_width()
	var d := img.get_data()
	var f := int(float(Templates.avatar().get("face_id", 0.0)))
	for area: Array in [[2, 10, 3, 9, [5]], [3, 10, 8, 13, [2, 6, 7, 8]], [0, 8, 24, 30, [8, 9, 10, 16]]]:   # columns, rows, codes
		for r in range(area[2], area[3]):
			for c in range(area[0], area[1]):
				for x: int in [16 + c, 15 - c]:
					var i := r * st + f * Faces.W + x
					if int(d[i]) in area[4]:
						d[i] = 0
	Faces._patch(d, f, st, Faces.MOUTHS[6], 0, 24)
	Faces._patch(d, f, st, Faces.BROWS[2], 2, 3)
	Faces._patch(d, f, st, Faces.EYES[3], 3, 8)
	me.mat.set_shader_parameter("faces", ImageTexture.create_from_image(Image.create_from_data(st, img.get_height(), false, Image.FORMAT_R8, d)))

# A copy of the prop's meshes, enlarged; origin at the bottom middle (where the hand is).
func _make_item(prop: Node3D) -> void:
	_item = Node3D.new()
	add_child(_item)
	var turn := Node3D.new()
	_item.add_child(turn)
	turn.basis = prop.get_meta("item_get_basis", Basis.IDENTITY)
	var meshes: Array = prop.find_children("*", "MeshInstance3D", true, false)
	if prop is MeshInstance3D:
		meshes.append(prop)
	var box := AABB()
	for i in meshes.size():
		var m: MeshInstance3D = meshes[i]
		var x := Transform3D.IDENTITY
		var n: Node3D = m
		while n != prop:
			x = n.transform * x
			n = n.get_parent()
		var c := MeshInstance3D.new()
		c.mesh = m.mesh
		c.material_override = m.material_override
		c.transform = m.get_meta("item_get_xf", Transform3D.IDENTITY) * x
		turn.add_child(c)
		var b: AABB = Transform3D(turn.basis) * c.transform * c.mesh.get_aabb()
		box = b if i == 0 else box.merge(b)
	var k := BIG / maxf(maxf(box.size.x, box.size.y), 0.01)
	turn.basis = turn.basis.scaled(Vector3.ONE * k)
	var grip := Vector3(box.get_center().x, box.position.y, box.get_center().z) * k
	if prop.has_meta("item_get_grip"):   # where the hand closes, prop coordinates
		grip = turn.basis * (prop.get_meta("item_get_grip") as Vector3)
	turn.position = -grip
	_item.visible = false

# Where the camera ends up: the side of the avatar with the most room, behind the player if it can.
func _frame() -> void:
	var ceiling := _free_way(_pivot + Vector3(0, 1.2, 0), _pivot + Vector3(0, 3.4, 0)) + 1.2
	_size = clampf((ceiling - 1.95) / 0.65, 0.6, 1.0)
	var back := _player.global_basis.z
	back.y = 0.0
	back = back.normalized()
	var eye := _pivot + Vector3(0, 1.5, 0)
	var best := back
	var best_d := 0.8
	var best_score := -INF
	var turn := 0.0
	for a: float in [0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1, 1.6, -1.6, 2.2, -2.2, PI]:
		var dir := back.rotated(Vector3.UP, a)
		var d := minf(_free_way(eye, _pivot + dir * 2.6 + Vector3(0, 1.1, 0)) - 0.25, 2.15)
		var at := _pivot + dir * maxf(d, 0.5) + Vector3(0, 1.12, 0)
		var seen := 0   # head, raised hand, item, knees
		for p: Vector3 in [Vector3(0, 1.7, 0), Vector3(0, 1.95, 0), Vector3(0, 1.95 + 0.45 * _size, 0), Vector3(0, 0.7, 0)]:
			if _ray(at, _pivot + p).is_empty():
				seen += 1
		var score := minf(d, 2.15) * 2.0 + seen - absf(a) * 0.12
		if score > best_score + 0.001:
			best_score = score
			best = dir
			best_d = maxf(d, 0.6)
			turn = a
	var pos := _pivot + best * best_d + Vector3(0, 1.12, 0)
	_fov = clampf(rad_to_deg(2.0 * atan(1.08 / best_d)), 45.0, 90.0)
	_to = Transform3D(Basis.looking_at(_pivot + Vector3(0, 1.72, 0) - pos), pos)
	_yaw = atan2(best.x, best.z)
	# round the head, not through it
	var side := back.rotated(Vector3.UP, turn * 0.5 if absf(turn) > 0.5 else 0.45)
	if absf(turn) <= 0.5 and _free_way(eye, eye + side * 0.9) < 0.8:
		side = back.rotated(Vector3.UP, -0.45)
	var r := clampf(_free_way(eye, eye + side * 1.6) - 0.2, 0.2, 1.3)
	_mid = _pivot + side * r + Vector3(0, 1.55, 0)

func _make_stage() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(3.4, 3.4) * _size
	_ray_mat = _ray_material()
	_ray_mat.set_shader_parameter("star", _pivot)
	_rays = MeshInstance3D.new()
	_rays.mesh = quad
	_rays.material_override = _ray_mat
	_rays.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rays)
	_rays.visible = false
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.86, 0.55)
	_light.omni_range = 2.6
	_light.light_energy = 0.0
	add_child(_light)
	var dir := Vector3(sin(_yaw), 0, cos(_yaw))
	_light.global_position = _pivot + dir * minf(0.9, _to.origin.distance_to(_pivot) * 0.6) + Vector3(0, 2.0, 0)

func _rect(pos: Vector2, size: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(r)
	return r

func _make_hud(item_name: String, line: String) -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_spark = Control.new()
	_spark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spark.draw.connect(_draw_sparks)
	_layer.add_child(_spark)
	_bars = [_rect(Vector2.ZERO, Vector2(320, 14), Color.BLACK), _rect(Vector2(0, 240), Vector2(320, 14), Color.BLACK)]
	_box = _text_box()
	_box.visible = false
	_layer.add_child(_box)
	_lines = _text_lines(_box, item_name, line)

static func _text_box() -> Panel:
	var box := Panel.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.02, 0.09, 0.93)
	style.border_color = Color(0.95, 0.74, 0.22)
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	style.anti_aliasing = false
	box.add_theme_stylebox_override("panel", style)
	box.position = Vector2(12, 180)
	box.size = Vector2(296, 44)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box

static func _text_lines(box: Panel, item_name: String, line: String) -> Array[RichTextLabel]:
	var out: Array[RichTextLabel] = []
	var texts := ["[center]You got the [color=#ffd24a]%s[/color]![/center]" % item_name, "[center][color=#b9b4d6]%s[/color][/center]" % line]
	for i in 2:
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.scroll_active = false
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
		l.position = Vector2(2, 6 if i == 0 else 25)
		l.size = Vector2(292, 17)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("normal_font_size", 11 if i == 0 else 8)
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 3)
		l.text = texts[i]
		if i == 1 and ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > 284.0:   # two lines
			l.autowrap_mode = TextServer.AUTOWRAP_WORD
			l.position.y = 19
			l.size.y = 24
		l.visible_characters = 0
		box.add_child(l)
		out.append(l)
	return out

func _hide(n: Node) -> void:
	if n.visible:
		n.visible = false
		_hidden.append(n)

func _hide_hud() -> void:
	var jobs := _tree.get_first_node_in_group("jobs")
	if jobs != null:
		for c: CanvasLayer in jobs.find_children("*", "CanvasLayer", true, false):
			_hide(c)
	var feedback := _tree.root.get_node_or_null("Feedback")
	if feedback != null and feedback.get("layer") is CanvasLayer:
		_hide(feedback.layer)

func _duck() -> void:
	for bus: String in DUCK:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			_ducked[bus] = AudioServer.get_bus_volume_db(i)
			AudioServer.set_bus_volume_db(i, float(_ducked[bus]) - 14.0)

# Guests walk on; whoever is between the camera and the star is not in the picture meanwhile.
func _clear_view() -> void:
	var a := Vector2(_cam.global_position.x, _cam.global_position.z)
	var b := Vector2(_pivot.x, _pivot.z)
	var in_way := func(p: Vector3, wide: float) -> bool:
		var q := Vector2(p.x, p.z)
		return absf(p.y - _pivot.y) < 2.0 and (q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < wide or q.distance_to(a) < 0.9)
	for group: String in ["guests", "characters"]:
		for n: Node in _tree.get_nodes_in_group(group):
			if n != _me and n is Node3D and n.visible and in_way.call(n.global_position, 0.65):
				_hide(n)
				for item: String in ["held", "held_l"]:   # what they hold is not their child
					if n.get(item) is Node3D and is_instance_valid(n.get(item)):
						_hide(n.get(item))
	var crowd := _tree.get_first_node_in_group("crowd")
	var field: Variant = crowd.get("field") if crowd != null else null
	if field != null and field.extras != null and field.extras.visible:   # the extras are one mesh: all or none
		for i in field.pos.size():
			if field.gone[i] == 0 and in_way.call(field.pos[i], 0.65):
				_hide(field.extras)
				break

# ---------- every frame ----------

func _process(dt: float) -> void:
	if _over:
		var held: bool = Settings.down("jump") or Input.is_key_pressed(KEY_ENTER) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		_quiet = 0.0 if held else _quiet + dt
		if _quiet >= QUIET:
			queue_free()
		return
	_t += dt
	if _party != null and is_instance_valid(_party) and str(_party.stage) != STAGE and not _party.hands_free():   # somebody needs the stage after all
		_t = _tl.end
	if _t >= float(_tl.end):
		_finish()
		return
	_step()

static func _ease(k: float) -> float:
	return smoothstep(0.0, 1.0, clampf(k, 0.0, 1.0))

func _step() -> void:
	var t := _t
	var out := _ease((t - _tl.swing) / (_tl.there - _tl.swing)) * (1.0 - _ease((t - _tl.back) / (_tl.end - _tl.back)))
	var back: bool = t >= float(_tl.back)
	var home: Transform3D = _player.cam.global_transform if back and is_instance_valid(_player) else _from
	var eye := _pivot + Vector3(0, 1.55, 0)
	var pos := home.origin.bezier_interpolate(home.origin.lerp(_mid, 0.9), _to.origin.lerp(_mid, 0.6), _to.origin, out)
	var free := _free_way(eye, pos)
	if free < eye.distance_to(pos) - 0.01:   # never in a wall
		pos = eye + (pos - eye).normalized() * maxf(free - 0.12, 0.0)
	var q := home.basis.get_rotation_quaternion().slerp(_to.basis.get_rotation_quaternion(), _ease(out * 1.15))
	# a punch in on the thrust, then a slow push while he holds it
	var since := t - float(_tl.thrust)
	var fov := lerpf(_player.cam.fov, _fov, out)
	if since > 0.0:
		fov += (-6.0 * exp(-since * 9.0) * minf(since * 14.0, 1.0) - minf(since, 2.0) * 1.3) * out
	_cam.global_transform = Transform3D(Basis(q), pos)
	_cam.fov = fov
	_pose(t, since)
	var near := Vector2(pos.x - _pivot.x, pos.z - _pivot.z).length()
	_me.visible = near > 0.42
	if _me.visible:
		_me.set_ghost(1.0 - _ease((near - 0.42) / 0.35))
	_item.visible = _me.visible and near > 0.6 and t < float(_tl.back) + 0.15
	_place_item(since)
	var lit := _ease(since / 0.18) * (1.0 - _ease((t - _tl.back) / 0.15))
	_light.light_energy = 0.35 * out + 0.9 * lit
	_rays.visible = lit > 0.01
	if _rays.visible:
		var dir := Vector3(sin(_yaw), 0, cos(_yaw))
		_rays.global_position = _pivot - dir * 0.24 + Vector3(0, 1.95 + 0.2 * _size, 0)
		_rays.rotation.y = _yaw
		_rays.scale = Vector3.ONE * (0.35 + 0.65 * _ease(since / 0.25))
		_ray_mat.set_shader_parameter("k", lit)
		_ray_mat.set_shader_parameter("t", t)
		_ray_mat.set_shader_parameter("prize", _item.global_position + Vector3(0, BIG * 0.45 * _size, 0))
	var bar := _ease(t / 0.2) * (1.0 - _ease((t - _tl.back) / (_tl.end - _tl.back)))
	var view := Settings.picture(30)
	for b: ColorRect in _bars:
		b.position.x = view.position.x
		b.size.x = view.size.x
	_bars[0].position.y = view.position.y - 14.0 + 14.0 * bar
	_bars[1].position.y = view.end.y - 14.0 * bar
	var typing: float = t - float(_tl.text)
	_box.visible = typing >= 0.0 and t < float(_tl.back) + 0.2
	_box.position.y = 180.0 + roundf(14.0 * (1.0 - _ease(typing / 0.12)))
	_box.modulate.a = 1.0 - _ease((t - _tl.back) / 0.2)
	var chars := int(maxf(typing, 0.0) * float(_tl.cps))
	for l: RichTextLabel in _lines:
		var n := l.get_total_character_count()
		l.visible_characters = clampi(chars, 0, n)
		chars -= n + 8
	_spark.queue_redraw()
	for n: Variant in _hidden:   # hud.gd shows itself again every frame
		if is_instance_valid(n):
			n.visible = false
	_clear_view()

# Turn round, duck with the thing at the chest, then THRUST it up.
func _pose(t: float, since: float) -> void:
	var turned := _ease((t - _tl.swing - 0.05) / (_tl.there - _tl.swing - 0.05)) * (1.0 - _ease((t - _tl.back) / 0.25))
	_me.rotation.y = lerp_angle(_player.rotation.y + PI, _yaw, turned)
	var load_k := _ease((t - (float(_tl.thrust) - 0.3)) / 0.22)
	var x := clampf(since / 0.2, 0.0, 1.0)
	var up := 1.0 + 2.6 * pow(x - 1.0, 3.0) + 1.6 * pow(x - 1.0, 2.0) if since > 0.0 else 0.0   # overshoots, settles
	var breathe := sin(t * 5.0) * 0.006 * x
	var down := _ease((t - _tl.back) / 0.2)   # the arms drop as the camera leaves
	up *= 1.0 - down
	load_k *= 1.0 - down
	var r := Vector3(-0.24, 0.86, 0.06).lerp(Vector3(-0.1, 1.08, 0.3), load_k)
	var l := Vector3(0.24, 0.86, 0.06).lerp(Vector3(0.12, 1.02, 0.28), load_k)
	r = r.lerp(Vector3(-0.27, 2.0 + breathe, 0.12), up)
	l = l.lerp(Vector3(0.21, 1.03, 0.04), up)   # fist on the hip
	var u := clampf(up, 0.0, 1.0)
	_me.pose = {
		"hip": lerpf(lerpf(0.94, 0.85, load_k), 0.945 + breathe, up), "pz": 0.0,
		"sp": lerpf(lerpf(0.0, 0.22, load_k), -0.13, up), "np": lerpf(lerpf(0.05, 0.3, load_k), -0.27, u),
		"ny": -0.3 * u, "nz": 0.12 * u, "l": l, "r": r,
		"fl": Vector3(0.09, 0.0, 0.07) * maxf(load_k, u), "fr": Vector3(-0.09, 0.0, -0.04) * maxf(load_k, u)}

func _place_item(since: float) -> void:
	var el: Node3D = _me.joints["elbow_r"]
	var rest: Dictionary = _me._rest["r"]
	var palm: Vector3 = el.global_transform * ((rest["P"] as Vector3) - (rest["E"] as Vector3))
	var grow := lerpf(0.35, 1.0, _ease(since / 0.16)) * _size
	if since > 0.0:
		grow *= 1.0 + 0.25 * sin(clampf(since / 0.35, 0.0, 1.0) * PI)
	var dir := Vector3(sin(_yaw), 0, cos(_yaw))
	_item.global_position = palm + dir * 0.03 + Vector3(0, -0.02, 0)
	_item.rotation = Vector3(0, _yaw + sin(_t * 2.3) * 0.22, 0)
	_item.scale = Vector3.ONE * grow * maxf(1.0 - _ease((_t - float(_tl.back)) / 0.15), 0.001)   # pocketed

# Four-pointed twinkles round the item, in whole pixels.
func _draw_sparks() -> void:
	var since := _t - float(_tl.thrust)
	if since < 0.0 or _t > float(_tl.back) or _cam == null:
		return
	var at := _item.global_position + Vector3(0, BIG * 0.5 * _size, 0)
	if _cam.is_position_behind(at):
		return
	var mid := Settings.on_frame(_cam.unproject_position(at), 30)
	for i in 14:
		var life := fposmod(since * 1.7 + i * 0.381, 1.0)
		var turn := floorf(since * 1.7 + i * 0.381)
		var a := i * 2.4 + turn * 1.9
		var r := 20.0 + fposmod(i * 17.0 + turn * 11.0, 34.0) + 26.0 * maxf(0.0, 0.3 - since) / 0.3
		var p := (mid + Vector2(cos(a) * r * 1.2, sin(a) * r)).round()
		var s := roundf(sin(life * PI) * (5.0 if i % 3 == 0 else 3.0))
		if s < 1.0:
			continue
		var col := Color(1.0, 0.97, 0.75) if i % 2 == 0 else Color(1.0, 0.8, 0.25)
		_spark.draw_rect(Rect2(p.x - s, p.y, s * 2 + 1, 1), col)
		_spark.draw_rect(Rect2(p.x, p.y - s, 1, s * 2 + 1), col)
		_spark.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), Color.WHITE if s > 3.0 else col)

# ---------- input ----------

func _input(e: InputEvent) -> void:
	var ok: bool = Settings.hit(e, "jump") \
		or (e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER]) \
		or (e is InputEventMouseButton and e.pressed and e.button_index <= MOUSE_BUTTON_MIDDLE)
	if _over:   # the tail: a mashed key stays here, walking works again
		var tail: bool = e is InputEventMouseButton or (e is InputEventKey and (e.keycode in [KEY_ENTER, KEY_KP_ENTER] or e.keycode == Settings.code("jump")))
		if tail:
			if e.is_pressed():
				_quiet = 0.0
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE and is_instance_valid(_player):
		get_viewport().set_input_as_handled()
		PauseMenu.open(_tree, _player._give_up)
		return
	if ok:
		_last_press = _t
		if _t >= SKIP_FROM and _t < float(_tl.back):
			_t = _tl.back
			if _sound != null and is_instance_valid(_sound):
				create_tween().tween_property(_sound, "volume_db", -40.0, 0.3)
	if e is InputEventKey or e is InputEventMouseButton or e is InputEventMouseMotion:
		get_viewport().set_input_as_handled()

# ---------- putting it all back ----------

func _finish() -> void:
	_over = true
	_quiet = QUIET if _t - _last_press > 1.0 else 0.0
	_restore()
	for n: Node in [_cam, _item, _rays, _light, _layer]:
		n.queue_free()

func _restore() -> void:
	if is_instance_valid(_me):   # off the stage, until the next one
		_me.visible = false
		_me.pose = {}
		_me.process_mode = Node.PROCESS_MODE_DISABLED
	for bus: String in _ducked:
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			AudioServer.set_bus_volume_db(i, _ducked[bus])
	_ducked.clear()
	for n: Variant in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	if _player != null and is_instance_valid(_player):
		_player.cam.visible = true
		if _player.is_inside_tree() and _cam != null and is_instance_valid(_cam) and _cam.current:
			_player.cam.current = true
		_player.frozen = _was_frozen
	if _party != null and is_instance_valid(_party):
		_party.leave_stage(STAGE)

func _exit_tree() -> void:
	if not _over:
		_over = true
		_restore()

# ---------- the sounds: an own little fanfare, made here ----------

static func _play(node: Node, which: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.generated("fanfare_" + which, _synth.bind(which))
	p.volume_db = db
	p.autoplay = true
	p.finished.connect(p.queue_free)
	node.add_child(p)
	return p

# notes: [start s, length s, semitones from E flat 4, level, voice]. Voices: 0 brass, 1 organ pad, 2 bell, 3 rising air.
static func _synth(which: String) -> AudioStreamWAV:
	var notes := []
	var secs := 0.0
	if which == "full":
		secs = 3.1
		var run := [0, 2, 4, 7, 9, 12]
		for i in run.size():
			notes.append([0.14 + 0.115 * i, 0.14, run[i], 0.14 + 0.025 * i, 0])
		notes.append([0.3, 0.55, 0, 0.2, 3])
		for chord: Array in [[0.85, 0.2, [-7, -3, 0, 5], 17], [1.1, 0.2, [-5, -1, 2, 7], 19], [1.36, 1.35, [-12, -5, 0, 4, 7], 24]]:
			for n: int in chord[2]:
				notes.append([chord[0], chord[1], n, 0.085, 1])
			notes.append([chord[0], chord[1], chord[3], 0.24, 0])
			notes.append([chord[0], chord[1], int(chord[3]) - 12, 0.1, 0])
		for i in 7:
			notes.append([1.55 + 0.13 * i, 0.5, [31, 36, 28, 40, 36, 43, 48][i], 0.075 - 0.005 * i, 2])
	else:
		secs = 1.15 if which == "short" else 0.62
		for i in 3:
			notes.append([0.07 * i, 0.09, [7, 12, 16][i], 0.17, 0])
		for n: int in [-12, 0, 4, 7]:
			notes.append([0.28, secs - 0.45, n, 0.085, 1])
		notes.append([0.28, secs - 0.45, 19 if which == "short" else 12, 0.2, 0])
		notes.append([0.34, 0.4, 36, 0.06, 2])
	var d := PackedFloat32Array()
	d.resize(int(RATE * secs))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for note: Array in notes:
		var from := int(float(note[0]) * RATE)
		var length: float = note[1]
		var f := 311.13 * pow(2.0, float(note[2]) / 12.0)
		var amp: float = note[3]
		var voice: int = note[4]
		var tail := 0.3 if length > 0.5 else 0.07
		var low := 0.0
		for i in mini(int((length + tail) * RATE), d.size() - from):
			var k := i / float(RATE)
			var env := minf(k / 0.012, 1.0) * (1.0 if k < length else 1.0 - (k - length) / tail)
			var ph := f * (k + (0.0009 * sin(TAU * 6.0 * k) * smoothstep(0.2, 0.6, k) if voice == 0 else 0.0))
			var v := 0.0
			match voice:
				0:
					v = ((1.0 if fposmod(ph, 1.0) < 0.3 else -0.43) * 0.55 + sin(TAU * ph) * 0.6) * (0.75 + 0.25 * exp(-k * 9.0))
				1:
					v = sin(TAU * ph) + 0.4 * sin(TAU * ph * 2.003) + (0.25 if fposmod(ph * 0.999, 1.0) < 0.5 else -0.25)
				2:
					v = (sin(TAU * ph) + 0.4 * sin(TAU * ph * 2.76) * exp(-k * 14.0)) * exp(-k * 8.0)
				3:
					low += (rng.randf_range(-1.0, 1.0) - low) * (0.05 + 0.5 * k / length)
					v = low * pow(k / length, 2.0)
			d[from + i] += v * amp * env
	var echo := int(0.13 * RATE)   # a small PS1 room
	for i in range(echo, d.size()):
		d[i] += d[i - echo] * 0.24
	if which == "back":
		d.reverse()
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in d.size():
		var edge := minf(1.0, minf(i, d.size() - 1 - i) / (0.02 * RATE))
		b.encode_s16(i * 2, int(tanh(d[i] * 1.1) * edge * 27000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	return w
