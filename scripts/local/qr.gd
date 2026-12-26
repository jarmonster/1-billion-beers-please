# A QR code for a short text (up to 53 bytes: the address of the controller page). Always version 3 (29x29), level L, mask 0.
extends RefCounted

const N := 29
const DATA := 55    # code words, then ECC for error correction
const ECC := 15
const FORMAT := 0b111011111000100   # level L, mask 0

static func image(text: String, border := 2) -> Image:
	var bytes := text.to_utf8_buffer()
	assert(bytes.size() <= 53)
	var bits := []
	_put(bits, 4, 4)
	_put(bits, bytes.size(), 8)
	for b: int in bytes:
		_put(bits, b, 8)
	_put(bits, 0, mini(4, DATA * 8 - bits.size()))
	while bits.size() % 8 != 0:
		bits.append(0)
	var words: Array[int] = []
	for i in range(0, bits.size(), 8):
		var w := 0
		for k in 8:
			w = w * 2 + int(bits[i + k])
		words.append(w)
	var pad := 0xEC
	while words.size() < DATA:
		words.append(pad)
		pad = 0xEC ^ 0x11 ^ pad
	words.append_array(_ecc(words))
	bits = []
	for w: int in words:
		_put(bits, w, 8)
	var m := {}   # Vector2i(column, row) -> dark?
	for c: Vector2i in [Vector2i(0, 0), Vector2i(N - 7, 0), Vector2i(0, N - 7)]:
		for y in range(-1, 8):
			for x in range(-1, 8):
				var p := c + Vector2i(x, y)
				if p.x >= 0 and p.y >= 0 and p.x < N and p.y < N:
					var r := maxi(absi(x - 3), absi(y - 3))
					m[p] = r != 2 and r != 4
	for y in range(-2, 3):
		for x in range(-2, 3):
			m[Vector2i(22 + x, 22 + y)] = maxi(absi(x), absi(y)) != 1
	for i in range(8, N - 8):
		m[Vector2i(i, 6)] = i % 2 == 0
		m[Vector2i(6, i)] = i % 2 == 0
	m[Vector2i(8, N - 8)] = true
	for i in 15:   # bit i, 0 = lowest
		var on := bool(FORMAT >> i & 1)
		var y := i if i < 6 else (i + 1 if i < 8 else N - 15 + i)
		m[Vector2i(8, y)] = on
		var x := N - 1 - i if i < 8 else (7 if i == 8 else 14 - i)
		m[Vector2i(x, 8)] = on
	var at := 0
	var up := true
	var col := N - 1
	while col > 0:
		if col == 6:
			col -= 1
		for k in N:
			var row := N - 1 - k if up else k
			for dx in 2:
				var p := Vector2i(col - dx, row)
				if not m.has(p):
					var bit: bool = at < bits.size() and bits[at] == 1
					m[p] = bit != ((p.x + p.y) % 2 == 0)
					at += 1
		up = not up
		col -= 2
	var img := Image.create(N + border * 2, N + border * 2, false, Image.FORMAT_RGB8)
	img.fill(Color.WHITE)
	for p: Vector2i in m:
		if m[p]:
			img.set_pixelv(p + Vector2i.ONE * border, Color.BLACK)
	return img

static func _put(bits: Array, v: int, n: int) -> void:
	for i in range(n - 1, -1, -1):
		bits.append(v >> i & 1)

static func _mul(a: int, b: int) -> int:
	var r := 0
	while b > 0:
		if b & 1:
			r ^= a
		a = (a << 1) ^ (0x11D if a & 0x80 else 0)
		b >>= 1
	return r

static func _ecc(words: Array[int]) -> Array[int]:
	var gen: Array[int] = [1]
	var root := 1
	for i in ECC:
		var next: Array[int] = []
		next.resize(gen.size() + 1)
		next.fill(0)
		for k in gen.size():
			next[k] ^= gen[k]
			next[k + 1] ^= _mul(gen[k], root)
		gen = next
		root = _mul(root, 2)
	var rest: Array[int] = words.duplicate()
	for i in ECC:
		rest.append(0)
	for i in words.size():
		var f := rest[i]
		for k in gen.size():
			rest[i + k] ^= _mul(gen[k], f)
	return rest.slice(words.size())
