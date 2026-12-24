# How the player holds a crate or a receiver in both hands (player.gd). The user's choice of six designs (all: docs/designs/carrying.html):
# a crate by the short sides with hanging arms, a receiver pressed between two flat hands, a little tilted.
# Frame of the item: origin its floor centre, x to the right hand, +z towards the player. box = {w, d, h, rx, ry}:
# width, depth, height, and for open crates the middle of the side wall and its height (rx 0 = receiver).
extends RefCounted

const RIM_CURL := 58.0                      # degrees between the hand and the finger part lying on the rim
const FINGER_CURL := [8.0, 12.0, 16.0, 22.0]   # bent like this already as built (player.gd _build_arms cu)

# thumbs (right hand, hand-local, arm units): along the outside of the crate's wall / over the top edge of the receiver
const THUMBS := [[Vector3(-0.012, -0.002, -0.012), Vector3(-0.032, -0.012, -0.032), Vector3(-0.05, -0.018, -0.05),
	Vector3(-0.066, -0.018, -0.062), Vector3(-0.078, -0.016, -0.068)],
	[Vector3(-0.012, -0.002, -0.012), Vector3(-0.042, -0.004, -0.03), Vector3(-0.072, -0.012, -0.044),
	Vector3(-0.086, -0.034, -0.054), Vector3(-0.087, -0.058, -0.062)]]

# Where the item hangs: tilt and floor centre in camera space.
static func carry(kind: String, box: Dictionary) -> Transform3D:
	var d: float = box.d
	if kind == "crate":
		return _xf(Vector3(0, -0.37 - float(box.ry), -0.64 - d * 0.5))
	return _xf(Vector3(0, -0.39, -0.56 - d * 0.5), 12, 0, -6)

# One hand: dir wrist -> knuckles, back out of the back of the hand, point `on` of the item meets point `at` of
# the hand (arm units), off = the way the open hand stands away; elbow in camera space; curl / tip per finger.
static func hand(kind: String, side: int, box: Dictionary) -> Dictionary:
	var s := float(side)
	var w: float = box.w
	if kind == "crate":
		var g := _rim(s, Vector3(s * float(box.rx), box.ry, 0.02), 32.0, 10.0)
		g.elbow = Vector3(s * (w * 0.5 + 0.13), -1.0, -0.55)
		return g
	return _grip(Vector3(0, 0.3, -0.95), Vector3(s, 0, 0), Vector3(s * w * 0.5, float(box.h) - 0.096, float(box.d) * 0.5 - 0.06),
		Vector3(0, -0.021, -0.058), Vector3(s * 0.07, 0, 0.02), Vector3(s * 0.5, -0.68, -0.24), _straight(-0.02), _all(0.34))

static func _grip(dir: Vector3, back: Vector3, on: Vector3, at: Vector3, off: Vector3, elbow: Vector3, curl: Array, tip: Array) -> Dictionary:
	return {"dir": dir.normalized(), "back": back.normalized(), "on": on, "at": at, "off": off, "elbow": elbow,
		"curl": curl, "tip": tip, "open_curl": 1.0, "open_tip": 0.0}

# Knuckles outside, fingers over the rim and down inside, thumb along the wall. lean = hand from upright, degrees.
static func _rim(s: float, on: Vector3, lean_deg: float, turn_deg: float) -> Dictionary:
	var lean := deg_to_rad(lean_deg)
	var turn := Basis(Vector3.UP, deg_to_rad(turn_deg) * s)   # so the fingers show side by side
	var dir := turn * Vector3(-s * sin(lean), cos(lean) * 0.94, -cos(lean) * 0.34)
	var back := turn * Vector3(s * cos(lean), sin(lean), 0)
	var c := deg_to_rad(RIM_CURL)
	var at := Vector3(0, 0.006, -0.102) + Vector3(0, -sin(c), -cos(c)) * 0.02 + Vector3(0, -cos(c), sin(c)) * 0.0125
	var curl: Array = []
	var tip: Array = []
	for j in 4:
		curl.append(-deg_to_rad(RIM_CURL - float(FINGER_CURL[j])))
		tip.append(-1.12 - 0.1 * j)
	var g := _grip(dir, back, on, at, Vector3(s * 0.02, 0.085, 0), Vector3.ZERO, curl, tip)
	g.open_curl = 0.75
	g.open_tip = -0.85
	return g

# Fingers flat (as built they are bent), plus `more` radians of bend back.
static func _straight(more: float) -> Array:
	return FINGER_CURL.map(func(a: float) -> float: return deg_to_rad(a) + more)

static func _all(v: float) -> Array:
	return [v, v, v, v]

static func _xf(pos: Vector3, pitch := 0.0, yaw := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), deg_to_rad(roll))), pos)
