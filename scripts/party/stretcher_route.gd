# The way of a stretcher through the house (ambulance.gd): a path down the middle of rooms, doors and flights, and where the
# two carriers and the thing between them are at every point of it. Pure data: runs on another thread.
#   var r := Route.new(field.grids)
#   var plan: Dictionary = r.plan([rear, front], to, ends)      # {} = no way
#     plan.len: m the faster of the two walks; Route.at(plan, Route.index(plan, m)): [middle, heading, floor y front, rear]
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const HALF := 1.23          # stretcher's middle -> a carrier's body
const DS := 0.12            # m between two samples of a path
const ROOM := 6             # cells (0.25 m): up to this far from the walls the middle is better
const WALLS := 9.0          # what a cell right at a wall costs more
const HALL_X := 4.9         # where the flights begin / end on the hall side
const LANE := 0.65          # the lanes run this far from the stairwell's outer walls: wide enough to turn on the landing
const LAND := Vector2(0.38, 0.42)   # ... whose corners they aim at (from the walls: the smoothing rounds them off)
const DOWN := [Vector2(5.15, 8.75), Vector2(5.15, 11.55)]   # foot of the lowest flight -> front door: round the wall's end
const TURN := 1.35          # the rear one is at most this many lengths of path behind (in a U-turn)

var _grids: Array
var _astar := {}            # level -> AStarGrid2D

func _init(grids: Array) -> void:
	_grids = grids

# ---------- the grid of a level ----------

func _grid(l: int) -> AStarGrid2D:
	if _astar.has(l):
		return _astar[l]
	var g: Object = _grids[l]
	var nx: int = g.nx
	var nz: int = g.nz
	var walk: PackedByteArray = g.walk
	var d := PackedFloat32Array()   # cells to the nearest wall (two sweeps)
	d.resize(nx * nz)
	for pass_ in 2:
		for i in nx * nz:
			var c := i if pass_ == 0 else nx * nz - 1 - i
			if walk[c] == 0:
				d[c] = 0.0
				continue
			var x := c % nx
			@warning_ignore("integer_division")
			var z := c / nx
			var s := -1 if pass_ == 0 else 1
			var v := float(ROOM) if pass_ == 0 else d[c]
			if x + s >= 0 and x + s < nx:
				v = minf(v, d[c + s] + 1.0)
			if z + s >= 0 and z + s < nz:
				v = minf(v, d[c + s * nx] + 1.0)
				if x > 0:
					v = minf(v, d[c + s * nx - 1] + 1.4)
				if x < nx - 1:
					v = minf(v, d[c + s * nx + 1] + 1.4)
			d[c] = v
	var a := AStarGrid2D.new()
	a.region = Rect2i(0, 0, nx, nz)
	a.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	a.update()
	for c in nx * nz:
		@warning_ignore("integer_division")
		var at_ := Vector2i(c % nx, c / nx)
		if walk[c] == 0:
			a.set_point_solid(at_, true)
		else:
			var k := 1.0 - d[c] / ROOM
			a.set_point_weight_scale(at_, 1.0 + WALLS * k * k)
	_astar[l] = a
	return a

func _cell(l: int, p: Vector3) -> Vector2i:
	var g: Object = _grids[l]
	var a: AStarGrid2D = _grid(l)
	var c := Vector2i(floori((p.x - float(g.x0)) / 0.25), floori((p.z - float(g.z0)) / 0.25))
	for r in 9:   # the nearest free one
		var best := Vector2i(-1, -1)
		var bd := INF
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := c + Vector2i(dx, dz)
				if maxi(absi(dx), absi(dz)) == r and a.region.has_point(q) and not a.is_point_solid(q) and dx * dx + dz * dz < bd:
					bd = dx * dx + dz * dz
					best = q
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

