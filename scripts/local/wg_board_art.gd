# The six pages of the WG board: a line by line port of docs/designs/wg_board_c.html (design C, 320x400). Names as there.
extends "res://scripts/local/wg_board_pen.gd"

const BLUE := "1a40bf"
const RED := "cc1f1a"
const INK := "26262f"
const BOARD := "f1f2ee"
const PALE := "cfd3dd"
const FAINT := "34353d"
const SKIN := "d9a07a"
const SKIN2 := "a86f50"
const P1 := "e8b23a"
const P2 := "3fb6d6"
# game picture: tiny first person view
const VX := 20.0
const VY := 40.0
const VW := 280.0
const VH := 148.0
# phone: body, screen, half line, upper right field
const PX := 8.0
const PY := 250.0
const PW := 304.0
const PH := 127.0
const SX := 16.0
const SY := 255.0
const SW := 288.0
const SH := 117.0
const MID := SX + SW / 2.0
const UR := SH / 2.0 - 4.0
const REST_L := Vector2(70, 352)
const REST_R := Vector2(250, 352)

var PAGES: Array = []
var durs: Array[float] = []
# where the sections lie (squeezed together when the picture is lower than the design): game picture, word, sub, signs and phone, footer
var dg := 0.0
var dw := 0.0
var ds := 0.0

static func ease_(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)

static func ramp(t: float, a: float, b: float) -> float:
	return ease_((t - a) / (b - a))

# ---------- tiny first person view ----------

# camera {x,z,yaw,bob}; world x right, z forward, y up, eye at 1.5
func _quad(cam: Array, pts: Array, c: String) -> void:
	var v: Array[Vector3] = []
	var s := sin(cam[2])
	var co := cos(cam[2])
	for p: Vector3 in pts:
		var dx: float = p.x - cam[0]
		var dz: float = p.z - cam[1]
		v.append(Vector3(dx * co - dz * s, p.y - 1.5 + cam[3], dx * s + dz * co))
	var out: Array = []
	var near := 0.15
	for i in v.size():
		var a := v[i]
		var b := v[(i + 1) % v.size()]
		if a.z >= near:
			out.append(_scr(a))
		if (a.z >= near) != (b.z >= near):
			var k := (near - a.z) / (b.z - a.z)
			out.append(_scr(Vector3(lerpf(a.x, b.x, k), lerpf(a.y, b.y, k), near)))
	if out.size() > 2:
		P(out, c)

func _scr(q: Vector3) -> Vector2:
	var f := 150.0 / q.z
	return Vector2(VX + VW / 2.0 + q.x * f, VY + VH * 0.42 - q.y * f)

func _wallz(cam: Array, x1: float, x2: float, y1: float, y2: float, z: float, c: String) -> void:
	_quad(cam, [Vector3(x1, y1, z), Vector3(x2, y1, z), Vector3(x2, y2, z), Vector3(x1, y2, z)], c)

func _wallx(cam: Array, x: float, y1: float, y2: float, z1: float, z2: float, c: String) -> void:
	_quad(cam, [Vector3(x, y1, z1), Vector3(x, y1, z2), Vector3(x, y2, z2), Vector3(x, y2, z1)], c)

func room(x: float, z: float, yaw: float, bob := 0.0) -> void:
	var cam := [x, z, yaw, bob]
	R(VX, VY, VW, VH, "57525f")
	var w := 2.4
	var far := 6.0
	var b := -2.0
	_quad(cam, [Vector3(-w, 2.7, b), Vector3(w, 2.7, b), Vector3(w, 2.7, far), Vector3(-w, 2.7, far)], "8d8a80")
	_quad(cam, [Vector3(-w, 0, b), Vector3(w, 0, b), Vector3(w, 0, far), Vector3(-w, 0, far)], "6e4c34")
	for i in range(-3, 4):
		_quad(cam, [Vector3(i * 0.65, 0, b), Vector3(i * 0.65 + 0.03, 0, b), Vector3(i * 0.65 + 0.03, 0, far), Vector3(i * 0.65, 0, far)], "5a3c29")
	_wallz(cam, -w, w, 0, 2.7, far, "b5ab8c")
	_wallx(cam, -w, 0, 2.7, b, far, "968d74")
	_wallx(cam, w, 0, 2.7, b, far, "a1987d")
	_wallz(cam, -1.6, -0.6, 0, 2.1, far - 0.01, "5d3f2a")
	_wallz(cam, -0.75, -0.68, 1, 1.08, far - 0.02, "d8c46a")
	_wallz(cam, 0.3, 1.7, 1.1, 2.1, far - 0.01, "c9ccd2")
	_wallz(cam, 0.36, 1.64, 1.16, 2.04, far - 0.02, "f4f6f4")
	_wallz(cam, 0.55, 1.4, 1.75, 1.8, far - 0.03, BLUE)
	_wallz(cam, 0.55, 1.1, 1.45, 1.49, far - 0.03, RED)
	_wallx(cam, -w + 0.01, 1.2, 1.9, 2.2, 3.4, "c2587a")
	_wallx(cam, w - 0.01, 1.1, 1.9, 1.4, 2.6, "4f8f9e")
	_wallx(cam, w - 0.01, 0, 2.1, 3.8, 4.8, "4b3324")

func person(x: float, feet: float, h: float, shirt: String, lean := 0.0, open := false, hair := "3a2618") -> void:
	var u := h / 40.0
	R(x - 6 * u, feet - 14 * u, 5 * u, 14 * u, "2b2f45")
	R(x + 1 * u, feet - 14 * u, 5 * u, 14 * u, "2b2f45")
	R(x - 8 * u, feet - 29 * u, 16 * u, 16 * u, shirt)
	R(x - 11 * u, feet - 28 * u, 3 * u, 13 * u, shirt)
	R(x + 8 * u, feet - 28 * u, 3 * u, 13 * u, shirt)
	var hx := x + lean * u
	R(hx - 6 * u, feet - 40 * u, 12 * u, 11 * u, SKIN)
	R(hx - 6 * u, feet - 41 * u, 12 * u, 3 * u, hair)
	R(hx - 4 * u, feet - 36 * u, 2 * u, 2 * u, INK)
	R(hx + 2 * u, feet - 36 * u, 2 * u, 2 * u, INK)
	R(hx - 3 * u, feet - 32 * u, 6 * u, (2.0 if open else 1.0) * u, "7a2f2a")

