# Marc's car: a beige 80s saloon, washed every Saturday. Built with the police cars' kit; front +z, wheels on y 0, child "Flasher"
# (roll(metres) turns the wheels, `on` = headlights).
extends RefCounted

const Kit = preload("res://scripts/props/police_cars/kit.gd")

static func make() -> Node3D:
	var root := Node3D.new()
	root.name = "MarcCar"
	var k := Kit.new(Kit.Prop.new(root, Color.WHITE, Vector3(1.9, 1.45, 4.7), false))
	var body := Kit.paint(Color(0.74, 0.66, 0.47))
	var trim := Kit.paint(Color(0.30, 0.20, 0.12))
	var black := Kit.paint(Color(0.07, 0.07, 0.08))
	var glass := Kit.paint(Color(0.16, 0.22, 0.28))
	var chrome := Kit.paint(Color(0.82, 0.82, 0.80))
	var deck := func(y: float, x: float, low := 0.27) -> Array:
		return [Vector2(0, low), Vector2(x - 0.04, low), Vector2(x, 0.5), Vector2(x, 0.60), Vector2(x - 0.03, y - 0.02),
			Vector2(x - 0.06, y), Vector2(x - 0.12, y + 0.005), Vector2(0, y + 0.02)]
	var cabin := [Vector2(0, 0.27), Vector2(0.82, 0.27), Vector2(0.86, 0.5), Vector2(0.86, 0.60), Vector2(0.83, 0.87),
		Vector2(0.71, 1.3), Vector2(0.65, 1.38), Vector2(0, 1.42)]
	var mat_at := func(z: float, j: int, _s: float) -> Material:
		if j == 0 or (absf(z) == INF and j == 1):
			return black
		if absf(z) == INF:
			return body
		if j == 4 and ((z > -0.92 and z < -0.12) or (z > 0.0 and z < 0.84)):
			return glass
		if j == 6 and ((z > 0.38 and z < 0.86) or (z > -1.62 and z < -1.24)):
			return glass
		return trim if j == 2 else body
	k.loft([[-2.28, deck.call(0.86, 0.83, 0.34)], [-2.2, deck.call(0.9, 0.86)], [-1.62, deck.call(0.9, 0.86)], [-1.24, cabin],
		[0.38, cabin], [0.86, deck.call(0.89, 0.86)], [2.12, deck.call(0.82, 0.86)], [2.22, deck.call(0.79, 0.83, 0.34)]],
		[[-1.42, 0.31, 0.39], [1.42, 0.31, 0.39]], mat_at, [], 0.55, [], [[-0.95, 0, 3], [-0.05, 0, 3], [0.88, 0, 3]])
	k.axles(black, [-1.42, 1.42], 0.62, 0.27, 0.7, 0.42)
	for s: float in [1.0, -1.0]:
		k.box(chrome, Vector3(s * 0.84, 0.755, 0.12), Vector3(s * 0.875, 0.785, 0.3))
		k.box(chrome, Vector3(s * 0.84, 0.755, -0.8), Vector3(s * 0.875, 0.785, -0.62))
		k.box(black, Vector3(s * 0.82, 0.88, 0.62), Vector3(s * 1.0, 1.0, 0.7))
		k.box(chrome, Vector3(s * 0.45, 0.53, 2.2), Vector3(s * 0.8, 0.75, 2.235))
		k.box(k.f.head_mat, Vector3(s * 0.48, 0.555, 2.2), Vector3(s * 0.69, 0.725, 2.245))
		k.box(Kit.lit(Color(0.85, 0.4, 0.05)), Vector3(s * 0.71, 0.555, 2.2), Vector3(s * 0.78, 0.725, 2.245))
		k.box(Kit.lit(Color(0.75, 0.05, 0.03)), Vector3(s * 0.5, 0.56, -2.3), Vector3(s * 0.8, 0.72, -2.25))
	k.box(black, Vector3(-0.42, 0.55, 2.2), Vector3(0.42, 0.74, 2.236))
	for y: float in [0.59, 0.645, 0.70]:
		k.box(chrome, Vector3(-0.41, y - 0.012, 2.21), Vector3(0.41, y + 0.012, 2.245))
	k.box(chrome, Vector3(-0.92, 0.33, 2.2), Vector3(0.92, 0.46, 2.36))
	k.box(chrome, Vector3(-0.92, 0.33, -2.4), Vector3(0.92, 0.46, -2.24))
	k.sticker(Kit.art("marc_plate", 40, 11, func(img: Image) -> void:
		img.fill(Color(0.90, 0.89, 0.84))
		Kit.text(img, "MARC 1", 2, 2, Color(0.1, 0.1, 0.1))), Vector3(0, 0.62, -2.286), Vector2(0.46, 0.13), PI)
	k.box(trim, Vector3(-0.5, 0.90, -1.5), Vector3(0.5, 0.93, -1.3))
	k.wheels(0.76, [-1.42, 1.42], 0.31, 0.2, black, func(_n: int, side: Transform3D, w: float) -> void:
		k.turned(chrome, side, [[0.21, 0.0], [0.21, w + 0.008], [0.12, w + 0.03]], 8))
	k.glow(Vector3(-0.55, 1.2, -0.4), Vector3(0.55, 1.2, -0.4), Vector3(0, 0.64, 2.35))
	for l: OmniLight3D in k.f.lights:   # no blue lamps on this one
		l.light_energy = 0.0
	k.f.on = false
	k.done()
	return root
