# The party guests. Bakes a navmesh from the house (group "nav_src": house body + furniture; doors stay out, so
# doorways bake open), spawns COUNT guests (Character + Brain child), and answers spatial queries for their tasks.
# Lives in scenes/main.tscn after House and Player. Run with `-- --crowd-log` to print every task switch.
# Co-op: the host runs it all; a client (_show) has only the extras, drawn from the host's packets (net_extras), and
# `guests` = the mirror's copies (no Brain). No navmesh, no heroes, no flatmates, no DJs there.
extends Node3D

const L = preload("res://scripts/house_layout.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Brain = preload("res://scripts/crowd/brain.gd")
const Furniture = preload("res://scripts/furniture.gd")
const Pace = preload("res://scripts/pace.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Field = preload("res://scripts/crowd/field.gd")
const Rooms = preload("res://scripts/rooms.gd")
const NB = preload("res://scripts/neighbourhood.gd")

const HEROES := 12   # full guests: Character rig + Brain (personalities, tasks)
const EXTRAS := 120  # places in the fluid crowd: field.gd moves them, extras.gd draws them (Character looks, MultiMeshes)
const START := 80    # of those at the party when the game begins
const STREET := Vector3(-3.0, 0.0, 20.0)   # street end of the driveway: where people leave and arrive
const CELL := 0.1
const CELL_H := 0.05
const SPOT_TYPES := {"bar_l": "drink", "hall_fridge": "drink"}   # plus every table_* -> "table"
const DENSITY_T := 1.0   # s between room head counts
const NET_T := 0.1       # co-op: s between two packets of the extras
const HEAD_BYTES := 5    # ... party music off (bits), bathrooms locked (bits), staying, heads that are not extras, extras
const KITCHEN := "0:Kitchen"
const WINDOW_T := Vector2(60.0, 90.0)   # s between two windows being opened, the whole house together
const SMOKERS_IN := 2                   # heroes smoking indoors (on the way or lit) at most
const SMOKE_GAP := Vector2(8.0, 20.0)   # s between two of them being sent
const SCOLD_PAUSE := Vector2(30.0, 60.0)   # s after a telling-off before anybody else lights up
const HEROES_STAY := 4                  # detailed guests who never go: somebody to talk to and to challenge the player
const STAY_FRAMES := 30
const LEAVE_LINES := ["\"This party is dead. We're off.\"", "\"I've had more fun at the dentist.\"", "\"Right. Early night, I think.\"",
	"\"We're going somewhere with a pulse.\"", "\"Is that it? That's us, then.\"", "\"My own sofa is livelier than this.\"",
	"\"Thanks for having us. Briefly.\"", "\"Taxi's here. Thank God.\""]
const HAZE_MAX := 40                    # smoke puffs alive in the whole house
# Smoke that hangs in the air (after HAZE_SH in interior/party_room.gd): a soft billboard, banded and dithered,
# kept inside its room, faded right in front of the eye.
const HAZE_SH := "shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled;
instance uniform vec3 lo;
instance uniform vec3 hi;
instance uniform float fade = 0.0;
varying vec3 wp;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	wp = MODEL_MATRIX[3].xyz + (INV_VIEW_MATRIX[0].xyz * VERTEX.x + INV_VIEW_MATRIX[1].xyz * VERTEX.y) * s;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	VERTEX = (VIEW_MATRIX * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 e = smoothstep(vec3(0.0), vec3(0.3), min(wp - lo, hi - wp));
	float r = clamp(1.0 - length(UV - 0.5) * 2.0, 0.0, 1.0);
	float n = 0.75 + 0.25 * sin(wp.x * 7.0 + TIME * 0.5) * sin(wp.y * 9.0 + wp.z * 6.0 - TIME * 0.7);
	float a = smoothstep(0.0, 0.7, r) * n * e.x * e.y * e.z * smoothstep(0.4, 1.8, -VERTEX.z) * fade;
	vec2 c = mod(floor(FRAGCOORD.xy), 2.0);
	float dither = (c.x * 2.0 + c.y * 3.0 - c.x * c.y * 4.0 + 0.5) / 4.0;
	ALBEDO = vec3(0.36, 0.38, 0.46);   // blue-grey: stands out against the warm walls
	ALPHA = floor(a * 16.0 + dither) / 16.0;
}"
const SMOKE_ROOMS := ["0:Hallway", "0:Entrance", "1:Hallway", "1:Room 5", "2:Living room"]   # where the player passes

signal nav_ready
signal couple_ready(room_key: String)   # couple_start's two are inside and the door is locked

var region := NavigationRegion3D.new()
var guests: Array[CharacterBody3D] = []   # the heroes
var field = null                          # field.gd (extras simulation), after the bake
var flatmates: Node = null                # flatmates.gd, after the bake
var _solid: Array = []                    # heroes + table players: the Characters the extras flow around
var _net_t := 0.0
var _empty_t := 0.0
var _net_heads := [0, 0]  # client: [staying, heads that are not extras], as the host says
var _net_locked := 0
var _bath_list: Array = []   # every bathroom, in the same order on every computer
var _us := 0
var _ticks := 0
var ready_nav := false
var built := false       # everybody is there (pace.gd)
var rng := RandomNumberGenerator.new()
# kind -> Array of {"stand": Vector3 (navmesh point to walk to), "at": Vector3 (surface point, e.g. table top), "node"}
var _spots := {}
var _baths := {}    # bathroom key -> {"toilet": Node3D, "pos": Vector3 (stand point), "who": Node, "clogged": bool}
var _party := {}    # party room key -> bool (missing = on)
var _counts := {}   # room key ("" = outside) -> guests (heroes + extras), recounted every DENSITY_T
var _count_t := 0.0
var _entrance := Vector3.INF
var _window_t := 45.0
var _smoke_t := 20.0
var _hero_turn := true    # leave_group(): a detailed guest goes along every second time (not the first: party.gd speaks then)
var _line := 0            # the last of LEAVE_LINES shown
var _stay_n := 0          # staying(), counted every STAY_FRAMES
var _stay_at := -30
var _haze: Array = []     # the pool of smoke puffs: [MeshInstance3D, Tween]
var _haze_next := 0
var _kitchen := {}       # the kitchen door: {"door", "c", "outer", "inner", "link"} (empty until found)
var _couple := {}        # {"key", "who": [2], "spots": [2], "tries": [2], "there": [2], "locked", "ending", "out"}
var _spawned := 0

func _ready() -> void:
	add_to_group("crowd")
	if HEROES + EXTRAS == 0:
		region.free()
		built = true
		return   # no guests: skip the navmesh bake too
	rng.randomize()
	if Net.client():
		region.free()
		_show.call_deferred()
		return
	Brain.log_tasks = OS.get_cmdline_user_args().has("--crowd-log")
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_H)
	var nm := NavigationMesh.new()
	nm.cell_size = CELL
	nm.cell_height = CELL_H
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 45.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_src"
	var top := L.base(L.LEVELS.size() - 1) + 3.0
	var pr: Array = Rooms.PROPERTY   # house + garden, driveway, garage
	nm.filter_baking_aabb = AABB(Vector3(pr[0], -0.5, pr[1]), Vector3(pr[2] - pr[0], top + 0.5, pr[3] - pr[1]))
	region.navigation_mesh = nm
	add_child(region)
	region.bake_finished.connect(_on_baked)
	region.bake_navigation_mesh.call_deferred(true)   # after the whole scene (house, furniture) is in the tree

func _on_baked() -> void:
	# the navigation map picks the new mesh up on a later physics sync; until then queries return the origin. Never go on
	# without it: nobody would find a place (no crowd, flatmates and queue at the origin).
	var probe := Vector3((L.X0 + L.W) * 0.5, 0.0, (L.N + L.D) * 0.5)
	for i in range(1, 600):
		if closest(probe).length() > 0.01:
			break
		if i % 30 == 0:   # lost on the way: hand it over once more
			push_warning("crowd: the navigation map is late (%d)" % i)
			region.navigation_mesh = region.navigation_mesh.duplicate()
		await get_tree().physics_frame
	while Pace.on and not Pace.standing:   # the rest of the house is still going up
		await get_tree().process_frame
	if Pace.on:
		process_mode = Node.PROCESS_MODE_DISABLED   # nobody moves until everybody is there
	ready_nav = true
	if Brain.log_tasks:
		print("crowd: navmesh polygons ", region.navigation_mesh.get_polygon_count())
	_entrance = closest(Rooms.centre("0:Entrance"))
	_build_spots()
	if Pace.due(): await Pace.rest(self)
	_build_baths()
	await _spawn()
	if EXTRAS > 0:
		var ex: Node3D = await _make_extras()
		if Pace.due(): await Pace.rest(self)
		var fl := Field.new()
		await fl.build(self, EXTRAS, ex, 0 if Settings.practice else START)
		field = fl
		ex.set_count(field.pos.size())
		if Brain.log_tasks:
			print("crowd: extras ", field.pos.size(), " attractors ", field.attractors.map(func(a: Dictionary) -> String: return "%s@L%d" % [a.kind, a.lvl]))
	if ResourceLoader.exists("res://scripts/crowd/djs.gd"):   # the two DJs behind every dj_table (props/dj.gd)
		var djs: Node = load("res://scripts/crowd/djs.gd").new()
		djs.name = "DJs"
		add_child(djs)
		if Pace.due(): await Pace.rest(self)
	flatmates = load("res://scripts/crowd/flatmates.gd").new()
	flatmates.name = "Flatmates"
	add_child(flatmates)
	while not flatmates.built:
		await get_tree().process_frame
	process_mode = Node.PROCESS_MODE_INHERIT
	built = true
	nav_ready.emit()

func _make_extras() -> Node3D:
	var ex: Node3D = load("res://scripts/crowd/extras.gd").new()
	ex.name = "Extras"
	add_child(ex)
	var looks := rng
	if Net.running:   # the same guests on every computer
		looks = RandomNumberGenerator.new()
		looks.seed = Net.night_seed
	await ex.setup(EXTRAS, looks, Net.running)
	return ex

# ---------- co-op ----------

# A client's whole crowd.
func _show() -> void:
	var ex: Node3D = await _make_extras()
	ex.set_count(0)   # until the host says where they are
	var fl := Field.new()
	fl.extras = ex
	field = fl
	ready_nav = true
	built = true
	nav_ready.emit()

func _bath_keys() -> Array:
	if not _bath_list.is_empty():
		return _bath_list
	for l in L.LEVELS.size():
		for rn: String in L.LEVELS[l].rooms:
			if Rooms.is_bathroom(Rooms.key(l, rn)):
				_bath_list.append(Rooms.key(l, rn))
	return _bath_list

# Host -> clients (net/mirror.gd).
func _net_pack() -> PackedByteArray:
	var n: int = field.pos.size()
	var b := PackedByteArray()
	b.resize(HEAD_BYTES + n * 8)
	var off := 0
	for i in Rooms.PARTY.size():
		off |= int(not party_on(Rooms.PARTY[i])) << i
	var locked := 0
	var keys := _bath_keys()
	for i in mini(keys.size(), 8):
		locked |= int(bathroom_locked(keys[i])) << i
	b[0] = off
	b[1] = locked
	b[2] = mini(staying(), 255)
	b[3] = mini(head_count() - field.present(), 255)
	b[4] = n
	var code: PackedByteArray = field.extras.code
	for i in n:
		var at := HEAD_BYTES + i * 8
		var p: Vector3 = field.pos[i]
		for k in 3:
			b.encode_s16(at + k * 2, clampi(roundi(p[k] * 100.0), -32000, 32000))
		b[at + 6] = int(fposmod(field.yaw[i], TAU) / TAU * 256.0) % 256
		b[at + 7] = code[i]
	return b

# Client: the host's packet.
func net_extras(b: PackedByteArray) -> void:
	if field == null or not Net.client() or b.size() < HEAD_BYTES or b.size() != HEAD_BYTES + b[4] * 8:
		return
	for i in Rooms.PARTY.size():
		var on := b[0] & (1 << i) == 0
		if on != party_on(Rooms.PARTY[i]):
			set_party(Rooms.PARTY[i], on)
	_net_locked = b[1]
	_net_heads = [b[2], b[3]]
	field.net_apply(b, HEAD_BYTES, b[4])

# Bottles and cups put down by guests and players are no catalogue items, so the mirror's scan misses them.
func _share_empties() -> void:
	for n: Node in get_tree().get_nodes_in_group("empties"):
		if not n is Node3D or n.is_in_group("catalog") or n.is_queued_for_deletion():
			continue
		var at: Transform3D = (n as Node3D).global_transform
		if not n.has_meta("shared_at"):
			Net.mirror.add(n, "res://scripts/crowd/crowd.gd", {"kind": str(n.get_meta("kind", "beer"))})
		elif n.get_meta("shared_at") != at:
			Net.mirror.update(n, {})
		n.set_meta("shared_at", at)

static func net_make(data: Dictionary) -> Node3D:
	return Character.make_item(str(data.get("kind", "beer")))

static func net_update(_n: Node3D, _data: Dictionary) -> void:
	pass   # only ever moves

# ---------- every tick ----------

func _physics_process(dt: float) -> void:
	if field == null:
		return
	var players: Array = Net.players()
	var friends: Array = players.slice(1)   # the local one is first
	if Net.client():
		guests.assign(get_tree().get_nodes_in_group("guests").filter(func(g: Node) -> bool: return g is CharacterBody3D))
		field.net_step(dt, Net.local(), guests, friends)
		return
	_kitchen_tick()
	_couple_tick()
	_way_tick(dt)
	_area_tick(dt)
	if not Settings.practice:
		_habits(dt)
	_count_t -= dt
	if _count_t <= 0.0:
		_count_t = DENSITY_T
		_find_bodies()
		_recount()
		_hook_talk()
	var t0 := Time.get_ticks_usec()
	field.step(dt, Net.local(), _solid, friends)
	if Net.going:
		_net_t -= dt
		if _net_t <= 0.0:
			_net_t = NET_T
			Net.mirror.crowd(_net_pack())
		_empty_t -= dt
		if _empty_t <= 0.0:
			_empty_t = 0.5
			_share_empties()
	if Brain.log_tasks:   # step cost, averaged over 300 ticks
		_us += Time.get_ticks_usec() - t0
		_ticks += 1
		if _ticks == 300:
			print("crowd: field.step %.2f ms" % (_us / 300.0 / 1000.0))
			_us = 0
			_ticks = 0

# Guests open windows and light up inside every now and then.
func _habits(dt: float) -> void:
	_window_t -= dt
	if _window_t <= 0.0:
		_window_t = rng.randf_range(WINDOW_T.x, WINDOW_T.y) if _send_to_window() else 5.0
	_smoke_t -= dt
	if _smoke_t <= 0.0:
		_smoke_t = rng.randf_range(SMOKE_GAP.x, SMOKE_GAP.y) if _send_smoker() else 3.0

# Heroes plus the NPCs at the game tables (group "table_players", no Brain). Refreshed every DENSITY_T.
# Table players get an avoidance obstacle so heroes walk around them too.
func _find_bodies() -> void:
	_solid = guests.filter(func(g: Node) -> bool: return not is_gone(g))
	for n: Node in get_tree().get_nodes_in_group("table_players").filter(func(g: Node) -> bool: return not is_gone(g)):
		_solid.append(n)
		if not n.has_node("Obstacle") and not n.has_node("Brain"):   # (a Brain: it is walking home)
			var o := NavigationObstacle3D.new()
			o.name = "Obstacle"
			o.radius = 0.3
			o.height = 1.8
			o.use_3d_avoidance = true   # like the heroes' agents
			n.add_child(o)

# Speed factor for the player: a packed crowd slows them down (1 = free, down to 0.45).
func slow_factor() -> float:
	return field.player_slow if field != null else 1.0

func _spawn() -> void:
	var presets := Brain.load_presets()
	for i in (0 if Settings.practice else HEROES):
		var c: CharacterBody3D = Character.new()
		c.setup(Templates.random_guest(rng))
		c.name = "Guest%d" % i
		_spawned += 1
		c.add_to_group("guests")
		c.position = random_point(0) + Vector3(0, 0.05, 0)
		add_child(c)
		var b: Node = Brain.new()
		b.name = "Brain"
		c.add_child(b)
		b.setup(self, presets[rng.randi() % presets.size()], rng)
		guests.append(c)
		if Pace.due(): await Pace.rest(self)

# ---------- queries ----------

func closest(p: Vector3) -> Vector3:
	return NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, p)

