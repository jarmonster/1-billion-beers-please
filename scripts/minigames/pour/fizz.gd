# Nose to the glass. A wide tumbler on the bar, big ice cubes that float up and tumble, bubbles, spray, a
# crown of drops where the stream hits. PERFECT gets a slice of lemon and a paper umbrella.
extends "res://scripts/minigames/pour/kit.gd"

const TOP := -0.128
const AT := Vector3(0.0, TOP + 0.0065, -0.4)
const SPOUT := Vector3(0.0, 0.092, -0.4)

var _jet: MeshInstance3D
var _pool: MeshInstance3D
var _bar: Node3D
var _spout: Node3D
var _lemon: Node3D
var _brolly: Node3D
var _straw: Node3D
var _kick := 0.0
var _plopped := 0

func build() -> void:
	hint_y = 206.0
	msg_y = 202.0
	shade = 0.4
	_bar = counter(TOP, Vector2(AT.x, AT.z), 0.095)
	part(cone(0.062, 0.062, 0.004, 14), solid("plaster", Color(0.72, 0.2, 0.14)), Vector3(AT.x, TOP + 0.0015, AT.z), Vector3.ZERO, _bar)   # beer mat
	part(cone(0.054, 0.054, 0.004, 14), solid("plaster", Color(0.9, 0.85, 0.72)), Vector3(AT.x, TOP + 0.0045, AT.z), Vector3.ZERO, _bar)
	_pool = part(null, paint(false, "cull_disabled"), Vector3(AT.x, TOP + 0.004, AT.z + 0.02))
	new_cup(AT, 5, Vector3(0.042, 0.053, 0.165))
	cup.bubbles = 34
	cup.see = 0.7
	cup.rough = 1.7
	_jet = jet()
	_spout = Node3D.new()
	stage.add_child(_spout)
	_spout.position = SPOUT
	part(cone(0.012, 0.016, 0.06), solid("metal", Color(0.85, 0.86, 0.9), 0.15), Vector3(0, 0.03, 0), Vector3.ZERO, _spout)
	part(cone(0.014, 0.014, 0.008), solid("metal", Color(0.6, 0.6, 0.65), 0.1), Vector3(0, 0.004, 0), Vector3.ZERO, _spout)
	_garnish()

func _garnish() -> void:
	_lemon = Node3D.new()
	part(cone(0.026, 0.026, 0.006, 12), solid("plaster", Color(0.95, 0.78, 0.12), 0.3), Vector3.ZERO, Vector3.ZERO, _lemon)
	part(cone(0.0225, 0.0225, 0.0066, 12), solid("plaster", Color(1.0, 0.96, 0.72), 0.3), Vector3.ZERO, Vector3.ZERO, _lemon)
	for i in 6:
		var w := TAU * i / 6.0
		part(box(Vector3(0.015, 0.0074, 0.007)), solid("plaster", Color(1.0, 0.86, 0.25), 0.35), Vector3(cos(w), 0, sin(w)) * 0.0125, Vector3(0, -w, 0), _lemon)
	_brolly = Node3D.new()
	part(cone(0.0014, 0.0014, 0.12, 4), solid("wood", Color(0.95, 0.8, 0.55), 0.3), Vector3(0, -0.055, 0), Vector3.ZERO, _brolly)
	var v := PackedVector3Array([Vector3(0, 0.014, 0)])
	var cs := PackedColorArray([Color(1.0, 0.95, 0.7)])
	var idx := PackedInt32Array()
	for i in 16:
		var w := TAU * (i / 2) / 8.0 + (TAU / 8.0 if i % 2 == 1 else 0.0)
		v.append(Vector3(cos(w) * 0.042, -0.008, sin(w) * 0.042))
		cs.append(Color(0.95, 0.25, 0.45) if (i / 2) % 2 == 0 else Color(1.0, 0.72, 0.2))
		if i % 2 == 1:
			idx.append_array([0, i, i + 1])
	part(mesh(v, cs, idx), paint(false, "cull_disabled"), Vector3.ZERO, Vector3.ZERO, _brolly)
	_straw = Node3D.new()
	part(cone(0.0045, 0.0045, 0.2, 6), solid("plaster", Color(0.9, 0.9, 0.88), 0.2), Vector3(0, 0.1, 0), Vector3.ZERO, _straw)
	for i in 5:
		part(cone(0.0048, 0.0048, 0.014, 6), solid("plaster", Color(0.8, 0.15, 0.15), 0.2), Vector3(0, 0.03 + 0.036 * i, 0), Vector3.ZERO, _straw)
	for n: Node3D in [_lemon, _brolly, _straw]:
		stage.add_child(n)
		n.visible = false

