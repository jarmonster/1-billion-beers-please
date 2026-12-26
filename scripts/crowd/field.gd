# The party "fluid": cheap extras (no nodes, no physics, no AI) pour toward what they want and spread around it
# like a liquid; heroes (brain.gd) and the player take part as obstacles. crowd.gd owns this object, steps it
# every physics frame and draws the extras through extras.gd.
#   * Per level a walkable grid (CELL m) sampled from the crowd navmesh: floors only, walls and furniture eroded by
#     the agent radius. Locked rooms and bathrooms are not walkable (Rooms.open_to_guests); level 0 also covers the
#     property outside (garden, driveway). Extras never leave walkable cells (they slide along edges).
#   * Attractors (any level): drink (bar, fridge), dance (party rooms only, switched by set_party), smoke (balconies,
#     garden) and hang (every room open to guests). Each has a distance field (bucket-queue Dijkstra, 8-neighbour,
#     no corner cutting); its downhill direction is the flow toward it. Hang targets are picked by room head count
#     (crowd.room_counts, one tile per room): the fuller and nearer a room, the likelier.
#   * Stairs: a portal per level pair is a navmesh path from the stair foot to the stair top. Extras heading to an
#     attractor on another level flow to the portal start, walk the path (single file, no pressure) and come out on
#     the next level.
#   * SPH-like pressure: every body within H pushes an extra away, weighted (the player strongest, so extras part
#     around them). velocity relaxes toward  flow * speed + pressure, so the group at the bar or on the dance
#     floor spreads into a puddle whose radius grows with sqrt(occupants) instead of stacking up.
#   * An extra dwells DWELL s at its attractor (dancing on dance floors), then picks another.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const CELL := 0.25
const H := 0.75              # pressure kernel radius (m)
const PRESSURE := 2.4        # push (m/s) at full overlap
const ACCEL := 4.0           # 1/s: velocity relaxation toward the target velocity
const PLAYER_W := 3.0        # the player's pressure weight (heroes 1.2, extras 1)
const PLAYER_R := 0.45       # extras are moved out of this radius around the player
const DWELL := Vector2(15.0, 60.0)
const STUCK_T := 8.0
const KIND_W := {"dance": 0.35, "drink": 0.25, "hang": 0.3, "smoke": 0.1}
const POOL := {"dance": 0.8, "drink": 0.5, "hang": 0.7, "smoke": 0.6}   # puddle radius at 0 occupants
const PARTY_W := 1.5         # party rooms (Rooms.PARTY, music on) are preferred over every other room
const HANG_CAP := 12         # head count past which a room draws no more (else one room swallows the party)
const LEVEL_W := 0.35        # weight factor per level an attractor is away (stairs are a detour)
const PORTAL_R := 0.5        # an extra this close to a portal start takes the stairs
const STAIR_SPEED := 0.85
const DX := [1, -1, 0, 0, 1, 1, -1, -1]
const DZ := [0, 0, 1, -1, 1, -1, 1, -1]
const COST := [2, 2, 2, 2, 3, 3, 3, 3]   # ~1 : 1.5 (diagonal), integer for the bucket queue
const FAR := 1.0e9
const MIN_STAY := 8          # plain leave() stops here
const EXIT_R := 1.0          # an extra this close (walking distance) to the street exit is gone
const LEAVE_MAX := 150.0     # s: still not out -> gone anyway
const WAY_R := 1.05          # set_way(): this far to each side is cleared ...
const WAY_LOOK := 2.6        # ... and whoever is this near what comes along it stands and watches
const WAY_SPEED := 1.5
const AREA_SPEED := 1.7      # set_area(): how fast they walk out of it
const BAR_FROM := Vector2(2.5, 8.0)   # quick lobby: walking distance from the bar at which a shift's guests appear ...
const BAR_GONE := 25.0       # ... and s after which one sent home is gone at the latest

class Grid:
	var lvl: int
	var y: float
	var x0: float
	var z0: float
	var nx: int
	var nz: int
	var walk := PackedByteArray()
	var cells := PackedInt32Array()        # walkable cell indices
	var room_cells := PackedInt32Array()   # walkable cells inside rooms (spawning)

	func cell(p: Vector3) -> int:
		var cx := floori((p.x - x0) / CELL)
		var cz := floori((p.z - z0) / CELL)
		if cx < 0 or cz < 0 or cx >= nx or cz >= nz:
			return -1
		return cz * nx + cx

	func walkable(p: Vector3) -> bool:
		var c := cell(p)
		return c >= 0 and walk[c] == 1

	func centre(c: int) -> Vector3:
		return Vector3(x0 + (c % nx + 0.5) * CELL, y, z0 + (floori(float(c) / nx) + 0.5) * CELL)

var grids: Array = []        # Grid per level
# {"kind", "lvl", "at": Vector3, "dist": PackedFloat32Array (m), "count": int, "room": String, "on": bool}
var attractors: Array = []
# {"from", "to", "start": cell on from, "end": cell on to, "path": PackedVector3Array, "cum": PackedFloat32Array,
#  "len": float, "dist": field on `from` toward start}
var portals: Array = []
var _up := {}                # level -> portal index going up
var _down := {}              # level -> portal index going down
var _kind_n := {}            # kind -> attractor count
var rng := RandomNumberGenerator.new()
var extras: Node             # extras.gd
var player_slow := 1.0       # speed factor for the player (crowd density at their position)
var _crowd: Node

var pos := PackedVector3Array()
var vel := PackedVector3Array()
var yaw := PackedFloat32Array()
var lvl := PackedInt32Array()
var target := PackedInt32Array()
var timer := PackedFloat32Array()      # dwell left (arrived) / stuck timer (walking)
var best := PackedFloat32Array()       # best distance so far on the way (stuck check)
var arrived := PackedByteArray()
var speed := PackedFloat32Array()
var dance := PackedInt32Array()        # dance level 1..5
var face_off := PackedFloat32Array()
var tr := PackedInt32Array()           # portal being walked (-1: none)
var trs := PackedFloat32Array()        # distance along it
var _held := {}                        # extra index -> true: kept dwelling (a bar customer waiting to be served)

var _pin := {}                         # extra index -> [spot, look-at]: walks there and stays, pressure ignored
var _way := PackedVector3Array()       # the lane to keep free (set_way), about 0.5 m from point to point
var _way_look := Vector3.INF           # what comes along it
var _way_box := AABB()
var _way_stairs := false               # it leads over the stairs: nobody else goes up or down now
var _area_lvl := -1                    # set_area(): the level of the place kept empty, -1 = none ...
var _area := PackedByteArray()         # ... cell -> 1 = belongs to it
var _area_to := PackedInt32Array()     # ... cell -> the next one on the way out (-1: none)
var _put_off := {}                     # extra index -> true: goes home once the place is free again
var _late := 0                         # arrivals put off until then
var gone := PackedByteArray()          # 1 = not at the party: skipped by everything, drawn with zero scale
var _leaving := {}                     # extra index -> seconds on the way out
var _bar_group := {}                   # quick lobby: extra -> true (came for the bar shift) / false (sent home again)
var stuck_leavers := 0                 # vanished by LEAVE_MAX instead of reaching the street
var _exit := -1                        # the "exit" attractor (street end of the driveway)

