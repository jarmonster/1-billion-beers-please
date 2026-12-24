# LAME 2 "Neon": the sign over the bar buzzes on; one letter is broken, then half of it gives up.
extends "res://scripts/party/splash/kit.gd"

const T = preload("res://scripts/psx_textures.gd")
const HOLD := 2.7
const PINK := Color(1.0, 0.1, 0.55)
const CYAN := Color(0.1, 0.85, 1.0)

var v: Dictionary
var signs: Array = []   # {mats, halo lamp, col}
var sparks: Array = []

func _build() -> void:
	v = view(Color(0.01, 0.005, 0.015), Color(0.11, 0.09, 0.14))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	cam.position = Vector3(0, 0, 4.3)
	var e: Environment = v.env
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_strength = 1.15
	e.glow_bloom = 0.1
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var wall := tex_mat(ImageTexture.create_from_image(T.make("brick").get_image()), false, Vector2(5, 4))
	wall.albedo_color = Color(0.55, 0.42, 0.45)
	sheet(root, 7.0, 5.0, wall).position.z = -0.2
	box(root, Vector3(3.9, 0.05, 0.03), mat(Color(0.1, 0.1, 0.12)), Vector3(0, -0.02, -0.14))
	await slice()
	var letters := word("LAME", true, 0.36)
	var h := 1.05
	for i in letters.size():
		var l: Dictionary = letters[i]
		var col := PINK if i < 2 else CYAN
		var m := mat(col, true)
		var core := mat(Color.WHITE, true)
		for stroke: PackedVector2Array in l.polys:
			var path := PackedVector3Array()
			for p: Vector2 in stroke:
				path.append(Vector3((float(l.x) + p.x) * h, -p.y * h, 0))
			path = smooth(path, 2)
			tube(root, path, 0.05, m, 8)
			var thin := tube(root, path, 0.018, core, 5)
			thin.position.z = 0.05
			for k in [0, path.size() - 1]:
				box(root, Vector3(0.09, 0.09, 0.16), mat(Color(0.08, 0.08, 0.09)), path[k] + Vector3(0, 0, -0.09))
		signs.append({"m": m, "core": core, "col": col, "lamp": lamp(root, Vector3(float(l.x) * h, 0, 0.25), col, 1.0, 2.2), "x": float(l.x) * h})
		await slice()
	for i in 10:
		sparks.append(box(root, Vector3(0.025, 0.025, 0.02), mat(Color(1.0, 0.85, 0.4), true)))
	await slice()

# 0 dead .. 1 lit
func _power(i: int) -> float:
	var on := 0.2 + i * 0.12
	if t < on:
		return 0.0
	if t < on + 0.18:
		return 1.0 if fmod(t * 17.0, 1.0) > 0.4 else 0.15
	var p := 0.94 + 0.06 * sin(t * 50.0 + i)
	if i == 1:   # the broken one
		var f := sin(t * 31.0) + sin(t * 13.0) + sin(t * 4.3)
		p = 0.12 if f > 1.0 or (t > 1.45 and t < 1.7) else p
	if i >= 2 and t > 2.05:   # half of it goes
		p = (0.8 if fmod(t * 23.0, 1.0) > 0.6 else 0.0) if t < 2.3 else 0.0
	return p

func _tick(_t: float, _dt: float) -> void:
	for i in signs.size():
		var s: Dictionary = signs[i]
		var p := _power(i)
		var col: Color = s.col
		var glass := Color(0.3, 0.26, 0.32)   # unlit glass still shows the letter
		(s.m as StandardMaterial3D).albedo_color = glass.lerp(col * 1.25, p)
		(s.core as StandardMaterial3D).albedo_color = glass.lerp(Color(1.0, 0.92, 0.95), p)
		(s.lamp as OmniLight3D).light_energy = 1.3 * p
	var at_: float = float(signs[2].x)
	for i in sparks.size():
		var u := t - 2.05 - (i % 3) * 0.04
		var sp: MeshInstance3D = sparks[i]
		sp.visible = u > 0.0 and u < 0.7
		var a := i * 2.3
		sp.position = Vector3(at_ - 0.3 + cos(a) * u * 0.7, -0.45 + sin(a) * u * 0.5 - u * u * 2.2 + 0.2 * u, 0.15)
	var cam: Camera3D = v.cam
	cam.position = Vector3(sin(t * 0.5) * 0.1, 0.0, 4.5 - 0.3 * out3(k01(t, 0.0, 3.5)))
	cue_at(0.25, "thud_soft")
	cue_at(2.05, "smash")
	cue_at(2.5, "lame")
