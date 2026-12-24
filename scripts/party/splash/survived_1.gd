# SURVIVED 1 "Sunrise": the sun comes up behind the house and the word, in gold, comes up with it.
extends "res://scripts/party/splash/kit.gd"

const Things = preload("res://scripts/menu/things.gd")
const HOLD := 3.0
const LH := 0.82
const GOLD := "shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float now = 0.0;
varying vec3 lp;
varying vec3 ln;
void vertex() { lp = VERTEX; ln = NORMAL; }
void fragment() {
	float k = clamp(0.5 + lp.y, 0.0, 1.0);
	vec3 up = mix(vec3(1.0, 0.62, 0.08), vec3(1.0, 0.97, 0.62), (k - 0.45) / 0.55);
	vec3 dn = mix(vec3(1.0, 0.76, 0.16), vec3(0.66, 0.24, 0.02), k / 0.45);
	vec3 c = k > 0.45 ? up : dn;
	float s = fract(now * 0.55) * 8.0 - 3.0;
	c = mix(c, vec3(1.0), 1.0 - smoothstep(0.05, 0.16, abs(lp.x + lp.y * 0.6 - s)));
	ALBEDO = pow(abs(ln.z) > 0.5 ? c : vec3(0.42, 0.12, 0.03), vec3(2.2));
}"

var v: Dictionary
var gold: ShaderMaterial
var letters3d: Array = []

func _build() -> void:
	canvas(_sky)
	v = view(Color(0, 0, 0, 0), Color(0.42, 0.36, 0.55))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	cam.position = Vector3(0, 0, 6.0)
	sun(root, Vector3(-18, 50, 0), Color(1.0, 0.6, 0.35), 0.9)
	box(root, Vector3(16, 0.6, 4), mat(Color(0.09, 0.17, 0.1)), Vector3(0, -2.3, -0.8))
	box(root, Vector3(0.7, 0.02, 1.8), mat(Color(0.3, 0.26, 0.28)), Vector3(0, -1.99, 0.6), Vector3(12, 0, 0))
	var house: Node3D = Things.house().node
	house.scale = Vector3.ONE * 6.6
	house.position = Vector3(0, -2.0, 0.2)
	house.rotation_degrees.y = -14.0
	root.add_child(house)
	await slice()
	for d: Array in [[-2.55, 0.9], [-1.85, 0.62], [2.0, 0.75], [2.7, 1.0], [1.45, 0.45], [-1.35, 0.4]]:
		var x: float = d[0]
		var s: float = d[1]
		cyl(root, 0.07 * s, 0.7 * s, mat(Color(0.16, 0.08, 0.05)), Vector3(x, -2.0 + 0.3 * s, 0.1), Vector3.ZERO, 6)
		ball(root, 0.45 * s, mat(Color(0.08, 0.2, 0.12)), Vector3(x, -2.0 + 0.9 * s, 0.1), Vector3(1.0, 1.15, 0.8), 8)
		ball(root, 0.3 * s, mat(Color(0.12, 0.28, 0.13)), Vector3(x + 0.18 * s, -2.0 + 1.2 * s, 0.3), Vector3.ONE, 8)
	gold = ShaderMaterial.new()
	gold.shader = Shader.new()
	gold.shader.code = GOLD
	var letters := word("SURVIVED", false, 0.12)
	for i in letters.size():
		var l: Dictionary = letters[i]
		var g := solid(l.polys, 0.34, gold, gold)
		(g.get_child(1) as MeshInstance3D).material_override = gold
		var back_ := solid(l.polys, 0.2, mat(Color(0.22, 0.05, 0.12), true), mat(Color(0.22, 0.05, 0.12), true))
		back_.scale = Vector3(1.14, 1.1, 1.0)
		back_.position.z = -0.2
		var n := Node3D.new()
		n.add_child(back_)
		n.add_child(g)
		n.scale = Vector3.ONE * LH * 0.98
		root.add_child(n)
		letters3d.append({"n": n, "x": float(l.x) * LH, "i": i})
		await slice()
	canvas(_birds)

func _sky(ci: Control) -> void:
	var day := out3(k01(t, 0.0, 2.6))
	var stops := [Color(0.05, 0.04, 0.2).lerp(Color(0.16, 0.3, 0.62), day), Color(0.2, 0.08, 0.32).lerp(Color(0.86, 0.36, 0.48), day),
			Color(0.45, 0.12, 0.3).lerp(Color(1.0, 0.68, 0.25), day)]
	for i in 48:
		var k := i / 47.0
		var c: Color = stops[0].lerp(stops[1], k * 1.7) if k < 0.59 else stops[1].lerp(stops[2], (k - 0.59) / 0.41)
		ci.draw_rect(Rect2(0, i * 5, W, 5), c)
	for i in 30:   # the last stars
		ci.draw_rect(Rect2((i * 97) % 320, (i * 53) % 90, 1, 1), Color(1, 1, 1, 0.8 * (1.0 - day)))
	var at_ := Vector2(160, lerpf(236.0, 108.0, out3(k01(t, 0.0, 2.2))))
	for i in 16:
		var a := TAU * i / 16.0 + t * 0.12
		ci.draw_colored_polygon(PackedVector2Array([at_, at_ + Vector2.from_angle(a - 0.075) * 320.0, at_ + Vector2.from_angle(a + 0.075) * 320.0]),
				Color(1.0, 0.85, 0.4, 0.13 * day))
	for r: Array in [[74.0, 0.12], [58.0, 0.2], [46.0, 1.0]]:
		ci.draw_circle(at_, r[0], Color(1.0, 0.86, 0.42, r[1]))

func _birds(ci: Control) -> void:
	for i in 6:
		var u := t - 0.9 - i * 0.17
		var p := Vector2(-20 + u * 74.0 - i * 4, 40 + (i % 3) * 13 - u * 6.0 + sin(u * 2.0 + i) * 4.0)
		if i >= 4:
			p = Vector2(345 - u * 58.0, 26 + (i - 4) * 20)
		var flap := sin(t * 13.0 + i * 2.0) * 3.5
		ci.draw_polyline(PackedVector2Array([p + Vector2(-6, -flap), p + Vector2(-2, 0), p, p + Vector2(2, 0), p + Vector2(6, -flap)]), Color(0.12, 0.04, 0.12), 1.5)

func _tick(_t: float, _dt: float) -> void:
	gold.set_shader_parameter("now", t + 0.4)
	for l: Dictionary in letters3d:
		var i: int = l.i
		var k := back(k01(t, 0.05 + i * 0.07, 0.9))
		var n: Node3D = l.n
		n.position = Vector3(l.x, lerpf(-2.1, 0.68, k) + sin(t * 2.0 - i * 0.55) * 0.035, -0.5)
		n.rotation = Vector3(lerpf(0.9, -0.08, k), sin(t * 1.1 + i * 0.3) * 0.09, 0)
	(v.cam as Camera3D).position.z = 6.25 - 0.3 * out3(k01(t, 0.0, 4.0))
	cue_at(0.15, "fanfare_full")
