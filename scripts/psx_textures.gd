# Procedural 64x64 low-res textures, painted the way late-PS1 / early-PS2 artists did: limited palette (RGB555 with
# ordered dithering), highlights and grime baked in, mipmapped but nearest-filtered. No image assets needed.
# make(kind) = tiling material texture (world-space, DENSITY tiles per metre); decal(name) = one picture that a mesh
# shows once over its local xy (psx.gdshader `decal`): door leaves, plates, lamp glow.
extends RefCounted

# texture name -> tiles per metre
const DENSITY := {
	"stucco": 1.0, "plaster": 0.6, "slate": 1.0, "soffit": 1.5, "wood": 1.5,
	"laminate": 0.7, "tiles": 1.5, "grass": 0.5, "asphalt": 0.5, "concrete": 0.5,
	"fence": 1.0, "glass": 1.0, "dark": 1.0, "metal": 1.0, "plinth": 1.0,
	"leaves": 0.8, "bark": 1.0, "door": 1.0, "leaf": 0.8, "trunk": 1.0, "lawn": 0.5,
	# interior (see docs/house_interior.md)
	"stone_floor": 0.833, "bath_wall": 1.667, "bath_floor": 2.5, "carpet": 1.5, "beam": 1.0, "oak": 1.2,
	"ceramic": 1.0, "radiator": 3.0, "pine": 1.0, "frosted": 2.0, "rug": 1.5, "mirror": 1.0, "bottle": 2.0,
	# trim and finishes (interior/trim.gd, interior/facade.gd)
	"trim": 1.0, "curtain": 1.6, "paving": 0.8, "tile_white": 1.667, "checker": 0.833, "parquet": 1.0,
	"roller": 1.5, "brick": 1.0, "rooftile": 0.7,
}
const S := 64
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

static var _cache := {}
static var _noise: Array[PackedFloat32Array] = []   # tiling value noise at 4, 8, 16 cells + white, each S*S in [-1, 1]

static func make(kind: String) -> ImageTexture:
	if not _cache.has(kind):
		_cache[kind] = _bake(S, S, _painter(kind), true)
	return _cache[kind]

static func decal(name: String) -> ImageTexture:
	var key := "decal:" + name
	if not _cache.has(key):
		var sz: Vector2i = {"door_leaf": Vector2i(64, 128), "front_door": Vector2i(64, 128), "garage_panel": Vector2i(128, 32),
			"number": Vector2i(32, 32), "glow": Vector2i(32, 32)}.get(name, Vector2i(64, 64))
		_cache[key] = _bake(sz.x, sz.y, _decal_painter(name), false)
	return _cache[key]

# A one-off picture (props/decor.gd, posters.gd): f(x, y) -> Color, dithered to RGB555.
static func paint(w: int, h: int, f: Callable) -> ImageTexture:
	return _bake(w, h, f, false)

# RGB555 with a 4x4 ordered dither: the PlayStation's own colour depth.
static func _bake(w: int, h: int, f: Callable, mips: bool) -> ImageTexture:
	if _noise.is_empty():
		_make_noise()
	var data := PackedByteArray()
	data.resize(w * h * 3)
	var i := 0
	for y in h:
		for x in w:
			var c: Color = f.call(x, y)
			var d := (float(BAYER[(y & 3) * 4 + (x & 3)]) + 0.5) / 16.0
			data[i] = clampi(int(c.r * 31.0 + d), 0, 31) * 255 / 31
			data[i + 1] = clampi(int(c.g * 31.0 + d), 0, 31) * 255 / 31
			data[i + 2] = clampi(int(c.b * 31.0 + d), 0, 31) * 255 / 31
			i += 3
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_noise() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1999
	for cells: int in [4, 8, 16, S]:
		var g := PackedFloat32Array()
		for i in cells * cells:
			g.append(rng.randf_range(-1.0, 1.0))
		if cells == S:
			_noise.append(g)
			continue
		var out := PackedFloat32Array()
		var st := float(cells) / S
		for y in S:
			var fy := y * st
			var y0 := int(fy)
			var ty := smoothstep(0.0, 1.0, fy - y0)
			for x in S:
				var fx := x * st
				var x0 := int(fx)
				var tx := smoothstep(0.0, 1.0, fx - x0)
				var x1 := (x0 + 1) % cells
				var y1 := (y0 + 1) % cells
				out.append(lerpf(lerpf(g[y0 * cells + x0], g[y0 * cells + x1], tx), lerpf(g[y1 * cells + x0], g[y1 * cells + x1], tx), ty))
		_noise.append(out)

