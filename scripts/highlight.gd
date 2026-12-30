# What a click would trigger right now (player.aimed()) lights up slightly: a warm-white lift and a thin rim.
# The object's meshes get a short-lived additive copy each (a one-instance MultiMeshInstance3D child, so code that
# walks MeshInstance3Ds never sees it); materials of the world are never touched. What is lit: the hotspot's meta
# "glow" (hotspot.gd), else the meshes of its parent that stand in the click box, else a soft glow of that size.
extends Node

const TICK := 1.0 / 15.0
const FADE := 0.12
const META := "glow"
const SKIN := "highlight_skin"   # meta on our copies

const MESH_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 0.0;
uniform sampler2D screen : hint_screen_texture, filter_nearest;

void vertex() {
	// the same vertex snapping as psx.gdshader / psx_char.gdshader, so the copy lies exactly on the object
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) clip.xy = round(clip.xy / clip.w * vec2(320.0, 240.0)) / vec2(320.0, 240.0) * clip.w;
	POSITION = clip;
}

void fragment() {
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 3.0);
	// its own colours a good deal brighter (so it shows on white things, too), a warm touch and a rim
	vec3 lift = texture(screen, SCREEN_UV).rgb * 0.7 + vec3(1.0, 0.84, 0.6) * (0.022 + 0.3 * rim);
	ALBEDO = lift * k;
	// depth of the true triangle plane (psx.gdshader's exact depth), a hair nearer than the surface
	vec3 n = cross(dFdx(VERTEX), dFdy(VERTEX));
	vec4 r = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 ray = r.xyz / r.w;
	float d = FRAGCOORD.z;
	float den = dot(n, ray);
	if (abs(den) > 0.02 * length(n) * length(ray)) {
		vec4 c = PROJECTION_MATRIX * vec4(ray * (dot(n, VERTEX) / den), 1.0);
		d = max(d, clamp(c.z / c.w, 0.0, 1.0));
	}
	DEPTH = d * 1.003;
}
"""

# Nothing to copy (crowd extras, bare markers): a haze the size of the click area, fading to its outline.
const SOFT_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float k = 0.0;

void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0);
	ALBEDO = vec3(1.0, 0.84, 0.6) * 0.045 * f * f * k;
}
"""

var player: Node3D
static var _mesh_shader: Shader   # kept, so that they compile once (warm_up.gd)
static var _soft_shader: Shader
var _sets: Array = []      # {"mat", "nodes", "k", "on"}: the lit one and those fading out
var _key: Array = []       # [target, hint] of the lit one
var _t := 0.0

func setup(p: Node3D) -> void:
	player = p
	shaders()

static func shaders() -> Array[Shader]:
	if _mesh_shader == null:
		_mesh_shader = Shader.new()
		_mesh_shader.code = MESH_CODE
		_soft_shader = Shader.new()
		_soft_shader.code = SOFT_CODE
	return [_mesh_shader, _soft_shader]

func _process(dt: float) -> void:
	if player == null:
		return
	_t -= dt
	var off := _off()
	if _t <= 0.0 or off:
		_t = TICK
		_aim(null if off else player.aimed())
	for i in range(_sets.size() - 1, -1, -1):
		var s: Dictionary = _sets[i]
		s.k = move_toward(float(s.k), 1.0 if s.on else 0.0, dt / FADE)
		(s.mat as ShaderMaterial).set_shader_parameter("k", s.k)
		if not s.on and (s.k <= 0.0 or _carried(s)):
			_free(s)
			_sets.remove_at(i)

func _off() -> bool:
	if player.frozen:
		return true
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and jobs.get("busy") == true:
		return true
	var party := get_tree().get_first_node_in_group("party")
	if party != null and str(party.get("stage")) in ["intro", "ending"]:
		return true
	return player._menu_open("phone") or player._menu_open("inventory")

# Picked up by the click: the copy must not travel along into the hand.
func _carried(s: Dictionary) -> bool:
	for n: Variant in s.nodes:
		if is_instance_valid(n) and player.is_ancestor_of(n):
			return true
	return false

func _aim(n: Node) -> void:
	var hint := ""
	if n != null and n.get("hint") != null:
		hint = str(n.get("hint"))
		if hint.begins_with("Locked") or hint == "Unlocked":   # the kitchen door without its key
			n = null
	var key: Array = [] if n == null else [n.get_instance_id(), hint]
	if key == _key:
		return
	_key = key
	for s: Dictionary in _sets:
		s.on = false
	if n != null:
		_light(n)

