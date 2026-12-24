# BOOOOORING 2 "Late night telly": an old set showing the test card, the word crawling by as a ticker that never ends.
extends "res://scripts/party/splash/kit.gd"

const T = preload("res://scripts/psx_textures.gd")
const HOLD := 3.2
const O_COUNT := 14
const GAP := 0.14
const LH := 62.0

var v: Dictionary
var letters: Array
var led: MeshInstance3D

func _build() -> void:
	letters = word("B" + "O".repeat(O_COUNT) + "RING", false, GAP)
	var scr := page(_screen, Vector2i(272, 204))
	await slice()
	v = view(Color(0.03, 0.025, 0.05), Color(0.5, 0.47, 0.6))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	sun(root, Vector3(-30, -30, 0), Color(1, 0.92, 0.8), 0.7)
	lamp(root, Vector3(0, -0.2, 1.2), Color(0.5, 0.7, 1.0), 1.0, 3.0)
	var wood := tex_mat(ImageTexture.create_from_image(T.make("wood").get_image()), false, Vector2(2, 2))
	wood.albedo_color = Color(0.85, 0.55, 0.35)
	var dark := mat(Color(0.09, 0.08, 0.08))
	var chrome := mat(Color(0.8, 0.8, 0.75), false, 0.0, 0.25, 0.8)
	box(root, Vector3(3.9, 2.62, 0.9), wood, Vector3(0, 0, -0.5))
	box(root, Vector3(2.92, 2.22, 0.05), dark, Vector3(-0.38, 0, -0.06))
	sheet(root, 2.72, 2.04, tex_mat(scr.get_texture()), func(u: float, w: float) -> float:
		return 0.11 * sin(u * PI) * sin(w * PI), 18, 14).position = Vector3(-0.38, 0, -0.02)
	box(root, Vector3(0.66, 2.22, 0.04), mat(Color(0.55, 0.48, 0.36)), Vector3(1.5, 0, -0.05))
	for y: float in [0.75, 0.35]:
		cyl(root, 0.17, 0.12, dark, Vector3(1.5, y, 0.0), Vector3(90, 0, 0), 12)
		box(root, Vector3(0.04, 0.2, 0.04), chrome, Vector3(1.5, y, 0.08), Vector3(0, 0, 35 if y > 0.5 else -60))
	for i in 8:
		box(root, Vector3(0.48, 0.045, 0.03), dark, Vector3(1.5, -0.15 - i * 0.095, -0.02))
	led = ball(root, 0.035, mat(Color(1, 0.15, 0.1), true), Vector3(1.5, -0.98, 0.0))
	for x: float in [-1.0, 1.0]:
		tube(root, PackedVector3Array([Vector3(x * 0.15, 1.3, -0.4), Vector3(x * 1.0, 2.1, -0.5)]), 0.018, chrome, 5)
		cyl(root, 0.08, 0.3, dark, Vector3(x * 1.6, -1.46, -0.3), Vector3.ZERO, 8, 0.13)
	box(root, Vector3(6, 0.2, 2), mat(Color(0.2, 0.09, 0.12)), Vector3(0, -1.72, -0.5))
	await slice()

func _screen(ci: Control) -> void:
	var sz := Vector2(272, 204)
	ci.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.16, 0.16, 0.2))
	for x in range(0, 273, 17):
		ci.draw_rect(Rect2(x, 0, 1, sz.y), Color(0.6, 0.6, 0.6, 0.6))
	for y in range(0, 205, 17):
		ci.draw_rect(Rect2(0, y, sz.x, 1), Color(0.6, 0.6, 0.6, 0.6))
	var mid := Vector2(136, 102)
	ci.draw_circle(mid, 94, Color(0.8, 0.8, 0.8))
	ci.draw_circle(mid, 90, Color(0.1, 0.1, 0.12))
	var cols := [Color(0.75, 0.75, 0.75), Color(0.75, 0.75, 0.05), Color(0.05, 0.75, 0.75), Color(0.05, 0.72, 0.1),
			Color(0.75, 0.05, 0.75), Color(0.75, 0.08, 0.06), Color(0.08, 0.1, 0.75)]
	for i in 7:
		ci.draw_rect(Rect2(66 + i * 20, 30, 20, 40), cols[i])
		ci.draw_rect(Rect2(66 + i * 20, 144, 20, 24), Color(i / 6.0, i / 6.0, i / 6.0))
	text(ci, "CHANNEL 3", Vector2(136, 24), 13, Color.WHITE)
	text(ci, "NOTHING IS ON", Vector2(136, 186), 12, Color.WHITE)
	# the ticker: it crawls, the O's go on and on, and at last RING arrives and stays
	ci.draw_rect(Rect2(0, 72, sz.x, 70), Color(0.05, 0.03, 0.2))
	for y: float in [72.0, 140.0]:
		ci.draw_rect(Rect2(0, y, sz.x, 3), Color(1.0, 0.85, 0.2))
	var w := width(letters) * LH
	var start := 14.0 + w * 0.5      # B at the left edge
	var finish := 262.0 - w * 0.5    # G at the right edge
	var k := k01(t, 0.55, 2.35)
	var cx := lerpf(start, finish, k * k * (3.0 - 2.0 * k))
	cx += maxf(0.0, 0.3 - t) * 800.0
	draw_word(ci, letters, Vector2(cx, 107), LH, Color(1.0, 0.95, 0.85), Color(0.45, 0.1, 0.6), 3.0, func(i: int) -> Transform2D:
		return Transform2D(0.0, Vector2(0, sin(t * 3.0 - i * 0.7) * 2.0 / LH * LH)))
	var roll := fmod(t * 70.0, 260.0) - 20.0
	ci.draw_rect(Rect2(0, roll, sz.x, 14), Color(1, 1, 1, 0.07))
	for y in range(0, 204, 3):
		ci.draw_rect(Rect2(0, y, sz.x, 1), Color(0, 0, 0, 0.22))

func _tick(_t: float, _dt: float) -> void:
	var cam: Camera3D = v.cam
	var z := out3(k01(t, 0.0, 0.8))
	cam.position = Vector3(lerpf(-0.38, -0.05, z), 0.0, lerpf(2.95, 4.15, z)) + Vector3(0, shake(t, 0.05, 0.03).y, 0)
	led.visible = fmod(t, 1.0) < 0.7
	cue_at(0.05, "thud_soft")
	cue_at(0.6, "booooring")
