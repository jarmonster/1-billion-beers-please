# Beer pong's hot streak: the difficulty curve and its chunky PS1 effects (hard-edged cones and boxes, stepped flicker).
#   Fire.new() is a flickering crown of flames: `radius`, `size` (0 = out); trail = true also drops flames behind its parent.
#   Fire.smoke(parent, at) / Fire.sparks(parent, at, size): one-shot, free themselves.
extends Node3D

# Per streak step (the last row holds from there on):
# [meter sweep speed x, green zone x (0 = none), ring sway (m), flame size]
const HEAT := [
	[1.0, 1.0, 0.0, 0.0],
	[1.06, 0.85, 0.0, 0.0],
	[1.18, 0.65, 0.006, 0.45],   # heating up
	[1.32, 0.48, 0.010, 1.0],    # on fire
	[1.46, 0.33, 0.014, 1.3],
	[1.58, 0.0, 0.017, 1.55],    # the sixth in a row and on: no green, a coin toss in the yellow
	[1.65, 0.0, 0.020, 1.8],
]
const GREEN_FLOOR := 0.025   # stress and heat together never shrink the green zone below this
const COLORS := [Color(1.0, 0.92, 0.25), Color(1.0, 0.55, 0.05), Color(0.95, 0.2, 0.02)]
const STEP := 1.0 / 12.0    # flicker rate
const TONGUES := 7

static var _mats := {}

var radius := 0.02
var size := 0.0:
	set(v):
		size = v
		visible = v > 0.0
var trail := false
var on_top := false   # drawn over everything (the ball in the hand)
var _t := 0.0
var _drop := 0.0

static func heat(streak: int) -> Array:
	return HEAT[clampi(streak, 0, HEAT.size() - 1)]

static func _mat(c: Color, top: bool) -> StandardMaterial3D:
	var key := [c, top]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.no_depth_test = top
		_mats[key] = m
	return _mats[key]

static func _cone(c: Color, r: float, h: float, top := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 4
	cm.rings = 0
	mi.mesh = cm
	mi.material_override = _mat(c, top)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _ready() -> void:
	name = "Fire"
	visible = size > 0.0
	for i in TONGUES:
		add_child(_cone(COLORS[i % 3], 0.009, 0.04, on_top))
	_flicker()

func _flicker() -> void:
	for i in get_child_count():
		var c := get_child(i) as MeshInstance3D
		var a := TAU * i / TONGUES + randf_range(-0.3, 0.3)
		var s := size * randf_range(0.6, 1.25)
		var out := Vector3(cos(a), 0, sin(a))
		c.scale = Vector3(maxf(s, 0.01), maxf(s * randf_range(0.8, 1.4), 0.01), maxf(s, 0.01))
		c.position = out * radius + Vector3(0, 0.02 * c.scale.y - 0.008, 0)
		c.rotation = Vector3(randf_range(-0.25, 0.25), a, randf_range(-0.25, 0.25))
		c.material_override = _mat(COLORS[randi() % 3], on_top)

func _process(dt: float) -> void:
	if size <= 0.0:
		return
	_t += dt
	if _t >= STEP:
		_t = 0.0
		_flicker()
	if trail:
		_drop -= dt
		var p := get_parent() as Node3D
		if _drop <= 0.0 and p != null and p.get_parent() != null:
			_drop = 0.035
			_bit(p.get_parent(), _cone(COLORS[randi() % 3], 0.018 * size, 0.045 * size), p.global_position, Vector3(0, 0.05, 0), 0.25)

# mi appears at `at`, drifts by `by`, shrinks to nothing and frees itself.
static func _bit(parent: Node, mi: MeshInstance3D, at: Vector3, by: Vector3, secs: float) -> void:
	parent.add_child(mi)
	mi.global_position = at
	mi.rotation = Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.5, 0.5))
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "global_position", at + by, secs)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.05, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.chain().tween_callback(mi.queue_free)

static func smoke(parent: Node, at: Vector3, top := false) -> void:
	for i in 6:
		var mi := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = randf_range(0.014, 0.028)
		s.height = s.radius * 2.0
		s.radial_segments = 5
		s.rings = 2
		mi.mesh = s
		var g := randf_range(0.3, 0.6)
		mi.material_override = _mat(Color(g, g, g), top)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_bit(parent, mi, at, Vector3(randf_range(-0.05, 0.05), randf_range(0.07, 0.17), randf_range(-0.05, 0.05)), randf_range(0.5, 0.8))

static func sparks(parent: Node, at: Vector3, k: float) -> void:
	for i in int(8 + 8 * k):
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3.ONE * 0.012
		mi.mesh = b
		mi.material_override = _mat(COLORS[randi() % 2], false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var by := Vector3(randf_range(0.05, 0.11) * (0.7 + 0.3 * k), 0, 0).rotated(Vector3.UP, randf() * TAU)
		_bit(parent, mi, at, by + Vector3(0, randf_range(0.02, 0.18), 0), randf_range(0.25, 0.55))
