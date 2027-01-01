# Local co-op, in a pane (child of pane.gd): the picture is taller than 4:3 and fills the player's half of the screen. 320 wide, `high`
# tall. The game's screens are drawn for 320x240, "the frame". Every CanvasLayer gets its place by its number (PLACE):
#   FILL   covers everything (effects, fades), TOP / MIDDLE / BOTTOM: the frame lies there in the tall picture.
# With three or four players it is wider instead (`wide`, 240 high): the frame lies in the middle, LEFT layers at the left edge.
# What covers the frame with a colour, an effect or a 3D set (COVER) grows over the whole picture. The cameras see the same width as at
# 4:3 and more above and below: only while drawing (lens()), so Camera3D.unproject_position() must go through Settings.on_frame().
extends Node

enum {FILL, TOP, MIDDLE, BOTTOM}
const PLACE := {5: FILL, 8: FILL, 10: FILL, 11: FILL, 12: FILL, 15: FILL, 60: FILL, 58: TOP, 20: TOP, 21: BOTTOM, 22: BOTTOM}   # others: MIDDLE

const LEFT: Array[int] = [4, 22]   # thought bubbles use the whole width, the meters stand in the corner

var high := 240
var wide := 320
var _layers: Array[CanvasLayer] = []
var _sets: Array[SubViewportContainer] = []
var _lensed: Array[Camera3D] = []

func _ready() -> void:
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is CanvasLayer:
			_adopt.call_deferred(n)
		elif n is Control and n.get_parent() is CanvasLayer:
			_fit.call_deferred(n)
		elif n is ColorRect or n is TextureRect or n is SubViewportContainer:   # a cover added later, deeper down
			var up := n.get_parent()
			while up is Control and not up.get_parent() is CanvasLayer:
				up = up.get_parent()
			if up is Control:
				_fit.call_deferred(up))
	for n: Node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		_adopt(n)

func set_size(w: int, h: int) -> void:
	if h == high and w == wide:
		return
	high = h
	wide = w
	DisplayServer.window_set_size(Vector2i(w, h))
	get_tree().root.content_scale_size = Vector2i(w, h)
	_layers = _layers.filter(func(l: Variant) -> bool: return is_instance_valid(l))
	for l: CanvasLayer in _layers:
		_put(l)

# Where the top of the frame lies for a layer.
func top_of(layer: int) -> float:
	match PLACE.get(layer, MIDDLE):
		MIDDLE: return floorf((high - 240) * 0.5)
		BOTTOM: return high - 240.0
	return 0.0

# ... and where its left edge lies.
func left_of(layer: int) -> float:
	return 0.0 if layer in LEFT or PLACE.get(layer, MIDDLE) == FILL else floorf((wide - 320) * 0.5)

func _adopt(l: Variant) -> void:   # (may be gone again)
	if not is_instance_valid(l) or l in _layers or not (l as Node).is_inside_tree() or (l as Node).get_viewport() != get_tree().root:
		return
	_layers.append(l)
	_put(l)

func _put(l: CanvasLayer) -> void:
	l.offset = Vector2(left_of(l.layer), top_of(l.layer))
	for c: Node in l.get_children():
		_fit(c)

func _fit(n: Variant) -> void:
	if not is_instance_valid(n) or not n is Control or not (n as Node).is_inside_tree() or not (n as Node).get_parent() is CanvasLayer:
		return
	var c := n as Control
	var l := c.get_parent() as CanvasLayer
	if l.get_viewport() != get_tree().root or not _whole(c) or PLACE.get(l.layer, MIDDLE) == FILL:
		return
	if _covers(c):
		_grow(c, l.offset)
		return
	c.offset_bottom = 240.0 - high   # the frame
	c.offset_right = 320.0 - wide
	_inside(c, l.offset)

# Covers within a frame-sized Control, at any depth of full-sized ones.
func _inside(c: Control, at: Vector2) -> void:
	for k: Node in c.get_children():
		if k is Control and _whole(k):
			if _covers(k):
				_grow(k, at)
			else:
				_inside(k, at)

func _whole(c: Control) -> bool:
	return c.anchor_right == 1.0 and c.anchor_bottom == 1.0 and c.anchor_left == 0.0 and c.anchor_top == 0.0

func _covers(c: Control) -> bool:
	return c is ColorRect or c is TextureRect or c is SubViewportContainer

# Over the whole picture, seen from a parent whose corner lies at `at`.
func _grow(c: Control, at: Vector2) -> void:
	var more := Vector2.ZERO if c.get_parent() is CanvasLayer else Vector2(wide - 320, high - 240)
	c.offset_left = -at.x
	c.offset_top = -at.y
	c.offset_right = more.x - at.x
	c.offset_bottom = more.y - at.y
	if c is SubViewportContainer and not c in _sets:
		_sets.append(c)

# Right before drawing.
func lens() -> void:
	if high == 240:   # back from a tall one: the cameras that were widened get their own picture again
		for c: Variant in _lensed:
			if is_instance_valid(c):
				_wide(c)
		_lensed.clear()
		return
	_wide(get_tree().root.get_camera_3d())
	_sets = _sets.filter(func(s: Variant) -> bool: return is_instance_valid(s))
	for s: SubViewportContainer in _sets:
		for v: Node in s.get_children():
			if v is SubViewport:
				_wide((v as SubViewport).get_camera_3d())

func _wide(cam: Camera3D) -> void:
	if cam == null:
		return
	if high != 240 and not cam in _lensed:
		_lensed = _lensed.filter(func(c: Variant) -> bool: return is_instance_valid(c))
		_lensed.append(cam)
	var k := high / 240.0
	if cam.projection == Camera3D.PROJECTION_PERSPECTIVE:
		RenderingServer.camera_set_perspective(cam.get_camera_rid(), rad_to_deg(2.0 * atan(tan(deg_to_rad(cam.fov) * 0.5) * k)), cam.near, cam.far)
	elif cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		RenderingServer.camera_set_orthogonal(cam.get_camera_rid(), cam.size * k, cam.near, cam.far)
