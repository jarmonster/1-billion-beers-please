# Catalogue module "statues_e" (contract: catalog.gd): the joke statues fecal, alcoholic and loser (scripts/acts/statues.gd),
# three versions each. Shapes as in statues_d.gd: smooth, one mesh per colour. Plinth with an empty name plate, front +z,
# inside 0.24 x 0.4 x 0.2.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const D = preload("res://scripts/props/statues_d.gd")

const SLUDGE := Color(0.46, 0.27, 0.08)
const POOP := Color(0.34, 0.17, 0.06)
const LIVER := Color(0.56, 0.17, 0.12)
const LIVER_D := Color(0.34, 0.08, 0.07)
const LIVER_L := Color(0.76, 0.36, 0.28)
const PINK := Color(0.95, 0.42, 0.42)
const FOAM := Color(1.0, 0.95, 0.8)
const BALL := Color(1.0, 0.7, 0.25)

const _NAMES := {
	"fecal": ["Porcelain Overflow", "Golden Geyser", "Summit of Shame"],
	"alcoholic": ["Bottoms Up", "One More Mug", "Beer Bong"],
	"loser": ["Bullseye", "Crash Test", "Sitting Duck"],
}

static var ITEMS: Dictionary = _items()

static func _items() -> Dictionary:
	var out := {}
	for n: String in _NAMES:
		for i in 3:
			out["statue_%s_%d" % [n, i + 1]] = {"name": _NAMES[n][i], "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false}
	return out

static func build(type: String, p: Prop) -> void:
	var s := D.Sculpt.new()
	var v := int(type.get_slice("_", 2))
	match type.get_slice("_", 1):
		"fecal": _fecal(s, v)
		"alcoholic": _alcoholic(s, v)
		"loser": _loser(s, v)
	s.commit(p)

# ---------- fecal: the overflowing toilet ----------

# [radius, height] of the bowl; it is SZ times longer than wide and sits BZ in front of the middle
const _BOWL := [[0.042, 0.059], [0.04, 0.066], [0.028, 0.078], [0.027, 0.094], [0.042, 0.11], [0.058, 0.126], [0.066, 0.143], [0.068, 0.156]]
const SZ := 1.1
const BZ := 0.012

static func _bowl_r(y: float) -> float:
	for i in _BOWL.size() - 1:
		if y <= _BOWL[i + 1][1]:
			return lerpf(_BOWL[i][0], _BOWL[i + 1][0], clampf((y - _BOWL[i][1]) / (_BOWL[i + 1][1] - _BOWL[i][1]), 0.0, 1.0))
	return _BOWL[-1][0]

static func _toilet(s: D.Sculpt, xf: Basis, col: Color, trim: Color, water: Color) -> void:
	var c := xf * Vector3(0, 0, BZ)
	s.lathe(c, _BOWL, col, 22, xf, SZ)
	s.lathe(c, [[0.066, 0.153], [0.075, 0.157], [0.075, 0.164], [0.068, 0.168]], trim, 22, xf, SZ)   # seat
	s.lathe(c, [[0.064, 0.165], [0.056, 0.173], [0.036, 0.179], [0.012, 0.181]], water, 22, xf, SZ)
	s.block(xf * Vector3(0, 0, -0.049), [[0.08, 0.026, 0.016], [0.12, 0.034, 0.018], [0.152, 0.04, 0.018]], col, xf)
	s.block(xf * Vector3(0, 0, -0.067), [[0.14, 0.058, 0.021], [0.146, 0.063, 0.024], [0.236, 0.067, 0.025]], col, xf, 0.22)
	s.block(xf * Vector3(0, 0, -0.067), [[0.233, 0.072, 0.028], [0.248, 0.072, 0.028], [0.253, 0.066, 0.023]], trim, xf, 0.22)
	s.tube([xf * Vector3(-0.046, 0.218, -0.043), xf * Vector3(-0.046, 0.218, -0.035), xf * Vector3(-0.026, 0.216, -0.034)], [0.007, 0.006, 0.005], D.STEEL_D, 8)

# a stream over the rim and down the bowl; `a` = direction round it (PI/2 = front), `end` = how far down
static func _spill(s: D.Sculpt, xf: Basis, a: float, end: float, w: float, col: Color) -> void:
	var pts: Array = []
	var radii: Array = []
	var path: Array = [[0.04, 0.174], [0.064, 0.172], [0.076, 0.167], [0.078, 0.156]]
	for i in 7:
		var y := lerpf(0.145, end, i / 6.0)
		path.append([_bowl_r(y) + 0.001 + maxf(0.0, y - 0.135) * 0.4, y])
	for i in path.size():
		var r: float = path[i][0]
		pts.append(xf * Vector3(cos(a) * r, path[i][1], BZ + sin(a) * r * SZ))
		radii.append(w * [0.9, 1.0, 1.05, 1.05, 0.9, 0.75, 0.65, 0.6, 0.62, 0.85, 0.75][i])
	s.tube(pts, radii, col, 8, 0.32, xf * Vector3(cos(a), 0, sin(a) / SZ).normalized())

# the cartoon coil: `at` its bottom centre
static func _heap(s: D.Sculpt, at: Vector3, r: float, h: float, turns: float, col: Color) -> void:
	var pts: Array = []
	var radii: Array = []
	var n := int(turns * 12)
	for i in n + 1:
		var t := float(i) / n
		var a := t * turns * TAU
		var w := r * (1.0 - t * 0.92)
		pts.append(at + Vector3(cos(a) * w, t * h + r * 0.3, sin(a) * w))
		radii.append(r * 0.52 * (1.0 - t * 0.5))
	var top: Vector3 = at + Vector3(0, h + r * 0.3, 0)
	pts.append_array([top + Vector3(r * 0.08, r * 0.38, 0), top + Vector3(r * 0.3, r * 0.6, 0)])
	radii.append_array([r * 0.16, r * 0.03])
	s.tube(pts, radii, col, 9)

static func _fecal(s: D.Sculpt, v: int) -> void:
	if v == 1:   # plain white porcelain, brimming and running down all over
		D._plinth(s, D.WOOD_D, D.WOOD)
		var xf := Basis(Vector3.UP, 0.08)
		_toilet(s, xf, D.WHITE, D.MARBLE.darkened(0.12), SLUDGE)
		for q: Array in [[1.85, 0.068, 0.014], [0.85, 0.105, 0.011], [2.7, 0.085, 0.01], [0.05, 0.125, 0.01], [1.35, 0.137, 0.008]]:
			_spill(s, xf, q[0], q[1], q[2], SLUDGE)
		D._puddle(s, Vector3(0.0, 0.061, 0.032), 0.085, 0.044, SLUDGE)
		_heap(s, xf * Vector3(0, 0.172, BZ + 0.002), 0.035, 0.048, 2.6, POOP)
	elif v == 2:   # a golden throne erupting
		D._round_plinth(s, D.BLACK, Color(0.2, 0.18, 0.24))
		var xf := Basis(Vector3.UP, -0.2)
		_toilet(s, xf, D.GOLD, D.GOLD_L, SLUDGE)
		for q: Array in [[1.75, 0.07, 0.012], [0.75, 0.115, 0.009], [2.6, 0.1, 0.01]]:
			_spill(s, xf, q[0], q[1], q[2], SLUDGE)
		D._puddle(s, Vector3(0.0, 0.061, 0.03), 0.068, 0.04, SLUDGE)
		s.tube([Vector3(0, 0.17, 0.015), Vector3(0.006, 0.21, 0.015), Vector3(-0.005, 0.25, 0.015), Vector3(0.002, 0.29, 0.015)], [0.034, 0.022, 0.02, 0.027], SLUDGE, 12)
		for i in 7:   # the crown of the splash
			var a := TAU * i / 7.0 + 0.35
			var out := Vector3(cos(a), 0, sin(a) * 0.75)
			var w := 0.078 if i % 2 == 0 else 0.06
			var from := Vector3(0, 0.276, 0.015)
			D._curve(s, from, from + out * w * 0.8 + Vector3(0, 0.05, 0), from + out * w + Vector3(0, -0.012 - 0.012 * (i % 3), 0), [0.018, 0.012, 0.007, 0.0045, 0.0045, 0.0095], SLUDGE, 8)
		_heap(s, Vector3(0, 0.29, 0.015), 0.034, 0.048, 2.4, POOP)
	else:   # seen from the side, lid up, a summit with the plunger planted in it
		D._plinth(s, Color(0.14, 0.2, 0.4), Color(0.22, 0.32, 0.58))
		var xf := Basis(Vector3.UP, -1.05)
		var white := Color(0.82, 0.93, 0.94)
		_toilet(s, xf, white, D.TEAL, SLUDGE)
		for q: Array in [[1.5, 0.066, 0.02], [2.4, 0.09, 0.016], [0.5, 0.112, 0.013], [3.3, 0.12, 0.012]]:
			_spill(s, xf, q[0], q[1], q[2], SLUDGE)
		D._puddle(s, xf * Vector3(0, 0, 0.04) + Vector3(0.008, 0.061, 0), 0.06, 0.046, SLUDGE)
		var at := xf * Vector3(0, 0.17, BZ)
		_heap(s, at, 0.058, 0.12, 3.4, POOP)
		var b := Basis(Vector3.BACK, -0.75)
		var cup := at + Vector3(0.026, 0.07, 0.012)
		s.lathe(cup, [[0.012, -0.012], [0.028, -0.006], [0.028, 0.004], [0.02, 0.018], [0.008, 0.024]], D.RED, 14, b)
		s.tube([cup + b * Vector3(0, 0.018, 0), cup + b * Vector3(0, 0.105, 0)], [0.006, 0.006], D.WOOD, 9)
		s.ball(cup + b * Vector3(0, 0.108, 0), Vector3.ONE * 0.009, D.WOOD_D, 10, 6)

# ---------- alcoholic: the liver that drinks ----------

const K := 0.86   # size of the drinking liver

static func _body(s: D.Sculpt, at: Vector3, b: Basis) -> void:
	var kb := b * Basis().scaled(Vector3.ONE * K)
	s.puff(D._smooth(D._LIVER, 2), D._LIVER_MID, 0.0, 0.031, LIVER, kb, at, D._FLAT)
	var pts: Array = []
	for q: Array in [[0.022, 0.134, 0.85], [0.024, 0.118, 1.0], [0.022, 0.092, 1.02], [0.018, 0.076, 0.9]]:
		pts.append(at + kb * Vector3(q[0], q[1], 0.031 * float(q[2])))
	s.tube(pts, [0.002, 0.0032, 0.0032, 0.002], LIVER_L, 7)
	var g := at + kb * Vector3(0.002, 0.036, 0.028)
	s.lathe(g, [[0.007, -0.023], [0.013, -0.018], [0.0145, -0.009], [0.011, 0.003], [0.005, 0.014], [0.004, 0.022]], Color(0.36, 0.55, 0.12), 14, Basis(Vector3.BACK, -0.5))

# a point on (or just before) the liver's front, in its own measures
static func _on(at: Vector3, b: Basis, x: float, y: float, out := 0.0) -> Vector3:
	return at + b * Vector3(x * K, y * K, 0.031 * K + out)

# bleary eyes: heavy lids (`lid` 0..1) or shut; red nose and cheeks
static func _face(s: D.Sculpt, at: Vector3, b: Basis, shut := false) -> void:
	for side: float in [-1.0, 1.0]:
		var e := _on(at, b, -0.042 + side * 0.027, 0.113)
		if shut:
			D._curve(s, e + b * Vector3(-0.013, 0.004, 0.002), e + b * Vector3(0, -0.01, 0.007), e + b * Vector3(0.013, 0.004, 0.002), [0.003, 0.0038, 0.0038, 0.0038, 0.003], D.BLACK, 7)
		else:
			s.ball(e, Vector3(0.0145, 0.014, 0.007), D.WHITE, 14, 8, b)
			s.ball(e + b * Vector3(-side * 0.004, -0.004, 0.0065), Vector3(0.005, 0.005, 0.003), D.BLACK, 10, 6, b)
			var droop := 0.004 if side < 0.0 else 0.0
			s.tube([e + b * Vector3(-0.014, 0.005 - droop * 0.5, 0.005), e + b * Vector3(0, 0.007 - droop * 0.5, 0.009), e + b * Vector3(0.014, 0.005 - droop * 0.5, 0.005)], [0.005, 0.006, 0.005], LIVER_D, 8)
		s.ball(_on(at, b, -0.042 + side * 0.046, 0.082, -0.001), Vector3(0.011, 0.007, 0.004), PINK, 10, 6, b)
	s.ball(_on(at, b, -0.042, 0.09, 0.004), Vector3(0.009, 0.0085, 0.009), D.RED, 12, 7, b)

static func _arm(s: D.Sculpt, a: Vector3, bend: Vector3, hand: Vector3) -> void:
	D._curve(s, a, bend, hand, [0.0085, 0.008, 0.0075, 0.007, 0.007], LIVER_D, 8)
	s.ball(hand, Vector3.ONE * 0.0125, LIVER_L, 10, 6)

static func _leg(s: D.Sculpt, a: Vector3, bend: Vector3, foot: Vector3, toe: Vector3) -> void:
	D._curve(s, a, bend, foot, [0.01, 0.009, 0.0085, 0.0085], LIVER_D, 8)
	s.tube([foot, foot + toe], [0.012, 0.011], D.BLACK, 10, 0.75, Vector3.UP)

static func _bottle(s: D.Sculpt, mouth: Vector3, dir: Vector3) -> void:
	var b := Basis(Quaternion(Vector3.UP, dir.normalized()))
	var glass := Color(0.12, 0.5, 0.18)
	s.lathe(mouth, [[0.008, -0.006], [0.01, 0.004], [0.0085, 0.008], [0.0085, 0.032], [0.022, 0.056], [0.023, 0.062], [0.023, 0.118], [0.019, 0.125]], glass, 16, b)
	s.lathe(mouth, [[0.022, 0.07], [0.0245, 0.072], [0.0245, 0.104], [0.022, 0.106]], D.WHITE, 16, b)
	s.lathe(mouth, [[0.023, 0.083], [0.0255, 0.085], [0.0255, 0.092], [0.023, 0.094]], D.RED, 16, b)

static func _alcoholic(s: D.Sculpt, v: int) -> void:
	if v == 1:   # swaying on its feet, emptying a bottle
		D._plinth(s, Color(0.08, 0.28, 0.2), Color(0.12, 0.4, 0.29))
		var at := Vector3(0.004, 0.108, -0.008)
		var b := Basis(Vector3.BACK, 0.12)
		_body(s, at, b)
		_face(s, at, b)
		var mouth := _on(at, b, -0.042, 0.062, 0.006)
		var dir := Vector3(0.9, 0.44, 0.02).normalized()
		_bottle(s, mouth, dir)
		_arm(s, _on(at, b, -0.098, 0.06, -0.018), _on(at, b, -0.12, 0.01, 0.045), mouth + dir * 0.042 + Vector3(0, -0.014, 0.012))
		_arm(s, _on(at, b, 0.095, 0.1, -0.022), _on(at, b, 0.14, 0.07, 0.03), mouth + dir * 0.108 + Vector3(0.004, -0.02, 0.008))
		_leg(s, _on(at, b, -0.068, 0.012, -0.026), Vector3(-0.09, 0.09, 0.01), Vector3(-0.065, 0.069, 0.012), Vector3(-0.012, 0, 0.022))
		_leg(s, _on(at, b, -0.012, 0.05, -0.026), Vector3(0.062, 0.085, 0.01), Vector3(0.036, 0.069, 0.012), Vector3(0.012, 0, 0.022))
		_bottle_down(s, Vector3(0.058, 0.07, 0.045))
	elif v == 2:   # slumped on its backside, still hanging on to a mug
		D._plinth(s, D.WOOD_D, D.WOOD)
		var at := Vector3(0.004, 0.068, -0.022)
		var b := Basis(Vector3.BACK, -0.06) * Basis(Vector3.RIGHT, -0.16)
		_body(s, at, b)
		_face(s, at, b, true)
		var mouth := _on(at, b, -0.042, 0.064, 0.004)
		s.ball(mouth, Vector3(0.012, 0.007, 0.005), D.BLACK, 12, 6, b)
		var mb := Basis(Vector3.BACK, 0.85)
		var rim := mouth + Vector3(0.012, -0.006, 0.026)
		var foot := rim - mb * Vector3(0, 0.068, 0)
		s.lathe(foot, [[0.027, 0.0], [0.03, 0.006], [0.028, 0.012], [0.028, 0.058], [0.031, 0.066], [0.029, 0.07]], D.BEER, 18, mb)
		for y: float in [0.014, 0.05]:
			s.lathe(foot, [[0.028, y - 0.004], [0.0305, y - 0.002], [0.0305, y + 0.002], [0.028, y + 0.004]], D.GOLD_L, 18, mb)
		for q: Array in [[0.0, 0.0, 0.019], [-0.018, 0.006, 0.013], [0.018, -0.004, 0.014], [0.002, 0.016, 0.012]]:
			s.ball(foot + mb * Vector3(q[0], 0.071, q[1]), Vector3.ONE * float(q[2]), FOAM, 10, 6)
		D._drip(s, rim + Vector3(-0.012, -0.002, -0.004), 0.034, FOAM, 0.0065)
		var grip := foot + mb * Vector3(0, 0.036, 0)
		D._curve(s, grip + mb * Vector3(0.026, 0.018, 0), grip + mb * Vector3(0.058, 0.0, 0), grip + mb * Vector3(0.026, -0.022, 0), [0.006, 0.006, 0.006, 0.006, 0.006], D.GOLD_L, 8)
		_arm(s, _on(at, b, 0.095, 0.1, -0.022), _on(at, b, 0.13, 0.05, 0.04), grip + mb * Vector3(0.046, -0.004, 0.002))
		_arm(s, _on(at, b, -0.098, 0.065, -0.018), _on(at, b, -0.12, 0.02, 0.03), grip + Vector3(-0.022, -0.02, 0.018))
		_leg(s, _on(at, b, -0.07, 0.012, -0.024), Vector3(-0.09, 0.088, 0.035), Vector3(-0.076, 0.071, 0.058), Vector3(-0.008, 0.012, 0.012))
		_leg(s, _on(at, b, -0.01, 0.048, -0.024), Vector3(0.064, 0.1, 0.03), Vector3(0.062, 0.071, 0.058), Vector3(0.012, 0.012, 0.012))
		D._puddle(s, Vector3(0.002, 0.061, 0.048), 0.045, 0.026, D.BEER)
		_bottle_down(s, Vector3(-0.012, 0.072, 0.062))
	else:   # beer bong: the funnel held high, the hose in its mouth
		D._round_plinth(s, Color(0.2, 0.2, 0.24), Color(0.42, 0.42, 0.48))
		var at := Vector3(-0.012, 0.11, -0.012)
		var b := Basis(Vector3.BACK, -0.1)
		_body(s, at, b)
		_face(s, at, b)
		var mouth := _on(at, b, -0.042, 0.062, 0.004)
		var f := Vector3(0.068, 0.3, 0.012)
		s.lathe(f, [[0.008, -0.028], [0.009, -0.01], [0.038, 0.034], [0.042, 0.038], [0.04, 0.043]], D.RED, 18)
		s.lathe(f, [[0.036, 0.04], [0.033, 0.047], [0.016, 0.051]], D.BEER, 18)
		for q: Array in [[-0.014, 0.0, 0.016], [0.012, 0.008, 0.018], [0.006, -0.015, 0.012]]:
			s.ball(f + Vector3(q[0], 0.052, q[1]), Vector3.ONE * float(q[2]), FOAM, 10, 6)
		var pts: Array = []
		var radii: Array = []
		for i in 13:
			var t := i / 12.0
			pts.append((f + Vector3(0, -0.022, 0)).bezier_interpolate(Vector3(0.075, 0.12, 0.03), mouth + Vector3(0.05, -0.07, 0.085), mouth + Vector3(0, -0.002, -0.004), t))
			radii.append(0.0075)
		s.tube(pts, radii, D.YELLOW, 9)
		s.lathe(mouth, [[0.009, -0.003], [0.012, 0.0], [0.012, 0.005], [0.009, 0.007]], LIVER_D, 14, Basis(Vector3.RIGHT, PI * 0.5) )
		_arm(s, _on(at, b, 0.095, 0.1, -0.022), Vector3(0.115, 0.23, 0.01), f + Vector3(0.01, -0.012, 0.01))
		_arm(s, _on(at, b, -0.098, 0.07, -0.018), Vector3(-0.117, 0.15, 0.035), Vector3(-0.092, 0.115, 0.042))
		_leg(s, _on(at, b, -0.066, 0.012, -0.026), Vector3(0.0, 0.095, 0.022), Vector3(0.012, 0.069, 0.026), Vector3(0.022, 0, 0.016))
		_leg(s, _on(at, b, -0.012, 0.05, -0.028), Vector3(-0.02, 0.07, -0.01), Vector3(-0.052, 0.069, 0.012), Vector3(-0.022, 0, 0.016))
		D._cup(s, Vector3(0.056, 0.06, 0.036), 0.04, D.RED)

# an empty bottle lying on its side, centred on `at`
static func _bottle_down(s: D.Sculpt, at: Vector3) -> void:
	var b := Basis(Vector3.BACK, PI * 0.5)
	s.lathe(at, [[0.01, -0.032], [0.012, -0.028], [0.012, 0.012], [0.005, 0.024], [0.005, 0.036], [0.0062, 0.039]], Color(0.4, 0.2, 0.05), 12, b)

# ---------- loser: the target dummy ----------

const _HEAD := Vector3(0.062, 0.082, 0.068)

# the head's surface towards `d` (unit), `off` above it; the jaw is narrower than the skull
static func _skin(c: Vector3, b: Basis, d: Vector3, off := 0.0) -> Vector3:
	var k := 1.0 - 0.26 * smoothstep(0.0, 1.0, -d.y)
	return c + b * (Vector3(d.x * _HEAD.x * k, d.y * _HEAD.y, d.z * _HEAD.z * lerpf(1.0, k, 0.4)) + d * off)

static func _head(s: D.Sculpt, c: Vector3, b: Basis, col: Color) -> void:
	var all: Array = []
	for i in 19:
		var a := PI * i / 18.0 - PI * 0.5
		var ring := PackedVector3Array()
		for k in 28:
			var w := TAU * k / 28.0
			ring.append(_skin(c, b, Vector3(0, sin(a), 0) if i == 0 or i == 18 else Vector3(cos(a) * cos(w), sin(a), cos(a) * sin(w))))
		all.append(ring)
	s.loft(all, col)
	for side: float in [-1.0, 1.0]:
		s.ball(c + b * Vector3(side * 0.061, -0.006, -0.004), Vector3(0.008, 0.019, 0.013), col, 12, 7, b)

# a round patch painted on the head: angle `a` round direction `n`, `off` above the skin
static func _spot(s: D.Sculpt, c: Vector3, b: Basis, n: Vector3, a: float, off: float, col: Color) -> void:
	n = n.normalized()
	var u := Vector3.UP.cross(n).normalized()
	var w := n.cross(u)
	var all: Array = []
	for l: Array in [[0.0, off], [0.2, off], [0.4, off], [0.6, off], [0.8, off], [1.0, off], [1.0, -0.004], [0.0, -0.004]]:
		var ring := PackedVector3Array()
		for k in 28:
			var p := TAU * k / 28.0
			var t: float = a * float(l[0])
			ring.append(_skin(c, b, n * cos(t) + (u * cos(p) + w * sin(p)) * sin(t), l[1]))
		all.append(ring)
	s.loft(all, col)

static func _target(s: D.Sculpt, c: Vector3, b: Basis, n: Vector3, a: float) -> void:
	for i in 5:
		_spot(s, c, b, n, a * (1.0 - i * 0.2), 0.0012 + i * 0.0011, D.RED if i % 2 == 0 else D.WHITE)

# a line lying on the skin through the directions
static func _line(s: D.Sculpt, c: Vector3, b: Basis, dirs: Array, r: float, col: Color) -> void:
	var pts: Array = []
	var radii: Array = []
	for d: Vector3 in dirs:
		pts.append(_skin(c, b, d.normalized(), 0.001))
		radii.append(r)
	s.tube(pts, radii, col, 7)

static func _pong(s: D.Sculpt, at: Vector3) -> void:
	s.ball(at, Vector3.ONE * 0.017, BALL, 14, 8)

static func _loser(s: D.Sculpt, v: int) -> void:
	if v == 1:   # shop dummy, the whole face a target, a ball stuck in the middle
		D._plinth(s, D.BLACK, Color(0.18, 0.16, 0.2))
		var skin := Color(0.92, 0.7, 0.52)
		var c := Vector3(0, 0.244, -0.004)
		s.lathe(Vector3.ZERO, [[0.052, 0.058], [0.048, 0.068], [0.014, 0.076]], D.WOOD_D, 20)
		s.lathe(Vector3(0, 0, -0.012), [[0.046, 0.072], [0.03, 0.095], [0.027, 0.16], [0.033, 0.196]], skin, 20)
		_head(s, c, Basis(), skin)
		var n := Vector3(0, 0.02, 1)
		_target(s, c, Basis(), n, 0.82)
		_pong(s, _skin(c, Basis(), n.normalized(), 0.015))
		_line(s, c, Basis(), [Vector3(-0.28, -0.88, 0.5), Vector3(0, -0.8, 0.6), Vector3(0.28, -0.88, 0.5)], 0.0035, D.DARK_RED)
		_pong(s, Vector3(-0.07, 0.076, 0.036))
		_pong(s, Vector3(0.064, 0.076, 0.048))
	elif v == 2:   # crash-test yellow, crossed-out eyes, a party cup landed on top
		D._plinth(s, D.IRON.darkened(0.4), D.IRON)
		var c := Vector3(0, 0.234, 0)
		var b := Basis(Vector3.BACK, 0.16)
		s.block(Vector3.ZERO, [[0.058, 0.07, 0.045], [0.075, 0.066, 0.042], [0.092, 0.036, 0.028]], D.BLACK)
		for i in 4:
			var y := 0.094 + i * 0.019
			s.lathe(Vector3(0.002 - i * 0.001, 0, 0), [[0.018, y - 0.012], [0.028, y - 0.007], [0.029, y + 0.003], [0.018, y + 0.009]], D.IRON_L if i % 2 == 0 else D.BLACK, 18)
		_head(s, c, b, D.YELLOW)
		_target(s, c, b, Vector3(0, 0.52, 0.86), 0.54)
		for side: float in [-1.0, 1.0]:
			for t: float in [-1.0, 1.0]:
				var mid := Vector3(side * 0.4, -0.2, 0.9)
				var d := Vector3(0.14, 0.12 * t, 0)
				_line(s, c, b, [mid - d, mid - d * 0.5, mid, mid + d * 0.5, mid + d], 0.0038, D.BLACK)
		_line(s, c, b, [Vector3(-0.34, -0.7, 0.62), Vector3(-0.17, -0.62, 0.76), Vector3(0, -0.72, 0.69), Vector3(0.17, -0.62, 0.76), Vector3(0.34, -0.7, 0.62)], 0.0035, D.BLACK)
		var hat := Basis(Vector3.BACK, PI + 0.5)
		D._cup(s, c + b * Vector3(-0.022, 0.138, -0.004), 0.072, D.RED, hat)
		_pong(s, Vector3(0.068, 0.076, 0.044))
	else:   # wobble target on a spring, knocked sideways, balls all over, beer spilt
		D._round_plinth(s, D.TEAL.darkened(0.55), D.TEAL)
		var col := Color(0.72, 0.74, 0.8)
		var pts: Array = []
		var radii: Array = []
		for i in 73:
			var t := i / 72.0
			var a := TAU * 6.0 * t
			pts.append(Vector3(cos(a) * 0.022 - t * t * 0.022, 0.064 + t * 0.11, sin(a) * 0.022))
			radii.append(0.0055)
		s.tube(pts, radii, D.IRON_L, 7)
		s.lathe(Vector3.ZERO, [[0.034, 0.058], [0.03, 0.068]], D.IRON, 18)
		var b := Basis(Vector3.UP, 0.12) * Basis(Vector3.BACK, 0.32)
		var c := Vector3(-0.022, 0.174, 0) + b * Vector3(0, 0.082, 0)
		s.lathe(c + b * Vector3(0, -0.082, 0), [[0.028, -0.006], [0.031, 0.004], [0.022, 0.016]], D.IRON, 18, b)
		_head(s, c, b, col)
		_target(s, c, b, Vector3(0.05, 0.3, 0.95), 0.68)
		for side: float in [-1.0, 1.0]:
			var mid := Vector3(side * 0.38, -0.5, 0.78)
			_line(s, c, b, [mid + Vector3(-0.13, 0.02 * side, 0), mid, mid + Vector3(0.13, -0.02 * side, 0)], 0.0038, D.BLACK)
		_line(s, c, b, [Vector3(-0.25, -0.8, 0.55), Vector3(0, -0.8, 0.6), Vector3(0.25, -0.8, 0.55)], 0.0035, D.BLACK)
		s.ball(_skin(c, b, Vector3(0.14, -0.86, 0.5).normalized(), 0.002), Vector3(0.01, 0.014, 0.006), PINK, 10, 6, b)
		for d: Vector3 in [Vector3(-0.62, 0.66, 0.42), Vector3(0.8, -0.1, 0.6)]:
			_pong(s, _skin(c, b, d.normalized(), 0.01))
		var tipped := Basis(Vector3.BACK, -PI * 0.5)
		D._cup(s, Vector3(0.024, 0.082, 0.048), 0.056, D.RED, tipped)
		D._puddle(s, Vector3(0.062, 0.061, 0.045), 0.022, 0.022, D.BEER)
