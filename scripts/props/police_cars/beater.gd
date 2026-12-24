# Police car design "The Beater": a boxy 80s saloon that has failed every inspection since. Cream and faded green, one
# door from another car, a taped headlight, a letter missing, the roof bar held on with straps. Drop-in, see kit.gd.
extends RefCounted

const Kit = preload("res://scripts/props/police_cars/kit.gd")
const INFO := {"name": "The Beater", "size": Vector3(1.9, 1.64, 4.7)}

static func build(p: Kit.Prop) -> void:
	var k := Kit.new(p)
	var cream := Color(0.9, 0.87, 0.74)
	var green := Color(0.13, 0.4, 0.27)
	var body := Kit.paint(cream)
	var band := Kit.paint(green)
	var odd := Kit.paint(Color(0.78, 0.42, 0.13))      # the door from another car
	var primer := Kit.paint(Color(0.45, 0.42, 0.4))
	var black := Kit.paint(Color(0.07, 0.07, 0.08))
	var glass := Kit.paint(Color(0.13, 0.18, 0.23))
	var chrome := Kit.paint(Color(0.66, 0.66, 0.64))
	var rust := Kit.paint(Color(0.42, 0.2, 0.08))
	var rust2 := Kit.paint(Color(0.27, 0.12, 0.06))
	var tape := Kit.paint(Color(0.62, 0.62, 0.6))

	# floor middle, sill, crease, band top, belt, window top, roof edge, roof middle
	var deck := func(y: float, x: float, low := 0.27) -> Array:
		return [Vector2(0, low), Vector2(x - 0.04, low), Vector2(x, 0.5), Vector2(x, 0.72), Vector2(x - 0.03, y - 0.02),
			Vector2(x - 0.06, y), Vector2(x - 0.12, y + 0.005), Vector2(0, y + 0.02)]
	var cabin := [Vector2(0, 0.27), Vector2(0.82, 0.27), Vector2(0.86, 0.5), Vector2(0.86, 0.72), Vector2(0.83, 0.87),
		Vector2(0.71, 1.3), Vector2(0.65, 1.38), Vector2(0, 1.42)]
	var mat_at := func(z: float, j: int, s: float) -> Material:
		if j == 0:
			return black
		if absf(z) == INF:
			return black if j == 1 else body
		if j == 4:
			if (z > -0.92 and z < -0.12) or (z > 0.0 and z < 0.84):
				return glass
		if s < 0.0 and z > -0.95 and z < -0.08 and j < 5:
			return odd
		if j == 2:
			return band
		if j == 6 and ((z > 0.38 and z < 0.86) or (z > -1.62 and z < -1.24)):
			return glass
		if s > 0.0 and z > 1.0 and j == 3:
			return primer
		return body
	k.loft([[-2.28, deck.call(0.86, 0.83, 0.34)], [-2.2, deck.call(0.9, 0.86)], [-1.62, deck.call(0.9, 0.86)], [-1.24, cabin],
		[0.38, cabin], [0.86, deck.call(0.89, 0.86)], [2.12, deck.call(0.82, 0.86)], [2.22, deck.call(0.79, 0.83, 0.34)]],
		[[-1.42, 0.31, 0.39], [1.42, 0.31, 0.39]], mat_at, [-0.95, -0.08, 1, 5], 0.55,
		[Kit.lit(Color(0.1, 0.08, 0.07)), Kit.lit(Color(0.2, 0.16, 0.13)), Kit.lit(Color(0.27, 0.24, 0.2)),
		Kit.lit(Color(0.24, 0.15, 0.1)), Kit.lit(Color(0.07, 0.1, 0.15)), Kit.paint(Color(0.35, 0.22, 0.13))],
		[[-0.95, 1.0, 3], [-0.05, 1.0, 3], [0.88, 0.0, 3]])
	k.axles(black, [-1.42, 1.42], 0.62, 0.27, 0.7, 0.42)

	# back seat, with a box of doughnuts
	var plaid := Kit.lit(Color(0.33, 0.2, 0.12))
	k.box(plaid, Vector3(-0.72, 0.27, -0.9), Vector3(0.54, 0.52, -0.3))
	k.box(Kit.lit(Color(0.4, 0.25, 0.15)), Vector3(-0.68, 0.5, -0.94), Vector3(0.54, 0.98, -0.8))
	k.box(Kit.lit(Color(0.85, 0.45, 0.6)), Vector3(-0.3, 0.52, -0.72), Vector3(0.05, 0.6, -0.42))

	# handles, mirrors
	for s: float in [1.0, -1.0]:
		k.box(chrome, Vector3(s * 0.84, 0.755, 0.12), Vector3(s * 0.875, 0.785, 0.3))
		k.box(black, Vector3(s * 0.82, 0.88, 0.62), Vector3(s * 1.0, 1.0, 0.7))   # mirrors
	k.box(chrome, Vector3(0.84, 0.755, -0.8), Vector3(0.875, 0.785, -0.62))
	k.on_door()
	k.box(chrome, Vector3(-0.875, 0.755, -0.86), Vector3(-0.84, 0.785, -0.68))
	k.blot(rust, Vector3(-0.8665, 0.6, -0.3), -PI * 0.5, Vector2(0.13, 0.08), 4)
	k.on_body()

	# rust
	for r: Array in [[1.0, 1.96, 0.6, 0.15, 0.12, 1], [1.0, -0.99, 0.62, 0.1, 0.13, 2], [1.0, -0.62, 0.55, 0.2, 0.05, 3],
			[-1.0, 0.92, 0.58, 0.09, 0.11, 5], [-1.0, -1.98, 0.6, 0.16, 0.13, 6], [-1.0, 1.98, 0.66, 0.1, 0.08, 8]]:
		k.blot(rust, Vector3(r[0] * 0.8665, r[2], r[1]), r[0] * PI * 0.5, Vector2(r[3], r[4]), r[5])
		k.blot(rust2, Vector3(r[0] * 0.8705, r[2] - 0.01, r[1]), r[0] * PI * 0.5, Vector2(r[3], r[4]) * 0.5, r[5] + 3)

	# lettering: the I fell off and left its two holes
	var bg := Kit.on_car(green)
	var sign := Kit.art("beater_sign", 42, 11, func(img: Image) -> void:
		img.fill(bg)
		Kit.text(img, "POL CE", 3, 2, Color(0.95, 0.94, 0.85))
		img.fill_rect(Rect2i(23, 2, 1, 7), bg.darkened(0.25))
		img.set_pixel(23, 2, Color(0.05, 0.05, 0.05))
		img.set_pixel(23, 8, Color(0.05, 0.05, 0.05)))
	for s: float in [1.0, -1.0]:
		k.sticker(sign, Vector3(s * 0.864, 0.61, 0.42), Vector2(0.8, 0.21), s * PI * 0.5)

	# nose: grille, a good and a taped headlight, a bumper that lets go on one side
	k.sticker(Kit.art("beater_grille", 32, 8, func(img: Image) -> void:
		img.fill(Color(0.06, 0.06, 0.07))
		for y in [1, 3, 5]:
			img.fill_rect(Rect2i(1, y, 30, 1), Color(0.5, 0.5, 0.48))
		img.fill_rect(Rect2i(14, 1, 4, 5), Color(0.5, 0.42, 0.12))
		img.fill_rect(Rect2i(22, 4, 5, 3), Color(0.06, 0.06, 0.07))), Vector3(0, 0.64, 2.226), Vector2(0.88, 0.2))
	for s: float in [1.0, -1.0]:
		k.box(chrome, Vector3(s * 0.45, 0.53, 2.2), Vector3(s * 0.8, 0.75, 2.235))
		k.box(k.f.head_mat, Vector3(s * 0.48, 0.555, 2.2), Vector3(s * 0.69, 0.725, 2.245))
		k.box(Kit.lit(Color(0.85, 0.4, 0.05)), Vector3(s * 0.71, 0.555, 2.2), Vector3(s * 0.78, 0.725, 2.245))
	for a: float in [0.65, -0.65]:
		k.box(tape, Vector3(-0.755, 0.618, 2.246), Vector3(-0.415, 0.662, 2.254 + a * 0.004), Basis(Vector3.BACK, a))
	k.box(chrome, Vector3(-0.92, 0.32, 2.2), Vector3(0.92, 0.45, 2.36), Basis(Vector3.BACK, 0.055))
	k.box(black, Vector3(-0.92, 0.36, 2.35), Vector3(0.92, 0.41, 2.367), Basis(Vector3.BACK, 0.055))
	k.box(primer, Vector3(-0.4, 0.835, 1.1), Vector3(0.25, 0.862, 1.75), Basis(Vector3.RIGHT, 0.055))   # bonnet repair

	# tail: lights, bumper, plate, a rope for the boot, an exhaust on a wire
	var red := Kit.lit(Color(0.75, 0.05, 0.03))
	k.box(red, Vector3(0.5, 0.56, -2.3), Vector3(0.8, 0.72, -2.25))
	k.box(red, Vector3(-0.5, 0.56, -2.3), Vector3(-0.66, 0.72, -2.25))
	k.box(black, Vector3(-0.66, 0.56, -2.295), Vector3(-0.8, 0.72, -2.25))   # no glass left
	k.box(chrome, Vector3(-0.9, 0.34, -2.4), Vector3(0.9, 0.46, -2.24))
	k.sticker(Kit.art("beater_plate", 40, 11, func(img: Image) -> void:
		img.fill(Color(0.86, 0.85, 0.78))
		Kit.text(img, "STILL", 5, 2, Color(0.1, 0.1, 0.1))), Vector3(0, 0.62, -2.286), Vector2(0.46, 0.13), PI)
	k.sticker(Kit.art("beater_joke", 52, 20, func(img: Image) -> void:
		img.fill(Color(0.85, 0.72, 0.12))
		Kit.text(img, "MY OTHER", 2, 2, Color(0.1, 0.1, 0.1))
		Kit.text(img, "CAR RUNS", 2, 11, Color(0.1, 0.1, 0.1))), Vector3(-0.55, 0.795, -2.284), Vector2(0.36, 0.12), PI)
	var rope := Kit.paint(Color(0.6, 0.48, 0.25))
	k.rod(rope, Vector3(0.1, 0.93, -2.12), Vector3(0.14, 0.8, -2.3), 0.012, 4)
	k.rod(rope, Vector3(0.14, 0.8, -2.3), Vector3(0.12, 0.44, -2.41), 0.012, 4)
	k.rod(primer, Vector3(0.5, 0.26, -1.9), Vector3(0.56, 0.16, -2.52), 0.035, 6)

	# roof bar, on crooked, with two straps over the roof
	var turn := Basis(Vector3.UP, 0.09) * Basis(Vector3.BACK, 0.035)
	k.box(black, Vector3(-0.58, 1.42, -0.52), Vector3(0.58, 1.47, -0.3), turn)
	k.box(chrome, Vector3(-0.1, 1.46, -0.5), Vector3(0.1, 1.58, -0.32), turn)
	for i in 2:
		var x := -0.36 if i == 0 else 0.36
		var at := Vector3(0, 1.45, -0.41) + turn * Vector3(x, 0, 0)
		k.turned(k.f.lamps[i], Transform3D(turn, at), [[0.14, 0.0], [0.14, 0.12], [0.09, 0.18]], 8)
	for x: float in [-0.2, 0.2]:
		k.box(tape, Vector3(x - 0.03, 1.4, -0.6), Vector3(x + 0.03, 1.478, -0.22))
	k.rod(black, Vector3(-0.74, 0.88, 0.95), Vector3(-0.82, 1.55, 0.75), 0.008, 3)   # bent aerial
	k.rod(black, Vector3(-0.82, 1.55, 0.75), Vector3(-0.66, 1.72, 0.6), 0.008, 3)

	k.wheels(0.76, [-1.42, 1.42], 0.31, 0.2, black, func(n: int, side: Transform3D, w: float) -> void:
		if n == 3:   # lost its hub cap
			k.turned(rust, side, [[0.18, 0.0], [0.18, w + 0.008]], 8)
			k.turned(black, side, [[0.06, 0.0], [0.06, w + 0.02]], 6)
		else:
			k.turned(chrome, side, [[0.2, 0.0], [0.2, w + 0.008], [0.12, w + 0.03]], 8)
			k.box(black, side * Vector3(-0.15, w, -0.02), side * Vector3(0.15, w + 0.022, 0.02)))
	k.f.dodgy = true
	k.glow(Vector3(-0.55, 1.8, -0.4), Vector3(0.55, 1.8, -0.4), Vector3(0, 0.64, 2.35))
	k.done()
	p.add_collider(Vector3(0, 0.55, 0), Vector3(1.76, 1.0, 4.6))
	p.add_collider(Vector3(0, 1.2, -0.45), Vector3(1.4, 0.5, 2.0))
