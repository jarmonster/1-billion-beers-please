# Base of a storm cloud design. One object per sign; `b` is the sign (thought_bubble.gd): its place `b.corner` (upper left, whole
# px), `b.crown`, `b.rank`, `b.urgency`, the clock `b._t`, `b._popping` (s since it was served, else -1), `b.flash()`.
# Pictures come from bake() once for all signs.
extends RefCounted

const Kit = preload("res://scripts/jobs/clouds/kit.gd")

static var _baked := {}      # script path -> {name: Texture2D}

var pop_t := 0.5
var pics := {}

func _init() -> void:
	var key: String = (get_script() as Script).resource_path
	if not _baked.has(key):
		var made := {}
		var images := bake()
		for n: String in images:
			made[n] = ImageTexture.create_from_image(images[n])
		_baked[key] = made
	pics = _baked[key]

# ---------- a design overrides these ----------

func bake() -> Dictionary:      # name -> Image
	return {}

func studio(_host: Node, _stage: Callable) -> Dictionary:   # viewports of its own (3D)
	return {}

func build(_b: Node) -> void:   # nodes of its own
	pass

func box(_b: Node) -> Vector2:   # px, the tail's room at the bottom included
	return Vector2(44, 40)

func paint(_b: Node, _pen: Node2D) -> void:
	pass

func paint_rain(_b: Node, _pen: Node2D) -> void:   # under all signs
	pass

# ---------- helpers ----------

func put(pen: Node2D, what: String, at: Vector2, mod := Color.WHITE) -> void:
	pen.draw_texture(pics[what], at.round(), mod)

func put_mid(pen: Node2D, tex: Texture2D, mid: Vector2, scale := 1.0, mod := Color.WHITE) -> void:
	var size := tex.get_size()
	if is_equal_approx(scale, 1.0):
		pen.draw_texture(tex, (mid - size * 0.5).round(), mod)
	else:
		pen.draw_texture_rect(tex, Rect2((mid - size * scale * 0.5).round(), (size * scale).round()), false, mod)

# Appearing: 0..1 with one overshoot; the tail comes first.
func grow(b: Node) -> float:
	var age: float = b._t - b._born - 0.08
	if age >= 0.24:
		return 1.0
	var k := maxf(age, 0.0) / 0.24 - 1.0
	return maxf(1.0 + k * k * (2.7 * k + 1.7), 0.05)

# The point of `body` the tail runs to, coming from the head.
func near(b: Node, body: Rect2) -> Vector2:
	var head: Vector2 = b.crown
	var c := body.get_center()
	if head.y >= body.end.y - 2.0:
		return Vector2(clampf(head.x, c.x - body.size.x * 0.25, c.x + body.size.x * 0.25), body.end.y)
	return Vector2(body.end.x if head.x > c.x else body.position.x, clampf(head.y, c.y, body.end.y - 3.0))

func shiver(b: Node) -> float:   # the last stretch: it trembles
	return (1.0 if int(b._t * 18.0) % 2 == 0 else -1.0) if b.urgency > 0.82 and b._popping < 0.0 else 0.0

func wet(b: Node) -> float:
	return clampf((b.urgency - b.RAIN_AT) / (1.0 - b.RAIN_AT), 0.0, 1.0)

# Falling things at `xs` (px from `mid`), from `y0` down to the heads and shoulders under the sign.
# `drop`: func(pen, x, y, y_end, p 0..1).
func rain(b: Node, pen: Node2D, mid: float, y0: float, xs: Array, streak: float, drop: Callable) -> void:
	if b._popping >= 0.0 or b.urgency < b.RAIN_AT:
		return
	for i in xs.size():
		var x := roundf(mid + (xs[i] as float))
		var from: float = b.under_hud(x, y0)
		var to: float = b.rain_end(x, from, i)
		var room := to - from
		if room < streak + 2.0:
			continue
		var p := fposmod(b._fall / maxf(room, 24.0) + i * 0.618, 1.0)
		drop.call(pen, x, roundf(from + p * (room - streak)), roundf(to), p)