func bottle(x: float, y: float, s: float, ang := 0.0, level := -1.0) -> void:
	save()
	translate(rnd(x), rnd(y))
	rotate(ang)
	scale(s)
	R(-5, -14, 10, 26, "3d6b2a")
	R(-2, -23, 5, 10, "3d6b2a")
	R(-3, -25, 7, 3, "e8d36a")
	R(-5, -5, 10, 9, "e9e2c8")
	R(-3, -2, 6, 3, RED)
	if level >= 0.0:
		R(6, -12, 2, 22, "0006")
		R(6, -12 + 22 * (1 - level), 2, 22 * level, "ffe27a")
	restore()

# hand coming from below, at the point where it holds
func hand(x: float, y: float, flip := false) -> void:
	var d := -1.0 if flip else 1.0
	L(x + 6 * d, y + 8, x + 34 * d, VY + VH + 30, SKIN2, 20)
	L(x + 6 * d, y + 8, x + 34 * d, VY + VH + 30, SKIN, 17)
	RR(x - 10, y - 2, 20, 15, 5, SKIN)
	L(x - 7, y + 3, x + 7, y + 3, SKIN2, 1)
	L(x - 7, y + 7, x + 7, y + 7, SKIN2, 1)

func dot() -> void:
	R(VX + VW / 2 - 1, VY + VH * 0.5 - 1, 3, 3, "fff")

func banner(s: String, c := "fff") -> void:
	var w := s.length() * 6.0 - 1.0 + 12.0
	R(VX + VW / 2 - w / 2, VY + 6, w, 13, "111c")
	T(s, VX + VW / 2, VY + 9, c, 1, "c")

func crate(x: float, y: float, s: float) -> void:
	R(x - 22 * s, y - 20 * s, 44 * s, 22 * s, RED)
	R(x - 18 * s, y - 16 * s, 36 * s, 5 * s, "6e120f")
	for i in range(-2, 3):
		R(x + i * 8 * s - 2 * s, y - 27 * s, 4 * s, 8 * s, "3d6b2a")

func panel(x: float, y: float, w: float, h: float) -> void:
	R(x - 2, y - 2, w + 4, h + 4, "777b86")
	R(x, y, w, h, "15161b")

func cig(x: float, y: float, t: float) -> void:
	R(x - 2, y - 20, 4, 18, "eee")
	R(x - 2, y - 4, 4, 6, "d98a3a")
	R(x - 2, y - 22, 4, 3, "ff6a2a")
	for i in 4:
		var k := fmod(t * 0.8 + i * 0.25, 1.0)
		var a := alpha
		alpha *= clampf(0.7 - k * 0.7, 0.0, 1.0)
		R(x + sin(k * 7) * 4, y - 24 - k * 26, 3, 3, "e6e6eb")
		alpha = a

# ---------- phone, thumbs, signs ----------

# a touch: {h: "L"|"R", a: Vector2, b: Vector2 (optional), t0, t1, mt (optional)} in screen pixels
func _touch_pos(tc: Dictionary, t: float) -> Vector2:
	var k := ease_((t - tc.t0) / (tc.get("mt", tc.t1) - tc.t0)) if tc.has("b") else 0.0
	var a: Vector2 = tc.a
	return a.lerp(tc.get("b", a), k)

func _thumb_at(list_: Array, h: String, t: float, rest: Vector2) -> Dictionary:
	var prev_t := -9.0
	var prev_p := rest
	var next: Dictionary = {}
	for c: Dictionary in list_:
		if c.h != h:
			continue
		if t >= c.t0 and t <= c.t1:
			return {"p": _touch_pos(c, t), "down": true}
		if c.t1 < t:
			prev_t = c.t1
			prev_p = c.get("b", c.a)
		elif next.is_empty():
			next = c
	if not next.is_empty() and t > next.t0 - 0.4:
		var from := prev_p if t - prev_t < 0.4 else rest
		var k := ramp(t, next.t0 - 0.4, next.t0)
		var to: Vector2 = next.a
		return {"p": Vector2(lerpf(from.x, to.x, k), lerpf(from.y, to.y, k) + sin(k * PI) * -7), "down": false}
	return {"p": prev_p.lerp(rest, ramp(t, prev_t, prev_t + 0.4)), "down": false}

func _thumb(st: Dictionary, h: String) -> void:
	var x: float = st.p.x
	var y: float = st.p.y + (0.0 if st.down else -3.0)
	var d := -1.0 if h == "L" else 1.0
	var bx := -6.0 if h == "L" else 326.0
	var by := 410.0
	# the tip is at x,y; the knuckle sits towards the corner
	var dx := bx - x
	var dy := by - y
	var n := Vector2(dx, dy).length()
	var tx := x + dx / n * 8
	var ty := y + dy / n * 8
	var kx := lerpf(tx, bx, 0.45) + d * -2
	var ky := lerpf(ty, by, 0.45) - 8
	alpha = 1.0 if st.down else 0.82
	L(bx, by, kx, ky, "6d4430", 33)
	L(kx, ky, tx, ty, "6d4430", 23)
	L(bx, by, kx, ky, SKIN, 30)
	L(kx, ky, tx, ty, SKIN, 20)
	save()
	translate(tx, ty)
	rotate(atan2(dy, dx))
	RR(-7, -5, 13, 10, 5, "f0c4a8")
	restore()
	alpha = 1.0

func arrow_head(x: float, y: float, ang: float, c: String) -> void:
	P([Vector2(x + cos(ang) * 8, y + sin(ang) * 8), Vector2(x + cos(ang + 2.4) * 7, y + sin(ang + 2.4) * 7),
		Vector2(x + cos(ang - 2.4) * 7, y + sin(ang - 2.4) * 7)], c)

func _touch_mark(c: Dictionary, t: float) -> void:
	if t < c.t0 or t > c.t1 + 0.35:
		return
	var fade: float = 1.0 - (t - c.t1) / 0.35 if t > c.t1 else 1.0
	var p := _touch_pos(c, minf(t, c.t1))
	alpha = clampf(fade, 0.0, 1.0)
	var a: Vector2 = c.a
	var b: Vector2 = c.get("b", a)
	if a.distance_to(b) > 4:
		var ang := (b - a).angle()
		L(a.x, a.y, p.x, p.y, "8fa6ff", 5)
		O(a.x, a.y, 5, "8fa6ff", 2)
		arrow_head(b.x + cos(ang) * 14, b.y + sin(ang) * 14, ang, "8fa6ff")
	var age: float = t - c.t0
	if age < 0.45:
		alpha = clampf(1 - age / 0.45, 0.0, 1.0) * clampf(fade, 0.0, 1.0)
		O(p.x, p.y, 10 + age * 40, "ffffff", 2)
	alpha = 1.0

