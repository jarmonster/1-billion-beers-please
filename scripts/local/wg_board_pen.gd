# The design's canvas calls (docs/designs/wg_board_c.html) on canvas items: rect, polygon, round-capped line, circle, ring, rounded
# rect, 5x7 pixel text; save / restore, translate, rotate, scale, rectangular clip. Every clip gets a canvas item of its own, pooled.
extends RefCounted

const FONT := {"A": "0E11111F111111", "B": "1E11111E11111E", "C": "0E11101010110E", "D": "1E11111111111E", "E": "1F10101E10101F",
	"F": "1F10101E101010", "G": "0E11101713110F", "H": "1111111F111111", "I": "0E04040404040E", "J": "0702020202120C",
	"K": "11121418141211", "L": "1010101010101F", "M": "111B1515111111", "N": "11191513111111", "O": "0E11111111110E",
	"P": "1E11111E101010", "Q": "0E11111115120D", "R": "1E11111E141211", "S": "0F10100E01011E", "T": "1F040404040404",
	"U": "1111111111110E", "V": "11111111110A04", "W": "1111111515150A", "X": "11110A040A1111", "Y": "11110A04040404",
	"Z": "1F01020408101F", "0": "0E11131519110E", "1": "040C040404040E", "2": "0E11010204081F", "3": "1F02040201110E",
	"4": "02060A121F0202", "5": "1F101E0101110E", "6": "0608101E11110E", "7": "1F010204080808", "8": "0E11110E11110E",
	"9": "0E11110F01020C", ".": "00000000000C0C", ",": "000000000C0408", ":": "000C0C000C0C00", "!": "04040404040004",
	"?": "0E110102040004", "/": "00010204081000", "-": "0000001F000000", "+": "0004041F040400", "=": "00001F001F0000",
	"'": "0C040800000000", " ": "00000000000000"}

var root: RID                 # the canvas item all others hang under
var xf := Transform2D()
var alpha := 1.0
var _clip := Rect2(-1e5, -1e5, 2e5, 2e5)
var _stack: Array = []
var _items: Array[RID] = []
var _used := 0
var _item: RID
var _colors := {}
var _atlas: ImageTexture
var _glyph := {}              # letter -> x in the atlas

func _init() -> void:
	var img := Image.create_empty(FONT.size() * 6, 7, false, Image.FORMAT_RGBA8)
	var i := 0
	for ch: String in FONT:
		var hex: String = FONT[ch]
		for r in 7:
			var bits := hex.substr(r * 2, 2).hex_to_int()
			for b in 5:
				if bits & (16 >> b):
					img.set_pixel(i * 6 + b, r, Color.WHITE)
		_glyph[ch] = i * 6
		i += 1
	_atlas = ImageTexture.create_from_image(img)

# A new picture.
func begin() -> void:
	for i in _used:
		RenderingServer.canvas_item_clear(_items[i])
	_used = 0
	xf = Transform2D()
	alpha = 1.0
	_clip = Rect2(-1e5, -1e5, 2e5, 2e5)
	_stack.clear()
	_next_item()

func release() -> void:
	for i: RID in _items:
		RenderingServer.free_rid(i)
	_items.clear()
	_used = 0

func _next_item() -> void:
	if _used == _items.size():
		var made := RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(made, root)
		RenderingServer.canvas_item_set_draw_index(made, _used)
		_items.append(made)
	_item = _items[_used]
	_used += 1
	RenderingServer.canvas_item_set_custom_rect(_item, true, _clip)
	RenderingServer.canvas_item_set_clip(_item, true)

func save() -> void:
	_stack.append([xf, alpha, _clip])

func restore() -> void:
	var s: Array = _stack.pop_back()
	xf = s[0]
	alpha = s[1]
	if _clip != s[2]:
		_clip = s[2]
		_next_item()

func translate(x: float, y: float) -> void:
	xf = xf.translated_local(Vector2(x, y))

func rotate(a: float) -> void:
	xf = xf * Transform2D(a, Vector2.ZERO)

func scale(s: float) -> void:
	xf = xf.scaled_local(Vector2(s, s))

# Only under a translation.
func clip(x: float, y: float, w: float, h: float) -> void:
	_clip = _clip.intersection(Rect2(xf.origin + Vector2(x, y), Vector2(w, h)))
	_next_item()

static func rnd(v: float) -> float:   # as Math.round
	return floorf(v + 0.5)

func col(c: String) -> Color:
	if not _colors.has(c):
		_colors[c] = Color.html(c)
	var out: Color = _colors[c]
	out.a *= alpha
	return out

func _tris(pts: PackedVector2Array, idx: PackedInt32Array, c: Color) -> void:
	RenderingServer.canvas_item_add_triangle_array(_item, idx, xf * pts, PackedColorArray([c]))

func _convex(pts: PackedVector2Array, c: Color) -> void:
	var idx := PackedInt32Array()
	for i in range(1, pts.size() - 1):
		idx.append_array([0, i, i + 1])
	_tris(pts, idx, c)

func R(x: float, y: float, w: float, h: float, c: String) -> void:
	x = rnd(x)
	y = rnd(y)
	w = rnd(w)
	h = rnd(h)
	if w == 0.0 or h == 0.0:
		return
	_convex(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)]), col(c))

