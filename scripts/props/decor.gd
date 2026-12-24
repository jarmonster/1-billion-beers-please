# Catalogue category "decor": wall clutter of a student house around 2003 (see catalog.gd for the module contract).
# Flat pictures are painted here as small RGB555 images (art) and shown once per panel through psx.gdshader `decal`.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const T = preload("res://scripts/psx_textures.gd")

const ITEMS := {
	"painting_hills": {"name": "Painting: hills", "size": Vector3(1.0, 1.3, 0.04), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.0},
	"poster_gig": {"name": "Poster: gig", "size": Vector3(0.6, 0.85, 0.012), "colorable": true, "color": Color(0.95, 0.3, 0.2), "solid": false, "wall": true, "wall_y": 1.35},
	"poster_beer": {"name": "Poster: beer", "size": Vector3(0.6, 0.85, 0.012), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.35},
	"poster_car": {"name": "Poster: sports car", "size": Vector3(0.9, 0.6, 0.012), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.5},
	"calendar": {"name": "Calendar", "size": Vector3(0.32, 0.5, 0.015), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.45},
	"wall_clock": {"name": "Wall clock", "size": Vector3(0.36, 0.36, 0.05), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 2.0},
	"road_sign": {"name": "\"Borrowed\" road sign", "size": Vector3(0.6, 0.6, 0.03), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.6},
	"coat_rack": {"name": "Coat rack", "size": Vector3(1.1, 1.1, 0.2), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 0.75},
	"photo_wall": {"name": "Photo wall", "size": Vector3(1.0, 0.7, 0.02), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.3},
	"pennants": {"name": "Pennant string", "size": Vector3(2.4, 0.35, 0.03), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 2.2},
	"wall_shelf": {"name": "Wall shelf", "size": Vector3(1.0, 0.36, 0.2), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.95},
	"fuse_box": {"name": "Fuse box", "size": Vector3(0.4, 0.55, 0.1), "colorable": false, "color": Color.WHITE, "solid": false, "wall": true, "wall_y": 1.4},
}

static var _art := {}
static var _mats := {}

