# Leaves out the insides of rooms the camera cannot see. Child of the house (house_builder.gd, not in the editor or the dance set).
# The plan of house_layout.gd becomes spaces (rooms, the stairs with the gallery, outside) joined by portals (doors, windows and
# missing walls: always taken as open). From the exact eye point the line of sight is followed from portal to portal, cut smaller
# each time: nothing is baked, a changed layout needs nothing, a jump of the camera is right in the same picture.
# Every room has a visual layer. What stands wholly inside rooms (furniture, doors between rooms, the table games' sets) is on its
# rooms' layers; the camera that draws the root viewport gets the layers it can see. So `visible` is never touched, other cameras
# (default cull_mask) see everything, and what nobody put on a room's layer (all that is made or carried in the night) is always drawn.
# Moved, carried or copied: a Watch in each piece notices it before the next picture and puts the piece back on layer 1 for good.
# Reserved layers: 9, 10 the clips tool (it calls stop()), 18-20 the hand with the phone (player.gd).
extends Node

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Garage = preload("res://scripts/garage.gd")
const DoorScript = preload("res://scripts/door.gd")
const PERSON = preload("res://shaders/psx_char.gdshader")
const BITS: Array[int] = [1, 2, 3, 4, 5, 6, 7, 10, 11, 12, 13, 14, 15, 16, 8, 9]
const OUTSIDE := 0
const STAIRS := 1
const GALLERY := 2      # every other bit of the house that is no room: the top of the stairs in the attic
const NOWHERE := -1     # inside a wall, a solid block: show everything
const NEAR := 0.45      # m round an opening in which both sides count as here
const WALL := 0.1       # m in front of a wall's face from which the near plane may look into it
const REACH := 1.6      # m from a person's hips to their farthest limb, and what they walk before they are looked at again
const FAR := 1e9
const STEP := 0.1      # what is seen is worked out for every eye within so much of this one, and kept until it leaves that box
const WAY := 16         # portals in a row at most

signal looked(cam: Camera3D)   # before every picture, the rooms are worked out

static var off := false   # tests: before the house is built

class Portal:
	var to := 0
	var along_x := true    # the wall runs along x (the portal lies in the plane z = c)
	var c := 0.0
	var out := 1.0         # through it towards +axis or -axis
	var a := 0.0
	var b := 0.0
	var y0 := 0.0
	var y1 := 0.0
	var beyond := 0        # every room's layer a straight line through it can come to at all

# Child of an adopted piece: tells when it is moved, taken away or a copy of one.
class Watch extends Node3D:
	var fresh := false     # a copy made by duplicate() starts with false
	var at := Transform3D.IDENTITY

	func _notification(what: int) -> void:
		if what == NOTIFICATION_ENTER_TREE:
			if fresh:
				fresh = false
				at = global_transform
				set_notify_transform(true)
			else:
				_free_piece()
		elif what == NOTIFICATION_TRANSFORM_CHANGED and not global_transform.is_equal_approx(at):
			_free_piece()

	func _free_piece() -> void:
		set_notify_transform(false)
		release(get_parent())

	static func release(n: Node) -> void:
		if n is GeometryInstance3D:
			(n as GeometryInstance3D).layers = 1
		for c: Node in n.get_children():
			release(c)

class Body:
	var node: Node3D
	var hips: Node3D
	var at := Vector3.INF
	var bits := 1

var house: Node3D
var all := 0                  # every room's layer
var seen := 0                 # the rooms of the last picture (all of them = nothing left out)
var moon: DirectionalLight3D
var spaces: Array[String] = ["", "stairs", "gallery"]   # room keys (rooms.gd) from 3 on, then the garage
var bit_of: Array[int] = [0, 0, 0]           # their layers' bits
var portals: Array = [[], [], []]                # space -> Array[Portal]
var _rooms: Array = []        # level -> [[space, x1, z1, x2, z2], ...]
var _solids: Array = []       # level -> [[x1, z1, x2, z2], ...]
var _walls: Array = []        # level -> [[x1, z1, x2, z2], ...] with WALL round them
var _garage_box := AABB()
var _cam: Camera3D
var _at := Vector3.INF
var _r := 0.0                 # STEP, or 0 close to a wall
var _late := 0                # the rooms of the picture before a move, for one picture more
var _found := 0
var _folk: Array[Body] = []
var _census := 0              # pictures until the next look who is there
var _way: Array[Portal] = []  # passed on the way from the eye
var _p := Vector3.ZERO