func P(pts: Array, c: String) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in pts:
		out.append(Vector2(rnd(p.x), rnd(p.y)))
	var idx := Geometry2D.triangulate_polygon(out)
	if not idx.is_empty():
		_tris(out, idx, col(c))

func _arc(out: PackedVector2Array, at: Vector2, r: float, a0: float, a1: float, n: int) -> void:
	for i in n + 1:
		out.append(at + Vector2.from_angle(lerpf(a0, a1, float(i) / n)) * r)

func C(x: float, y: float, r: float, c: String) -> void:
	if r <= 0.05:
		return
	var n := clampi(int(r * 3.0) + 10, 12, 56)
	var pts := PackedVector2Array()
	for i in n:
		pts.append(Vector2(x, y) + Vector2.from_angle(TAU * i / n) * r)
	_convex(pts, col(c))

# A band between two closed outlines with the same number of points.
func _band(a: PackedVector2Array, b: PackedVector2Array, c: Color) -> void:
	var n := a.size()
	var pts := a.duplicate()
	pts.append_array(b)
	var idx := PackedInt32Array()
	for i in n:
		var j := (i + 1) % n
		idx.append_array([i, j, n + j, i, n + j, n + i])
	_tris(pts, idx, c)

func O(x: float, y: float, r: float, c: String, w := 1.0) -> void:
	if r <= 0.0:
		return
	var n := clampi(int(r * 3.0) + 10, 12, 56)
	var a := PackedVector2Array()
	var b := PackedVector2Array()
	for i in n:
		var d := Vector2.from_angle(TAU * i / n)
		a.append(Vector2(x, y) + d * (r + w * 0.5))
		b.append(Vector2(x, y) + d * maxf(r - w * 0.5, 0.0))
	_band(a, b, col(c))

# Line with round caps.
func L(x1: float, y1: float, x2: float, y2: float, c: String, w := 1.0) -> void:
	var a := Vector2(x1, y1)
	var b := Vector2(x2, y2)
	if a.distance_squared_to(b) < 0.0001:
		C(x1, y1, w * 0.5, c)
		return
	var ang := (b - a).angle()
	var n := clampi(int(w) + 4, 4, 24)
	var pts := PackedVector2Array()
	_arc(pts, b, w * 0.5, ang - PI * 0.5, ang + PI * 0.5, n)
	_arc(pts, a, w * 0.5, ang + PI * 0.5, ang + PI * 1.5, n)
	_convex(pts, col(c))

# Outline of a rounded rect, clockwise from the start of the top edge.
func _round(x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	r = clampf(r, 0.01, minf(w, h) * 0.5)
	var pts := PackedVector2Array()
	_arc(pts, Vector2(x + w - r, y + r), r, -PI * 0.5, 0.0, 6)
	_arc(pts, Vector2(x + w - r, y + h - r), r, 0.0, PI * 0.5, 6)
	_arc(pts, Vector2(x + r, y + h - r), r, PI * 0.5, PI, 6)
	_arc(pts, Vector2(x + r, y + r), r, PI, PI * 1.5, 6)
	return pts

func RR(x: float, y: float, w: float, h: float, r: float, c: String, stroke := 0.0) -> void:
	if stroke <= 0.0:
		_convex(_round(x, y, w, h, r), col(c))
		return
	var s := stroke * 0.5
	_band(_round(x - s, y - s, w + stroke, h + stroke, r + s), _round(x + s, y + s, w - stroke, h - stroke, maxf(r - s, 0.01)), col(c))

# The same as a stroke of dashes.
func dashed(x: float, y: float, w: float, h: float, r: float, c: String, width: float, dash: float, gap: float, round_caps: bool) -> void:
	var path := _round(x, y, w, h, r)
	path.insert(0, Vector2(x + r, y))
	path.append(Vector2(x + r, y))
	var on := true
	var left := dash
	for i in path.size() - 1:
		var a := path[i]
		var len_ := a.distance_to(path[i + 1])
		if len_ < 0.001:
			continue
		var d := (path[i + 1] - a) / len_
		var at := 0.0
		while at < len_ - 0.001:
			var step := minf(left, len_ - at)
			if on:
				var p := a + d * at
				var q := a + d * (at + step)
				if round_caps:
					L(p.x, p.y, q.x, q.y, c, width)
				else:
					var side := Vector2(-d.y, d.x) * width * 0.5
					_convex(PackedVector2Array([p + side, q + side, q - side, p - side]), col(c))
			at += step
			left -= step
			if left <= 0.001:
				on = not on
				left = dash if on else gap

# 5x7 pixel text. align: "" left, "c", "r". Only under a translation.
func T(s: String, x: float, y: float, c: String, k := 1.0, align := "") -> void:
	var tw := s.length() * 6.0 * k - k
	if align == "c":
		x -= tw * 0.5
	elif align == "r":
		x -= tw
	var at := Vector2(rnd(x), rnd(y)) + xf.origin
	var tint := col(c)
	for i in s.length():
		var g: int = _glyph.get(s[i], -1)
		if g >= 0 and s[i] != " ":
			RenderingServer.canvas_item_add_texture_rect_region(_item, Rect2(at.x + i * 6.0 * k, at.y, 5.0 * k, 7.0 * k), _atlas.get_rid(), Rect2(g, 0, 5, 7), tint)