static func build(type: String, p: Prop) -> void:
	var w := p.size.x
	var h := p.size.y
	var d := p.size.z
	match type:
		"painting_hills":
			frame(p, w, h, d, 0.03, "door", Color(1.4, 1.1, 0.9))
			panel(p, "hills", Vector3(0, h * 0.5, d * 0.7), Vector2(w - 0.05, h - 0.05))
		"poster_gig", "poster_beer", "poster_car":
			panel(p, type.trim_prefix("poster_"), Vector3(0, h * 0.5, d * 0.5), Vector2(w, h), p.color if type == "poster_gig" else Color.WHITE)
			for s: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(1, 1)]:   # tape
				p.box(Vector3(s.x * (w * 0.5 - 0.03) - 0.03, s.y * h - 0.012, d), Vector3(s.x * (w * 0.5 - 0.03) + 0.03, s.y * h + 0.014, d + 0.004), "frosted", Color(1.1, 1.0, 0.7), false)
		"calendar":
			panel(p, "calendar", Vector3(0, h * 0.5, d * 0.5), Vector2(w, h))
			p.box(Vector3(-0.01, h - 0.005, 0), Vector3(0.01, h + 0.03, 0.02), "metal", Color(3, 3, 3), false)
		"wall_clock":
			_disc(p, Vector3(0, h * 0.5, d * 0.4), w * 0.5, d * 0.8, "door", Color(0.8, 0.8, 0.8))
			_disc(p, Vector3(0, h * 0.5, d * 0.65), w * 0.43, d * 0.7, "trim", Color(1.08, 1.06, 1.0))
			panel(p, "clock", Vector3(0, h * 0.5, d * 1.15), Vector2(w * 0.6, h * 0.6))
		"road_sign":
			_disc(p, Vector3(0, h * 0.5, d * 0.5), w * 0.5, d, "trim", Color(1.0, 0.12, 0.1), 12)
			_disc(p, Vector3(0, h * 0.5, d * 0.62), w * 0.38, d, "trim", Color(1.1, 1.1, 1.1), 12)
			panel(p, "limit", Vector3(0, h * 0.5, d * 1.1), Vector2(w * 0.5, h * 0.36))
		"coat_rack":
			p.box(Vector3(-w * 0.5, h - 0.14, 0), Vector3(w * 0.5, h - 0.02, 0.03), "oak", Color(0.9, 0.8, 0.7), false)
			var coats: Array[Color] = [Color(0.14, 0.19, 0.32), Color(0.42, 0.09, 0.07), Color(0.24, 0.27, 0.12)]
			for i in 5:
				var x := -w * 0.4 + i * w * 0.2
				p.box(Vector3(x - 0.012, h - 0.1, 0.02), Vector3(x + 0.012, h - 0.07, 0.1), "metal", Color(5, 4, 2.2), false)
				if i % 2 == 0:
					var c := coats[i / 2]
					var len := 0.75 + 0.12 * (i % 3)
					var pts := [[0.05, 0.0], [0.17, -0.1], [0.2, -len], [-0.2, -len], [-0.17, -0.1], [-0.05, 0.0]]
					_coat(p, Vector3(x, h - 0.07, 0.03), pts, c)
		"photo_wall":
			var k := 0
			for row in 3:
				for col in 5:
					var at := Vector3(-w * 0.5 + 0.1 + col * (w - 0.2) / 4.0, 0.1 + row * (h - 0.2) / 2.0, 0.006 + (k % 3) * 0.002)
					var tilt := (float((k * 37) % 17) - 8.0) * 0.8
					panel(p, "photo%d" % (k % 4), at, Vector2(0.17, 0.14) if k % 4 != 2 else Vector2(0.13, 0.17), Color.WHITE, tilt)
					k += 1
		"pennants":
			var cols: Array[Color] = [Color(0.85, 0.2, 0.15), Color(0.95, 0.75, 0.2), Color(0.2, 0.45, 0.75), Color(0.25, 0.6, 0.3), Color(0.9, 0.9, 0.85)]
			var n := int(w / 0.24)
			var tris: Array[PackedVector3Array] = []
			for c in cols:
				tris.append(PackedVector3Array())
			for i in n:
				var x0 := -w * 0.5 + i * w / n
				var x1 := x0 + w / n * 0.94
				var y0 := h - 0.02 - _sag(x0 / w, h)
				var y1 := h - 0.02 - _sag(x1 / w, h)
				p.box(Vector3(x0, minf(y0, y1) - 0.006, 0.004), Vector3(x0 + w / n, maxf(y0, y1) + 0.006, 0.012), "trim", Color.WHITE, false)
				tris[i % 5].append_array([Vector3(x0, y0, 0.016), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - 0.2, 0.024), Vector3(x1, y1, 0.016)])
			for i in 5:
				if tris[i].size() > 0:
					var back := PackedVector3Array()   # both windings, as two meshes (shared normals would cancel out)
					for t in range(0, tris[i].size(), 3):
						back.append_array([tris[i][t], tris[i][t + 2], tris[i][t + 1]])
					p.tris(tris[i], "trim", cols[i])
					p.tris(back, "trim", cols[i])
		"wall_shelf":
			p.box(Vector3(-w * 0.5, 0.05, 0), Vector3(w * 0.5, 0.08, d), "oak", Color(0.8, 0.7, 0.6), false)
			for s: float in [-0.35, 0.35]:
				p.box(Vector3(s * w - 0.012, -0.05, 0), Vector3(s * w + 0.012, 0.06, d * 0.75), "metal", Color.WHITE, false)
			var x := -w * 0.5 + 0.04
			var bc: Array[Color] = [Color(0.6, 0.15, 0.12), Color(0.15, 0.3, 0.5), Color(0.8, 0.65, 0.3), Color(0.2, 0.4, 0.25), Color(0.85, 0.82, 0.75), Color(0.35, 0.2, 0.4)]
			for i in 9:
				var bw := 0.03 + 0.012 * ((i * 5) % 3)
				p.box(Vector3(x, 0.075, 0.02), Vector3(x + bw, 0.25 + 0.03 * ((i * 7) % 4), d - 0.03), "trim", bc[(i * 5) % 6], false)
				x += bw + 0.003
			for i in 3:
				p.cyl(Vector3(0.16 + i * 0.11, 0.075, d * 0.5), 0.035, 0.035, 0.17, "bottle", [Color.WHITE, Color(2.2, 1.0, 0.8), Color(1.1, 1.3, 1.6)][i], 7, false)
				p.cyl(Vector3(0.16 + i * 0.11, 0.24, d * 0.5), 0.03, 0.013, 0.08, "bottle", [Color.WHITE, Color(2.2, 1.0, 0.8), Color(1.1, 1.3, 1.6)][i], 7, false)
		"fuse_box":
			p.box(Vector3(-w * 0.5, 0, 0), Vector3(w * 0.5, h, d), "trim", Color(0.85, 0.85, 0.82), false)
			p.box(Vector3(-w * 0.42, 0.04, d - 0.01), Vector3(w * 0.42, h - 0.04, d + 0.008), "trim", Color(0.72, 0.73, 0.72), false)
			p.box(Vector3(w * 0.3, h * 0.45, d), Vector3(w * 0.36, h * 0.6, d + 0.02), "dark", Color.WHITE, false)