func _init(house_: Node3D = null) -> void:
	house = house_
	_way.resize(WAY)
	name = "RoomSight"

func _ready() -> void:
	var tool := get_tree().get_script() as Script
	if tool != null and tool.resource_path.ends_with("tools/clip.gd"):
		off = true   # the clips use two of the layers themselves
	if off or house == null or not _plan():
		all = 0
		return
	RenderingServer.frame_pre_draw.connect(_look)
	for id: int in house.furniture:
		var f: Node3D = house.furniture[id]
		adopt(f, AABB(Vector3(-1, 0, -1), Vector3(2, 1, 2)) if f.has_node("FridgeDoor") else AABB())
	for n: Node in house.get_children():
		if n.get_script() == DoorScript:
			var d := n as Node3D
			var w: float = Vector2(n.centre.x - d.global_position.x, n.centre.z - d.global_position.z).length() * 2.0
			adopt(d, AABB(Vector3(0, 0, -w), Vector3(w, 2, w * 2.0)))   # where the leaf swings

func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_look):
		RenderingServer.frame_pre_draw.disconnect(_look)
	_give_back()

# From now on everything is drawn, nothing is on a layer of its own (tools that need the layers).
static func stop(tree: SceneTree) -> void:
	for n: Node in tree.get_nodes_in_group("room_sight"):
		n._exit_tree()
		for w: Node in n.house.find_children("RoomWatch", "", true, false):
			w._free_piece()
		for b: Body in n._folk:
			if is_instance_valid(b.node):
				n._dress(b, 1)
		n.all = 0

# ---------- what belongs to which room ----------

# Puts a piece that will stay where it is on the layers of its rooms. swing: where parts of it may move to (in its own space).
func adopt(n: Node3D, swing := AABB()) -> bool:
	if all == 0 or not is_instance_valid(n) or n.has_node("RoomWatch"):
		return false
	var parts: Array[Node] = n.find_children("*", "GeometryInstance3D", true, false)
	if n is GeometryInstance3D:
		parts.append(n)
	var box := AABB()
	for g: GeometryInstance3D in parts:
		if g.layers != 1 or g is GPUParticles3D or g is CPUParticles3D:
			return false
		var b := g.global_transform * g.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	if parts.is_empty():
		return false
	if swing.size != Vector3.ZERO:
		box = box.merge(n.global_transform * swing)
	var bits := layers_for(box)
	if bits == 0:
		return false
	for g: GeometryInstance3D in parts:
		g.layers = bits
	var w := Watch.new()
	w.name = "RoomWatch"
	w.fresh = true
	n.add_child(w)
	return true

# The layers of the rooms a box touches; 0 = part of it is outside or on the stairs: always drawn.
func layers_for(box: AABB) -> int:
	var bits := 0
	var half := box.size * 0.5
	var core := half - half.min(Vector3.ONE * 0.12)   # (as far as things may reach into a wall)
	var mid := box.get_center()
	for i in _rooms.size():
		var y0 := L.base(i)
		var y1 := y0 + float(L.HEIGHTS[i]) if i < _rooms.size() - 1 else FAR
		if mid.y + core.y < y0 or mid.y - core.y > y1:
			continue
		var covered := 0.0
		for r: Array in _rooms[i]:
			if box.position.x < r[3] and box.end.x > r[1] and box.position.z < r[4] and box.end.z > r[2]:
				if bit_of[r[0]] == 0:
					return 0
				bits |= bit_of[r[0]]
			covered += maxf(0.0, minf(mid.x + core.x + 5e-3, r[3]) - maxf(mid.x - core.x - 5e-3, r[1])) * maxf(0.0, minf(mid.z + core.z + 5e-3, r[4]) - maxf(mid.z - core.z - 5e-3, r[2]))
		if covered < 0.99 * (core.x * 2.0 + 1e-2) * (core.z * 2.0 + 1e-2):
			return 0
	return bits

# ---------- people ----------

