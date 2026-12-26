# The moving part of the hallway fridge (hallway.gd _fridge): the big lower door on its hinge at the right front corner, the
# inside lamp and the bottles on the shelves. Lamp and bottles exist only while the door is not shut; no collider of its own.
# jobs/fridge_job.gd drives it: open(full), pour(from, stagger), close(), shut().
extends Node3D

const Prop = preload("res://scripts/props/prop.gd")
const Storage = preload("res://scripts/props/storage.gd")
const Sfx = preload("res://scripts/sfx.gd")

const HINGE := Vector3(0.35, 0.0, 0.33)
const OPEN := 1.47             # rad, a little short of 90 degrees: the wall is right beside the hinge
const SWING := 0.35            # s to open
const SHUT := 0.3              # s to close
const LEVELS := [0.875, 0.615, 0.355]   # tops of the shelves, filled from the top one down
const ACROSS := [-0.2, -0.067, 0.067, 0.2]
const IN_Z := 0.13             # where a bottle stands
const MOUTH_Z := 0.4           # where it starts to slide
const HOP := 0.25              # s from the crate to the mouth of its shelf
const SLIDE := 0.2             # s in
const BUMP := 0.06             # s back off the stop
const COUNT := 12

var _hinge := Node3D.new()
var _inside := Node3D.new()    # lamp: shown while open
var _stock := Node3D.new()     # the bottles
var _k := 0.0                  # 0 shut .. 1 open
var _want := 0.0
var _t := -1.0                 # s since pour() (< 0: nothing to pour)
var _stagger := 0.08
var _from: Callable            # func(i) -> Vector3 (fridge-local): where bottle i leaves the crate
var _src: Array[Vector3] = []

func build(p: Prop) -> void:
	_hinge.position = HINGE
	add_child(_hinge)
	var panel := p.box(Vector3(-0.7, 0, -0.05), Vector3(0, 1.2, 0), "radiator", Color.WHITE, false, _hinge)
	(panel.mesh as BoxMesh).subdivide_height = 1
	p.box(Vector3(-0.66, 0.07, -0.06), Vector3(-0.04, 1.14, -0.045), "ceramic", Color.WHITE, false, _hinge).material_override = white(0.74)
	for y: float in [0.3, 0.68]:   # rails of the door shelves
		p.box(Vector3(-0.63, y, -0.085), Vector3(-0.07, y + 0.035, -0.055), "metal", Color.WHITE, false, _hinge)
	p.box(Vector3(-0.6, 0.8, -0.01) , Vector3(-0.64, 1.15, 0.02), "metal", Color.WHITE, false, _hinge)

	_inside.visible = false
	add_child(_inside)
	var glow := p.box(Vector3(-0.1, 1.145, -0.23), Vector3(0.1, 1.18, -0.16), "ceramic", Color.WHITE, false, _inside)
	glow.material_override = white(1.0)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 1.05, 0.02)
	lamp.light_color = Color(1.0, 0.95, 0.87)
	lamp.light_energy = 0.35
	lamp.omni_range = 1.1
	_inside.add_child(lamp)

	_stock.visible = false
	add_child(_stock)
	var batch := Storage.Batch.new()   # one bottle of the beer crate, shared by all of them
	batch.bottle(Vector3.ZERO, Storage.BROWN, 0.24, 0.035)
	var first := Node3D.new()
	_stock.add_child(first)
	batch.commit(p, first)
	for i in COUNT - 1:
		_stock.add_child(first.duplicate())

# The lining glows a little by itself: the house's warm baked light would turn it orange. Hidden while the door is shut.
static func white(v: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(v, v * 0.99, v * 0.95)
	return m

func is_shut() -> bool:
	return _k <= 0.0 and _want == 0.0

# full: the shelves are stocked already.
func open(full: bool) -> void:
	_t = -1.0
	_want = 1.0
	_inside.visible = true
	_stock.visible = true
	for i in COUNT:
		var b := _stock.get_child(i) as Node3D
		b.position = _rest(i)
		b.visible = full

# The bottles hop out of the crate one after another and slide in.
func pour(from: Callable, stagger: float) -> void:
	_from = from
	_stagger = stagger
	_src.clear()
	_t = 0.0

func pour_time(stagger: float) -> float:
	return stagger * (COUNT - 1) + HOP + SLIDE + BUMP

func close() -> void:
	_want = 0.0

# At once: something else took over.
func shut() -> void:
	_want = 0.0
	_k = 0.0
	_t = -1.0
	_hinge.rotation.y = 0.0
	_inside.visible = false
	_stock.visible = false

func _rest(i: int) -> Vector3:
	return Vector3(ACROSS[i % 4], LEVELS[i / 4], IN_Z)

func _process(dt: float) -> void:
	if _k != _want:
		_k = move_toward(_k, _want, dt / (SWING if _want > 0.0 else SHUT))
		var u := _k - 1.0
		# opening: a small overshoot; closing: speeds up into the seal
		_hinge.rotation.y = OPEN * (1.0 + u * u * (2.1 * u + 1.1) if _want > 0.0 else 1.0 - (1.0 - _k) * (1.0 - _k))
		if _k <= 0.0:
			shut()
			if Sfx.mine(self, global_position):
				Sfx.thud(self, true)
	if _t < 0.0:
		return
	_t += dt
	var busy := false
	for i in COUNT:
		var s := _t - i * _stagger
		if s < HOP + SLIDE + BUMP:
			busy = true
		if s < 0.0:
			continue
		var b := _stock.get_child(i) as Node3D
		var rest := _rest(i)
		var mouth := Vector3(rest.x, rest.y + 0.02, MOUTH_Z)
		if _src.size() <= i:
			_src.append(_from.call(i))
		b.visible = true
		if s < HOP:
			var u := s / HOP
			b.position = _src[i].lerp(mouth, u) + Vector3(0, 0.16 * sin(PI * u), 0)
		elif s < HOP + SLIDE:
			var u := 1.0 - (s - HOP) / SLIDE
			b.position = mouth.lerp(rest + Vector3(0, 0, -0.015), 1.0 - u * u)
		else:
			var u := minf((s - HOP - SLIDE) / BUMP, 1.0)
			if b.position.z < rest.z and s - dt < HOP + SLIDE and i % 2 == 0:
				_clink(b.global_position)
			b.position = rest + Vector3(0, 0, -0.015 * (1.0 - u))
	if not busy:
		_t = -1.0

func _clink(at: Vector3) -> void:
	var party := get_tree().get_first_node_in_group("party")
	var sound: Node = party.get_node_or_null("sound") if party != null else null
	if sound != null:
		sound.sfx("clink", at)