# Random walkable point in a random room of `level` (-1: any level) that guests may use (Rooms.open_to_guests).
func random_point(level := -1) -> Vector3:
	for _try in 24:
		var lvl := level if level >= 0 else rng.randi() % L.LEVELS.size()
		var rooms: Dictionary = L.LEVELS[lvl].rooms
		var rn: String = rooms.keys()[rng.randi() % rooms.size()]
		var key := Rooms.key(lvl, rn)
		if not Rooms.open_to_guests(key):
			continue
		# party rooms with the music on are PARTY_W times as likely
		if not (Rooms.is_party(key) and party_on(key)) and rng.randf() * Field.PARTY_W > 1.0:
			continue
		var r: Array = rooms[rn]
		var p := Vector3(rng.randf_range(float(r[0]) + 0.4, float(r[2]) - 0.4), L.base(lvl),
			rng.randf_range(float(r[1]) + 0.4, float(r[3]) - 0.4))
		var q := closest(p)
		if q.distance_to(p) < 0.8 and absf(q.y - p.y) < 0.3 and reachable(q):   # not on a table top
			return q
	return _entrance if _entrance != Vector3.INF else closest(Rooms.centre("0:Entrance"))

# Random walkable point inside room `key` ("" = the back garden), or Vector3.INF.
func point_in(key: String) -> Vector3:
	var r: Array = Rooms.rect(key) if key != "" else _garden_rect()
	var y := L.base(Rooms.level_of(key)) if key != "" else 0.0
	for _try in 12:
		var p := Vector3(rng.randf_range(float(r[0]) + 0.4, float(r[2]) - 0.4), y,
			rng.randf_range(float(r[1]) + 0.4, float(r[3]) - 0.4))
		var q := closest(p)
		if q.distance_to(p) < 0.8 and absf(q.y - p.y) < 0.3:   # not on a table top
			return q
	return Vector3.INF