# Their bodies (not what they hold: that changes hands) follow them from room to room. At a door they are in both rooms.
func _people() -> void:
	_census -= 1
	if _census < 0:
		_census = 15
		var known := {}
		for b: Body in _folk:
			if is_instance_valid(b.node) and b.node.is_inside_tree():
				known[b.node] = b
		_folk.clear()
		for n: Node3D in get_tree().get_nodes_in_group("characters"):
			var b: Body = known.get(n)
			if b == null:
				b = Body.new()
				b.node = n
				b.hips = (n.get("joints") as Dictionary).get("pelvis") if n.get("joints") is Dictionary else null
			if b.hips != null:
				_folk.append(b)
	for b: Body in _folk:
		if not is_instance_valid(b.hips) or not b.hips.is_inside_tree():
			continue
		var p := b.hips.global_position
		if p.distance_squared_to(b.at) > 0.06:
			b.at = p
			var bits := _around(p)
			if bits != b.bits:
				_dress(b, bits)

func _dress(b: Body, bits: int) -> void:
	b.bits = bits
	for g: GeometryInstance3D in b.node.find_children("*", "GeometryInstance3D", true, false):
		if g.layers & all or g.layers == 1 and g.material_override is ShaderMaterial and (g.material_override as ShaderMaterial).shader == PERSON:
			g.layers = bits

# The layers of whoever is at p; 1 = always drawn.
func _around(p: Vector3) -> int:
	var s := _space(p)
	if s <= GALLERY or bit_of[s] == 0:
		return 1
	var bits := bit_of[s]
	for g: Portal in portals[s]:
		var d := g.c - (p.z if g.along_x else p.x)
		var t := p.x if g.along_x else p.z
		if absf(d) < REACH and t > g.a - REACH and t < g.b + REACH:
			if bit_of[g.to] == 0:
				return 1
			bits |= bit_of[g.to]
	return bits

# ---------- the plan ----------

func _plan() -> bool:
	add_to_group("room_sight")
	var top := L.LEVELS.size() - 1
	for i in L.LEVELS.size():
		var list := []
		for n: String in L.LEVELS[i].rooms:
			if n == "Balcony":
				continue
			var r: Array = L.LEVELS[i].rooms[n]
			list.append([spaces.size(), minf(r[0], r[2]), minf(r[1], r[3]), maxf(r[0], r[2]), maxf(r[1], r[3])])
			_add_space(Rooms.key(i, n))
		_rooms.append(list)
		_solids.append(L.LEVELS[i].solids)
	for i in L.LEVELS.size():
		var walls: Array = L.LEVELS[i].walls.duplicate()
		var full := float(L.HEIGHTS[i])
		var base := L.base(i)
		if i == top:   # the gables and the roof close the attic
			walls.append([L.X0, L.N, L.W, L.N, "stucco", [[L.GABLE_WINDOWS[0] - L.X0, 1.8, "window"]]])
			walls.append([L.X0, L.D, L.W, L.D, "stucco", [[L.GABLE_WINDOWS[1] - L.X0, 1.8, "window"]]])
			for x: float in [L.X0, L.W]:
				walls.append([x, L.N, x, L.D, "stucco", []])
		var boxes := []
		for w: Array in walls:
			var th := (0.06 if w[4] != "stucco" else 0.1 if i == top else 0.125) + WALL
			boxes.append([minf(w[0], w[2]) - th, minf(w[1], w[3]) - th, maxf(w[0], w[2]) + th, maxf(w[1], w[3]) + th])
		for b: Array in _solids[i]:
			boxes.append([b[0] - WALL, b[1] - WALL, b[2] + WALL, b[3] + WALL])
		_walls.append(boxes)
		walls = walls.filter(func(w: Array) -> bool: return w.size() <= 6 or float(w[6]) >= full - L.SLAB)   # a railing hides nothing
		for w: Array in walls:
			_openings(w, base)
		var h := full - L.SLAB if i < top else 6.0   # (up to the ridge)
		for r: Array in _rooms[i] + [[STAIRS] + L.STAIRWELL]:   # edges without a wall
			for e: Array in [[true, r[2], -1.0, r[1], r[3]], [true, r[4], 1.0, r[1], r[3]], [false, r[1], -1.0, r[2], r[4]], [false, r[3], 1.0, r[2], r[4]]]:
				for gap: Array in _gaps(walls, e[0], e[1], e[3], e[4]):
					_join_along(r[0], e[0], e[1], e[2], gap[0], gap[1], base, base + h)
		# the outer walls beside the stairs have to be closed, or this plan is not one this code understands
		if i < top:
			for e: Array in [[true, L.N, L.X0, L.W], [true, L.D, L.X0, L.W], [false, L.X0, L.N, L.D], [false, L.W, L.N, L.D]]:
				for gap: Array in _gaps(walls, e[0], e[1], e[2], e[3]):
					for k in 5:
						var t: float = lerpf(gap[0], gap[1], (k + 0.5) / 5.0)
						var inward := 0.3 if e[1] in [L.N, L.X0] else -0.3
						var q := Vector3(t, base + 1.0, e[1] + inward) if e[0] else Vector3(e[1] + inward, base + 1.0, t)
						if _space(q) in [STAIRS, GALLERY]:
							push_warning("room_sight: the stairs have no outer wall, every room is always drawn")
							return false
		for r: Array in _rooms[i]:   # one inside the other: whose is a thing there?
			for q: Array in _rooms[i]:
				if q[0] > r[0] and minf(q[3], r[3]) - maxf(q[1], r[1]) > 0.15 and minf(q[4], r[4]) - maxf(q[2], r[2]) > 0.15:
					push_warning("room_sight: rooms overlap, every room is always drawn")
					return false
	_garage()
	_share()
	for list: Array in portals:
		for g: Portal in list:
			g.beyond = _beyond(g, -FAR, FAR, -FAR, FAR)
	return true

