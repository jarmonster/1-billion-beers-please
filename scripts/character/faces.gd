# Hand-painted low-res faces, composed from small pixel patches into one shared atlas (one byte per texel = a colour
# code, resolved by psx_char.gdshader, so one face works with every skin / hair / eye colour).
# A face is W x H texels of TEXEL metres, rows from y = TOP down (rest pose of the head), columns from x = -W/2.
# Patches are written for one half: the first character is next to the centre line, the last one is outermost.
extends RefCounted

const W := 32
const H := 36
const MEN := 14      # faces 0 .. MEN-1
const WOMEN := 14    # faces MEN .. MEN+WOMEN-1

# '.' keeps what is below
const CODE := {"0": 0, "s": 1, "d": 2, "l": 3, "r": 4, "b": 5, "w": 6, "i": 7, "k": 8, "u": 9, "o": 10, "x": 11,
	"h": 12, "g": 13, "n": 14, "m": 15, "t": 16, "e": 17}
# s skin shadow, d deep shadow, l light, r blush, b brow, w eye white, i iris, k black, u upper lip, o lower lip,
# x stubble, h beard, g glasses frame, n tinted lens, m eye shadow, t teeth, e smoky make-up

# eyes: first row at row 8, first column 3
const EYES := [
	[".dddd.", "kkkkkk", "wikiwd", "wiiiw.", ".ssss."],          # 0 open
	["dddddd", "ssssss", "kkkkkk", "dikiwd", ".dddd."],          # 1 sleepy
	[".kkkk.", "kwiiwk", "wwkkww", "wwiiww", ".ssss."],          # 2 round
	["dsssss", "kkkkk.", "wikikk", ".dddd.", "......"],          # 3 squint, smiling
	["dddddd", "dkkkkk", "dwikiw", ".wiii.", ".dddd."],          # 4 deep set
	["mmmmmm.", "kkkkkkk", "wikiwkk", "wiiiw..", ".ssss.."],     # 5 lashes
	[".mmmmm.", "kkkkkkk", "wikkiwk", "wiiiiw.", ".sssss."],     # 6 big
	["mmmmmkk", "kkkkkk.", "kwikiw.", ".wiiw..", "..sss.."],     # 7 cat eye
	["eeeeeee", "kkkkkkk", "kwikiwk", "eiiiie.", ".eeee.."],     # 8 smoky
]
# brows: first row 5, first column 2
const BROWS := [
	["........", ".bbbbbb.", "bbbbbbb."],     # straight, thick
	["...bbbb.", ".bbbbbbb", "bbb....."],     # low inside: stern
	["..bbbb..", ".bb..bbb", "........"],     # arched
	["bbbbbb..", "bbbbbbbb", "......bb"],     # bushy, falling outward
	["........", ".bbbbbbb", "........"],     # flat, thin
	["...bbb..", ".bbb..bb", "........"],     # plucked arch
	[".....bb.", ".bbbbb..", "........"],     # raised, thin
]
# mouths: first row 24, first column 0
const MOUTHS := [
	["......", "uuuuu.", "kkkkkd", "oooo..", "dd...."],     # neutral
	["......d", "uuuuud.", "tttttd.", "ooood..", "ddd...."],     # grin
	["......d", ".....kd", "kkkkkd.", "oooo...", "sss...."],     # smile, closed
	["......", "uuuu..", "kkkkd.", "kkkk..", "oooo.."],     # half open
	["......", "uuuuu.", "kkkkkk", "ssss.d", "......"],     # tight
	["uu.u...", "uuuuu..", "kkkkkd.", "ooooo..", ".ooo..."],     # full lips
	["......d", "uuuuuud", "tttttu.", "tttto..", "oooo..."],     # big smile
	[".uu....", "uuuu...", "kkkkd..", "ooooo..", "ooo...."],     # pout
	["......d", "uuuuuk.", "kkkku..", "ooooo..", ".ss...."],     # smile, lipstick
]

# [eyes, brows, mouth, beard, glasses, one brow raised, cheeks 0 plain / 1 hollow / 2 full]
# beard: 0 none, 1 stubble, 2 goatee, 3 full, 4 chin strap, 5 moustache, 6 soul patch, 7 sideburns
# glasses: 0 none, 1 thin wire, 2 thick black, 3 tinted shades
const FACES := [
	[0, 0, 2, 0, 0, 0, 0], [1, 3, 0, 1, 0, 0, 1], [3, 0, 1, 2, 0, 0, 2], [2, 2, 3, 0, 0, 1, 0],
	[4, 1, 4, 1, 0, 0, 1], [0, 4, 1, 4, 0, 0, 0], [0, 3, 2, 3, 0, 0, 2], [2, 0, 0, 0, 2, 0, 0],
	[1, 4, 2, 6, 0, 1, 0], [0, 1, 1, 0, 3, 0, 1], [3, 3, 6, 1, 0, 0, 2], [4, 0, 0, 5, 0, 0, 0],
	[0, 2, 0, 7, 1, 0, 1], [2, 4, 1, 2, 0, 1, 0],
	[5, 5, 5, 0, 0, 0, 0], [6, 2, 8, 0, 0, 0, 2], [7, 5, 7, 0, 0, 1, 1], [8, 4, 5, 0, 0, 0, 1],
	[5, 6, 6, 0, 0, 0, 2], [6, 4, 7, 0, 2, 0, 0], [7, 2, 8, 0, 0, 0, 0], [6, 5, 1, 0, 0, 1, 0],
	[5, 2, 5, 0, 3, 0, 0], [8, 5, 8, 0, 0, 0, 0], [5, 4, 8, 0, 1, 0, 2], [7, 6, 6, 0, 0, 0, 1],
	[6, 6, 5, 0, 0, 1, 1], [5, 5, 7, 0, 0, 0, 2],
]