func _light(n: Node) -> void:
	var box := _box(n)
	var list: Array = []
	if n.has_meta(META):
		var v: Variant = n.get_meta(META)
		for g: Variant in (v if v is Array else [v]):
			if is_instance_valid(g):
				list.append_array(_meshes(g))
		if list.is_empty():
			return
	elif not box.is_empty():
		list = _find(n, box)
	var s := {"mat": ShaderMaterial.new(), "nodes": [], "k": 0.0, "on": true}
	var mat: ShaderMaterial = s.mat
	mat.shader = _mesh_shader
	s.nodes.append_array(copies(list, mat))
	if list.is_empty() and not box.is_empty():
		mat.shader = _soft_shader
		var haze := _haze(box[1])
		_skin(n, haze, mat, 1)
		s.nodes.append(haze)
		(s.nodes[0] as Node3D).global_transform = box[0]
	_sets.append(s)

# The copy of each mesh, wearing mat, as its child (also to_clear.gd).
static func copies(list: Array, mat: Material) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for mi: MeshInstance3D in list:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mi.mesh
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var copy := MultiMeshInstance3D.new()
		copy.multimesh = mm
		_skin(mi, copy, mat, mi.layers)
		out.append(copy)
	return out

static func _skin(parent: Node, g: GeometryInstance3D, mat: Material, layers: int) -> void:
	g.material_override = mat
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.layers = layers
	g.set_meta(SKIN, true)
	parent.add_child(g)

# A person-shaped area gets a capsule, anything else a ball-ish box filler (an ellipsoid).
func _haze(size: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var xf := Transform3D.IDENTITY
	if _person_sized(size):
		var c := CapsuleMesh.new()
		c.radius = minf(size.x, size.z) * 0.38
		c.height = size.y
		mm.mesh = c
	else:
		var b := SphereMesh.new()
		b.radius = 0.5
		b.height = 1.0
		mm.mesh = b
		xf = Transform3D(Basis.from_scale(size), Vector3.ZERO)
	mm.instance_count = 1
	mm.set_instance_transform(0, xf)
	var g := MultiMeshInstance3D.new()
	g.multimesh = mm
	return g

func _person_sized(size: Vector3) -> bool:
	return size.y >= 0.9 and maxf(size.x, size.z) < 1.0

# [world transform, size] of n's click box, [] without one.
func _box(n: Node) -> Array:
	for c: Node in n.get_children():
		var cs := c as CollisionShape3D
		if cs != null and cs.shape is BoxShape3D:
			return [cs.global_transform, (cs.shape as BoxShape3D).size]
	return []

# The meshes meant by the click box of n.
func _find(n: Node, box: Array) -> Array:
	var root: Node = n.get_parent()
	if not n is Area3D:   # a wall switch: the plate is its sibling
		return _inside(root, box)
	if root.is_in_group("characters"):
		return _meshes(root)
	if root.get("leaf") is Node3D and root.get("blocker") != null:   # the spot beside the lock: the whole leaf
		return _meshes(root.get("leaf"))
	if root.get("_sashes") is Array:   # a window
		var out: Array = []
		for sash: Array in root.get("_sashes"):
			out.append_array(_meshes(sash[0]))
		return out
	var list := _inside(root, box)
	if not list.is_empty() or not root.find_children("*", "MeshInstance3D", true, false).is_empty() or root is MeshInstance3D:
		return list
	if root.get_parent().is_in_group("furniture"):   # the key's holder
		return _inside(root.get_parent(), box)
	if not _person_sized(box[1]):   # a bare marker in front of a piece of furniture
		var at: Vector3 = (box[0] as Transform3D).origin
		for f: Node3D in get_tree().get_nodes_in_group("furniture"):
			if f.global_position.distance_to(at) < 2.5:
				list.append_array(_inside(f, box))
	return list

# Visible solid meshes under root (itself included).
func _meshes(root: Node) -> Array:
	var all: Array = root.find_children("*", "MeshInstance3D", true, false)
	if root is MeshInstance3D:
		all.append(root)
	return all.filter(func(mi: MeshInstance3D) -> bool:
		if mi.mesh == null or not mi.is_visible_in_tree():
			return false
		var m := mi.material_override as StandardMaterial3D   # panes, shadows, halos
		return m == null or m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED)

# Those of them that lie (mostly) inside the click box.
func _inside(root: Node, box: Array) -> Array:
	var inv: Transform3D = (box[0] as Transform3D).affine_inverse()
	var size: Vector3 = box[1]
	var room := AABB(-size * 0.5, size).grow(0.06)
	return _meshes(root).filter(func(mi: MeshInstance3D) -> bool:
		var b: AABB = (inv * mi.global_transform * mi.get_aabb()).grow(0.005)
		return room.intersection(b).get_volume() >= 0.7 * b.get_volume())

func _free(s: Dictionary) -> void:
	for n: Variant in s.nodes:
		if is_instance_valid(n):
			(n as Node).get_parent().remove_child(n)
			(n as Node).queue_free()
	s.nodes.clear()

func _exit_tree() -> void:
	for s: Dictionary in _sets:
		_free(s)
	_sets.clear()