var _bpos := PackedVector3Array()
var _blvl := PackedInt32Array()
var _bw := PackedFloat32Array()
var _hash := {}

# n places, the first `start` of them taken (the rest are gone until arrive()).
const Pace = preload("res://scripts/pace.gd")

func build(crowd: Node, n: int, ex: Node, start := 1 << 20) -> void:
	extras = ex
	_crowd = crowd
	rng.seed = crowd.rng.randi()
	for l in L.LEVELS.size():
		grids.append(await _grid(crowd, l))
		if Pace.due(): await Pace.rest(crowd)
	_portals(crowd)
	if Pace.due(): await Pace.rest(crowd)
	await _attractors(crowd)
	if Pace.due(): await Pace.rest(crowd)
	_reach()
	if Pace.due(): await Pace.rest(crowd)
	_add("exit", crowd.street_exit(), "")
	if not attractors.is_empty() and attractors[attractors.size() - 1].kind == "exit":
		_exit = attractors.size() - 1
	var total := 0
	for g: Grid in grids:
		total += g.room_cells.size()
	for i in n:
		# level in proportion to its walkable room area
		var pick := rng.randi() % maxi(1, total)
		var g: Grid = grids[0]
		for gg: Grid in grids:
			g = gg
			if pick < gg.room_cells.size():
				break
			pick -= gg.room_cells.size()
		if g.room_cells.is_empty():
			continue
		pos.append(g.centre(g.room_cells[rng.randi() % g.room_cells.size()]))
		vel.append(Vector3.ZERO)
		yaw.append(rng.randf() * TAU)
		lvl.append(g.lvl)
		target.append(-1)
		timer.append(0.0)
		best.append(FAR)
		arrived.append(0)
		speed.append(rng.randf_range(0.8, 1.35))
		dance.append(rng.randi_range(1, 5))
		face_off.append(rng.randf_range(-0.6, 0.6))
		tr.append(-1)
		trs.append(0.0)
		gone.append(1 if pos.size() > start else 0)
		if gone[pos.size() - 1] == 0:
			_retarget(pos.size() - 1)
		elif extras != null:
			extras.hide_extra(pos.size() - 1)

func _grid(crowd: Node, l: int) -> Grid:
	var g := Grid.new()
	g.lvl = l
	g.y = L.base(l)
	if l == 0:   # the whole property: garden, driveway, garage
		g.x0 = Rooms.PROPERTY[0]
		g.z0 = Rooms.PROPERTY[1]
		g.nx = ceili((Rooms.PROPERTY[2] - g.x0) / CELL)
		g.nz = ceili((Rooms.PROPERTY[3] - g.z0) / CELL)
	else:
		g.x0 = minf(L.X0, L.BALCONY[0]) - 0.5
		g.z0 = minf(L.N, L.BALCONY[1]) - 0.5
		g.nx = ceili((maxf(L.W, L.BALCONY[2]) + 0.5 - g.x0) / CELL)
		g.nz = ceili((L.D + 0.5 - g.z0) / CELL)
	g.walk.resize(g.nx * g.nz)
	for c in g.nx * g.nz:
		if c % 50 == 0 and Pace.due(): await Pace.rest(crowd)
		var p := g.centre(c)
		var key := Rooms.room_at(p)
		var allowed := Rooms.open_to_guests(key) if key != "" else (l == 0 or _in_house(p))
		if not allowed:
			g.walk[c] = 0
			continue
		var q: Vector3 = crowd.closest(p)
		var ok := Vector2(q.x - p.x, q.z - p.z).length() < CELL * 0.75 and absf(q.y - g.y) < 0.25
		g.walk[c] = 1 if ok else 0
		if ok:
			g.cells.append(c)
			if key != "":
				g.room_cells.append(c)
	return g

# Spawn only where some attractor or stair portal of the level can be reached (no islands, e.g. a balcony behind
# locked rooms).
func _reach() -> void:
	for g: Grid in grids:
		var fields: Array = []
		for a: Dictionary in attractors:
			if a.lvl == g.lvl:
				fields.append(a.dist)
		for pt: Dictionary in portals:
			if pt.from == g.lvl:
				fields.append(pt.dist)
		var keep := PackedInt32Array()
		for c: int in g.room_cells:
			for f: PackedFloat32Array in fields:
				if f[c] < FAR:
					keep.append(c)
					break
		g.room_cells = keep

static func _in_house(p: Vector3) -> bool:
	return p.x > L.X0 and p.x < L.W and p.z > L.N and p.z < L.D

# Stair portals: navmesh path between the hallways of two levels, trimmed to the part off the floors.
func _portals(crowd: Node) -> void:
	var map: RID = crowd.get_world_3d().navigation_map
	var ends := ["0:Hallway", "1:Hallway", "2:Living room"]
	for l in mini(grids.size() - 1, ends.size() - 1):
		var a: Vector3 = crowd.point_in(ends[l])
		var b: Vector3 = crowd.point_in(ends[l + 1])
		if a == Vector3.INF or b == Vector3.INF:
			continue
		var path := NavigationServer3D.map_get_path(map, a, b, true)
		if path.size() < 2 or absf(path[path.size() - 1].y - b.y) > 0.3:
			continue
		var y0 := L.base(l)
		var y1 := L.base(l + 1)
		var i0 := 0
		while i0 + 1 < path.size() and absf(path[i0 + 1].y - y0) < 0.15:
			i0 += 1
		var i1 := path.size() - 1
		while i1 - 1 > i0 and absf(path[i1 - 1].y - y1) < 0.15:
			i1 -= 1
		var pts := path.slice(i0, i1 + 1)
		var gl: Grid = grids[l]
		var gu: Grid = grids[l + 1]
		var s := _nearest_walkable(gl, pts[0], 1.5)
		var e := _nearest_walkable(gu, pts[pts.size() - 1], 1.5)
		if s < 0 or e < 0:
			continue
		pts[0] = gl.centre(s)
		pts[pts.size() - 1] = gu.centre(e)
		_up[l] = portals.size()
		portals.append(_portal(l, l + 1, s, e, pts))
		var rev := pts.duplicate()
		rev.reverse()
		_down[l + 1] = portals.size()
		portals.append(_portal(l + 1, l, e, s, rev))
	if crowd.Brain.log_tasks:
		print("crowd: stair portals ", portals.map(func(p: Dictionary) -> String: return "%d>%d %.1fm" % [p.from, p.to, p.len]))

