# Menu page STATUES: the trophy shelf on the menu's back wall, seen close (menu/stage.gd, page "statues"). Arrows or mouse pick a
# place: a won statue comes forward and turns; below it says what it is, what it was for and when, or what it takes.
# Esc or BACK closes. Set `stage`, add_child() it, wait for `closed`.
extends Control

signal closed

const Statues = preload("res://scripts/acts/statues.gd")
const GOLD := Color(1.0, 0.8, 0.25)
const TURN := 0.9            # rad/s
const OUT := Vector3(0, 0.012, 0.07)
const STRIP := Rect2(0, 196, 320, 44)

var stage: Node3D
var _nodes: Array[Node3D] = []
var _rest: Array[Vector3] = []
var _size: Array[Vector3] = []
var _spots: Array[Button] = []
var _at := -1
var _title: Label
var _what: Label
var _when: Label
var _frame: ReferenceRect
var _back: Button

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
	_title = _text(Rect2(8, 198, 250, 18), 14, marker)
	_what = _text(Rect2(8, 215, 250, 12), 8)
	_when = _text(Rect2(8, 226, 250, 12), 8)
	var won := _text(Rect2(236, 198, 78, 14), 8)
	won.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	won.text = "%d of %d won" % [Statues.LIST.filter(func(s: Dictionary) -> bool: return Settings.statues.has(s.id)).size(), Statues.LIST.size()]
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
		b.mouse_entered.connect(b.grab_focus)
		_spots.append(b)
	for i in n:
		var row := i / 4 * 4
		_link(_spots[i], _spots[row + (i + 3) % 4], _spots[row + (i + 1) % 4], _spots[i - 4] if i >= 4 else _back, _spots[i + 4] if i < 4 else _back)
	_link(_back, _back, _back, _spots[4], _spots[0])
	_back.focus_entered.connect(_pick.bind(-1))
	_spots[0].grab_focus()

func _link(b: Button, left: Button, right: Button, up: Button, down: Button) -> void:
	b.focus_neighbor_left = b.get_path_to(left)
	b.focus_neighbor_right = b.get_path_to(right)
	b.focus_neighbor_top = b.get_path_to(up)
	b.focus_neighbor_bottom = b.get_path_to(down)
	b.focus_previous = b.focus_neighbor_left
	b.focus_next = b.focus_neighbor_right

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
	var a := cam.unproject_position(p + Vector3(-0.19, 0.44, 0))
	var b := cam.unproject_position(p + Vector3(0.19, -0.02, 0))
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
	var won: bool = Settings.statues.has(s.id)
	_title.text = str(s.title).to_upper()
	_title.modulate = GOLD if won else Color(1, 1, 1, 0.7)
	_what.text = "%s (%s)" % [s.text, Settings.statues[s.id]] if won else str(s.text)
	_when.text = s.caption if won else "Not won yet"
	_when.modulate = Color(1, 1, 1, 0.65)

func _process(dt: float) -> void:
	var k := 1.0 - exp(-9.0 * dt)
	for i in _nodes.size():
		var n := _nodes[i]
		if not is_instance_valid(n) or not Settings.statues.has(Statues.LIST[i].id):   # the dark shapes stay on the wall
			continue
		var on := i == _at
		n.position = n.position.lerp(_rest[i] + (OUT if on else Vector3.ZERO), k)
		n.scale = n.scale.lerp(_size[i] * (1.12 if on else 1.0), k)
		n.rotation.y = wrapf(n.rotation.y + TURN * dt, -PI, PI) if on else lerp_angle(n.rotation.y, 0.0, k)

func _exit_tree() -> void:
	for i in _nodes.size():
		if is_instance_valid(_nodes[i]):
			_nodes[i].position = _rest[i]
			_nodes[i].scale = _size[i]
			_nodes[i].rotation.y = 0.0

func _input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		closed.emit()
