# Builder context for one catalogue item (see catalog.gd). Builders add geometry through these helpers;
# everything is local to `root` (origin = item's floor footprint centre, +y up, front faces +z).
# Furniture (solid = true) gets box/convex colliders on a StaticBody3D child; decor (solid = false) none.
extends RefCounted

const T = preload("res://scripts/psx_textures.gd")
const SHADER = preload("res://shaders/psx.gdshader")

static var _mats := {}

var root: Node3D
var color: Color      # the item's colour: multiply it into the colourable parts (pass as `tint`)
var size: Vector3     # requested bounding size (w, h, d); builders scale/stretch to it
var solid := true
var exact := false     # flat layers lying close on each other or on the floor (rugs): exact depth, see psx.gdshader
var _body: StaticBody3D

# psx material for texture `kind` (keys of T.DENSITY, or "glass") multiplied by `tint` (cached).
static func mat(kind: String, tint := Color.WHITE, exact_ := false) -> Material:
	var key := kind + "#" + str(tint) + ("!" if exact_ else "")
	if _mats.has(key):
		return _mats[key]
	var m: Material
	if kind == "glass":
		var g := StandardMaterial3D.new()
		g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		g.albedo_color = Color(0.65 * tint.r, 0.8 * tint.g, 0.9 * tint.b, 0.2)
		m = g
	else:
		var s := ShaderMaterial.new()
		s.shader = SHADER
		s.set_shader_parameter("tex", T.make(kind))
		s.set_shader_parameter("density", T.DENSITY[kind])
		s.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		s.set_shader_parameter("exact_depth", exact_)   # small curved props: no plane-depth trick
		m = s
	_mats[key] = m
	return m

func _init(r: Node3D, c: Color, s: Vector3, is_solid: bool) -> void:
	root = r
	color = c
	size = s
	solid = is_solid

# Adds a mesh with a local transform. Returns the MeshInstance3D.
func mesh(m: Mesh, kind: String, tint := Color.WHITE, xf := Transform3D.IDENTITY, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat(kind, tint, exact)
	mi.transform = xf
	if kind == "glass":
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else root).add_child(mi)
	return mi

# Axis-aligned box between corners a and b (local). collide only applies when solid.
func box(a: Vector3, b: Vector3, kind: String, tint := Color.WHITE, collide := true, parent: Node3D = null) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	var c := (a + b) * 0.5
	if collide and parent == null:
		add_collider(c, bm.size)
	return mesh(bm, kind, tint, Transform3D(Basis(), c), parent)

# Vertical cylinder/cone standing on `foot` (local), `sides` segments.
func cyl(foot: Vector3, r_bottom: float, r_top: float, h: float, kind: String, tint := Color.WHITE, sides := 8, collide := true) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bottom
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	var c := foot + Vector3(0, h * 0.5, 0)
	if collide:
		var r := maxf(r_bottom, r_top)
		add_collider(c, Vector3(r * 2, h, r * 2))
	return mesh(cm, kind, tint, Transform3D(Basis(), c))

# Low-poly sphere/ellipsoid centred at c with radii rad.
func ball(c: Vector3, rad: Vector3, kind: String, tint := Color.WHITE, segs := 8, rings := 4) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = segs
	sm.rings = rings
	return mesh(sm, kind, tint, Transform3D(Basis().scaled(rad), c))

# Triangle list (local, double-sided normals from winding are the caller's job: pass both windings if needed).
func tris(arr: PackedVector3Array, kind: String, tint := Color.WHITE) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in arr.size():
		st.add_vertex(arr[i])
	st.generate_normals()
	return mesh(st.commit(), kind, tint)

# Box collider (local centre + size); no-op for decor.
func add_collider(centre: Vector3, sz: Vector3) -> void:
	if not solid:
		return
	if _body == null:
		_body = StaticBody3D.new()
		root.add_child(_body)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	cs.position = centre
	_body.add_child(cs)