func _portal(from: int, to: int, s: int, e: int, pts: PackedVector3Array) -> Dictionary:
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + pts[k].distance_to(pts[k - 1]))
	return {"from": from, "to": to, "start": s, "end": e, "path": pts, "cum": cum, "len": cum[cum.size() - 1],
		"dist": _field(grids[from], s)}

func _along(p: Dictionary, s: float) -> Vector3:
	var cum: PackedFloat32Array = p.cum
	var pts: PackedVector3Array = p.path
	for k in range(1, pts.size()):
		if s <= cum[k]:
			var seg := cum[k] - cum[k - 1]
			return pts[k - 1].lerp(pts[k], (s - cum[k - 1]) / seg if seg > 0.001 else 1.0)
	return pts[pts.size() - 1]

func _attractors(crowd: Node) -> void:
	for s: Dictionary in crowd.spots("drink"):
		_add("drink", s.stand, Rooms.room_at(s.stand))
		if Pace.due(): await Pace.rest(crowd)
	var seen := {}
	for s: Dictionary in crowd._spots.get("dance", []):   # one dance floor per party room (on or off)
		if not seen.has(s.room):
			seen[s.room] = true
			_add("dance", s.stand, s.room)
			if Pace.due(): await Pace.rest(crowd)
	seen.clear()
	for s: Dictionary in crowd.spots("smoke"):            # one per balcony + one in the garden
		var key := Rooms.room_at(s.stand)
		if not seen.has(key):
			seen[key] = true
			_add("smoke", s.stand, key)
			if Pace.due(): await Pace.rest(crowd)
	for key: String in Rooms.all_keys():
		if Rooms.open_to_guests(key) and not Rooms.is_balcony(key):
			var q: Vector3 = crowd.point_in(key)
			if q != Vector3.INF and crowd.reachable(q):
				_add("hang", q, key)
				if Pace.due(): await Pace.rest(crowd)
	for a: Dictionary in attractors:
		_kind_n[a.kind] = int(_kind_n.get(a.kind, 0)) + 1

func _add(kind: String, p: Vector3, room: String) -> void:
	var l := L.level_at(p.y + 0.1)
	if l < 0 or l >= grids.size():
		return
	var g: Grid = grids[l]
	var src := _nearest_walkable(g, p, 2.0)
	if src < 0:
		return
	attractors.append({"kind": kind, "lvl": l, "at": g.centre(src), "dist": _field(g, src), "count": 0,
		"room": room, "on": true})

func _nearest_walkable(g: Grid, p: Vector3, r: float) -> int:
	var c0 := g.cell(p)
	if c0 >= 0 and g.walk[c0] == 1:
		return c0
	var bc := -1
	var bd := r
	for c: int in g.cells:
		var d := g.centre(c).distance_to(Vector3(p.x, g.y, p.z))
		if d < bd:
			bd = d
			bc = c
	return bc

# Distance (m) from every walkable cell to `src`; FAR where unreachable.
func _field(g: Grid, src: int) -> PackedFloat32Array:
	var n := g.nx * g.nz
	var d := PackedInt32Array()
	d.resize(n)
	d.fill(1 << 30)
	d[src] = 0
	var buckets: Array = [[src]]
	var b := 0
	while b < buckets.size():
		for c: int in buckets[b]:
			if d[c] != b:
				continue
			var cx := c % g.nx
			var cz := floori(float(c) / g.nx)
			for k in 8:
				var x: int = cx + DX[k]
				var z: int = cz + DZ[k]
				if x < 0 or z < 0 or x >= g.nx or z >= g.nz:
					continue
				var nc := z * g.nx + x
				if g.walk[nc] == 0:
					continue
				if k >= 4 and (g.walk[cz * g.nx + x] == 0 or g.walk[z * g.nx + cx] == 0):
					continue   # no corner cutting
				var nd: int = b + COST[k]
				if nd < d[nc]:
					d[nc] = nd
					while buckets.size() <= nd:
						buckets.append([])
					buckets[nd].append(nc)
		b += 1
	var out := PackedFloat32Array()
	out.resize(n)
	for c in n:
		out[c] = FAR if d[c] >= (1 << 30) else d[c] * CELL * 0.5
	return out

# Downhill direction of attractor field f at cell c (unit, or zero at the source / on a plateau).
func _flow(g: Grid, f: PackedFloat32Array, c: int) -> Vector3:
	var cx := c % g.nx
	var cz := floori(float(c) / g.nx)
	var dir := Vector3.ZERO
	for k in 8:
		var x: int = cx + DX[k]
		var z: int = cz + DZ[k]
		if x < 0 or z < 0 or x >= g.nx or z >= g.nz:
			continue
		var nc := z * g.nx + x
		if g.walk[nc] == 0:
			continue
		var drop := f[c] - f[nc]
		if drop > 0.0:
			var o := Vector3(DX[k], 0, DZ[k])
			dir += o / o.length_squared() * drop   # slope along o, weighted
	return dir.normalized()

func _pool(a: Dictionary) -> float:
	if a.kind == "exit":   # no puddle: they walk right up to it
		return 0.0
	return float(POOL[a.kind]) + 0.35 * sqrt(float(a.count))

# Portal from level `from` toward level `to` (-1: none).
func _next_portal(from: int, to: int) -> int:
	return int(_up.get(from, -1)) if to > from else int(_down.get(from, -1))

# Cell where an extra coming from level `from` arrives on level `to` (-1: no stairs).
func _arrival(to: int, from: int) -> int:
	var pi := int(_up.get(to - 1, -1)) if from < to else int(_down.get(to + 1, -1))
	return portals[pi].end if pi >= 0 else -1

func _retarget(i: int) -> void:
	if _leaving.has(i):   # stuck on the way out: keep going (the timeout ends it)
		best[i] = FAR
		timer[i] = 0.0
		return
	var cur := target[i]
	if cur >= 0:
		attractors[cur].count -= 1
	var g: Grid = grids[lvl[i]]
	var c := g.cell(pos[i])
	var opts: Array = []   # [attractor, weight]
	var hang := []         # [option index, score]
	var hang_sum := 0.0
	var counts: Dictionary = _crowd.room_counts() if _crowd != null else {}
	for ai in attractors.size():
		var a: Dictionary = attractors[ai]
		if not a.on or ai == _exit or (ai == cur and attractors.size() > 1):
			continue
		var ld := absi(int(a.lvl) - lvl[i])
		if not _can_reach(i, c, a):
			continue
		var w: float = KIND_W[a.kind] / float(_kind_n[a.kind]) * pow(LEVEL_W, ld)
		if a.kind == "hang":   # the fuller and nearer the room, the likelier (one tile per room)
			var d := Vector2(a.at.x - pos[i].x, a.at.z - pos[i].z).length() + 4.0 * ld
			var s := (1.0 + mini(int(counts.get(a.room, 0)), HANG_CAP)) / (1.0 + d / 8.0)
			hang.append([opts.size(), s * s])
			hang_sum += s * s
		opts.append([ai, w])
	for hs: Array in hang:   # hang weights: KIND_W.hang shared by score^2 (level factor kept)
		opts[hs[0]][1] = float(opts[hs[0]][1]) * float(_kind_n.get("hang", 1)) * float(hs[1]) / hang_sum
		# applied after the normalisation, or it would mostly cancel out
		var room: String = attractors[opts[hs[0]][0]].room
		if Rooms.is_party(room) and _crowd.party_on(room):
			opts[hs[0]][1] = float(opts[hs[0]][1]) * PARTY_W
	var total := 0.0
	for o: Array in opts:
		total += float(o[1])
	var pick := rng.randf() * total
	var chosen := cur if cur >= 0 and attractors[cur].on else -1
	for o: Array in opts:
		chosen = o[0]
		pick -= float(o[1])
		if pick <= 0.0:
			break
	target[i] = chosen
	if chosen >= 0:
		attractors[chosen].count += 1
	arrived[i] = 0
	timer[i] = 0.0
	best[i] = FAR

