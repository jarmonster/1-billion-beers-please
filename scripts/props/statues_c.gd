# Catalogue module "statues_c" (contract: catalog.gd): statues to be won, second round: the first guanyin, saint and
# lift made clean (4), and two variations of each (5, 6). Front +z, inside 0.24 x 0.4 x 0.2, at most 4000 triangles.
# The shapes are sculpted outside the game (tasks/acts/statues_c/figures.py, made by bake.sh): each figure is ONE closed
# skin without anything inside it, so nothing can stick through. Here: one mesh per colour out of data/statues/<type>.res.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")

const ITEMS := {
	"statue_guanyin_4": {"name": "Guanyin with 100 hands (golden fan)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_guanyin_5": {"name": "Guanyin with 100 hands (at ease)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_guanyin_6": {"name": "Guanyin with 100 hands (golden hoop)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_4": {"name": "Saint of the Sober Night (sun)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_5": {"name": "Saint of the Sober Night (veiled)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_saint_6": {"name": "Saint of the Sober Night (bearded)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_dirtydancing_4": {"name": "The Big Lift", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_dirtydancing_5": {"name": "The Big Lift (by the hips)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_dirtydancing_6": {"name": "The Big Lift (lunge)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_bum_1": {"name": "Lazy Bum (propped up)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_bum_2": {"name": "Lazy Bum (flat out)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_bum_3": {"name": "Lazy Bum (feet up)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_death_1": {"name": "Death of the Party (last orders)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_death_2": {"name": "Death of the Party (the last drop)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
	"statue_death_3": {"name": "Death of the Party (closing time)", "size": Vector3(0.24, 0.4, 0.2), "colorable": false, "color": Color.WHITE, "solid": false},
}

static func build(type: String, p: Prop) -> void:
	for part: Array in load("res://data/statues/%s.res" % type).get_meta("parts"):
		p.mesh(part[1], "trim", (part[0] as Color).srgb_to_linear())