func chevron(x: float, y: float, ang: float, s: float, c: String) -> void:
	save()
	translate(x, y)
	rotate(ang)
	P([Vector2(0, -s), Vector2(s * 1.3, s * 0.6), Vector2(s * 0.5, s * 0.6), Vector2(0, -s * 0.15), Vector2(-s * 0.5, s * 0.6), Vector2(-s * 1.3, s * 0.6)], c)
	restore()

func _down_on(touches: Array, h: String, t: float, upper := -1) -> bool:
	for c: Dictionary in touches:
		if c.h == h and t >= c.t0 and t <= c.t1:
			if upper < 0 or not c.has("b") and (c.a.y < SY + SH / 2) == (upper == 1):
				return true
	return false

func phone(mode: String, t: float, touches: Array, hl: String) -> void:
	RR(PX, PY, PW, PH, 14, "3b3d47")
	RR(PX + 2, PY + 2, PW - 4, PH - 4, 12, "000")
	RR(SX, SY, SW, SH, 8, "101116")
	save()
	clip(SX, SY, SW, SH)
	if mode == "list":
		var top := _down_on(touches, "L", t, 1)
		var bot := _down_on(touches, "L", t, 0)
		RR(SX + 5, SY + 5, SW / 2 - 10, SH / 2 - 7, 7, "e8eaf0" if top else "262832")
		RR(SX + 5, SY + SH / 2 + 2, SW / 2 - 10, SH / 2 - 7, 7, "e8eaf0" if bot else "262832")
		chevron(SX + 76, SY + SH / 4 + 2, 0, 13, INK if top else PALE)
		T("UP", SX + 96, SY + SH / 4 - 6, INK if top else PALE, 2)
		chevron(SX + 70, SY + SH * 0.75 - 2, PI, 13, INK if bot else PALE)
		T("DOWN", SX + 89, SY + SH * 0.75 - 6, INK if bot else PALE, 2)
	else:
		L(MID, SY + 6, MID, SY + SH - 6, FAINT, 1)
	if mode == "house" or mode == "list":
		var pulse := 0.5 + 0.5 * sin(t * 5)
		if hl == "ur":
			alpha = 0.16 + 0.1 * pulse
			RR(MID + 5, SY + 4, SW / 2 - 9, UR, 9, "e8b23a")
			alpha = 1.0
			dashed(MID + 5.5, SY + 4.5, SW / 2 - 10, UR - 1, 9, P1, 2, 6, 3, mode != "list")
			T("SWIPE HERE", MID + 12, SY + 11, P1, 1)
		else:
			RR(MID + 5.5, SY + 4.5, SW / 2 - 10, UR - 1, 9, FAINT, 1)
		R(MID - 11, SY + 3, 22, 14, "2c2e38")
		R(MID - 4, SY + 6, 3, 8, PALE)
		R(MID + 2, SY + 6, 3, 8, PALE)
	if mode == "fight":
		T("LEFT", SX + SW / 4, SY + 10, "4a4d5a", 2, "c")
		T("RIGHT", MID + SW / 4, SY + 10, "4a4d5a", 2, "c")
		R(MID - 11, SY + 3, 22, 12, "2c2e38")
		R(MID - 4, SY + 5, 3, 8, PALE)
		R(MID + 2, SY + 5, 3, 8, PALE)
	restore()
	for c: Dictionary in touches:
		_touch_mark(c, t)
	save()
	clip(6, PY - 6, 308, PY + PH + 1 - (PY - 6))
	_thumb(_thumb_at(touches, "L", t, Vector2(34, 355) if mode == "list" else REST_L), "L")
	_thumb(_thumb_at(touches, "R", t, REST_R), "R")
	restore()

# small signs, 16x16 around x,y
func sign_(k: String, x: float, y: float, c: String) -> void:
	var up := -PI / 2
	match k:
		"drag":
			O(x - 3, y + 2, 3, c, 2)
			L(x - 1, y, x + 4, y - 5, c, 2)
			arrow_head(x + 3, y - 4, -0.8, c)
		"run":
			arrow_head(x - 3, y, 0, c)
			arrow_head(x + 5, y, 0, c)
		"look":
			L(x - 5, y, x + 5, y, c, 2)
			arrow_head(x - 3, y, PI, c)
			arrow_head(x + 3, y, 0, c)
		"tap":
			C(x, y, 3, c)
			O(x, y, 7, c, 1)
		"hold":
			C(x, y, 5, c)
			O(x, y, 8, c, 1)
			R(x - 2, y - 2, 4, 4, BOARD)
		"up":
			L(x, y + 6, x, y - 3, c, 2)
			arrow_head(x, y - 1, up, c)
		"down":
			L(x, y - 6, x, y + 3, c, 2)
			arrow_head(x, y + 1, -up, c)
		"left":
			L(x + 6, y, x - 3, y, c, 2)
			arrow_head(x - 1, y, PI, c)
		"both":
			C(x - 5, y, 3, c)
			C(x + 5, y, 3, c)
			R(x - 1, y - 8, 2, 5, c)
		"wild":
			C(x - 4, y + 3, 2, c)
			C(x + 4, y - 3, 2, c)
			C(x + 4, y + 4, 2, c)
			C(x - 4, y - 4, 2, c)
		"btnup":
			chevron(x, y, 0, 6, c)
		"btndown":
			chevron(x, y, PI, 6, c)
		"scroll":
			L(x, y - 3, x, y + 3, c, 2)
			arrow_head(x, y - 2, up, c)
			arrow_head(x, y + 2, -up, c)

# ---------- the pages ----------

static func _xy(u: float, v: float) -> Vector2:
	return Vector2(SX + u * SW, SY + v * SH)

static func _tap(h: String, u: float, v: float, t0: float) -> Dictionary:
	return {"h": h, "a": _xy(u, v), "t0": t0, "t1": t0 + 0.16}

static func _swipe(h: String, u: float, v: float, u2: float, v2: float, t0: float, t1 := -1.0) -> Dictionary:
	return {"h": h, "a": _xy(u, v), "b": _xy(u2, v2), "t0": t0, "t1": t1 if t1 >= 0.0 else t0 + 0.35}

static func _hold(h: String, u: float, v: float, t0: float, t1: float) -> Dictionary:
	return {"h": h, "a": _xy(u, v), "t0": t0, "t1": t1}

static func _move(h: String, u: float, v: float, u2: float, v2: float, t0: float, mt: float, t1: float) -> Dictionary:
	var c := _swipe(h, u, v, u2, v2, t0, t1)
	c["mt"] = mt
	return c

