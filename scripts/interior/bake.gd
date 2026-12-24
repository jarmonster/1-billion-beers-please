# The house's baked light and wall colours, PS1 style: per floor one plan-view tile (CELL m per texel, floors side by
# side) that psx.gdshader samples by world position (uniforms `bake`, `paint`; materials with `baked` = 1).
#   bake.rgb  indoors: room light (replaces the blue outdoor ambient): lamp pools shadowed by the walls, light falling
#             through open doorways, dark corners. Outdoors: light spilling from windows, lanterns (added).
#   bake.a    1 indoors, 0 outdoors and in the living room (interior/party_room.gd owns the light there)
#   paint.rgb wall colour of the room, paint.a 0 = with a dark oil-paint dado below 1.1 m
# This is also the colour script of the house: ROOMS below. lights.gd and trim.gd place lamps from lamps().
extends RefCounted

const Pace = preload("res://scripts/pace.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")

const CELL := 0.25
const SCALE := 1.6      # brightest storable light (see the shader)
const WARM := Color(1.0, 0.82, 0.58)
const PALE := Color(1.0, 0.9, 0.75)
const COOL := Color(0.86, 0.95, 1.0)

# "level:room" -> [wall paint, lamp colour, lamp strength, dado, skirting tint, curtain colour]
const ROOMS := {
	"0:Hallway": [Color(1.02, 1.0, 0.96), PALE, 0.78, false, Color(0.75, 0.66, 0.54), Color(0.7, 0.5, 0.3)],
	"0:Entrance": [Color(1.0, 0.9, 0.7), WARM, 0.85, true, Color(0.36, 0.23, 0.15), Color(0.7, 0.5, 0.3)],
	"0:Bathroom": [Color(0.7, 0.92, 0.88), COOL, 0.75, false, Color(0.8, 0.85, 0.85), Color(0.55, 0.8, 0.8)],
	"0:Kitchen": [Color(1.0, 0.95, 0.83), WARM, 0.8, false, Color(0.9, 0.85, 0.75), Color(0.95, 0.6, 0.25)],
	"0:Room 1": [Color(0.72, 0.84, 0.62), WARM, 0.65, false, Color(0.95, 0.92, 0.85), Color(0.35, 0.5, 0.3)],
	"0:Room 2": [Color(0.62, 0.76, 0.92), WARM, 0.65, false, Color(0.95, 0.92, 0.85), Color(0.3, 0.42, 0.68)],
	"0:Room 3": [Color(1.0, 0.74, 0.54), WARM, 0.7, false, Color(0.5, 0.33, 0.22), Color(0.72, 0.28, 0.18)],
	"1:Hallway": [Color(1.03, 1.02, 1.0), PALE, 0.78, false, Color(0.75, 0.66, 0.54), Color(0.7, 0.5, 0.3)],
	"1:Bathroom": [Color(1.0, 1.0, 1.0), WARM, 0.8, false, Color.BLACK, Color(0.7, 0.4, 0.15)],
	"1:Room 4": [Color(0.8, 0.7, 0.94), WARM, 0.65, false, Color(0.95, 0.92, 0.85), Color(0.42, 0.26, 0.6)],
	"1:Room 5": [Color(0.56, 0.8, 0.74), Color(1.0, 0.58, 0.4), 0.45, false, Color(0.36, 0.23, 0.15), Color(0.82, 0.36, 0.12)],
	"1:Room 6": [Color(0.96, 0.68, 0.64), WARM, 0.65, false, Color(0.95, 0.92, 0.85), Color(0.7, 0.2, 0.28)],
	"1:Room 7": [Color(0.7, 0.86, 0.95), WARM, 0.65, false, Color(0.95, 0.92, 0.85), Color(0.2, 0.48, 0.62)],
	"2:Bathroom": [Color(0.86, 0.94, 0.72), COOL, 0.8, false, Color(0.8, 0.85, 0.85), Color(0.5, 0.7, 0.4)],
	"2:Room 8": [Color(0.72, 0.68, 0.94), Color(0.42, 0.5, 0.9), 0.32, false, Color(0.36, 0.23, 0.15), Color(0.3, 0.22, 0.5)],
	"2:Living room": [Color(1.0, 1.0, 1.0), WARM, 0.0, false, Color(0.4, 0.24, 0.13), Color(0.5, 0.1, 0.25)],
	"stairs": [Color(1.0, 0.93, 0.8), WARM, 0.75, false, Color(0.36, 0.23, 0.15), Color(0.7, 0.5, 0.3)],
}
const DEFAULT := [Color(1.0, 0.95, 0.88), Color(1.0, 0.74, 0.44), 0.7, false, Color(0.75, 0.66, 0.54), Color(0.6, 0.45, 0.3)]

