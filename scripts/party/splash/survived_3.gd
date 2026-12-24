# SURVIVED 3 "Morning after": everybody who made it, one flash; the print lands on the table and gets signed.
extends "res://scripts/party/splash/kit.gd"

const Templates = preload("res://scripts/character/templates.gd")
const T = preload("res://scripts/psx_textures.gd")
const HOLD := 3.0
const FLASH := 0.55
const PEN := Color(0.06, 0.05, 0.14)

var v: Dictionary
var people: Array = []
var lines: Array
var total := 0.0
var wood: Texture2D
var flash: ColorRect

func _build() -> void:
	wood = ImageTexture.create_from_image(T.make("wood").get_image())
	v = view(Color(0.3, 0.16, 0.14), Color(0.66, 0.6, 0.62), null, false)
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	cam.position = Vector3(0, 1.45, 3.6)
	cam.rotation_degrees.x = -4.0
	sun(root, Vector3(-20, 15, 0), Color(1.0, 0.92, 0.82), 0.8)
	box(root, Vector3(9, 4, 0.1), mat(Color(0.85, 0.66, 0.42)), Vector3(0, 2, -1.3))
	box(root, Vector3(9, 0.1, 5), mat(Color(0.3, 0.18, 0.12)), Vector3(0, -0.05, 0.8))
	for i in 26:
		ball(root, 0.04, mat([Color(1, 0.35, 0.3), Color(0.35, 0.8, 1), Color(1, 0.85, 0.25)][i % 3], true),
				Vector3(-2.6 + i * 0.21, 2.25 - 0.14 * absf(sin(i * 0.55)), -1.2), Vector3.ONE, 6)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	# back row standing, front row lower (they crouch)
	for i in 6:
		people.append(person(root, Templates.random_guest(rng), Vector3(-1.75 + i * 0.7, 0.14, -0.55), (2.5 - i) * 0.06))
		await slice()
	for i in 5:
		var t_: Dictionary = Templates.ALL["HOST"] if i == 2 else Templates.random_guest(rng)
		var c := person(root, t_, Vector3(-1.36 + i * 0.68, -0.3 if i != 2 else -0.14, 0.15), (2.0 - i) * 0.08)
		people.append(c)
		await slice()
	for i in people.size():
		if i % 3 != 1:
			people[i].call("set_dance", 4 if i != 8 else 5)
	lines = stroke_lines(word("SURVIVED", true, 0.22), Vector2(130, 180), 33.0)
	total = length(lines)
	canvas(_table)
	flash = ColorRect.new()
	flash.size = Vector2(W, H)
	flash.color = Color(1, 1, 1, 0)
	add_child(flash)
	for i in 14:   # let them get into their moves
		await slice()

func _table(ci: Control) -> void:
	var tex: Texture2D = (v.vp as SubViewport).get_texture()
	if t < FLASH:   # through the viewfinder
		ci.draw_texture_rect(tex, Rect2(0, 0, W, H), false)
		var m := Color(1, 1, 1, 0.8)
		for c: Vector2 in [Vector2(20, 18), Vector2(300, 18), Vector2(20, 222), Vector2(300, 222)]:
			var d := Vector2(signf(160 - c.x), signf(120 - c.y))
			ci.draw_line(c, c + Vector2(d.x * 18, 0), m, 2.0)
			ci.draw_line(c, c + Vector2(0, d.y * 18), m, 2.0)
		if fmod(t, 0.3) < 0.2:
			ci.draw_circle(Vector2(30, 30), 3.5, Color(1, 0.1, 0.1))
		return
	ci.draw_texture_rect(wood, Rect2(0, 0, W, H), true, Color(0.5, 0.36, 0.3))
	for i in 5:   # what is left of the night
		ci.draw_circle([Vector2(16, 30), Vector2(304, 210), Vector2(300, 22), Vector2(12, 214), Vector2(290, 120)][i], 7.0, Color(0.85, 0.66, 0.2))
		ci.draw_arc([Vector2(16, 30), Vector2(304, 210), Vector2(300, 22), Vector2(12, 214), Vector2(290, 120)][i], 7.0, 0, TAU, 12, Color(0.45, 0.3, 0.08), 2.0)
	# the print: falls, turns, settles
	var k := k01(t, FLASH + 0.12, 0.55)
	var s := lerpf(1.3, 1.0, bounce(k))
	var rot := lerpf(0.3, -0.035, out3(k))
	var pos := Vector2(160, 120) + Vector2(0, -20.0 * (1.0 - out3(k)))
	var xf := Transform2D(rot, Vector2(s, s), 0.0, pos) * Transform2D(0.0, Vector2(-130, -108))
	ci.draw_set_transform_matrix(Transform2D(0.0, Vector2(6, 8) * (1.0 + (1.0 - k) * 4.0)) * xf)
	ci.draw_rect(Rect2(0, 0, 260, 216), Color(0, 0, 0, 0.4))
	ci.draw_set_transform_matrix(xf)
	ci.draw_rect(Rect2(0, 0, 260, 216), Color(0.97, 0.95, 0.9))
	ci.draw_texture_rect_region(tex, Rect2(8, 8, 244, 152), Rect2(10, 30, 300, 187))
	# the marker (word coordinates are the screen's: 130 across is the middle of the print)
	var got := total * k01(t, 1.2, 1.25)
	var c := cut(lines, got)
	for p: PackedVector2Array in c[0]:
		fat(ci, p, PEN, 5.5)
	if t > 2.55:
		var a := k01(t, 2.55, 0.3)
		text(ci, "(all of us. mostly.)", Vector2(130, 211), 9, Color(PEN, a * 0.85))
	if t > 1.05 and t < 2.75:
		var tip: Vector2 = c[1] if got > 0.0 else (lines[0] as PackedVector2Array)[0]
		var away := out3(k01(t, 2.45, 0.3)) * 180.0 + (1.0 - out3(k01(t, 1.05, 0.15))) * 120.0
		tip += Vector2(away, away * 0.6)
		var d := Vector2(0.62, 0.78)
		ci.draw_line(tip + d * 2.0, tip + d * 11.0, PEN, 4.0)
		ci.draw_line(tip + d * 10.0, tip + d * 70.0, Color(0.1, 0.1, 0.12), 15.0)
		ci.draw_line(tip + d * 20.0, tip + d * 56.0, Color(0.9, 0.15, 0.2), 15.5)
		ci.draw_line(tip + d * 14.0 + Vector2(-3, 2), tip + d * 64.0 + Vector2(-3, 2), Color(1, 1, 1, 0.45), 2.0)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)

func _tick(_t: float, _dt: float) -> void:
	if at(FLASH):   # everybody freezes mid-move: that is the photo
		for p: Node3D in people:
			p.process_mode = Node.PROCESS_MODE_DISABLED
		(v.vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	flash.color.a = clampf(1.0 - (t - FLASH) * 2.6, 0.0, 1.0) if t >= FLASH else 0.0
	cue_at(FLASH, "thud_soft")
	cue_at(FLASH + 0.55, "thud")
	cue_at(2.6, "yes_1")
