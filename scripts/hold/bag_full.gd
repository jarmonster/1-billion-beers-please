# The full bag, "Low by the neck": the fist round the neck, the arm pulled down; the bag hangs in front of the leg like a
# pendulum, late in every turn, and sags when the foot comes down.
extends "res://scripts/hold/bag.gd"

const PALM := Vector3(0.0, -0.026, -0.086)
const THUMB := [Vector3(-0.010, -0.004, -0.014), Vector3(-0.025, -0.022, -0.036), Vector3(-0.025, -0.044, -0.056),
	Vector3(-0.013, -0.058, -0.071), Vector3(0.003, -0.061, -0.081)]
const BODY := [[0.015, 0.021], [0.04, 0.04], [0.07, 0.085], [0.115, 0.13], [0.18, 0.156], [0.26, 0.16], [0.33, 0.135], [0.365, 0.07]]   # [below the fist, radius]

func dress(n: Node3D) -> void:
	super(n)
	bag.on(n, 6.0)

func pose(p: Node3D, _step: float, ph: float) -> Transform3D:   # heaved up, a bit too far, then the weight wins
	var up: Transform3D = p._xf(Vector3(0.225, -0.125 - 0.03 * bag.load, -0.52 + 0.02 * ph), 15, 16, -76)
	up.origin.y += 0.04 * smoothstep(0.35, 0.8, t) * (1.0 - smoothstep(0.8, 1.25, t))
	return (p._xf(Vector3(0.24, -0.62, -0.42), -30, 10, -76) as Transform3D).interpolate_with(up, smoothstep(0.15, 0.85, t))

func fingers() -> Dictionary:
	return {"curl": [-1.0, -1.04, -1.08, -1.12], "tip": [-1.15, -1.18, -1.2, -1.22], "wrap": true}

func place(p: Node3D, h: Transform3D) -> Transform3D:
	bag.hang(p, h * (Vector3(0.045, PALM.y, PALM.z) * p.ARM_SCALE), 2, 0.18, 0.3, 0.45, 1.1)
	var rings := []
	for r: Array in [[-0.088, 0.03], [-0.068, 0.023], [-0.048, 0.016], [-0.02, 0.014], [0.02, 0.014], [0.045, 0.016]]:   # the ruffle over the fist
		var ring := PackedVector3Array()
		for k in 12:
			var a := TAU * k / 12
			var out: float = smoothstep(-0.05, -0.085, r[0])
			var rad: float = r[1] * (1.0 + (0.3 * Plastic.rnd(k) + 0.35 * (k % 2)) * out)
			ring.append(bag.hand(h, Vector3(r[0] + 0.025 * Plastic.rnd(k + 5) * out, PALM.y + cos(a) * rad, PALM.z + sin(a) * rad)))
		rings.append(ring)
	var long := 1.0 + 0.07 * bag.load   # stretched by a jolt, squashed when it comes up
	var i := 0
	for r: Array in BODY:
		var f := bag.along(float(r[0]) / 0.36)
		f.origin *= long
		var fat: float = smoothstep(0.05, 0.2, r[0])
		var ring := PackedVector3Array()
		for k in 12:
			var a := TAU * k / 12
			var rad: float = r[1] / long * (1.0 + 0.11 * Plastic.rnd(k * 7 + i * 13) * fat + (0.16 if k % 2 == 0 else -0.16) * (1.0 - fat))
			rad *= 1.0 + 0.03 * sin(t * 9.0 + k) * clampf(absf(bag.load) * 2.0, 0.0, 1.0) * fat
			ring.append(f * Vector3(cos(a) * rad, 0.012 * Plastic.rnd(k + i * 5) * fat, sin(a) * rad * 0.92))
		rings.append(ring)
		i += 1
	bag.begin()
	bag.tube(rings, 0.0, 1.0, true)
	bag.done()
	bag.thumb(p, h, THUMB)
	return bag.item()
