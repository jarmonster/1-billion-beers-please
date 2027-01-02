# Unclog the toilet: a wheel turns faster and faster under a fixed pointer; hit with Space / LMB / E while the green arc is
# under it. 5 hits in a row win; each hit makes the green smaller, the wheel faster and flips its direction; a miss starts over.
# Behind: a bathroom set with the character plunging. The body is keyed (IDLE, HIT, MISS, WIN): one clip runs at a time, and a new
# clip starts from whatever pose the last one had reached (_play / _sample), so nothing jumps.
extends "res://scripts/minigames/minigame.gd"

const Prop = preload("res://scripts/props/prop.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Bath = preload("res://scripts/props/bathroom.gd")
const CharacterRig = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const L = preload("res://scripts/house_layout.gd")
const Tiles = preload("res://scripts/interior/bathroom.gd")
const Bake = preload("res://scripts/interior/bake.gd")
const Furniture = preload("res://scripts/furniture.gd")
const Sfx = preload("res://scripts/sfx.gd")
const HITS := 5
const SPEED0 := 2.4
const WIDTH0 := 1.0
const WC := Vector2(262, 138)   # wheel centre
const WR := 40.0
const BOWL := Vector3(0.0, 0.0, 0.11)   # centre of the basin
const LEVEL0 := 0.35     # water height, clogged; rises a little on a miss
const LEVEL_END := 0.335
const MURKY := Color(0.27, 0.2, 0.08)
const CLEAN := Color(0.42, 0.68, 0.78)
const CUP_H := 0.085     # rubber cup, lip to handle, at rest
const GRIP_R := 0.59     # right / left palm along the handle
const GRIP_L := 0.5
const STAND := 0.605      # the character's z, facing the bowl
const FEET := [Vector3(-0.2, 0.0, 0.54), Vector3(0.18, 0.0, 0.63)]   # left, right ankle on the floor (x, z)
const BLEND := 0.15      # a new clip takes over from the old pose in this time
const IMPACT_T := 0.26   # HIT: the cup reaches the bottom / lets go
const POP_T := 0.6
const WIN_POP_T := 0.8
const WIN_LEN := 2.4

# Pose channels. Body: hip height, pz / px pelvis forward / sideways, sp spine and np neck pitch, ny / nz neck yaw / roll, yaw whole
# body, fy / fz right foot lift and step. Plunger: hy foot of the handle, ly lip of the cup (closer = squashed, further = stretched),
# lean (top towards the player), bz slide in the bowl, spin, gr right grip. lo / ro: weight of a hand leaving the handle for lf / rf
# (model space); ca: the right hand carries the plunger instead of following it.
const IDLE := {"hip": 0.885, "pz": -0.05, "px": 0.0, "sp": 0.42, "np": 0.16, "ny": 0.0, "nz": 0.0, "yaw": 0.0, "fy": 0.0, "fz": 0.0,
	"hy": 0.41, "ly": 0.325, "lean": 0.14, "bz": 0.0, "spin": 0.0, "gr": GRIP_R, "lo": 0.0, "ro": 0.0, "ca": 0.0,
	"lf": Vector3(0.3, 1.2, 0.35), "rf": Vector3(-0.3, 1.2, 0.35)}
# Clips: channel -> [time, value, ease curve (see @GlobalScope.ease; default in-out)]; they start from IDLE. Hips lead, torso and arms
# follow, the head comes last.
const HIT := {
	"hip": [[0.11, 0.915, 0.5], [0.24, 0.82, 2.0], [0.4, 0.81], [0.6, 0.91], [0.95, 0.885]],
	"pz": [[0.1, -0.1, 0.5], [0.23, 0.02, 2.0], [0.38, 0.02], [0.58, -0.11], [0.95, -0.05]],
	"sp": [[0.13, 0.2, 0.5], [0.27, 0.74, 2.0], [0.42, 0.76], [0.65, 0.22], [1.0, 0.42]],
	"np": [[0.16, 0.3], [0.29, -0.14], [0.43, 0.08], [0.7, 0.3], [1.05, 0.16]],
	"hy": [[0.13, 0.5, 0.5], [0.27, 0.3, 2.0], [0.33, 0.312], [0.42, 0.3], [0.58, 0.43, 2.0], [0.65, 0.51, 0.5], [0.82, 0.4], [1.0, 0.41]],
	"ly": [[0.13, 0.41, 0.5], [0.25, 0.255, 2.0], [0.42, 0.255], [0.58, 0.29, 2.0], [0.64, 0.44, 0.5], [0.72, 0.41], [0.84, 0.31], [1.0, 0.325]],
	"lean": [[0.13, 0.2], [0.27, 0.06], [0.42, 0.06], [0.65, 0.2], [1.0, 0.14]],
}
const MISS := {   # the cup skids towards the player, they pitch forward over the bowl, stumble back and shake their head
	"hip": [[0.1, 0.91, 0.5], [0.26, 0.84, 2.0], [0.5, 0.92], [0.85, 0.9], [1.35, 0.885]],
	"pz": [[0.1, -0.08, 0.5], [0.26, 0.1, 2.0], [0.5, -0.15], [0.9, -0.08], [1.35, -0.05]],
	"sp": [[0.1, 0.3, 0.5], [0.28, 0.92, 2.0], [0.55, -0.04], [0.8, 0.1], [1.35, 0.42]],
	"np": [[0.1, 0.2], [0.24, -0.3], [0.38, 0.2], [0.62, -0.05], [0.85, 0.35], [1.35, 0.16]],
	"ny": [[0.75, 0.0], [0.88, 0.4], [1.02, -0.4], [1.16, 0.25], [1.32, 0.0]],
	"yaw": [[0.28, 0.0], [0.55, -0.16], [0.95, -0.1], [1.3, 0.0]],
	"fy": [[0.29, 0.0], [0.38, 0.08, 0.5], [0.47, 0.0, 2.0], [0.98, 0.0], [1.07, 0.05, 0.5], [1.17, 0.0, 2.0]],
	"fz": [[0.29, 0.0], [0.47, 0.17], [0.98, 0.17], [1.17, 0.0]],
	"hy": [[0.1, 0.45, 0.5], [0.26, 0.37, 2.0], [0.53, 0.63], [0.85, 0.6], [1.12, 0.42], [1.35, 0.41]],
	"ly": [[0.1, 0.365, 0.5], [0.26, 0.31, 2.0], [0.53, 0.54], [0.6, 0.525], [0.85, 0.515], [1.12, 0.33], [1.35, 0.325]],
	"lean": [[0.1, 0.1], [0.27, -0.45, 2.0], [0.55, 0.42], [0.85, 0.36], [1.12, 0.14]],
	"bz": [[0.1, 0.0], [0.26, 0.05, 2.0], [0.53, 0.04], [1.1, 0.0]],
	"ro": [[0.24, 0.0], [0.4, 1.0], [0.88, 1.0], [1.15, 0.0]],
	"rf": [[0.26, Vector3(-0.3, 1.1, 0.4)], [0.5, Vector3(-0.45, 1.66, -0.45)], [0.7, Vector3(-0.42, 1.15, -0.5)], [0.9, Vector3(-0.32, 1.15, 0.3)]],
}
const WIN := {   # heave, strain, the last pull, pop; look at the water going down, then the plunger goes up as a trophy
	"hip": [[0.13, 0.935, 0.5], [0.28, 0.805, 2.0], [0.5, 0.8], [0.78, 0.9, 2.0], [0.92, 0.86], [1.25, 0.93], [1.7, 0.93], [1.8, 0.905], [1.95, 0.93]],
	"pz": [[0.12, -0.11, 0.5], [0.27, 0.02, 2.0], [0.48, 0.01], [0.76, -0.14, 2.0], [0.92, -0.12], [1.25, 0.0]],
	"sp": [[0.15, 0.15, 0.5], [0.3, 0.8, 2.0], [0.52, 0.82], [0.82, 0.12, 2.0], [0.98, 0.16], [1.3, -0.1]],
	"np": [[0.18, 0.3], [0.33, -0.12], [0.52, 0.15], [0.86, 0.3], [1.1, 0.42], [1.45, -0.12], [1.75, -0.12], [1.87, 0.1], [2.0, -0.08]],
	"ny": [[1.1, 0.0], [1.5, -0.45]],
	"yaw": [[1.0, 0.0], [1.4, -0.5]],
	"hy": [[0.15, 0.52, 0.5], [0.3, 0.3, 2.0], [0.5, 0.295], [0.78, 0.45, 2.0], [0.85, 0.6, 0.5], [1.05, 0.68]],
	"ly": [[0.15, 0.43, 0.5], [0.28, 0.255, 2.0], [0.5, 0.255], [0.78, 0.3, 2.0], [0.84, 0.54, 0.5], [0.92, 0.51], [1.05, 0.595]],
	"lean": [[0.15, 0.22], [0.3, 0.05], [0.5, 0.05], [0.82, 0.22], [1.05, 0.14]],
	"ca": [[0.95, 0.0], [1.2, 1.0]],
	"rf": [[0.95, Vector3(-0.08, 1.2, 0.36)], [1.35, Vector3(-0.24, 1.42, 0.42)], [1.7, Vector3(-0.24, 1.42, 0.42)], [1.8, Vector3(-0.24, 1.35, 0.42)], [1.95, Vector3(-0.24, 1.44, 0.42)]],
	"spin": [[1.0, 0.0], [1.45, 2.65]],
	"gr": [[1.0, GRIP_R], [1.4, 0.26]],
	"lo": [[0.92, 0.0], [1.15, 1.0]],
	"lf": [[0.95, Vector3(0.12, 1.1, 0.36)], [1.4, Vector3(0.34, 1.5, 0.26)], [1.7, Vector3(0.34, 1.5, 0.26)], [1.8, Vector3(0.32, 1.25, 0.28)], [1.95, Vector3(0.34, 1.45, 0.26)]],
}

var _wheel: Control
var _msg: Label
var _info: Label
var _ang := 0.0          # wheel rotation
var _speed := SPEED0       # rad/s
var _green := 0.0        # green arc centre, wheel space
var _width := WIDTH0     # green arc width, rad
var _dir := 1.0           # wheel direction, flips on every hit
var _hits := 0
var _misses := 0
var _flash := 0.0
var _flash_col := Color.WHITE
var _over := false
var _late := -1.0        # >= 0: pressed, the hand follows in this many s (stress)
var _char: CharacterBody3D
var _plunger: Node3D     # origin at the foot of the handle, handle along +y
var _cup: Node3D         # origin where it meets the handle; scaled along it: squash and stretch
var _cam: Camera3D
var _cam_at := Vector3.ZERO
var _water: MeshInstance3D
var _water_mat: StandardMaterial3D
var _drop_mat: StandardMaterial3D
var _rings: Array[MeshInstance3D] = []
var _ring_t := [1.0, 1.0]
var _drops := []         # [node, velocity]
var _foam: Array[MeshInstance3D] = []
var _t := 0.0
var _clip := {}          # running clip, empty = idle
var _clip_t := 0.0
var _now := {}           # pose shown last frame
var _from := {}          # its difference to the start of the running clip, fades out over BLEND
var _blend_t := 1.0
var _level := LEVEL0
var _win_t := -1.0       # >= 0: time since the winning hit
var _kick := 0.0         # camera kick

func begin(c: Dictionary) -> void:
	super.begin(c)
	_build_set()
	_wheel = Control.new()
	_wheel.set_anchors_preset(PRESET_FULL_RECT)
	_wheel.mouse_filter = MOUSE_FILTER_IGNORE
	_wheel.draw.connect(_draw_wheel)
	add_child(_wheel)
	_msg = make_label("", Vector2(WC.x - 60, WC.y - 8), 8, 120)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info = make_label("", Vector2(0, 6), 8)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := Settings.pad("%s / CLICK / %s when green is under the arrow" % [Settings.key_name("jump").to_upper(), Settings.key_name("bag").to_upper()], "TAP the button when green is under the arrow")
	make_label(hint, Vector2(0, 226), 8 if hint.length() <= 58 else 6).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pick_green()
	_update_info()

# Lets interior/bathroom.gd's tile walls (world coordinates) be built under `root`.
class Shell:
	var root: Node3D
	var mats := {}
	func add_mesh(arrays: Array, mat: String, xf := Transform3D.IDENTITY) -> void:
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mats[mat]
		mi.transform = xf
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)

