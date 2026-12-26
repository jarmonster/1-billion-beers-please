# What fire_edge.gd (and any other hot screen edge) is built on: set_streak(n): from 2 in a row, full strength from 6, `flare`
# 1 -> 0 on every hit, a miss runs `out` up to _out_time(). off(): gone at once, also when the parent is disabled.
# A design fills _update(dt) and calls spawn() for its loose bits.
extends ColorRect

enum { SPARK, EMBER, ASH }

const FLARE_T := 0.45
const MAX_BITS := 70
const GLOW := [Color(1.0, 0.95, 0.7), Color(1.0, 0.75, 0.2), Color(1.0, 0.45, 0.06), Color(0.8, 0.16, 0.03), Color(0.4, 0.05, 0.04)]
const ASHES := [Color(0.16, 0.13, 0.13), Color(0.3, 0.27, 0.26), Color(0.42, 0.39, 0.37)]
# for the shaders: value noise, two octaves of it, the 4x4 ordered dither (0..1)
const LIB := """
float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	return 0.65 * noise(p) + 0.35 * noise(p * 2.1 + 17.3);
}
float bayer(vec2 p) {
	ivec2 i = ivec2(p) % 4;
	int a = i.x ^ i.y;
	return (float(((a & 1) << 3) | ((i.y & 1) << 2) | (a & 2) | ((i.y & 2) >> 1)) + 0.5) / 16.0;
}
"""

var streak := 0
var level := 0.0    # 0..1 (6 in a row and on), eased
var flare := 0.0
var out := -1.0     # s since the miss, -1 = none
var time := 0.0
var mat := ShaderMaterial.new()
var _bits: Array[Dictionary] = []
var _over := Control.new()

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	material = mat
	_over.set_anchors_preset(PRESET_FULL_RECT)
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_bits)
	add_child(_over)
	off()

func set_streak(n: int) -> void:
	if n == streak:
		return
	if n >= 2:
		if not visible or out >= 0.0:
			level = 0.0
			_lit()
		if n > streak:
			flare = 1.0
			_hit(n)
		out = -1.0
		visible = true
	elif streak >= 2:
		out = 0.0
		flare = 0.0
		_miss()
	streak = n

func off() -> void:
	streak = 0
	out = -1.0
	flare = 0.0
	level = 0.0
	_bits.clear()
	visible = false

func target() -> float:
	return clampf((streak - 1) / 5.0, 0.0, 1.0)

func _process(dt: float) -> void:
	if not visible:
		return
	time += dt
	flare = maxf(flare - dt / FLARE_T, 0.0)
	if out >= 0.0:
		out += dt
		if out >= _out_time():
			off()
			return
	else:
		level = move_toward(level, target(), dt * maxf(absf(target() - level) * 5.0, 0.1))
	_update(dt)
	for i in range(_bits.size() - 1, -1, -1):
		var b := _bits[i]
		b.age += dt
		if b.age >= b.life:
			_bits.remove_at(i)
			continue
		var v: Vector2 = b.vel
		b.pos += (v + Vector2(sin(b.age * b.wob + b.seed) * b.sway, 0.0)) * dt
	_over.queue_redraw()

func spawn(kind: int, at: Vector2, vel: Vector2, life: float, px := 1) -> void:
	if _bits.size() >= MAX_BITS:
		return
	_bits.append({"kind": kind, "pos": at, "vel": vel, "life": life, "age": 0.0, "px": px, "seed": randf() * TAU,
		"wob": randf_range(3.0, 7.0), "sway": randf_range(6.0, 22.0)})

func _draw_bits() -> void:
	_over.draw_set_transform(Vector2(0, maxf(size.y - 240.0, 0.0)))   # they rise from the bottom edge (tall pane: lower)
	for b in _bits:
		var k: float = b.age / b.life
		var at := (b.pos as Vector2).floor()
		var px: int = b.px
		if b.kind == ASH:
			# a flake turns as it drifts: flat, on its edge, flat
			var turn := int(b.age * 7.0 + b.seed) % 3
			var c: Color = ASHES[(turn + int(b.seed * 3.0)) % 3]
			if k > 0.8 and int(at.x + at.y) % 2 == 0:
				continue
			var s := Vector2(px + 1, px) if turn == 0 else (Vector2(px, px) if turn == 1 else Vector2(px, px + 1))
			_over.draw_rect(Rect2(at, s), c)
			if k < 0.35 and int(b.seed * 10.0) % 2 == 0:
				_over.draw_rect(Rect2(at, Vector2.ONE), GLOW[2])
			continue
		var c: Color = GLOW[mini(int(k * GLOW.size()), GLOW.size() - 1)]
		if k > 0.5 and sin(b.age * 40.0 + b.seed) > 0.5:
			continue   # flickers before it dies
		if px > 1 and k < 0.6:
			_over.draw_rect(Rect2(at - Vector2.ONE, Vector2(px + 2, px + 2)), Color(1.0, 0.35, 0.05, 0.22))
		_over.draw_rect(Rect2(at, Vector2(px, px)), c)
		if b.kind == SPARK and k < 0.6:   # a short tail
			_over.draw_rect(Rect2((at - (b.vel as Vector2).normalized() * 2.0).floor(), Vector2(px, px)), GLOW[mini(int(k * 5.0) + 2, 4)])

# ---------- for the designs ----------

func _out_time() -> float:
	return 0.8

func _lit() -> void:
	pass

func _hit(_n: int) -> void:
	pass

func _miss() -> void:
	pass

func _update(_dt: float) -> void:
	pass

func _notification(what: int) -> void:
	if what == NOTIFICATION_DISABLED:
		off()
