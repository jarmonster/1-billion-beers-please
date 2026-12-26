# Builds the house + surroundings from house_layout.gd at startup.
extends Node3D

const Merge = preload("res://scripts/merge.gd")
const L = preload("res://scripts/house_layout.gd")
const Pace = preload("res://scripts/pace.gd")
const T = preload("res://scripts/psx_textures.gd")
const NB = preload("res://scripts/neighbourhood.gd")
const Garden = preload("res://scripts/garden/garden.gd")
static var SHADER: Shader = preload("res://shaders/psx.gdshader")
const DoorScript = preload("res://scripts/door.gd")
const WindowScript = preload("res://scripts/window.gd")
const GARAGE = preload("res://scripts/garage.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Bake = preload("res://scripts/interior/bake.gd")
const FACADE = preload("res://scripts/interior/facade.gd")
# Interior builders, one per area (each: static func build(h) using this node's helpers; skip levels where
# not h.shows(level)). furniture.gd places the catalogue items from data/furniture.json.
const INTERIOR := [preload("res://scripts/interior/living_room.gd"), preload("res://scripts/interior/bathroom.gd"),
	preload("res://scripts/interior/hallways.gd"), preload("res://scripts/interior/trim.gd"), preload("res://scripts/interior/kitchen.gd"), preload("res://scripts/interior/balcony.gd"), preload("res://scripts/interior/lights.gd"),
	preload("res://scripts/furniture.gd")]

const CELL := 1.0       # max mesh cell size: big triangles warp (affine) and wobble badly
const ROOF_T := 0.12    # roof thickness (slate surface down to the soffit)
const ROOF_IN := 0.04   # attic walls stop this far under the slate (hidden between slate and soffit)
const GABLE_IN := 0.05  # attic walls end inside the gable, between its slate and plaster layers
const TO_ROOF := 99.0   # segment height marker: "up into the roof"
const OV := 0.03        # lintels/sills overlap their neighbours (coplanar, same texture: seamless, no cracks)
const GP := 0.35        # gable ends stand this far proud of the wall face below (boxy overhang)
const GY := 5.78        # underside of that overhang (just below the top slab)
const GX := 0.155       # gable side cladding sits this far outside x = 0 / W (proud of the stucco)

var mats := {}
var body: StaticBody3D
var only_level := -1     # editor floor mode: build just this level (no roof); -1 = whole house
var outdoors := true     # ground, street, neighbourhood, garage
var furniture := {}      # furniture id -> placed node (filled by furniture.gd)
var solid := true        # false while the outdoors are built: everything outside the house is visual only
var bake_tex: ImageTexture      # baked room light + wall paint (interior/bake.gd); null in the editor's floor mode
var paint_tex: ImageTexture
var bake_rect := Vector4.ZERO
var _lit := {}           # shared prop material -> its copy with the baked light
var _halos := {}         # halo colour -> material
var _batch := {}         # batch key -> {"mat", "shadow", "chunks": [[verts, normals, indices], ...]} (add_mesh)
var _committed := false
var phase := ""
var no_trees := [Vector3(-11, 22.5, 4.5), Vector3(-7.5, 10, 2.5)]   # x, z, radius
var _in_facade := false
var groups := {}
func grp(t: String) -> Node3D:
	if not groups.has(t):
		groups[t] = Node3D.new()
		groups[t].name = "G_" + t
		add_child(groups[t])
	return groups[t]
func tag_of(c: Vector3) -> String:
	if phase != "": return phase
	if c.x > -2.1 and c.x < 18.9 and c.z > -2.3 and c.z < 15.9 and c.y > -0.15 or (c.y > 5.9 and c.x > -1.5 and c.x < 19.5 and c.z > -3.0 and c.z < 16.6):
		if c.x < 0.0 and c.z < 6.5 and c.y < 3.4: return "garage"
		return "L%d" % clampi(int(floor((c.y + 0.22) / 3.0)), 0, 2)
	if c.x > -6.3 and c.x < 0.0 and c.z > -5.0 and c.z < 6.6 and c.y > -0.2: return "garage"
	return "ground"
var built := false        # (pace.gd)

# True when level i is being built (interior modules check this).
func shows(i: int) -> bool:
	return only_level < 0 or only_level == i

func _ready() -> void:
	L.load_data()
	body = StaticBody3D.new()
	body.add_to_group("nav_src")   # static geometry the crowd navmesh is baked from (doors are separate bodies)
	add_child(body)
	for k in T.DENSITY:
		if Pace.due(): await Pace.rest(self)
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("tex", T.make(k))
		m.set_shader_parameter("density", T.DENSITY[k])
		m.set_shader_parameter("exact_depth", k != "leaves" and k != "bark")
		mats[k] = m
	var g := StandardMaterial3D.new()   # see-through window glass
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g.albedo_color = Color(0.65, 0.8, 0.9, 0.2)
	mats["glass"] = g
	mats["plaster"].set_shader_parameter("painted", 1.0)
	mats["stucco"].set_shader_parameter("painted", 1.0)
	mats["stucco"].set_shader_parameter("grime", 1.0)
	if outdoors:   # the editor's floor mode stays evenly lit (and quick to rebuild)
		await Bake.apply(self)
	if Pace.due(): await Pace.rest(self)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, -35, 0)
	moon.light_color = Color(0.68, 0.78, 1.0)
	moon.light_energy = 0.38
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS   # 2 shadow passes, not 4
	moon.directional_shadow_max_distance = 20.0
	add_child(moon)
	await _build_levels()
	if Pace.due(): await Pace.rest(self)
	_build_stairs()
	if Pace.due(): await Pace.rest(self)
	_build_balconies()
	if Pace.due(): await Pace.rest(self)
	if shows(0):
		_build_cellar()
	if shows(0):
		_build_canopy()
	if only_level < 0:
		phase = "roof"; _build_roof(); phase = ""
	if Pace.due(): await Pace.rest(self)
	if outdoors:
		await _build_outdoors()
		_bounds()
	for part in INTERIOR:
		if Pace.due(): await Pace.rest(self)
		await part.build(self)   # (only furniture.gd ever takes more than one frame)
	if Pace.due(): await Pace.rest(self)
	await _commit()
	if bake_tex != null:
		if Pace.due(): await Pace.rest(self)
		await _light_furniture()
	_sort()
	built = true

