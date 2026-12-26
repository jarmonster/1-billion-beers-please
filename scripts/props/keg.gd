# Drink dispenser: transparent shell, liquid column (scaled from its bottom by set_level) and a front tap (+z).
extends Node3D

const Prop = preload("res://scripts/props/prop.gd")
const SERVINGS := 12
const H := 0.2
const R := 0.08

var level := 1.0   # 0..1
var colour := Color(1.0, 0.55, 0.1)
var _liquid: Node3D

func _ready() -> void:
	add_to_group("keg")
	var cm := CylinderMesh.new()
	cm.top_radius = R
	cm.bottom_radius = R
	cm.height = H
	cm.radial_segments = 8
	cm.rings = 1
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(colour, 0.12) if colour.get_luminance() > 0.5 else Color(colour * 0.4, 0.95)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_liquid = Node3D.new()   # pivot at the liquid's bottom
	_liquid.position = Vector3(0, 0.02, 0)
	add_child(_liquid)
	var li := MeshInstance3D.new()
	var lcm := cm.duplicate() as CylinderMesh
	lcm.top_radius = R - 0.008
	lcm.bottom_radius = R - 0.008
	li.mesh = lcm
	li.material_override = lm
	li.position = Vector3(0, H * 0.5, 0)
	li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_liquid.add_child(li)
	# transparent shell
	var gi := MeshInstance3D.new()
	gi.mesh = cm
	gi.material_override = Prop.mat("glass")
	gi.position = Vector3(0, 0.02 + H * 0.5, 0)
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi.sorting_offset = -0.1   # always drawn before the liquid inside (their middles are too close to sort by)
	add_child(gi)
	# metal base ring, lid and tap
	_part(_cyl(R + 0.005, R + 0.005, 0.02), Vector3(0, 0.01, 0))
	_part(_cyl(R + 0.005, R - 0.02, 0.025), Vector3(0, 0.02 + H + 0.0125, 0))
	_part(_cyl(0.012, 0.012, 0.06), Vector3(0, 0.06, R + 0.02), Vector3(PI * 0.5, 0, 0))   # spout
	_part(_cyl(0.008, 0.008, 0.05), Vector3(0, 0.09, R + 0.03))                              # handle
	set_level(level)

func _cyl(rb: float, rt: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = rb
	c.top_radius = rt
	c.height = h
	c.radial_segments = 6
	c.rings = 1
	return c

func _part(m: Mesh, pos: Vector3, rot := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = Prop.mat("metal")
	mi.position = pos
	mi.rotation = rot
	add_child(mi)

# f: 0..1 fill; the liquid shrinks towards its bottom.
func set_level(f: float) -> void:
	level = clampf(f, 0.0, 1.0)
	if _liquid:
		_liquid.scale.y = maxf(level, 0.001)
		_liquid.visible = level > 0.001
