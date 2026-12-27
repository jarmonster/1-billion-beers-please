# Marc, the landlord who comes to see whether there was a party: three versions, each a look for Character.setup().
extends RefCounted

const LOOKS := [
	# 1 the pedant: grey short hair, wire glasses, buttoned brown jacket, shirt and dark green tie
	{
		"name": "Marc", "face_id": 12.0, "skin": Color(0.90, 0.70, 0.57), "hair": Color(0.56, 0.56, 0.57), "hair2": Color(0.70, 0.70, 0.70),
		"eyes": Color(0.42, 0.46, 0.50), "top": Color(0.45, 0.33, 0.20), "top2": Color(0.88, 0.87, 0.80), "accent": Color(0.10, 0.24, 0.15),
		"legs": Color(0.27, 0.25, 0.23), "shoes": Color(0.24, 0.14, 0.08), "sole": Color(0.12, 0.08, 0.05),
		"top_style": 1, "leg_style": 0, "hair_style": 0, "acc": 4, "build": 0.9, "belly": 0.0, "height": 0.98,
	},
	# 2 the handyman: stocky, grey moustache, flat green cap, blue checked shirt over a belly, cargo trousers, work boots
	{
		"name": "Marc", "face_id": 11.0, "skin": Color(0.82, 0.56, 0.44), "hair": Color(0.42, 0.39, 0.36), "hair2": Color(0.55, 0.52, 0.48),
		"eyes": Color(0.34, 0.22, 0.11), "top": Color(0.20, 0.30, 0.48), "top2": Color(0.62, 0.63, 0.66), "accent": Color(0.08, 0.10, 0.16),
		"legs": Color(0.40, 0.36, 0.26), "shoes": Color(0.50, 0.36, 0.18), "sole": Color(0.14, 0.10, 0.07), "hatc": Color(0.22, 0.28, 0.18),
		"top_style": 5, "leg_style": 3, "hair_style": 0, "hat": 1, "acc": 8, "build": 1.18, "belly": 0.09, "height": 0.95,
	},
	# 3 the owner: tan, black hair combed back, tinted shades, cream polo with a gold chain, watch, white trousers
	{
		"name": "Marc", "face_id": 9.0, "skin": Color(0.72, 0.46, 0.29), "hair": Color(0.22, 0.20, 0.20), "hair2": Color(0.60, 0.60, 0.62),
		"eyes": Color(0.25, 0.17, 0.10), "top": Color(0.92, 0.84, 0.60), "top2": Color(0.92, 0.91, 0.86), "accent": Color(0.10, 0.14, 0.32),
		"legs": Color(0.86, 0.84, 0.78), "shoes": Color(0.36, 0.18, 0.08), "sole": Color(0.16, 0.09, 0.05),
		"top_style": 7, "leg_style": 0, "hair_style": 0, "acc": 13, "build": 1.08, "belly": 0.045, "height": 1.02,
	},
]
