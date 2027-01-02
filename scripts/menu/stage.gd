# The menu's diorama: the flatmates behind the drinks table in the living room, the DJs and LED wall at the back, the
# game's name on a pub sign above. The camera slides along the table; every page has its own things standing on it.
# The trophy shelf hangs on the back wall (page "statues": acts/statue_page.gd, the camera flies there).
# menu.gd drives it: go(), focus(), smash(), restore(), set_glass(), cheer(); co-op: set_lobby(), lobby_screen().
extends Node3D

const Things = preload("res://scripts/menu/things.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Dj = preload("res://scripts/props/dj.gd")
const Prop = preload("res://scripts/props/prop.gd")
const Looks = preload("res://scripts/net/looks.gd")
const PartyRoom = preload("res://scripts/interior/party_room.gd")   # its palettes, beat and rope light colour

const TOP := 0.75          # table top
const FRONT := 0.12        # z of the choices
const GRAVITY := 7.0
const MUG_GAP := 0.5
const FOV := 50.0
# page -> [camera position, look-at point]
const VIEWS := {
	"title": [Vector3(0, 1.45, 3.75), Vector3(0, 1.66, 0)],
	"menu": [Vector3(-1.5, 1.16, 1.42), Vector3(-1.5, 1.13, 0)],
	"settings": [Vector3(0, 1.16, 1.42), Vector3(0, 1.13, 0)],
	"difficulty": [Vector3(1.5, 1.16, 1.42), Vector3(1.5, 1.13, 0)],
	"play": [Vector3(-1.5, 1.16, 1.42), Vector3(-1.5, 1.13, 0)],   # these two: the menu's spot, other things on it
	"together": [Vector3(-1.5, 1.16, 1.42), Vector3(-1.5, 1.13, 0)],
	"lobby": [Vector3(0, 1.0, 5.0), Vector3(0, 0.74, 1.8)],
	"statues": [Vector3(-3.95, 2.48, -2.95), Vector3(-3.95, 2.48, -6.0)],
}
const Shelf = preload("res://scripts/props/trophy_shelf.gd")
const SHELF_AT := Vector3(-3.95, 2.35, -5.99)   # lower edge of the row of Pacifist, the jokes below it; over the heads, left of the speakers
const SHARED := ["menu", "play", "together"]
const LOBBY_Z := 1.8       # the players stand in front of the table
const LOBBY_GAP := 0.9
const GLIDE := 0.8         # s
const MATES := ["Sophie", "Juan", "Caro", "Johannes", "Sophia", "Pia", "Katharina"]   # left to right
const ROPE_SH := "shader_type spatial;
render_mode unshaded;
void fragment() { ALBEDO = vec3(1.0, 0.62, 0.24); }"

var cam := Camera3D.new()
var things := {}           # page -> [{node, x, h, hw, up, ...}] (things.gd)
var _font: Font
var _view := "title"
var _laid := "menu"         # see _lay_out()
var _from := Transform3D()
var _k := 1.0
var _t := 0.0
var _focus: Dictionary = {}
var _spot := SpotLight3D.new()
var _wash: Array[OmniLight3D] = []
var _sign: Node3D
var shelf: Node3D
var _mates: Array = []     # [{c, wait, yaw}]
var _shards: Array = []    # [{node, v, w, t}]
var _foam: Material
var _lobby: Array = [null, null, null, null]   # the players' rigs: [{c, look}]
var _lobby_light := OmniLight3D.new()

func _init(font: Font) -> void:
	_font = font

func _ready() -> void:
	_build_room()
	_build_table()
	_build_things()
	_build_lights()
	cam.fov = FOV
	cam.near = 0.1
	cam.far = 30.0
	add_child(cam)
	cam.transform = _look("title")
	cam.current = true
	_people()

func _look(page: String) -> Transform3D:
	var v: Array = VIEWS[page]
	return Transform3D(Basis(), v[0]).looking_at(v[1], Vector3.UP)

# ---------- building ----------

func _put(type: String, at: Vector3, yaw := 0.0, size: Variant = null) -> Node3D:
	var n := Catalog.make(type, null, size)
	n.position = at
	n.rotation.y = yaw
	add_child(n)
	return n

func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.012, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.34, 0.62)
	env.ambient_light_energy = 0.5
	env.fog_enabled = true
	env.fog_light_color = PartyRoom.FOG
	env.fog_density = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var room := Node3D.new()
	add_child(room)
	var p := Prop.new(room, Color.WHITE, Vector3.ONE, false)
	for x in range(-5, 5):   # 1 m cells: big faces would warp
		for z in range(-6, 4):
			p.box(Vector3(x, -0.05, z), Vector3(x + 1, 0, z + 1), "parquet", Color(0.8, 0.62, 0.5))
		for y in 4:
			p.box(Vector3(x - 0.01, y - 0.01, -6.1), Vector3(x + 1.01, y + 1.01, -6.0), "plaster", Color(0.62, 0.52, 0.6))
	for s: float in [-1.0, 1.0]:
		for z in range(-6, 4):
			for y in 4:
				p.box(Vector3(s * 5.05 - 0.05, y - 0.01, z - 0.01), Vector3(s * 5.05 + 0.05, y + 1.01, z + 1.01), "plaster", Color(0.62, 0.52, 0.6))
	for z: float in [-0.3, -3.4]:   # cross ties like in the living room
		for x in range(-5, 5):
			p.box(Vector3(x, 3.32, z - 0.09), Vector3(x + 1, 3.5, z + 0.09), "beam")
	Dj._merge(p)
	_put("led_wall", Vector3(0, 0.3, -5.6))
	_put("truss_gate", Vector3(0, 0, -5.1))
	_put("dj_table", Vector3(0, 0.0, -4.2))
	_put("dj_mixer", Vector3(0, 0.95, -4.2))
	for s: float in [-1.0, 1.0]:
		_put("dj_subwoofer", Vector3(s * 2.6, 0, -4.7), -s * 0.2)
		_put("dj_speaker", Vector3(s * 2.6, 0.85, -4.7), -s * 0.2)
	# rope lights between the ties
	var bulbs: Array[Vector3] = []
	for r: Array in [[-3.6, -2.2, 0.55], [-1.5, -2.6, 0.4], [1.4, 2.7, 0.4], [3.6, 2.3, 0.55]]:
		var a := Vector3(r[0], 3.32, -0.3)
		var b := Vector3(r[1], 3.32, -3.4)
		for i in 9:
			var k := (i + 0.5) / 9.0
			bulbs.append(a.lerp(b, k) + Vector3(0, -4.0 * float(r[2]) * k * (1.0 - k), 0))
	Things.bulbs(self, bulbs, 0.035, ROPE_SH)
	_sign = Things.sign_board(_font)
	_sign.position = Vector3(0, 3.4, -0.1)
	add_child(_sign)

