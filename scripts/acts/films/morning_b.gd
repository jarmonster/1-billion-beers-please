# Before act 3, version B: through the player's eyes. They open on the floor of the party room, blurred, among bottles; a face
# bends over them; a car door outside; the two up there look at each other. Morning.
extends "res://scripts/acts/films/film.gd"

const EYE := Vector3(11.3, 3.13, 1.9)
const FACE := Vector3(11.3, 4.22, 1.56)
const CLONK := 7.3
const STREET := 8.1
const BACK := 10.1
const LIDS := "shader_type canvas_item;
uniform sampler2D scr : hint_screen_texture, repeat_disable, filter_linear;
uniform float open = 0.0;
uniform float blur = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	vec3 c = texture(scr, SCREEN_UV).rgb;
	if (blur > 0.01) {
		vec2 two = vec2(0.018, 0.006) * blur;   // seeing double, too
		c = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 2.4;
			vec2 o = vec2(cos(a), sin(a) * 1.33) * sqrt(float(i) + 0.5) * 0.0052 * blur;
			c += 0.5 * (texture(scr, SCREEN_UV + o + two).rgb + texture(scr, SCREEN_UV + o - two).rgb);
		}
		c /= 12.0;
	}
	float edge = open * 0.95 * (1.0 - 1.5 * p.x * p.x) - 0.02;
	float lid = smoothstep(edge - 0.03, edge + 0.015, abs(p.y));
	COLOR = vec4(mix(c, vec3(0.03, 0.012, 0.01), lid), 1.0);
}"

var caro: CharacterBody3D
var juan: CharacterBody3D
var marc: CharacterBody3D
var lids := ShaderMaterial.new()

func build() -> void:
	length = 14.6
	Daylight.apply(main, "morning")
	var layer := CanvasLayer.new()
	layer.layer = 90   # under the captions
	stage.add_child(layer)
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = LIDS
	lids.shader = sh
	r.material = lids
	layer.add_child(r)
	for b: Array in [["beer", 10.55, 1.35, 70.0, false], ["cup", 10.85, 0.75, 20.0, false], ["beer", 10.1, 1.0, 0.0, true], ["beer", 9.75, 1.6, 0.0, true], ["cup", 10.25, 0.45, 0.0, true],
			["beer", 9.6, 0.2, 130.0, false], ["beer", 11.0, -0.1, 0.0, true], ["cup", 9.2, 0.9, 0.0, false], ["beer", 10.6, -0.4, 200.0, false], ["beer", 12.1, 2.6, 0.0, true]]:
		litter(b[0], Vector3(b[1], 3.0, b[2]), b[3], b[4])
	prop("trash_bag_full", Vector3(8.9, 3, 0.1), 30)
	caro = mate("Caro", Vector3(8.7, 3, -0.7), 60)
	juan = mate("Juan", Vector3(11.3, 3, 2.75), 180)
	juan.visible = false
	walk(caro, 1.7, 4.1, [Vector3(8.75, 3, 1.9), Vector3(9.9, 3, 1.3), Vector3(11.0, 3, 1.05), Vector3(11.3, 3, 1.2)])
	# 1: sideways on the floor
	shot(0, 4.3, EYE, EYE, Vector3(9.9, 3.17, 1.05), Vector3(9.95, 3.2, 1.0), 62, {"up": Vector3(0.45, 0.8, -0.35)})
	# 2: onto the back, up at the face
	shot(4.3, 5.5, EYE, EYE, Vector3(9.95, 3.2, 1.0), FACE, 62, {"up": Vector3(0.45, 0.8, -0.35), "up2": Vector3(0, 0.05, 1), "fov2": 46.0})
	shot(5.5, STREET, EYE, EYE, FACE, FACE, 46, {"up": Vector3(0, 0.05, 1)})
	say(5.7, "", "\"are you alive?\"")
	say(CLONK - 0.35, "", "")
	say(CLONK, "", "a car door, outside")
	sound(CLONK, "door", 0.0)
	# 3: he is early
	shot(STREET, BACK, Vector3(-5.2, 3.3, 18.6), Vector3(-4.9, 3.1, 19.0), Vector3(-3.0, 0.9, 24.0), Vector3(-2.9, 1.0, 24.0), 40)
	var car := Car.make()
	stage.add_child(car)
	car.position = Vector3(-2.6, -0.07, 25.5)
	car.rotation.y = -PI * 0.5
	marc = person(Marc.LOOKS[1], Vector3(-3.3, 0, 23.3), 180)
	say(STREET + 0.25, "", "the landlord is early")
	# 4: the two look at each other
	shot(BACK, length, EYE, EYE + Vector3(0, 0.05, 0), FACE + Vector3(0, 0, 0.08), FACE + Vector3(0, 0, 0.08), 60, {"up": Vector3(0, 0.05, 1)})
	say(BACK, "", "")
	say(BACK + 2.0, "4 MINUTES", "until the landlord is here")

func _open() -> float:   # the eyelids
	var o := 0.30 * step(0.5, 0.95, t) * (1.0 - step(1.25, 1.5, t)) + 0.55 * step(1.9, 2.4, t) * (1.0 - step(2.9, 3.05, t)) + step(3.1, 3.45, t)
	for b: float in [5.35, 6.5, BACK + 1.45]:   # blinks
		o *= 1.0 - (step(b, b + 0.07, t) - step(b + 0.1, b + 0.2, t))
	return 1.3 if t > STREET and t < BACK else clampf(o, 0.0, 1.0) * 1.3

func tick(_dt: float) -> void:
	lids.set_shader_parameter("open", _open())
	lids.set_shader_parameter("blur", lerpf(1.0, 0.45, step(1.9, 3.6, t)) * (1.0 - step(5.0, 6.0, t)))
	if t > 4.1:
		_bend()
	put(marc, pose({"sp": 0.06, "np": 0.38 * (1.0 - step(9.15, 9.4, t)) - 0.12 * step(9.15, 9.4, t), "l": Vector3(0.02, 1.24, 0.27), "r": Vector3(-0.27, 1.0, 0.0), "ll": 0.5, "el": 1.2, "ny": 0.1}))

func _bend() -> void:
	var down := step(4.15, 4.9, t)
	caro.rotation.y = lerp_angle(caro.rotation.y, 0.0, 0.15)
	var snap := step(CLONK + 0.08, CLONK + 0.2, t) * (1.0 - step(BACK, BACK + 0.05, t))   # towards the noise
	var each := step(BACK + 0.55, BACK + 0.85, t) * (1.0 - step(BACK + 1.6, BACK + 1.85, t))
	var bent := {"hip": 0.88, "pz": -0.14, "sp": 0.98, "np": 0.50, "l": Vector3(0.14, 0.60, 0.14), "r": Vector3(-0.14, 0.60, 0.14), "ll": 0.5, "el": 0.5,
		"nz": 0.18 * step(5.6, 5.9, t) * (1.0 - step(6.6, 6.8, t))}
	var p := blend(pose(), pose(bent), down)
	p["ny"] = -0.95 * snap
	p["np"] -= 0.62 * each + 0.2 * snap
	put(caro, p)
	juan.visible = t > BACK - 0.05
	if juan.visible:
		var k := pop((t - BACK - 0.25) / 0.4) if t > BACK + 0.25 else 0.0
		var q := pose(bent)
		q["nz"] = 0.0
		q["sp"] = lerpf(0.2, 0.98, k)
		q["np"] -= 0.62 * each
		juan.global_position = Vector3(11.36, 3, 2.38 + 0.4 * (1.0 - k))
		put(juan, q)