# A straight line that went through g goes on in that direction, never back.
func _beyond(g: Portal, x0: float, x1: float, z0: float, z1: float) -> int:
	if g.along_x:
		z0 = g.c if g.out > 0.0 else z0
		z1 = g.c if g.out < 0.0 else z1
	else:
		x0 = g.c if g.out > 0.0 else x0
		x1 = g.c if g.out < 0.0 else x1
	var bits := bit_of[g.to]
	for h: Portal in portals[g.to]:
		var lo := z0 if h.along_x else x0
		var hi := z1 if h.along_x else x1
		if (lo == -FAR or h.out > 0.0) and (hi == FAR or h.out < 0.0) and h.c > lo and h.c < hi and h.b > (x0 if h.along_x else z0) and h.a < (x1 if h.along_x else z1):
			bits |= _beyond(h, x0, x1, z0, z1)
	return bits

func _add_space(key: String) -> void:
	spaces.append(key)
	portals.append([])

# One more room, outside the house: its door is the opening.
func _garage() -> void:
	var x0 := L.X0 - 5.675
	var x1 := L.X0 - 0.075
	var w := Garage.WALL
	_garage_box = AABB(Vector3(x0, -1.0, Garage.Z0), Vector3(x1 - x0, Garage.H + 1.3, Garage.Z1 - Garage.Z0))
	(_rooms[0] as Array).append([spaces.size(), x0 + w, Garage.Z0 + w, x1 - w, Garage.Z1 - Garage.FRONT])
	_add_space("garage")
	var mid := (x0 + x1) * 0.5
	var d := Garage.OPEN_W * 0.5
	_join(OUTSIDE, spaces.size() - 1, true, Garage.Z1, -1.0, mid - d, mid + d, 0.0, Garage.OPEN_H)
	for b: Array in [[x0, Garage.Z0, x0 + w, Garage.Z1], [x1 - w, Garage.Z0, x1, Garage.Z1], [x0, Garage.Z0, x1, Garage.Z0 + w],
			[x0, Garage.Z1 - Garage.FRONT, mid - d, Garage.Z1], [mid + d, Garage.Z1 - Garage.FRONT, x1, Garage.Z1]]:
		(_walls[0] as Array).append([b[0] - WALL, b[1] - WALL, b[2] + WALL, b[3] + WALL])