# Can a guest walk from the entrance (or `from`) to p? (Locked doors carry navmesh blockers, so locked rooms are
# islands; the unlocked kitchen is joined by its navigation link.)
func reachable(p: Vector3, from := Vector3.INF) -> bool:
	if _entrance == Vector3.INF:
		return true
	var path := NavigationServer3D.map_get_path(get_world_3d().navigation_map, from if from != Vector3.INF else _entrance, p, true)
	return not path.is_empty() and path[path.size() - 1].distance_to(p) < 0.6

# kind -> Array of {"stand", "at", "node"}. Kinds: drink, table, dance (party rooms whose party is on),
# smoke (balconies + garden), garden (back garden: smokers, heroes who found every bathroom busy).
func spots(kind: String) -> Array:
	if kind == "dance":
		return (_spots.get("dance", []) as Array).filter(func(s: Dictionary) -> bool: return party_on(s.room))
	return _spots.get(kind, [])

# Spot of `kind` nearest to `from` (straight-line), or {} if there is none.
func nearest_spot(kind: String, from: Vector3) -> Dictionary:
	var best := {}
	var bd := INF
	for s: Dictionary in spots(kind):
		var d := from.distance_to(s.stand)
		if d < bd:
			bd = d
			best = s
	return best

func _garden_rect() -> Array:   # x1, z1, x2, z2 of the back garden lawn (north of the house, inside the hedges)
	return [L.X0 - 7.5, NB.garden_end() + 1.2, L.W + 0.5, L.N - 1.5]

func _build_spots() -> void:
	_spots = {"drink": [], "table": [], "smoke": [], "dance": [], "garden": []}
	var house := get_parent().get_node_or_null("House")
	var djs: Array = []
	if house != null:
		var sizes := {}
		for e: Dictionary in Furniture.items:
			if e.get("size") is Array:
				sizes[int(e.id)] = Vector3(e.size[0], e.size[1], e.size[2])
		for id: int in house.furniture:
			if not is_instance_valid(house.furniture[id]):   # carried off and thrown away
				continue
			var n: Node3D = house.furniture[id]
			if not is_instance_valid(n):
				continue
			var type: String = n.get_meta("type", "")
			if type == "dj_table":
				djs.append(n)
			var kind: String = SPOT_TYPES.get(type, "table" if type.begins_with("table_") else "")
			if kind == "" or not Rooms.open_to_guests(Rooms.room_at(n.global_position)):
				continue
			var size: Vector3 = sizes.get(id, Catalog.items().get(type, {}).get("size", Vector3.ONE))
			var front := n.global_transform * Vector3(0, 0, size.z * 0.5 + 0.45)
			var stand := closest(front)
			if absf(stand.y - n.global_position.y) > 0.3 or stand.distance_to(front) > 1.0 or not reachable(stand):
				continue
			_spots[kind].append({"stand": stand, "at": n.global_position + Vector3(0, size.y, 0), "node": n})
	# dance floors: party rooms only, centred 2.2 m in front of a dj_table in the room, else the room centre
	for key: String in Rooms.PARTY:
		var c := Rooms.centre(key)
		for n: Node3D in djs:
			if Rooms.room_at(n.global_position) == key:
				c = n.global_transform * Vector3(0, 0, 2.2)
		for k in 5:
			var p := c + (Vector3.ZERO if k == 0 else Vector3(1.1, 0, 0).rotated(Vector3.UP, TAU * k / 4.0 + 0.4))
			var q := closest(p)
			if q.distance_to(p) < 0.8 and reachable(q):
				_spots["dance"].append({"stand": q, "at": q, "node": null, "room": key})
	# smoking: balconies guests can reach, and the back garden (also the heroes' emergency toilet)
	for lvl in L.LEVELS.size():
		var key := Rooms.key(lvl, "Balcony")
		if Rooms.rect(key).is_empty():
			continue
		for k in 5:
			var q := point_in(key)
			if q != Vector3.INF and reachable(q):
				_spots["smoke"].append({"stand": q, "at": q, "node": null})
	for k in 6:
		var q := point_in("")
		if q != Vector3.INF and reachable(q):
			_spots["garden"].append({"stand": q, "at": q, "node": null})
			if k < 3:
				_spots["smoke"].append({"stand": q, "at": q, "node": null})
	if Brain.log_tasks:
		for k: String in _spots:
			print("crowd: spots ", k, " ", (_spots[k] as Array).size())

