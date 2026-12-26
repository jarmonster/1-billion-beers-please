# The lobby's 3D set: the house's front door from outside at night (house coordinates: wall at x = 0, door at z = 10.875) with
# a piece of the facade, the canopy, lamp, number and the table by the door. The players walk up to it; all ready, it opens.
# Built from the house's own parts: facade.gd's entrance and door.gd (this node stands in for the house builder there).
extends Node3D

const T = preload("res://scripts/psx_textures.gd")
const SHADER = preload("res://shaders/psx.gdshader")
const Door = preload("res://scripts/door.gd")
const Facade = preload("res://scripts/interior/facade.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Looks = preload("res://scripts/net/looks.gd")

const FOV := 52.0
const CAM_X := -3.9
const DOOR_Z := 10.875
const STAND_X := -0.75      # where the players stand
const WALK := 0.9           # m they step in from the side
const WALK_T := 0.8         # s
const SWING := 1.6          # rad the leaf opens inwards
const FRONT := -PI / 2      # a person looking at the camera

var cam := Camera3D.new()
var mats := {}
var _door: Door
var _k := 0.0               # 0 shut .. 1 open
var _open := false
var _t := 0.0
var _who := {}              # place -> {"c", "look", "z", "from", "k", "cheer", "ring"}
var _gone: Array = []       # people stepping away: [{"c", "from", "z", "k"}]
var _guests: Array[Character] = []
var _inside: OmniLight3D
var _spill: OmniLight3D
var _glow: StandardMaterial3D

func _ready() -> void:
	_build_night()
	_build_front()
	_build_inside()
	cam.fov = FOV
	cam.near = 0.1
	cam.far = 40.0
	add_child(cam)
	frame(384.0, 123.0)
	cam.current = true
	_ground()
	_party()

# ---------- what the lobby calls ----------

# The picture is `wide` x 240 pixels; the door's middle shall stand at x = mid.
func frame(wide: float, mid: float) -> void:
	var z := DOOR_Z + (wide * 0.5 - mid) / _per_metre(-0.125)
	cam.position = Vector3(CAM_X, 1.45, z)
	cam.look_at(Vector3(0, 1.3, z))

# The z at which a standing player shows at picture x.
func z_at(sx: float, wide: float) -> float:
	return cam.position.z + (sx - wide * 0.5) / _per_metre(STAND_X)

func ground_at(z: float) -> Vector2:
	return cam.unproject_position(Vector3(STAND_X, 0, z))

# look: a number of net/looks.gd, -1 = the place is free.
func set_player(i: int, look: int, z: float, colour: Color) -> void:
	var p: Dictionary = _who.get(i, {})
	if not p.is_empty() and p.look != look:
		(p.ring as Node).queue_free()
		_who.erase(i)
		if look < 0:   # steps away to the side
			_gone.append({"c": p.c, "from": p.z, "z": p.z + _side(p.z) * WALK, "k": 0.0})
		else:
			(p.c as Node).queue_free()
	if look < 0:
		return
	if not _who.has(i):
		var from := z + (_side(z) * WALK if p.is_empty() else 0.0)   # a new look changes on the spot
		var c := _person(Looks.look(look), Vector3(STAND_X, 0, from))
		c.rotation.y = FRONT
		_who[i] = {"c": c, "look": look, "z": z, "from": from, "k": 0.0 if p.is_empty() else 1.0, "cheer": false, "ring": _ring(colour)}
	var w: Dictionary = _who[i]
	if not is_equal_approx(w.z, z):   # somebody came or went (or the window changed): they step over
		w.z = z
		w.from = (w.c as Node3D).position.z
		w.k = 0.0
	(w.ring as Node3D).position = Vector3(STAND_X, 0.015, z)

func cheer(i: int) -> void:
	if _who.has(i):
		_who[i].cheer = true

func open(on: bool) -> void:
	_open = on

# ---------- building ----------

func _per_metre(x: float) -> float:
	return 120.0 / (tan(deg_to_rad(FOV * 0.5)) * (x - CAM_X))

func _side(z: float) -> float:
	return -1.0 if z < DOOR_Z else 1.0

func _build_night() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR   # (a sky shader costs a third of a second on the first frame)
	env.background_color = Color(0.035, 0.05, 0.11)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.58)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.14)
	env.fog_density = 0.018
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-50, -35, 0)
	moon.light_color = Color(0.68, 0.78, 1.0)
	moon.light_energy = 0.38
	add_child(moon)
	_omni(Vector3(-0.6, 2.45, 10.9), 6.0, 1.0, Color(1.0, 0.72, 0.4))       # porch light
	_omni(Vector3(-1.9, 2.2, 10.9), 4.0, 0.7, Color(1.0, 0.8, 0.55))        # on the faces