# The floor the clogged toilet is on: ctx.key ("1:Bathroom"), else `-- --bath=N`, else any.
func _bath_level() -> int:
	var key: String = str(ctx.get("key", ""))
	if key != "":
		return int(key.get_slice(":", 0))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--bath="):
			return clampi(int(a.trim_prefix("--bath=")), 0, 2)
	return randi() % 3

# The real room around that toilet (walls, floor, doors, furniture from the layout), moved so the toilet stands at the origin
# facing +z. Returns the toilet's furniture colour.
func _build_room(vp: SubViewport, lvl: int) -> Variant:
	var r: Array = L.room(lvl, "Bathroom")
	var y := L.base(lvl)
	if Furniture.items.is_empty():
		Furniture.load_data()
	var here := Furniture.items.filter(func(e: Dictionary) -> bool:
		return int(e.level) == lvl and float(e.pos[0]) > r[0] - 0.1 and float(e.pos[0]) < r[2] + 0.1 \
				and float(e.pos[2]) > r[1] - 0.1 and float(e.pos[2]) < r[3] + 0.1)
	var wc: Dictionary = {}
	for e: Dictionary in here:
		if e.type == "toilet":
			wc = e
	var at := Transform3D(Basis(Vector3.UP, deg_to_rad(float(wc.rot_y))), Vector3(wc.pos[0], y, wc.pos[2]))
	var room := Node3D.new()
	room.transform = at.affine_inverse()
	vp.add_child(room)
	for e: Dictionary in here:
		if e.type == "toilet":
			continue
		var n: Node3D = Catalog.make(e.type, e.get("color"), e.get("size"))
		Furniture.apply_transform(n, e)
		if lvl == 1 and e.type == "towel_rail":
			n.position.x = r[2] - 0.02   # floats in front of the wall in the layout: too obvious this close
		if lvl == 2 and e.type == "bath_shelf":
			n.position.z = r[3] - 0.24   # 16 cm back, to the wall: where it stands it hides the bowl from this camera
		room.add_child(n)
	var sh := Shell.new()
	sh.root = room
	var tile := Color(0.86, 1.0, 0.98) if lvl == 0 else Color(0.93, 1.0, 0.82)   # as in interior/trim.gd
	sh.mats = {"wall": Prop.mat("bath_wall"), "tile": Prop.mat("tile_white", tile),
		"border": Prop.mat("trim", Color(0.16, 0.42, 0.45) if lvl == 0 else Color(0.3, 0.42, 0.16)),
		"paint": Prop.mat("plaster", Bake.look(lvl, "Bathroom")[0])}
	var p := Prop.new(room, Color.WHITE, Vector3.ONE, false)
	var floor_mat := "bath_floor" if lvl == 1 else "checker"
	var floor_tint := Color(0.9, 1.0, 0.85) if lvl == 2 else Color.WHITE
	var fm := BoxMesh.new()
	fm.size = Vector3(r[2] - r[0], 0.05, r[3] - r[1])
	fm.subdivide_width = int(fm.size.x * 4.0)
	fm.subdivide_depth = int(fm.size.z * 4.0)
	p.mesh(fm, floor_mat, floor_tint, Transform3D(Basis(), Vector3((r[0] + r[2]) * 0.5, y - 0.025, (r[1] + r[3]) * 0.5)))
	var eye: Vector3 = at * Vector3(2.35, 1.7, 0.03)   # the camera in house coordinates
	for sd in 4:   # 0 west, 1 east, 2 north, 3 south
		var vert := sd < 2
		var c: float = [r[0], r[2], r[1], r[3]][sd]
		var inward := 1.0 if sd == 0 or sd == 2 else -1.0
		if ((eye.x if vert else eye.z) - c) * inward <= 0.0:
			continue   # the camera looks through this one
		if lvl == 1:
			Tiles.side(sh, lvl, r, sd, y, y + 2.9, "wall", 0.01)
		else:
			var top := 1.5 if lvl == 0 else 1.3
			Tiles.side(sh, lvl, r, sd, y, y + top, "tile", 0.01)
			Tiles.side(sh, lvl, r, sd, y + top - 0.005, y + top + 0.05, "border", 0.016)
			Tiles.side(sh, lvl, r, sd, y + top + 0.045, y + 2.9, "paint", 0.004)
		_doors(p, lvl, r, vert, c, inward)
	return wc.get("color")

