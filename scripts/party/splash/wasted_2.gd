# WASTED 2 "Last round": the word as glass letters full of beer; they drop onto the bar, tip over one by one and pour out.
extends "res://scripts/party/splash/kit.gd"

const HOLD := 3.1
const H_ := 0.76   # letter height, m
const GLASS := "shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform float level = 10.0;
uniform float side = 0.0;
varying vec3 wp;
varying vec3 lp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; lp = VERTEX; }
void fragment() {
	float wave = sin(wp.x * 14.0 + TIME * 5.0) * 0.008;
	float d = level + wave - wp.y;
	float shine = step(0.83, fract((lp.x * 1.3 + lp.y * 0.25) * 1.7 + 0.1));
	vec3 c;
	float a = 1.0;
	if (d > 0.0) {
		c = mix(vec3(1.0, 0.72, 0.06), vec3(0.85, 0.38, 0.0), clamp(d * 1.6, 0.0, 1.0));
		if (d < 0.05) c = vec3(1.0, 0.97, 0.86);
		else {
			vec2 q = vec2(lp.x * 22.0, lp.y * 22.0 - TIME * 4.0);
			vec2 cell = floor(q);
			float r = fract(sin(dot(cell, vec2(12.9, 78.2))) * 43758.5);
			if (r > 0.82 && length(fract(q) - 0.5) < 0.22) c = vec3(1.0, 0.93, 0.6);
		}
		c = mix(c, vec3(1.0, 0.95, 0.75), shine * 0.45);
	} else {
		c = mix(vec3(0.55, 0.75, 0.82), vec3(1.0), shine);
		a = 0.55 + shine * 0.35;
	}
	ALBEDO = pow(c * (1.0 - side * 0.3) + side * (d > 0.0 ? 0.0 : 0.25), vec3(2.2));
	ALPHA = a + side * (d > 0.0 ? 0.0 : 0.3);
}"

var v: Dictionary
var glasses: Array = []   # {node, mats, pivot, x, w, dir, drops, puddle}
var sh := Shader.new()

func _glass_mat(side: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("side", side)
	return m

func _build() -> void:
	sh.code = GLASS
	v = view(Color(0.05, 0.02, 0.05), Color(0.5, 0.45, 0.5))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 35.0
	cam.position = Vector3(0, 1.0, 5.1)
	cam.rotation_degrees.x = -7.0
	sun(root, Vector3(-40, 20, 0), Color(1.0, 0.9, 0.8), 0.6)
	lamp(root, Vector3(0, 1.6, 0.8), Color(1.0, 0.6, 0.2), 1.2, 5.0)
	box(root, Vector3(9, 0.12, 1.5), mat(Color(0.23, 0.11, 0.05), false, 0.0, 0.25), Vector3(0, -0.06, -0.1))
	box(root, Vector3(9, 0.03, 0.03), mat(Color(0.8, 0.6, 0.2), false, 0.0, 0.3, 0.8), Vector3(0, 0.0, 0.66))
	for i in 40:   # bar lights behind
		ball(root, 0.025, mat([Color(1, 0.3, 0.5), Color(0.3, 0.7, 1), Color(1, 0.8, 0.2)][i % 3], true),
				Vector3(-3.9 + i * 0.2, 1.75 + 0.09 * sin(i * 1.3), -1.6), Vector3.ONE, 6)
	await slice()
	var letters := word("WASTED", false, 0.17)
	var order := [-1, -1, -1, -1, -1, -1]   # like drunk dominoes
	for i in letters.size():
		var l: Dictionary = letters[i]
		var w: float = float(l.w) * H_
		var dir: float = order[i]
		var pivot := Node3D.new()   # the bottom corner it tips over
		root.add_child(pivot)
		var front := _glass_mat(0.0)
		var side := _glass_mat(1.0)
		var g := solid(l.polys, 0.3, front, front)
		(g.get_child(1) as MeshInstance3D).material_override = side
		g.scale = Vector3.ONE * H_
		g.position = Vector3(-dir * w * 0.5, H_ * 0.5, 0)
		pivot.add_child(g)
		var drops := []
		var dm := mat(Color(1.0, 0.65, 0.05), true)
		for n in 14:
			var d := ball(root, 0.028, dm, Vector3.ZERO, Vector3(1, 1.6, 1), 6)
			d.visible = false
			drops.append(d)
		var puddle := cyl(root, 0.3, 0.008, mat(Color(1.0, 0.6, 0.03, 0.8), true), Vector3.ZERO, Vector3.ZERO, 14)
		puddle.visible = false
		glasses.append({"pivot": pivot, "mats": [front, side], "x": float(l.x) * H_, "w": w, "dir": dir, "drops": drops, "puddle": puddle, "i": i})
		await slice()

func _tick(_t: float, _dt: float) -> void:
	for g: Dictionary in glasses:
		var i: int = g.i
		var dir: float = g.dir
		var w: float = g.w
		var drop := k01(t, 0.04 * i, 0.42)
		var tip_at := 1.25 + 0.17 * (5 - i)
		var tip := bounce(k01(t, tip_at, 0.6))
		var ang: float = -dir * tip * deg_to_rad(12.0 + 3.0 * (i % 3))
		var pivot: Node3D = g.pivot
		pivot.position = Vector3(float(g.x) + dir * w * 0.5, (1.0 - bounce(drop)) * 2.2, 0)
		pivot.rotation.z = ang
		var drained := k01(t, tip_at + 0.25, 1.6)
		# the beer keeps a level surface while the glass leans
		var top := H_ * cos(ang) + w * absf(sin(ang))
		var level := lerpf(top * 0.86, top * 0.45, drained) + pivot.position.y
		for m: ShaderMaterial in g.mats:
			m.set_shader_parameter("level", level)
		var lip := pivot.position + Basis(Vector3.BACK, ang) * Vector3(0.0 if dir > 0 else 0.0, H_ * 0.93, 0.1)
		var pouring := t > tip_at + 0.25 and drained < 1.0
		for n in (g.drops as Array).size():
			var d: MeshInstance3D = g.drops[n]
			var u := fmod(t * 1.7 + n / 14.0, 1.0)
			d.visible = pouring
			d.position = Vector3(lip.x + dir * (u * 0.3), lerpf(lip.y, 0.02, u * u), lip.z + u * 0.12 + 0.02 * sin(n * 9.0))
		var pd: MeshInstance3D = g.puddle
		var s := out3(k01(t, tip_at + 0.55, 2.2))
		pd.visible = s > 0.0
		pd.position = Vector3(lip.x + dir * 0.3, 0.006 + i * 0.001, 0.25)
		pd.scale = Vector3(s, 1, s * 0.75)
		if i % 2 == 0:
			cue_at(tip_at + 0.45, "thud_soft")
	cue_at(0.3, "thud")
	var cam: Camera3D = v.cam
	var hit := shake(t, 0.24, 0.035)
	cam.position = Vector3(hit.x, 1.0 + hit.y, 5.1 - 0.35 * out3(k01(t, 0.3, 4.0)))