static func look(lvl: int, name: String) -> Array:
	return ROOMS.get("%d:%s" % [lvl, name], DEFAULT)

# Ceiling lamp spots [x, z] of a room rect: one in the middle, two in a long room (the 1st-floor hallway keeps its one
# spot bar, photo middle_hallway.heic).
static func lamps(lvl: int, name: String, r: Array) -> Array:
	var w: float = r[2] - r[0]
	var d: float = r[3] - r[1]
	var cx: float = (r[0] + r[2]) * 0.5
	var cz: float = (r[1] + r[3]) * 0.5
	if maxf(w, d) > 1.9 * minf(w, d) and maxf(w, d) > 6.0 and not (lvl == 1 and name == "Hallway"):
		return [[cx - w * 0.27, cz], [cx + w * 0.27, cz]] if w > d else [[cx, cz - d * 0.27], [cx, cz + d * 0.27]]
	return [[cx, cz]]

# Wall lamp of the stairwell on level i: on the west wall over the landing.
static func stair_lamp(i: int) -> Vector3:
	var sw: Array = L.STAIRWELL
	return Vector3(float(sw[0]) + 0.13, L.base(i) + L.HEIGHTS[i] * 0.5 + 1.75, (float(sw[1]) + float(sw[3])) * 0.5 + 0.9)

# Outdoor lights of the house itself: [x, z, radius, strength] (trim/facade put a lantern there).
static func lanterns() -> Array:
	return [[L.X0 - 1.0, 10.9, 4.5, 0.9]]

static var _state := {}      # "level:room" -> switched on (only rooms whose switch was used)
static var _imgs: Array = []
static var _frame := []

# A wall switch was used (props/switch.gd): rebakes that floor.
static func switch_room(h, lvl: int, name: String, on: bool) -> void:
	if h == null or h.bake_tex == null or _imgs.is_empty():
		return
	_state["%d:%s" % [lvl, name]] = on
	_level(_imgs[0], _imgs[1], lvl, _frame[0], _frame[1], _frame[2], _frame[3])
	h.bake_tex.update(_imgs[0])

# Builds both textures and hands them to every baked material (`h.mats`).
static func apply(h) -> void:
	var x0: float = L.X0 - 11.0
	var z0: float = L.N - 14.5
	var nx := ceili((L.W + 4.0 - x0) / CELL)
	var nz := ceili((L.D + 7.0 - z0) / CELL)
	var img := Image.create(nx * 3, nz, false, Image.FORMAT_RGBA8)
	var pimg := Image.create(nx * 3, nz, false, Image.FORMAT_RGBA8)
	pimg.fill(Color.WHITE)
	_state.clear()
	_imgs = [img, pimg]
	_frame = [x0, z0, nx, nz]
	for lvl in mini(3, L.LEVELS.size()):
		if h.shows(lvl):
			_level(img, pimg, lvl, x0, z0, nx, nz)
			if Pace.due(): await Pace.rest(h)
	h.bake_tex = ImageTexture.create_from_image(img)
	h.paint_tex = ImageTexture.create_from_image(pimg)
	h.bake_rect = Vector4(x0, z0, nx * CELL, nz * CELL)
	for k: String in h.mats:
		h.light_up(h.mats[k])