func _build_table() -> void:
	for i in 3:   # they overlap a little: no seam
		_put("table_dining", Vector3((i - 1) * 1.78, 0, 0), 0.0, Vector3(1.8, TOP, 0.9))
	# leftovers, behind and between the choices
	for e: Array in [["shots_tray", -0.75, -0.16, PI / 2], ["beer_bottle", -2.36, -0.2, 0.0], ["long_drink", -2.28, 0.0, 0.0],
			["long_drink", 0.7, -0.24, 0.0], ["beer_bottle", 0.82, -0.05, 0.0], ["beer_bottle", 0.72, 0.02, 0.0],
			["beer_bottle", 2.3, -0.12, 0.0], ["cig_pack", 2.26, 0.14, 0.5]]:
		_put(e[0], Vector3(e[1], TOP, e[2]), e[3])

func _build_things() -> void:
	_foam = Things.mat("plaster", Color(1.0, 0.98, 0.9), 6.0)
	var main: Array = [Things.beer(), Things.phone(), Things.stereo(), Things.water()]
	if ResourceLoader.exists("res://scenes/editor.tscn"):   # as in menu.gd
		main.insert(3, Things.house())
	_row("menu", main, 0.055, true)
	_row("difficulty", [Things.baby(), Things.beer(), Things.whiskey()], 0.42)
	_row("settings", [Things.mug(), Things.mug(), Things.papers()], MUG_GAP)
	_row("play", [Things.beer(), Things.two_beers()], 0.5)
	_row("together", [Things.stereo(), Things.house(), Things.phone()], 0.5)
	_lay_out("menu")