func _build_front() -> void:
	mats["lantern"] = _flat(Color(1.0, 0.8, 0.45))
	for k: String in ["stucco", "metal", "dark", "door", "rug", "plinth", "paving", "soffit", "plaster", "trim", "stone_floor"]:
		_mat(k)
	for z in range(6, 17):   # 1 m pieces: big faces would warp
		for x in range(-6, 0):
			_box(Vector3(x, -0.3, z), Vector3(x + 1, -0.01, z + 1), "paving")
	# the wall, with the door's and the small window's holes; the house ends at z = 14.85
	_wall(6.0, 10.125, 0.0, 3.6)
	_wall(10.095, 11.655, 2.3, 3.6)
	_wall(11.625, 13.05, 0.0, 3.6)
	_wall(13.02, 13.98, 0.0, 1.5)
	_wall(13.02, 13.98, 2.2, 3.6)
	_wall(13.95, 14.85, 0.0, 3.6)
	for s: Array in [[6.0, 10.125], [11.625, 14.85]]:
		_box(Vector3(-0.15, -0.02, s[0]), Vector3(-0.12, 0.35, s[1]), "plinth")
	var pane := _flat(Color(0.62, 0.76, 0.86))
	pane.albedo_texture = T.make("frosted")
	pane.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mats["pane"] = pane
	_box(Vector3(-0.03, 1.5, 13.05), Vector3(0.01, 2.2, 13.95), "pane")
	var frame_col := tint("door", Color(0.62, 0.55, 0.55))
	for b: Array in [[1.47, 1.54, 13.02, 13.98], [2.16, 2.23, 13.02, 13.98], [1.5, 2.2, 13.02, 13.09], [1.5, 2.2, 13.91, 13.98], [1.5, 2.2, 13.47, 13.53]]:
		_box(Vector3(-0.15, b[0], b[2]), Vector3(-0.03, b[1], b[3]), frame_col)
	_box(Vector3(-0.2, 1.43, 12.98), Vector3(-0.1, 1.49, 14.02), "trim")
	_box(Vector3(-0.19, -0.05, 14.45), Vector3(-0.13, 3.6, 14.53), tint("metal", Facade.ZINC))   # downpipe
	# the canopy over the door (house_builder._build_canopy)
	_box(Vector3(-1.75, 2.56, 9.4), Vector3(-0.1, 2.84, 12.85), "soffit")
	_box(Vector3(-1.8, 2.52, 9.35), Vector3(-1.7, 2.88, 12.9), "plaster")
	for z: float in [9.35, 12.8]:
		_box(Vector3(-1.8, 2.52, z), Vector3(-0.1, 2.88, z + 0.1), "plaster")
	Facade._entrance(self)   # lantern, number, doormat, letter box
	_door = Door.new()
	_door.setup(1.5, 2.3, 0.25, mats["door"], null, decal_mat("front_door", Door.leaf_size(1.5, 2.3)))
	_door.position = Vector3(0, 0, 10.125)
	_door.rotation.y = -PI * 0.5
	_door.process_mode = Node.PROCESS_MODE_DISABLED   # it opens for nobody by itself
	_door.leaf.sync_to_physics = false
	add_child(_door)
	for e: Array in [["table_dining", -1.35, 0.0, 13.6, 90], ["chair_wood", -2.05, 0.0, 13.2, 90], ["chair_wood", -2.05, 0.0, 14.0, 90],
			["chair_wood", -0.65, 0.0, 13.2, 270], ["chair_wood", -0.65, 0.0, 14.0, 270], ["shots_tray", -1.35, 0.75, 13.6, 10]]:
		var n := Catalog.make(e[0])
		n.position = Vector3(e[1], e[2], e[3])
		n.rotation_degrees.y = e[4]
		add_child(n)

# The hall behind the door: only seen while it is open, and the party's light in the door's window.
func _build_inside() -> void:
	for x in 4:
		_box(Vector3(0.12 + x, -0.3, 9.9), Vector3(1.12 + x, 0.0, 11.9), "stone_floor")
		_box(Vector3(0.12 + x, 0.0, 9.8), Vector3(1.12 + x, 2.8, 10.0), "plaster")
		_box(Vector3(0.12 + x, 0.0, 11.75), Vector3(1.12 + x, 2.8, 11.95), "plaster")
		_box(Vector3(0.12 + x, 2.7, 9.9), Vector3(1.12 + x, 2.8, 11.9), "plaster")
	_box(Vector3(4.1, 0.0, 9.9), Vector3(4.3, 2.8, 11.9), "plaster")
	_inside = _omni(Vector3(1.6, 2.3, 10.9), 4.5, 1.6, Color(1.0, 0.55, 0.8))
	_spill = _omni(Vector3(-0.35, 1.9, DOOR_Z), 4.0, 0.0, Color(1.0, 0.45, 0.8))
	_glow = StandardMaterial3D.new()   # muffled party light behind the door's window
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow.albedo_texture = T.decal("glow")
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 1.8)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = _glow
	mi.position = Vector3(-0.07, 1.25, 11.17)
	mi.rotation.y = -PI * 0.5
	add_child(mi)

func _ground() -> void:
	var g := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = WorldBoundaryShape3D.new()
	g.add_child(c)
	add_child(g)