# layer 0 broad .. 2 fine, 3 white noise; wraps
static func _n(layer: int, x: int, y: int) -> float:
	return _noise[layer][(y & 63) * S + (x & 63)]

# relief: lit from the top left (difference of a noise layer)
static func _relief(layer: int, x: int, y: int) -> float:
	return _n(layer, x + 1, y + 1) - _n(layer, x - 1, y - 1)

# Hash of a cell in [0, 1)
static func _h(a: int, b: int, s := 0) -> float:
	return fposmod(sin(float(a) * 12.9898 + float(b) * 78.233 + float(s) * 37.719) * 43758.5453, 1.0)

# Wood grain along u: long streaks, wavy, with the odd dark vein. Returns a brightness factor around 1.
static func _grain(u: int, v: int, seed_ := 0) -> float:
	var w := v + int(round(_n(0, u, v + seed_ * 9) * 1.6))
	var g := _n(3, seed_ * 7 + (u >> 5) * 3, w * 3) * 0.08 + _n(2, u >> 2, w * 4 + seed_ * 5) * 0.1
	if _n(1, u >> 1, w * 5 + seed_ * 3) > 0.66:
		g -= 0.1
	return 1.0 + g

# Boards along u, `n` per texture, with joint lines, a lit upper edge, own tone per board and staggered butt joints.
static func _boards(x: int, y: int, c: Color, n: int, tone := 0.16, joint := 0.5, butts := true) -> Color:
	var bh := S / n
	var row := y / bh
	var ly := y % bh
	var off := int(_h(row, 3) * S)
	var ux := (x + off) % S
	var k := 1.0 + (_h(row, 1) - 0.5) * tone
	if butts and n >= 6:
		k += (_h(row, int(ux >= S / 2), 5) - 0.5) * tone
	var f := k * _grain(x, y, row)
	if ly == 0 or (butts and ux % (S / (2 if n >= 6 else 1)) == 0):
		f *= joint
	elif ly == 1:
		f *= 1.12
	elif ly == bh - 1:
		f *= 0.86
	return c * f

# Square / running-bond tiles: grout, lit top-left bevel, dark bottom-right, own tone, faint mottling.
static func _tile(x: int, y: int, tw: int, th: int, c: Color, grout: Color, bond := false, tone := 0.1, bevel := 0.12) -> Color:
	var row := y / th
	var xx := (x + (tw / 2 if bond and row % 2 == 1 else 0)) % S
	var lx := xx % tw
	var ly := y % th
	if lx == 0 or ly == 0:
		return grout * (1.0 + _n(2, x, y) * 0.12)
	var f := 1.0 + (_h(xx / tw, row, 2) - 0.5) * tone * 2.0 + _n(1, x + row * 13, y) * 0.05
	if lx == 1 or ly == 1:
		f += bevel
	elif lx == tw - 1 or ly == th - 1:
		f -= bevel
	return c * f