# Can extra i (on cell c of its level) walk to attractor a?
func _can_reach(i: int, c: int, a: Dictionary) -> bool:
	if int(a.lvl) == lvl[i]:
		return c < 0 or float(a.dist[c]) < FAR
	var pi := _next_portal(lvl[i], a.lvl)
	var e := _arrival(a.lvl, lvl[i])
	return pi >= 0 and e >= 0 and (c < 0 or float(portals[pi].dist[c]) < FAR) and float(a.dist[e]) < FAR

# ---------- per tick ----------

# `player`: this computer's, `others`: the friends' bodies (co-op).
func step(dt: float, player: Node3D, heroes: Array, others: Array = []) -> void:
	var n := pos.size()
	var all: Array = others if player == null else [player] + others
	_bodies(all, heroes)
	player_slow = 1.0
	if player != null:
		var pd := _density(player.global_position, L.level_at(player.global_position.y + 0.1), _bpos.size() - all.size())
		player_slow = clampf(1.0 - 0.3 * pd, 0.45, 1.0)
	for i in n:
		if gone[i] == 1:
			continue
		if _leaving.has(i):
			_leaving[i] += dt
			var at_exit := false
			if tr[i] < 0 and lvl[i] == 0:
				var ec: int = (grids[0] as Grid).cell(pos[i])
				at_exit = ec >= 0 and float(attractors[_exit].dist[ec]) <= EXIT_R
			# a shift's guest is gone as soon as nobody sees it any more
			var away: bool = _bar_group.get(i, true) == false and (float(_leaving[i]) > BAR_GONE or (float(_leaving[i]) > 4.0 and _unseen(i, all)))
			if at_exit or away or float(_leaving[i]) > LEAVE_MAX:
				if not at_exit and not away:
					stuck_leavers += 1
				_vanish(i)
				continue
		if tr[i] >= 0:
			_stairs(i, dt)
			continue
		var outside := _area_lvl != lvl[i] or not in_area(pos[i])
		var clear := way_push(pos[i], i, 0.75) if _pin.has(i) else Vector3.INF   # a customer only moves if they really are in the way
		if _pin.has(i) and clear == Vector3.INF:
			_stand(i, dt)
			continue
		var g: Grid = grids[lvl[i]]
		var p := pos[i]
		var c := g.cell(p)
		var want := Vector3.ZERO
		var t := target[i]
		var a: Dictionary = attractors[t] if t >= 0 else {}
		if not a.is_empty() and c >= 0 and int(a.lvl) != lvl[i]:
			# on the way to another level: flow to the stair portal, then walk it
			var pi := _next_portal(lvl[i], a.lvl)
			if pi < 0:
				_retarget(i)
			else:
				var pf: PackedFloat32Array = portals[pi].dist
				if pf[c] <= PORTAL_R and _way_stairs:
					pass   # waits at the foot
				elif pf[c] <= PORTAL_R:
					tr[i] = pi
					trs[i] = 0.0
					continue
				want = _flow(g, pf, c) * speed[i]
				_progress(i, pf[c], dt)
			a = {}
		elif not a.is_empty() and c >= 0:
			var f: PackedFloat32Array = a.dist
			var d := f[c]
			var pool := _pool(a)
			if arrived[i] == 0:
				if d <= pool:
					arrived[i] = 1
					timer[i] = rng.randf_range(DWELL.x, DWELL.y)
				else:
					want = _flow(g, f, c) * speed[i]
					_progress(i, d, dt)
			else:
				if d > pool + 0.8:   # pushed out of the puddle: wade back in
					want = _flow(g, f, c) * speed[i] * 0.6
				if not _held.has(i):
					timer[i] -= dt
					if timer[i] <= 0.0:
						_retarget(i)
		clear = way_push(p, i)
		if clear != Vector3.INF:
			want = clear
			timer[i] = maxf(timer[i] - dt, 0.0) if arrived[i] == 0 else timer[i]   # not stuck, only polite
		if not outside:
			want = area_way(p) * AREA_SPEED
			timer[i] = maxf(timer[i] - dt, 0.0) if arrived[i] == 0 else timer[i]
		var v := vel[i].lerp(want + _push(i, p, lvl[i], player) * (0.4 if clear != Vector3.INF else 1.0), minf(1.0, dt * ACCEL))
		if v.length() > 1.8:
			v = v.normalized() * 1.8
		var np := p + v * dt
		if _may_enter(g, np, outside):
			p = np
		elif _may_enter(g, Vector3(np.x, p.y, p.z), outside):
			p.x = np.x
			v.z = 0.0
		elif _may_enter(g, Vector3(p.x, p.y, np.z), outside):
			p.z = np.z
			v.x = 0.0
		else:
			v = Vector3.ZERO
		for pl: Node3D in all:   # never inside a player
			if L.level_at(pl.global_position.y + 0.1) != lvl[i]:
				continue
			var r := p - pl.global_position
			r.y = 0.0
			if r.length() < PLAYER_R:
				var out := pl.global_position + (r.normalized() if r.length() > 0.01 else Vector3.RIGHT) * PLAYER_R
				out.y = p.y
				if g.walkable(out):
					p = out
		pos[i] = p
		vel[i] = v
		# facing: along the walk, else toward the attractor (personal offset)
		var sp := Vector2(v.x, v.z).length()
		var ty := yaw[i]
		if sp > 0.2:
			ty = atan2(-v.x, -v.z)
		elif clear != Vector3.INF:
			ty = atan2(p.x - _way_look.x, p.z - _way_look.z)
		elif not a.is_empty():
			var to: Vector3 = a.at - p
			if Vector2(to.x, to.z).length() > 0.3:
				ty = atan2(-to.x, -to.z) + face_off[i]
		yaw[i] = lerp_angle(yaw[i], ty, minf(1.0, dt * 4.0))
		var anim := 0
		var amount := 0.0
		if sp > 0.15:
			anim = 1
			amount = sp
		elif arrived[i] == 1 and not a.is_empty() and a.kind == "dance":
			anim = 2
			amount = dance[i]
		if extras != null:
			extras.set_extra(i, p, yaw[i], anim, amount)

