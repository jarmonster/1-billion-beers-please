# WACK 1 "Stamped": a huge rubber stamp slams down on the photo of the night and leaves its verdict.
extends "res://scripts/party/splash/kit.gd"

const HOLD := 2.4
const HIT := 0.55
const INK_SH := "shader_type spatial;
render_mode unshaded;
uniform sampler2D tex : source_color, filter_nearest;
void fragment() {
	vec4 c = texture(tex, UV);
	vec2 q = floor(UV * vec2(280.0, 140.0));
	float g = fract(sin(dot(q, vec2(12.9898, 78.233))) * 43758.5453);
	float patch_ = sin(UV.x * 11.0) * sin(UV.y * 7.0 + UV.x * 4.0);
	ALBEDO = c.rgb;
	ALPHA = c.a * step(0.1 + 0.22 * max(patch_, 0.0), g);
}"

var v: Dictionary
var stamp := Node3D.new()
var ink: MeshInstance3D
var photo3d := Node3D.new()
var dust: Array = []

func _build() -> void:
	var p := page(_ink, Vector2i(280, 140))
	p.transparent_bg = true
	v = view(Color(0.05, 0.03, 0.04), Color(0.55, 0.5, 0.5))
	var root: Node3D = v.root
	var cam: Camera3D = v.cam
	cam.fov = 40.0
	sun(root, Vector3(-55, -30, 0), Color(1.0, 0.93, 0.85), 0.9)
	box(root, Vector3(9, 0.2, 7), mat(Color(0.2, 0.11, 0.06)), Vector3(0, -0.13, 0))
	root.add_child(photo3d)
	box(photo3d, Vector3(3.5, 0.02, 2.66), mat(Color(0.93, 0.92, 0.86), true), Vector3(0, -0.02, 0))
	var pm := tex_mat(photo_tex())
	pm.albedo_color = Color(1.0, 1.0, 1.0)
	var pic := sheet(photo3d, 3.3, 2.47, pm)
	pic.rotation_degrees.x = -90.0
	(pic.material_override as StandardMaterial3D).albedo_texture = _washed()
	await slice()
	var im := ShaderMaterial.new()
	im.shader = Shader.new()
	im.shader.code = INK_SH
	im.set_shader_parameter("tex", p.get_texture())
	ink = sheet(photo3d, 2.9, 1.45, im)
	ink.rotation_degrees = Vector3(-90, 7, 0)
	ink.position.y = 0.012
	root.add_child(stamp)
	var wood := mat(Color(0.5, 0.27, 0.12), false, 0.0, 0.35)
	var rubber := mat(Color(0.5, 0.03, 0.03))
	box(stamp, Vector3(2.95, 0.12, 1.5), rubber, Vector3(0, 0.06, 0))
	box(stamp, Vector3(3.05, 0.28, 1.6), wood, Vector3(0, 0.26, 0))
	box(stamp, Vector3(2.5, 0.16, 1.15), wood, Vector3(0, 0.48, 0))
	cyl(stamp, 0.3, 0.6, wood, Vector3(0, 0.82, 0), Vector3.ZERO, 10, 0.2)
	cyl(stamp, 0.34, 0.1, mat(Color(0.85, 0.65, 0.2), false, 0.0, 0.3, 0.8), Vector3(0, 0.56, 0))
	ball(stamp, 0.36, wood, Vector3(0, 1.33, 0), Vector3(1, 0.85, 1), 10)
	stamp.rotation_degrees.y = 7.0
	for i in 18:
		var d := box(root, Vector3.ONE * (0.04 + 0.02 * (i % 3)), mat(Color(0.75, 0.68, 0.55), true))
		dust.append(d)
	await slice()

# the photo, faded so the ink stands out
func _washed() -> Texture2D:
	var img := photo_tex().get_image()
	if img == null:
		return photo_tex()
	img = img.duplicate()
	img.convert(Image.FORMAT_RGB8)
	img.adjust_bcs(1.6, 0.85, 0.2)
	return ImageTexture.create_from_image(img)

func _ink(ci: Control) -> void:
	var red := Color(0.82, 0.02, 0.05)
	ci.draw_rect(Rect2(5, 5, 270, 130), red, false, 9.0)
	ci.draw_rect(Rect2(17, 17, 246, 106), red, false, 3.0)
	draw_word(ci, word("WACK", false, 0.11), Vector2(140, 60), 72.0, red)
	text(ci, "OFFICIAL PARTY RATING", Vector2(140, 118), 20, red)

func _tick(_t: float, _dt: float) -> void:
	var fall := pow(k01(t, 0.18, HIT - 0.18), 2.0)
	var lift := out3(k01(t, HIT + 0.3, 0.3))
	var away := pow(k01(t, HIT + 0.55, 0.45), 2.0)
	stamp.position = Vector3(away * 4.5, lerpf(3.3, 0.0, fall) + lift * 1.1 + away * 1.0, -away * 1.5)
	stamp.rotation_degrees.z = (1.0 - fall) * 9.0 - away * 40.0
	var squash := sin(PI * k01(t, HIT, 0.14))
	stamp.scale = Vector3(1.0 + squash * 0.07, 1.0 - squash * 0.18, 1.0 + squash * 0.07)
	stamp.visible = away < 1.0
	ink.visible = t >= HIT
	for i in dust.size():
		var u := k01(t, HIT, 0.5)
		var d: MeshInstance3D = dust[i]
		d.visible = u > 0.0 and u < 1.0
		var a := TAU * i / dust.size()
		d.position = Vector3(cos(a) * (1.5 + u * (0.5 + 0.2 * (i % 3))), 0.05 + sin(PI * u) * 0.35, sin(a) * (0.9 + u * 0.5))
	photo3d.rotation.y = -0.03 + 0.02 * out3(k01(t, HIT, 0.1))
	var cam: Camera3D = v.cam
	var z := out3(k01(t, HIT + 0.3, 2.5))
	var hit := shake(t, HIT, 0.09)
	cam.position = Vector3(hit.x, lerpf(3.7, 3.35, z), lerpf(1.95, 1.6, z) + hit.y)
	cam.rotation_degrees = Vector3(-63, 0, 0)
	cue_at(HIT, "thud")
	cue_at(HIT + 0.05, "wack")