# Every room its layer. More rooms than layers: neighbours with little in them share one.
func _share() -> void:
	var much: Array[int] = []
	var group: Array[int] = []
	for i in spaces.size():
		much.append(0)
		group.append(i)
	for id: int in house.furniture:
		var s := _space((house.furniture[id] as Node3D).global_position + Vector3(0, 0.1, 0))
		if s > GALLERY:
			much[s] += 1
	for more in maxi(0, spaces.size() - 3 - BITS.size()):
		var best := []
		for s in range(GALLERY + 1, spaces.size()):
			for g: Portal in portals[s]:
				if g.to > GALLERY and group[g.to] != group[s] and (best.is_empty() or much[group[s]] + much[group[g.to]] < best[0]):
					best = [much[group[s]] + much[group[g.to]], group[s], group[g.to]]
		if best.is_empty():
			break
		much[best[1]] = best[0]
		for s in group.size():
			if group[s] == best[2]:
				group[s] = best[1]
	bit_of.resize(spaces.size())
	var n := 0
	for s in range(GALLERY + 1, spaces.size()):
		if group[s] == s and n < BITS.size():
			bit_of[s] = 1 << BITS[n]
			all |= bit_of[s]
			n += 1
	for s in range(GALLERY + 1, spaces.size()):
		bit_of[s] = bit_of[group[s]]

# Every opening of a wall joins what lies on its two sides.
func _openings(w: Array, base: float) -> void:
	var along := absf(float(w[3]) - float(w[1])) < 0.001
	var c: float = w[1] if along else w[0]
	var start: float = w[0] if along else w[1]
	for o: Array in w[5]:
		var a: float = start + o[0] - o[1] * 0.5
		var b: float = start + o[0] + o[1] * 0.5
		var r: Array = L.OPEN[o[2]]
		var pairs := {}
		for k in 5:
			var t := lerpf(a, b, (k + 0.5) / 5.0)
			var s: Array[int] = []
			for d: float in [-0.35, 0.35]:
				s.append(_space(Vector3(t, base + 1.0, c + d) if along else Vector3(c + d, base + 1.0, t)))
			if s[0] != s[1] and s[0] != NOWHERE and s[1] != NOWHERE:
				pairs[s] = true
		for s: Array in pairs:
			_join(s[0], s[1], along, c, 1.0, a, b, base + r[0], base + r[1])

func _join(from: int, to: int, along_x: bool, c: float, out: float, a: float, b: float, y0: float, y1: float) -> void:
	for back in 2:
		var p := Portal.new()
		p.to = from if back else to
		p.along_x = along_x
		p.c = c
		p.out = -out if back else out
		p.a = a
		p.b = b
		p.y0 = y0
		p.y1 = y1
		portals[to if back else from].append(p)

# An open edge of a room: what lies beyond may change along it.
func _join_along(from: int, along_x: bool, c: float, out: float, a: float, b: float, y0: float, y1: float) -> void:
	var n := maxi(1, ceili((b - a) / 0.1))
	var last := NOWHERE
	var start := a
	for k in n + 1:
		var t := lerpf(a, b, (k + 0.5) / n)
		var s := NOWHERE
		if k < n:
			s = _space(Vector3(t, y0 + 1.0, c + out * 0.2) if along_x else Vector3(c + out * 0.2, y0 + 1.0, t))
		if s != last:
			var here := lerpf(a, b, float(k) / n)
			if last != NOWHERE and last != from and not _joined(from, last, along_x, c, start, here):
				_join(from, last, along_x, c, out, start, here, y0, y1)
			last = s
			start = here

func _joined(from: int, to: int, along_x: bool, c: float, a: float, b: float) -> bool:   # the other room's edge had it already
	return (portals[from] as Array).any(func(p: Portal) -> bool:
		return p.to == to and p.along_x == along_x and absf(p.c - c) < 0.15 and p.a <= a + 0.11 and p.b >= b - 0.11 and p.y1 - p.y0 > 2.5)

# The parts of a line that no wall covers: [[from, to], ...].
func _gaps(walls: Array, along_x: bool, c: float, a: float, b: float) -> Array:
	var out := [[a, b]]
	for w: Array in walls:
		if (absf(float(w[3]) - float(w[1])) < 0.001) != along_x or absf(float(w[1] if along_x else w[0]) - c) > 0.15:
			continue
		var w0: float = minf(w[0], w[2]) if along_x else minf(w[1], w[3])
		var w1: float = maxf(w[0], w[2]) if along_x else maxf(w[1], w[3])
		var next := []
		for g: Array in out:
			if w0 > g[0]:
				next.append([g[0], minf(g[1], w0)])
			if w1 < g[1]:
				next.append([maxf(g[0], w1), g[1]])
		out = next.filter(func(g: Array) -> bool: return g[1] - g[0] > 0.001)
	return out.filter(func(g: Array) -> bool: return g[1] - g[0] > 0.16)   # (walls that end in another wall's middle)

