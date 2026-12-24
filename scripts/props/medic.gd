# Rescue gear. stretcher: origin on the floor in the middle, long side along z, head end +z, mattress 0.5 x 1.9 with
# its top at y 0.55, handles at x +-0.22, z +-1.12, y 0.55. Child "Legs" (origin under the frame at y 0.45: scale.y
# towards 0.1 folds them up), child "Blanket" (blanket and straps over someone lying there, hidden at first), child "Pillow"
# (origin at its foot: scale.y presses it down). measure() + drape() cut a blanket to the person who really lies there.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const Merge = preload("res://scripts/merge.gd")

const ITEMS := {
	"stretcher": {"name": "Stretcher", "size": Vector3(0.6, 0.62, 2.3), "colorable": false, "color": Color.WHITE, "solid": false},
}

static var black := Color(0.07, 0.07, 0.08).srgb_to_linear()
static var sheet := Color(0.88, 0.9, 0.92).srgb_to_linear()
static var yellow := Color(0.95, 0.75, 0.08).srgb_to_linear()
static var red := Color(0.75, 0.08, 0.06).srgb_to_linear()

static func build(_type: String, p: Prop) -> void:
	var alu := Color(0.62, 0.65, 0.7).srgb_to_linear()
	var pad := Color(0.16, 0.22, 0.34).srgb_to_linear()

	var frame := {}
	for sx: float in [-1.0, 1.0]:
		_box(frame, alu, Vector3(sx * 0.2, 0.43, -0.98), Vector3(sx * 0.25, 0.48, 0.98))
		for sz: float in [-1.0, 1.0]:
			_box(frame, alu, Vector3(sx * 0.2, 0.52, sz * 0.93), Vector3(sx * 0.24, 0.555, sz * 1.1))
			_box(frame, alu, Vector3(sx * 0.2, 0.45, sz * 0.93), Vector3(sx * 0.24, 0.53, sz * 0.97))
			_box(frame, black, Vector3(sx * 0.19, 0.515, sz * 1.04), Vector3(sx * 0.25, 0.565, sz * 1.17))
	for z: float in [-0.9, 0.0, 0.9]:
		_box(frame, alu, Vector3(-0.22, 0.43, z - 0.025), Vector3(0.22, 0.46, z + 0.025))
	_box(frame, pad, Vector3(-0.25, 0.47, -0.95), Vector3(0.25, 0.53, 0.95))
	_box(frame, sheet, Vector3(-0.235, 0.53, -0.93), Vector3(0.235, 0.55, 0.93))
	_flush(p, p.root, frame)

	var pillow := Node3D.new()
	pillow.name = "Pillow"
	pillow.position = Vector3(0, BED, 0)
	p.root.add_child(pillow)
	var c := {}
	_box(c, sheet, Vector3(-PILLOW.x, 0.0, PILLOW.y), Vector3(PILLOW.x, PILLOW_H, PILLOW.z))
	_flush(p, pillow, c)

	var legs := Node3D.new()
	legs.name = "Legs"
	legs.position = Vector3(0, 0.45, 0)
	p.root.add_child(legs)
	var l := {}
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_box(l, alu, Vector3(sx * 0.19, -0.36, sz * 0.7), Vector3(sx * 0.23, 0.0, sz * 0.74))
			_box(l, black, Vector3(sx * 0.18, -0.45, sz * 0.66), Vector3(sx * 0.24, -0.33, sz * 0.78))   # wheel
			_box(l, yellow, Vector3(sx * 0.195, -0.33, sz * 0.695), Vector3(sx * 0.225, -0.3, sz * 0.745))
		_box(l, alu, Vector3(sx * 0.195, -0.24, -0.72), Vector3(sx * 0.225, -0.21, 0.72))
	for sz: float in [-1.0, 1.0]:
		_box(l, alu, Vector3(-0.2, -0.3, sz * 0.705), Vector3(0.2, -0.27, sz * 0.735))
	_flush(p, legs, l)

	var blanket := Node3D.new()
	blanket.name = "Blanket"
	blanket.visible = false
	p.root.add_child(blanket)
	var b := {}
	_box(b, red, Vector3(-0.285, 0.52, -0.93), Vector3(0.285, 0.7, 0.42))
	_box(b, red, Vector3(-0.22, 0.7, -0.9), Vector3(0.22, 0.78, 0.4))
	_box(b, sheet, Vector3(-0.23, 0.775, 0.3), Vector3(0.23, 0.795, 0.42))   # turned-down edge
	for z: float in STRAPS:
		_box(b, black, Vector3(-0.295, 0.52, z), Vector3(0.295, 0.71, z + 0.08))
		_box(b, black, Vector3(-0.23, 0.71, z), Vector3(0.23, 0.79, z + 0.08))
		_box(b, yellow, Vector3(-0.04, 0.79, z + 0.01), Vector3(0.04, 0.8, z + 0.07))   # buckle
	_flush(p, blanket, b)