# the trees of no_trees stand between the camera and the house (the garden grows them together, so they are cut out here)
func _fell(mi: MeshInstance3D) -> void:
	var out := ArrayMesh.new()
	for s in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for i in range(0, idx.size(), 3):
			var cc := (v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0
			if not no_trees.any(func(g: Vector3) -> bool: return Vector2(cc.x - g.x, cc.z - g.y).length() < g.z):
				keep.append_array([idx[i], idx[i + 1], idx[i + 2]])
		a[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.surface_set_material(s, mi.mesh.surface_get_material(s))
	mi.mesh = out

# everything that is a node of its own goes to its floor, too
func _sort() -> void:
	for n: Node in get_children():
		if not n is Node3D or n is StaticBody3D or n is DirectionalLight3D or n in groups.values(): continue
		if n.name.begins_with("Garden_"):   # hedges, trees and grass stand there from the start
			if n.name.begins_with("Garden_trees_"): _fell(n as MeshInstance3D)
			n.reparent(grp("ground"))
			continue
		if n.get_child_count() == 0 and not n is VisualInstance3D: continue
		var p: Vector3 = (n as Node3D).position
		if p == Vector3.ZERO:
			var bs: Array = n.find_children("*", "VisualInstance3D", true, false)
			if not bs.is_empty(): p = (bs[0] as Node3D).global_position
		n.reparent(grp(tag_of(p)))

# Gives a psx material the baked light. Tinted copies (tint, decal_mat) made afterwards inherit it.
func light_up(m: Material) -> void:
	if m is ShaderMaterial and (m as ShaderMaterial).shader in [SHADER, Garden.Plants.SHADER]:
		m.set_shader_parameter("baked", 1.0)
		m.set_shader_parameter("bake", bake_tex)
		m.set_shader_parameter("paint", paint_tex)
		m.set_shader_parameter("bake_rect", bake_rect)
		m.set_shader_parameter("floors", Vector3(L.base(0), L.base(1), L.base(2)))

# Placed furniture shares its materials with minigame sets and thumbnails, so it gets lit copies. The living room keeps
# its originals: party_room.gd lights it live.
func _light_furniture() -> void:
	for id: int in furniture:
		if Pace.due(): await Pace.rest(self)
		var n: Node3D = furniture[id]
		if Catalog.items().get(n.get_meta("type", ""), {}).get("category", "") in ["decor", "posters"]:   # small and flat: cheap to draw
			for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				g.visibility_range_end = 14.0
		if Rooms.room_at(n.position + Vector3(0, 0.1, 0)) == "2:Living room":
			continue
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var m := mi.material_override
			if m is ShaderMaterial and (m as ShaderMaterial).shader == SHADER:
				if not _lit.has(m):
					var c := ShaderMaterial.new()   # not duplicate(): that loses the Vector3 tint
					c.shader = SHADER
					for k: String in ["tex", "tint", "density", "exact_depth", "decal", "affine_amount"]:
						var v: Variant = (m as ShaderMaterial).get_shader_parameter(k)
						if v != null:
							c.set_shader_parameter(k, v)
					light_up(c)
					_lit[m] = c
				mi.material_override = _lit[m]

func unshaded(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

# Material showing T.decal(name) once over a centred mesh of `size` metres (cached).
func decal_mat(name: String, size: Vector2) -> ShaderMaterial:
	var key := "decal:%s%s" % [name, size]
	if not mats.has(key):
		var m: ShaderMaterial = mats["door"].duplicate()
		m.set_shader_parameter("tex", T.decal(name))
		m.set_shader_parameter("decal", size)
		mats[key] = m
	return mats[key]

# Additive glow sprite round a lamp, `size` metres wide (era-typical stand-in for bloom). Child of `parent` or of the house.
func halo(at: Vector3, size: float, c: Color, parent: Node3D = null) -> void:
	if not _halos.has(c):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.billboard_keep_scale = true
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.disable_fog = true
		m.albedo_texture = T.decal("glow")
		m.albedo_color = c
		_halos[c] = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _halos[c]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 45.0
	if parent != null:
		parent.add_child(mi)
		mi.global_position = at
	else:
		mi.position = at
		add_child(mi)

# ---------- primitives ----------

# Material key for `kind` multiplied by colour `c` (cached), usable wherever a material name is.
func tint(kind: String, c: Color) -> String:
	var key := kind + "#" + str(c)   # str, not to_html: tints may exceed 1.0
	if not mats.has(key):
		var m: ShaderMaterial = mats[kind].duplicate()
		m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		mats[key] = m
	return key

func _box(a: Vector3, b: Vector3, mat: String, collide := true) -> void:
	var size := (b - a).abs()
	var c := (a + b) * 0.5
	var bm := BoxMesh.new()
	bm.size = size
	bm.subdivide_width = int(size.x / 1.2)   # extra verts for PS1 wobble / less affine smear
	bm.subdivide_height = int(size.y / 1.2)
	bm.subdivide_depth = int(size.z / 1.2)
	add_mesh(Merge.of(bm), mat, Transform3D(Basis(), c))
	if collide and solid:
		_collider(a, b)

func _collider(a: Vector3, b: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = (b - a).abs()
	cs.shape = sh
	cs.position = (a + b) * 0.5
	body.add_child(cs)

# Triangle mesh from a flat triangle list. Double-sided, or single-sided facing away from
# `inside` (a point inside a convex solid) when given.
func _tri_mesh(tris: PackedVector3Array, mat: String, collide: bool, inside: Variant = null) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var both := [[tris[i], tris[i + 1], tris[i + 2]], [tris[i], tris[i + 2], tris[i + 1]]]
		for t in both:
			var n: Vector3 = (t[2] - t[0]).cross(t[1] - t[0])
			if inside != null and n.dot((t[0] + t[1] + t[2]) / 3.0 - inside) < 0.0:
				continue
			n = n.normalized()
			for v: Vector3 in t:
				vs.append(v)
				ns.append(n)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	add_mesh(arr, mat)
	if collide and solid:
		var sh := ConcavePolygonShape3D.new()
		sh.set_faces(tris)
		sh.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = sh
		body.add_child(cs)

func _quad(arr: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	arr.append_array([a, b, c, a, c, d])

# Static geometry is batched: everything added with the same material (and shadow mode) becomes ONE
# MeshInstance3D in _commit() at the end of _ready, so the house is a few dozen draw calls instead of ~1300.
# The psx shader textures in world space, so only positions and normals are kept. `arrays` is a Mesh arrays
# list (PrimitiveMesh.get_mesh_arrays() or hand-built; no index = plain triangle list), placed by `xf`.
# Transparent materials and anything added after _commit get their own node.
func add_mesh(arrays: Array, mat: String, xf := Transform3D.IDENTITY, shadow := true) -> void:
	var src: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var v: PackedVector3Array = xf * src
	var nb := xf.basis.inverse().transposed()
	var n: PackedVector3Array = Transform3D(nb, Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	if not xf.basis.orthonormalized().is_equal_approx(xf.basis):   # scaled: renormalise
		for i in n.size():
			n[i] = n[i].normalized()
	var idx := PackedInt32Array(arrays[Mesh.ARRAY_INDEX]) if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	var m: Material = mats[mat]
	if _committed or (m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
		_mesh_node(v, n, idx, m, shadow and not m is BaseMaterial3D)
		return
	var cc := Vector3.ZERO
	for q in v: cc += q / v.size()
	if mat.begins_with("leaves") or mat.begins_with("bark"):
		for g: Vector3 in no_trees:
			if Vector2(cc.x - g.x, cc.z - g.y).length() < g.z: return
	var tg := tag_of(cc)
	if mat == "brick" or (phase == "" and cc.y > 12.5): tg = "chimney"
	elif cc.y > 5.7 and _in_facade: tg = "roof"
	var key := tg + "|" + (mat if shadow else mat + "|noshadow")
	if not _batch.has(key):
		_batch[key] = {"mat": mat, "shadow": shadow, "chunks": [], "tag": tg}
	_batch[key].chunks.append([v, n, idx])

func _mesh_node(v: PackedVector3Array, n: PackedVector3Array, idx: PackedInt32Array, m: Material, shadow: bool, tg := "") -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = m
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if tg == "":
		tg = tag_of(am.get_aabb().get_center())
	grp(tg).add_child(mi)

func _commit() -> void:
	for key: String in _batch:
		var b: Dictionary = _batch[key]
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var idx := PackedInt32Array()
		for c: Array in b.chunks:
			var base := v.size()
			v.append_array(c[0])
			n.append_array(c[1])
			for i: int in c[2]:
				idx.append(i + base)
		_mesh_node(v, n, idx, mats[b.mat], b.shadow, b.tag)
		if Pace.due(): await Pace.rest(self)
	_batch.clear()
	_committed = true

# The game area is the property: house, garage, driveway, front and back garden. The neighbourhood beyond the
# hedges and the street fence is visual only (built with solid = false); this closes the fence's driveway gap.
func _bounds() -> void:
	_collider(Vector3(-6.1, -0.3, 20.7), Vector3(0.3, 3.0, 20.79))

# True when (x, z) lies in a room of `lvl` (balconies count: they are rooms).
func _in_room(lvl: int, p: Vector3) -> bool:
	for r: Array in L.LEVELS[lvl].rooms.values():
		if p.x > r[0] and p.x < r[2] and p.z > r[1] and p.z < r[3]:
			return true
	return false

# ---------- house ----------

func _build_levels() -> void:
	for i in L.LEVELS.size():
		if not shows(i):
			continue
		var lv: Dictionary = L.LEVELS[i]
		var base := L.base(i)
		var pieces: Array = L.SLAB_PIECES.duplicate()
		if i == 0:   # the stairwell slab, open over the cellar shaft (north band, see _build_cellar)
			var sw: Array = L.STAIRWELL
			var mid_z: float = (sw[1] + sw[3]) * 0.5
			pieces.append([sw[0], mid_z - 0.03, sw[2], sw[3]])
			pieces.append([sw[0], sw[1], sw[0] + 0.14, mid_z])
		pieces.append(L.BALCONY)
		for r in pieces:
			var top := "tiles" if (r == L.BALCONY and i < 2) else "laminate"
			_box(Vector3(r[0], base - L.SLAB, r[1]), Vector3(r[2], base - 0.02, r[3]), "plaster")
			_box(Vector3(r[0], base - 0.02, r[1]), Vector3(r[2], base, r[3]), top)
		for s in lv.solids:
			if i < L.LEVELS.size() - 1:
				_box(Vector3(s[0], base, s[1]), Vector3(s[2], base + L.wall_h(i), s[3]), "plaster")
			else:   # under the roof: fill up to the slope, ends tucked inside the gables
				_attic_block(s[0], s[2], maxf(s[1], L.N + GABLE_IN), minf(s[3], L.D - GABLE_IN), base, "plaster")
		for w in lv.walls:
			_wall(w, i)
			if Pace.due(): await Pace.rest(self)

func _wall(w: Array, lvl: int) -> void:
	var base := L.base(lvl)
	var x1: float = w[0]
	var z1: float = w[1]
	var x2: float = w[2]
	var z2: float = w[3]
	var mat: String = w[4]
	var ext := mat == "stucco"
	var full: float = L.HEIGHTS[lvl]
	# interior walls run up through the ceiling slab (top hidden under the floor finish above) so no slab edge
	# shows where there is no ceiling (stair void); upper-floor walls start inside the slab below (drop)
	var h: float = minf(w[6], full) if w.size() > 6 else (full - 0.01 if ext else full - 0.03)
	var th := 0.25 if ext else 0.12
	var along_x := absf(z2 - z1) < 0.001
	var length := (x2 - x1) if along_x else (z2 - z1)
	var attic := lvl == L.LEVELS.size() - 1
	if attic:   # top floor: full walls run up into the sloped roof; railings stay under it
		var xa := minf(x1, x2) - (0.0 if along_x else th * 0.5)
		var xb := maxf(x1, x2) + (0.0 if along_x else th * 0.5)
		h = minf(h, _under_roof(xa, xb, base)) if w.size() > 6 else TO_ROOF
	var e := th * 0.5 if ext else 0.0   # stucco runs past its ends so corners close
	var drop := 0.01 if ext else (0.05 if lvl > 0 else 0.0)   # and tucks under the wall below (no seam line)
	var t_end := length + e
	var t_start := -e
	if attic and not along_x:   # end inside the gables (between their slate and plaster layers)
		t_start = maxf(t_start, L.N + GABLE_IN - z1)
		t_end = minf(t_end, L.D - GABLE_IN - z1)
	var ops: Array = w[5].duplicate()
	ops.sort_custom(func(a, b): return a[0] < b[0])
	var segs := []   # [t0, t1, y0, y1, material]
	var cur := t_start
	for o in ops:
		var t0: float = o[0] - o[1] * 0.5
		var t1: float = o[0] + o[1] * 0.5
		var r: Array = L.OPEN[o[2]]
		if o[2] == "door" or o[2] == "glass_door":
			_door(along_x, x1, z1, t0, t1, base, r[1], th, o[2] == "glass_door")
		segs.append([cur, t0, 0.0, h, mat])
		if r[0] > 0.0:
			segs.append([t0 - OV, t1 + OV, 0.0, r[0], mat])
		if r[1] < h:
			segs.append([t0 - OV, t1 + OV, r[1], h, mat])
		if String(o[2]).ends_with("window"):
			if solid and WindowScript.usable(WindowScript.inside_of(lvl, w, o)[1]):   # it opens
				var win := WindowScript.new()
				add_child(win)
				win.setup(self, lvl, w, o)
			else:
				var fixed_key: String = "glass"
				if WindowScript.inside_of(lvl, w, o)[1] == "1:Bathroom":   # frosted glass, fixed
					fixed_key = tint("frosted", Color(0.75, 0.9, 1.0))
				segs.append([t0, t1, r[0], r[1], fixed_key])
		cur = t1
	segs.append([cur, t_end, 0.0, h, mat])
	for s in segs:
		if s[1] - s[0] < 0.001 or s[3] - s[2] < 0.001:
			continue
		var tk := th if s[4] == mat else 0.04   # panes (clear or frosted) are thin, so the frame shows
		var y0: float = base + s[2] - (drop if s[2] == 0.0 else 0.0)
		var a := Vector3(x1 + s[0], y0, z1 - tk * 0.5) if along_x else Vector3(x1 - tk * 0.5, y0, z1 + s[0])
		var b := Vector3(x1 + s[1], base + s[3], z1 + tk * 0.5) if along_x else Vector3(x1 + tk * 0.5, base + s[3], z1 + s[1])
		if s[3] == TO_ROOF:
			_attic_block(a.x, b.x, a.z, b.z, y0, s[4])
		else:
			_box(a, b, s[4])

# Framed, hinged door filling a door opening; hinge at the opening's start (t0). Glass doors get a
# dark frame + see-through pane; wide ones (> 1.6 m) become a pair hinged at both ends.
func _door(along_x: bool, x1: float, z1: float, t0: float, t1: float, base: float, h: float, th: float, glass := false) -> void:
	var leaves := [[t0, t1, 0.0]]
	if glass and t1 - t0 > 1.6:
		var tm := (t0 + t1) * 0.5
		leaves = [[t0, tm, 0.0], [t1, tm, PI]]   # second leaf: origin at t1, local +x runs back toward the middle
	# room keys either side (0.6 m off the opening centre): locked room => shut door + navmesh blocker; bathroom => bath_key
	var tc := (t0 + t1) * 0.5
	var c := Vector3(x1 + tc, base + 0.5, z1) if along_x else Vector3(x1, base + 0.5, z1 + tc)
	var nrm := Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var ka := Rooms.room_at(c + nrm * 0.6)
	var kb := Rooms.room_at(c - nrm * 0.6)
	var locked := Rooms.is_locked(ka) or Rooms.is_locked(kb)
	var bath := ka if Rooms.is_bathroom(ka) else (kb if Rooms.is_bathroom(kb) else "")
	var blk: StaticBody3D = null
	if locked:
		blk = StaticBody3D.new()
		var bs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		var ow := absf(t1 - t0)
		bx.size = Vector3(ow, h, th) if along_x else Vector3(th, h, ow)
		bs.shape = bx
		blk.add_child(bs)
		blk.position = Vector3(c.x, base + h * 0.5, c.z)
		blk.add_to_group("nav_src")
		add_child(blk)
	for lf in leaves:
		var d := DoorScript.new()
		d.locked = locked
		d.bath_key = bath
		if ka == "0:Kitchen" or kb == "0:Kitchen":   # the one locked room with a key
			d.blocker = blk
		var ow2 := absf(lf[1] - lf[0])
		var front := th > 0.2   # in an outside wall: house door
		var face: Material = null if glass else decal_mat("front_door" if front else "door_leaf", DoorScript.leaf_size(ow2, h))
		d.setup(ow2, h, th, mats["door"], mats["glass"] if glass else null, face)
		var t: float = lf[0]
		d.position = Vector3(x1 + t, base, z1) if along_x else Vector3(x1, base, z1 + t)
		d.rotation.y = (0.0 if along_x else -PI * 0.5) + lf[2]   # local +x runs along the wall
		add_child(d)

# Height available under the roof soffit over x range [xa, xb] (roof is peaked, so ends are lowest).
func _under_roof(xa: float, xb: float, base: float) -> float:
	return minf(_roof_y(xa), _roof_y(xb)) - 0.14 - base

# Solid block from y0 up into the roof (top follows the slope between soffit and slate, so it
# meets the sloped ceiling by intersection: no gaps). x in [xa,xb], z in [za,zb].
func _attic_block(xa: float, xb: float, za: float, zb: float, y0: float, mat: String) -> void:
	var poly := PackedVector2Array([Vector2(xa, y0), Vector2(xb, y0), Vector2(xb, _roof_y(xb) - ROOF_IN)])
	for i in range(L.ROOF.size() - 1, -1, -1):
		if L.ROOF[i][0] > xa and L.ROOF[i][0] < xb:
			poly.append(Vector2(L.ROOF[i][0], L.ROOF[i][1] - ROOF_IN))
	poly.append(Vector2(xa, _roof_y(xa) - ROOF_IN))
	var tris := PackedVector3Array()
	for z in [za, zb]:   # profile faces, cut on the grid
		for p in _grid_tris(poly):
			tris.append(Vector3(p.x, p.y, z))
	var mz := maxi(1, ceili((zb - za) / CELL))
	var pts := PackedVector3Array()
	var mid := Vector2.ZERO
	for i in poly.size():   # extruded sides, split where the profile faces have vertices
		var p: Vector2 = poly[i]
		var q: Vector2 = poly[(i + 1) % poly.size()]
		mid += p / poly.size()
		pts.append_array([Vector3(p.x, p.y, za), Vector3(p.x, p.y, zb)])
		var ts := [0.0, 1.0]
		for ax in 2:
			if absf(q[ax] - p[ax]) > 1e-6:
				for k in range(ceili(minf(p[ax], q[ax]) / CELL), floori(maxf(p[ax], q[ax]) / CELL) + 1):
					var t: float = (k * CELL - p[ax]) / (q[ax] - p[ax])
					if t > 1e-4 and t < 1.0 - 1e-4:
						ts.append(t)
		ts.sort()
		for j in ts.size() - 1:
			var u := p.lerp(q, ts[j])
			var v := p.lerp(q, ts[j + 1])
			for k in mz:
				var z0 := lerpf(za, zb, float(k) / mz)
				var z1 := lerpf(za, zb, float(k + 1) / mz)
				_quad(tris, Vector3(u.x, u.y, z0), Vector3(v.x, v.y, z0), Vector3(v.x, v.y, z1), Vector3(u.x, u.y, z1))
	_tri_mesh(tris, mat, false, Vector3(mid.x, mid.y, (za + zb) * 0.5))
	var sh := ConvexPolygonShape3D.new()
	sh.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = sh
	body.add_child(cs)

# Triangles of a 2D polygon, cut on a CELL grid (shared cut points: no T-junction cracks).
func _grid_tris(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	for gx in range(floori(r.position.x / CELL), ceili(r.end.x / CELL)):
		for gy in range(floori(r.position.y / CELL), ceili(r.end.y / CELL)):
			var c := PackedVector2Array([Vector2(gx, gy) * CELL, Vector2(gx + 1, gy) * CELL,
				Vector2(gx + 1, gy + 1) * CELL, Vector2(gx, gy + 1) * CELL])
			for piece in Geometry2D.intersect_polygons(poly, c):
				for i in Geometry2D.triangulate_polygon(piece):
					out.append(piece[i])
	return out

# Flat double-sided panel from a 2D polygon; to3 maps each 2D point into the world.
func _flat(poly: PackedVector2Array, to3: Callable, mat: String, collide := false) -> void:
	var tris := PackedVector3Array()
	for p in _grid_tris(poly):
		tris.append(to3.call(p))
	_tri_mesh(tris, mat, collide)

# Cellar stairs under the upper flight (ground floor, note 54): a flight going down westwards from the hallway
# edge into a closed dark shaft. The ground is left open here (_build_outdoors). An invisible blocker closes
# the entrance (a cupboard from data/furniture.json stands in front), so neither player nor guests get in.
const CELLAR_DEPTH := 2.2

func _cellar_rect() -> Array:   # x1, z1, x2, z2 of the hole
	var sw: Array = L.STAIRWELL
	return [sw[0] + 0.05, sw[1], sw[2] + 0.05, (sw[1] + sw[3]) * 0.5]

func _build_cellar() -> void:
	var sw: Array = L.STAIRWELL
	var x0: float = sw[0]
	var x1: float = sw[2]
	var z0: float = sw[1] + 0.07                       # shaft faces stand 1 cm proud of the walls above
	var z1: float = (sw[1] + sw[3]) * 0.5 - 0.07
	var y := -CELLAR_DEPTH
	var wall := tint("plaster", Color(0.45, 0.42, 0.4))
	_box(Vector3(x0 - 0.05, y - 0.3, z0 - 0.2), Vector3(x1 + 0.1, y, z1 + 0.2), tint("concrete", Color(0.4, 0.4, 0.4)))
	_box(Vector3(x0 - 0.05, y - 0.1, z0 - 0.2), Vector3(x0 + 0.15, 0.02, z1 + 0.2), wall)     # west end
	_box(Vector3(x1, y - 0.1, z0 - 0.2), Vector3(x1 + 0.1, -0.03, z1 + 0.2), wall)           # under the hallway slab
	_box(Vector3(x0, y - 0.1, z0 - 0.2), Vector3(x1 + 0.05, -0.01, z0), wall)
	_box(Vector3(x0, y - 0.1, z1), Vector3(x1 + 0.05, -0.01, z1 + 0.2), wall)
	_flight(Vector2(x0 + 1.2, y), Vector2(x1, 0.0), z0, z1, z1)
	# the wedge under the lower flight and landing: a wall on the divider line, from the floor up to their underside
	var mid_z: float = (sw[1] + sw[3]) * 0.5
	var land_x: float = x0 + (x1 - x0) * 0.27
	var half: float = L.HEIGHTS[0] * 0.5
	var poly := PackedVector2Array([Vector2(x0, -0.01), Vector2(x1 - 0.1, -0.01), Vector2(land_x, half - 0.1), Vector2(x0, half - 0.1)])
	for z: float in [mid_z - 0.06, mid_z + 0.06]:
		_flat(poly, func(q: Vector2) -> Vector3: return Vector3(q.x, q.y, z), "plaster", true)
	# invisible blocker just behind the cupboard, floor to the flight above
	if solid:
		_collider(Vector3(x1 - 0.06, 0.0, sw[1]), Vector3(x1, L.wall_h(0), mid_z))

# U-stairs: south band climbs west to a landing, north band climbs east to the next floor.
func _build_stairs() -> void:
	var sw: Array = L.STAIRWELL
	var mid_z: float = (sw[1] + sw[3]) * 0.5
	var land_x: float = sw[0] + (sw[2] - sw[0]) * 0.27
	for lvl in L.LEVELS.size() - 1:
		if not shows(lvl):
			continue
		var base := L.base(lvl)
		var half: float = L.HEIGHTS[lvl] * 0.5
		_flight(Vector2(sw[2], base), Vector2(land_x, base + half), mid_z, sw[3], mid_z)
		# landing: laminate top (collides), plaster soffit underneath
		_box(Vector3(sw[0], base + half - 0.2, sw[1]), Vector3(land_x, base + half, sw[3]), "laminate")
		_box(Vector3(sw[0] + 0.02, base + half - 0.35, sw[1] + 0.02), Vector3(land_x - 0.02, base + half - 0.05, sw[3] - 0.02), "plaster")
		_flight(Vector2(land_x, base + half), Vector2(sw[2], L.base(lvl + 1)), sw[1], mid_z, mid_z)
		if lvl + 2 == L.LEVELS.size():   # top floor: black railing along the open ledge of the stair void (x = sw[2])
			_ledge_rail(sw[2] - 0.04, mid_z + 0.06, sw[3] - 0.06, L.base(lvl + 1))

# Black railing (same style as the flights) along x = rx from z0 to z1 at floor height y.
func _ledge_rail(rx: float, z0: float, z1: float, y: float) -> void:
	var dark := tint("metal", Color(0.1, 0.1, 0.12))
	var rb := BoxMesh.new()
	rb.size = Vector3(0.07, 0.05, z1 - z0 + 0.1)
	rb.subdivide_depth = int(rb.size.z / 1.2)
	add_mesh(Merge.of(rb), tint("beam", Color(0.8, 0.7, 0.62)), Transform3D(Basis.IDENTITY, Vector3(rx, y + 0.92, (z0 + z1) * 0.5)))
	var nb := ceili((z1 - z0) / 0.4)
	for i in nb + 1:
		var z := z0 + (z1 - z0) * float(i) / nb
		if i == 0 or i == nb:
			_box(Vector3(rx - 0.045, y - 0.1, z - 0.045), Vector3(rx + 0.045, y + 1.0, z + 0.045), dark)
		else:
			_box(Vector3(rx - 0.02, y - 0.1, z - 0.02), Vector3(rx + 0.02, y + 0.92, z + 0.02), dark, false)
	if solid:
		_collider(Vector3(rx - 0.04, y, z0), Vector3(rx + 0.04, y + 1.4, z1))

# One flight p0 -> p1 (x, y) between z0 < z1: laminate steps, plaster soffit + stringers, and a black
# railing on the side that touches z = rail_z (the divider between the two flights).
func _flight(p0: Vector2, p1: Vector2, z0: float, z1: float, rail_z: float) -> void:
	var d := p1 - p0
	var n := Vector2(-d.y, d.x).normalized()
	if n.y < 0.0:
		n = -n
	var mid := (p0 + p1) * 0.5 - n * 0.08
	var xf := Transform3D(Basis(Vector3(0, 0, 1), atan2(d.y, d.x)), Vector3(mid.x, mid.y, (z0 + z1) * 0.5))
	var steps := 8
	var riser := tint("door", Color(0.8, 0.8, 0.8))
	var tread := tint("oak", Color(1.25, 1.2, 1.1))
	var rail_wood := tint("beam", Color(0.8, 0.7, 0.62))
	# invisible ramp collision
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(d.length(), 0.16, z1 - z0)
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)
	# visual steps (inset in z so the stringers' faces are not coplanar with theirs)
	for k in steps:
		var xa := p0.x + d.x * k / steps
		var xb := p0.x + d.x * (k + 1) / steps
		var top := p0.y + d.y * (k + 0.75) / steps
		_box(Vector3(minf(xa, xb), top - 0.25, z0 + 0.04), Vector3(maxf(xa, xb), top - 0.02, z1 - 0.04), riser, false)
		var nose := xa - signf(d.x) * 0.035   # tread with an overhanging edge
		_box(Vector3(minf(nose, xb), top - 0.045, z0 + 0.03), Vector3(maxf(nose, xb), top, z1 - 0.03), tread, false)
	# plaster soffit (slanted, below the steps) and side stringers, cut into ~1 m cells
	var nx := ceili(absf(d.x) / CELL)
	var nz := ceili((z1 - z0) / CELL)
	for i in nx:
		var xa := p0.x + d.x * i / nx
		var xb := p0.x + d.x * (i + 1) / nx
		var ya := p0.y + d.y * i / nx
		var yb := p0.y + d.y * (i + 1) / nx
		for j in nz:
			_slab(xa, xb, ya - 0.38, yb - 0.38, ya - 0.32, yb - 0.32, z0 + 0.03 + (z1 - z0 - 0.06) * j / nz, z0 + 0.03 + (z1 - z0 - 0.06) * (j + 1) / nz, true)
		_slab(xa, xb, ya - 0.4, yb - 0.4, ya + 0.17, yb + 0.17, z0, z0 + 0.08, false, riser)
		_slab(xa, xb, ya - 0.4, yb - 0.4, ya + 0.17, yb + 0.17, z1 - 0.08, z1, false, riser)
	# black railing on the divider side
	var zc := z0 + 0.04 if absf(z0 - rail_z) < 0.01 else z1 - 0.04
	var dark := tint("metal", Color(0.1, 0.1, 0.12))
	var ang := atan2(d.y, d.x)
	var hm := (p0 + p1) * 0.5
	var rb := BoxMesh.new()
	rb.size = Vector3(d.length() + 0.1, 0.05, 0.07)
	rb.subdivide_width = int(rb.size.x / 1.2)
	add_mesh(Merge.of(rb), rail_wood, Transform3D(Basis(Vector3(0, 0, 1), ang), Vector3(hm.x, hm.y + 0.92, zc)))
	var nb := ceili(absf(d.x) / 0.4)
	for i in nb + 1:
		var t := float(i) / nb
		var x := p0.x + d.x * t
		var y := p0.y + d.y * t
		if i == 0 or i == nb:
			_box(Vector3(x - 0.045, y - 0.2, zc - 0.045), Vector3(x + 0.045, y + 1.0, zc + 0.045), dark)   # newel
		else:
			_box(Vector3(x - 0.02, y - 0.1, zc - 0.02), Vector3(x + 0.02, y + 0.92, zc + 0.02), dark, false)
	if solid:   # slanted wall of collision so nobody falls between the flights
		var pts := PackedVector3Array()
		for z: float in [zc - 0.04, zc + 0.04]:
			for q: Vector2 in [p0, p1]:
				pts.append(Vector3(q.x, q.y - 0.1, z))
				pts.append(Vector3(q.x, q.y + 1.5, z))   # higher than the rail: no jumping onto it
		var rs := ConvexPolygonShape3D.new()
		rs.points = pts
		var rc := CollisionShape3D.new()
		rc.shape = rs
		body.add_child(rc)

# Closed plaster prism between two x stations: bottom edge ya..yb, top edge ta..tb, z from za to zb.
func _slab(xa: float, xb: float, ba: float, bb: float, ta: float, tb: float, za: float, zb: float, collide := false, mat := "plaster") -> void:
	var b00 := Vector3(xa, ba, za)
	var b01 := Vector3(xa, ba, zb)
	var b10 := Vector3(xb, bb, za)
	var b11 := Vector3(xb, bb, zb)
	var t00 := Vector3(xa, ta, za)
	var t01 := Vector3(xa, ta, zb)
	var t10 := Vector3(xb, tb, za)
	var t11 := Vector3(xb, tb, zb)
	var tris := PackedVector3Array()
	_quad(tris, b00, b10, b11, b01)
	_quad(tris, t00, t01, t11, t10)
	_quad(tris, b00, t00, t10, b10)
	_quad(tris, b01, b11, t11, t01)
	_quad(tris, b00, b01, t01, t00)
	_quad(tris, b10, t10, t11, b11)
	_tri_mesh(tris, mat, collide)

# Flat entrance canopy (photo: pictures/outside_view.jpg) on the west wall under the 1st-floor bathroom:
# covers the front door and reaches ~1.35 m out over the driveway. Dark underside, white fascia
# wrapping the three free edges; inner end buried in the wall (no visible seam).
func _build_canopy() -> void:
	var x0 := L.X0 - 0.1
	var xo := L.X0 - 1.8           # outer edge
	var za := 9.35
	var zb := 12.9
	var y0 := 2.6
	_box(Vector3(xo + 0.05, y0 - 0.04, za + 0.05), Vector3(x0, y0 + 0.24, zb - 0.05), "soffit")
	_box(Vector3(xo, y0 - 0.08, za), Vector3(xo + 0.1, y0 + 0.28, zb), "plaster", false)
	for z: float in [za, zb - 0.1]:
		_box(Vector3(xo, y0 - 0.08, z), Vector3(x0, y0 + 0.28, z + 0.1), "plaster", false)

func _build_balconies() -> void:
	var b: Array = L.BALCONY
	for lvl in 2:
		if not shows(lvl):
			continue
		var y := L.base(lvl)
		# wood plank railing in a dark metal frame, along the two open sides
		_box(Vector3(b[0], y, b[1] - 0.03), Vector3(b[2], y + 1.0, b[1] + 0.03), "wood")
		_box(Vector3(b[0], y + 1.0, b[1] - 0.05), Vector3(b[2], y + 1.06, b[1] + 0.05), "metal")
		_box(Vector3(b[2] - 0.03, y, b[1]), Vector3(b[2] + 0.03, y + 1.0, b[3]), "wood")
		_box(Vector3(b[2] - 0.05, y + 1.0, b[1]), Vector3(b[2] + 0.05, y + 1.06, b[3]), "metal")

func _roof_y(x: float) -> float:
	var p: Array = L.ROOF
	for i in p.size() - 1:
		if x >= p[i][0] and x <= p[i + 1][0]:
			return lerpf(p[i][1], p[i + 1][1], (x - p[i][0]) / (p[i + 1][0] - p[i][0]))
	return p[0][1]

func _build_roof() -> void:
	var p: Array = L.ROOF
	var zf := 0.125 + GP           # gable faces stand this far outside z = 0 / D
	var z0 := L.N - zf - 0.05      # roof ends just proud of the gable faces: closed, no shared plane
	var z1 := L.D + zf + 0.05
	var zs := _cuts(z0, z1, [L.N + 0.05, L.D - 0.05])
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()   # dark-wood soffit: eaves + hidden parts
	var ceiling := PackedVector3Array()    # inside the walls: white plaster attic ceiling
	var edge := PackedVector3Array()    # fascia closing the roof's cut edges
	for i in p.size() - 1:   # each slope cut into ~CELL quads (no giant warping triangles)
		var a := Vector2(p[i][0], p[i][1])
		var b := Vector2(p[i + 1][0], p[i + 1][1])
		var n := ceili(a.distance_to(b) / CELL)
		var ts := []
		for j in n + 1:
			ts.append(float(j) / n)
		for x: float in [L.X0 + 0.1, L.W - 0.1]:   # extra cuts where the ceiling meets the walls
			var t: float = (x - a.x) / (b.x - a.x)
			if t > 1e-4 and t < 1.0 - 1e-4:
				ts.append(t)
		ts.sort()
		for j in ts.size() - 1:
			var u := a.lerp(b, ts[j])
			var v := a.lerp(b, ts[j + 1])
			var mx := (u.x + v.x) * 0.5
			for k in zs.size() - 1:
				var za: float = zs[k]
				var zb: float = zs[k + 1]
				var mz := (za + zb) * 0.5
				var inside := mx > L.X0 + 0.1 and mx < L.W - 0.1 and mz > L.N + 0.05 and mz < L.D - 0.05
				_quad(outer, Vector3(u.x, u.y, za), Vector3(v.x, v.y, za), Vector3(v.x, v.y, zb), Vector3(u.x, u.y, zb))
				_quad(ceiling if inside else inner, Vector3(u.x, u.y - ROOF_T, za), Vector3(v.x, v.y - ROOF_T, za),
					Vector3(v.x, v.y - ROOF_T, zb), Vector3(u.x, u.y - ROOF_T, zb))
			for z in [z0, z1]:
				_quad(edge, Vector3(u.x, u.y, z), Vector3(v.x, v.y, z), Vector3(v.x, v.y - ROOF_T, z), Vector3(u.x, u.y - ROOF_T, z))
	for x in [p[0][0], p[p.size() - 1][0]]:
		for k in zs.size() - 1:
			var za: float = zs[k]
			var zb: float = zs[k + 1]
			var y: float = p[0][1]
			_quad(edge, Vector3(x, y, za), Vector3(x, y, zb), Vector3(x, y - ROOF_T, zb), Vector3(x, y - ROOF_T, za))
	_tri_mesh(outer, "slate", true)
	_tri_mesh(inner, "soffit", false)
	_tri_mesh(ceiling, "plaster", true)
	_tri_mesh(edge, "soffit", false)
	_gable(L.N - zf, L.N + 0.1, L.GABLE_WINDOWS[0])
	_gable(L.D + zf, L.D - 0.1, L.GABLE_WINDOWS[1])
	# Stucco band closing the gap between the top slab and the roof on the long sides: a solid as thick
	# as the walls below with outward faces only, so it shades exactly like them (no visible seam where
	# the lower walls end). Bottom overlaps the wall below, top pokes through the soffit, ends meet the
	# gable side cladding.
	var y0 := L.base(L.LEVELS.size() - 1) - 0.3
	for x: float in [L.X0, L.W]:
		_attic_block(x - 0.125, x + 0.125, L.N + 0.05, L.D - 0.05, y0, "stucco")

# Evenly spaced cut points from a to b (~CELL apart) plus the extra ones inside (a, b).
func _cuts(a: float, b: float, extra: Array) -> Array:
	var n := ceili((b - a) / CELL)
	var out := []
	for k in n + 1:
		out.append(lerpf(a, b, float(k) / n))
	for e in extra:
		if e > a + 1e-3 and e < b - 1e-3:
			out.append(e)
	out.sort()
	return out

# Gable outline spanning x in [-e, W+e], from y0 up to just under the slate (top tucked inside the roof slab).
func _gable_outline(e: float, y0: float) -> PackedVector2Array:
	var poly := PackedVector2Array([Vector2(L.X0 - e, y0), Vector2(L.W + e, y0), Vector2(L.W + e, _roof_y(L.W + e) - ROOF_IN)])
	for i in range(L.ROOF.size() - 1, -1, -1):
		if L.ROOF[i][0] > L.X0 - e and L.ROOF[i][0] < L.W + e:
			poly.append(Vector2(L.ROOF[i][0], L.ROOF[i][1] - ROOF_IN))
	poly.append(Vector2(L.X0 - e, _roof_y(L.X0 - e) - ROOF_IN))
	return poly

# Boxy slate-clad gable end standing GP proud of the wall below: slate front at zf, plaster inner
# face at zi, slate sides, dark-wood underside, and a framed window the size of the windows below,
# centred at x = cx. Each layer is split at cx so the window is a notch (clip can't make holes).
func _gable(zf: float, zi: float, cx: float) -> void:
	var s := signf(zi - zf)   # inward
	var base := L.base(L.LEVELS.size() - 1)
	var r: Array = L.OPEN["window"]
	var wx0 := cx - 0.9
	var wx1 := cx + 0.9
	var wy0: float = base + r[0]
	var wy1: float = base + r[1]
	var win := PackedVector2Array([Vector2(wx0, wy0), Vector2(wx1, wy0), Vector2(wx1, wy1), Vector2(wx0, wy1)])
	var halves := [PackedVector2Array([Vector2(L.X0 - 2, 0), Vector2(cx, 0), Vector2(cx, 20), Vector2(L.X0 - 2, 20)]),
		PackedVector2Array([Vector2(cx, 0), Vector2(L.W + 2, 0), Vector2(L.W + 2, 20), Vector2(cx, 20)])]
	for layer in [[zf, "slate", GX + 0.005, GY, true], [zi, "plaster", 0.125, base - 0.05, true]]:
		var z: float = layer[0]
		var outline := _gable_outline(layer[2], layer[3])
		for hr in halves:
			for half in Geometry2D.intersect_polygons(outline, hr):
				for poly in Geometry2D.clip_polygons(half, win):
					_flat(poly, func(q: Vector2) -> Vector3: return Vector3(q.x, q.y, z), layer[1], layer[4])
	# side cladding (from where the stucco band ends out to the face) and dark-wood underside
	var zw := zi - s * 0.05
	var gy := base + GY - 6.0
	for x: float in [L.X0 - GX, L.W + GX]:
		var yt := _roof_y(x) - ROOF_IN
		_flat(PackedVector2Array([Vector2(zw, gy), Vector2(zf, gy), Vector2(zf, yt), Vector2(zw, yt)]),
			func(q: Vector2) -> Vector3: return Vector3(x, q.y, q.x), "slate", true)
	_box(Vector3(L.X0 - GX + 0.005, gy, zi), Vector3(L.W + GX - 0.005, gy + 0.05, zf + s * 0.005), "soffit", false)
	# window: frame lines the whole reveal and stands proud of both faces; glass deep inside
	var fa := zf - s * 0.03
	var fb := zi + s * 0.02
	_box(Vector3(wx0 - 0.06, wy0 - 0.06, fa), Vector3(wx0, wy1 + 0.06, fb), "soffit", false)
	_box(Vector3(wx1, wy0 - 0.06, fa), Vector3(wx1 + 0.06, wy1 + 0.06, fb), "soffit", false)
	_box(Vector3(wx0 - 0.06, wy1, fa), Vector3(wx1 + 0.06, wy1 + 0.06, fb), "soffit", false)
	_box(Vector3(wx0 - 0.06, wy0 - 0.06, fa), Vector3(wx1 + 0.06, wy0, fb), "soffit", false)
	var zg := zi - s * 0.12
	var w := [L.X0, zg, L.W, zg]
	var o := [cx - L.X0, 1.8, "window"]
	var lvl := L.LEVELS.size() - 1
	if solid and WindowScript.usable(WindowScript.inside_of(lvl, w, o)[1]):
		var win_ := WindowScript.new()
		add_child(win_)
		win_.setup(self, lvl, w, o)
	else:
		_box(Vector3(wx0, wy0, zg - 0.02), Vector3(wx1, wy1, zg + 0.02), "glass")

# ---------- surroundings ----------

func _build_outdoors() -> void:
	var W := L.W
	var D := L.D
	var hole := _cellar_rect()
	_box(Vector3(-45, -0.3, -45), Vector3(hole[0], -0.02, 21), "grass")
	_box(Vector3(hole[2], -0.3, -45), Vector3(60, -0.02, 21), "grass")
	_box(Vector3(hole[0], -0.3, -45), Vector3(hole[2], -0.02, hole[1]), "grass")
	_box(Vector3(hole[0], -0.3, hole[3]), Vector3(hole[2], -0.02, 21), "grass")
	_box(Vector3(-5.8, -0.3, 5.0), Vector3(0.0, -0.01, 21), "paving")     # driveway, centred on the garage door (x = -2.9)
	_box(Vector3(-45, -0.3, 21), Vector3(60, -0.01, 24), "concrete")          # sidewalk
	_box(Vector3(-45, -0.4, 24), Vector3(60, -0.08, 36), "asphalt")           # street
	_box(Vector3(-45, -0.3, 36), Vector3(60, -0.01, 39), "concrete")
	_box(Vector3(-45, -0.3, 39), Vector3(60, -0.02, 67.5), "grass")
	if Pace.due(): await Pace.rest(self)
	GARAGE.build(self)   # at the back of the driveway, against the west wall
	# dark plinth around the house base (visual only), gap at the front door
	var x0 := L.X0
	_box(Vector3(x0 - 0.15, -0.02, 6.0), Vector3(x0 - 0.12, 0.35, 10.125), "plinth", false)   # garage before, gap: front door
	_box(Vector3(x0 - 0.15, -0.02, 11.625), Vector3(x0 - 0.12, 0.35, D), "plinth", false)
	_box(Vector3(x0 - 0.15, -0.02, D + 0.12), Vector3(W + 0.15, 0.35, D + 0.15), "plinth", false)
	_box(Vector3(W + 0.12, -0.02, L.BALCONY[3]), Vector3(W + 0.15, 0.35, D), "plinth", false)
	_box(Vector3(x0 - 0.15, -0.02, L.N - 0.15), Vector3(L.BALCONY[0], 0.35, L.N - 0.12), "plinth", false)
	# street fence (gap for the driveway)
	_box(Vector3(-45, -0.02, 20.7), Vector3(-6.1, 1.4, 20.79), "fence")
	_box(Vector3(0.3, -0.02, 20.7), Vector3(60, 1.4, 20.79), "fence")
	solid = false
	if Pace.due(): await Pace.rest(self)
	Garden.begin(self)
	_in_facade = true; FACADE.build(self); _in_facade = false
	# the bushes in the beds come down with the ground floor
	for k: String in Garden._shapes:
		var beds := MeshInstance3D.new()
		beds.name = "Beds_" + k
		beds.mesh = (Garden._shapes[k] as Garden.Shape).mesh(Garden.Plants.mats())
		grp("L0").add_child(beds)
	Garden._shapes.clear()
	if Pace.due(): await Pace.rest(self)
	solid = false   # neighbourhood: visual only, except its property hedges (see NB.build)
	await NB.build(self)
	solid = true