# The guests in the hall, one per frame: the door is shut at first anyway.
func _party() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 3:
		await get_tree().process_frame
		var c := _person(Templates.random_guest(rng), [Vector3(1.0, 0, 11.15), Vector3(1.9, 0, 10.45), Vector3(2.9, 0, 11.1)][i])
		c.rotation.y = FRONT + [0.5, -0.6, 0.2][i]
		c.set_dance([3, 4, 3][i])
		c.visible = false
		c.process_mode = Node.PROCESS_MODE_DISABLED
		_guests.append(c)

func _person(look: Dictionary, at: Vector3) -> Character:
	var c: Character = Character.new()
	c.setup(look)
	c.position = at
	add_child(c)
	return c

func _ring(colour: Color) -> MeshInstance3D:
	var m := TorusMesh.new()
	m.inner_radius = 0.27
	m.outer_radius = 0.35
	m.rings = 20
	m.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _flat(colour)
	mi.scale.y = 0.2
	add_child(mi)
	return mi

# ---------- the house builder's helpers, as facade.gd uses them ----------

func _mat(kind: String) -> ShaderMaterial:
	if not mats.has(kind):
		var m := ShaderMaterial.new()
		m.shader = SHADER
		m.set_shader_parameter("tex", T.make(kind))
		m.set_shader_parameter("density", T.DENSITY[kind])
		mats[kind] = m
	return mats[kind]

func tint(kind: String, c: Color) -> String:
	var key := kind + "#" + str(c)
	if not mats.has(key):
		var m: ShaderMaterial = _mat(kind).duplicate()
		m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		mats[key] = m
	return key

func decal_mat(name: String, size: Vector2) -> ShaderMaterial:
	var m: ShaderMaterial = _mat("door").duplicate()
	m.set_shader_parameter("tex", T.decal(name))
	m.set_shader_parameter("decal", size)
	return m

func _box(a: Vector3, b: Vector3, mat: String, _collide := false) -> void:
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	bm.subdivide_width = int(bm.size.x / 0.6)
	bm.subdivide_height = int(bm.size.y / 0.6)
	bm.subdivide_depth = int(bm.size.z / 0.6)
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mats[mat] if mats.has(mat) else _mat(mat)
	mi.position = (a + b) * 0.5
	add_child(mi)

func _wall(z0: float, z1: float, y0: float, y1: float) -> void:
	_box(Vector3(-0.125, y0, z0), Vector3(0.125, y1, z1), "stucco")

func halo(at: Vector3, size: float, c: Color) -> void:
	var m := _flat(c)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.disable_fog = true
	m.albedo_texture = T.decal("glow")
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	add_child(mi)

func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	return m

func _omni(at: Vector3, reach: float, energy: float, c: Color) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.omni_range = reach
	l.light_energy = energy
	l.light_color = c
	add_child(l)
	return l

# ---------- every frame ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_t += dt
	_swing(dt)
	for p: Dictionary in _who.values():
		_step(p, dt)
		var c: Character = p.c
		if p.cheer and p.k >= 1.0 and not c.busy():
			if c.held == null:
				c.grab("beer")
			else:
				c.cheers()
				p.cheer = false
	for p: Dictionary in _gone.duplicate():
		_step(p, dt)
		if p.k >= 1.0:
			(p.c as Node).queue_free()
			_gone.erase(p)

# Walking to p.z, then turning to the camera.
func _step(p: Dictionary, dt: float) -> void:
	var c: Character = p.c
	p.k = minf(1.0, p.k + dt / WALK_T)
	c.position.z = lerpf(p.from, p.z, p.k)
	var walking: bool = p.k < 1.0 and not is_equal_approx(p.from, p.z)
	c.anim_speed = WALK / WALK_T if walking else -1.0
	var face := (0.0 if p.z > p.from else PI) if walking else FRONT
	c.rotation.y = lerp_angle(c.rotation.y, face, 1.0 - exp(-dt * 10.0))

func _swing(dt: float) -> void:
	_k = move_toward(_k, 1.0 if _open else 0.0, dt / 0.6)
	var k := smoothstep(0.0, 1.0, _k)
	_door.leaf.rotation.y = SWING * k
	for c in _guests:
		c.visible = _k > 0.0
		c.process_mode = Node.PROCESS_MODE_INHERIT if _k > 0.0 else Node.PROCESS_MODE_DISABLED
	var beat := exp(-fposmod(_t * 2.1, 1.0) * 3.0)   # the bass through the wall
	_inside.light_energy = 1.6 + 1.2 * k + 0.5 * beat * k
	_spill.light_energy = 2.2 * k + 0.4 * beat * k
	var hue := Color(1.0, 0.5, 0.25).lerp(Color(1.0, 0.3, 0.7), 0.5 + 0.5 * sin(_t * 0.7))
	_glow.albedo_color = Color(hue, (0.1 + 0.3 * beat) * (1.0 - minf(1.0, _k * 8.0)))