# Adds the points between two places on one level to `out`; null: no way. (Packed arrays are values: returned, not changed.)
func _flat(l: int, from: Vector3, to: Vector3) -> Variant:
	var a := _cell(l, from)
	var b := _cell(l, to)
	if a.x < 0 or b.x < 0:
		return null
	var ids := _grid(l).get_id_path(a, b)
	if ids.is_empty():
		return null
	var g: Object = _grids[l]
	var out := PackedVector3Array()
	for i in range(1, ids.size() - 1):
		out.append(Vector3(float(g.x0) + (ids[i].x + 0.5) * 0.25, L.base(l), float(g.z0) + (ids[i].y + 0.5) * 0.25))
	return out

# from -> to through the house, [] if there is no way. Without the smoothing.
func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := L.level_at(from.y + 0.1)
	var b := L.level_at(to.y + 0.1)
	var out := PackedVector3Array([from])
	if a < b:   # up is down backwards
		out = way(to, from)
		out.reverse()
		return out
	var here := from
	var s: Array = L.STAIRWELL
	var north := float(s[1]) + LANE
	var south := float(s[3]) - LANE
	for l in range(a, b, -1):
		var y := L.base(l)
		var low := L.base(l - 1)
		var top := Vector3(HALL_X, y, north)
		var leg: Variant = _flat(l, here, top)
		if leg == null:
			return PackedVector3Array()
		out.append_array(leg)
		var mid := (y + low) * 0.5
		here = Vector3(HALL_X, low, south - 0.15)
		var land := float(s[0]) + LAND.x
		out.append_array([top, Vector3(float(s[2]), y, north), Vector3(1.4, mid, north), Vector3(land, mid, float(s[1]) + LAND.y),
			Vector3(land, mid, float(s[3]) - LAND.y), Vector3(1.4, mid, south), Vector3(float(s[2]), low, south), here])
		if l == 1 and to.x < float(s[2]) and to.z > float(s[3]) - 0.1:
			out.remove_at(out.size() - 1)
			for d: Vector2 in DOWN:
				here = Vector3(d.x, low, d.y)
				out.append(here)
	var rest: Variant = _flat(b, here, to)
	if rest == null:
		return PackedVector3Array()
	out.append_array(rest)
	out.append(to)
	return out

static func length(p: PackedVector3Array) -> float:
	var d := 0.0
	for i in range(1, p.size()):
		d += p[i].distance_to(p[i - 1])
	return d

# The floor under p: flat, or on the flights (hint: about how high it is).
static func floor_y(p: Vector3, hint: float) -> float:
	var s: Array = L.STAIRWELL
	var south := p.z > (float(s[1]) + float(s[3])) * 0.5   # the lower half of each flight
	if p.x >= float(s[2]) or p.x < float(s[0]) or p.z < float(s[1]) or p.z > float(s[3]) or (hint < 0.05 and not south):
		return L.base(L.level_at(hint + 0.3))
	var h: float = L.HEIGHTS[0]
	var land := float(s[0]) + (float(s[2]) - float(s[0])) * 0.27
	var k := clampf((p.x - land) / (float(s[2]) - land), 0.0, 1.0)   # 0 landing .. 1 hall
	var base := h * maxf(floorf((hint + (0.25 if south else -0.25) * h) / h), 0.0)
	return base + h * (0.5 * (1.0 - k) if south else 0.5 + 0.5 * k)

# ---------- both carriers ----------

