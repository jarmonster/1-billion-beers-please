# "Cumulus": a painted summer cloud with a flat base, shaded in five dithered colours, no black line round it. The drink stands
# in it like in a nest, the front puffs cover its foot. The colours run down to thunder blue with the moon on the upper edge.
extends "res://scripts/jobs/clouds/style.gd"

const BIG := Vector2i(46, 27)
const SMALL := Vector2i(27, 16)
const RISE := 6                # px the drink stands out over the cloud
const RISE_S := 6
const FOOT := 20.0             # where it stands, px below the top of the cloud
const FOOT_S := 12.0
const TAIL := 8
const BACK := [[31.0, 11.5, 8.5], [14.5, 11.0, 9.0], [22.5, 9.5, 9.0], [38.0, 18.5, 6.8], [7.5, 18.5, 7.0]]
const FRONT := [[34.0, 20.0, 6.2], [11.5, 21.0, 6.0], [27.5, 22.5, 5.4], [18.5, 21.5, 6.6]]
const BACK_S := [[17.5, 6.5, 5.2], [9.0, 6.5, 5.5], [22.0, 10.5, 4.2], [4.6, 11.0, 4.0]]
const FRONT_S := [[18.6, 12.8, 3.6], [7.8, 12.6, 3.8], [13.0, 14.2, 3.4]]
const MOODS := [
	[Color8(104, 112, 182), Color8(150, 160, 218), Color8(196, 206, 242), Color8(232, 236, 252), Color8(255, 251, 240)],
	[Color8(74, 82, 134), Color8(110, 120, 172), Color8(150, 160, 202), Color8(190, 198, 226), Color8(226, 232, 244)],
	[Color8(40, 44, 84), Color8(60, 66, 112), Color8(84, 94, 142), Color8(118, 130, 174), Color8(168, 182, 214)],
	[Color8(22, 20, 50), Color8(38, 36, 78), Color8(56, 54, 104), Color8(80, 80, 136), Color8(130, 138, 190)]]
const FLASH := [Color8(120, 104, 200), Color8(190, 176, 250), Color8(240, 232, 255), Color8(255, 250, 206), Color8(255, 255, 255)]
const MOON := Color8(206, 220, 255)
const DROPS := [-17.0, 9.0, -6.0, 16.0, -12.0, 3.0, 13.0, -1.0, -19.0, 6.0, -9.0, 19.0]
const DROPS_S := [-7.0, 5.0, -1.0, 8.0]

func bake() -> Dictionary:
	var out := {}
	for big: bool in [true, false]:
		var size := BIG if big else SMALL
		var back: Array = BACK if big else BACK_S
		var front: Array = FRONT if big else FRONT_S
		var base := size.y - 1.5
		for f in 4:   # breathing
			var a := _breathe(back, f, 0.0)
			var z := _breathe(front, f, 1.5)
			var all := Kit.shade(size, a + z, base)
			var fore := Kit.shade(size, z, base)
			for i in fore.size():   # the same shades as in the whole cloud
				if fore[i] >= 0.0:
					fore[i] = all[i]
			for k in Kit.STEPS + 1:
				var u := (k + 0.5) / Kit.STEPS
				var ramp: Array = FLASH if k == Kit.STEPS else Kit.mood(MOODS, u)
				for part: Array in [["back", all], ["front", fore]]:
					var img := Kit.colour(size, part[1], ramp)
					if part[0] == "back":
						if k < Kit.STEPS and u > 0.4:
							Kit.edge(img, (ramp[4] as Color).lerp(MOON, u), Vector2i(0, -1))
						Kit.outline(img, (ramp[0] as Color).darkened(0.45))
					out["%s%d_%d_%d" % [part[0], int(big), k, f]] = img
	for k in Kit.STEPS + 1:
		var ramp: Array = FLASH if k == Kit.STEPS else Kit.mood(MOODS, (k + 0.5) / Kit.STEPS)
		for r in range(1, 8):
			out["puff%d_%d" % [r, k]] = Kit.puff(r + 0.2, ramp, (ramp[0] as Color).darkened(0.45))
	return out

func _breathe(puffs: Array, f: int, phase: float) -> Array:
	var out := []
	for i in puffs.size():
		var p: Array = puffs[i]
		out.append([p[0], p[1], p[2] + 0.45 * sin(TAU * f / 4.0 + i * 1.9 + phase)])
	return out

func box(b: Node) -> Vector2:
	return Vector2(BIG) + Vector2(0, RISE + TAIL) if b.rank == 0 else Vector2(SMALL) + Vector2(0, RISE_S + 5)