func _space(p: Vector3) -> int:
	if p.x < L.X0 or p.x > L.W or p.z < L.N or p.z > L.D or p.y > _roof(p.x):
		if not _garage_box.has_point(p):
			return OUTSIDE
		var r: Array = _rooms[0][-1]
		return r[0] if p.x > r[1] and p.x < r[3] and p.z > r[2] and p.y < Garage.H - 0.2 else NOWHERE
	var i := L.level_at(p.y)
	for r: Array in _rooms[i]:
		if p.x >= r[1] and p.x <= r[3] and p.z >= r[2] and p.z <= r[4]:
			return r[0]
	if i < _rooms.size() - 1 and p.x >= L.BALCONY[0] - 0.1 and p.z <= L.BALCONY[3]:
		return OUTSIDE
	for s: Array in _solids[i]:
		if p.x >= s[0] and p.x <= s[2] and p.z >= s[1] and p.z <= s[3]:
			return NOWHERE
	var w: Array = L.STAIRWELL
	return STAIRS if p.x >= w[0] and p.x <= w[2] and p.z >= w[1] and p.z <= w[3] else GALLERY

func _roof(x: float) -> float:
	var r: Array = L.ROOF
	for i in r.size() - 1:
		if x <= r[i + 1][0]:
			return lerpf(r[i][1], r[i + 1][1], clampf((x - r[i][0]) / (r[i + 1][0] - r[i][0]), 0.0, 1.0))
	return r[-1][1]

# ---------- every picture ----------

func _give_back() -> void:
	if is_instance_valid(_cam):
		_cam.cull_mask |= all
	_cam = null

# For what is drawn by hand (extras.gd): the layers of whoever stands at p (1 = always drawn), worth keeping until they have walked 0.25 m ...
func layers_at(p: Vector3) -> int:
	return _around(p) if all != 0 else 1

# ... and whether the picture about to be drawn shows them. Ask in `looked`, sent right before each picture.
func shows(bits: int) -> bool:
	return bits & 1 != 0 or all == 0 or (seen | _late) & bits != 0

func _look() -> void:   # right before drawing (frame_pre_draw)
	_look_about()
	if Settings.tall != null:   # setting cull_mask puts the camera's own lens back: the tall picture zoomed in for a moment, at every few steps
		Settings.tall.lens()
	looked.emit(get_viewport().get_camera_3d())

func _look_about() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != _cam:
		_give_back()
		_cam = cam
		_at = Vector3.INF
		_late = all
	if cam == null or all == 0:
		return
	_people()
	var d := (cam.global_position - _at).abs()
	if d.x > _r or d.y > _r or d.z > _r:
		_at = cam.global_position
		_late = seen
		seen = visible_from(_at, STEP)
	elif _late != 0:
		_late = 0
	else:
		return
	cam.cull_mask = cam.cull_mask & ~all | seen | _late   # one more picture with the old ones: a camera moved after its node's turn is drawn from there

# The rooms' layers that can be seen from any point within r (sideways, up, down) of p, whichever way it looks.
func visible_from(p: Vector3, r := 0.0) -> int:
	var here := _space(p)
	_p = p
	_r = r
	if here == NOWHERE:
		_r = 0.0
		return all
	_found = bit_of[here]
	var start: Array[int] = [here]
	var k := 0
	var in_opening := false
	while k < start.size():
		for g: Portal in portals[start[k]]:
			var d := (g.c - p.z if g.along_x else g.c - p.x)
			if absf(d) > NEAR:
				continue
			var t := p.x if g.along_x else p.z
			if t > g.a - 0.3 and t < g.b + 0.3 and p.y > g.y0 - 0.3 and p.y < g.y1 + 0.3:
				in_opening = true
				if not g.to in start:
					start.append(g.to)
					_found |= bit_of[g.to]
		k += 1
	if not in_opening and _in_wall(p, here, r):
		_r = 0.0
		if r == 0.0 or _in_wall(p, here, 0.0):
			return all
	for s: int in start:
		_through(s, 0, 0, 0, 0, 0, -FAR, FAR, -FAR, FAR)
	return _found