# Shut walnut doors in the openings of one wall.
func _doors(p: Prop, lvl: int, r: Array, vert: bool, c: float, inward: float) -> void:
	var y := L.base(lvl)
	for w: Array in L.LEVELS[lvl].walls:
		if absf(float(w[0 if vert else 1]) - c) > 0.001 or absf(float(w[2 if vert else 3]) - c) > 0.001:
			continue
		var face := c + inward * (0.125 if w[4] == "stucco" else 0.06)
		for o: Array in w[5]:
			var mid: float = float(w[1 if vert else 0]) + float(o[0])
			if not String(o[2]).ends_with("door") or mid < r[1 if vert else 0] or mid > r[3 if vert else 2]:
				continue
			var half: float = float(o[1]) * 0.5
			var h: float = L.OPEN[o[2]][1]
			# [along from, along to, height from, to, depth behind the face, in front of it, tint, texture]
			for b: Array in [[-half, half, 0.0, h, -0.05, -0.01, Color.WHITE, "door"],
					[-half - 0.07, -half, 0.0, h + 0.07, -0.02, 0.025, Color(0.6, 0.55, 0.55), "door"],
					[half, half + 0.07, 0.0, h + 0.07, -0.02, 0.025, Color(0.6, 0.55, 0.55), "door"],
					[-half, half, h, h + 0.07, -0.02, 0.025, Color(0.6, 0.55, 0.55), "door"],
					[half - 0.16, half - 0.07, 1.0, 1.05, -0.01, 0.04, Color(4, 4, 4), "metal"]]:
				var n0: float = face + inward * float(b[4])
				var n1: float = face + inward * float(b[5])
				var a0 := Vector3(n0, y + float(b[2]), mid + float(b[0])) if vert else Vector3(mid + float(b[0]), y + float(b[2]), n0)
				var a1 := Vector3(n1, y + float(b[3]), mid + float(b[1])) if vert else Vector3(mid + float(b[1]), y + float(b[3]), n1)
				p.box(a0.min(a1), a0.max(a1), b[7], b[6], false)