func _stick(t: float, c: Dictionary) -> void:
	if t < c.t0 or t > c.t1:
		return
	var p := _touch_pos(c, t)
	O(c.a.x, c.a.y, 24, "8b91a5", 2)
	C(p.x, p.y, 9, "cfd3dd88")

func _table_scene() -> void:
	room(0, 0, 0)
	R(VX + 70, VY + 92, 140, 8, "8a6140")
	R(VX + 82, VY + 100, 8, 48, "5d3f2a")
	R(VX + 190, VY + 100, 8, 48, "5d3f2a")

static func _step(word: String, sub: String, icon: String, dur: float, mode: String, touch: Array, game: Callable, more := {}) -> Dictionary:
	var s := {"word": word, "sub": sub, "sign": icon, "dur": dur, "mode": mode, "touch": touch, "game": game}
	s.merge(more)
	return s

func _init() -> void:
	super()
	var walk_t := _move("L", 0.25, 0.8, 0.25, 0.64, 0.5, 1.0, 2.7)
	var run_t := _move("L", 0.25, 0.84, 0.25, 0.36, 0.5, 0.9, 2.5)
	var look_t := _move("R", 0.66, 0.8, 0.88, 0.7, 0.5, 1.9, 2.4)
	var wild: Array = []
	for i in 9:
		wild.append(_tap("R" if i % 2 else "L", (0.7 if i % 2 else 0.2) + (i * 37 % 10) / 100.0, 0.45 + (i * 53 % 40) / 100.0, 0.6 + i * 0.22))
	var ur := {"hl": "ur"}
	var down := [_swipe("R", 0.77, 0.14, 0.77, 0.38, 0.8)]
	PAGES = [
		{"name": "WALK AND LOOK", "steps": [
			_step("WALK", "DRAG ON THE LEFT HALF", "drag", 3.2, "house", [walk_t], _walk, {"extra": _stick.bind(walk_t)}),
			_step("RUN", "DRAG ALL THE WAY OUT", "run", 3.0, "house", [run_t], _run, {"extra": _stick.bind(run_t)}),
			_step("LOOK", "DRAG LOW ON THE RIGHT HALF", "look", 3.2, "house", [look_t], _look)]},
		{"name": "TAP", "steps": [
			_step("TAKE", "TAP THE RIGHT HALF", "tap", 2.6, "house", [_tap("R", 0.74, 0.72, 0.7)], _take),
			_step("DRINK", "DRINK IN HAND: TAP. CIGARETTE: SMOKE", "tap", 3.4, "house", [_tap("R", 0.74, 0.72, 0.6)], _drink),
			_step("GIVE", "TAP AT SOMEBODY WHO WANTS IT", "tap", 3.0, "house", [_tap("R", 0.74, 0.72, 0.9)], _give),
			_step("CLINK", "TAP AT YOUR FRIEND", "tap", 2.8, "house", [_tap("R", 0.74, 0.72, 0.8)], _clink),
			_step("HOLD STILL", "RIGHT HALF: KEEPS SCRUBBING", "hold", 3.8, "house", [_hold("R", 0.74, 0.72, 0.5, 3.1)], _scrub)]},
		{"name": "SWIPES", "steps": [
			_step("PHONE", "UPPER RIGHT: SWIPE UP", "up", 3.0, "house", [_swipe("R", 0.77, 0.38, 0.77, 0.14, 0.7)], _phone_out, ur),
			_step("POCKET", "UPPER RIGHT: SWIPE DOWN", "down", 3.0, "house", down, _pocket, ur),
			_step("PUT DOWN", "CRATE, EMPTY BOTTLE OR FULL POCKET", "down", 3.2, "house", down, _put_down, ur),
			_step("POCKETS", "EMPTY HANDS: SWIPE DOWN OPENS THEM", "down", 3.0, "house", down, _pockets, ur)]},
		{"name": "PHONE OR POCKETS OPEN", "steps": [
			_step("DOWN", "ONE STEP PER PRESS", "btndown", 2.6, "list", [_tap("L", 0.11, 0.8, 0.6), _tap("L", 0.11, 0.8, 1.5)], _step_down),
			_step("KEEP HELD", "KEEPS GOING, THEN FASTER", "hold", 3.6, "list", [_hold("L", 0.11, 0.8, 0.5, 2.8)], _held),
			_step("UP", "THE UPPER BUTTON", "btnup", 2.6, "list", [_tap("L", 0.11, 0.3, 0.6), _tap("L", 0.11, 0.3, 1.5)], _step_up),
			_step("OK", "TAP THE RIGHT HALF: TAKE IT", "tap", 2.6, "list", [_tap("R", 0.74, 0.7, 0.8)], _ok),
			_step("BACK", "RIGHT SIDE, SWIPE LEFT", "left", 2.8, "list", [_swipe("R", 0.88, 0.7, 0.6, 0.7, 0.8, 1.15)], _back, {"extra": _back_flash}),
			_step("CHANGE", "PAUSE MENU: SWIPE SIDEWAYS ON THE RIGHT", "look", 3.4, "list", [_swipe("R", 0.64, 0.66, 0.86, 0.66, 0.6), _swipe("R", 0.86, 0.66, 0.64, 0.66, 2.0)], _change),
			_step("SCROLL", "DRAG UP OR DOWN, START LOW RIGHT", "scroll", 3.4, "list", [_swipe("R", 0.74, 0.88, 0.74, 0.3, 0.6, 2.4)], _scroll),
			_step("PUT AWAY", "UPPER RIGHT: SWIPE DOWN", "down", 2.8, "list", down, _put_away, ur)]},
		{"name": "FIGHT", "steps": [
			_step("PUNCH", "TAP LEFT OR RIGHT: BODY", "tap", 3.0, "fight", [_tap("L", 0.25, 0.62, 0.6), _tap("R", 0.75, 0.62, 1.7)], _punch),
			_step("HEAD PUNCH", "SWIPE UP ON THAT HALF", "up", 3.0, "fight", [_swipe("L", 0.25, 0.8, 0.25, 0.4, 0.55, 0.8), _swipe("R", 0.75, 0.8, 0.75, 0.4, 1.7, 1.95)], _head),
			_step("DODGE", "SWIPE SIDEWAYS, EITHER HALF", "look", 3.2, "fight", [_swipe("L", 0.34, 0.66, 0.12, 0.66, 0.6), _swipe("R", 0.66, 0.66, 0.88, 0.66, 2.0)], _dodge),
			_step("BLOCK", "SWIPE DOWN AND STAY", "down", 3.4, "fight", [_move("R", 0.75, 0.4, 0.75, 0.82, 0.5, 0.8, 2.8)], _block),
			_step("STAR PUNCH", "BOTH THUMBS TAP AT ONCE", "both", 3.0, "fight", [_tap("L", 0.25, 0.62, 0.8), _tap("R", 0.75, 0.62, 0.8)], _star_punch),
			_step("GET UP", "KNOCKED DOWN: TAP WILDLY", "wild", 3.6, "fight", wild, _get_up)]},
		{"name": "QUICK LOBBY", "steps": [
			_step("BAR", "TAP: SOLO SHIFT, GUESTS COME", "tap", 3.2, "house", [_tap("R", 0.74, 0.72, 0.6)], _bar_solo),
			_step("DUO", "YOUR FRIEND TAPS THE BAR TOO", "tap", 3.2, "house", [_tap("R", 0.74, 0.72, 0.5)], _bar_duo, {"friend": true}),
			_step("LEAVE BAR", "UPPER RIGHT: SWIPE DOWN", "down", 3.2, "house", [_swipe("R", 0.77, 0.14, 0.77, 0.38, 0.6)], _bar_leave, ur),
			_step("SHOT TABLE", "PLAYER 1 PICKS: THE NIGHT STARTS", "tap", 5.6, "house", [_tap("R", 0.74, 0.72, 0.5), _tap("L", 0.11, 0.8, 1.7), _tap("R", 0.74, 0.7, 2.8)], _shot_table, {"list_from": 0.85})]},
	]
	for pg: Dictionary in PAGES:
		var sum := 0.0
		for s: Dictionary in pg.steps:
			sum += s.dur
		durs.append(sum)

