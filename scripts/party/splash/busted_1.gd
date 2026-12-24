# BUSTED 1 "Booking photo": the host against a height chart holds the slate with the word; flash, turn, flash.
extends "res://scripts/party/splash/kit.gd"

const Templates = preload("res://scripts/character/templates.gd")
const HOLD := 2.9

var v: Dictionary
var host: Node3D
var slate := Node3D.new()
var flash: ColorRect

func _build() -> void:
	v = view(Color(0.1, 0.1, 0.11), Color(0.5, 0.56, 0.7))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 30.0
	cam.position = Vector3(0, 1.47, 1.9)
	sun(root, Vector3(-25, 30, 0), Color(0.95, 0.96, 1.0), 0.7)
	lamp(root, Vector3(-1.0, 1.9, 0.9), Color(0.8, 0.85, 1.0), 0.5, 4.0)
	# the height chart
	box(root, Vector3(3.0, 2.6, 0.1), mat(Color(0.56, 0.58, 0.55)), Vector3(0, 1.3, -0.55))
	var ink := mat(Color(0.12, 0.11, 0.1), true)
	for i in range(8, 23):
		var y := i * 0.1
		var big := i % 5 == 0
		box(root, Vector3(3.0, 0.014 if big else 0.005, 0.01), ink, Vector3(0, y, -0.495))
		for x: float in [-0.56, 0.56]:
			var l := Label3D.new()
			l.text = "%d" % (i * 10)
			l.font_size = 40
			l.pixel_size = 0.0016
			l.modulate = Color(0.12, 0.11, 0.1)
			l.outline_size = 0
			l.position = Vector3(x, y + 0.04, -0.49)
			root.add_child(l)
	await slice()
	host = person(root, Templates.ALL["HOST"], Vector3.ZERO)
	await slice()
	# the slate, gripped at both ends
	root.add_child(slate)
	box(slate, Vector3(0.76, 0.27, 0.03), mat(Color(0.5, 0.36, 0.2)))
	box(slate, Vector3(0.72, 0.23, 0.01), mat(Color(0.035, 0.05, 0.06), true), Vector3(0, 0, 0.016))
	var chalk := mat(Color(0.97, 0.96, 0.9), true)
	for l: Dictionary in word("BUSTED", false, 0.11):
		var g := solid(l.polys, 0.02, chalk, mat(Color(0.5, 0.5, 0.48), true))
		g.scale = Vector3(0.145, 0.145, 0.145)
		g.position = Vector3(float(l.x) * 0.145, 0.028, 0.026)
		slate.add_child(g)
	var no := Label3D.new()
	no.text = "No. 000001   NOISE, 3 A.M."
	no.font_size = 32
	no.outline_size = 0
	no.pixel_size = 0.0012
	no.modulate = Color(0.75, 0.75, 0.7)
	no.position = Vector3(0, -0.083, 0.03)
	slate.add_child(no)
	(v.rect as TextureRect).material = shader_mat(PHOTO_SH, {"grey": 0.45, "tint": Color(0.93, 0.98, 1.0)})
	canvas(_frame)
	flash = ColorRect.new()
	flash.size = Vector2(W, H)
	flash.color = Color(1, 1, 1, 0)
	add_child(flash)
	await slice()

func _frame(ci: Control) -> void:
	for i in 14:
		ci.draw_rect(Rect2(i, i, W - 2 * i, H - 2 * i), Color(0, 0, 0, 0.05 * (1.0 - i / 14.0) * 2.0), false, 1.0)
	if t > 0.75:   # the camera's date stamp
		text(ci, "03:12  '03", Vector2(276, 231), 9, Color(1.0, 0.55, 0.1))

func _tick(_t: float, _dt: float) -> void:
	var turn := out3(k01(t, 1.75, 0.35))
	host.rotation.y = turn * PI * 0.5
	if turn < 0.5:
		host.set("pose", {"hip": 0.925, "pz": 0.0, "sp": 0.0, "np": 0.03 + 0.02 * sin(t * 2.0), "ny": 0.0, "nz": 0.0,
			"l": Vector3(0.4, 1.23, 0.37), "r": Vector3(-0.4, 1.23, 0.37), "fl": Vector3.ZERO, "fr": Vector3.ZERO})
	else:
		host.set("pose", {})
	var up := back(k01(t, 0.05, 0.35))
	slate.position = Vector3(0, lerpf(0.75, 1.23, up), 0.36)
	slate.rotation_degrees.z = (1.0 - up) * -14.0 + sin(t * 1.7) * 0.5 + (sin((t - 0.4) * 30.0) * 3.0 * maxf(0.0, 1.0 - (t - 0.4) * 4.0) if t > 0.4 else 0.0)
	var a := 0.0
	for f: float in [0.7, 2.25]:
		if t > f:
			a = maxf(a, 1.0 - (t - f) * 3.5)
	flash.color.a = a
	(v.cam as Camera3D).position = Vector3(shake(t, 0.38, 0.008).x, 1.47 + shake(t, 0.38, 0.008).y, 1.9 - 0.04 * k01(t, 2.3, 3.0))
	cue_at(0.38, "thud")
	cue_at(0.7, "thud_soft")
	cue_at(2.25, "thud_soft")