func _build_set() -> void:
	var lvl := _bath_level()
	var vp := make_world(Color(0.10, 0.09, 0.08), 0.7 if lvl == 1 else 0.55)
	var colour: Variant = _build_room(vp, lvl)
	# no affine warp on anything here: walls, floor and fixtures run right past the camera
	var flat := {}
	for mi: MeshInstance3D in vp.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override as ShaderMaterial
		if m == null:
			continue
		if not flat.has(m):
			flat[m] = m.duplicate()
			(flat[m] as ShaderMaterial).set_shader_parameter("affine_amount", 0.0)
		mi.material_override = flat[m]
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 6.0
	vp.add_child(sun)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.3, 1.9, 1.2)
	lamp.omni_range = 5.0
	lamp.light_energy = 0.8 if lvl == 1 else 0.6
	if lvl != 1:   # white tiles: cooler and dimmer, as in the house
		sun.light_energy = 0.6
		lamp.light_color = Color(0.88, 0.97, 1.0)
	vp.add_child(lamp)
	var wc: Node3D = Catalog.make("toilet", colour)
	vp.add_child(wc)
	_build_bowl(vp, wc.find_child("water", true, false))
	_char = CharacterRig.new()
	var t := Templates.avatar().duplicate(true)   # the player, as in every task of this round
	t["height"] = 1.0   # the handle heights are fixed
	_char.setup(t)
	_char.rotation.y = PI
	_char.position.z = STAND
	vp.add_child(_char)
	_char.set_physics_process(false)   # it stands still; no gravity or push from the toilet
	_plunger = _make_plunger(vp)
	_cam = Camera3D.new()
	_cam.fov = 44
	_cam.h_offset = 0.3   # action left of the wheel
	_cam_at = Vector3(2.35, 1.7, 0.03)
	_cam.position = _cam_at
	vp.add_child(_cam)
	_cam.look_at(Vector3(0.0, 0.93, 0.36))
	_now = IDLE.duplicate()
	_animate(0.0)