# packed: `gap` is the room between two things, else from centre to centre.
func _row(page: String, list: Array, gap: float, packed := false) -> void:
	var cx: float = (VIEWS[page][0] as Vector3).x
	var width := gap * (list.size() - 1)
	for d: Dictionary in list:
		width += 2.0 * float(d["hw"])
	var x := cx - width * 0.5
	for i in list.size():
		var hw: float = list[i]["hw"]
		_place(list[i], x + hw if packed else cx + (i - (list.size() - 1) * 0.5) * gap)
		x += 2.0 * hw + gap
	things[page] = list

func _place(d: Dictionary, x: float) -> Dictionary:
	d["x"] = x
	d["up"] = 0.0
	(d["node"] as Node3D).position = Vector3(x, TOP, FRONT)
	add_child(d["node"])
	return d

func _build_lights() -> void:
	var key := DirectionalLight3D.new()   # warm, from over the camera's shoulder
	key.rotation_degrees = Vector3(-38, 24, 0)
	key.light_color = Color(1.0, 0.82, 0.62)
	key.light_energy = 0.9
	add_child(key)
	for s: float in [-1.0, 1.0]:
		var l := OmniLight3D.new()
		l.position = Vector3(s * 2.4, 2.5, -2.1)
		l.omni_range = 5.0
		l.light_energy = 2.0
		add_child(l)
		_wash.append(l)
	_spot.spot_range = 3.0
	_spot.spot_angle = 11.0
	_spot.spot_attenuation = 0.4
	_spot.light_color = Color(1.0, 0.92, 0.7)
	_spot.light_energy = 0.0
	add_child(_spot)
	_spot.position = Vector3(0, 2.35, 0.75)
	_spot.rotation_degrees.x = -68.0
	_lobby_light.position = Vector3(0, 2.3, LOBBY_Z + 1.2)
	_lobby_light.omni_range = 4.0
	_lobby_light.light_color = Color(1.0, 0.88, 0.72)
	_lobby_light.light_energy = 1.6
	_lobby_light.visible = false
	add_child(_lobby_light)

# One rig per frame: they arrive behind the splash screen.
func _people() -> void:
	var ground := StaticBody3D.new()
	var gc := CollisionShape3D.new()
	gc.shape = WorldBoundaryShape3D.new()
	ground.add_child(gc)
	add_child(ground)
	for i in MATES.size():
		var c := _person(Templates.FLATMATES[MATES[i]], Vector3((i - 3) * 0.72, 0, -0.92))
		c.set_dance([1, 3, 2, 1, 2, 3, 1][i])
		c.grab("beer" if i % 3 != 2 else "long_drink")
		c.visible = _view != "lobby"
		_mates.append({"c": c, "wait": 2.5 + i * 0.7, "yaw": 0.0})
		await get_tree().process_frame
	_hang_shelf()
	await get_tree().process_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 5:
		var c := _person(Templates.random_guest(rng), Vector3([-2.7, -1.3, 0.35, 1.5, 2.9][i], 0, [-2.2, -2.7, -2.4, -2.8, -2.2][i]))
		c.rotation.y = [0.5, 2.6, -0.4, 0.3, -0.6][i]
		c.set_dance([4, 3, 4, 5, 3][i])
		await get_tree().process_frame
	for s: float in [-1.0, 1.0]:
		var c := _person(Templates.random_guest(rng), Vector3(s * 0.55, 0, -4.95))
		c.set_dance(4)
		await get_tree().process_frame

# The same shelf as in Nico's room, with what has been won so far.
func _hang_shelf() -> void:
	shelf = _put((load("res://scripts/acts/trophies.gd") as GDScript).SHELF.type, SHELF_AT)
	Shelf.fill(shelf, (load("res://scripts/acts/trophies.gd") as GDScript).shown().keys())
	var l := OmniLight3D.new()   # so that it shows from the drinks table
	l.position = SHELF_AT + Vector3(0, 0.5, 1.5)
	l.omni_range = 2.6
	l.light_color = Color(1.0, 0.86, 0.66)
	l.light_energy = 1.3
	add_child(l)

func _person(look: Dictionary, at: Vector3) -> Character:
	var c: Character = Character.new()
	c.setup(look)
	c.position = at
	add_child(c)
	return c

# ---------- what menu.gd calls ----------

# Which page's things lie on the spot the SHARED pages use (it stays while the camera is at the drinks or the lobby).
func _lay_out(page: String) -> void:
	_laid = page
	for pg: String in SHARED:
		for d: Dictionary in things[pg]:
			(d["node"] as Node3D).visible = pg == page

