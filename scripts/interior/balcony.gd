# 1st-floor balcony shell finish: dark-wood soffit ceiling. The bar, shelf, mat, mirror and fairy lights
# are catalogue items (props/bar.gd, placed from data/furniture_balcony.json).
extends RefCounted

const L = preload("res://scripts/house_layout.gd")

static func build(h) -> void:
	if not h.shows(1):
		return
	var b: Array = L.BALCONY
	var y: float = L.base(1) + L.wall_h(1) - 0.02   # top buried in the slab (exact size avoids coplanar faces)
	h._box(Vector3(float(b[0]) + 0.025, y, float(b[1]) + 0.025), Vector3(float(b[2]) + 0.1, y + 0.03, float(b[3]) - 0.05), "soffit", false)