func tick(dt: float) -> void:
	var come := smoothstep(0.0, 0.16, t)
	var gone := bye()
	var y := cup.level(cup.fill)
	var land := stream(_jet, _spout.position, Vector3(0, -0.3, 0), cup.position.y + y, 0.0032 + 0.005 * clampf(flow, 0.0, 1.0))
	cup.hit = Vector2(land.x - cup.position.x, land.z - cup.position.z)
	cup.spin = 1.0 + 9.0 * on * flow
	if on > 0.5:   # the crown
		if randf() < dt * (25.0 + 60.0 * flow):
			splash(land + Vector3(0, 0.004, 0), 1, 0.5 + 0.35 * flow, 0.0022, TOP + 0.004)
	elif cup.fill > 0.1 and gone < 0.1 and randf() < dt * 26.0:   # fizz jumps above the surface
		var w := randf() * TAU
		drop(cup.position + Vector3(cos(w) * 0.03, y, sin(w) * 0.03), Vector3(0, randf_range(0.25, 0.45), 0), 0.0012, 0.22, col.lightened(0.5))
	_kick = maxf(_kick - dt * 3.5, 0.0)
	var at := AT
	var lean := Vector3.ZERO
	var o := over
	if o >= 0.0:
		cup.marks = 1.0 - smoothstep(0.25, 0.4, o)
	if kind == "perfect":
		_fly(_lemon, o / 0.24, Vector3(0.19, 0.2, 0.02), Vector3(0.041, cup.h * 1.0, 0.012), Vector3(1.35, 0.35, 0.25), 1)
		_fly(_brolly, (o - 0.16) / 0.24, Vector3(-0.2, 0.22, 0.0), Vector3(-0.022, cup.h + 0.028, 0.0), Vector3(0.38, t * 7.0, 0.34), 2)
	elif kind == "little":   # a straw, and nothing for it to stand in
		_fly(_straw, o / 0.22, Vector3(0.05, 0.24, 0), Vector3(-0.022, cup.foot, 0.0), Vector3(0.0, 0.0, -0.27 + 0.05 * sin(o * 38.0) * exp(-o * 5.0)), 1)
	elif kind == "much":     # one drop too many: it wobbles, one side gives in
		lean.z = 0.045 * sin(o * 21.0) * smoothstep(0.0, 0.12, o)
		cup.tilt.x += 0.9 * sin(o * 21.0) * dt * 8.0
		puddle(_pool, smoothstep(0.15, 0.7, o), 0.12)
		if o > 0.1 and o < 0.7 and randf() < dt * 40.0:
			var s := -1.0 if sin(o * 21.0) > 0.0 else 1.0
			drop(cup.position + Vector3(s * 0.054, cup.h, 0.01), Vector3(s * 0.3, 0.3, 0.1), 0.004, 0.8, Color(0, 0, 0, 0), TOP + 0.005)
	elif kind == "spill":    # everything out, the ice first
		cup.spill = clampf(o / 0.4, 0.0, 1.0)
		puddle(_pool, smoothstep(0.1, 0.75, o), 0.24)
		if o < 0.65:
			run_over(1.3)
		_kick = maxf(_kick, 0.6 - o)
		for i in cup.ice.size():
			_tumble(cup.ice[i], i, o)
	cam.position = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.004 * _kick
	# in and out
	at.x += 0.35 * (1.0 - come) * (1.0 - come)
	at += (Vector3(0.12, -0.3, 0.05) if kind in ["perfect", "okay"] else Vector3(-0.45, 0, 0)) * gone * gone   # down to the right: there the hand comes up with it
	cup.transform = Transform3D(Basis.from_euler(lean), at)
	_spout.position = SPOUT + Vector3(0, 0.12, 0) * maxf(1.0 - come, gone)
	_bar.position.y = -0.2 * gone
	_pool.position.y = TOP + 0.004 - 0.2 * gone
	for n: Node3D in [_lemon, _brolly, _straw]:
		n.position += at - AT

func ended() -> void:
	gush = 0.4

# Thrown in from `from`, there at k = 1 with the turn `rot` (both from the glass's foot), with a plop.
func _fly(n: Node3D, k: float, from: Vector3, to: Vector3, rot: Vector3, number: int) -> void:
	n.visible = k > 0.0
	var q := clampf(k, 0.0, 1.0)
	n.position = AT + from.lerp(to, q) + Vector3(0, 0.06 * sin(q * PI), 0)
	n.rotation = rot + Vector3(-4.0, 0, 5.0) * (1.0 - q)
	if k >= 1.0:
		n.position.y += -0.007 * sin(minf(k - 1.0, 1.0) * PI) + 0.0006 * sin(t * 6.0)
		if _plopped < number:
			_plopped = number
			_kick = 0.5
			cup.stir = 1.2
			splash(AT + Vector3(to.x * 0.6, cup.level(cup.fill), 0.0), 9, 0.75, 0.0026, TOP + 0.004)

# An ice cube hops over the rim and slides along the bar.
func _tumble(mi: MeshInstance3D, i: int, o: float) -> void:
	var go := o - 0.04 - 0.07 * i
	if go < 0.0 or i > 2:
		return
	var s: float = mi.get_meta("s")
	var dir := Vector3([0.42, -0.4, 0.16][i], 0, [0.12, 0.05, 0.16][i])
	var y := cup.h + 1.0 * go - 5.0 * go * go
	var lies := s * 0.5
	mi.position = dir * minf(go, 0.5) + Vector3(0, maxf(y, lies), 0)
	mi.rotation = Vector3(go * 14.0, i, go * 11.0) if y > lies else Vector3(0, i + go, 0)