# ---------- coming and going ----------

func street_exit() -> Vector3:
	return closest(STREET)

# n guests (extras only) walk home.
func leave(n: int) -> void:
	if field != null and not Net.client():
		var k: int = field.leave(n)
		if Brain.log_tasks:
			print("crowd: leave ", k, " heads ", head_count())

# A group goes home: up to n extras standing together (field.leave_group), and every second time one detailed guest
# with them, the one nearest the player, who says why. -> how many really set off.
func leave_group(n: int) -> int:
	if field == null or n <= 0 or Net.client():
		return 0
	var k: int = field.leave_group(n)
	_hero_turn = not _hero_turn
	if _hero_turn and _send_hero_home():
		k += 1
	_stay_at = -STAY_FRAMES
	if Brain.log_tasks:
		print("crowd: group of ", k, " leaves, staying ", staying())
	return k

func _send_hero_home() -> bool:
	if field._area_lvl >= 0:   # the way out may lead through the place kept empty
		return false
	var at_party := 0
	var pool: Array = []
	var talk := _talk_job()
	for g: CharacterBody3D in guests:
		if not _stays(g) or g.has_meta("kid") or g.get_node("Brain").is_flatmate:
			continue
		at_party += 1
		if g.visible and g.get_node("Brain").available() and not g.has_meta("door_guest") \
				and not (talk != null and talk.has_method("confronting") and talk.confronting(g)):
			pool.append(g)
	if at_party <= HEROES_STAY or pool.is_empty():
		return false
	var at: Array = Net.players().map(func(q: Node3D) -> Vector3: return q.global_position)
	if at.is_empty():
		at = [Vector3.ZERO]
	var far := func(g: Node3D) -> float:   # to the nearest player
		return at.map(func(p: Vector3) -> float: return g.global_position.distance_to(p) + absf(g.global_position.y - p.y) * 3.0).min()
	pool.sort_custom(func(a: Node3D, b: Node3D) -> bool: return far.call(a) < far.call(b))
	var hero: CharacterBody3D = pool[0]
	hero.get_node("Brain").go_home()
	var jobs := get_tree().get_first_node_in_group("jobs")
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	var near: Array = Net.players().filter(func(q: Node3D) -> bool:
		return hero.global_position.distance_to(q.global_position) < 8.0 and L.level_at(hero.global_position.y + 0.1) == L.level_at(q.global_position.y + 0.1))
	if hud != null and not near.is_empty():
		_line = (_line + rng.randi_range(1, LEAVE_LINES.size() - 1)) % LEAVE_LINES.size()   # never the same twice running
		for q: Node in near:
			Net.flash(q, LEAVE_LINES[_line], 3.0)
	return true

# At the party and not on the way out.
func _stays(g: Node) -> bool:
	if is_gone(g):
		return false
	var b: Node = g.get_node_or_null("Brain")   # none on a client
	return b == null or b.tasks.is_empty() or b.tasks[0].name != "leave"

# Guests who are neither gone nor on their way out (flatmates, DJs and table players not counted). Cached: asked
# every frame.
func staying() -> int:
	if field == null:
		return 0
	if Net.client():
		return _net_heads[0]
	if Engine.get_physics_frames() - _stay_at >= STAY_FRAMES:
		_stay_at = Engine.get_physics_frames()
		_stay_n = field.staying()
		for g: CharacterBody3D in guests:
			if _stays(g) and not g.get_node("Brain").is_flatmate:
				_stay_n += 1
	return _stay_n

# n gone extras come back in from the street.
func arrive(n: int) -> void:
	if field != null and not Net.client():
		var k: int = field.arrive(n)
		if Brain.log_tasks:
			print("crowd: arrive ", k, " heads ", head_count())

# The party is over: everybody walks out (heroes, flatmates, extras, table players, DJs).
func leave_all() -> void:
	if Net.client():
		return
	keep_clear([])
	if field != null:
		field.leave_all()
	if flatmates != null:
		flatmates.abort_all()
	_drop_couple()
	var walkers: Array = guests.duplicate()
	for n: Node in get_tree().get_nodes_in_group("table_players"):
		var game := n.get_parent()
		game.set_physics_process(false)   # or it steers its players back to their seats
		walkers.append(n)
	var djs := get_node_or_null("DJs")
	if djs != null:
		djs.set_process(false)
		walkers.append_array(djs.get_children())
	for c: CharacterBody3D in walkers:
		if is_gone(c):
			continue
		var b: Node = c.get_node_or_null("Brain")
		if b == null:   # table players and DJs never had a mind: one just to walk out
			c.set_dance(0)
			c.add_to_group("guests")   # doors open for them
			b = Brain.new()
			b.name = "Brain"
			c.add_child(b)
			b.setup(self, {}, rng)
		if c.has_node("Obstacle"):   # a table player's own avoidance obstacle would shove it
			c.get_node("Obstacle").free()
		b.go_home()

# A Character reached the street (brain.gd Leave): it disappears but stays in `guests`.
func vanish(c: CharacterBody3D) -> void:
	c.set_meta("gone", true)
	c.visible = false
	c.velocity = Vector3.ZERO
	c.collision_layer = 0
	c.collision_mask = 0
	for g: String in ["guests", "characters", "table_players"]:
		if c.is_in_group(g):
			c.remove_from_group(g)
	var b: Node = c.get_node_or_null("Brain")
	if b != null:
		b.agent.avoidance_enabled = false
	c.process_mode = Node.PROCESS_MODE_DISABLED

func is_gone(c: Node) -> bool:
	return c.has_meta("gone")

# Guests at the party right now (extras and heroes, flatmates included).
func head_count() -> int:
	var n: int = field.present() if field != null else 0
	if Net.client():
		return n + int(_net_heads[1])
	for g: Node in guests:
		if not is_gone(g):
			n += 1
	return n

# ---------- party rooms (Rooms.PARTY) ----------

func party_on(key: String) -> bool:
	return bool(_party.get(key, true))

# Music off/on in a party room (receiver overheated): its dance spots and dance attractors switch with it.
func set_party(key: String, on: bool) -> void:
	_party[key] = on
	if field != null:
		field.set_party(key, on)

# ---------- head counts (coarse grid: one tile per room, "" = outside) ----------

func _recount() -> void:
	_counts.clear()
	for g in _solid:
		if not is_instance_valid(g) or is_gone(g):
			continue
		var k := Rooms.room_at(g.global_position)
		_counts[k] = int(_counts.get(k, 0)) + 1
	if field != null:
		for i in field.pos.size():
			if field.gone[i] == 1:
				continue
			var k := Rooms.room_at(field.pos[i])
			_counts[k] = int(_counts.get(k, 0)) + 1
	_count_log += 1
	if Brain.log_tasks and _count_log % 15 == 0:
		print("crowd: heads ", _counts)