# Stuck check on the way: no progress for STUCK_T seconds -> pick something else.
func _progress(i: int, d: float, dt: float) -> void:
	if d < best[i] - 0.3:
		best[i] = d
		timer[i] = 0.0
	else:
		timer[i] += dt
		if timer[i] > STUCK_T:
			_retarget(i)

# A pinned extra (pin()): straight to its spot, then still, facing the look-at point. The crowd cannot push it away.
func _stand(i: int, dt: float) -> void:
	var g: Grid = grids[lvl[i]]
	var d: Vector3 = _pin[i][0] - pos[i]
	d.y = 0.0
	var v := Vector3.ZERO
	if d.length() > 0.04:
		v = d.normalized() * minf(1.2, d.length() / dt)
		var np := pos[i] + v * dt
		if not g.walkable(np):   # slide around a corner
			if g.walkable(Vector3(np.x, np.y, pos[i].z)) and absf(v.x) > 0.1:
				np.z = pos[i].z
			elif g.walkable(Vector3(pos[i].x, np.y, np.z)) and absf(v.z) > 0.1:
				np.x = pos[i].x
		pos[i] = np
	vel[i] = v
	var to: Vector3 = v if v.length() > 0.2 else (_pin[i][1] as Vector3) - pos[i]
	yaw[i] = lerp_angle(yaw[i], atan2(-to.x, -to.z), minf(1.0, dt * 6.0))
	if extras != null:
		extras.set_extra(i, pos[i], yaw[i], 1 if v.length() > 0.2 else 0, v.length())

# Walking a stair portal: along its path, a personal sideways offset, no pressure; out onto the next level.
func _stairs(i: int, dt: float) -> void:
	var pt: Dictionary = portals[tr[i]]
	if _way_stairs and _wait_on_stairs(i, dt):
		return
	if _area_lvl >= 0 and not in_area(pos[i]) and in_area(_along(pt, trs[i] + 0.4)):   # not into the place kept empty: wait
		vel[i] = Vector3.ZERO
		if extras != null:
			extras.set_extra(i, pos[i], yaw[i], 0, 0.0)
		return
	trs[i] += speed[i] * STAIR_SPEED * dt
	if trs[i] >= float(pt.len):
		lvl[i] = pt.to
		pos[i] = grids[pt.to].centre(pt.end)
		tr[i] = -1
		best[i] = FAR
		timer[i] = 0.0
		if target[i] < 0 or not attractors[target[i]].on:
			_retarget(i)
		return
	var p := _along(pt, trs[i])
	var ahead := _along(pt, trs[i] + 0.3) - p
	ahead.y = 0.0
	var dir := ahead.normalized() if ahead.length() > 0.01 else Vector3.FORWARD
	p += dir.cross(Vector3.UP) * face_off[i] * 0.25
	vel[i] = dir * speed[i] * STAIR_SPEED
	pos[i] = p
	yaw[i] = lerp_angle(yaw[i], atan2(-dir.x, -dir.z), minf(1.0, dt * 6.0))
	if extras != null:
		extras.set_extra(i, p, yaw[i], 1, speed[i] * STAIR_SPEED)

# ---------- making way (party/ambulance.gd through crowd.make_way) ----------

# Keep the lane along `points` free and watch what comes along it (`look`); no points = that was it.
func set_way(points: PackedVector3Array, look: Vector3) -> void:
	_way = points
	_way_look = look
	_way_stairs = false
	if points.is_empty():
		return
	_way_box = AABB(points[0], Vector3.ZERO)
	for p: Vector3 in points:
		_way_box = _way_box.expand(p)
		_way_stairs = _way_stairs or absf(p.y - L.base(L.level_at(p.y + 0.1))) > 0.3
	_way_box = _way_box.expand(look).grow(WAY_LOOK)

# Where somebody at p should go now: out of the lane, or ZERO = stand still and watch; INF = none of their business.
# who: any number, decides the side for those right in the middle.
func way_push(p: Vector3, who: int, r := WAY_R) -> Vector3:
	if _way.is_empty() or not _way_box.has_point(p):
		return Vector3.INF
	var k := -1
	var bd := (WAY_R + 0.5) * (WAY_R + 0.5)
	for i in _way.size():
		var q := _way[i]
		if absf(q.y - p.y) > 1.0:
			continue
		var d := (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z)
		if d < bd:
			bd = d
			k = i
	if k < 0:
		var o := _way_look - p
		return Vector3.ZERO if r == WAY_R and absf(o.y) < 1.0 and Vector2(o.x, o.z).length() < WAY_LOOK else Vector3.INF
	var along := _way[mini(k + 1, _way.size() - 1)] - _way[maxi(k - 1, 0)]
	along.y = 0.0
	along = along.normalized() if along.length() > 0.01 else Vector3.RIGHT
	var off := p - _way[k]
	off.y = 0.0
	off -= along * clampf(off.dot(along), -0.3, 0.3)
	var far := off.length()
	if far >= r:
		return Vector3.ZERO if r == WAY_R else Vector3.INF
	var side := along.cross(Vector3.UP)
	if far > 0.05:
		side = off / far
	elif who % 2 == 0:
		side = -side
	var g: Grid = grids[L.level_at(p.y + 0.1)]
	var step_ := WAY_SPEED * minf(1.0, 0.4 + 2.0 * (r - far))
	# to the side; where a wall is, along it (away from what comes, or let it pass), or over to the other side
	var fwd := along if (p - _way_look).dot(along) > 0.0 else -along
	for d: Vector3 in [side, (side + fwd).normalized(), (side - fwd).normalized(), fwd, -side]:
		if g.walkable(p + d * 0.35):
			return d * step_
	return Vector3.ZERO

# On a flight while the stretcher is on it: at the edge, watching. True = stays there. In its lane: hurry on.
func _wait_on_stairs(i: int, dt: float) -> bool:
	var p := pos[i]
	var o := _way_look - p
	if absf(o.y) > 3.2 or Vector2(o.x, o.z).length() > 5.0 or way_push(p, i, 0.55) != Vector3.INF:
		return false
	vel[i] = Vector3.ZERO
	yaw[i] = lerp_angle(yaw[i], atan2(-o.x, -o.z), minf(1.0, dt * 4.0))
	if extras != null:
		extras.set_extra(i, p, yaw[i], 0, 0.0)
	return true

# ---------- a place kept empty (party/police.gd through crowd.keep_clear) ----------