static func _sag(u: float, h: float) -> float:   # u in [-0.5, 0.5]
	return (1.0 - 4.0 * u * u) * h * 0.4

static func _disc(p: Prop, c: Vector3, r: float, depth: float, kind: String, tint: Color, sides := 14) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = depth
	cm.radial_segments = sides
	cm.rings = 1
	p.mesh(cm, kind, tint, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), c))

static func _coat(p: Prop, at: Vector3, pts: Array, c: Color) -> void:
	var v := PackedVector3Array()
	var n := pts.size()
	var mid := Vector3(0, -0.35, 0.16)
	for i in n:
		var a := Vector3(pts[i][0], pts[i][1], 0.03)
		var b := Vector3(pts[(i + 1) % n][0], pts[(i + 1) % n][1], 0.03)
		v.append_array([at + a, at + b, at + mid])
	p.tris(v, "curtain", c)

static func frame(p: Prop, w: float, h: float, d: float, f: float, kind: String, tint: Color) -> void:
	p.box(Vector3(-w / 2, 0, 0), Vector3(w / 2, f, d), kind, tint, false)
	p.box(Vector3(-w / 2, h - f, 0), Vector3(w / 2, h, d), kind, tint, false)
	p.box(Vector3(-w / 2, 0.001, 0), Vector3(-w / 2 + f, h - 0.001, d - 0.001), kind, tint, false)
	p.box(Vector3(w / 2 - f, 0.001, 0), Vector3(w / 2, h - 0.001, d - 0.001), kind, tint, false)

# Thin panel showing art(name) once; its front is at c.z.
static func panel(p: Prop, name: String, c: Vector3, sz: Vector2, tint := Color.WHITE, tilt := 0.0) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(sz.x, sz.y, 0.012)
	var mi := p.mesh(bm, "trim", Color.WHITE, Transform3D(Basis(Vector3.BACK, deg_to_rad(tilt)), c - Vector3(0, 0, 0.004)))
	mi.material_override = art_mat(name, sz, tint)

static func art_mat(name: String, sz: Vector2, tint := Color.WHITE) -> ShaderMaterial:
	var key := "%s%s%s" % [name, sz, tint]
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Prop.SHADER
		m.set_shader_parameter("tex", art(name))
		m.set_shader_parameter("decal", sz)
		m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
		m.set_shader_parameter("exact_depth", false)
		_mats[key] = m
	return _mats[key]

# ---------- the pictures ----------

static func art(name: String) -> ImageTexture:
	if _art.has(name):
		return _art[name]
	var sz: Vector2i = {"hills": Vector2i(64, 80), "gig": Vector2i(48, 68), "beer": Vector2i(48, 68), "car": Vector2i(72, 48), "crossing": Vector2i(48, 60),
		"calendar": Vector2i(32, 50), "clock": Vector2i(32, 32), "limit": Vector2i(32, 24)}.get(name, Vector2i(32, 26))
	_art[name] = T.paint(sz.x, sz.y, _painter(name, sz.x, sz.y))
	return _art[name]

