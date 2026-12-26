# The shell's shared look: the menu's marker font (smoothed: here it is scaled to the window), its tape strips and outlined writing.
extends RefCounted

const Tape = preload("res://scripts/menu/tape.gd")

static func marker() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black"])
	var v := FontVariation.new()
	v.base_font = f
	v.spacing_glyph = 1
	return v

static func width(font: Font, text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

# `text` centred on at.x, its baseline at at.y, with a black outline.
static func say(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, col := Color.WHITE) -> void:
	var p := (at - Vector2(width(font, text, px) * 0.5, 0)).round()
	on.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, px / 3), Color(0.04, 0.02, 0.05, col.a))
	on.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

static func tape(on: Control, font: Font, px: int, at := Vector2.ZERO, text := "") -> Tape:
	var t := Tape.new(font, text, at, px)
	on.add_child(t)
	return t

# Tape redraws by itself only when its words change.
static func move(t: Tape, at: Vector2) -> void:
	if t.centre != at:
		t.centre = at
		t.queue_redraw()