static var _tex: ImageTexture

static func atlas() -> ImageTexture:
	if _tex != null:
		return _tex
	var n := FACES.size()
	var d := PackedByteArray()
	d.resize(n * W * H)
	for f in n:
		_face(d, f, n * W)
	_tex = ImageTexture.create_from_image(Image.create_from_data(n * W, H, false, Image.FORMAT_R8, d))
	return _tex

static func _put(d: PackedByteArray, f: int, stride: int, c: int, r: int, ch: String, side := 0) -> void:
	if ch == "." or c > 15 or r < 0 or r >= H:
		return
	var v: int = CODE[ch]
	if side >= 0:
		d[r * stride + f * W + 16 + c] = v
	if side <= 0:
		d[r * stride + f * W + 15 - c] = v

static func _patch(d: PackedByteArray, f: int, stride: int, rows: Array, c: int, r: int, side := 0) -> void:
	for y in rows.size():
		var s: String = rows[y]
		for x in s.length():
			_put(d, f, stride, c + x, r + y, s[x], side)

static func _face(d: PackedByteArray, f: int, st: int) -> void:
	var a: Array = FACES[f]
	var fem := f >= MEN
	# light and shadow: temples, bridge and wings of the nose, cheekbones, chin
	for r in range(9, 19):
		_put(d, f, st, 2, r, "s")
	for r in range(12, 19):
		_put(d, f, st, 0, r, "l")
	_patch(d, f, st, ["l.", "ll.", "dds", "s."] if fem else ["l.", "lls", "ddds", "ss"], 0, 18)
	_patch(d, f, st, ["ss", "s"], 0, 22)
	for r in range(4, 16):
		_put(d, f, st, 14, r, "s")
		_put(d, f, st, 15, r, "s")
	_patch(d, f, st, ["lllll", ".llll"], 6, 15)
	match int(a[6]):
		1: _patch(d, f, st, ["....sss", "..sssss", ".sssss", ".ssss", ".sss", ".ss"], 8, 19)
		2: _patch(d, f, st, [".lll", "llll", ".lll"], 7, 18)
	if fem:
		_patch(d, f, st, [".rrrr", "rrrrr", ".rrr"], 8, 17)
	for r in range(30, H):   # jaw line
		for c in range(20 - (r - 24) / 2 - 7, 16):
			_put(d, f, st, c, r, "s")
	_patch(d, f, st, ["sss", ".l"], 0, 29)
	# beard under the mouth
	for r in range(12, H):
		for c in 16:
			var b := "."
			match int(a[3]):
				1: b = "x" if r >= 21 and (c < 13 or r > 23) and not (r < 24 and c > 4 and c < 9) else "."
				2: b = "h" if (r >= 23 and r < 30 and c >= 5 and c < 7) or (r >= 23 and r < 25 and c < 7) or (r >= 29 and c < 6) else "."
				3: b = "h" if r >= 23 + (0 if c < 6 else maxi(0, 3 - (c - 6))) or (c > 12 and r > 10) or (c > 10 and r > 20) else "."
				4: b = "h" if (c > 13 and r > 11) or r + c / 3 > 34 or (c == 12 or c == 13) and r > 24 or (c == 0 and r > 29) else "."
				5: b = "h" if (r == 23 or r == 24) and c < 7 or (r == 25 and c == 6) else "."
				6: b = "h" if r >= 29 and r < 33 and c < 2 else "."
				7: b = "h" if c > 13 and r > 9 and r < 25 else "."
			_put(d, f, st, c, r, b)
	_patch(d, f, st, MOUTHS[a[2]], 0, 24)
	_patch(d, f, st, BROWS[a[1]], 2, 5, 1)
	_patch(d, f, st, BROWS[a[1]], 2, 4 if a[5] == 1 else 5, -1)
	_patch(d, f, st, EYES[a[0]], 3, 8)
	match int(a[4]):
		1: _patch(d, f, st, ["..gggggg", "gg......g", "..g.....ggggggg", "..g.....g", "...ggggg"], 0, 8)
		2: _patch(d, f, st, [".ggggggggg", "ggg......ggggggg", ".gg......g", ".gg......g", ".ggggggggg"], 0, 8)
		3: _patch(d, f, st, ["..gggggggg", "ggnnnnnnnggggggg", "..nnnnnnnn", "..nnnnnnnn", "...nnnnnn"], 0, 8)
