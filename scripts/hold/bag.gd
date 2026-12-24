# A trash bag in the right hand (player.gd): bag_empty.gd (new, still folded) and bag_full.gd. `t` runs while it is held,
# `step` / `ph` are the walk (0..1 / -1..1).
extends RefCounted

const Plastic := preload("res://scripts/hold/plastic.gd")

var t := 0.0
var bag := Plastic.new()

func dress(_n: Node3D) -> void:   # taken: a better-looking bag instead of the model ...
	t = 0.0

func undress() -> void:   # ... put down: as it was
	bag.off()

func tick(dt: float) -> void:
	t += dt
	bag.tick(dt)

func pose(_p: Node3D, _step: float, _ph: float) -> Transform3D:   # the right arm, arms space
	return Transform3D.IDENTITY

func place(_p: Node3D, _hand: Transform3D) -> Transform3D:   # builds the bag; returns where the item is, arms space
	return Transform3D.IDENTITY

func fingers() -> Dictionary:   # {"curl": [4], "tip": [4], "wrap": thumb round it?}
	return {}