func _in_wall(p: Vector3, here: int, r: float) -> bool:
	var i := L.level_at(p.y)
	for w: Array in _walls[i]:
		if p.x > w[0] - r and p.x < w[2] + r and p.z > w[1] - r and p.z < w[3] + r:
			return true
	if here == OUTSIDE:
		return p.y < 0.03 + r or p.x > L.X0 - 0.4 and p.x < L.W + 0.4 and p.z > L.N - 0.7 and p.z < L.D + 0.7 and p.y > 5.5 and p.y < _roof(p.x) + 0.3
	if here > GALLERY:   # floor, ceiling
		var y := p.y - L.base(i)
		if y < 0.08 + r or i < _walls.size() - 1 and y > float(L.HEIGHTS[i]) - L.SLAB - 0.1 - r:
			return true
	return i == _walls.size() - 1 and _roof(p.x) - p.y < 0.35 + r

# Goes on through every portal of a space the line of sight can reach. All in metres from the eye: what is left of the view between
# the directions (lx, lz) and (rx, rz), after n portals (_way), beyond their walls.
func _through(space: int, n: int, lx: float, lz: float, rx: float, rz: float, x0: float, x1: float, z0: float, z1: float) -> void:
	for g: Portal in portals[space]:
		if _found & g.beyond == g.beyond:   # nothing new that way
			continue
		var along := g.along_x
		var c := (g.c - _p.z) if along else (g.c - _p.x)
		var dist := c * g.out
		if dist <= -_r:
			continue
		var a := g.a - (_p.x if along else _p.z)
		var b := g.b - (_p.x if along else _p.z)
		var m := _r + 0.03 + 0.006 * (dist + maxf(absf(a), absf(b)))   # the PS1 snapping moves edges by up to a pixel
		if along:
			if c < z0 or c > z1:
				continue
			a = maxf(a - m, x0)
			b = minf(b + m, x1)
		else:
			if c < x0 or c > x1:
				continue
			a = maxf(a - m, z0)
			b = minf(b + m, z1)
		if a >= b:
			continue
		# u, v: its two ends, turning the same way as l, r; as near or far as makes the view wider
		var ca := (maxf(dist - _r, 0.02) if a < 0.0 else dist + _r) * g.out
		var cb := (maxf(dist - _r, 0.02) if b > 0.0 else dist + _r) * g.out
		var turned := (g.out > 0.0) == along
		var ux := b if turned else a
		var uz := cb if turned else ca
		var vx := a if turned else b
		var vz := ca if turned else cb
		if not along:
			var swap := ux
			ux = uz
			uz = swap
			swap = vx
			vx = vz
			vz = swap
		if n > 0:
			if ux * lz - uz * lx > 0.0:
				ux = lx
				uz = lz
			if vx * rz - vz * rx < 0.0:
				vx = rx
				vz = rz
			if ux * vz - uz * vx <= 0.0:
				continue
		# up and down: between these directions one slope has to fit through this portal and all before it
		_way[n] = g
		var s0 := -FAR
		var s1 := FAR
		var ul := sqrt(ux * ux + uz * uz)
		var vl := sqrt(vx * vx + vz * vz)
		for k in n + 1:
			var w: Portal = _way[k]
			var d := absf(w.c - _p.z) if w.along_x else absf(w.c - _p.x)
			var d1 := ul / absf(uz if w.along_x else ux)
			var d2 := vl / absf(vz if w.along_x else vx)
			var far := maxf(d1, d2) * (d + _r)
			var near := (1.0 if (ux * vx if w.along_x else uz * vz) < 0.0 else minf(d1, d2)) * maxf(d - _r, 0.02)
			var y0 := w.y0 - _p.y - _r - 0.03 - 0.006 * far
			var y1 := w.y1 - _p.y + _r + 0.03 + 0.006 * far
			s0 = maxf(s0, y0 / (far if y0 > 0.0 else near))
			s1 = minf(s1, y1 / (near if y1 > 0.0 else far))
		if s0 >= s1:
			continue
		_found |= bit_of[g.to]
		if n < WAY - 1:
			if along:
				_through(g.to, n + 1, ux, uz, vx, vz, x0, x1, c if g.out > 0.0 else z0, c if g.out < 0.0 else z1)
			else:
				_through(g.to, n + 1, ux, uz, vx, vz, c if g.out > 0.0 else x0, c if g.out < 0.0 else x1, z0, z1)
		else:
			_found = all
