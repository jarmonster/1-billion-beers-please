# WASTED 1 "Heart monitor": the green trace writes the word on the ambulance monitor, then goes flat.
extends "res://scripts/party/splash/kit.gd"

const HOLD := 2.9
const GREEN := Color(0.25, 1.0, 0.45)
const START := 0.25
const DRAWN := 1.75   # the word stands, the line goes on flat

var v: Dictionary
var letters: Array
var lines: Array = []
var total := 0.0
var leds: Array = []
var red: OmniLight3D

func _build() -> void:
	letters = word("WASTED", true, 0.22)
	# one unbroken trace: heartbeats, then each stroke of the word, joined by faint moves (odd entries are bright)
	var at_ := Vector2(-4, 150)
	var beats := PackedVector2Array([at_])
	for x: float in [6.0]:
		beats.append_array(PackedVector2Array([Vector2(x, 150), Vector2(x + 3, 122), Vector2(x + 6, 170), Vector2(x + 9, 150)]))
	at_ = beats[beats.size() - 1]
	var h := 272.0 / width(letters)
	var move := beats
	for l: Dictionary in letters:
		var xf := Transform2D(0.0, Vector2(h, h), 0.0, Vector2(166 + float(l.x) * h, 138 - h * 0.5))
		for stroke: PackedVector2Array in l.polys:
			var px: PackedVector2Array = xf * stroke
			move.append(px[0])
			lines.append(move)
			lines.append(px)
			move = PackedVector2Array([px[px.size() - 1]])
	move.append(Vector2(move[0].x + 6, 150))
	move.append(Vector2(324, 150))
	lines.append(move)
	total = length(lines)
	var scr := page(_screen)
	await slice()
	v = view(Color(0.03, 0.03, 0.05), Color(0.35, 0.35, 0.42))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	sun(root, Vector3(-30, -25, 0), Color(0.8, 0.85, 1.0), 0.7)
	red = lamp(root, Vector3(-2.6, 1.2, 0.8), Color(1, 0.05, 0.02), 3.0, 5.0)
	var beige := mat(Color(0.62, 0.6, 0.5))
	var dark := mat(Color(0.12, 0.12, 0.13))
	box(root, Vector3(3.44, 2.5, 0.6), beige, Vector3(0, -0.07, -0.34))
	box(root, Vector3(3.18, 2.4 * 0.99, 0.04), dark, Vector3(0, 0.02, -0.05))
	sheet(root, 3.0, 2.25, tex_mat(scr.get_texture()), func(u: float, w: float) -> float:
		return 0.06 * sin(u * PI) * sin(w * PI), 16, 12)
	for x: float in [-1.6, 1.6]:
		cyl(root, 0.05, 2.2, dark, Vector3(x * 1.13, -0.1, -0.2))
	for i in 3:
		cyl(root, 0.11, 0.1, dark, Vector3(-1.1 + i * 0.34, -1.24, -0.02), Vector3(90, 0, 0), 10)
		leds.append(ball(root, 0.035, mat(Color(1, 0.1, 0.05) if i == 0 else GREEN, true), Vector3(0.6 + i * 0.3, -1.24, -0.02)))
	box(root, Vector3(1.3, 0.14, 0.5), beige, Vector3(0, 1.26, -0.3))
	await slice()

func _screen(ci: Control) -> void:
	ci.draw_rect(Rect2(0, 0, W, H), Color(0.0, 0.05, 0.03))
	for x in range(0, 320, 16):
		ci.draw_rect(Rect2(x, 0, 1, H), Color(0.1, 0.35, 0.2, 0.45))
	for y in range(6, 240, 16):
		ci.draw_rect(Rect2(0, y, W, 1), Color(0.1, 0.35, 0.2, 0.45))
	var k := k01(t, START, DRAWN - START)
	var c := cut(lines, total * k)
	var tip: Vector2 = c[1]
	var shown: Array = c[0]
	for i in shown.size():
		if i % 2 == 0 and i > 0 and i < lines.size() - 1:
			ci.draw_polyline(shown[i], Color(GREEN, 0.22), 1.0)
		elif i % 2 == 1:
			ci.draw_polyline(shown[i], Color(GREEN, 0.25), 15.0)
			ci.draw_polyline(shown[i], Color(GREEN, 0.6), 9.0)
			ci.draw_polyline(shown[i], Color(0.82, 1.0, 0.86), 4.0)
		else:
			ci.draw_polyline(shown[i], Color(GREEN, 0.4), 6.0)
			ci.draw_polyline(shown[i], Color(0.75, 1.0, 0.8), 2.0)
	if k < 1.0:
		ci.draw_circle(tip, 5.0, Color.WHITE)
	else:   # a last runner along the flat line
		var x := fmod((t - DRAWN) * 130.0, 400.0)
		for i in 8:
			ci.draw_rect(Rect2(x - i * 5, 149, 5, 3), Color(1, 1, 1, 0.8 - i * 0.1))
	var dead := t > DRAWN + 0.15
	var bpm := "---" if dead else "%d" % (150 - int(k * 90) + int(sin(t * 23.0) * 9))
	text(ci, "BPM", Vector2(14, 24), 10, Color(GREEN, 0.8), false)
	text(ci, bpm, Vector2(14, 48), 26, GREEN, false)
	text(ci, "PATIENT: HOST", Vector2(262, 22), 10, Color(GREEN, 0.8))
	text(ci, "VISIT 2 OF 2", Vector2(262, 36), 10, Color(GREEN, 0.8))
	if dead and fmod(t, 0.6) < 0.4:
		ci.draw_rect(Rect2(96, 184, 128, 22), Color(1, 0.15, 0.1))
		text(ci, "FLATLINE", Vector2(160, 201), 16, Color.WHITE)

func _tick(_t: float, _dt: float) -> void:
	var cam: Camera3D = v.cam
	# close on the screen while it writes, then back to see the machine
	var z := lerpf(3.0, 3.55, out3(k01(t, DRAWN, 0.8)))
	cam.position = Vector3(0, -0.02, z) + Vector3(shake(t, DRAWN + 0.15, 0.03).x, 0, 0)
	red.light_energy = 3.0 * pow(0.5 + 0.5 * sin(t * 9.0), 2.0)
	(leds[0] as Node3D).visible = fmod(t, 0.3) < 0.15 or t > DRAWN
	for i in 4:
		cue_at(0.2 + i * 0.36, "heart")
	cue_at(DRAWN + 0.15, "thud_soft")
	cue_at(DRAWN + 0.3, "siren_ambulance")
