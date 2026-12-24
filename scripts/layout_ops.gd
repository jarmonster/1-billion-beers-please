# Geometry ops on house_layout.gd's static data, used by the runtime editor (scripts/editor/editor.gd).
extends RefCounted

const L = preload("res://scripts/house_layout.gd")
const EPS := 0.001

static func _eq(a: float, b: float) -> bool:
	return absf(a - b) < EPS

# Draggable wall lines of level `scope` (or all levels with -1):
# {"axis": "x" (constant x, runs along z) or "z", "value", "a": min extent, "b": max extent, "outer": bool}
static func lines(scope: int) -> Array:
	var out: Array = []
	for li in L.LEVELS.size():
		if scope >= 0 and li != scope:
			continue
		var lv: Dictionary = L.LEVELS[li]
		for w: Array in lv.walls:
			_add_seg(out, float(w[0]), float(w[1]), float(w[2]), float(w[3]))
		var rects: Array = lv.rooms.values() + lv.solids
		for r: Array in rects:
			var x1: float = r[0]
			var z1: float = r[1]
			var x2: float = r[2]
			var z2: float = r[3]
			_add_seg(out, x1, z1, x1, z2)
			_add_seg(out, x2, z1, x2, z2)
			_add_seg(out, x1, z1, x2, z1)
			_add_seg(out, x1, z2, x2, z2)
	for ln: Dictionary in out:
		ln["outer"] = is_outer(ln.axis, ln.value)
	return out

static func is_outer(axis: String, v: float) -> bool:
	if axis == "x":
		return _eq(v, L.X0) or _eq(v, L.W)
	return _eq(v, L.N) or _eq(v, L.D)

static func _add_seg(out: Array, x1: float, z1: float, x2: float, z2: float) -> void:
	var axis: String
	var v: float
	var a: float
	var b: float
	if _eq(x1, x2) and not _eq(z1, z2):
		axis = "x"
		v = x1
		a = minf(z1, z2)
		b = maxf(z1, z2)
	elif _eq(z1, z2) and not _eq(x1, x2):
		axis = "z"
		v = z1
		a = minf(x1, x2)
		b = maxf(x1, x2)
	else:
		return
	for ln: Dictionary in out:
		if ln.axis == axis and _eq(ln.value, v):
			ln.a = minf(ln.a, a)
			ln.b = maxf(ln.b, b)
			return
	out.append({"axis": axis, "value": v, "a": a, "b": b, "outer": false})

# Moves every coordinate equal to `from` on `axis` ("x"/"z") to `to`. scope: level index, or -1 = whole building.
# Returns false (and leaves the data untouched) when the result would be invalid.
static func move_line(axis: String, from: float, to: float, scope: int) -> bool:
	if _eq(from, to):
		return true
	var snap := L.to_dict()
	if is_outer(axis, from):
		scope = -1
	var ai := 0 if axis == "x" else 1   # first index on the axis within [x1, z1, x2, z2]
	var old_x0 := L.X0
	var old_w := L.W
	for li in L.LEVELS.size():
		if scope >= 0 and li != scope:
			continue
		var lv: Dictionary = L.LEVELS[li]
		for w: Array in lv.walls:
			_move_wall(w, ai, from, to)
		for r: Array in lv.rooms.values() + lv.solids:
			_move_rect(r, ai, from, to)
	if scope < 0:
		_move_rect(L.STAIRWELL, ai, from, to)
		_move_rect(L.BALCONY, ai, from, to)
		for p: Array in L.SLAB_PIECES:
			_move_rect(p, ai, from, to)
		if axis == "x":
			if _eq(L.X0, from):
				L.X0 = to
			if _eq(L.W, from):
				L.W = to
		else:
			if _eq(L.N, from):
				L.N = to
			if _eq(L.D, from):
				L.D = to
		if axis == "x" and (not _eq(old_x0, L.X0) or not _eq(old_w, L.W)):
			_remap_x(old_x0, old_w)
	if not _valid(scope):
		L.from_dict(snap)
		return false
	return true

static func _move_rect(r: Array, ai: int, from: float, to: float) -> void:
	for i: int in [ai, ai + 2]:
		if _eq(float(r[i]), from):
			r[i] = to

static func _move_wall(w: Array, ai: int, from: float, to: float) -> void:
	var s := Vector2(w[0], w[1])
	var e := Vector2(w[2], w[3])
	var hit := false
	for i: int in [ai, ai + 2]:
		if _eq(float(w[i]), from):
			w[i] = to
			hit = true
	if not hit:
		return
	var ns := Vector2(w[0], w[1])
	var ne := Vector2(w[2], w[3])
	var old_len := s.distance_to(e)
	var new_len := ns.distance_to(ne)
	if old_len < EPS or new_len < EPS:
		return
	var od := (e - s) / old_len
	var nd := (ne - ns) / new_len
	var ops: Array = w[5]
	var kept: Array = []
	for o: Array in ops:
		var width: float = o[1]
		if new_len < width + 0.1:
			continue
		var p := s + od * float(o[0])     # absolute centre before the move
		var t := (p - ns).dot(nd)
		o[0] = snappedf(clampf(t, width / 2.0, new_len - width / 2.0), 0.0001)
		kept.append(o)
	w[5] = kept

# Linear remap of ROOF x and GABLE_WINDOWS from [old_x0, old_w] to [X0, W].
static func _remap_x(old_x0: float, old_w: float) -> void:
	var span := old_w - old_x0
	if span < EPS:
		return
	for p: Array in L.ROOF:
		p[0] = L.X0 + (float(p[0]) - old_x0) / span * (L.W - L.X0)
	for i in L.GABLE_WINDOWS.size():
		L.GABLE_WINDOWS[i] = L.X0 + (float(L.GABLE_WINDOWS[i]) - old_x0) / span * (L.W - L.X0)

