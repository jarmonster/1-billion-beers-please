# A strip of masking tape with marker writing: every label of the menu. `hot` = selected (yellow, bigger, outlined).
extends Control

const CREAM := Color(0.93, 0.89, 0.76)
const YELLOW := Color(1.0, 0.8, 0.08)
const INK := Color(0.1, 0.07, 0.09)

var font: Font
var text := "": set = _set_text
var px := 14
var centre := Vector2.ZERO    # screen point the strip is centred on
var hot := false: set = _set_hot
var pop := 0.0                # 0..1 jump when it becomes hot
var _seed := 0

func _init(f: Font, t: String, at: Vector2, size_px := 14) -> void:
	font = f
	text = t
	centre = at
	px = size_px
	_seed = absi(t.hash())
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _set_text(t: String) -> void:
	if t != text:
		text = t
		queue_redraw()

func _set_hot(on: bool) -> void:
	if on != hot:
		hot = on
		pop = 1.0 if on else 0.0
		queue_redraw()

func _process(dt: float) -> void:
	if pop > 0.0:
		pop = maxf(0.0, pop - dt * 5.0)
		queue_redraw()

func rect() -> Rect2:
	var w := ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x) + 14.0
	var h := px + 5.0
	return Rect2((centre - Vector2(w, h) * 0.5).round(), Vector2(w, h))

func _draw() -> void:
	var r := rect()
	r.position.y -= roundf(pop * 4.0)
	if hot:
		r = r.grow_individual(3, 1, 3, 1)
	draw_colored_polygon(_strip(r, Vector2(2, 2)), Color(0, 0, 0, 0.55))
	if hot:
		for o: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			draw_colored_polygon(_strip(r, o), INK)
	draw_colored_polygon(_strip(r, Vector2.ZERO), YELLOW if hot else CREAM)
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var base := (r.size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, (r.position + Vector2((r.size.x - w) * 0.5, base)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, INK)

# Torn left and right ends.
func _strip(r: Rect2, off: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a := r.position + off
	var b := r.end + off
	var n := maxi(3, int(r.size.y / 4.0))
	for i in n + 1:
		pts.append(Vector2(b.x - (((_seed >> i) & 1) * 2 + (i % 2)), lerpf(a.y, b.y, float(i) / n)))
	for i in n + 1:
		pts.append(Vector2(a.x + (((_seed >> (i + 8)) & 1) * 2 + (i % 2)), lerpf(b.y, a.y, float(i) / n)))
	return pts
