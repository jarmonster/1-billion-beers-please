# Catalogue category "shots" (see catalog.gd): one full shot glass. color = the drink: brown, or (bright) clear.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const BROWN := Color(0.55, 0.25, 0.08)
const CLEAR := Color(0.86, 0.94, 0.97)

const ITEMS := {
	"shot_glass": {"name": "Shot glass", "size": Vector3(0.056, 0.07, 0.056), "colorable": true, "color": BROWN, "solid": false},
}

static func build(type: String, p: Prop) -> void:
	if type != "shot_glass":
		return
	p.cyl(Vector3.ZERO, 0.021, 0.028, 0.07, "glass", Color.WHITE, 8, false)
	p.cyl(Vector3.ZERO, 0.022, 0.022, 0.009, "plaster", Color(0.75, 0.85, 0.9), 8, false)   # thick glass foot
	var clear := p.color.get_luminance() > 0.5
	p.cyl(Vector3(0, 0.009, 0), 0.019, 0.024, 0.047, "glass" if clear else "plaster", Color.WHITE if clear else p.color.srgb_to_linear(), 8, false)