# page 1
func _walk(t: float) -> void:
	var k := clampf((t - 0.6) / 2.1, 0.0, 1.0)
	room(0, k * 1.6, 0, absf(sin(t * 7)) * 0.05 if t > 0.6 and t < 2.7 else 0.0)

func _run(t: float) -> void:
	var k := clampf((t - 0.65) / 1.85, 0.0, 1.0)
	room(0, k * 3.6, 0, absf(sin(t * 12)) * 0.11 if t > 0.7 and t < 2.5 else 0.0)
	if t > 0.8 and t < 2.5:
		for i in 10:
			var s := 1.0 if i % 2 else -1.0
			var y := VY + 14 + (i * 29) % 120
			var x := VX + VW / 2 + s * (80 + fmod(t * 160 + i * 23, 45.0))
			L(x, y, x + s * 16, y + (y - VY - 62) * 0.18, "fffb", 1)

func _look(t: float) -> void:
	room(0, 0.8, ramp(t, 0.55, 1.9) * 0.85)

# page 2
func _take(t: float) -> void:
	_table_scene()
	var k := ramp(t, 0.75, 1.35)
	if k < 1:
		bottle(lerpf(VX + 140, VX + 200, k), lerpf(VY + 80, VY + 108, k), 1 + k * 0.6)
	hand(lerpf(VX + 230, VX + 200, k), lerpf(VY + 180, VY + 112, ramp(t, 0.7, 1.0)))
	if k >= 1:
		bottle(VX + 200, VY + 108, 1.6)
	if k < 0.1:
		dot()

func _drink(t: float) -> void:
	var k := ramp(t, 0.65, 1.15) * (1 - ramp(t, 2.3, 2.8))
	room(0, 1, 0, k * 0.25)
	var lv := 1 - ramp(t, 1.1, 2.3) * 0.5
	var x := lerpf(VX + 200, VX + 150, k)
	var y := lerpf(VY + 108, VY + 118, k)
	hand(x + k * 14, y + 6 + k * 4)
	bottle(x, y, 1.6 + k * 0.9, -k * 2.1, lv)
	if k > 0.9:
		T("GULP", VX + 70, VY + 50 + sin(t * 14) * 2, "fff", 2, "c")

func _give(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 0.95, 1.55)
	person(VX + 140, VY + 148, 120, "8a4fb0", 0.0, k >= 1)
	if k < 0.5:
		R(VX + 172, VY + 18, 36, 34, "fff")
		P([Vector2(VX + 176, VY + 51), Vector2(VX + 170, VY + 62), Vector2(VX + 188, VY + 51)], "fff")
		bottle(VX + 190, VY + 40, 0.9)
	if k < 1:
		hand(lerpf(VX + 200, VX + 168, k), lerpf(VY + 112, VY + 104, k))
		bottle(lerpf(VX + 200, VX + 166, k), lerpf(VY + 108, VY + 98, k), lerpf(1.6, 0.9, k))
	else:
		hand(VX + 200 + ramp(t, 1.6, 2.2) * 40, VY + 112 + ramp(t, 1.6, 2.2) * 70)
		bottle(VX + 166, VY + 96, 0.9)
		dot()

func _clink(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 0.85, 1.2) * (1 - ramp(t, 1.8, 2.3))
	person(VX + 118, VY + 148, 120, P2, 0.0, false, "c99a3a")
	var fx := lerpf(VX + 148, VX + 164, k)
	var fy := lerpf(VY + 98, VY + 80, k)
	R(fx - 16, fy + 4, 16, 7, SKIN)
	bottle(fx, fy, 1, k * 0.35)
	var mx := lerpf(VX + 205, VX + 176, k)
	var my := lerpf(VY + 112, VY + 84, k)
	hand(mx + 3, my + 4)
	bottle(mx, my, 1.4, -k * 0.35)
	if t > 1.2 and t < 1.9:
		for i in 6:
			var a := i * 1.05 - 1.57
			L(VX + 169 + cos(a) * 8, VY + 58 + sin(a) * 8, VX + 169 + cos(a) * 17, VY + 58 + sin(a) * 17, "fff", 2)
		T("CLINK!", VX + 225, VY + 34, "fff", 2, "c")

