# Menu page STATUES: the trophy shelf on the menu's back wall, seen close (menu/stage.gd, page "statues"). Arrows or mouse pick a
# place: a won statue comes forward and turns; below it says what it is, what it was for and when, or what it takes (not for
# the jokes: "???"). Click / Enter on a won one: it flies up to the camera; drag or left / right spin it, a click beside it,
# Enter or Esc puts it back. One not won only shakes. Esc or BACK closes. Set `stage`, add_child() it, wait for `closed`.
extends Control

signal closed

const Statues = preload("res://scripts/acts/statues.gd")
const GOLD := Color(1.0, 0.8, 0.25)
const TURN := 0.9            # rad/s
const OUT := Vector3(0, 0.012, 0.07)
const STRIP := Rect2(0, 194, 320, 46)
const ROWS := [[0, 4], [4, 4], [8, 5]]   # first place, how many
# --- the close-up
const NEAR := 0.62           # m before the camera
const UP := 0.058            # ... and above its middle: the strip covers the lower end of the picture
const MID := Vector3(0, 0.2, 0)   # a statue turns round this point
const FLY := 7.0             # 1/s, there and back
const DRAG := 0.012          # rad per pixel
const KEYS := 9.0            # rad/s2, held left / right
const MOST := 14.0           # rad/s
const SLOWING := 1.1         # 1/s: how the spin runs down to TURN
const TILT := 0.45           # rad, at most
const HOLD := Rect2(85, 2, 150, 190)   # a press in here takes hold of it, beside it puts it back
const SHAKE := 0.35          # s

var stage: Node3D
var _nodes: Array[Node3D] = []
var _rest: Array[Vector3] = []
var _size: Array[Vector3] = []
var _spots: Array[Button] = []
var _won: Dictionary = load("res://scripts/acts/trophies.gd").shown()
var _at := -1
var _title: Label
var _what: Label
var _when: Label
var _frame: ReferenceRect
var _back: Button
var _open := -1              # the one in the close-up
var _yaw := 0.0
var _tilt := 0.0
var _spin := 0.0             # rad/s
var _held := false           # by the mouse
var _moved := 0.0            # rad since the last frame, by the mouse
var _shake := 0.0
var _shaken := -1
var _light: OmniLight3D
var _veil: MeshInstance3D    # dims the shelf behind it

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Impact", "Arial Black"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var marker := FontVariation.new()   # as the menu's writing on tape
	marker.base_font = font
	marker.spacing_glyph = 1
	var dark := ColorRect.new()
	dark.color = Color(0.03, 0.02, 0.05, 0.82)
	dark.position = STRIP.position
	dark.size = STRIP.size
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)
	_title = _text(Rect2(8, 194, 250, 18), 14, marker)
	_what = _text(Rect2(8, 210, 250, 11), 8)
	_when = _text(Rect2(8, 219, 250, 20), 8)   # up to two lines
	_when.autowrap_mode = TextServer.AUTOWRAP_WORD
	_when.add_theme_constant_override("line_spacing", -2)
	var won := _text(Rect2(236, 196, 78, 14), 8)
	won.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	won.text = "%d of %d won" % [Statues.LIST.filter(func(s: Dictionary) -> bool: return _won.has(s.id)).size(), Statues.LIST.size()]
	_back = _button("BACK")
	_back.position = Vector2(262, 217)
	_back.size = Vector2(52, 17)
	_back.pressed.connect(func() -> void: closed.emit())
	_frame = ReferenceRect.new()
	_frame.border_color = GOLD
	_frame.border_width = 2.0
	_frame.editor_only = false
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	add_child(_frame)
	var n := Statues.LIST.size()
	for i in n:
		var b := _button("")
		b.focus_mode = Control.FOCUS_ALL
		var place: Node3D = stage.shelf.get_node("Places").get_child(i)
		_nodes.append(place)
		_rest.append(place.position)
		_size.append(place.scale)
		var r := _rect_of(i)
		b.position = r.position
		b.size = r.size
		b.focus_entered.connect(_pick.bind(i))
		b.pressed.connect(_take.bind(i))
		b.mouse_entered.connect(b.grab_focus)
		_spots.append(b)
	for r in ROWS.size():
		for k: int in ROWS[r][1]:
			var b := _spots[ROWS[r][0] + k]
			_link(b, _in_row(r, k - 1), _in_row(r, k + 1), _nearest(r - 1, b), _nearest(r + 1, b))
	_link(_back, _back, _back, _spots[ROWS[-1][0]], _spots[0])
	_light = OmniLight3D.new()
	_light.omni_range = 1.1
	_light.light_color = Color(1.0, 0.93, 0.82)
	_light.light_energy = 0.0
	stage.add_child(_light)
	var quad := QuadMesh.new()
	quad.size = Vector2(3, 3)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.03, 0.02, 0.05, 0.0)
	_veil = MeshInstance3D.new()
	_veil.mesh = quad
	_veil.material_override = m
	_veil.visible = false
	stage.add_child(_veil)
	_back.focus_entered.connect(_pick.bind(-1))
	_spots[0].grab_focus()