# Nobody enters the polygons (x, z) on level `l`, whoever is in there walks out the shortest way. [] = that was it:
# those who wanted to go home or come in meanwhile do it now.
func set_area(polys: Array, l := 0) -> void:
	_area_lvl = -1
	if polys.is_empty():
		var go := _put_off.keys()
		_put_off.clear()
		for i: int in go:
			if at_party(i) and not _held.has(i):
				_go(i)
		arrive(_late)
		_late = 0
		return
	var g: Grid = grids[l]
	_area.resize(g.nx * g.nz)
	_area.fill(0)
	_area_to.resize(g.nx * g.nz)
	_area_to.fill(-1)
	for poly: PackedVector2Array in polys:
		var box := Rect2(poly[0], Vector2.ZERO)
		for q: Vector2 in poly:
			box = box.expand(q)
		for cz in range(maxi(0, floori((box.position.y - g.z0) / CELL)), mini(g.nz, ceili((box.end.y - g.z0) / CELL))):
			for cx in range(maxi(0, floori((box.position.x - g.x0) / CELL)), mini(g.nx, ceili((box.end.x - g.x0) / CELL))):
				var p := g.centre(cz * g.nx + cx)
				if Geometry2D.is_point_in_polygon(Vector2(p.x, p.z), poly):
					_area[cz * g.nx + cx] = 1
	_area_lvl = l
	# the way out: from the cells around it inwards
	var open := PackedInt32Array()
	for c: int in g.cells:
		if _area[c] == 0:
			open.append(c)
	var k := 0
	while k < open.size():
		var c := open[k]
		k += 1
		var cx := c % g.nx
		var cz := floori(float(c) / g.nx)
		for d in 8:
			var x: int = cx + DX[d]
			var z: int = cz + DZ[d]
			if x < 0 or z < 0 or x >= g.nx or z >= g.nz:
				continue
			var nc := z * g.nx + x
			if g.walk[nc] == 0 or _area[nc] == 0 or _area_to[nc] >= 0:
				continue
			if d >= 4 and (g.walk[cz * g.nx + x] == 0 or g.walk[z * g.nx + cx] == 0):
				continue
			_area_to[nc] = c
			open.append(nc)
	for i: int in _leaving.keys():   # the way home leads through it: later
		_leaving.erase(i)
		_put_off[i] = true
		_retarget(i)

func in_area(p: Vector3) -> bool:
	if _area_lvl < 0 or L.level_at(p.y + 0.1) != _area_lvl:
		return false
	var c: int = (grids[_area_lvl] as Grid).cell(p)
	return c >= 0 and _area[c] == 1

# Direction of the way out for somebody in there (ZERO: outside, or no way).
func area_way(p: Vector3) -> Vector3:
	if not in_area(p):
		return Vector3.ZERO
	var g: Grid = grids[_area_lvl]
	var c := g.cell(p)
	if g.walk[c] == 0:   # not where people normally walk: to the nearest cell where they do
		c = _nearest_walkable(g, p, 1.5)
		return Vector3.ZERO if c < 0 else _flat(g.centre(c) - p).normalized()
	for k in 3:
		if _area[c] == 1 and _area_to[c] >= 0:
			c = _area_to[c]
	return _flat(g.centre(c) - p).normalized()

# Where somebody in there comes out, at least 0.55 m from everybody in `taken` if there is room (and added to it).
func area_exit(p: Vector3, taken: Array) -> Vector3:
	var g: Grid = grids[_area_lvl]
	var c := _nearest_walkable(g, p, 3.0)
	while c >= 0 and _area[c] == 1:
		c = _area_to[c]
	if c < 0:
		return Vector3.INF
	var out := g.centre(c)
	var bd := 3.0
	for dz in range(-10, 11):
		for dx in range(-10, 11):
			var q := g.centre(c) + Vector3(dx, 0, dz) * CELL
			var d := q.distance_to(g.centre(c))
			if d >= bd or not g.walkable(q) or _area[g.cell(q)] == 1:
				continue
			if taken.all(func(t: Vector3) -> bool: return t.distance_squared_to(q) > 0.3):
				bd = d
				out = q
	taken.append(out)
	return out

# Every extra in there is outside at once (during a cut).
func clear_area(taken: Array) -> void:
	for i in pos.size():
		if gone[i] == 1 or not in_area(pos[i]):
			continue
		if tr[i] >= 0:   # on the stairs: to their upper or lower end
			var pt: Dictionary = portals[tr[i]]
			lvl[i] = pt.to
			pos[i] = (grids[pt.to] as Grid).centre(pt.end)
			tr[i] = -1
			best[i] = FAR
			if not in_area(pos[i]):
				continue
		var to := area_exit(pos[i], taken)
		if to != Vector3.INF:
			pos[i] = to
			vel[i] = Vector3.ZERO
			_pin.erase(i)

func _may_enter(g: Grid, p: Vector3, outside: bool) -> bool:
	return g.walkable(p) and not (outside and g.lvl == _area_lvl and _area[g.cell(p)] == 1)

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

func _bodies(players: Array, heroes: Array) -> void:
	var n := pos.size()
	_bpos = pos.duplicate()
	_blvl = lvl.duplicate()
	_bw = PackedFloat32Array()
	_bw.resize(n)
	_bw.fill(1.0)
	for h in heroes:   # untyped: a table player may have been freed since the last refresh
		if is_instance_valid(h):
			_bpos.append(h.global_position)
			_blvl.append(L.level_at(h.global_position.y + 0.1))
			_bw.append(1.2)
	for player: Node3D in players:
		_bpos.append(player.global_position)
		_blvl.append(L.level_at(player.global_position.y + 0.1))
		_bw.append(PLAYER_W)
	_hash.clear()
	for j in _bpos.size():
		if j < n and (tr[j] >= 0 or gone[j] == 1):
			continue   # on the stairs: out of the floor pressure
		var k := _key(_blvl[j], _bpos[j])
		if not _hash.has(k):
			_hash[k] = []
		_hash[k].append(j)

func _key(l: int, p: Vector3) -> int:
	return l * 1000000 + (floori(p.z / H) + 500) * 1000 + (floori(p.x / H) + 500)

# Pressure velocity on extra i at p: every other body within H pushes it away, (1 - r/H)^2 * weight.
func _push(i: int, p: Vector3, l: int, player: Node3D) -> Vector3:
	var push := Vector3.ZERO
	var hx := floori(p.x / H)
	var hz := floori(p.z / H)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var k: int = l * 1000000 + (hz + dz + 500) * 1000 + (hx + dx + 500)
			if not _hash.has(k):
				continue
			for j: int in _hash[k]:
				if j == i:
					continue
				var r := p - _bpos[j]
				r.y = 0.0
				var dist := r.length()
				if dist >= H:
					continue
				var w := 1.0 - dist / H
				var dir := r / dist if dist > 0.001 else Vector3(cos(i * 2.4), 0, sin(i * 2.4))
				push += dir * w * w * _bw[j]
	return push * PRESSURE