# One mesh per colour: `m` is colour -> Merge.
static func _box(m: Dictionary, tint: Color, a: Vector3, b: Vector3) -> void:
	if not m.has(tint):
		m[tint] = Merge.new()
	var bm := BoxMesh.new()
	bm.size = (b - a).abs()
	(m[tint] as Merge).add(bm, Transform3D(Basis(), (a + b) * 0.5))

static func _flush(p: Prop, parent: Node3D, m: Dictionary) -> void:
	for tint: Color in m:
		p.mesh((m[tint] as Merge).commit(), "trim", tint, Transform3D.IDENTITY, parent)

# ---------- the blanket over a real person (round 33) ----------
# Every row across the stretcher is the outline of all that lies there, seen from DIRS directions from the right edge over the
# top to the left one: how far it reaches in each. Rows at both ends of a strip know the whole strip, and strips between
# two such outlines are flat, so nothing underneath can come through.

const BED := 0.55            # top of the mattress
const PILLOW := Vector3(0.17, 0.66, 0.91)   # half width, from z, to z
const PILLOW_H := 0.05
const HEM := 0.42            # the blanket's upper edge
const TURN := 0.11           # ... turned down this far
const LOW := 0.50            # its lower edge, on the mattress's side
const HALF_W := 0.265        # at least this wide
const GAP := 0.014           # between body and cloth
const STEP := 0.125          # one row about every ... m
const DIRS := 9
const STRAPS := [-0.55, 0.05]
const STRAP_W := 0.08

# parts: [id, triangles (stretcher space, lying at the mattress's height)]. {"up": how much higher they have to lie so as not
# to sink in, "press": the pillow's scale.y, "z0", "dz", "n", "h": the rows, "under": ids of parts wholly under it}.
static func measure(parts: Array) -> Dictionary:
	var lo := INF
	var z0 := INF
	for p: Array in parts:
		for v: Vector3 in p[1]:
			z0 = minf(z0, v.z)
			if absf(v.x) < 0.26 and v.y < lo:
				lo = v.y
	if not is_finite(z0) or not is_finite(lo) or z0 > -0.4 or z0 < -1.6:
		return {}
	var up := clampf(BED + 0.003 - lo, 0.0, 0.1)
	z0 -= GAP
	var n := ceili((HEM - z0) / STEP)
	var dz := (HEM - z0) / n
	var nx := PackedFloat32Array()
	var ny := PackedFloat32Array()
	for k in DIRS:
		nx.append(cos(PI * k / (DIRS - 1)))
		ny.append(sin(PI * k / (DIRS - 1)))
	var h := []
	for i in n + 1:
		var row := PackedFloat32Array()
		for k in DIRS:
			row.append(absf(nx[k]) * HALF_W + ny[k] * (BED + 0.003 - LOW))
		h.append(row)
	var under := []
	var press := PILLOW_H
	for p: Array in parts:
		var tri: PackedVector3Array = p[1]
		var top := -INF
		for q in tri.size():
			var a := tri[q]
			a.y += up
			top = maxf(top, a.z)
			if a.z > PILLOW.y and a.z < PILLOW.z and absf(a.x) < PILLOW.x:
				press = minf(press, a.y - BED - 0.002)
			var s := (a.z - z0) / dz
			if s <= n:
				_reach(h, floori(s), ceili(s), a, nx, ny)
			var b := tri[q + 1 if q % 3 < 2 else q - 2]   # where this edge crosses a row
			b.y += up
			var t := (b.z - z0) / dz
			for j in range(ceili(minf(s, t)), mini(floori(maxf(s, t)), n) + 1):
				if absf(t - s) > 0.0001:
					_reach(h, maxi(j - 1, 0), mini(j + 1, n), a.lerp(b, clampf((j - s) / (t - s), 0.0, 1.0)), nx, ny)
		if top < HEM - 0.02:
			under.append(p[0])
	for again in 2:   # cloth spans hollows
		var was := h.duplicate(true)
		for i in range(1, n):
			for k in DIRS:
				h[i][k] = maxf(was[i][k], (was[i - 1][k] + was[i + 1][k]) * 0.5)
	for row: PackedFloat32Array in h:
		for k in DIRS:
			row[k] += GAP
	return {"up": up, "press": maxf(press, 0.004) / PILLOW_H, "z0": z0, "dz": dz, "n": n, "h": h, "under": under}

static func _reach(h: Array, from: int, to: int, at: Vector3, nx: PackedFloat32Array, ny: PackedFloat32Array) -> void:
	var y := at.y - LOW
	for i in range(from, to + 1):
		var row: PackedFloat32Array = h[i]
		for k in DIRS:
			var d := at.x * nx[k] + y * ny[k]
			if d > row[k]:
				row[k] = d
		h[i] = row