static func _level(img: Image, pimg: Image, lvl: int, x0: float, z0: float, nx: int, nz: int) -> void:
	var lv: Dictionary = L.LEVELS[lvl]
	# occupancy: 1 = wall. Door openings stay open unless the room is locked, windows count as wall.
	var occ := PackedByteArray()
	occ.resize(nx * nz)
	for s: Array in lv.solids:
		_fill(occ, nx, nz, (s[0] - x0) / CELL, (s[1] - z0) / CELL, (s[2] - x0) / CELL, (s[3] - z0) / CELL, 1)
	var open_doors := []
	for w: Array in lv.walls:
		var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
		if w.size() > 6 and float(w[6]) < 2.0:
			continue
		_fill(occ, nx, nz, (w[0] - 0.06 - x0) / CELL, (w[1] - 0.06 - z0) / CELL, (w[2] + 0.06 - x0) / CELL, (w[3] + 0.06 - z0) / CELL, 1)
		for o: Array in w[5]:
			if not String(o[2]).ends_with("door"):
				continue
			var t: float = o[0]
			var c := Vector3(w[0] + (t if ax else 0.0), L.base(lvl) + 0.5, w[1] + (0.0 if ax else t))
			var n := Vector3(0, 0, 0.6) if ax else Vector3(0.6, 0, 0)
			if not (Rooms.is_locked(Rooms.room_at(c + n)) or Rooms.is_locked(Rooms.room_at(c - n))):
				open_doors.append([c.x, c.z, ax, float(o[1]) * 0.5])
	for d: Array in open_doors:
		var hw: float = d[3] - 0.08
		var ex: float = hw if d[2] else 0.3
		var ez: float = 0.3 if d[2] else hw
		_fill(occ, nx, nz, (d[0] - ex - x0) / CELL, (d[1] - ez - z0) / CELL, (d[0] + ex - x0) / CELL, (d[1] + ez - z0) / CELL, 0)
	# distance to the nearest wall (chamfer, in cells) for the corner darkening
	var dist := PackedFloat32Array()
	dist.resize(nx * nz)
	for i in nx * nz:
		dist[i] = 0.0 if occ[i] == 1 else 99.0
	for z in range(1, nz - 1):
		for x in range(1, nx - 1):
			var i := z * nx + x
			dist[i] = minf(dist[i], minf(minf(dist[i - 1], dist[i - nx]) + 1.0, minf(dist[i - nx - 1], dist[i - nx + 1]) + 1.41))
	for z in range(nz - 2, 0, -1):
		for x in range(nx - 2, 0, -1):
			var i := z * nx + x
			dist[i] = minf(dist[i], minf(minf(dist[i + 1], dist[i + nx]) + 1.0, minf(dist[i + nx + 1], dist[i + nx - 1]) + 1.41))
	# areas: every room, plus the stairwell
	var areas := {}
	for name: String in lv.rooms:
		if name != "Balcony":
			areas[name] = [lv.rooms[name], look(lvl, name)]
	var sw_rect: Array = L.STAIRWELL.duplicate()   # with the landing up to the next room (attic)
	var mz: float = (sw_rect[1] + sw_rect[3]) * 0.5
	var next := INF
	for r: Array in lv.rooms.values():
		if r[0] >= sw_rect[2] - 0.1 and mz > r[1] and mz < r[3]:
			next = minf(next, r[0])
	if next < INF:
		sw_rect[2] = maxf(sw_rect[2], next)
	areas["stairs"] = [sw_rect, ROOMS.stairs]
	var light := PackedColorArray()
	light.resize(nx * nz)
	light.fill(Color(0, 0, 0, 0))
	for s: Array in lv.solids:   # indoors too, so ceiling edges next to them do not pick up the outdoor blue
		for z in range(maxi(0, roundi((s[1] - z0) / CELL)), mini(nz, roundi((s[3] - z0) / CELL))):
			for x in range(maxi(0, roundi((s[0] - x0) / CELL)), mini(nx, roundi((s[2] - x0) / CELL))):
				light[z * nx + x] = Color(0, 0, 0, 1)
	for name: String in areas:
		var r: Array = areas[name][0]
		var lk: Array = (areas[name][1] as Array).duplicate()
		var sw: Variant = _state.get("%d:%s" % [lvl, name])
		if sw == false:
			lk[2] = 0.05
		elif sw == true and lvl == 2 and name == "Room 8":   # Room 8 starts dark (lights.gd)
			lk[1] = WARM
			lk[2] = 0.7
		var party: bool = lvl == 2 and name == "Living room"
		var amb: Color = (lk[1] as Color).lerp(Color(0.6, 0.66, 0.85), 0.6) * (0.36 * float(lk[2]) + 0.05)
		for z in range(maxi(0, roundi((r[1] - z0) / CELL)), mini(nz, roundi((r[3] - z0) / CELL))):
			for x in range(maxi(0, roundi((r[0] - x0) / CELL)), mini(nx, roundi((r[2] - x0) / CELL))):
				light[z * nx + x] = Color(0, 0, 0, 0) if party else Color(amb.r, amb.g, amb.b, 1.0)
				var pc: Color = lk[0]
				pimg.set_pixel(lvl * nx + x, z, Color(pc.r, pc.g, pc.b, 0.0 if lk[3] else 1.0))
		if party:
			continue
		if lvl == 2 and name == "stairs":   # no lamp up here: glow from below only
			continue
		var spots := [[stair_lamp(lvl).x + 0.3, stair_lamp(lvl).z]] if name == "stairs" else lamps(lvl, name, r)
		var reach := clampf(maxf(r[2] - r[0], r[3] - r[1]) * 0.8, 3.4, 6.5)
		for s: Array in spots:
			_lamp(light, occ, nx, nz, (s[0] - x0) / CELL, (s[1] - z0) / CELL, reach / CELL, lk[1], float(lk[2]) / sqrt(spots.size()), true)
	if lvl == 0:
		for g: Array in lanterns():
			_lamp(light, occ, nx, nz, (g[0] - x0) / CELL, (g[1] - z0) / CELL, g[2] / CELL, WARM, g[3] * 0.6, false)
	_spill(light, lv, lvl, x0, z0, nx, nz)
	# write: corners darkened, wall cells take their brightest neighbour so nothing bleeds black
	for z in range(1, nz - 1):
		for x in range(1, nx - 1):
			var i := z * nx + x
			var c := light[i]
			if occ[i] == 1:
				var best := c
				for k: int in [i - 1, i + 1, i - nx, i + nx]:
					if occ[k] == 0 and light[k].get_luminance() > best.get_luminance():
						best = Color(light[k].r, light[k].g, light[k].b, c.a)
				c = Color(best.r * 0.62, best.g * 0.62, best.b * 0.62, c.a)
			elif c.a > 0.5:
				var ao := 1.0 - 0.4 * exp(-(dist[i] - 1.0) * CELL * 2.2)
				c = Color(c.r * ao, c.g * ao, c.b * ao, c.a)
			if c.r > 0.0 or c.a > 0.0 or not _state.is_empty():
				img.set_pixel(lvl * nx + x, z, Color(sqrt(minf(c.r / SCALE, 1.0)), sqrt(minf(c.g / SCALE, 1.0)), sqrt(minf(c.b / SCALE, 1.0)), c.a))