# Crowd density felt at p (sum of (1 - r/H)^2 of the first `upto` bodies, i.e. extras + heroes, not the player).
func _density(p: Vector3, l: int, upto: int) -> float:
	var dens := 0.0
	var hx := floori(p.x / H)
	var hz := floori(p.z / H)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var k: int = l * 1000000 + (hz + dz + 500) * 1000 + (hx + dx + 500)
			if not _hash.has(k):
				continue
			for j: int in _hash[k]:
				if j >= upto:
					continue
				var r := p - _bpos[j]
				r.y = 0.0
				var w := 1.0 - r.length() / H
				if w > 0.0:
					dens += w * w
	return dens

# Nearest extra within r of p (doors open for them), or Vector3.INF.
func nearest_extra(p: Vector3, r: float) -> Vector3:
	var bd := r
	var out := Vector3.INF
	for i in pos.size():
		if gone[i] == 1 or absf(pos[i].y - p.y) > 2.0:
			continue
		var d := Vector2(pos[i].x - p.x, pos[i].z - p.z).length()
		if d < bd:
			bd = d
			out = pos[i]
	return out

# ---------- coming and going ----------

# Extras at the party (those on their way out included).
func present() -> int:
	return gone.count(0)

# Up to n free extras (not held or pinned) head for the street; never leaves fewer than MIN_STAY. -> how many.
func leave(n: int) -> int:
	n = mini(n, present() - _leaving.size() - _put_off.size() - MIN_STAY)
	var free := _free_to_go()
	var out := 0
	while out < n and not free.is_empty():
		var k := rng.randi() % free.size()
		_go(free[k])
		free.remove_at(k)
		out += 1
	return out

# A group goes home together: a random free extra and the nearest free ones on its floor, up to n, all setting off
# at once and at about the same pace (same exclusions and MIN_STAY as leave()). -> how many.
func leave_group(n: int) -> int:
	n = mini(n, present() - _leaving.size() - _put_off.size() - MIN_STAY)
	var free := _free_to_go()
	if n <= 0 or free.is_empty():
		return 0
	var first: int = free[rng.randi() % free.size()]
	var group := free.filter(func(i: int) -> bool: return lvl[i] == lvl[first])
	group.sort_custom(func(a: int, b: int) -> bool: return pos[a].distance_squared_to(pos[first]) < pos[b].distance_squared_to(pos[first]))
	group = group.slice(0, n)
	var pace := rng.randf_range(0.95, 1.15)
	for i: int in group:
		speed[i] = pace + rng.randf_range(-0.05, 0.05)
		_go(i)
	return group.size()

func _free_to_go() -> Array:
	var free: Array = []
	for i in pos.size():
		if gone[i] == 0 and not _leaving.has(i) and not _put_off.has(i) and not _held.has(i) and tr[i] < 0:
			free.append(i)
	return free

# Extras at the party who are not on their way out (or waiting to be).
func staying() -> int:
	return present() - _leaving.size() - _put_off.size()

func leave_all() -> void:
	_held.clear()
	_pin.clear()
	for i in pos.size():
		if gone[i] == 0 and not _leaving.has(i):
			_go(i)

# Up to n gone extras walk in from the street. -> how many.
func arrive(n: int) -> int:
	var out := 0
	if _exit < 0:
		return 0
	if _area_lvl >= 0:
		_late += n
		return 0
	var g: Grid = grids[0]
	var at: Vector3 = attractors[_exit].at
	for i in pos.size():
		if out >= n:
			break
		if gone[i] == 0:
			continue
		var p := at + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(-1.2, 0.3))
		pos[i] = p if g.walkable(p) else at
		lvl[i] = 0
		vel[i] = Vector3.ZERO
		tr[i] = -1
		gone[i] = 0
		_retarget(i)
		out += 1
	return out

func _go(i: int) -> void:
	if _exit < 0:
		return
	if _area_lvl >= 0:
		_put_off[i] = true
		return
	if target[i] >= 0:
		attractors[target[i]].count -= 1
	target[i] = _exit
	attractors[_exit].count += 1
	_leaving[i] = 0.0
	arrived[i] = 0
	timer[i] = 0.0
	best[i] = FAR

func _vanish(i: int) -> void:
	if target[i] >= 0:
		attractors[target[i]].count -= 1
	target[i] = -1
	gone[i] = 1
	arrived[i] = 0
	tr[i] = -1
	vel[i] = Vector3.ZERO
	_leaving.erase(i)
	_bar_group.erase(i)
	if extras != null:
		extras.hide_extra(i)

# ---------- bar customers, party rooms ----------

# Extras that have arrived at a drink attractor within r of `at` (bar customers), nearest first.
func customers(at: Vector3, r: float) -> Array[int]:
	var out: Array[int] = []
	for i in pos.size():
		if gone[i] == 0 and not _leaving.has(i) and not _held.has(i) and tr[i] < 0 and arrived[i] == 1 and target[i] >= 0 and attractors[target[i]].kind == "drink" \
				and pos[i].distance_to(at) < r:
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return pos[a].distance_to(at) < pos[b].distance_to(at))
	return out

# Sends up to n free extras to the drink attractor nearest `at` (bar shift); they show up in customers() on arrival.
func call_to_bar(at: Vector3, n: int) -> void:
	var ai := _drink_at(at)
	if ai < 0:
		return
	var free: Array = []
	for i in pos.size():
		if gone[i] == 0 and not _leaving.has(i) and tr[i] < 0 and target[i] != ai and not _held.has(i) \
				and _can_reach(i, grids[lvl[i]].cell(pos[i]), attractors[ai]):
			free.append(i)
	free.sort_custom(func(p: int, q: int) -> bool: return _call_d(p, at) < _call_d(q, at))
	for i: int in free.slice(0, n):
		_aim(i, ai)

func _drink_at(at: Vector3) -> int:
	var ai := -1
	var bd := 4.0   # no drink spot at the bar (unreachable): don't send them to the fridge instead
	for k in attractors.size():
		var a: Dictionary = attractors[k]
		if a.kind == "drink" and (a.at as Vector3).distance_to(at) < bd:
			bd = (a.at as Vector3).distance_to(at)
			ai = k
	return ai

func _aim(i: int, ai: int) -> void:
	if target[i] >= 0:
		attractors[target[i]].count -= 1
	target[i] = ai
	attractors[ai].count += 1
	arrived[i] = 0
	timer[i] = 0.0
	best[i] = FAR

func _call_d(i: int, at: Vector3) -> float:   # another floor is a long way round
	return pos[i].distance_to(at) + 8.0 * absf(pos[i].y - at.y) / 3.0

# on: extra i stays where it is (its dwell never runs out) until hold(i, false) or release(i).
func hold(i: int, on: bool) -> void:
	if on:
		if gone[i] == 0 and not _leaving.has(i):
			_held[i] = true
	else:
		_held.erase(i)
		_pin.erase(i)