func paint(b: Node, pen: Node2D) -> void:
	var big: bool = b.rank == 0
	var size := Vector2(BIG if big else SMALL)
	var rise := RISE if big else RISE_S
	var at: Vector2 = b.corner + Vector2(shiver(b), rise)
	var k := Kit.STEPS if b.flash() else Kit.step(b.urgency)
	var f := int(b._t * 3.0) % 4
	var mid := at + size * 0.5
	var pop: float = b._popping
	if pop < 0.0:
		_tail(b, pen, Rect2(at, size), big, k)
	var tex := Kit.drink(b.want, "l" if big else "m")
	var foot := at + Vector2(size.x * 0.5, FOOT if big else FOOT_S)
	var s := grow(b)
	if pop < 0.0:
		var bob := roundf(sin(b._t * 2.2) * 0.8) if big else 0.0
		put_mid(pen, pics["back%d_%d_%d" % [int(big), k, f]], mid, s)
		put_mid(pen, tex, foot - Vector2(0, tex.get_height() * 0.5 + bob), s)
		put_mid(pen, pics["front%d_%d_%d" % [int(big), k, f]], mid, s)
		return
	# served: the cloud falls apart into puffs, the drink jumps up
	var p := clampf(pop / pop_t, 0.0, 1.0)
	var up := sin(p * PI * 0.62)
	for i in 9:
		var dir := Vector2.from_angle(TAU * i / 9.0 + 0.3) * size * 0.5
		var r := (7.4 - 1.6 * ((i * 2) % 3)) * (1.0 - p * p) * (1.0 if big else 0.6)
		if r >= 1.0:
			put_mid(pen, pics["puff%d_0" % int(r)], mid + dir * (0.4 + (0.55 + 0.4 * (i % 2)) * (1.0 - (1.0 - p) * (1.0 - p))))
	put_mid(pen, tex, foot - Vector2(0, tex.get_height() * 0.5 + 15.0 * up), 1.0, Color(1, 1, 1, 1.0 - smoothstep(0.7, 1.0, p)))
	for i in 7:
		var dir := Vector2.from_angle(TAU * i / 7.0 - 1.2)
		var q := (mid + dir * (12.0 + 20.0 * p) * (1.0 if big else 0.6)).round()
		if p < 0.75:
			pen.draw_rect(Rect2(q, Vector2(1, 1)), Kit.COLOURS["Y"])
			if i % 2 == 0:
				pen.draw_rect(Rect2(q - Vector2(1, 0), Vector2(3, 1)), Kit.COLOURS["y"])
				pen.draw_rect(Rect2(q - Vector2(0, 1), Vector2(1, 3)), Kit.COLOURS["y"])

func _tail(b: Node, pen: Node2D, body: Rect2, big: bool, k: int) -> void:
	var to := near(b, body)
	var from: Vector2 = b.crown
	for i in (2 if big else 1):
		var c := from.lerp(to, 0.15 + 0.45 * i if big else 0.4)
		if not b.on_face(c):
			put_mid(pen, pics["puff%d_%d" % [2 + i if big else 2, k]], c)

func paint_rain(b: Node, pen: Node2D) -> void:
	var big: bool = b.rank == 0
	var size := Vector2(BIG if big else SMALL)
	var mid: float = b.corner.x + size.x * 0.5
	var y0: float = b.corner.y + (RISE if big else RISE_S) + size.y - 2.0
	var xs: Array = DROPS.slice(0, 5 + int(wet(b) * 7.0)) if big else DROPS_S
	rain(b, pen, mid, y0, xs, 7.0 if big else 3.0, _drop.bind(7 if big else 3))
	if b.urgency >= b.THUNDER_AT and b._popping < 0.0:
		if b.flash() or (not big and fposmod(b._t, 1.4) < 0.3):
			var bolt := Kit.art("bolt_l" if big else "bolt_s")
			pen.draw_texture(bolt, Vector2(mid + b._bolt_side * size.x * 0.33 - bolt.get_width() * 0.5, y0 - 2.0).round())

# Slanting: two short strokes one pixel apart, a dark edge beside them.
func _drop(pen: Node2D, x: float, y: float, to: float, p: float, n: int) -> void:
	var a := ceilf(n * 0.5)
	pen.draw_rect(Rect2(x + 1.0, y, 1, n), Color(0.07, 0.1, 0.28, 0.5))
	pen.draw_rect(Rect2(x, y, 1, a), Color8(150, 190, 240))
	pen.draw_rect(Rect2(x - 1.0, y + a, 1, n - a), Color8(214, 238, 255))
	if p > 0.86:
		pen.draw_rect(Rect2(x - 3.0, to - 2.0, 1, 1), Color8(214, 238, 255))
		pen.draw_rect(Rect2(x + 1.0, to - 2.0, 1, 1), Color8(214, 238, 255))