static func _painter(kind: String) -> Callable:
	match kind:
		"stucco": return func(x: int, y: int) -> Color:   # roughcast render: lit grains, faint weather streaks
			var g := _relief(2, x, y) * 0.125 + _n(3, x, y) * 0.065
			return Color(0.88, 0.865, 0.82) * (1.0 + g + _n(0, x, y >> 1) * 0.05 + minf(_n(1, x * 2, y >> 3), 0.0) * 0.06)
		"plaster": return func(x: int, y: int) -> Color:   # rolled paint: soft patches, brush relief
			var g := _n(0, x, y) * 0.03 + _relief(1, x, y) * 0.05 + _n(3, x, y) * 0.018
			return Color(0.87, 0.845, 0.79) * (1.0 + g)
		"slate": return func(x: int, y: int) -> Color:     # big fish-scale shingles (photo): own tone, lit rim, deep shadow
			var row := y / 16
			var xx := (x + (row % 2) * 16) % S
			var lx := float(xx % 32) - 15.5
			var ly := float(y % 16)
			var edge := 14.5 - lx * lx * 0.036
			var id := row
			var ic := xx / 32
			if ly > edge:    # below the curve: the next row's scale shows
				id = (row + 1) % 4
				ic = ((x + (id % 2) * 16) % S) / 32
			var c := Color(0.35, 0.345, 0.38) * (0.82 + _h(ic, id, 4) * 0.36)
			if absf(ly - edge) < 1.0: c *= 0.4
			elif ly < edge and edge - ly < 2.4: c *= 1.35
			elif ly > edge: c *= 0.68
			return c * (1.0 + _n(2, x, y) * 0.1 + _n(3, x, y) * 0.05)
		"rooftile": return func(x: int, y: int) -> Color:  # clay pantiles (grey, tinted by the neighbourhood)
			var ly := y % 16
			var lx := (x % 16)
			var f := 0.72 + 0.5 * sin((lx + 0.5) / 16.0 * PI)
			if ly < 2: f *= 0.5
			elif ly > 12: f *= 1.15
			return Color(0.3, 0.32, 0.35) * f * (1.0 + (_h(x / 16, y / 16, 6) - 0.5) * 0.3)
		"soffit": return func(x: int, y: int) -> Color: return _boards(x, y, Color(0.27, 0.155, 0.085), 4, 0.24, 0.4)
		"wood": return func(x: int, y: int) -> Color: return _boards(x, y, Color(0.27, 0.175, 0.11), 4, 0.24, 0.4)
		"door": return func(x: int, y: int) -> Color:      # dark walnut veneer, grain upright
			return Color(0.27, 0.15, 0.08) * _grain(y, x, 2)
		"laminate": return func(x: int, y: int) -> Color: return _boards(x, y, Color(0.6, 0.41, 0.245), 8, 0.2, 0.66)
		"parquet": return func(x: int, y: int) -> Color:   # basket-weave parquet
			var a := (x / 16 + y / 16) % 2 == 0
			var u := x if a else y
			var v := y if a else x
			var strip := v / 4
			var c := Color(0.56, 0.35, 0.19) * (1.0 + (_h(strip, u / 16, 8) - 0.5) * 0.3) * _grain(u, v, strip)
			if v % 4 == 0 or u % 16 == 0: c *= 0.68
			return c
		"tiles": return func(x: int, y: int) -> Color:     # terracotta
			return _tile(x, y, 32, 32, Color(0.68, 0.34, 0.225), Color(0.5, 0.42, 0.36), false, 0.13, 0.12) * (1.0 + _n(2, x, y) * 0.09)
		"grass": return func(x: int, y: int) -> Color:     # clumps and blades
			var f := 1.0 + _n(0, x, y) * 0.2 + _n(1, x, y) * 0.16 + (_n(3, x, y >> 1) - _n(3, x, (y >> 1) + 1)) * 0.16
			var c := Color(0.31, 0.47, 0.19) * f
			if _n(1, x + 20, y + 9) > 0.55: c = c.lerp(Color(0.42, 0.42, 0.2), 0.45)
			return c
		"asphalt": return func(x: int, y: int) -> Color:
			var f := 1.0 + _n(3, x, y) * 0.13 + _n(0, x, y) * 0.09
			var c := Color(0.27, 0.268, 0.275) * f
			if absf(_n(0, x + 11, y) + _n(1, x, y) * 0.35) < 0.022: c *= 0.6   # hairline cracks
			if _n(3, x + 5, y + 7) > 0.93: c *= 1.5
			return c
		"concrete": return func(x: int, y: int) -> Color:  # pavement slabs
			return _tile(x, y, 32, 32, Color(0.56, 0.55, 0.52), Color(0.3, 0.3, 0.28), false, 0.07, 0.08) * (1.0 + _n(3, x, y) * 0.06 + _n(0, x, y) * 0.08)
		"paving": return func(x: int, y: int) -> Color:    # interlocking driveway pavers, moss in the joints
			return _tile(x, y, 16, 8, Color(0.46, 0.42, 0.385), Color(0.2, 0.215, 0.15), true, 0.14, 0.12) * (1.0 + _n(3, x, y) * 0.07 + _n(0, x, y) * 0.12)
		"brick": return func(x: int, y: int) -> Color:
			return _tile(x, y, 16, 8, Color(0.5, 0.235, 0.165), Color(0.45, 0.41, 0.37), true, 0.18, 0.1) * (1.0 + _n(3, x, y) * 0.08)
		"fence": return func(x: int, y: int) -> Color:     # dark sheet metal, pressed ribs, rust runs
			var c := Color(0.2, 0.195, 0.19) * (1.0 + _n(2, x, y >> 2) * 0.12)
			if x % 16 == 0: c *= 0.5
			elif x % 16 == 1: c *= 1.35
			if _n(1, x * 2, y >> 3) > 0.6: c = c.lerp(Color(0.28, 0.16, 0.09), 0.4)
			return c
		"glass": return func(x: int, y: int) -> Color: return Color(0.16, 0.22, 0.3) * (1.0 + float(x + y) / 128.0 * 0.4)
		"dark": return func(x: int, y: int) -> Color: return Color(0.1, 0.1, 0.1) * (1.0 + _n(2, x, y) * 0.08)
		"metal": return func(x: int, y: int) -> Color: return Color(0.12, 0.12, 0.13) * (1.0 + _n(2, x >> 3, y) * 0.07)
		"plinth": return func(x: int, y: int) -> Color:
			return Color(0.32, 0.29, 0.265) * (1.0 + _relief(2, x, y) * 0.2 + _n(3, x, y) * 0.08)
		"leaves": return func(x: int, y: int) -> Color:    # leaf clusters: bright tops, near-black gaps
			var r := _relief(2, x, y) * 0.55 + _n(2, x, y) * 0.3 + _n(1, x, y) * 0.22 + _n(3, x, y) * 0.1
			var c := Color(0.24, 0.42, 0.165) * clampf(0.95 + r, 0.35, 1.75)
			if r > 0.5: c = c.lerp(Color(0.45, 0.52, 0.2), 0.35)
			return c
		"leaf": return func(x: int, y: int) -> Color:      # the garden's plants (props/plants.gd): calm, the facets carry the shape
			var c := Color(0.245, 0.4, 0.15) * (1.0 + _relief(1, x, y) * 0.09 + _n(2, x, y) * 0.07)
			if _n(2, x + 9, y + 5) > 0.6: c *= 1.14
			return c
		"trunk": return func(x: int, y: int) -> Color:
			return Color(0.3, 0.225, 0.16) * (1.0 + _relief(2, x * 2, y >> 1) * 0.38 + _n(3, x, y >> 2) * 0.12)
		"lawn": return func(x: int, y: int) -> Color:      # the player's garden: calm patches of light and dark
			return Color(0.29, 0.455, 0.175) * (1.0 + (0.14 if _n(0, x, y) + _n(1, x, y) * 0.5 > 0.1 else -0.1) + _n(3, x, y >> 1) * 0.07)
		"bark": return func(x: int, y: int) -> Color:
			return Color(0.29, 0.215, 0.15) * (1.0 + _relief(2, x * 2, y >> 1) * 0.35 + _n(3, x, y >> 2) * 0.12)
		"stone_floor": return func(x: int, y: int) -> Color:   # beige limestone, 60x30 cm running bond, soft veins
			var c := _tile(x, y, 32, 16, Color(0.8, 0.745, 0.645), Color(0.56, 0.5, 0.42), true, 0.055, 0.045)
			if absf(_n(0, x, y * 2) + _n(1, x, y) * 0.4) < 0.05: c *= 0.93
			return c * (1.0 + _n(2, x, y) * 0.025)
		"bath_wall": return func(x: int, y: int) -> Color:     # 70s glazed amber-brown 15 cm tiles: bright heart, burnt rim
			var lx := x % 16
			var ly := y % 16
			if lx == 0 or ly == 0: return Color(0.17, 0.1, 0.055)
			var d := maxf(absf(lx - 8.0), absf(ly - 8.0)) / 8.0
			var c := Color(0.62, 0.38, 0.17).lerp(Color(0.33, 0.175, 0.075), d * d) * (0.88 + _h(x / 16, y / 16, 3) * 0.24)
			if _n(2, x, y) > 0.3: c = c.lerp(Color(0.74, 0.49, 0.23), 0.3)
			if (lx == 3 and ly < 6 and ly > 2) or (ly == 3 and lx < 6 and lx > 2): c = c.lerp(Color(0.95, 0.8, 0.55), 0.45)   # glaze glint
			return c
		"bath_floor": return func(x: int, y: int) -> Color:    # dark chocolate 10 cm tiles
			return _tile(x, y, 16, 16, Color(0.27, 0.165, 0.1), Color(0.12, 0.075, 0.05), false, 0.16, 0.2) * (1.0 + _n(2, x, y) * 0.1)
		"tile_white": return func(x: int, y: int) -> Color:    # white glazed 15 cm tiles, greyed grout
			var c := _tile(x, y, 16, 16, Color(0.84, 0.86, 0.84), Color(0.5, 0.52, 0.5), false, 0.035, 0.07)
			if (x % 16 == 3 and y % 16 < 7 and y % 16 > 2): c = Color(0.97, 0.98, 0.98)
			return c
		"checker": return func(x: int, y: int) -> Color:       # 30 cm two-tone floor tiles
			var a := (x / 16 + y / 16) % 2 == 0
			return _tile(x, y, 16, 16, Color(0.74, 0.72, 0.66) if a else Color(0.2, 0.235, 0.25), Color(0.33, 0.33, 0.31), false, 0.05, 0.07) * (1.0 + _n(1, x, y) * 0.05)
		"carpet": return func(x: int, y: int) -> Color:
			return Color(0.5, 0.5, 0.48) * (1.0 + _n(3, x, y) * 0.13 + _relief(2, x, y) * 0.1 + _n(0, x, y) * 0.06)
		"beam": return func(x: int, y: int) -> Color:          # honey-brown pine: strong grain, cracks, knots
			var f := _grain(x, y, 1) * (1.0 + _n(1, x >> 1, y * 2) * 0.12)
			var kx := (x + 8) % 32 - 16
			var ky := y % 32 - 14
			var kd := sqrt(float(kx * kx) * 0.5 + float(ky * ky))
			if kd < 2.2: f *= 0.45
			elif kd < 4.0: f *= 0.8
			return Color(0.57, 0.335, 0.16) * f
		"oak": return func(x: int, y: int) -> Color:
			return Color(0.5, 0.325, 0.175) * _grain(x, y, 4) * (1.0 + _n(1, x >> 1, y) * 0.07)
		"pine": return func(x: int, y: int) -> Color: return _boards(x, y, Color(0.68, 0.5, 0.31), 4, 0.18, 0.45, false)
		"ceramic": return func(x: int, y: int) -> Color:       # ochre / mustard sanitary ware
			return Color(0.84, 0.585, 0.16) * (1.0 + _n(0, x, y) * 0.05)
		"radiator": return func(x: int, y: int) -> Color:
			var lx := x % 8
			return Color(0.88, 0.875, 0.84) * [0.55, 0.8, 1.0, 1.07, 1.07, 1.0, 0.9, 0.72][lx]
		"roller": return func(x: int, y: int) -> Color:        # roller-shutter slats
			return Color(0.6, 0.585, 0.54) * [0.42, 1.12, 1.05, 1.0, 0.97, 0.92, 0.86, 0.74][y % 8] * (1.0 + _n(1, x, y >> 3) * 0.06)
		"trim": return func(x: int, y: int) -> Color:          # painted wood
			return Color(0.86, 0.84, 0.78) * (1.0 + _n(1, x, y) * 0.03 + _n(3, x >> 2, y) * 0.025)
		"curtain": return func(x: int, y: int) -> Color:       # hanging folds
			var u := x + int(round(_n(0, x, y >> 1) * 2.0))
			return Color(0.8, 0.8, 0.8) * (0.8 + 0.3 * sin(u * TAU / 16.0) + 0.12 * sin(u * TAU / 32.0 + 1.0)) * (1.0 + _n(3, x, y) * 0.05)
		"frosted": return func(x: int, y: int) -> Color:
			return Color(0.75, 0.82, 0.85) * (1.0 + _n(2, x, y) * 0.03 + _n(3, x, y) * 0.02)
		"rug": return func(x: int, y: int) -> Color:           # shaggy pile
			return Color(0.095, 0.09, 0.095) * clampf(1.0 + _relief(2, x, y) * 0.7 + _n(3, x, y) * 0.4, 0.3, 2.4)
		"mirror": return func(x: int, y: int) -> Color:
			var c := Color(0.5, 0.56, 0.6) * (0.85 + float(x + y) / 128.0 * 0.3)
			if (x + y) % 64 > 40 and (x + y) % 64 < 50: c *= 1.22
			return c
		"bottle": return func(x: int, y: int) -> Color:
			return Color(0.2, 0.32, 0.12) * (1.0 + float(x % 16) / 16.0 * 0.5)
	return func(_x: int, _y: int) -> Color: return Color.MAGENTA

