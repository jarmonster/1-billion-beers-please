# Boot splash: a bottle cap as the maker's mark.
extends Control

var font: Font

func _init(f: Font) -> void:
	font = f
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := Vector2(160, 88)
	_cap(c + Vector2(0, 2), 39.0, Color(0.35, 0.16, 0.02))
	_cap(c, 39.0, Color(0.95, 0.62, 0.1))
	draw_circle(c, 31.0, Color(0.5, 0.05, 0.05))
	draw_circle(c, 28.0, Color(0.72, 0.09, 0.07))
	_centred("B", 88 + 16, 44, Color(1.0, 0.9, 0.7))
	_centred("BEERSOFT", 162, 24, Color(0.95, 0.93, 0.9))
	_centred("INTERACTIVE  2003", 182, 14, Color(0.75, 0.6, 0.35))

func _cap(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 84:   # 21 teeth
		var a := TAU * i / 84.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 4 < 2 else r - 4.0))
	draw_colored_polygon(pts, col)

func _centred(s: String, y: float, px: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, Vector2(roundf(160 - w * 0.5), y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