func go(page: String, instant := false) -> void:
	if not VIEWS.has(page) or page == _view and not instant:
		return
	_from = cam.transform
	_view = page
	_k = 1.0 if instant else 0.0
	if page in SHARED or page in ["title", "settings"]:
		_lay_out(page if page in SHARED else "menu")
	var lobby := page == "lobby"
	for m: Dictionary in _mates:   # the flatmates step aside for the players
		(m["c"] as Node3D).visible = not lobby
	for p: Variant in _lobby:
		if p != null:
			(p["c"] as Node3D).visible = lobby
	_lobby_light.visible = lobby

# 320x240 rect of a choice as seen from its page's resting camera.
func screen_rect(page: String, i: int) -> Rect2:
	var keep := cam.transform
	cam.transform = _look(page)
	var d: Dictionary = things[page][i]
	var a := cam.unproject_position(Vector3(d["x"] - d["hw"], TOP + d["h"], FRONT))
	var b := cam.unproject_position(Vector3(d["x"] + d["hw"], TOP, FRONT))
	cam.transform = keep
	return Rect2(a, b - a)

func focus(page: String, i: int) -> void:
	_focus = things[page][i] if i >= 0 else {}
	for m: Dictionary in _mates:   # whoever is near looks at it
		var d := Vector2(float(_focus.get("x", 0.0)) - (m["c"] as Node3D).position.x, FRONT + 0.92)
		m["yaw"] = clampf(atan2(d.x, d.y), -0.5, 0.5) if i >= 0 and absf(d.x) < 0.75 else 0.0

func cheer(laugh := false) -> void:
	for m: Dictionary in _mates:
		var c: Character = m["c"]
		if laugh and randf() < 0.4:
			c.laugh()
		else:
			c.cheers()
		m["wait"] = randf_range(3.0, 6.0)

func set_glass(i: int, k: float) -> void:
	Things.fill(things["settings"][i], k)

func smash(page: String, i: int) -> void:
	var d: Dictionary = things[page][i]
	var n := d["node"] as Node3D
	n.visible = false
	for k in 30:
		var foam := k >= 18
		var mi := MeshInstance3D.new()
		var m: PrimitiveMesh
		if foam:
			m = BoxMesh.new()
			(m as BoxMesh).size = Vector3.ONE * randf_range(0.008, 0.018)
		else:
			m = PrismMesh.new()
			(m as PrismMesh).size = Vector3(randf_range(0.02, 0.05), randf_range(0.02, 0.05), 0.004)
		mi.mesh = m
		mi.material_override = _foam if foam else d["shard"]
		var off := Vector3(randf_range(-0.05, 0.05), randf_range(0.02, d["h"]), randf_range(-0.04, 0.04))
		mi.position = n.position + off
		add_child(mi)
		var v := Vector3(off.x * 18.0 + randf_range(-0.3, 0.3), randf_range(0.5, 2.1), randf_range(-0.4, 0.7))
		_shards.append({"node": mi, "v": v, "w": Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12)), "t": 0.0})

func restore() -> void:
	for s: Dictionary in _shards:
		(s["node"] as Node3D).queue_free()
	_shards.clear()
	_lay_out(_laid)
	for d: Dictionary in things["difficulty"]:
		(d["node"] as Node3D).visible = true

# ---------- the lobby: the players side by side ----------

# 320x240 x of place i.
func lobby_screen(i: int) -> float:
	var keep := cam.transform
	cam.transform = _look("lobby")
	var x := cam.unproject_position(Vector3((i - 1.5) * LOBBY_GAP, 0, LOBBY_Z)).x
	cam.transform = keep
	return x

# looks: four numbers of net/looks.gd, -1 = nobody there.
func set_lobby(looks: Array) -> void:
	for i in _lobby.size():
		var p: Variant = _lobby[i]
		var n: int = looks[i]
		if p != null and p["look"] == n:
			continue
		if p != null:
			(p["c"] as Node).queue_free()
			_lobby[i] = null
		if n < 0:
			continue
		var c := _person(Looks.look(n), Vector3((i - 1.5) * LOBBY_GAP, 0, LOBBY_Z))
		c.visible = _view == "lobby"
		_lobby[i] = {"c": c, "look": n}