static func _fill(occ: PackedByteArray, nx: int, nz: int, xa: float, za: float, xb: float, zb: float, v: int) -> void:
	for z in range(maxi(0, floori(za + 0.02)), mini(nz, maxi(ceili(zb - 0.02), floori(za + 0.02) + 1))):
		for x in range(maxi(0, floori(xa + 0.02)), mini(nx, maxi(ceili(xb - 0.02), floori(xa + 0.02) + 1))):
			occ[z * nx + x] = v

# Adds one lamp: soft pool, blocked by wall cells between it and the texel. indoor: lights only indoor texels.
static func _lamp(light: PackedColorArray, occ: PackedByteArray, nx: int, nz: int, lx: float, lz: float, reach: float, c: Color, e: float, indoor: bool) -> void:
	for z in range(maxi(1, int(lz - reach)), mini(nz - 1, int(lz + reach) + 1)):
		for x in range(maxi(1, int(lx - reach)), mini(nx - 1, int(lx + reach) + 1)):
			var i := z * nx + x
			if occ[i] == 1 or (light[i].a > 0.5) != indoor:
				continue
			var dx := x + 0.5 - lx
			var dz := z + 0.5 - lz
			var d := sqrt(dx * dx + dz * dz)
			if d >= reach:
				continue
			var n := int(d * 1.4)
			var hit := false
			for k in range(1, n):
				var t := float(k) / n
				if occ[int(lz + dz * t) * nx + int(lx + dx * t)] == 1:
					hit = true
					break
			if hit:
				continue
			var k2 := 1.0 - d / reach
			k2 = k2 * k2 * (0.75 + 0.75 * k2) * e
			var o := light[i]
			light[i] = Color(o.r + c.r * k2, o.g + c.g * k2, o.b + c.b * k2, o.a)