# Recessed panel inside [x0, x1) x [y0, y1): dark lip top/left, lit lip bottom/right. 1 = untouched.
static func _panel(x: int, y: int, x0: int, y0: int, x1: int, y1: int) -> float:
	if x < x0 or x >= x1 or y < y0 or y >= y1:
		return 1.0
	if x < x0 + 2 or y < y0 + 2: return 0.5
	if x >= x1 - 2 or y >= y1 - 2: return 1.5
	return 0.86

static func _decal_painter(name: String) -> Callable:
	match name:
		"door_leaf": return func(x: int, y: int) -> Color:     # walnut leaf, two panels, worn at the handle and the foot
			var f := _grain(y, x, 2) * _panel(x, y, 9, 10, 55, 60) * _panel(x, y, 9, 70, 55, 118)
			if x == 0 or y == 0 or x == 63: f *= 0.55
			if y > 116: f *= 0.78 + _n(2, x, y) * 0.1
			return Color(0.33, 0.185, 0.1) * f
		"front_door": return func(x: int, y: int) -> Color:    # walnut slats with a tall ribbed-glass light strip
			if x >= 36 and x < 52 and y >= 12 and y < 112:
				if x < 38 or x >= 50 or y < 14 or y >= 110 or y % 33 < 2: return Color(0.12, 0.07, 0.04)
				return Color(0.98, 0.72, 0.36) * (0.62 + 0.2 * sin(x * 2.1) + _n(1, x, y) * 0.16)
			var f := _grain(y, x, 5)
			if x % 9 == 0: f *= 0.5
			elif x % 9 == 1: f *= 1.25
			if y > 118: f *= 0.7
			return Color(0.34, 0.18, 0.095) * f
		"garage_panel": return func(x: int, y: int) -> Color:  # one section of the garage door
			var f := _grain(x, y, 3) * _panel(x % 32, y, 3, 5, 29, 27)
			if y == 0 or y == 31: f *= 0.45
			return Color(0.33, 0.2, 0.115) * f
		"number": return func(x: int, y: int) -> Color:        # enamel house number
			var c := Color(0.12, 0.2, 0.45)
			if x < 2 or y < 2 or x > 29 or y > 29 or (x > 3 and x < 28 and (y == 4 or y == 27)): c = Color(0.86, 0.86, 0.82)
			var one := x >= 8 and x < 12 and y > 7 and y < 25 or (x > 5 and x < 9 and y > 9 and y < 13)
			var two := false
			if x >= 15 and x < 26:
				two = (y > 7 and y < 11) or (y > 21 and y < 25) or (y >= 11 and y < 16 and x > 21) or (y > 14 and y < 18) or (y >= 17 and y < 22 and x < 19)
			return Color(0.9, 0.9, 0.86) if one or two else c
		"glow": return func(x: int, y: int) -> Color:          # lamp halo (additive), stepped like a 4-bit sprite
			var d := Vector2(x - 15.5, y - 15.5).length() / 16.0
			var k := pow(clampf(1.0 - d, 0.0, 1.0), 2.0)
			return Color(k, k, k)
	return func(_x: int, _y: int) -> Color: return Color.MAGENTA