func _scrub(t: float) -> void:
	R(VX, VY, VW, VH, "6e4c34")
	for i in 8:
		R(VX + i * 38, VY, 2, VH, "5a3c29")
	var k := 1 - clampf((t - 0.75) / 2.2, 0.0, 0.92)
	var cx := VX + 140
	var cy := VY + 80
	for b: Array in [[0, 0, 34], [-30, 8, 18], [28, -10, 20], [18, 18, 16], [-14, -16, 15]]:
		C(cx + b[0] * k, cy + b[1] * k, b[2] * k, "a9b23f")
	for b: Array in [[-10, 4], [14, -6], [2, 14], [-22, -4]]:
		R(cx + b[0] * k, cy + b[1] * k, 5 * k + 1, 4 * k + 1, "d88a3a")
	var on := t > 0.75 and t < 3.1
	var sx := cx + (sin(t * 11) * 34 if on else 34.0)
	hand(sx, cy + 20)
	R(sx - 17, cy + 8, 34, 16, "e9d44a")
	R(sx - 17, cy + 8, 34, 5, "3f8c4a")
	R(VX + 90, VY + 8, 100, 9, "0008")
	R(VX + 92, VY + 10, 96 * clampf((t - 0.75) / 2.2, 0.0, 1.0), 5, "fff")

# page 3
func _phone_out(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 0.9, 1.4)
	var y := lerpf(VY + 150, VY + 30, k)
	if t > 0.9:
		RR(VX + 108, y, 66, 130, 8, "000")
		R(VX + 112, y + 8, 58, 110, "e8eaf0")
		for i in 5:
			R(VX + 116 + (i % 2) * 16, y + 16 + i * 17, 34, 11, P1 if i % 2 else "aab1c0")
		hand(VX + 172, y + 80)

func _pocket(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 1.0, 1.7)
	var x := lerpf(VX + 200, VX + 236, k)
	var y := lerpf(VY + 108, VY + 200, k)
	hand(x, y + 6)
	cig(x, y, t)
	R(VX + 208, VY + 122, 64, 26, "2b2f45")
	L(VX + 214, VY + 127, VX + 266, VY + 127, "8b91a5", 2)
	if t > 1.6:
		banner("IN THE POCKET")

func _put_down(t: float) -> void:
	room(0, 0.6, 0)
	var k := ramp(t, 1.0, 1.8)
	var y := lerpf(VY + 122, VY + 108, k)
	var s := lerpf(1.9, 1, k)
	crate(VX + 140, y, s)
	var away := ramp(t, 1.9, 2.5) * 70
	hand(VX + 140 - 27 * s - away * 0.4, y - 14 * s + away, true)
	hand(VX + 140 + 27 * s + away * 0.4, y - 14 * s + away)

func _pockets(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 1.0, 1.4)
	if k <= 0:
		dot()
		return
	var y := VY + 45 + (1 - k) * 110
	panel(VX + 56, y, 168, 68)
	T("POCKETS", VX + 140, y + 6, PALE, 1, "c")
	for i in 3:
		R(VX + 66 + i * 52, y + 18, 44, 42, "2d313b" if i else "f4f5f7")
	bottle(VX + 88, y + 44, 0.9)
	cig(VX + 140, y + 52, t)
	O(VX + 186, y + 34, 6, "e8d36a", 3)
	L(VX + 191, y + 39, VX + 202, y + 50, "e8d36a", 3)

# page 4
func _phone_frame() -> void:
	RR(VX + 54, VY + 4, 172, 160, 9, "000")
	R(VX + 60, VY + 12, 160, 136, "e8eaf0")

func _phone_ui(body: Callable) -> void:
	room(0, 1, 0)
	R(VX, VY, VW, VH, "0007")
	_phone_frame()
	save()
	clip(VX + 60, VY + 12, 160, 136)
	body.call()
	restore()

func _list(sel: int, over := false) -> void:
	if not over:
		room(0, 1, 0)
		R(VX, VY, VW, VH, "0007")
	_phone_frame()
	var first := maxi(0, sel - 4)
	for i in 6:
		var n := i + first
		var y := VY + 16 + i * 22
		var on := n == sel
		R(VX + 64, y, 152, 19, P1 if on else "fff")
		C(VX + 75, y + 9.5, 6, ["8a4fb0", "3f8c4a", "c2587a", "4f8f9e"][n % 4])
		R(VX + 87, y + 5, 46 + (n * 29) % 60, 3, INK if on else "555a68")
		R(VX + 87, y + 12, 30 + (n * 41) % 50, 2, "8b91a5")

func _opened(k: float) -> void:
	_phone_ui(func() -> void:
		var x := VX + 60 + (1 - k) * 160
		R(x, VY + 12, 160, 136, "fff")
		C(x + 18, VY + 30, 9, "c2587a")
		R(x + 34, VY + 26, 60, 4, INK)
		R(x + 10, VY + 50, 110, 20, "c3c8d4")
		R(x + 40, VY + 78, 110, 20, P1)
		R(x + 10, VY + 106, 80, 20, "c3c8d4"))

func _step_down(t: float) -> void:
	_list(int(t > 0.6) + int(t > 1.5))

func _held(t: float) -> void:
	var n := 0
	var h := minf(t, 2.8) - 0.5
	if h >= 0:
		n = 1
		var s := 0.35
		while s <= h:
			n += 1
			s += 0.26 if s < 1.2 else 0.14
	_list(n)

func _step_up(t: float) -> void:
	_list(4 - int(t > 0.6) - int(t > 1.5))

func _ok(t: float) -> void:
	if t < 0.9:
		_list(2)
	else:
		_opened(ramp(t, 0.9, 1.2))

func _back(t: float) -> void:
	if t < 1.1:
		_opened(1)
	else:
		_list(2)

func _back_flash(t: float) -> void:
	if t >= 1.1 and t < 1.4:
		alpha = clampf(1.4 - t, 0.0, 1.0)
		RR(MID + 3, SY + 3, SW / 2 - 6, SH - 6, 8, "8fa6ff")
		alpha = 1.0

func _change(t: float) -> void:
	room(0, 1, 0)
	R(VX, VY, VW, VH, "000a")
	panel(VX + 50, VY + 24, 180, 100)
	T("PAUSE", VX + 140, VY + 32, "fff", 2, "c")
	var v := 0.4 if t > 2.2 else (0.7 if t > 0.8 else 0.4)
	for i in 3:
		var y := VY + 56 + i * 21
		var q := (0.8 if i == 1 else 0.25) if i else v
		if i == 0:
			R(VX + 58, y - 5, 164, 18, "f4f5f7")
		R(VX + 74, y, 132, 8, "555a68")
		R(VX + 74, y, 132 * q, 8, P1)

func _scroll(t: float) -> void:
	var k := ramp(t, 0.6, 2.4) * 90
	_phone_ui(func() -> void:
		for i in 11:
			var y := VY + 18 + i * 22 - k
			var mine := i % 3 == 1
			R(VX + (130 if mine else 66), y, 84 + (i * 13) % 30 - 10, 16, P1 if mine else "c3c8d4")
			R(VX + (136 if mine else 72), y + 5, 50 + (i * 17) % 20, 2, "555a68")
			R(VX + (136 if mine else 72), y + 10, 30 + (i * 11) % 26, 2, "555a68"))

