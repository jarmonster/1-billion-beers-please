# Interior finish that turns the bare shell into rooms: floor coverings, skirting boards, window frames + sills +
# curtains, ceiling lamps, tiled ground / attic bathrooms. All visual (no colliders), all derived from the layout.
# Colours come from the colour script in interior/bake.gd (ROOMS). Called once from house_builder.gd: build(h).
extends RefCounted

const Merge = preload("res://scripts/merge.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Bake = preload("res://scripts/interior/bake.gd")
const Tiles = preload("res://scripts/interior/bathroom.gd")

const FRAME := Color(0.62, 0.55, 0.55)   # black-brown window frames (photos middle_bathroom, bar_again)
# floor covering per room (1 cm overlay, like the stone floor in hallways.gd): [texture, tint]
const FLOORS := {
	"0:Bathroom": ["checker", Color.WHITE], "0:Room 1": ["parquet", Color.WHITE],
	"0:Room 2": ["carpet", Color(0.62, 0.72, 0.9)], "1:Room 4": ["carpet", Color(0.8, 0.68, 0.9)], "1:Room 5": ["parquet", Color(1.0, 0.92, 0.85)],
	"1:Room 7": ["carpet", Color(0.6, 0.78, 0.85)], "2:Bathroom": ["checker", Color(0.9, 1.0, 0.85)],
}

static func build(h) -> void:
	h.mats["pane"] = h.unshaded(Color(1.0, 0.66, 0.28, 0.36))
	h.mats["pane_cool"] = h.unshaded(Color(0.6, 0.85, 1.0, 0.3))
	for k: String in ["pane", "pane_cool"]:
		h.mats[k].transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	h.mats["bulb"] = h.unshaded(Color(1.0, 0.88, 0.6))
	h.mats["bulb_cool"] = h.unshaded(Color(0.88, 0.97, 1.0))
	h.mats["bulb_off"] = h.unshaded(Color(0.3, 0.28, 0.25))
	for lvl in L.LEVELS.size():
		if not h.shows(lvl):
			continue
		var rooms: Dictionary = L.LEVELS[lvl].rooms
		for name: String in rooms:
			var key := "%d:%s" % [lvl, name]
			var r: Array = rooms[name]
			if FLOORS.has(key):
				var y := L.base(lvl)
				h._box(Vector3(r[0], y, r[1]), Vector3(r[2], y + 0.01, r[3]), h.tint(FLOORS[key][0], FLOORS[key][1]), false)
			if name == "Balcony":
				continue
			if key != "1:Bathroom" and key != "0:Kitchen":   # tiles: bathroom.gd / kitchen.gd
				_skirting(h, lvl, name, r)
			_lamps(h, lvl, name, r)
		for w: Array in L.LEVELS[lvl].walls:
			for o: Array in w[5]:
				if String(o[2]).ends_with("window"):
					_window(h, lvl, w, o)
		_stair_lamp(h, lvl)
	if h.shows(0):
		_tiled(h, 0, L.room(0, "Bathroom"), 1.5, Color(0.86, 1.0, 0.98), Color(0.16, 0.42, 0.45))
	if h.shows(2):
		_tiled(h, 2, L.room(2, "Bathroom"), 1.3, Color(0.93, 1.0, 0.82), Color(0.3, 0.42, 0.16))

# Half-height tiles with a coloured border strip.
static func _tiled(h, lvl: int, r: Array, top: float, tile: Color, border: Color) -> void:
	if r.is_empty():
		return
	var y := L.base(lvl)
	for side in 4:
		Tiles.side(h, lvl, r, side, y, y + top, h.tint("tile_white", tile), 0.01)
		Tiles.side(h, lvl, r, side, y + top - 0.005, y + top + 0.05, h.tint("trim", border), 0.016)

# Boards along every closed stretch of the room's edges (walls and solid blocks), open at the doors.
static func _skirting(h, lvl: int, name: String, r: Array) -> void:
	var y := L.base(lvl)
	var col: Color = Bake.look(lvl, name)[4]
	var mat: String = h.tint("trim", col)
	var living: bool = lvl == 2 and name == "Living room"
	for side in 4:   # 0 west, 1 east, 2 north, 3 south
		if living and side == 1:
			continue   # sealed off behind the slope lining
		var vert := side < 2
		var c: float = [r[0], r[2], r[1], r[3]][side]
		var inward := 1.0 if side == 0 or side == 2 else -1.0
		var lo: float = r[1] if vert else r[0]
		var hi: float = r[3] if vert else r[2]
		var cover := []   # [from, to, face offset]
		var gaps := []
		for w: Array in L.LEVELS[lvl].walls:
			var fa: float = w[0] if vert else w[1]
			var fb: float = w[2] if vert else w[3]
			if absf(fa - c) > 0.001 or absf(fb - c) > 0.001 or w.size() > 6:
				continue
			var s0: float = w[1] if vert else w[0]
			var s1: float = w[3] if vert else w[2]
			cover.append([s0, s1, 0.125 if w[4] == "stucco" else 0.06])
			for o: Array in w[5]:
				if String(o[2]).ends_with("door"):
					gaps.append([s0 + float(o[0]) - float(o[1]) * 0.5 - 0.05, s0 + float(o[0]) + float(o[1]) * 0.5 + 0.05])
		for s: Array in L.LEVELS[lvl].solids:
			if absf(float(s[0 if vert else 1]) - c) < 0.001 or absf(float(s[2 if vert else 3]) - c) < 0.001:
				cover.append([s[1] if vert else s[0], s[3] if vert else s[2], 0.0])
		if lvl == 2 and not vert:   # gable walls are no layout walls
			cover.append([lo, hi, 0.1])
		var cuts := [lo, hi]
		for iv: Array in cover + gaps:
			for k in 2:
				if iv[k] > lo + 0.01 and iv[k] < hi - 0.01:
					cuts.append(iv[k])
		cuts.sort()
		for i in cuts.size() - 1:
			var m: float = (cuts[i] + cuts[i + 1]) * 0.5
			var off := -1.0
			for iv: Array in cover:
				if m > iv[0] and m < iv[1]:
					off = maxf(off, iv[2])
			for g: Array in gaps:
				if m > g[0] and m < g[1]:
					off = -1.0
			if off < 0.0 or cuts[i + 1] - cuts[i] < 0.02:
				continue
			var f := c + inward * off
			var a := Vector3(f - inward * 0.02, y - 0.01, cuts[i]) if vert else Vector3(cuts[i], y - 0.01, f - inward * 0.02)
			var b := Vector3(f + inward * 0.018, y + 0.09, cuts[i + 1]) if vert else Vector3(cuts[i + 1], y + 0.09, f + inward * 0.018)
			h._box(a.min(b), a.max(b), mat, false)

# Box along a wall: t0..t1 along it (from the wall's start), n0..n1 across it (from its centreline, world axis), y0..y1.
static func wbox(h, w: Array, t0: float, t1: float, n0: float, n1: float, y0: float, y1: float, mat: String) -> void:
	var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
	var a := Vector3(w[0] + t0, y0, w[1] + minf(n0, n1)) if ax else Vector3(w[0] + minf(n0, n1), y0, w[1] + t0)
	var b := Vector3(w[0] + t1, y1, w[1] + maxf(n0, n1)) if ax else Vector3(w[0] + maxf(n0, n1), y1, w[1] + t1)
	h._box(a, b, mat, false)

# +1 / -1: the side of wall w (world axis) that is indoors at opening o; key of the room there in [1].
static func inside_of(lvl: int, w: Array, o: Array) -> Array:
	var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
	var c := Vector3(w[0] + (float(o[0]) if ax else 0.0), L.base(lvl) + 0.5, w[1] + (0.0 if ax else float(o[0])))
	var n := Vector3(0, 0, 0.7) if ax else Vector3(0.7, 0, 0)
	var k := Rooms.room_at(c + n)
	if k != "" and not Rooms.is_balcony(k):
		return [1.0, k]
	return [-1.0, Rooms.room_at(c - n)]

static func _window(h, lvl: int, w: Array, o: Array) -> void:
	var r: Array = L.OPEN[o[2]]
	var y := L.base(lvl)
	var y0: float = y + r[0]
	var y1: float = y + r[1]
	var t0: float = o[0] - o[1] * 0.5
	var t1: float = o[0] + o[1] * 0.5
	var ins := inside_of(lvl, w, o)
	var s: float = ins[0]
	var fr: String = h.tint("door", FRAME)
	# frame inside the reveal (its outer edges buried in the wall), wide windows get a centre post
	wbox(h, w, t0 - 0.02, t0 + 0.06, -0.065, 0.065, y0 - 0.02, y1 + 0.02, fr)
	wbox(h, w, t1 - 0.06, t1 + 0.02, -0.065, 0.065, y0 - 0.02, y1 + 0.02, fr)
	wbox(h, w, t0, t1, -0.06, 0.06, y1 - 0.06, y1 + 0.02, fr)
	wbox(h, w, t0, t1, -0.06, 0.06, y0 - 0.02, y0 + 0.06, fr)
	var win: Node3D = null   # the openable window here (window.gd), which carries its own centre strip, glow and curtains
	for c: Node in h.get_children():
		if c.is_in_group("windows") and c.id == [lvl, w, o]:
			win = c
	if t1 - t0 > 1.4 and win == null:
		wbox(h, w, o[0] - 0.045, o[0] + 0.045, -0.055, 0.055, y0, y1, fr)
	wbox(h, w, t0 - 0.08, t1 + 0.08, -s * 0.03, -s * 0.2, y0 - 0.05, y0 + 0.012, h.tint("concrete", Color(1.1, 1.08, 1.0)))   # outer sill
	# warm light in the pane, seen only from outside
	var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
	var qm := QuadMesh.new()
	qm.size = Vector2(t1 - t0, y1 - y0)
	var out := (Vector3(0, 0, -s) if ax else Vector3(-s, 0, 0))
	var pane := "pane_cool" if Rooms.is_bathroom(ins[1]) and lvl != 1 else "pane"
	var xf := Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)),
		Vector3(w[0] + (float(o[0]) if ax else 0.0), (y0 + y1) * 0.5, w[1] + (0.0 if ax else float(o[0]))) + out * 0.045)
	if win != null:
		win.add_glow(qm, h.mats[pane], xf)
	else:
		h.add_mesh(qm.get_mesh_arrays(), pane, xf)
	if ins[1] != "1:Bathroom":
		wbox(h, w, t0 - 0.05, t1 + 0.05, s * 0.03, s * 0.24, y0 - 0.035, y0 + 0.015, h.tint("trim", Color(1.05, 1.03, 1.0)))    # inner sill
	if Rooms.is_bathroom(ins[1]) or ins[1] == "0:Kitchen":
		return
	# curtains drawn aside, on a rod
	var cloth: String = h.tint("curtain", Bake.ROOMS.get(ins[1], Bake.DEFAULT)[5])
	var shut := 0.62 if Rooms.is_locked(ins[1]) else 0.34   # locked rooms: half drawn
	if win != null:
		win.add_curtains(h.mats[cloth], shut)
	for e: Array in ([] if win != null else [[t0 - 0.16, t0 - 0.16 + shut], [t1 + 0.16 - shut, t1 + 0.16]]):
		wbox(h, w, e[0], e[1], s * 0.15, s * 0.215, y0 - 0.12, y1 + 0.13, cloth)
	wbox(h, w, t0 - 0.28, t1 + 0.28, s * 0.165, s * 0.2, y1 + 0.11, y1 + 0.145, "door")

