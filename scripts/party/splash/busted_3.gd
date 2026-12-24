# BUSTED 3 "Front page": the morning's local paper spins in out of the dark and slaps onto the kitchen table.
extends "res://scripts/party/splash/kit.gd"

const T = preload("res://scripts/psx_textures.gd")
const HOLD := 2.6
const PAPER := Color(0.89, 0.86, 0.76)
const INK := Color(0.09, 0.08, 0.07)
const HALFTONE := "shader_type canvas_item;
void fragment() {
	vec2 px = FRAGCOORD.xy;
	vec2 cell = vec2(px.x + px.y, px.x - px.y) / 4.0;
	float l = dot(texture(TEXTURE, UV).rgb, vec3(0.3, 0.59, 0.11));
	l = clamp(pow(l, 0.65) * 1.2, 0.0, 1.0);
	float d = length(fract(cell) - 0.5);
	COLOR = vec4(mix(vec3(0.89, 0.86, 0.76), vec3(0.09, 0.08, 0.07), step(d, (1.0 - l) * 0.72)), 1.0);
}"

var v: Dictionary
var paper := Node3D.new()
var shadow: MeshInstance3D

func _build() -> void:
	var p := page(_print, Vector2i(300, 226))
	var pic := TextureRect.new()
	pic.texture = photo_tex()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.position = Vector2(8, 101)
	pic.size = Vector2(176, 117)
	pic.clip_contents = true
	pic.material = shader_mat(HALFTONE)
	p.add_child(pic)
	await slice()
	v = view(Color(0.03, 0.02, 0.02), Color(1, 1, 1))
	var root: Node3D = v.root
	(v.cam as Camera3D).position = Vector3(0, 0, 3.3)
	var wood := tex_mat(ImageTexture.create_from_image(T.make("wood").get_image()), true, Vector2(3, 2))
	wood.albedo_color = Color(0.5, 0.38, 0.3)
	sheet(root, 5.0, 3.6, wood).position.z = -0.25
	var ring := TorusMesh.new()   # a coffee ring
	ring.inner_radius = 0.24
	ring.outer_radius = 0.275
	ring.rings = 24
	ring.ring_segments = 4
	put(root, ring, mat(Color(0.16, 0.08, 0.03, 0.7), true), Vector3(-1.45, -1.0, -0.22), Vector3(90, 0, 0))
	shadow = sheet(root, 3.0, 2.26, mat(Color(0, 0, 0, 0.45), true))
	shadow.position.z = -0.2
	root.add_child(paper)
	sheet(paper, 3.0, 2.26, tex_mat(p.get_texture()), func(u: float, w: float) -> float:
		return 0.14 * pow(clampf((u + w - 1.45) * 2.0, 0.0, 1.0), 2.0) + 0.02 * sin(u * 3.14), 20, 16)
	await slice()

func _print(ci: Control) -> void:
	ci.draw_rect(Rect2(0, 0, 300, 226), PAPER)
	for i in 500:
		ci.draw_rect(Rect2((i * 131) % 300, (i * 71 + i / 7) % 226, 1, 1), Color(0.55, 0.5, 0.4, 0.35))
	text(ci, "THE EVENING NEIGHBOUR", Vector2(150, 18), 17, INK)
	for y: float in [3.0, 23.0, 34.0]:
		ci.draw_rect(Rect2(8, y, 284, 1.5), INK)
	text(ci, "SUNDAY EDITION", Vector2(48, 31), 8, INK)
	text(ci, "STILL TOO LOUD", Vector2(150, 31), 8, INK)
	text(ci, "PRICE: 1 BEER", Vector2(255, 31), 8, INK)
	draw_word(ci, word("BUSTED", false, 0.09), Vector2(150, 63), 50.0, INK)
	ci.draw_rect(Rect2(8, 91, 284, 1), INK)
	text(ci, "Host insists it was \"a few people round\"", Vector2(150, 99), 9, INK)
	var f := ThemeDB.fallback_font
	ci.draw_multiline_string(f, Vector2(190, 111), "Police were called at 3 a.m. to a house where one man was found guarding a bowl of crisps.", HORIZONTAL_ALIGNMENT_LEFT, 102, 8, 6, INK)
	for j in 9:   # the rest of the column, unreadably small
		var x := 190.0
		var i := 0
		while x < 288.0:
			var w := 4.0 + (j * 7 + i * 5) % 11
			ci.draw_rect(Rect2(x, 180 + j * 4, minf(w, 291 - x), 2), Color(INK, 0.55))
			x += w + 2.0
			i += 1
	ci.draw_rect(Rect2(7, 100.5, 178, 119), INK, false, 1.0)
	text(ci, "The scene, moments before. (Photo: a neighbour)", Vector2(96, 224), 7, INK)

func _tick(_t: float, _dt: float) -> void:
	var k := out3(k01(t, 0.0, 0.7))
	paper.rotation = Vector3((1.0 - k) * 0.5, 0.0, (1.0 - k) * TAU * 3.0 - 0.025)
	paper.position = Vector3(0, 0, lerpf(-13.0, 0.0, k))
	var hit := shake(t, 0.7, 0.035)
	(v.cam as Camera3D).position = Vector3(hit.x, hit.y, 3.3 - 0.16 * out3(k01(t, 0.7, 4.0)))
	paper.scale = Vector3.ONE * (1.0 + 0.05 * sin(PI * k01(t, 0.7, 0.2)))
	shadow.position = Vector3(0.07, -0.08, -0.2)
	shadow.rotation.z = paper.rotation.z
	shadow.scale = Vector3.ONE * k
	cue_at(0.68, "thud")