var _count_log := 0

func room_counts() -> Dictionary:
	return _counts

# Score of room `key` seen from p: head count over distance (other levels count 4 m farther per level).
func room_score(key: String, p: Vector3) -> float:
	var c := Rooms.centre(key) if key != "" else Vector3((_garden_rect()[0] + _garden_rect()[2]) * 0.5, 0.0, (_garden_rect()[1] + _garden_rect()[3]) * 0.5)
	var d := Vector2(c.x - p.x, c.z - p.z).length() + 4.0 * absf(c.y - p.y) / 3.0
	return float(_counts.get(key, 0)) / (1.0 + d / 8.0)

# The busiest room near p that guests may use: {"key", "pos" (walkable point in it), "count"}, or {}.
func densest_room_near(p: Vector3, exclude := "") -> Dictionary:
	var best := ""
	var bs := -1.0
	for key: String in _counts:
		if key == exclude or (key != "" and not Rooms.open_to_guests(key)):
			continue
		var s := room_score(key, p)
		if s > bs:
			bs = s
			best = key
	if bs <= 0.0:
		return {}
	var q := point_in(best)
	if q == Vector3.INF:
		return {}
	return {"key": best, "pos": q, "count": int(_counts.get(best, 0))}

# ---------- bathrooms (heroes pee; the player unclogs) ----------

func _build_baths() -> void:
	_baths.clear()
	var house := get_parent().get_node_or_null("House")
	if house == null:
		return
	for id: int in house.furniture:
		if not is_instance_valid(house.furniture[id]):   # carried off and thrown away
			continue
		var n: Node3D = house.furniture[id]
		if not is_instance_valid(n) or n.get_meta("type", "") != "toilet":
			continue
		var key := Rooms.room_at(n.global_position)
		if not Rooms.is_bathroom(key):
			continue
		# the stand point must be inside this bathroom and walkable from the entrance
		var stand := Vector3.INF
		for off: Vector3 in [Vector3(0, 0, 0.75), Vector3(0, 0, 0.55), Vector3(0, 0, 1.0), Vector3(0.6, 0, 0.4), Vector3(-0.6, 0, 0.4)]:
			var q := closest(n.global_transform * off)
			if Rooms.room_at(q) == key and absf(q.y - n.global_position.y) < 0.3 and reachable(q):
				stand = q
				break
		if stand == Vector3.INF:
			if Brain.log_tasks:
				print("crowd: toilet in ", key, " has no reachable stand point")
			continue
		_baths[key] = {"toilet": n, "pos": stand, "who": null, "clogged": false}
	if Brain.log_tasks:
		print("crowd: toilets ", _baths.keys())

# [{"key", "toilet": Node3D, "pos": Vector3}] for every bathroom with a toilet.
func toilets() -> Array:
	var out := []
	for k: String in _baths:
		out.append({"key": k, "toilet": _baths[k].toilet, "pos": _baths[k].pos})
	return out

func _player_in(key: String) -> bool:
	return Net.players().any(func(p: Node3D) -> bool: return Rooms.room_at(p.global_position) == key)

# A hero has it reserved, or the player is inside.
func bathroom_occupied(key: String) -> bool:
	if not _baths.has(key):
		return false
	var w: Variant = _baths[key].who
	return (w != null and is_instance_valid(w)) or _player_in(key)

func clogged(key: String) -> bool:
	return _baths.has(key) and bool(_baths[key].clogged)

func set_clogged(key: String, on: bool) -> void:
	if _baths.has(key):
		_baths[key].clogged = on

# Nearest free, unclogged bathroom for `who` (a hero): reserves it and returns {"key", "toilet": Vector3 stand point},
# or {} when every one is busy (then the hero goes to the garden).
func reserve_bathroom(who: Node3D) -> Dictionary:
	var best := ""
	var bd := INF
	for k: String in _baths:
		if bathroom_occupied(k) or clogged(k):
			continue
		var p: Vector3 = _baths[k].pos
		var d := Vector2(p.x - who.global_position.x, p.z - who.global_position.z).length() + 6.0 * absf(p.y - who.global_position.y) / 3.0
		if d < bd:
			bd = d
			best = k
	if best == "":
		return {}
	_baths[best].who = who
	if Brain.log_tasks:
		print("crowd: %s reserves %s" % [who.name, best])
	return {"key": best, "toilet": _baths[best].pos}

func release_bathroom(who: Node3D) -> void:
	for k: String in _baths:
		if _baths[k].who == who:
			_baths[k].who = null
			if Brain.log_tasks:
				print("crowd: %s leaves %s" % [who.name, k])

# Door rule (door.gd): shut while the hero who reserved it is at the toilet. Not as soon as they are inside the
# room rect: on the threshold the closing leaf pushed them back out, it reopened, and they never got in.
# Never with a player inside: whoever walked in meanwhile gets out again.
func bathroom_locked(key: String) -> bool:
	if _player_in(key):
		return false
	if Net.client():
		var i := _bath_keys().find(key)
		return i >= 0 and _net_locked & (1 << i) != 0
	if not _couple.is_empty() and _couple.key == key:
		return _couple.locked
	if not _baths.has(key):
		return false
	var w: Variant = _baths[key].who
	if w == null or not is_instance_valid(w):
		return false
	var p: Vector3 = (w as Node3D).global_position
	return Rooms.room_at(p) == key and p.distance_to(_baths[key].pos) < 1.0

# ---------- kitchen (an island in the navmesh; the framed door is in group "kitchen_door") ----------

func _find_kitchen() -> Dictionary:
	if not _kitchen.is_empty() and is_instance_valid(_kitchen.door):
		return _kitchen
	var door := get_tree().get_first_node_in_group("kitchen_door") as Node3D
	var r := Rooms.rect(KITCHEN)
	if door == null or r.is_empty():
		return {}
	var c: Vector3 = door.centre   # world space
	c.y = L.base(0)
	var n := Vector3.LEFT   # out of the kitchen: across the nearest edge of its room
	var best := absf(c.x - float(r[0]))
	for e: Array in [[absf(c.x - float(r[2])), Vector3.RIGHT], [absf(c.z - float(r[1])), Vector3.FORWARD], [absf(c.z - float(r[3])), Vector3.BACK]]:
		if float(e[0]) < best:
			best = e[0]
			n = e[1]
	var link := NavigationLink3D.new()
	link.name = "KitchenLink"
	link.start_position = closest(c + n * 0.75)
	link.end_position = closest(c - n * 0.75)
	link.enabled = door.unlocked
	add_child(link)
	_kitchen = {"door": door, "c": c, "outer": link.start_position, "inner": link.end_position, "link": link}
	return _kitchen

func in_kitchen(p: Vector3) -> bool:
	return Rooms.room_at(p) == KITCHEN

func kitchen_unlocked() -> bool:
	return not _find_kitchen().is_empty() and bool(_kitchen.door.unlocked)

# The navigation link through the kitchen door is off while it is locked: a flatmate fetches the shared key from the fridge
# as a stop of their route and unlocks it there (jobs/puke_job.gd).
# Keeps the navigation link in step with the door.
func _kitchen_tick() -> void:
	if _find_kitchen().is_empty():
		return
	var open: bool = _kitchen.door.unlocked
	if _kitchen.link.enabled != open:
		_kitchen.link.enabled = open

# ---------- smoking ----------

