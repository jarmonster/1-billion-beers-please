# LAME 3 "One star": the guests' review cards drop onto the table; the last one says it all.
extends "res://scripts/party/splash/kit.gd"

const Templates = preload("res://scripts/character/templates.gd")
const HOLD := 2.8
const NOTES := [["Kev", "crisps were stale."], ["Jana", "left to feed a cat. no cat."], ["Tobi", "the fridge was the best bit."], ["Everyone", "we had homework."]]
# card: centre, angle, lands at
const CARDS := [[Vector2(82, 58), -0.16, 0.05], [Vector2(240, 66), 0.13, 0.3], [Vector2(92, 184), 0.1, 0.55], [Vector2(160, 118), -0.035, 0.95]]

var faces: Array = []

func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 4:
		var v := view(Color(0.55, 0.75, 0.85), Color(0.7, 0.7, 0.75), null, false, Vector2i(48, 48))
		var cam: Camera3D = v.cam
		cam.fov = 26.0
		var c := person(v.root, Templates.random_guest(rng), Vector3.ZERO, 0.2 - 0.13 * i)
		var h: float = (c.get("template") as Dictionary).get("height", 1.0)
		cam.position = Vector3(0, 1.69 * h, 0.95)
		sun(v.root, Vector3(-30, 25, 0), Color(1, 0.95, 0.9), 0.8)
		faces.append(v.vp)
		await slice()
	photo(0.6, 0.6)
	canvas(_cards)
	await slice()
	for vp: SubViewport in faces:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _star(ci: Control, at_: Vector2, r: float, col: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		p.append(at_ + Vector2.from_angle(-PI * 0.5 + i * PI / 5.0) * (r if i % 2 == 0 else r * 0.45))
	_fill(ci, p, col)

func _cards(ci: Control) -> void:
	for i in CARDS.size():
		var k := k01(t, float(CARDS[i][2]), 0.28)
		if k <= 0.0:
			continue
		var big := i == CARDS.size() - 1
		var sz := Vector2(236, 148) if big else Vector2(152, 70)
		var s := lerpf(1.5, 1.0, k * k)
		var rot: float = float(CARDS[i][1]) + (1.0 - k) * (0.4 if i % 2 == 0 else -0.4)
		if big:
			rot += sin(t * 1.5) * 0.008
		var pos: Vector2 = CARDS[i][0]
		var lift := (1.0 - k) * 40.0 + 4.0
		ci.draw_set_transform(pos + Vector2(lift, lift), rot, Vector2(s, s))
		ci.draw_rect(Rect2(-sz * 0.5, sz), Color(0, 0, 0, 0.45))
		ci.draw_set_transform(pos, rot, Vector2(s, s))
		ci.draw_rect(Rect2(-sz * 0.5, sz), Color(0.97, 0.95, 0.9))
		var tl := -sz * 0.5
		var tex: Texture2D = (faces[i] as SubViewport).get_texture()
		var fs := 34.0 if big else 26.0
		ci.draw_texture_rect(tex, Rect2(tl + Vector2(7, 7), Vector2(fs, fs)), false)
		text(ci, NOTES[i][0], tl + Vector2(fs + 13, 19), 12 if big else 10, Color(0.1, 0.1, 0.12), false)
		for n in 5:
			var pop := back(k01(t, float(CARDS[i][2]) + 0.3 + n * 0.05, 0.15))
			var r := (9.0 if big else 7.0) * pop
			if r > 0.5:
				_star(ci, tl + Vector2(fs + 20 + n * (21.0 if big else 16.0), 31 if big else 26), r, Color(1.0, 0.65, 0.05) if n == 0 else Color(0.76, 0.74, 0.7))
		if big:
			draw_word(ci, word("LAME.".rstrip("."), false, 0.12), Vector2(-5, 17), 62.0, Color(0.75, 0.1, 0.12), Color(0.2, 0.0, 0.02), 2.0)
			ci.draw_rect(Rect2(88, 40, 8, 8), Color(0.75, 0.1, 0.12))
			text(ci, "\"%s\"" % NOTES[i][1], Vector2(0, 66), 12, Color(0.25, 0.22, 0.2))
			text(ci, "verified guest", Vector2(sz.x * 0.5 - 40, tl.y + 19), 9, Color(0.2, 0.55, 0.25))
		else:
			text(ci, NOTES[i][1], Vector2(0, sz.y * 0.5 - 12), 10, Color(0.25, 0.22, 0.2))
		ci.draw_set_transform(Vector2.ZERO)

func _tick(_t: float, _dt: float) -> void:
	for i in CARDS.size():
		cue_at(float(CARDS[i][2]) + 0.28, "thud" if i == 3 else "thud_soft")
	cue_at(1.6, "lame")
