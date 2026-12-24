# The empty bag, "Still folded": as it came out of the packet, a flat square between the thumb and the fingers under it. The top
# layer has come loose and hangs down over the edge; it flaps when the player walks.
extends "res://scripts/hold/bag.gd"

const THUMB := [Vector3(-0.012, -0.002, -0.012), Vector3(-0.034, -0.014, -0.034), Vector3(-0.044, -0.034, -0.062),
	Vector3(-0.036, -0.046, -0.088), Vector3(-0.024, -0.049, -0.106)]
const AT := Vector3(-0.006, -0.026, -0.115)   # middle of the packet on the hand; its flat side = -y, away from the fingers
var _shift := Vector3.ZERO

func dress(n: Node3D) -> void:
	super(n)
	bag.on(n, 6.0, 1.2)

func pose(p: Node3D, step: float, ph: float) -> Transform3D:   # palm up, tilted to the player
	var up: Transform3D = p._xf(Vector3(0.205, -0.19 + 0.006 * step, -0.4 + 0.015 * ph), 22, 24, -128)
	return (p._xf(Vector3(0.26, -0.5, -0.34), -5, 12, -110) as Transform3D).interpolate_with(up, smoothstep(0.12, 0.5, t))

func fingers() -> Dictionary:   # flat under the packet, the tips just round its edge
	return {"curl": [-0.06, -0.08, -0.1, -0.12], "tip": [-0.12, -0.14, -0.16, -0.2], "wrap": false}

func _layer(h: Transform3D, lo: Vector2, hi: Vector2, y0: float, y1: float, yaw: float) -> Array:
	var rings := []
	for r: Array in [[y0, 0.9], [y0, 1.0], [y1, 1.0], [y1, 0.9]]:
		var ring := PackedVector3Array()
		for c: Vector2 in [Vector2(0, 0), Vector2(0.5, 0), Vector2(1, 0), Vector2(1, 0.5), Vector2(1, 1), Vector2(0.5, 1), Vector2(0, 1), Vector2(0, 0.5)]:
			var q := (lo + (hi - lo) * (Vector2(0.5, 0.5) + (c - Vector2(0.5, 0.5)) * float(r[1]))).rotated(yaw)
			ring.append(bag.hand(h, AT + Vector3(q.x, r[0], q.y)))
		rings.append(ring)
	return rings

func place(p: Node3D, h: Transform3D) -> Transform3D:
	var edge := AT + Vector3(0.054, -0.006, 0.0)   # the loose layer leaves the packet on the little finger's side, towards the player
	bag.hang(p, h * (edge * p.ARM_SCALE), 4, 0.04, 0.9, 0.08, 1.4)
	bag.begin()
	var i := 0
	for l: Array in [[Vector2(-0.058, -0.05), Vector2(0.055, 0.047), 0.009, 0.004, 0.0], [Vector2(-0.054, -0.047), Vector2(0.05, 0.043), 0.004, -0.001, 0.06],
			[Vector2(-0.05, -0.05), Vector2(0.052, 0.038), -0.001, -0.006, -0.05]]:
		bag.tube(_layer(h, l[0], l[1], l[2], l[3], l[4]), i * 0.3, i * 0.3 + 0.2, true)
		i += 1
	# the loose end: from the top layer over the edge, then down, wider and creased, to a corner
	var rings := []
	var c0 := bag.hand(h, edge)
	var side0: Vector3 = (bag.hand(h, edge + Vector3(0, 0, 0.05)) - c0).normalized()
	var nrm: Vector3 = (bag.hand(h, edge - Vector3(0, 0.05, 0)) - c0).normalized()
	var inner := bag.hand(h, edge + Vector3(-0.05, 0, 0))
	for r in 9:
		var v := r / 8.0
		var f := bag.along(maxf(v - 0.25, 0.0) / 0.75)
		var free := smoothstep(0.2, 0.6, v)
		var mid := (inner.lerp(c0, v * 4.0) if v < 0.25 else f.origin) + nrm * 0.007 * sin(minf(v * 2.0, 1.0) * PI)
		var side := side0.lerp(f.basis.x, free).normalized()
		var face := nrm.lerp(f.basis.z, free).normalized()
		var w := lerpf(0.045, 0.062, smoothstep(0.2, 0.7, v))
		var ring := PackedVector3Array()
		for k in 14:
			var a := TAU * k / 14
			var c := cos(a)
			var wave := (0.012 * sin(c * 7.0 + 0.6) + 0.008 * sin(t * 6.0 - v * 6.0 + c) * (0.6 + bag.speed * 0.5)) * free
			var drop := (0.045 * c + 0.012 * sin(c * 9.0)) * smoothstep(0.55, 1.0, v)   # one corner lower
			ring.append(mid + side * w * c + face * 0.0035 * sin(a) + face * wave - Vector3.UP * drop)
		rings.append(ring)
	bag.tube(rings, 0.0, 1.0)
	bag.done()
	bag.thumb(p, h, THUMB)
	return bag.item()