# Light from the windows and glass doors on the ground outside (upper floors: on the balcony next to them only).
static func _spill(light: PackedColorArray, lv: Dictionary, lvl: int, x0: float, z0: float, nx: int, nz: int) -> void:
	for w: Array in lv.walls:
		if w[4] != "stucco":
			continue
		var ax: bool = absf(float(w[3]) - float(w[1])) < 0.001
		for o: Array in w[5]:
			if o[2] == "door":
				continue
			var cx: float = w[0] + (o[0] if ax else 0.0)
			var cz: float = w[1] + (0.0 if ax else o[0])
			var nrm := Vector2(0, 1) if ax else Vector2(1, 0)
			var c := Vector2(cx, cz)
			var ra := Rooms.room_at(Vector3(cx + nrm.x * 0.7, L.base(lvl) + 0.5, cz + nrm.y * 0.7))
			if not (ra == "" or Rooms.is_balcony(ra)):
				nrm = -nrm
			var inner := Rooms.room_at(Vector3(cx - nrm.x * 0.7, L.base(lvl) + 0.5, cz - nrm.y * 0.7))
			var lk: Array = ROOMS.get(inner, DEFAULT)
			var tan_ := Vector2(nrm.y, nrm.x)
			var hw: float = o[1] * 0.5
			var reach := 4.2
			var e: float = float(lk[2]) * (0.5 if Rooms.is_locked(inner) else 0.75)
			for z in range(maxi(1, int((cz - 5.0 - z0) / CELL)), mini(nz - 1, int((cz + 5.0 - z0) / CELL))):
				for x in range(maxi(1, int((cx - 5.0 - x0) / CELL)), mini(nx - 1, int((cx + 5.0 - x0) / CELL))):
					var i := z * nx + x
					if light[i].a > 0.5:
						continue
					var p := Vector2(x0 + (x + 0.5) * CELL, z0 + (z + 0.5) * CELL) - c
					var dn := p.dot(nrm)
					if dn < 0.1 or dn > reach:
						continue
					var side := absf(p.dot(tan_)) - hw - dn * 0.35
					var k := clampf(1.0 - side / 0.5, 0.0, 1.0) * (1.0 - dn / reach) * e
					if k > 0.0:
						var q := light[i]
						var lc: Color = lk[1]
						light[i] = Color(q.r + lc.r * k, q.g + lc.g * k, q.b + lc.b * k, q.a)
