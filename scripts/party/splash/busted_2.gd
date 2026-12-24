# BUSTED 2 "Crime scene": police tape snaps across the picture from all sides, the word stencilled on the last one,
# red and blue light sweeping over the wet floor with the patrol car behind.
extends "res://scripts/party/splash/kit.gd"

const Catalog = preload("res://scripts/props/catalog.gd")
const HOLD := 2.5
const YELLOW := Color(1.0, 0.8, 0.05)
# [anchor x, y, z, angle, height, from, texture]
const TAPES := [[-2.4, 2.35, -0.9, -13.0, 0.2, 0.05, 0], [2.4, 0.4, -0.5, 185.0, 0.22, 0.17, 0], [-2.4, 0.12, 0.6, 8.0, 0.2, 0.28, 0],
	[2.4, 2.2, 0.1, 168.0, 0.22, 0.38, 0], [-2.1, 0.95, 0.55, 3.0, 0.74, 0.5, 1]]

var v: Dictionary
var strips: Array = []
var red: OmniLight3D
var blue: OmniLight3D
var bar: Array = []

func _build() -> void:
	v = view(Color(0.015, 0.015, 0.035), Color(0.22, 0.22, 0.3))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 42.0
	cam.position = Vector3(0, 1.45, 4.2)
	cam.rotation_degrees.x = -3.0
	sun(root, Vector3(-40, 20, 0), Color(0.7, 0.75, 1.0), 0.45)
	var small := page(_police_line, Vector2i(256, 24))
	var big := page(_stencil, Vector2i(320, 66))
	# the car, its mirror image under the wet floor, and puddles
	for flip: float in [1.0, -1.0]:
		var car := Catalog.make("police_car")
		car.position = Vector3(0.5, 0.0, -3.1)
		car.rotation_degrees.y = 72.0
		car.scale.y = flip
		root.add_child(car)
		for i in 2:
			var b := box(root, Vector3(0.34, 0.13, 0.3), mat(Color(1, 0.08, 0.05) if i == 0 else Color(0.1, 0.25, 1), true),
					Vector3(0.5 + (i - 0.5) * 0.45, flip * 1.72, -3.1))
			bar.append(b)
		await slice()
	box(root, Vector3(30, 0.02, 30), mat(Color(0.05, 0.05, 0.08, 0.72), false, 0.0, 0.12, 0.3), Vector3(0, -0.01, -5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 60:
		box(root, Vector3(rng.randf_range(0.05, 0.4), 0.004, 0.02), mat(Color(0.25, 0.3, 0.45, 0.5), true),
				Vector3(rng.randf_range(-3.5, 3.5), 0.006, rng.randf_range(-3.0, 2.5)))
	red = lamp(root, Vector3(-2, 0.5, 0.5), Color(1, 0.05, 0.02), 4.0, 5.0)
	blue = lamp(root, Vector3(2, 0.5, 0.5), Color(0.05, 0.2, 1), 4.0, 5.0)
	await slice()
	for d: Array in TAPES:
		var pivot := Node3D.new()
		pivot.position = Vector3(d[0], d[1], d[2])
		pivot.rotation_degrees.z = d[3]
		root.add_child(pivot)
		var wide: float = 4.2 if int(d[6]) == 1 else 5.6
		var tex: Texture2D = (big if int(d[6]) == 1 else small).get_texture()
		var m := tex_mat(tex, false)
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_energy_multiplier = 0.55
		m.albedo_color = Color(0.6, 0.6, 0.6)
		if int(d[6]) == 0:
			m.uv1_scale = Vector3(1.0, 1.0, 1.0)
		if absf(float(d[3])) > 90.0:   # hung from the right: keep the print upright
			m.uv1_scale = Vector3(-1, -1, 1)
			m.uv1_offset = Vector3(1, 1, 0)
		var s := sheet(pivot, wide, d[4], m, func(u: float, w: float) -> float: return sin(u * 9.0) * 0.035 + (w - 0.5) * sin(u * 5.0) * 0.12, 24, 2)
		s.position.x = wide * 0.5
		pivot.visible = false
		strips.append([pivot, d])

func _police_line(ci: Control) -> void:
	ci.draw_rect(Rect2(0, 0, 256, 24), YELLOW)
	ci.draw_rect(Rect2(0, 0, 256, 3), Color.BLACK)
	ci.draw_rect(Rect2(0, 21, 256, 3), Color.BLACK)
	text(ci, "POLICE LINE - PARTY OVER - POLICE LINE", Vector2(128, 17), 12, Color.BLACK)

func _stencil(ci: Control) -> void:
	ci.draw_rect(Rect2(0, 0, 320, 66), YELLOW)
	for i in 24:
		for y: float in [0.0, 58.0]:
			ci.draw_colored_polygon(PackedVector2Array([Vector2(i * 16, y), Vector2(i * 16 + 8, y), Vector2(i * 16 + 2, y + 8), Vector2(i * 16 - 6, y + 8)]), Color.BLACK)
	draw_word(ci, word("BUSTED", false, 0.13), Vector2(160, 33), 46.0, Color(0.05, 0.04, 0.02))
	for x: int in range(0, 320, 3):   # worn paint
		var y := 12 + (x * 37) % 41
		ci.draw_rect(Rect2(x, y, 2, 1), YELLOW)
	ci.draw_rect(Rect2(0, 27, 320, 1), YELLOW)   # the stencil's bridge

func _tick(_t: float, _dt: float) -> void:
	for i in strips.size():
		var pivot: Node3D = strips[i][0]
		var d: Array = strips[i][1]
		var from: float = d[5]
		var k := k01(t, from, 0.2)
		pivot.visible = k > 0.0
		pivot.scale.x = maxf(0.001, back(k))
		var u := t - from - 0.2
		var wob := sin(u * 38.0) * maxf(0.0, 1.0 - u * 2.2) if u > 0.0 else 0.0
		pivot.position.y = float(d[1]) + wob * 0.07 + sin(t * 2.0 + i) * 0.012
		pivot.rotation_degrees.x = wob * 12.0 + sin(t * 2.6 + i * 2.0) * 3.0
		cue_at(from + 0.18, "thud" if i == TAPES.size() - 1 else "thud_soft")
	var a := t * 7.0
	red.position = Vector3(cos(a) * 2.6, 0.7, sin(a) * 1.6 - 0.2)
	blue.position = Vector3(-cos(a) * 2.6, 0.7, -sin(a) * 1.6 - 0.2)
	var left := fmod(t, 0.5) < 0.25
	for i in bar.size():
		(bar[i] as MeshInstance3D).scale = Vector3.ONE * (1.35 if (i % 2 == 0) == left else 0.8)
	(v.cam as Camera3D).position = Vector3(shake(t, 0.68, 0.03).x, 1.45 + shake(t, 0.68, 0.03).y, 4.2 - 0.3 * out3(k01(t, 0.5, 4.0)))
	cue_at(0.1, "siren")