# Heroes with a lit cigarette indoors (not the player, not those told off and on their way out).
func inside_smokers() -> int:
	var n := 0
	if Net.client():
		return n
	for g: Variant in guests:   # a client's copy may be gone already
		if not is_instance_valid(g) or g.held_l == null or is_gone(g):
			continue
		var b: Node = g.get_node("Brain")
		if not b.outside_only and not b.is_flatmate and b.inside(g.global_position):
			n += 1
	return n

# 0..1: how much of an indoor smoker's smoke somebody at p is in: 0 from 3.5 m, 1 at 1 m; same floor, and the same
# room or nothing in between (the player's own cigarette is not one of them).
func smoke_near(p: Vector3) -> float:
	var out := 0.0
	for g: Variant in guests:   # a client's copy may be gone already
		if not is_instance_valid(g) or g.held_l == null or is_gone(g):
			continue
		var at: Vector3 = g.global_position
		var b: Node = g.get_node_or_null("Brain")   # none on a client
		var room := Rooms.room_at(at)
		if (b != null and (b.outside_only or b.is_flatmate)) or room == "" or Rooms.is_balcony(room) or L.level_at(at.y + 0.1) != L.level_at(p.y + 0.1):
			continue
		var k := clampf((3.5 - Vector2(at.x - p.x, at.z - p.z).length()) / 2.5, 0.0, 1.0)
		if k <= out:
			continue
		if Rooms.room_at(p) != Rooms.room_at(at):
			var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, 1.5, 0), at + Vector3(0, 1.5, 0), 1)
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
				continue
		out = k
	return out

# One puff of lasting smoke at `at` in the room `box` ([x1, z1, x2, z2], floor y0 .. y1): drifts by `drift` over
# `life` s, grows from size0 to size1 (m). From a pool of HAZE_MAX: the oldest makes way.
func haze_puff(at: Vector3, box: Array, y0: float, y1: float, drift: Vector3, size0: float, size1: float, life: float, alpha: float) -> void:
	if _haze.is_empty():
		var sh := Shader.new()
		sh.code = HAZE_SH
		var mat := ShaderMaterial.new()
		mat.shader = sh
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 0.75)
		quad.material = mat
		for i in HAZE_MAX:
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
			mi.visible = false
			add_child(mi)
			_haze.append([mi, null])
	var slot: Array = _haze[_haze_next]
	_haze_next = (_haze_next + 1) % HAZE_MAX
	var q: MeshInstance3D = slot[0]
	if slot[1] != null:
		(slot[1] as Tween).kill()
	q.set_instance_shader_parameter("lo", Vector3(box[0], y0, box[1]) - Vector3.ONE * 0.1)
	q.set_instance_shader_parameter("hi", Vector3(box[2], y1, box[3]) + Vector3.ONE * 0.1)
	q.set_instance_shader_parameter("fade", 0.0)
	q.global_position = at
	q.scale = Vector3.ONE * size0
	q.visible = true
	var tw := q.create_tween().set_parallel(true)
	tw.tween_property(q, "global_position", at + drift, life)
	tw.tween_property(q, "scale", Vector3.ONE * size1, life)
	tw.tween_method(func(t: float) -> void:
		q.set_instance_shader_parameter("fade", alpha * minf(1.0, t * 10.0) * (1.0 - smoothstep(0.6, 1.0, t))), 0.0, 1.0, life)
	tw.chain().tween_callback(q.hide)
	slot[1] = tw

# A telling-off: nobody else lights up for a while, those still looking for their spot forget about it.
func pause_smoking() -> void:
	_smoke_t = maxf(_smoke_t, rng.randf_range(SCOLD_PAUSE.x, SCOLD_PAUSE.y))
	for g: CharacterBody3D in guests:
		if g.held_l == null and not is_gone(g):
			g.get_node("Brain").smoke_at = Vector3.INF

# Sends a free hero to have a smoke in a room the player passes (their own floor twice as likely). False: enough
# smokers, the shot shift is on, or nobody is free.
func _send_smoker() -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and jobs.get("locked") == true:
		return false
	var smoking := 0
	var pool: Array = []
	var told: Array = []
	var talk := _talk_job()
	for g: CharacterBody3D in guests:
		if is_gone(g):
			continue
		var b: Node = g.get_node("Brain")
		if not b.is_flatmate and not b.outside_only and (b.smoke_at != Vector3.INF or (g.held_l != null and b.inside(g.global_position))):
			smoking += 1
		elif g.visible and b.available() and not g.has_meta("door_guest") and g.held_l == null \
				and b.task_name() in ["", "wander", "dance", "drink"] \
				and not (talk != null and talk.has_method("confronting") and talk.confronting(g)):
			(told if b.outside_only else pool).append(g)
	if smoking >= SMOKERS_IN:
		return false
	if pool.is_empty():   # everybody has been told off by now: one of them has forgotten
		pool = told
	if pool.is_empty():
		return false
	var rooms: Array = SMOKE_ROOMS.duplicate()
	for q: Node3D in Net.players():
		var lvl := L.level_at(q.global_position.y + 0.1)
		rooms.append_array(SMOKE_ROOMS.filter(func(k: String) -> bool: return Rooms.level_of(k) == lvl))
	var p := point_in(rooms[rng.randi() % rooms.size()])
	if p == Vector3.INF or not reachable(p):
		return false
	var best: Node3D = null
	var bd := INF
	for g: CharacterBody3D in pool:
		var d := g.global_position.distance_to(p) + absf(g.global_position.y - p.y) * 3.0
		if d < bd:
			bd = d
			best = g
	var brain: Node = best.get_node("Brain")
	brain.outside_only = false
	brain.smoke_at = p
	return true

# ---------- windows ----------

# A free hero goes to open a shut window (never the kitchen's). False: nobody or nothing to do it.
func _send_to_window() -> bool:
	var shut: Array = get_tree().get_nodes_in_group("windows").filter(func(w: Node) -> bool:
		return not w.open and w.key != KITCHEN and Rooms.open_to_guests(w.key) and w.can_open())
	while not shut.is_empty():
		var w: Node3D = shut.pop_at(rng.randi() % shut.size())
		var q := Vector3.INF   # floor beside it, else a bit further into the room (furniture under the window)
		var into: Vector3 = (Rooms.centre(w.key) - (w.at as Vector3)).normalized()
		for k in 3:
			q = flatmates._stand(w.at + Vector3(into.x, 0, into.z) * k)
			if q != Vector3.INF:
				break
		if q == Vector3.INF:
			continue
		var best: Node = null
		var bd := INF
		for g: CharacterBody3D in guests:
			var b: Node = g.get_node("Brain")
			if is_gone(g) or not b.available() or b.task_name() not in ["wander", "chat", "dance"]:
				continue
			var d := g.global_position.distance_to(w.at) + 5.0 * absf(g.global_position.y - w.at.y)
			if d < bd:
				bd = d
				best = b
		if best != null:
			best.window = w
			best.window_stand = q
			return true
	return false

# ---------- orders for the jobs ----------

func _talk_job() -> Node:
	var jobs := get_tree().get_first_node_in_group("jobs")
	return jobs.get_node_or_null("talk_job") if jobs != null else null

func _hook_talk() -> void:
	var t := _talk_job()
	if t != null and t.has_signal("confront_done") and not t.is_connected("confront_done", _confronted):
		t.connect("confront_done", _confronted)

# After a confrontation they are a normal guest again (unless thrown out meanwhile).
func _confronted(hero: Node) -> void:
	if is_instance_valid(hero) and not is_gone(hero) and hero.has_node("Brain"):
		hero.get_node("Brain").free_mind()

