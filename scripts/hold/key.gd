# The kitchen key, shown between two fingers: thumb and forefinger pinch the bow, the blade stands up; ring and tag swing below.
extends "res://scripts/hold/key_base.gd"

const CURL := [-0.5, -1.0, -1.08, -1.16]
const TIP := [-0.5, -1.15, -1.2, -1.25]
var _k: Node3D
var _ring: Node3D
var _tag: Node3D
var _pr: Pend
var _pt: Pend

func _parts(root: Node3D) -> void:
	_k = key_part()
	_ring = ring_part(0.0115)
	_tag = tag_part()
	for n: Node3D in [_k, _ring, _tag]:
		root.add_child(n)
	_pr = Pend.new(13.0, 0.22, 0.05)
	_pt = Pend.new(10.0, 0.13, 0.05)
	_pr.lo = -0.5
	_pt.lo = -0.45

func _pose_xf(p: Node3D) -> Transform3D:
	return p._xf(Vector3(0.29, -0.2, -0.4), 24, 10, -66)

func _pinch() -> Vector3:
	var f := joints(0, CURL[0], TIP[0])
	return f[3] + Vector3(0.0, 0.006, 0.0125)

func _grip() -> Dictionary:
	var q := _pinch() + Vector3(0.001, 0.0, 0.0095)
	return {"curl": CURL, "tip": TIP, "thumb": [Vector3(-0.012, -0.002, -0.012), Vector3(-0.031, -0.016, -0.036),
		Vector3(-0.036, -0.034, -0.066), q + Vector3(-0.004, 0.014, 0.017), q]}

func _hang(p: Node3D, hand: Transform3D, acc: Vector3, tilt: float, dt: float) -> void:
	var turn := sin(clampf(fposmod(t, 7.0) - 5.6, 0.0, 1.0) * TAU) * 0.5   # now and then it is turned a little between the fingers
	var still: Transform3D = p._mirror(_pose_xf(p))
	var up := Basis(Vector3.BACK, PI - 0.42) * Basis(Vector3.UP, 0.25 + turn)
	_k.transform = Transform3D(hand.basis * still.basis.inverse() * up, Vector3.ZERO)
	_k.position = at(hand, _pinch()) - _k.basis * Vector3(0.011, -0.004, 0)
	_pr.step(acc, tilt, dt)
	_pt.step(acc, tilt, dt)
	var hole := _k.position
	var br := _pr.basis()
	var mid := hole + br * Vector3(0, -0.0105, 0)
	_ring.transform = Transform3D(br * Basis(Vector3.UP, 0.75), mid)
	_tag.transform = Transform3D(_pt.basis() * Basis(Vector3.UP, 0.2), mid + br * Vector3(0, -0.0115, 0))