func _mat(c: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _mesh(parent: Node, mesh: PrimitiveMesh, m: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	parent.add_child(mi)
	return mi

func _ball(r: float, height := -1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 if height < 0.0 else height
	s.radial_segments = 12
	s.rings = 5
	return s

func _torus(inner: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = 1.0
	t.rings = 24
	t.ring_segments = 8
	return t

# The catalogue toilet's own water, murky, with rings and bits on it.
func _build_bowl(vp: Node, water: MeshInstance3D) -> void:
	_water = water
	_water_mat = _mat(MURKY)
	_water_mat.roughness = 0.2
	_water.material_override = _water_mat
	_drop_mat = _mat(Color(0.8, 0.72, 0.5), true)
	for i in 2:
		var r := _mesh(vp, _torus(0.88), _mat(Color(0.75, 0.68, 0.45, 0.8), true))
		r.visible = false
		_rings.append(r)
	for i in 5:   # bits swirling on top
		_foam.append(_mesh(vp, _ball(0.013, 0.012), _mat(Color(0.55, 0.47, 0.25))))

func _make_plunger(vp: Node) -> Node3D:
	var n := Node3D.new()
	vp.add_child(n)
	_cup = Node3D.new()
	n.add_child(_cup)
	var parts := [[_cup, [[-0.077, 0.079], [-0.066, 0.077], [-0.045, 0.069], [-0.022, 0.048], [-0.01, 0.025], [0.02, 0.022]], Color(0.74, 0.1, 0.07)],
		[_cup, [[-0.03, 0.03], [-0.07, 0.066], [-0.085, 0.074], [-0.077, 0.079]], Color(0.3, 0.04, 0.03)],   # inside
		[n, [[0.0, 0.015], [0.65, 0.015], [0.66, 0.01]], Color(0.78, 0.56, 0.3)]]
	for d: Array in parts:
		var rows: Array = d[1].map(func(r: Array) -> Array: return [r[0], r[1], -r[1], r[1]])
		var p := Prop.new(d[0], Color.WHITE, Vector3.ONE, false)
		Bath._loft(p, Bath._ovals(rows), "ceramic", Color.WHITE, Transform3D.IDENTITY, true, true).material_override = _mat(d[2])
	return n

func _pick_green() -> void:
	_green = randf() * TAU

func _update_info() -> void:
	_info.text = "HITS %d/%d    RESTARTS %d" % [_hits, HITS, _misses]

func decided() -> bool:
	return _over

func _input(e: InputEvent) -> void:
	super._input(e)
	if _over or _done:
		return
	var press := false
	if Settings.hit(e, "jump") or Settings.hit(e, "bag"):
		press = true
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		press = true
	if press:
		get_viewport().set_input_as_handled()
		if _late < 0.0:
			_late = lag()
			if _late <= 0.0:
				_try()

# The green arc now, narrower under stress.
func _arc() -> float:
	return _width * focus()

func _try() -> void:
	_late = -1.0
	# pointer at the top (-PI/2); in wheel space that is -PI/2 - _ang
	var d := absf(wrapf(-PI * 0.5 - _ang - _green, -PI, PI))
	if d <= _arc() * 0.5:
		_hits += 1
		_speed *= 1.25
		_width *= 0.75
		_dir = -_dir
		_play(HIT)
		_say("NICE!", Color(0.4, 1.0, 0.4))
		_pick_green()
		if _hits >= HITS:
			_finish(true)
	else:
		_misses += 1
		load("res://scripts/acts/trophies.gd").note("clog", null, _misses)
		_hits = 0
		_speed = SPEED0
		_width = WIDTH0
		_dir = 1.0
		_play(MISS)
		Sfx.growl(self)
		_level = minf(_level + 0.006, 0.38)
		_say("MISS - START OVER", Color(1.0, 0.3, 0.3))
		_pick_green()
	_update_info()

func _say(t: String, c: Color) -> void:
	_msg.text = t
	_flash = 0.5
	_flash_col = c
	_msg.add_theme_color_override("font_color", c)

func _finish(ok: bool) -> void:
	if ok:
		get_tree().create_timer(1.1).timeout.connect(func() -> void: Sfx.play_any(self, "yes"))   # after the big pop
	_over = true
	_won = ok
	_msg.text = "UNCLOGGED!" if ok else "FAILED"
	_flash = 99.0
	if ok:
		_win_t = 0.0
		_play(WIN)
	await get_tree().create_timer(WIN_LEN).timeout
	end(ok)

func _process(dt: float) -> void:
	if not _over:
		_ang = wrapf(_ang + _dir * _speed * (dt if _late < 0.0 else minf(dt, _late)), 0.0, TAU)
		if _late >= 0.0:
			_late -= dt
			if _late <= 0.0:
				_try()
	_flash = maxf(_flash - dt, 0.0)
	if _flash <= 0.0:
		_msg.text = ""
	_animate(dt)
	_wheel.queue_redraw()

# ---------- plunging ----------

func _play(clip: Dictionary) -> void:
	_clip = clip
	_clip_t = 0.0
	_blend_t = 0.0
	for k: String in IDLE:
		_from[k] = _now[k] - IDLE[k]

func _sample(k: String) -> Variant:
	var v: Variant = IDLE[k]
	var t := 0.0
	for key: Array in _clip.get(k, []):
		if _clip_t < key[0]:
			return lerp(v, key[1], ease((_clip_t - t) / (key[0] - t), key[2] if key.size() > 2 else -1.8))
		t = key[0]
		v = key[1]
	return v

func _passed(clip: Dictionary, t: float, dt: float) -> bool:
	return _clip == clip and _clip_t >= t and _clip_t - dt < t

func _ripple(delay := 0.0) -> void:
	var i := 0 if _ring_t[0] > _ring_t[1] else 1
	_ring_t[i] = -delay

func _splash(n: int, power: float) -> void:
	var vp := _plunger.get_parent()
	for i in n:
		var a := randf() * TAU
		var out := Vector3(cos(a), 0.0, sin(a))
		var d := _mesh(vp, _ball(randf_range(0.012, 0.024)), _drop_mat, BOWL + out * 0.09 + Vector3(0, _level + 0.02, 0))
		_drops.append([d, (out * randf_range(0.15, 0.6) + Vector3(0, randf_range(1.0, 2.0), 0)) * power])

func _animate(dt: float) -> void:
	_t += dt
	_clip_t += dt
	_blend_t += dt
	if _win_t >= 0.0:
		_win_t += dt
	if _passed(HIT, IMPACT_T, dt) or _passed(WIN, IMPACT_T + 0.02, dt):
		_kick = 1.0
		Sfx.play_any(self, "fart")
		_ripple()
		_ripple(0.3)
		_splash(9 + 2 * _hits, 0.85 + 0.06 * _hits)
	if _passed(HIT, POP_T, dt):
		_ripple()
		_splash(6, 0.8)
	if _passed(MISS, 0.24, dt):
		_ripple()
		_splash(7, 0.75)
	if _passed(WIN, WIN_POP_T, dt):
		_kick = 1.4
		Sfx.play_any(self, "fart", 2.0)
		_splash(24, 1.2)

	var p := {}
	var w := 1.0 - smoothstep(0.0, BLEND, _blend_t)
	for k: String in IDLE:
		p[k] = _sample(k)
		if w > 0.0 and not _from.is_empty():
			p[k] += _from[k] * w
	_now = p.duplicate()
	# always on top: breathing, weight moving from foot to foot, the cup worked about a little
	var br := sin(_t * 2.2)
	p["sp"] += 0.018 * br
	p["hip"] += 0.005 * br + 0.006 * cos(_t * 1.7)
	p["np"] -= 0.02 * sin(_t * 2.2 - 0.6)
	p["px"] += 0.028 * sin(_t * 0.85)
	p["yaw"] += 0.04 * sin(_t * 0.85 - 0.5)
	p["nz"] += 0.04 * sin(_t * 0.85 - 0.9)
	p["hy"] += 0.007 * sin(_t * 1.7)
	p["lean"] += 0.02 * sin(_t * 0.85 - 0.3)
	if _clip == WIN and _clip_t > 0.3 and _clip_t < WIN_POP_T:   # straining
		var s := 0.012 * sin(_t * 55.0) * smoothstep(0.3, 0.6, _clip_t)
		p["sp"] += s
		p["hy"] += s * 0.4

	# the body turns and shifts over planted feet
	_char.position = Vector3(p["px"], 0.0, STAND)
	_char.rotation.y = PI + p["yaw"]
	var xf: Transform3D = _char.transform * _char.model.transform
	var inv := xf.affine_inverse()
	var fl: Vector3 = inv * FEET[0]
	var fr: Vector3 = inv * (FEET[1] + Vector3(0, p["fy"], p["fz"]))
	var al: Vector3 = _char._rest["l"]["A"]
	var ar: Vector3 = _char._rest["r"]["A"]

	for f: Array in [[fl, _char._rest["l"]["H"]], [fr, _char._rest["r"]["H"]]]:   # never higher than the legs reach
		p["hip"] = minf(p["hip"], f[0].y + 0.075 + sqrt(0.727 - pow(f[0].x - f[1].x, 2.0) - pow(f[0].z - p["pz"], 2.0)))

	# the plunger, and the hands on it
	var tilt: float = p["lean"] + p["spin"]
	var axis := Vector3(0.0, cos(tilt), sin(tilt))
	var base := BOWL + Vector3(0, p["hy"], p["bz"])
	var right: Vector3 = inv * (base + axis * p["gr"])
	var left: Vector3 = (inv * (base + axis * GRIP_L)).lerp(p["lf"], p["lo"])
	if p["ca"] > 0.0:
		right = right.lerp(p["rf"], p["ca"])
		base = xf * right - axis * p["gr"]
	right = right.lerp(p["rf"], p["ro"])
	_char.pose = {"hip": p["hip"], "pz": p["pz"], "sp": p["sp"], "np": p["np"], "ny": p["ny"], "nz": p["nz"], "l": left, "r": right,
		"fl": Vector3(fl.x - al.x, fl.y, fl.z - al.z), "fr": Vector3(fr.x - ar.x, fr.y, fr.z - ar.z)}
	_plunger.position = base
	_plunger.quaternion = Quaternion(Vector3.RIGHT, tilt)
	var stretch := clampf((p["hy"] - p["ly"]) / CUP_H, 0.45, 1.8)
	var wide := pow(stretch, -0.45)
	_cup.scale = Vector3(wide, stretch, wide)

	_animate_water(dt)
	_kick = move_toward(_kick, 0.0, dt * 4.0)
	_cam.position = _cam_at + Vector3(0.0, -0.035, 0.012 * sin(_t * 47.0)) * _kick * _kick

func _animate_water(dt: float) -> void:
	var gone := smoothstep(WIN_POP_T, 1.45, _win_t)      # sucked down in a swirl, then clean water comes back
	var back := smoothstep(1.5, 2.1, _win_t)
	var h := lerpf(lerpf(_level, 0.215, gone), LEVEL_END, back) + 0.003 * sin(_t * 5.0) * (1.0 - gone)
	_water.transform = Bath.toilet_water(h)
	_water_mat.albedo_color = MURKY.lerp(CLEAN, smoothstep(1.2, 1.6, _win_t))
	var r := _water.transform.basis.get_scale()
	for i in 2:
		_ring_t[i] += dt * 2.0
		var u: float = _ring_t[i]
		_rings[i].visible = u > 0.0 and u < 1.0 and _win_t < WIN_POP_T
		var s := lerpf(0.6, 0.98, u)
		_rings[i].scale = Vector3(r.x * s, 0.03, r.z * s)
		_rings[i].position = BOWL + Vector3(0, h + 0.004, 0)
	for i in _foam.size():
		var a := TAU * i / _foam.size() + _t * 0.4 + 14.0 * gone * gone
		var out := 0.85 * (1.0 - 0.8 * gone)
		_foam[i].position = BOWL + Vector3(cos(a) * r.x * out, h + 0.004, sin(a) * r.z * out)
		_foam[i].visible = gone < 0.97
	for i in range(_drops.size() - 1, -1, -1):
		var n: MeshInstance3D = _drops[i][0]
		var v: Vector3 = _drops[i][1]
		v.y -= 7.0 * dt
		_drops[i][1] = v
		n.position += v * dt
		var in_bowl := Vector2(n.position.x, n.position.z - BOWL.z).length() < 0.15
		if v.y < 0.0 and n.position.y < (h if in_bowl else 0.01):
			n.queue_free()
			_drops.remove_at(i)

func _draw_wheel() -> void:
	var c := WC
	_wheel.draw_circle(c, WR + 4, Color(0, 0, 0, 0.75))
	_wheel.draw_arc(c, WR - 6, 0, TAU, 48, Color(0.35, 0.35, 0.4), 12.0)
	var g := _green + _ang
	_wheel.draw_arc(c, WR - 6, g - _arc() * 0.5, g + _arc() * 0.5, 16, Color(0.2, 0.9, 0.3), 12.0)
	_wheel.draw_arc(c, WR + 1, 0, TAU, 48, Color.WHITE, 1.0)
	# fixed pointer at the top, pointing in
	var tip := c + Vector2(0, -WR + 14)
	_wheel.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-5, -9), tip + Vector2(5, -9)]), Color(1.0, 0.85, 0.2))
	if _flash > 0.0 and _flash < 10.0:
		_wheel.draw_arc(c, WR + 4, 0, TAU, 48, _flash_col, 2.0)