# Shown the door: walks to the street, gone for good.
func kick_out(hero: CharacterBody3D) -> void:
	if Net.client() or hero == null or is_gone(hero):
		return
	var b: Node = hero.get_node_or_null("Brain")
	if b == null or b.is_flatmate:
		return
	if in_couple(hero):
		_drop_couple()
	hero.add_to_group("guests")
	b.go_home()

# A new guest at the street end of the driveway. Stands there until told (brain.walk_to / free_mind).
# template {} = a random look; meters: any of Brain.METERS (1..5), the rest random.
func add_guest(template: Dictionary, meters: Dictionary) -> Character:
	var c := Character.new()
	c.setup(template if not template.is_empty() else Templates.random_guest(rng))
	c.name = "Guest%d" % _spawned
	_spawned += 1
	if template.get("kid", false):   # a child: no drinks, no smoking, no fights, never picked for a job (brain.gd)
		c.set_meta("kid", true)
	c.add_to_group("guests")
	c.position = closest(STREET + Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 0.3))) + Vector3(0, 0.05, 0)
	add_child(c)
	var b: Node = Brain.new()
	b.name = "Brain"
	c.add_child(b)
	var presets := Brain.load_presets()
	b.setup(self, presets[rng.randi() % presets.size()], rng)
	for m: String in Brain.METERS:
		if meters.has(m):
			b.meters[m] = clampi(int(meters[m]), 1, 5)
	b._build_life()
	b.walk_to(c.position, Callable())
	guests.append(c)
	return c

# A hero nobody's job is using: kind "drunk", "aggressive" (rather than none: a calmer one) or "any". Null if there is none.
func pick_hero(kind: String) -> Character:
	var pool: Array = guests.filter(func(g: Node) -> bool:
		if is_gone(g) or not g.visible:
			return false
		var t := _talk_job()
		if t != null and t.has_method("confronting") and t.confronting(g):
			return false
		var b: Node = g.get_node("Brain")
		if not b.available():
			return false
		return kind != "drunk" or int(b.meters["alcoholic"]) >= 4)
	if kind == "aggressive":
		var hot: Array = pool.filter(func(g: Node) -> bool: return int(g.get_node("Brain").meters["aggressive"]) >= 4)
		if not hot.is_empty():
			pool = hot
	return pool[rng.randi() % pool.size()] if not pool.is_empty() else null

# Full guests whose drinking shows (brain.gd caps it).
func wobblers() -> int:
	var n := 0
	for g: Node3D in guests:
		var b: Node = g.get_node_or_null("Brain")
		if not is_gone(g) and b != null and b.drunk >= Brain.WOBBLY:
			n += 1
	return n

# ---------- couples in the bathroom ----------

# The bathroom's door: {"c": opening centre on the floor, "n": unit vector into the room}, or {}.
func _door_of(key: String) -> Dictionary:
	var lvl := Rooms.level_of(key)
	for w: Array in L.LEVELS[lvl].walls:
		var a := Vector3(w[0], L.base(lvl), w[1])
		var along := (Vector3(w[2], L.base(lvl), w[3]) - a).normalized()
		for o: Array in w[5]:
			if not String(o[2]).ends_with("door"):
				continue
			var c := a + along * float(o[0])
			var n := along.cross(Vector3.UP)
			for s: float in [1.0, -1.0]:
				if Rooms.room_at(c + n * s * 0.6 + Vector3(0, 0.1, 0)) == key and Rooms.room_at(c - n * s * 0.6 + Vector3(0, 0.1, 0)) != key:
					return {"c": c, "n": n * s}
	return {}

# Floor point just outside the bathroom's door (INF: no such door).
func bathroom_door(key: String) -> Vector3:
	var d := _door_of(key)
	return closest(d.c - d.n * 0.7) if not d.is_empty() else Vector3.INF

func in_couple(c: Node) -> bool:
	return not _couple.is_empty() and c in _couple.who

# Two guests walk into that bathroom and lock it (couple_ready once they have). False if it is busy or nobody is free.
func couple_start(key: String) -> bool:
	if not _couple.is_empty() or not _baths.has(key) or bathroom_occupied(key) or clogged(key):
		return false
	var d := _door_of(key)
	if d.is_empty():
		return false
	var t := _talk_job()
	var near: Array = guests.filter(func(g: Node) -> bool:
		return not is_gone(g) and g.visible and g.get_node("Brain").available() \
			and not (t != null and t.has_method("confronting") and t.confronting(g)))
	if near.size() < 2:
		return false
	var away := func(g: Node3D) -> float: return g.global_position.distance_to(d.c) + 4.0 * absf(g.global_position.y - d.c.y)
	near.sort_custom(func(x: Node3D, y: Node3D) -> bool: return away.call(x) < away.call(y))   # the two closest: no long wait
	var spots2 := []
	var side: Vector3 = (d.n as Vector3).cross(Vector3.UP)
	for s: float in [-0.4, 0.4]:
		var q := closest(d.c + d.n * 0.9 + side * s)
		if Rooms.room_at(q) != key or not reachable(q):
			q = _baths[key].pos + side * s * 0.5
		spots2.append(q)
	_couple = {"key": key, "who": [near[0], near[1]], "spots": spots2, "tries": [0, 0], "there": [false, false],
		"locked": false, "ending": false, "out": [false, false], "door": d, "t": 0.0}
	_baths[key].who = near[0]
	for i in 2:
		_couple_walk(i)
	return true

func _couple_walk(i: int) -> void:
	var d: Dictionary = _couple.door
	var mine := _couple
	_couple.who[i].get_node("Brain").walk_to(_couple.spots[i], func(ok: bool) -> void:
		if not is_same(mine, _couple) or mine.ending:
			return
		if ok:
			mine.there[i] = true
		else:
			mine.tries[i] += 1
			if mine.tries[i] > 2:   # wedged somewhere: put them there
				mine.who[i].global_position = mine.spots[i] + Vector3(0, 0.05, 0)
			_couple_walk.call_deferred(i), d.c - d.n + Vector3(0, 1.2, 0))

func _couple_tick() -> void:
	if _couple.is_empty():
		return
	if not _couple.ending:
		# never shut the player in with them
		for i in 2:   # stopped short, in the doorway: in with them
			if not _couple.locked and _couple.there[i] and Rooms.room_at(_couple.who[i].global_position + Vector3(0, 0.1, 0)) != _couple.key:
				_couple.there[i] = false
				_couple.tries[i] += 1
				if _couple.tries[i] > 2:
					_couple.spots[i] = _baths[_couple.key].pos
					_couple.who[i].global_position = _couple.spots[i] + Vector3(0, 0.05, 0)
				_couple_walk(i)
		if not _couple.locked and _couple.there[0] and _couple.there[1] and not _player_in(_couple.key):
			_couple.locked = true
			couple_ready.emit(_couple.key)
		return
	_couple.t += get_physics_process_delta_time()
	for i in 2:
		if not _couple.out[i] and (Rooms.room_at(_couple.who[i].global_position) != _couple.key or _couple.t > 20.0):
			_couple.out[i] = true
	if _couple.out[0] and _couple.out[1]:
		release_bathroom(_couple.who[0])
		_couple = {}