static func _resample(p: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([p[0]])
	var left := DS
	for i in range(1, p.size()):
		var a := p[i - 1]
		var d := a.distance_to(p[i])
		while d >= left and d > 0.0:
			a = a.lerp(p[i], left / d)
			d = a.distance_to(p[i])
			out.append(a)
			left = DS
		left -= d
	if out[out.size() - 1].distance_to(p[p.size() - 1]) > 0.02:
		out.append(p[p.size() - 1])
	return out

# Mean over up to `n` neighbours to each side; the ends stay.
static func _smooth(p: PackedVector3Array, n: int) -> PackedVector3Array:
	var out := p.duplicate()
	for i in p.size():
		var w := mini(n, mini(i, p.size() - 1 - i))
		var s := Vector3.ZERO
		for k in range(-w, w + 1):
			s += p[i + k]
		out[i] = s / (2 * w + 1)
	return out

# start = [rear, front] as they stand; then to `to`, and straight on to every point of `ends`. {} = no way.
func plan(start: Array, to: Vector3, ends: Array = []) -> Dictionary:
	var raw := way(start[1], to)
	if raw.is_empty():
		return {}
	raw.insert(0, start[0])
	for e: Vector3 in ends:
		raw.append(e)
	return _rods(raw, (start[0] as Vector3).distance_to(start[1]))

func _rods(raw: PackedVector3Array, first: float) -> Dictionary:
	var fine := _resample(raw)
	var a := roundi(first / DS)            # the first and the last length stay straight: they stand exactly there
	var b := maxi(fine.size() - 1 - roundi(2.0 * HALF / DS), a)
	var p := fine.slice(0, a)
	p.append_array(_smooth(_smooth(fine.slice(a, b + 1), 4), 4))
	p.append_array(fine.slice(b + 1))
	for i in p.size():
		p[i].y = floor_y(p[i], p[i].y)
	var n := p.size()
	var centre := PackedVector3Array()
	var yaws := PackedFloat32Array()
	var last := 0.0
	var span := 2.0 * HALF
	for f in range(a, n):
		var r := f
		var far := maxi(f - 1, 0)
		var fd := 0.0
		while r > 0 and (f - r) * DS < span * TURN:
			r -= 1
			var d := Vector2(p[f].x - p[r].x, p[f].z - p[r].z).length()
			if d > fd:
				fd = d
				far = r
			if d >= span:
				break
		var v := p[f] - p[far]
		var yaw := atan2(v.x, v.z)
		last = yaw if yaws.is_empty() else last + wrapf(yaw - last, -PI, PI)
		yaws.append(last)
		centre.append((p[f] + p[far]) * 0.5)
	# no jerks: the turning is spread out
	centre = _smooth(centre, 3)
	var turned := yaws.duplicate()
	for i in yaws.size():
		var w := mini(5, mini(i, yaws.size() - 1 - i))
		var s := 0.0
		for k in range(-w, w + 1):
			s += yaws[i + k]
		turned[i] = s / (2 * w + 1)
	var yf := PackedFloat32Array()
	var yr := PackedFloat32Array()
	var tau := PackedFloat32Array([0.0])
	for i in centre.size():
		var d := Vector3(sin(turned[i]), 0, cos(turned[i])) * HALF
		yf.append(floor_y(centre[i] + d, p[a + i].y))
		yr.append(floor_y(centre[i] - d, 2.0 * centre[i].y - p[a + i].y))
		if i > 0:
			var e := Vector3(sin(turned[i - 1]), 0, cos(turned[i - 1])) * HALF
			var m := centre[i] - centre[i - 1]
			tau.append(tau[i - 1] + maxf(maxf((m + d - e).length(), (m - d + e).length()), 0.001))
	return {"path": p, "first": a, "centre": centre, "yaw": turned, "yf": yf, "yr": yr, "tau": tau, "len": tau[tau.size() - 1]}

# Index (with fraction) of a plan after `t` metres; from = where to start looking.
static func index(plan_: Dictionary, t: float, from := 0.0) -> float:
	var tau: PackedFloat32Array = plan_.tau
	if tau.size() < 2:
		return 0.0
	var i := mini(int(from), tau.size() - 2)
	while i < tau.size() - 2 and tau[i + 1] < t:
		i += 1
	return i + clampf((t - tau[i]) / maxf(tau[i + 1] - tau[i], 0.0001), 0.0, 1.0)

static func at(plan_: Dictionary, idx: float) -> Array:
	var i := int(idx)
	var c: PackedVector3Array = plan_.centre
	i = mini(i, c.size() - 1)
	var j := mini(i + 1, c.size() - 1)
	var k := idx - i
	return [c[i].lerp(c[j], k), lerpf(plan_.yaw[i], plan_.yaw[j], k), lerpf(plan_.yf[i], plan_.yf[j], k), lerpf(plan_.yr[i], plan_.yr[j], k)]
