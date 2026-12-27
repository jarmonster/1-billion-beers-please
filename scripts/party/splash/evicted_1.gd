# EVICTED (acts/marc.gd): the last picture goes grey, a notice to quit is slapped on it, then the red stamp.
extends "res://scripts/party/splash/kit.gd"

const HOLD := 3.4
const PAPER := Color(0.92, 0.89, 0.80)
const INK := Color(0.12, 0.10, 0.10)
const RED := Color(0.82, 0.07, 0.05)

var letters: Array

func _build() -> void:
	letters = word("EVICTED")
	photo(0.85, 0.55)
	canvas(_draw_all)
	await slice()

func _draw_all(ci: Control) -> void:
	var in_ := out3(k01(t, 0.05, 0.3))
	var jolt := shake(t, 1.0, 5.0)
	ci.draw_set_transform(Vector2(160, lerpf(-130.0, 120.0, in_)) + jolt, lerpf(-0.25, -0.03, in_))
	ci.draw_rect(Rect2(-92, -106, 200, 220), Color(0, 0, 0, 0.4))
	ci.draw_rect(Rect2(-100, -112, 200, 220), PAPER)
	text(ci, "NOTICE TO QUIT", Vector2(0, -86), 18, INK)
	ci.draw_rect(Rect2(-80, -78, 160, 2), INK)
	text(ci, "To: all eight of you", Vector2(0, -60), 10, INK)
	for i in 7:
		if i != 3:
			ci.draw_rect(Rect2(-80, -44 + i * 12, 160 - (i * 37) % 50, 3), Color(0.45, 0.42, 0.38))
	text(ci, "Out by Friday.", Vector2(0, 62), 12, INK)
	text(ci, "M A R C", Vector2(42, 90), 12, Color(0.1, 0.15, 0.45))
	ci.draw_circle(Vector2(0, -108), 5.0, Color(0.6, 0.6, 0.62))
	var k := k01(t, 0.85, 0.15)
	if k > 0.0:
		var h := 40.0 * lerpf(2.6, 1.0, k * k)
		var w := width(letters) * h
		ci.draw_set_transform(Vector2(160, 126) + jolt, -0.2)
		var red := Color(RED, k)
		ci.draw_rect(Rect2(-w * 0.5 - 9, -h * 0.5 - 9, w + 18, h + 18), Color(PAPER, 0.82 * k))
		ci.draw_rect(Rect2(-w * 0.5 - 9, -h * 0.5 - 9, w + 18, h + 18), red, false, 4.0)
		draw_word(ci, letters, Vector2.ZERO, h, red)
	ci.draw_set_transform(Vector2.ZERO)

func _tick(_t: float, _dt: float) -> void:
	cue_at(0.3, "thud_soft")
	cue_at(1.0, "thud")