# ---------- lamps ----------

static func _lamps(h, lvl: int, name: String, r: Array) -> void:
	if lvl == 2 and name == "Living room" or lvl == 1 and name == "Hallway":
		return   # party_room.gd / the spot bar
	var lk: Array = Bake.look(lvl, name)
	var flush := name in ["Hallway", "Entrance", "Bathroom", "Kitchen"] and lvl < 2
	for p: Array in Bake.lamps(lvl, name, r):
		var x: float = p[0]
		var z: float = p[1]
		var cool: bool = lk[1] == Bake.COOL
		if flush:
			var yc := L.base(lvl) + L.wall_h(lvl)
			_cyl(h, Vector3(x, yc - 0.05, z), 0.2, 0.2, 0.08, h.tint("metal", Color(3.5, 2.6, 1.4)), 10)
			_glow(h, lvl, name, Vector3(x, yc - 0.12, z), 0.1, 0.18, 0.12, cool, 1.1)
		else:
			var yl := L.base(lvl) + (L.wall_h(lvl) - 0.62 if lvl < 2 else 2.55)
			var yt: float = L.base(lvl) + L.wall_h(lvl) + 0.02 if lvl < 2 else h._roof_y(x) - 0.1
			h._box(Vector3(x - 0.012, yl, z - 0.012), Vector3(x + 0.012, yt, z + 0.012), "dark", false)
			var shade: Color = lk[5]
			_cyl(h, Vector3(x, yl + 0.02, z), 0.24, 0.09, 0.22, h.tint("curtain", shade.lightened(0.25)), 10)
			_glow(h, lvl, name, Vector3(x, yl - 0.09, z), 0.075, 0.075, 0.11, cool, 1.2)