# Hold extra i on the walkable spot nearest `at`, facing `look`, until hold(i, false) or release(i).
func pin(i: int, at: Vector3, look: Vector3) -> void:
	if gone[i] == 1 or _leaving.has(i):
		return
	var g: Grid = grids[lvl[i]]
	var c := _nearest_walkable(g, at, 1.0)
	_held[i] = true
	_pin[i] = [g.centre(c) if c >= 0 else pos[i], look]

# Served: let go and send it somewhere else.
func release(i: int) -> void:
	_pin.erase(i)
	_held.erase(i)
	if at_party(i):
		_retarget(i)

# Still at the party (not gone, not on the way out).
func at_party(i: int) -> bool:
	return gone[i] == 0 and not _leaving.has(i)

# Extras within r of p on the same floor, nearest first.
func near(p: Vector3, r: float) -> Array[int]:
	var out: Array[int] = []
	for i in pos.size():
		if at_party(i) and tr[i] < 0 and absf(pos[i].y - p.y) < 1.2 and pos[i].distance_to(p) < r:
			out.append(i)
	out.sort_custom(func(a: int, b: int) -> bool: return pos[a].distance_to(p) < pos[b].distance_to(p))
	return out

func extra_pos(i: int) -> Vector3:
	return pos[i]

# Party room music off/on (crowd.set_party): its dance floor stops/starts attracting; its dancers move on.
func set_party(key: String, on: bool) -> void:
	for ai in attractors.size():
		var a: Dictionary = attractors[ai]
		if a.kind == "dance" and a.room == key:
			a.on = on
			if not on:
				for i in pos.size():
					if gone[i] == 0 and target[i] == ai and not _held.has(i):
						_retarget(i)

# ---------- the quick lobby's bar shift: its own guests, in an otherwise empty house ----------

# Up to k more of them on the way to the bar at `at`, until `need` are here. Gone extras appear a short walk away
# (BAR_FROM m), if possible not in a player's room; those just sent home turn round first.
func bar_summon(at: Vector3, need: int, players: Array, k := 1) -> void:
	var ai := _drink_at(at)
	if ai < 0:
		return
	for i: int in _bar_group:
		if _bar_group[i] and at_party(i):
			need -= 1
	k = mini(k, need)
	for i: int in _bar_group.keys():
		if k <= 0:
			return
		if _leaving.has(i) and _can_reach(i, grids[lvl[i]].cell(pos[i]), attractors[ai]):
			_leaving.erase(i)
			_bar_group[i] = true
			_aim(i, ai)
			k -= 1
	if k <= 0:
		return
	var a: Dictionary = attractors[ai]
	var g: Grid = grids[a.lvl]
	var dist: PackedFloat32Array = a.dist
	var rooms: Array = players.map(func(p: Node3D) -> String: return Rooms.room_at(p.global_position))
	var hidden: Array = []
	var seen: Array = []
	for c: int in g.room_cells:
		if dist[c] < BAR_FROM.x or dist[c] > BAR_FROM.y:
			continue
		var p := g.centre(c)
		if players.any(func(q: Node3D) -> bool: return q.global_position.distance_to(p) < 2.0):
			continue
		(seen if Rooms.room_at(p) in rooms else hidden).append(c)
	var cells := hidden if not hidden.is_empty() else seen
	if cells.is_empty():
		return
	for i in pos.size():
		if k <= 0:
			return
		if gone[i] == 0:
			continue
		pos[i] = g.centre(cells[rng.randi() % cells.size()])
		lvl[i] = g.lvl
		vel[i] = Vector3.ZERO
		tr[i] = -1
		gone[i] = 0
		speed[i] = rng.randf_range(1.2, 1.6)
		_bar_group[i] = true
		_aim(i, ai)
		k -= 1

# The shift is over: its guests walk out (never anybody else).
func bar_dismiss() -> void:
	for i: int in _bar_group.keys():
		_bar_group[i] = false
		_held.erase(i)
		_pin.erase(i)
		if not _leaving.has(i):
			_go(i)

# The shift's guests still in the house.
func bar_count() -> int:
	return _bar_group.size()

func _unseen(i: int, players: Array) -> bool:
	var room := Rooms.room_at(pos[i])
	return not players.any(func(p: Node3D) -> bool:
		return L.level_at(p.global_position.y + 0.1) == lvl[i] and (Rooms.room_at(p.global_position) == room or p.global_position.distance_to(pos[i]) < 5.0))

# ---------- a co-op client's copy: no grids, no rules, only what the host sends (crowd.gd) ----------

var _from := PackedVector3Array()
var _to := PackedVector3Array()
var _to_yaw := PackedFloat32Array()
var _from_yaw := PackedFloat32Array()
var _age := 0.0
var _gap := 0.1
var _code := PackedByteArray()   # as extras.code

# 8 bytes each from `at` on: x, y, z (cm, s16), yaw (u8), extras.code.
func net_apply(b: PackedByteArray, at: int, n: int) -> void:
	var first := pos.size() != n
	if first:
		pos.resize(n)
		_from.resize(n)
		_to.resize(n)
		yaw.resize(n)
		_from_yaw.resize(n)
		_to_yaw.resize(n)
		lvl.resize(n)
		tr.resize(n)
		tr.fill(-1)
		gone.resize(n)
		_code.resize(n)
		extras.set_count(n)
	_gap = lerpf(_gap, clampf(_age, 0.05, 0.3), 0.2)
	_age = 0.0
	for i in n:
		var k := at + i * 8
		var p := Vector3(b.decode_s16(k), b.decode_s16(k + 2), b.decode_s16(k + 4)) * 0.01
		var was_gone := gone[i] == 1
		_code[i] = b[k + 7]
		gone[i] = 1 if _code[i] == extras.HIDDEN else 0
		if first or was_gone or pos[i].distance_to(p) > 2.0:
			pos[i] = p
			yaw[i] = b[k + 6] / 256.0 * TAU
		_from[i] = pos[i]
		_from_yaw[i] = yaw[i]
		_to[i] = p
		_to_yaw[i] = b[k + 6] / 256.0 * TAU

func net_step(dt: float, player: Node3D, heroes: Array, others: Array) -> void:
	_age += dt
	var k := minf(_age / _gap, 1.25)   # a late packet: on a little further
	for i in pos.size():
		if gone[i] == 1:
			extras.hide_extra(i)
			continue
		pos[i] = _from[i].lerp(_to[i], k)
		yaw[i] = lerp_angle(_from_yaw[i], _to_yaw[i], minf(k, 1.0))
		lvl[i] = L.level_at(pos[i].y + 0.1)
		var anim := _code[i] >> 6
		var amount := _code[i] & 63
		extras.set_extra(i, pos[i], yaw[i], anim, float(amount) if anim == 2 else amount / 30.0)
	var all: Array = others if player == null else [player] + others
	_bodies(all, heroes)
	player_slow = 1.0
	if player != null:
		player_slow = clampf(1.0 - 0.3 * _density(player.global_position, L.level_at(player.global_position.y + 0.1), _bpos.size() - all.size()), 0.45, 1.0)

