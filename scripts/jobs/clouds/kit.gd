# What the storm cloud designs share: the drinks as pixels, puffy clouds shaded and dithered into a few colours
# (PS1: ordered 4x4), outlines. Everything is drawn once, at the size it is shown at (320x240): never scaled.
extends RefCounted

const INK := Color(0.07, 0.06, 0.16)
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
const LIGHT := Vector3(-0.45, 0.72, 0.53)
const STEPS := 8          # pictures of a cloud from calm to furious

const COLOURS := {
	"g": Color8(255, 226, 122), "G": Color8(201, 138, 30),                                   # cap
	"h": Color8(255, 226, 140), "a": Color8(255, 171, 31), "o": Color8(224, 120, 16), "d": Color8(160, 72, 8),   # beer
	"c": Color8(255, 244, 216), "C": Color8(214, 188, 152), "r": Color8(240, 52, 56), "R": Color8(168, 20, 44),   # label, straw
	"w": Color8(196, 240, 255), "W": Color8(112, 180, 226), "i": Color8(246, 255, 255), "I": Color8(166, 214, 240),   # glass, ice
	"b": Color8(188, 78, 30), "B": Color8(128, 40, 18), "K": Color8(78, 20, 14),             # cola
	"y": Color8(255, 220, 60), "Y": Color8(255, 255, 220)}                                    # lightning

const ART := {
	"beer_l": ["...gGG...", "...gGG...", "...hao...", "...hao...", "...hao...", "...hao...", "...hao...", "..haaoo..", ".haaaood.",
		"haaaaoood", "haaaaoood", "cccccccCC", "cccccccCC", "rrrrrrrRR", "rrrrrrrRR", "cccccccCC", "haaaaoood", "haaaaoood",
		"haaaaoood", "haaaaoood", ".aaaoodd."],
	"beer_m": ["..gGG..", "..hao..", "..hao..", "..hao..", "..hao..", ".haaoo.", "haaaood", "haaaood", "cccccCC", "rrrrrRR", "cccccCC",
		"haaaood", "haaaood", "haaaood", ".aaood."],
	"beer_s": ["..g..", "..a..", "..a..", ".hao.", "haaoo", "ccccC", "rrrrR", "haaoo", "haaoo"],
	"long_l": ["..........rr", ".........rrR", "........rrR.", "........rR..", "wwwwwwwrrwW.", "wiiwwiirRiW.", "wiiIwiiIwIW.", "wbiIbbIIbBW.",
		"wbbbbiiIBBW.", "wbbbbbiBBKW.", ".wbbbbBBBW..", ".wbbbbBBKW..", ".wbbbbBBKW..", ".wbbbBBBKW..", ".wbbbBBKKW..", ".wbbbBBKKW..",
		".wwWWWWWWW.."],
	"long_m": [".......rr", "......rR.", "wwwwwwrwW", "wiiwirRiW", "wbiIiIbBW", "wbbbiIBBW", "wbbbbBBKW", ".wbbBBKW.", ".wbbBBKW.", ".wbbBBKW.",
		".wbbBKKW.", ".wWWWWWW."],
	"long_s": [".....rr", "....rR.", "wwwwrW.", "wiIirW.", "wbbBBW.", "wbbBKW.", ".wbBW..", ".wWWW.."],
	"bolt_l": ["....YYY", "...YYy.", "..YYy..", ".YYy...", "YYYYYy.", "..yYYy.", "..YYy..", ".YYy...", ".Yy....", "Yy.....", "y......"],
	"bolt_s": ["..Yy", ".Yy.", "YYYy", ".Yy.", "Yy..", "y..."]}

static var _made := {}

# A picture from ART with the ink line round it (and a second one of `halo`), as a texture.
static func art(what: String, halo := Color.TRANSPARENT) -> Texture2D:
	var key := what + halo.to_html()
	if not _made.has(key):
		_made[key] = ImageTexture.create_from_image(art_image(what, halo))
	return _made[key]

static func drink(want: String, size: String, halo := Color.TRANSPARENT) -> Texture2D:
	return art(("long_" if want == "long" else "beer_") + size, halo)

static func art_image(what: String, halo := Color.TRANSPARENT) -> Image:
	var pad := 1 if halo.a == 0.0 else 2
	var img := from_rows(ART[what], pad)
	outline(img, INK)
	if halo.a > 0.0:
		outline(img, halo)
	return img