# Brass wall lamp over the stair landing.
static func _stair_lamp(h, lvl: int) -> void:
	if lvl == 2:
		return
	var p := Bake.stair_lamp(lvl)
	h._box(Vector3(p.x - 0.2, p.y - 0.1, p.z - 0.05), Vector3(p.x + 0.02, p.y + 0.06, p.z + 0.05), h.tint("metal", Color(4.5, 3.2, 1.5)), false)
	_glow(h, lvl, "stairs", p + Vector3(0.09, 0, 0), 0.06, 0.12, 0.16, false, 1.0)

# Glowing glass (own node, so a wall switch can turn it off: props/switch.gd) with a halo sprite.
static func _glow(h, lvl: int, name: String, at: Vector3, r0: float, r1: float, height: float, cool: bool, halo: float) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = height
	cm.radial_segments = 8
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = at + Vector3(0, height * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var on: Material = h.mats["bulb_cool" if cool else "bulb"]
	var off := lvl == 2 and name == "Room 8"   # starts off, like its light (lights.gd)
	mi.material_override = h.mats["bulb_off"] if off else on
	mi.set_meta("on_mat", on)
	mi.set_meta("off_mat", h.mats["bulb_off"])
	mi.set_meta("is_on", not off)
	mi.add_to_group("lights_%d_%s" % [lvl, name])
	h.add_child(mi)
	if not off:
		h.halo(at, halo, Color(0.5, 0.6, 0.65) if cool else Color(0.7, 0.45, 0.2), mi)

static func _cyl(h, foot: Vector3, r0: float, r1: float, height: float, mat: String, sides := 8) -> void:
	var cm := CylinderMesh.new()
	cm.bottom_radius = r0
	cm.top_radius = r1
	cm.height = height
	cm.radial_segments = sides
	cm.rings = 1
	h.add_mesh(Merge.of(cm), mat, Transform3D(Basis(), foot + Vector3(0, height * 0.5, 0)), false)
