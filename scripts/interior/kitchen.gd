# Kitchen shell (pictures/Kitchen.PNG): small white floor tiles with grey joints, tiled skirting and splashback, the
# ceiling beam in front of the window with warm light behind it. Units are catalogue items (props/kitchen.gd).
extends RefCounted

const Merge = preload("res://scripts/merge.gd")
const L = preload("res://scripts/house_layout.gd")
const Tiles = preload("res://scripts/interior/bathroom.gd")

const KEY := "lights_0_Kitchen"

static func build(h) -> void:
	var r: Array = L.room(0, "Kitchen")
	if not h.shows(0) or r.is_empty():
		return
	var tile: String = h.tint("tile_white", Color(0.98, 0.98, 0.95))
	var mat := "kitchen_tile"
	h.mats[mat] = h.mats[tile].duplicate()
	h.mats[mat].set_shader_parameter("density", 2.5)   # 10 cm tiles
	var y := L.base(0)
	_slab(h, Vector3(r[0], y - 0.005, r[1]), Vector3(r[2], y + 0.01, r[3]), mat)
	for sd in 4:
		Tiles.side(h, 0, r, sd, y, y + 0.1, mat, 0.014)
	var south: float = r[3] - 0.125   # inner face of the outside wall
	# splashback behind the worktops, 1 cm proud of the walls
	_slab(h, Vector3(r[0] - 0.01, y + 0.87, r[1] + 1.13), Vector3(r[0] + 0.012, y + 1.55, south + 0.01), mat)
	_slab(h, Vector3(r[2] - 0.012, y + 0.87, r[1] + 1.38), Vector3(r[2] + 0.01, y + 1.55, r[3] - 1.32), mat)
	# beam across the room, a little way from the window wall; a lit strip on its back throws warm light up that wall
	var top := y + L.wall_h(0)
	h._box(Vector3(r[0] - 0.02, top - 0.27, south - 0.52), Vector3(r[2] + 0.02, top + 0.01, south - 0.36), "plaster", false)
	h._box(Vector3(r[0] + 0.62, top - 0.262, south - 0.37), Vector3(r[2] - 0.62, top - 0.23, south - 0.31), "bulb", false)
	for f: float in [0.3, 0.7]:
		var lt := OmniLight3D.new()
		lt.position = Vector3(lerpf(r[0], r[2], f), top - 0.17, south - 0.2)
		lt.omni_range = 1.8
		lt.light_energy = 0.8
		lt.light_color = Color(1.0, 0.68, 0.3)
		lt.shadow_enabled = false
		lt.add_to_group(KEY)
		lt.add_to_group("house_lights")
		h.add_child(lt)

# Box cut into 40 cm cells (the affine warp smears small tiles on big triangles).
static func _slab(h, a: Vector3, b: Vector3, mat: String) -> void:
	var bm := BoxMesh.new()
	bm.size = b - a
	bm.subdivide_width = int(bm.size.x / 0.4)
	bm.subdivide_height = int(bm.size.y / 0.4)
	bm.subdivide_depth = int(bm.size.z / 0.4)
	h.add_mesh(Merge.of(bm), mat, Transform3D(Basis(), (a + b) * 0.5))