static func _valid(scope: int) -> bool:
	for li in L.LEVELS.size():
		if scope >= 0 and li != scope:
			continue
		var lv: Dictionary = L.LEVELS[li]
		for r: Array in lv.rooms.values():
			if float(r[2]) - float(r[0]) < 1.0 - EPS or float(r[3]) - float(r[1]) < 1.0 - EPS:
				return false
		for r: Array in lv.solids:
			if float(r[2]) < float(r[0]) - EPS or float(r[3]) < float(r[1]) - EPS:
				return false
		for w: Array in lv.walls:
			if Vector2(w[0], w[1]).distance_to(Vector2(w[2], w[3])) < 0.1:
				return false
	return true

# Floor-to-floor height of `level` (clamped 2.2..6). Lower levels shift the roof, the top level scales it.
static func set_height(level: int, h: float) -> void:
	h = clampf(h, 2.2, 6.0)
	var old: float = L.HEIGHTS[level]
	if _eq(old, h):
		return
	var top := L.LEVELS.size() - 1
	if level < top:
		for p: Array in L.ROOF:
			p[1] = float(p[1]) + (h - old)
	else:
		var b := L.base(top)
		for p: Array in L.ROOF:
			p[1] = b + (float(p[1]) - b) * h / old
	L.HEIGHTS[level] = h

# ---------- roof surfaces (editor "Roof" tab) ----------
# L.ROOF is a gambrel profile of [x, y] points; surface i runs from point i to point i+1 (extruded along z).
# A surface is edited as a line: angle (degrees from horizontal, + rises toward +x) and offset (perpendicular
# distance from the roof centre C = mid-x at the top level's floor). Changing the angle pivots the surface about
# its midpoint; changing the offset slides it along its normal. Inner points are re-intersected from the
# neighbouring lines; the two eave points keep their height (wall top) and slide in/out along their line.

static func _roof_c() -> Vector2:
	return Vector2((L.X0 + L.W) * 0.5, L.base(L.LEVELS.size() - 1))

static func roof_surface_count() -> int:
	return L.ROOF.size() - 1

static func _pt(i: int) -> Vector2:
	return Vector2(float(L.ROOF[i][0]), float(L.ROOF[i][1]))

# {"angle": deg, "offset": m}
static func roof_surface(i: int) -> Dictionary:
	var a := _pt(i)
	var d := (_pt(i + 1) - a).normalized()
	var n := Vector2(-d.y, d.x)
	var off := (a - _roof_c()).dot(n)
	return {"angle": rad_to_deg(atan2(d.y, d.x)), "offset": absf(off)}

# Sets surface i (and its mirror twin across the centre when `mirror`). Returns false (and changes nothing)
# if the result would be degenerate (near-parallel neighbours, points out of x order, eave above ridge...).
static func set_roof_surface(i: int, angle_deg: float, offset: float, mirror := true) -> bool:
	var c := _roof_c()
	var cnt := roof_surface_count()
	var pts: Array[Vector2] = []
	var dirs: Array[Vector2] = []
	for k in cnt:
		pts.append((_pt(k) + _pt(k + 1)) * 0.5)
		dirs.append((_pt(k + 1) - _pt(k)).normalized())
	var edits := [[i, angle_deg]]
	var j := cnt - 1 - i
	if mirror and j != i:
		edits.append([j, -angle_deg])
	for e: Array in edits:
		var k: int = e[0]
		var a := deg_to_rad(float(e[1]))
		var d := Vector2(cos(a), sin(a))
		var m := pts[k]
		if k == j and mirror and j != i:   # twin: mirror of surface i's new line (same offset already)
			pts[k] = Vector2(2.0 * c.x - pts[i].x, pts[i].y)
			dirs[k] = d
			continue
		var od := dirs[k]   # old line: its offset decides whether the caller changed the offset
		var on := Vector2(-od.y, od.x)
		var old_off := absf((pts[k] - c).dot(on))
		var n := Vector2(-d.y, d.x)
		if (m - c).dot(n) < 0.0:
			n = -n
		m += n * (offset - old_off)
		pts[k] = m
		dirs[k] = d
	var out: Array = []
	var first := _on_line_y(pts[0], dirs[0], _pt(0).y)
	if first == Vector2.INF:
		return false
	out.append(first)
	for k in range(1, cnt):
		var p := _intersect(pts[k - 1], dirs[k - 1], pts[k], dirs[k])
		if p == Vector2.INF:
			return false
		out.append(p)
	var last := _on_line_y(pts[cnt - 1], dirs[cnt - 1], _pt(cnt).y)
	if last == Vector2.INF:
		return false
	out.append(last)
	for k in range(1, out.size()):
		if (out[k] as Vector2).x <= (out[k - 1] as Vector2).x + 0.05:
			return false
	for k in range(1, out.size() - 1):   # inner points stay above the eaves
		if (out[k] as Vector2).y <= maxf((out[0] as Vector2).y, (out[-1] as Vector2).y) + 0.05:
			return false
	for k in out.size():
		L.ROOF[k] = [snappedf(out[k].x, 0.001), snappedf(out[k].y, 0.001)]
	return true

static func _on_line_y(p: Vector2, d: Vector2, y: float) -> Vector2:
	if absf(d.y) < 0.05:
		return Vector2.INF
	return p + d * ((y - p.y) / d.y)

static func _intersect(p1: Vector2, d1: Vector2, p2: Vector2, d2: Vector2) -> Vector2:
	var den := d1.cross(d2)
	if absf(den) < 0.05:
		return Vector2.INF
	return p1 + d1 * ((p2 - p1).cross(d2) / den)