static func from_rows(rows: Array, pad := 0) -> Image:
	var img := Image.create((rows[0] as String).length() + pad * 2, rows.size() + pad * 2, false, Image.FORMAT_RGBA8)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				img.set_pixel(x + pad, y + pad, COLOURS[row[x]])
	return img

static func bayer(x: int, y: int) -> float:   # 0..1
	return ((BAYER[(y & 3) * 4 + (x & 3)] as int) + 0.5) / 16.0

# How light a cloud of `puffs` ([x, y (down), r] in px, back to front) is at each pixel, 0..1; -1 = not cloud.
# `floor_y`: cut flat there. Every puff has its own round shading; where one lies in front the one behind goes darker.
static func shade(size: Vector2i, puffs: Array, floor_y: float, light := LIGHT) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(size.x * size.y)
	out.fill(-1.0)
	var l := light.normalized()
	var top := INF
	for p: Array in puffs:
		top = minf(top, p[1] - p[2])
	for y in size.y:
		for x in size.x:
			var at := Vector2(x + 0.5, y + 0.5)
			if at.y > floor_y:
				continue
			var tone := -1.0
			for p: Array in puffs:
				var r: float = p[2]
				var d := (at - Vector2(p[0], p[1])) / r
				var far := d.length()
				if far <= 1.0:
					var n := Vector3(d.x, -d.y, sqrt(1.0 - far * far))
					tone = 0.5 + 0.5 * n.dot(l)
				elif tone >= 0.0 and (far - 1.0) * r < 2.2:
					tone -= 0.16 * (1.0 - (far - 1.0) * r / 2.2)
			if tone >= 0.0:
				var low := clampf((at.y - top) / maxf(floor_y - top, 1.0), 0.0, 1.0)
				out[y * size.x + x] = clampf(tone * 1.08 - 0.34 * low * low + 0.04, 0.0, 1.0)
	return out

# One round puff with a dark edge: thought dots, bits of a burst cloud.
static func puff(r: float, ramp: Array, line: Color) -> Image:
	var d := int(ceilf(r * 2.0)) + 2
	var img := colour(Vector2i(d, d), shade(Vector2i(d, d), [[d * 0.5, d * 0.5, r]], INF), ramp, 0.6)
	outline(img, line)
	return img

# Those tones in the colours of `ramp` (dark to light), dithered in between.
static func colour(size: Vector2i, tones: PackedFloat32Array, ramp: Array, dither := 0.8) -> Image:
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			var t := tones[y * size.x + x]
			if t >= 0.0:
				var k := int(floorf(t * ramp.size() + (bayer(x, y) - 0.5) * dither))
				img.set_pixel(x, y, ramp[clampi(k, 0, ramp.size() - 1)])
	return img

# Between the ramps of `moods` (calm to furious), u 0..1.
static func mood(moods: Array, u: float) -> Array:
	var f := clampf(u, 0.0, 1.0) * (moods.size() - 1)
	var i := mini(int(f), moods.size() - 2)
	var out := []
	for k in (moods[i] as Array).size():
		out.append((moods[i][k] as Color).lerp(moods[i + 1][k], f - i))
	return out

static func step(u: float) -> int:
	return clampi(int(u * STEPS), 0, STEPS - 1)

# A line round what is there, one pixel. `where`: only where the free pixel lies in that direction of it (0,0 = all round).
static func outline(img: Image, col: Color, where := Vector2i.ZERO) -> void:
	var src := img.duplicate() as Image
	var full := Rect2i(Vector2i.ZERO, img.get_size())
	for y in full.size.y:
		for x in full.size.x:
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if where != Vector2i.ZERO and d != -where:
					continue
				var p := Vector2i(x, y) + d
				if full.has_point(p) and src.get_pixelv(p).a > 0.5:
					img.set_pixel(x, y, col)
					break

# The outermost pixels of the picture itself on the side `where` (up = the moon's edge on a dark cloud).
static func edge(img: Image, col: Color, where: Vector2i) -> void:
	var src := img.duplicate() as Image
	var full := Rect2i(Vector2i.ZERO, img.get_size())
	for y in full.size.y:
		for x in full.size.x:
			var p := Vector2i(x, y) + where
			if src.get_pixel(x, y).a > 0.5 and (not full.has_point(p) or src.get_pixelv(p).a < 0.5):
				img.set_pixel(x, y, col)
