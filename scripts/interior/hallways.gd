# Hallways (ground + 1st floor) and entrance: stone floor overlays only.
# The furniture/decor lives in scripts/props/hallway.gd, placed from data/furniture_hallway.json.
# Called once from house_builder.gd: build(h), h = the House node.
extends RefCounted

const L = preload("res://scripts/house_layout.gd")

static func build(h) -> void:
	for lv in [0, 1]:
		if not h.shows(lv):
			continue
		var base: float = L.base(lv)
		var hw: Array = L.room(lv, "Hallway")
		h._box(Vector3(hw[0], base, hw[1]), Vector3(hw[2], base + 0.01, hw[3]), "stone_floor", false)
		if lv == 0:
			# Entrance overlaps the hallway band by 5 cm, same material.
			var en: Array = L.room(lv, "Entrance")
			h._box(Vector3(en[0], base, en[1] - 0.05), Vector3(en[2], base + 0.01, en[3]), "stone_floor", false)