func _link(b: Button, left: Button, right: Button, up: Button, down: Button) -> void:
	b.focus_neighbor_left = b.get_path_to(left)
	b.focus_neighbor_right = b.get_path_to(right)
	b.focus_neighbor_top = b.get_path_to(up)
	b.focus_neighbor_bottom = b.get_path_to(down)
	b.focus_previous = b.focus_neighbor_left
	b.focus_next = b.focus_neighbor_right

func _in_row(r: int, k: int) -> Button:
	return _spots[ROWS[r][0] + posmod(k, ROWS[r][1])]

# The place of row r above or below b, BACK beyond the last row.
func _nearest(r: int, b: Button) -> Button:
	if r < 0 or r >= ROWS.size():
		return _back
	var best := _in_row(r, 0)
	for k: int in ROWS[r][1]:
		var o := _in_row(r, k)
		if absf(o.get_rect().get_center().x - b.get_rect().get_center().x) < absf(best.get_rect().get_center().x - b.get_rect().get_center().x) - 0.5:
			best = o
	return best

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 10)
	for n: String in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(n, StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color.WHITE)
	for n: String in ["font_focus_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(n, GOLD)
	add_child(b)
	return b

func _text(r: Rect2, px: int, font: Font = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", px)
	if font != null:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	l.position = r.position
	l.size = r.size
	return l

# Where place i will be on the screen (320x240) once the camera has arrived.
func _rect_of(i: int) -> Rect2:
	var cam: Camera3D = stage.cam
	var keep := cam.transform
	cam.transform = stage._look("statues")
	var p: Vector3 = stage.shelf.global_transform * _rest[i]
	var w := 0.19 if i < ROWS[2][0] else 0.16   # five stand closer
	var a := cam.unproject_position(p + Vector3(-w, 0.44, 0))
	var b := cam.unproject_position(p + Vector3(w, -0.02, 0))
	cam.transform = keep
	return Rect2(a, b - a)

func _pick(i: int) -> void:
	_at = i
	_frame.visible = i >= 0
	if i < 0:
		return
	_frame.position = _spots[i].position
	_frame.size = _spots[i].size
	var s: Dictionary = Statues.LIST[i]
	var won: bool = _won.has(s.id)
	var secret: bool = s.has("joke") and not won
	_title.text = "???" if secret else str(s.title).to_upper()
	_title.modulate = GOLD if won else Color(1, 1, 1, 0.7)
	_what.text = "%s (%s)" % [s.text, _won[s.id]] if won else "" if secret else str(s.text)
	_when.text = s.caption if won else "Not won yet"
	_when.modulate = Color(1, 1, 1, 0.65)

# Click or Enter on place i.
func _take(i: int) -> void:
	if _open >= 0:
		return
	if not _won.has(Statues.LIST[i].id):
		_shake = SHAKE
		_settle()
		_shaken = i
		return
	_open = i
	_yaw = _nodes[i].rotation.y
	_tilt = 0.0
	_spin = TURN
	_held = false
	_moved = 0.0
	_frame.visible = false

func _put_back() -> void:
	_open = -1
	_held = false
	_frame.visible = _at >= 0

func _settle() -> void:
	if _shaken >= 0 and is_instance_valid(_nodes[_shaken]):
		_nodes[_shaken].position = _rest[_shaken]
	_shaken = -1

func _close_up(n: Node3D, dt: float) -> void:
	var keys := 0.0 if _held else Input.get_axis("ui_left", "ui_right")
	if _held:   # the hand leads; its speed stays when it lets go
		_yaw += _moved
		_spin = lerpf(_spin, clampf(_moved / maxf(dt, 0.001), -MOST, MOST), 1.0 - exp(-20.0 * dt))
		_moved = 0.0
	else:
		if keys != 0.0:
			_spin = clampf(_spin + keys * KEYS * dt, -MOST, MOST)
		else:
			_spin = lerpf(_spin, TURN if _spin >= 0.0 else -TURN, 1.0 - exp(-SLOWING * dt))
		_yaw = wrapf(_yaw + _spin * dt, -PI, PI)
		_tilt = lerpf(_tilt, 0.0, 1.0 - exp(-2.0 * dt))
	var b := Basis(Vector3.RIGHT, _tilt) * Basis(Vector3.UP, _yaw)
	var at: Vector3 = stage._look("statues") * Vector3(0, UP, -NEAR) - b * MID
	var k := 1.0 - exp(-FLY * dt)
	n.rotation = b.get_euler()
	n.scale = n.scale.lerp(_size[_open], k)
	n.global_position = n.global_position.lerp(at, k)

func _process(dt: float) -> void:
	var k := 1.0 - exp(-9.0 * dt)
	var look: Transform3D = stage._look("statues")
	_light.global_position = look * Vector3(-0.3, 0.35, -0.1)
	_light.light_energy = lerpf(_light.light_energy, 1.3 if _open >= 0 else 0.0, k)
	_veil.global_transform = look * Transform3D(Basis(), Vector3(0, 0, -1.0))
	var m: StandardMaterial3D = _veil.material_override
	m.albedo_color.a = lerpf(m.albedo_color.a, 0.9 if _open >= 0 else 0.0, k)
	_veil.visible = m.albedo_color.a > 0.01
	if _shaken >= 0:
		_shake -= dt
		if _shake <= 0.0:
			_settle()
		elif is_instance_valid(_nodes[_shaken]):
			_nodes[_shaken].position.x = _rest[_shaken].x + 0.012 * sin(_shake * 70.0) * _shake / SHAKE
	for i in _nodes.size():
		var n := _nodes[i]
		if not is_instance_valid(n) or not _won.has(Statues.LIST[i].id):   # the dark shapes stay on the wall
			continue
		if i == _open:
			_close_up(n, dt)
			continue
		var on := i == _at and _open < 0
		n.rotation.x = lerp_angle(n.rotation.x, 0.0, k)
		n.rotation.z = lerp_angle(n.rotation.z, 0.0, k)
		n.position = n.position.lerp(_rest[i] + (OUT if on else Vector3.ZERO), k)
		n.scale = n.scale.lerp(_size[i] * (1.12 if on else 1.0), k)
		n.rotation.y = wrapf(n.rotation.y + TURN * dt, -PI, PI) if on else lerp_angle(n.rotation.y, 0.0, k)

func _exit_tree() -> void:
	for i in _nodes.size():
		if is_instance_valid(_nodes[i]):
			_nodes[i].position = _rest[i]
			_nodes[i].scale = _size[i]
			_nodes[i].rotation = Vector3.ZERO
	for n: Node in [_light, _veil]:
		if is_instance_valid(n):
			n.queue_free()

func _input(e: InputEvent) -> void:
	if _open >= 0:   # nothing reaches the buttons
		get_viewport().set_input_as_handled()
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb := e as InputEventMouseButton
			if not mb.pressed:
				_held = false
			elif HOLD.has_point(mb.position):
				_held = true
				_moved = 0.0
			else:
				_put_back()
		elif e is InputEventMouseMotion and _held:
			var mm := e as InputEventMouseMotion
			_moved += mm.relative.x * DRAG
			_tilt = clampf(_tilt + mm.relative.y * DRAG, -TILT, TILT)
		elif e.is_action_pressed("ui_cancel") or e.is_action_pressed("ui_accept"):
			_put_back()
		return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