func _put_away(t: float) -> void:
	room(0, 1, 0)
	var k := ramp(t, 1.0, 1.6)
	if k >= 1:
		dot()
		return
	save()
	translate(0, k * 150)
	_list(2, true)
	restore()

# page 5
static func _jab(t: float, t0: float, len_ := 0.45) -> float:
	var k := (t - t0) / len_
	return 0.0 if k <= 0 or k >= 1 else sin(PI * pow(k, 0.6))

func star(x: float, y: float, r: float, c: String) -> void:
	var p: Array = []
	for i in 10:
		var a := i * PI / 5 - PI / 2
		var q := r * 0.45 if i % 2 else r
		p.append(Vector2(x + cos(a) * q, y + sin(a) * q))
	P(p, c)

func _glove(x: float, y: float, r: float, c: String) -> void:
	L(x, y + 4, x + (-30.0 if x < VX + 140 else 30.0), VY + VH + 40, SKIN, r * 1.1)
	C(x, y, r + 1, INK)
	C(x, y, r, c)
	R(x - r * 0.5, y + r * 0.55, r, r * 0.45, "eee")

# o: side, lean, hit (Vector2), foe, l, r, ly, block, star
func _fight(t: float, o: Dictionary) -> void:
	var side: float = o.get("side", 0.0)
	room(side / 80, 1.4, 0)
	var fx := VX + 140 + side
	var sway := sin(t * 3) * 3
	person(fx + sway, VY + 160, 152, "b84a3a", o.get("lean", 0.0), o.has("hit"))
	var f: float = o.get("foe", 0.0)
	var block: bool = o.get("block", false)
	C(fx - 34 + sway, VY + 72, 9, SKIN2)
	var ox := fx + lerpf(34, 6, f) + sway
	var oy := VY + lerpf(72, 80, f)
	var rad := 9 + f * (11.0 if block else 17.0)
	C(ox, oy, rad + 1, INK)
	C(ox, oy, rad, SKIN2)
	for n in range(-1, 2):
		L(ox + n * rad * 0.45, oy - rad * 0.5, ox + n * rad * 0.45, oy + rad * 0.1, "7d4c33", 1 + f)
	var l: float = o.get("l", 0.0)
	var r: float = o.get("r", 0.0)
	var ly: float = VY + o.get("ly", 98.0)
	if block:
		_glove(VX + 116, VY + 104, 22, P1)
		_glove(VX + 164, VY + 104, 22, P1)
	else:
		_glove(lerpf(VX + 62, VX + 134, l), lerpf(VY + 128, ly, l), 20 - l * 6, P1)
		var rx := lerpf(VX + 218, VX + 146, r)
		var ry := lerpf(VY + 128, ly, r)
		if o.get("star", false) and r > 0.05:
			C(rx, ry, 30, "ffe14a66")
			star(rx, ry, 28, "ffe14a")
		_glove(rx, ry, 20 - r * 6, P1)
	if o.has("hit"):
		var hit: Vector2 = o.hit
		star(VX + hit.x + 4, VY + hit.y, 13, "fff")

func _punch(t: float) -> void:
	var o := {"l": _jab(t, 0.6), "r": _jab(t, 1.7), "ly": 98.0}
	if t > 0.7 and t < 1.0:
		o["hit"] = Vector2(134, 100)
	elif t > 1.8 and t < 2.1:
		o["hit"] = Vector2(148, 100)
	_fight(t, o)

func _head(t: float) -> void:
	var a := t > 0.75 and t < 1.05
	var b := t > 1.9 and t < 2.2
	var o := {"l": _jab(t, 0.65), "r": _jab(t, 1.8), "ly": 52.0, "lean": 3.0 if a else (-3.0 if b else 0.0)}
	if a:
		o["hit"] = Vector2(134, 46)
	elif b:
		o["hit"] = Vector2(148, 46)
	_fight(t, o)

func _dodge(t: float) -> void:
	var a := ramp(t, 0.65, 0.9) * (1 - ramp(t, 1.3, 1.6))
	var b := ramp(t, 2.05, 2.3) * (1 - ramp(t, 2.7, 3.0))
	_fight(t, {"side": (a - b) * 70, "foe": maxf(_jab(t, 0.75, 0.6), _jab(t, 2.15, 0.6))})

func _block(t: float) -> void:
	var on := t > 0.65 and t < 2.8
	_fight(t, {"block": on, "foe": maxf(_jab(t, 1.2, 0.5), _jab(t, 2.0, 0.5))})
	if on:
		banner("BLOCKING")

func _star_punch(t: float) -> void:
	var on := t > 0.95 and t < 1.8
	var o := {"r": _jab(t, 0.82, 1.2), "ly": 48.0, "star": true, "lean": -6.0 if on else 0.0}
	if on:
		o["hit"] = Vector2(144, 44)
	_fight(t, o)
	if on:
		for i in 5:
			star(VX + 140 + cos(i * 1.26 + t * 4) * 52, VY + 46 + sin(i * 1.26 + t * 4) * 30, 8, "ffe14a")

func _get_up(t: float) -> void:
	var n := clampf((t - 0.6) / 2.0, 0.0, 1.0)
	if t < 2.7:
		R(VX, VY, VW, VH, "77736a")
		C(VX + 140, VY + 55, 26, "efe9c8")
		C(VX + 140, VY + 55, 14, "fff")
		for i in 3:
			star(VX + 140 + cos(t * 3 + i * 2.1) * 60, VY + 55 + sin(t * 3 + i * 2.1) * 20, 7, "ffe14a")
		alpha = 0.5 - n * 0.45
		R(VX, VY, VW, VH, "000")
		alpha = 1.0
		R(VX + 60, VY + 112, 160, 16, "111")
		R(VX + 63, VY + 115, 154 * n, 10, "55c47a")
	else:
		_fight(t, {})