# ---------- every frame ----------

func _process(dt: float) -> void:
	dt = minf(dt, 0.1)
	_t += dt
	_camera(dt)
	_show(dt)
	_choices(dt)
	_shatter(dt)
	for m: Dictionary in _mates:
		_mate(m, dt)
	_sign.rotation = Vector3(0.025 * sin(_t * 1.1), 0, 0.012 * sin(_t * 0.8))

func _camera(dt: float) -> void:
	_k = minf(1.0, _k + dt / GLIDE)
	var k := _k * _k * (3.0 - 2.0 * _k)
	var to := _look(_view)
	var x := _from.interpolate_with(to, k) if _k < 1.0 else to
	if _k < 1.0:   # a little arc: up and back on the way
		x.origin += Vector3(0, 0.05, 0.18) * sin(PI * k)
	var far := 1.0 if _view == "title" else 0.0
	x.origin += Vector3(sin(_t * 0.5) * 0.08 * far, sin(_t * 0.7) * lerpf(0.003, 0.04, far), 0) * k
	cam.transform = x

func _show(dt: float) -> void:
	var beat := _t * PartyRoom.BPS
	var kick := exp(-fposmod(beat, 1.0) * 2.6)
	var sec := int(beat / PartyRoom.SECTION)
	var pal: Array = PartyRoom.PALETTES[sec % PartyRoom.PALETTES.size()]
	var ca: Color = pal[0]
	var cb: Color = pal[1]
	var la := ca.srgb_to_linear()
	var lb := cb.srgb_to_linear()
	var gain := 0.75
	Dj.club_sync(Vector3(la.r, la.g, la.b) * gain, Vector3(lb.r, lb.g, lb.b) * gain, beat, kick, 1.0, sec % 4)
	_wash[0].light_color = ca
	_wash[1].light_color = cb
	for l in _wash:
		l.light_energy = 1.4 + 1.2 * kick
	var on := not _focus.is_empty()
	_spot.light_energy = move_toward(_spot.light_energy, 5.0 if on else 0.0, dt * 20.0)
	if on:
		_spot.position.x = lerpf(_spot.position.x, _focus["x"], 1.0 - exp(-dt * 12.0))

func _choices(dt: float) -> void:
	for page: String in things:
		for d: Dictionary in things[page]:
			var n := d["node"] as Node3D
			var on := is_same(d, _focus)
			d["up"] = move_toward(d["up"], 1.0 if on else 0.0, dt * 6.0)
			var up: float = d["up"]
			var mug := d.has("beer")
			n.position.y = TOP + (0.012 if mug else 0.045 + 0.012 * sin(_t * 4.0)) * up
			if mug:
				n.rotation.y = 0.0
			elif d["hw"] > 0.1:   # wide things only sway
				n.rotation.y = -0.15 + sin(_t * 1.8) * 0.4 * up
			else:
				n.rotation.y = lerp_angle(n.rotation.y, sin(_t * 2.2) * 0.7 if on else 0.0, 1.0 - exp(-dt * 8.0))
			n.rotation.z = sin(_t * 3.0) * 0.07 * up if not mug else 0.0

func _shatter(dt: float) -> void:
	for s: Dictionary in _shards:
		var n := s["node"] as Node3D
		var v: Vector3 = s["v"]
		s["t"] += dt
		v.y -= GRAVITY * dt
		n.position += v * dt
		if n.position.y < TOP + 0.006 and n.position.z < 0.45 and v.y < 0.0:   # it lands on the table
			n.position.y = TOP + 0.006
			v = Vector3(v.x * 0.4, -v.y * 0.25, v.z * 0.4)
			s["w"] = (s["w"] as Vector3) * 0.3
		s["v"] = v
		n.rotation += (s["w"] as Vector3) * dt

func _mate(m: Dictionary, dt: float) -> void:
	var c: Character = m["c"]
	c.rotation.y = lerp_angle(c.rotation.y, m["yaw"], 1.0 - exp(-dt * 4.0))
	m["wait"] -= dt
	if m["wait"] > 0.0 or c.busy():
		return
	m["wait"] = randf_range(3.0, 7.0)
	var r := randf()
	if r < 0.45:
		c.drink()
	elif r < 0.65:
		c.cheers()
	elif r < 0.8:
		c.laugh()
	else:
		c.set_talking(not c.talking)