static func _painter(name: String, w: int, h: int) -> Callable:
	match name:
		"hills": return func(x: int, y: int) -> Color:      # photo living_room: loud patchwork hills under a violet sky
			var u := float(x) / w
			var v := float(y) / h
			var c := Color(0.42, 0.28, 0.6).lerp(Color(0.95, 0.55, 0.4), v * 2.4)
			var pal: Array[Color] = [Color(0.16, 0.42, 0.24), Color(0.86, 0.68, 0.16), Color(0.75, 0.2, 0.22), Color(0.2, 0.5, 0.55), Color(0.46, 0.62, 0.2), Color(0.6, 0.24, 0.45), Color(0.9, 0.45, 0.15)]
			for i in 7:
				var top := 0.24 + i * 0.11 + 0.09 * sin(u * (3.0 + i * 0.9) + i * 2.1)
				if v > top:
					c = pal[i] * (1.12 - minf((v - top) * 2.2, 0.5))
					if v < top + 0.02: c = pal[i] * 1.5
			if v > 0.55 and absf(u - 0.62 + (v - 0.55) * 0.8 * sin(v * 9.0)) < 0.03 + (v - 0.55) * 0.12: c = Color(0.92, 0.84, 0.7)   # road
			return c
		"crossing": return func(x: int, y: int) -> Color:   # photo middle_hallway: four people on a zebra crossing, b/w
			var v := float(y) / h
			var g := 0.72 - v * 0.2
			if v < 0.45: g = 0.24 + 0.16 * float((x * 7 + y * 5) % 5) / 4.0 if absf(x - w * 0.5) > 5 + y * 0.35 else 0.88
			elif v > 0.62: g = 0.86 if (int(x + (y - h * 0.62) * 0.4) / 5) % 2 == 0 else 0.3
			for i in 4:
				var cx := 8 + i * 10
				var dx := absi(x - cx)
				var top := 26 + (i % 2)
				if y >= top and y < top + 4 and dx < 2: g = 0.15
				elif y >= top + 4 and y < top + 14 and dx < 3: g = [0.95, 0.08, 0.12, 0.4][i]
				elif y >= top + 14 and y < top + 25 and absf(dx - (y - top - 13) * 0.3) < 1.3: g = [0.92, 0.08, 0.1, 0.3][i]
			return Color(g, g, g * 0.97)
		"gig": return func(x: int, y: int) -> Color:        # two-colour screen print (tinted): sunburst and fist
			var u := float(x) / w - 0.5
			var v := float(y) / h - 0.42
			var ray := int(floorf(atan2(v, u) / TAU * 24.0)) % 2 == 0
			var c := Color(1, 1, 1) if ray else Color(0.62, 0.55, 0.5)
			var dx := absi(x - w / 2)
			if (y > 18 and y < 32 and dx < 8) or (y >= 32 and y < 50 and dx < 5): c = Color(0.07, 0.06, 0.07)
			if y > 18 and y < 24 and dx < 8 and x % 4 == 0: c = Color(0.9, 0.85, 0.8)
			if y > 52: c = Color(0.07, 0.06, 0.07)
			if y > 54 and y < 60 and x > 4 and x < w - 4 and (x * 5 + (y / 3) * 3) % 7 > 2: c = Color(1, 0.95, 0.85)
			if y > 62 and y < 65 and x > 8 and x < w - 8 and x % 3 != 0: c = Color(0.8, 0.75, 0.7)
			return c
		"beer": return func(x: int, y: int) -> Color:       # a full glass on green
			var c := Color(0.08, 0.3, 0.18).lerp(Color(0.2, 0.52, 0.26), 1.0 - absf(float(x) / w - 0.5) * 2.0)
			var dx := absi(x - 22)
			if y > 16 and y < 48:
				if dx < 10: c = Color(0.95, 0.64, 0.12) * (1.15 if dx < 4 else 0.85) if y > 23 else Color(0.98, 0.96, 0.88)
				if x == 14 or x == 18: c = c * 1.2
				if (x > 32 and x < 38 and y > 22 and y < 42) and not (x < 36 and y > 25 and y < 39): c = Color(0.85, 0.72, 0.4)
			if y > 11 and y <= 17 and dx < 10 - absi(y - 15) and (x + y) % 5 != 0: c = Color(1, 0.98, 0.92)
			if (y > 52 and y < 60 and x > 5 and x < 43 and (x * 3 + (y / 2) * 5) % 8 > 2) or y == 50 or y == 62: c = Color(0.98, 0.82, 0.3)
			return c
		"car": return func(x: int, y: int) -> Color:        # red wedge in front of a neon sunset
			var v := float(y) / h
			var c := Color(0.25, 0.1, 0.45).lerp(Color(1.0, 0.45, 0.35), v * 1.6)
			var sx := x - 36
			var sy := y - 20
			if sx * sx + sy * sy < 170 and y % 5 != 0: c = Color(1.0, 0.8, 0.3)
			if y > 28: c = Color(0.16, 0.07, 0.25) if (y - 28) * 3 % 7 != 0 and int(float(sx) / (y - 24.0) * 4.0 + 40.0) % 3 != 0 else Color(0.8, 0.2, 0.7)
			var roof := 27.0 - clampf(1.0 - absf(x - 38.0) / 13.0, 0.0, 1.0) * 6.0
			if x > 8 and x < 66 and y > roof + absf(x - 40.0) * 0.12 and y < 38: c = Color(0.85, 0.1, 0.1) * (1.25 if y < 30 else 0.8)
			if y > 22 and y < 27 and x > 29 and x < 47: c = Color(0.12, 0.16, 0.25)
			for cx: int in [19, 54]:
				var r2 := (x - cx) * (x - cx) + (y - 37) * (y - 37)
				if r2 < 26: c = Color(0.05, 0.05, 0.06) if r2 > 7 else Color(0.7, 0.7, 0.72)
			return c
		"calendar": return func(x: int, y: int) -> Color:
			if y < 24:
				var hill := 14.0 + 4.0 * sin(x * 0.3)
				return Color(0.2, 0.45, 0.25) if y > hill else Color(0.5, 0.75, 0.95)
			if y < 29: return Color(0.75, 0.15, 0.12)
			var c := Color(0.93, 0.92, 0.88)
			if x % 4 != 0 and (y - 30) % 4 < 2 and x > 2 and x < 30: c = Color(0.35, 0.35, 0.4)
			if absf(x - 17) < 2.5 and absf(y - 39) < 2.5: c = Color(0.9, 0.2, 0.15)
			return c
		"clock": return func(x: int, y: int) -> Color:      # ten past two, naturally
			var d := Vector2(x - 15.5, y - 15.5)
			var a := d.angle()
			var r := d.length()
			var c := Color(0.93, 0.89, 0.8)
			if r > 13.0 and minf(absf(d.x), absf(d.y)) < 1.2: c = Color(0.1, 0.1, 0.12)
			if r < 7.5 and absf(angle_difference(a, -PI / 2 + TAU * 2.17 / 12.0)) * r < 1.2: c = Color(0.1, 0.1, 0.12)
			if r < 11.0 and absf(angle_difference(a, -PI / 2 + TAU * 10.0 / 60.0)) * r < 0.8: c = Color(0.1, 0.1, 0.12)
			return c
		"limit": return func(x: int, y: int) -> Color:      # "30"
			var c := Color(0.95, 0.95, 0.95)
			var a := x >= 3 and x < 14
			if a and (y < 4 or y > 19 or (y > 9 and y < 14) or x > 10): c = Color(0.06, 0.06, 0.06)
			if x >= 18 and x < 29 and (y < 4 or y > 19 or x < 22 or x > 25): c = Color(0.06, 0.06, 0.06)
			return c
		"landscape": return func(x: int, y: int) -> Color:
			var hill := 13.0 + 3.0 * sin(x * 0.35) + 2.0 * sin(x * 0.8)
			if y > 20: return Color(0.22, 0.38, 0.55) * (1.0 + 0.25 * float((x + y * 3) % 5 == 0))
			return Color(0.24, 0.4, 0.22) * (1.2 - (y - hill) * 0.05) if y > hill else Color(0.9, 0.75, 0.5).lerp(Color(0.45, 0.6, 0.8), 1.0 - y / 14.0)
	# party snapshots: white border, two heads against a coloured wall
	var id := int(name.right(1)) if name.begins_with("photo") else 0
	return func(x: int, y: int) -> Color:
		if x < 2 or y < 2 or x > w - 3 or y > h - 4: return Color(0.95, 0.94, 0.9)
		var c: Color = [Color(0.35, 0.2, 0.3), Color(0.2, 0.35, 0.5), Color(0.55, 0.4, 0.2), Color(0.16, 0.3, 0.2)][id]
		for i in 2:
			var cx := 10 + i * 11
			var cy := 11 + ((i + id) % 2) * 2
			var r2 := (x - cx) * (x - cx) + (y - cy) * (y - cy)
			if y > cy + 4 and absi(x - cx) < 6: c = [Color(0.8, 0.2, 0.2), Color(0.9, 0.9, 0.9), Color(0.2, 0.3, 0.7), Color(0.15, 0.15, 0.18)][(i * 2 + id) % 4]
			if r2 < 18: c = Color(0.88, 0.66, 0.5)
			if r2 < 24 and y < cy - 1: c = [Color(0.2, 0.12, 0.07), Color(0.7, 0.5, 0.2)][(i + id) % 2]
		return c