# The outline at z, `off` further out: from the lower right corner over the top to the lower left one.
static func outline(s: Dictionary, z: float, off := 0.0) -> PackedVector3Array:
	var f := clampf((z - float(s.z0)) / float(s.dz), 0.0, float(s.n))
	var i := mini(int(f), int(s.n) - 1)
	var a: PackedFloat32Array = s.h[i]
	var b: PackedFloat32Array = s.h[i + 1]
	f -= i
	var step := PI / (DIRS - 1)
	var out := PackedVector3Array([Vector3(lerpf(a[0], b[0], f) + off, LOW, z)])
	for k in DIRS - 1:
		var p := lerpf(a[k], b[k], f) + off
		var q := lerpf(a[k + 1], b[k + 1], f) + off
		var along := (q - p * cos(step)) / sin(step)
		var c := cos(step * k)
		var e := sin(step * k)
		out.append(Vector3(c * p - e * along, LOW + e * p + c * along, z))
	out.append(Vector3(-lerpf(a[DIRS - 1], b[DIRS - 1], f) - off, LOW, z))
	return out

# Height of the cloth at x, z.
static func cloth_y(s: Dictionary, x: float, z: float) -> float:
	var o := outline(s, z)
	for k in range(1, o.size() - 2):
		if x <= o[k].x and x >= o[k + 1].x:
			return lerpf(o[k].y, o[k + 1].y, (o[k].x - x) / maxf(o[k].x - o[k + 1].x, 0.0001))
	return LOW

# Shows the blanket drawn up as far as z = hem (child "Drape" of the stretcher).
static func drape(stretcher: Node3D, s: Dictionary, hem := HEM) -> void:
	var node: Node3D = stretcher.get_node_or_null("Drape")
	if node == null:
		node = Node3D.new()
		node.name = "Drape"
		stretcher.add_child(node)
		for tint: Color in [red, sheet, black, yellow]:
			var mi := MeshInstance3D.new()
			mi.material_override = Prop.mat("trim", tint)
			node.add_child(mi)
	node.visible = true
	var z0: float = s.z0
	var turn := maxf(hem - TURN, z0)
	var cloth := Cloth.new()
	_wrap(cloth, s, z0, turn + 0.02, 0.0)
	var white := Cloth.new()
	_wrap(white, s, turn, hem, 0.007)
	var belt := Cloth.new()
	var buckle := Cloth.new()
	for z: float in STRAPS:
		var to := minf(z + STRAP_W, turn)
		if to > z + 0.005:
			_wrap(belt, s, z, to, 0.010)
		if to > z + STRAP_W * 0.5:
			var y := maxf(cloth_y(s, 0.0, z), cloth_y(s, 0.0, z + STRAP_W)) + 0.022
			buckle.block(Vector3(-0.04, y - 0.04, z + 0.01), Vector3(0.04, y, z + STRAP_W - 0.01))
	var all := [cloth, white, belt, buckle]
	for i in all.size():
		(node.get_child(i) as MeshInstance3D).mesh = (all[i] as Cloth).commit()

# A closed tube round everything from z = a to b, a bend at every row.
static func _wrap(c: Cloth, s: Dictionary, a: float, b: float, off: float) -> void:
	var z0: float = s.z0
	var dz: float = s.dz
	var last := outline(s, a, off)
	c.face(last)
	var i := floori((a - z0) / dz + 0.001) + 1
	while true:
		var z := minf(z0 + dz * i, b)
		if z > b - 0.003:
			z = b
		var o := outline(s, z, off)
		for k in o.size():
			var m := (k + 1) % o.size()
			c.face(PackedVector3Array([last[k], o[k], o[m], last[m]]))
		last = o
		i += 1
		if z >= b:
			break
	last.reverse()
	c.face(last)

class Cloth:
	var v := PackedVector3Array()
	var n := PackedVector3Array()

	# Corners in turn, seen from outside clockwise.
	func face(p: PackedVector3Array) -> void:
		var no := (p[2] - p[0]).cross(p[1] - p[0])
		for k in range(2, p.size() - 1):   # (the first corners may coincide)
			no += (p[k + 1] - p[0]).cross(p[k] - p[0])
		no = no.normalized()
		for k in range(1, p.size() - 1):
			v.append_array([p[0], p[k], p[k + 1]])
			n.append_array([no, no, no])

	func block(a: Vector3, b: Vector3) -> void:
		var o := [Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z), a]
		var d := Vector3(0, 0, b.z - a.z)
		face(PackedVector3Array(o))
		for k in 4:
			var m := (k + 1) % 4
			face(PackedVector3Array([o[k], o[k] + d, o[m] + d, o[m]]))
		face(PackedVector3Array([o[3] + d, o[2] + d, o[1] + d, o[0] + d]))

	func commit() -> ArrayMesh:
		var out := ArrayMesh.new()
		if not v.is_empty():
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = n
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return out