# page 6
# o: guests, friend, back, shift
func _bar(t: float, o: Dictionary) -> void:
	var back: float = o.get("back", 0.0)
	room(0, 0.8 - back * 0.8, 0)
	var cols := ["8a4fb0", "3f8c4a", "c2587a"]
	for i in 3:
		var k := clampf(o.guests * 3 - i, 0.0, 1.0)
		if k > 0:
			person(lerpf(VX + 320, VX + 80 + i * 60, k), VY + 130, 86, cols[i], 0.0, sin(t * 6 + i) > 0.3)
	var cy := VY + 102 - back * 14
	var w := 280 - back * 70
	R(VX + 140 - w / 2, cy, w, 12, "c08a50")
	R(VX + 140 - w / 2 + 4, cy + 12, w - 8, VY + VH - cy - 12, "6d4a2e")
	for j in 4:
		bottle(VX + 70 + j * 16 + back * 20, cy - 6, 0.6)
	var friend: float = o.get("friend", 0.0)
	if friend > 0.0:
		person(lerpf(VX + 330, VX + 236, friend), VY + 168, 132, P2, 0.0, false, "c99a3a")
	if back == 0.0:
		R(VX + 176, cy - 20, 12, 22, "dfe8ee")
		R(VX + 177, cy - 14, 10, 15, "e8b23a")
		hand(VX + 182, cy - 6)
	var shift: String = o.get("shift", "")
	if shift != "":
		banner(shift, P2 if shift == "DUO SHIFT" else P1)

func _bar_solo(t: float) -> void:
	_bar(t, {"guests": ramp(t, 0.9, 2.2), "shift": "SOLO SHIFT" if t > 0.7 else ""})

func _bar_duo(t: float) -> void:
	_bar(t, {"guests": 1.0, "friend": ramp(t, 0.6, 1.4), "shift": "DUO SHIFT" if t > 0.6 else "SOLO SHIFT"})

func _bar_leave(t: float) -> void:
	_bar(t, {"guests": 1 - ramp(t, 1.2, 2.6), "back": ramp(t, 0.8, 1.6), "shift": "" if t > 0.8 else "SOLO SHIFT"})
	if t > 1.6:
		banner("GUESTS GO HOME")

func _shot_table(t: float) -> void:
	room(0, 1, 0)
	R(VX + 60, VY + 118, 160, 30, "8a6140")
	for i in 6:
		R(VX + 74 + i * 24, VY + 108, 9, 11, "dfe8ee")
		R(VX + 75 + i * 24, VY + 112, 7, 6, "c96a2a")
	if t > 3.0:
		R(VX, VY, VW, VH, "000d")
		T("NORMAL", VX + 140, VY + 44, P1, 3, "c")
		T("THE NIGHT STARTS", VX + 140, VY + 78, "fff", 2, "c")
		T("FOR ALL OF YOU", VX + 140, VY + 100, PALE, 1, "c")
		return
	if t > 0.6:
		var names := ["BABY", "NORMAL", "PRO", "STAY HERE"]
		var sel := 1 if t > 1.7 else 0
		panel(VX + 84, VY + 26, 112, 88)
		for j in 4:
			if j == sel:
				R(VX + 90, VY + 31 + j * 20, 100, 17, "f4f5f7")
			T(names[j], VX + 140, VY + 36 + j * 20, INK if j == sel else "fff", 1, "c")
		R(VX + 4, VY + 4, 272, 13, "111c")
		T("P2 SEES: PLAYER 1 STARTS THE NIGHT", VX + 140, VY + 7, P2, 1, "c")

# ---------- board ----------

# The white board with its aluminium frame, over `r` (the design: 0,0,320,400).
func frame_bg(r: Rect2) -> void:
	var x := rnd(r.position.x)
	var y := rnd(r.position.y)
	var w := rnd(r.size.x)
	var h := rnd(r.size.y)
	R(x, y, w, h, "b9bdc4")
	R(x + 1, y + 1, w - 2, h - 2, "dfe2e8")
	R(x + 4, y + 4, w - 8, h - 8, "8c9098")
	R(x + 5, y + 5, w - 10, h - 10, BOARD)
	for p: Vector2 in [Vector2(2, 2), Vector2(w - 4, 2), Vector2(2, h - 4), Vector2(w - 4, h - 4)]:
		R(x + p.x, y + p.y, 2, 2, "5b5f68")

func title() -> void:
	T("WG BOARD", 160, 10, BLUE, 3, "c")
	T("WG BOARD", 161, 10, BLUE, 3, "c")
	L(92, 35, 230, 34, BLUE, 2)
	star(68, 20, 8, INK)
	star(68, 20, 4, BOARD)
	L(246, 26, 268, 16, RED, 2)
	arrow_head(266, 17, -0.45, RED)

func page(i: int, time: float) -> void:
	var pg: Dictionary = PAGES[i]
	var steps: Array = pg.steps
	var t := fmod(time, durs[i])
	var at := 0
	while at < steps.size() and t >= steps[at].dur:
		t -= steps[at].dur
		at += 1
	if at == steps.size():
		at = 0
		t = 0.0
	var s: Dictionary = steps[at]
	# game picture
	save()
	translate(0, dg)
	R(VX - 3, VY - 3, VW + 6, VH + 6, INK)
	save()
	clip(VX, VY, VW, VH)
	s.game.call(t)
	restore()
	restore()
	# name of the gesture
	save()
	translate(0, dw)
	T(s.word, 160, 196, BLUE, 3, "c")
	restore()
	save()
	translate(0, ds)
	T(s.sub, 160, 221, INK, 1, "c")
	# row of signs
	var n := steps.size()
	var gap := 26.0
	var x0 := 160 - (n - 1) * gap / 2
	for k in n:
		var x := x0 + k * gap
		var on := k == at
		if on:
			O(x, 239, 10.5, RED, 2)
			R(x - 9, 248, 18 * t / s.dur, 1, RED)
		sign_(steps[k].sign, x, 239, INK if on else "a9acb4")
	phone("list" if s.has("list_from") and t > s.list_from else s.mode, t, s.touch, s.get("hl", ""))
	if s.has("extra"):
		s.extra.call(t)
	if s.has("friend"):
		RR(PX + 1, PY + 1, PW - 2, PH - 2, 13, P2, 2)
		T("FRIEND'S PHONE", SX + SW / 4, SY + 12, P2, 1, "c")
	restore()

func footer(cur: int) -> void:
	save()
	translate(0, ds)
	for i in PAGES.size():
		var x := 160 - 30 + i * 12
		if i == cur:
			C(x, 382, 3.5, BLUE)
		else:
			O(x, 382, 3, "8b8f99", 1)
	T("%d/%d" % [cur + 1, PAGES.size()], 303, 385, INK, 1, "r")
	T("SWIPE DOWN = OUT", 160, 388, "6a6e78", 1, "c")
	var cols := [BLUE, RED, INK]
	for i in 3:
		R(14 + i * 17, 386, 13, 5, cols[i])
		R(14 + i * 17, 386, 3, 5, "d5d8de")
	R(11, 391, 56, 2, "8c9098")
	restore()