# The door opens and both come out, red-faced.
func couple_end() -> void:
	if _couple.is_empty() or _couple.ending:
		return
	_couple.ending = true
	_couple.locked = false
	_couple.t = 0.0
	var d: Dictionary = _couple.door
	var side: Vector3 = (d.n as Vector3).cross(Vector3.UP)
	for i in 2:
		var c: CharacterBody3D = _couple.who[i]
		var b: Node = c.get_node("Brain")
		var out := closest(d.c - d.n * 1.1 + side * (i * 1.2 - 0.6))
		b.walk_to(out, func(_ok: bool) -> void:
			if c.has_method("embarrassed"):
				c.embarrassed()
			get_tree().create_timer(3.0, false).timeout.connect(b.free_mind))

func _drop_couple() -> void:
	if _couple.is_empty():
		return
	var who: Array = _couple.who
	release_bathroom(who[0])
	_couple = {}
	for c: CharacterBody3D in who:
		if not is_gone(c):
			c.get_node("Brain").free_mind()

# ---------- making way for the paramedics (party/ambulance.gd) ----------

var _way_on := false
var _aside := {}         # guest -> true: stands aside (mind held still, crowd.gd moves them)

# Everybody clears the lane along `points` and watches `look`. Call it again as it moves on; no points = over.
func make_way(points: PackedVector3Array, look := Vector3.ZERO) -> void:
	_way_on = not points.is_empty()
	if field != null:
		field.set_way(points, look)

func _way_tick(dt: float) -> void:
	if not _way_on and _aside.is_empty():
		return
	for c: CharacterBody3D in guests:
		var b: Node = c.get_node_or_null("Brain")
		if b == null or is_gone(c):
			_aside.erase(c)
			continue
		var v: Vector3 = field.way_push(c.global_position, c.get_index()) if _way_on else Vector3.INF
		if _aside.has(c):
			if not b._still or b.down:   # somebody else has other plans for them
				_aside.erase(c)
			elif v == Vector3.INF:
				_aside.erase(c)
				c.move_dir = Vector3.ZERO
				b.hold_still(false)
			else:
				_step_aside(c, v, dt)
		elif v != Vector3.INF and _may_step_aside(c, b):
			_aside[c] = true
			b.hold_still(true)

func _step_aside(c: CharacterBody3D, v: Vector3, dt: float) -> void:
	c.move_dir = v
	if v == Vector3.ZERO and not c.busy():
		var o: Vector3 = field._way_look - c.global_position
		c.rotation.y = lerp_angle(c.rotation.y, atan2(o.x, o.z), minf(1.0, dt * 5.0))

# Whoever is in the middle of something (a talk, an order, an errand, the bathroom) goes on with it.
func _may_step_aside(c: Node3D, b: Node) -> bool:
	if b._still or b.down or b.talk_on or not b.post.is_empty() or not b.errand.is_empty() or b.task_name() in ["stagger", "leave", "pee", "window"] or in_couple(c):
		return false
	var t := _talk_job()
	return not (t != null and t.has_method("confronting") and t.confronting(c))

# ---------- a place kept empty (party/police.gd) ----------

const OUT_SPEED := 1.6
var _kept := false
var _was := {}           # Character -> where it stood a tick ago
var _led := {}           # Character -> true: moved from here (anim_speed set)

# Nobody enters the polygons (x, z) on level `l`; whoever is in there walks out. Call it again to change them, [] = over.
func keep_clear(polys: Array, l := 0) -> void:
	if field == null or Net.client() or (polys.is_empty() and not _kept):
		return
	_kept = not polys.is_empty()
	field.set_area(polys, l)
	if _kept:
		return
	for c: Variant in _led.keys():
		if is_instance_valid(c):
			_let_go(c)
	_was.clear()
	for c: CharacterBody3D in guests:   # whoever gave up reaching a place in there tries again
		var b: Node = c.get_node_or_null("Brain")
		if b != null and not b.post.is_empty() and b.post.failed:
			b.post.failed = false
			b.post.t = 0.0
			if b.task_name() == "goto":
				b.current.tries = 0

# Is there still somebody in the place kept empty?
func in_clear() -> bool:
	if not _kept:
		return false
	for i in field.pos.size():
		if field.gone[i] == 0 and field.in_area(field.pos[i]):
			return true
	return get_tree().get_nodes_in_group("characters").any(func(c: Node) -> bool: return _movable(c) and field.in_area(c.global_position))

# During a cut: everybody in there stands outside at once. hide: those who cannot be moved (seated, lying, in a talk)
# are not in the picture.
func clear_now(hide := false) -> void:
	if not _kept:
		return
	var taken := []
	field.clear_area(taken)
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if c.has_meta("police") or c.is_in_group("bodies") or not field.in_area(c.global_position):
			continue
		var to: Vector3 = field.area_exit(c.global_position, taken) if _movable(c) else Vector3.INF
		if to != Vector3.INF:
			c.global_position = to + Vector3(0, 0.03, 0)
			_was[c] = c.global_position
		elif hide:
			c.visible = false
			for item: String in ["held", "held_l"]:   # what they hold is not their child
				if c.get(item) is Node3D and is_instance_valid(c.get(item)):
					c.get(item).visible = false

# Not the officers and medics, nor who sits at a table, lies there, is led or in a talk with the player.
func _movable(c: Node) -> bool:
	if c.has_meta("police") or c.collision_layer == 0 or is_gone(c) or not c.visible or c._leaning or c._help != null:
		return false
	var b: Node = c.get_node_or_null("Brain")
	if b == null:
		return not c.is_in_group("table_players") and c.get_parent().name != "DJs"
	return not b.down and not b.talk_on and (not b._still or _aside.has(c))

func _let_go(c: Node) -> void:
	_led.erase(c)
	c.anim_speed = -1.0

# They all keep their own plans (their steering goes on); only where it takes them is corrected here.
func _area_tick(dt: float) -> void:
	if not _kept:
		return
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if not _movable(c):
			_was.erase(c)
			if _led.has(c):
				_let_go(c)
			continue
		var p := c.global_position
		var prev: Vector3 = _was.get(c, p)
		if prev.distance_to(p) > 1.0:   # put somewhere else
			prev = p
		var inside: bool = field.in_area(prev)
		if inside:   # on the way out
			var d: Vector3 = field.area_way(prev)
			c.global_position = Vector3(prev.x, p.y, prev.z) + d * OUT_SPEED * dt
			c.velocity = Vector3(0.0, c.velocity.y, 0.0)
			if d != Vector3.ZERO:
				c.rotation.y = lerp_angle(c.rotation.y, atan2(d.x, d.z), minf(1.0, dt * 8.0))
			c.anim_speed = d.length() * OUT_SPEED / c.model.scale.x
			_led[c] = true
		elif field.in_area(p):   # at the edge: along it, or wait there
			var to := prev
			if not field.in_area(Vector3(p.x, p.y, prev.z)):
				to.x = p.x
			elif not field.in_area(Vector3(prev.x, p.y, p.z)):
				to.z = p.z
			to.y = p.y
			c.global_position = to
			var v := Vector2(to.x - prev.x, to.z - prev.z).length() / dt
			c.anim_speed = v / c.model.scale.x if v > 0.3 else 0.0
			_led[c] = true
		elif _led.has(c):
			_let_go(c)
		var b: Node = c.get_node_or_null("Brain")
		if _led.has(c) and b != null and b.task_name() in ["leave", "goto"]:   # waiting is not being stuck
			b.current.set("check", 0.0)
			b.current.set("t", 0.0)
			if not b.post.is_empty():
				b.post.t = 0.0
		_was[c] = c.global_position
