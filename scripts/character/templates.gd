# Character templates. One base body (character.gd) is dressed and shaped by these presets.
# Colours are sRGB. build = width scale, belly = extra belly depth in metres, height = overall scale.
# top_style: 0 t-shirt, 1 suit + tie, 2 turtleneck, 3 track jacket, 4 hoodie, 5 flannel shirt, 6 open short-sleeved shirt
#   over a tee, 7 polo, 8 football shirt, 9 tank top, 10 crop top, 11 body warmer, 12 tee over long sleeves
#   (top2 = print / shirt / yoke / long sleeves, accent = trims). print_id picks the print or pattern of a top.
# leg_style: 0 trousers, 1 jeans, 2 track pants, 3 cargo, 4 baggy jeans, 5 flared jeans, 6 mini skirt + tights, 7 three-quarter cargo.
# hair_style: 0 short, 1 bald, 2 long, 3 buzz cut, 4 ponytail, 5 gelled spikes, 6 curtains, 7 bob, 8 curls, 9 shoulder length,
#   10 bun, 11 faux hawk (hair2 = tips / highlights). hat: 0 none, 1 cap, 2 cap backwards, 3 bucket hat, 4 beanie, 5 bandana.
# acc: bits, see psx_char.gdshader. face_id: scripts/character/faces.gd (men first, then women).
extends RefCounted

const Faces = preload("res://scripts/character/faces.gd")

const ALL := {
	"HOST": {
		"face_id": 11, "skin": Color(0.87, 0.67, 0.53), "hair": Color(0.30, 0.19, 0.10), "eyes": Color(0.33, 0.42, 0.30),
		"top": Color(0.62, 0.36, 0.13), "top2": Color(0.92, 0.84, 0.62), "accent": Color(0.36, 0.20, 0.09),
		"legs": Color(0.40, 0.30, 0.18), "shoes": Color(0.24, 0.14, 0.08), "sole": Color(0.12, 0.08, 0.05),
		"top_style": 2, "leg_style": 0, "hair_style": 0,
		"build": 1.1, "belly": 0.035, "height": 1.0,
	},
	"GUEST": {
		"face_id": 3, "skin": Color(0.93, 0.76, 0.64), "hair": Color(0.78, 0.62, 0.34), "eyes": Color(0.30, 0.45, 0.62),
		"top": Color(0.13, 0.13, 0.15), "top2": Color(0.95, 0.85, 0.30), "accent": Color(0.78, 0.20, 0.16),
		"legs": Color(0.25, 0.35, 0.55), "shoes": Color(0.13, 0.13, 0.15), "sole": Color(0.92, 0.91, 0.86),
		"top_style": 0, "leg_style": 1, "hair_style": 2,
		"build": 0.9, "belly": 0.0, "height": 0.97,
	},
	"SMART": {
		"face_id": 7, "skin": Color(0.74, 0.53, 0.40), "hair": Color(0.10, 0.08, 0.07), "eyes": Color(0.25, 0.17, 0.10),
		"top": Color(0.30, 0.31, 0.34), "top2": Color(0.76, 0.83, 0.92), "accent": Color(0.48, 0.11, 0.16),
		"legs": Color(0.30, 0.31, 0.34), "shoes": Color(0.09, 0.07, 0.06), "sole": Color(0.05, 0.04, 0.04),
		"top_style": 1, "leg_style": 0, "hair_style": 0,
		"build": 1.0, "belly": 0.0, "height": 1.03,
	},
	"NEIGHBOUR": {
		"face_id": 1, "skin": Color(0.80, 0.60, 0.47), "hair": Color(0.16, 0.12, 0.09), "eyes": Color(0.30, 0.22, 0.14),
		"top": Color(0.12, 0.17, 0.38), "top2": Color(0.16, 0.45, 0.58), "accent": Color(0.92, 0.92, 0.90),
		"legs": Color(0.12, 0.17, 0.38), "shoes": Color(0.88, 0.88, 0.85), "sole": Color(0.72, 0.72, 0.68),
		"top_style": 3, "leg_style": 2, "hair_style": 3,
		"build": 1.15, "belly": 0.05, "height": 0.99,
	},
}

# The two officers (scripts/party/police.gd): navy jacket, shirt and tie, peaked cap; acc 128 = badge, epaulettes,
# duty belt and shoulder patch.
const POLICE := [
	{
		"name": "OFFICER 1", "face_id": 5.0, "skin": Color(0.83, 0.63, 0.50), "hair": Color(0.16, 0.11, 0.08), "eyes": Color(0.25, 0.17, 0.10),
		"top": Color(0.09, 0.12, 0.27), "top2": Color(0.62, 0.72, 0.88), "accent": Color(0.04, 0.04, 0.06),
		"legs": Color(0.08, 0.10, 0.22), "shoes": Color(0.05, 0.05, 0.06), "sole": Color(0.03, 0.03, 0.03),
		"hatc": Color(0.09, 0.12, 0.27), "top_style": 1, "leg_style": 0, "hair_style": 3, "hat": 6, "acc": 128,
		"build": 1.14, "belly": 0.02, "height": 1.01,
	},
	{
		"name": "OFFICER 2", "female": true, "face_id": float(Faces.MEN + 2), "skin": Color(0.92, 0.73, 0.60), "hair": Color(0.56, 0.38, 0.18),
		"eyes": Color(0.30, 0.45, 0.62),
		"top": Color(0.09, 0.12, 0.27), "top2": Color(0.62, 0.72, 0.88), "accent": Color(0.04, 0.04, 0.06),
		"legs": Color(0.08, 0.10, 0.22), "shoes": Color(0.05, 0.05, 0.06), "sole": Color(0.03, 0.03, 0.03),
		"hatc": Color(0.09, 0.12, 0.27), "top_style": 1, "leg_style": 0, "hair_style": 4, "hat": 6, "acc": 128,
		"build": 0.98, "belly": 0.0, "height": 0.95,
	},
]

# The two paramedics (scripts/party/ambulance.gd): red-orange jacket and trousers, silver reflective stripes;
# acc 256 = rescue kit (reflective bands and gloves in psx_char.gdshader).
const PARAMEDIC := [
	{
		"name": "PARAMEDIC 1", "face_id": 5.0, "skin": Color(0.70, 0.49, 0.35), "hair": Color(0.09, 0.07, 0.06), "eyes": Color(0.25, 0.17, 0.10),
		"top": Color(0.90, 0.26, 0.05), "top2": Color(0.98, 0.45, 0.05), "accent": Color(0.82, 0.88, 0.80),
		"legs": Color(0.82, 0.20, 0.05), "shoes": Color(0.07, 0.07, 0.08), "sole": Color(0.03, 0.03, 0.03),
		"top_style": 3, "leg_style": 2, "hair_style": 0, "acc": 256, "build": 1.08, "belly": 0.0, "height": 1.0,
	},
	{
		"name": "PARAMEDIC 2", "female": true, "face_id": float(Faces.MEN + 4), "skin": Color(0.93, 0.76, 0.64), "hair": Color(0.20, 0.12, 0.07),
		"hair2": Color(0.36, 0.22, 0.12), "eyes": Color(0.32, 0.46, 0.30),
		"top": Color(0.90, 0.26, 0.05), "top2": Color(0.98, 0.45, 0.05), "accent": Color(0.82, 0.88, 0.80),
		"legs": Color(0.82, 0.20, 0.05), "shoes": Color(0.07, 0.07, 0.08), "sole": Color(0.03, 0.03, 0.03),
		"top_style": 3, "leg_style": 2, "hair_style": 10, "acc": 256, "build": 0.97, "belly": 0.0, "height": 0.95,
	},
]

# The player's seven flatmates, each with their own hair, colour, top, height and extras:
# Juan (black curls, red football shirt), Sophia (long blonde, pink star tee, flares), Katharina (black bun, yellow
# track jacket), Sophie (small, ginger ponytail, glasses, green flannel), Caro (black bob, wine roll neck, mini skirt),
# Johannes (tall and thin, blond curtains, glasses, striped polo), Pia (teal beanie, violet hair, orange body warmer).
const FLATMATES := {
	"Juan": {
		"name": "Juan", "face_id": 8.0, "skin": Color(0.74, 0.53, 0.38), "hair": Color(0.08, 0.06, 0.06), "eyes": Color(0.25, 0.17, 0.10),
		"top": Color(0.76, 0.10, 0.10), "top2": Color(0.92, 0.91, 0.88), "accent": Color(0.94, 0.92, 0.88),
		"legs": Color(0.10, 0.10, 0.12), "shoes": Color(0.88, 0.88, 0.85), "sole": Color(0.70, 0.70, 0.68),
		"print_id": 0.0, "top_style": 8, "leg_style": 2, "hair_style": 8, "acc": 5, "build": 1.04, "belly": 0.0, "height": 0.95,
	},
	"Sophia": {
		"name": "Sophia", "female": true, "face_id": float(Faces.MEN), "skin": Color(0.95, 0.78, 0.67), "hair": Color(0.86, 0.70, 0.38),
		"hair2": Color(0.97, 0.88, 0.62), "eyes": Color(0.30, 0.50, 0.72),
		"top": Color(0.92, 0.40, 0.60), "top2": Color(0.95, 0.94, 0.92), "accent": Color(0.95, 0.94, 0.92),
		"legs": Color(0.38, 0.48, 0.64), "shoes": Color(0.88, 0.88, 0.85), "sole": Color(0.72, 0.72, 0.68),
		"print_id": 2.0, "top_style": 0, "leg_style": 5, "hair_style": 2, "acc": 34, "build": 0.93, "belly": 0.0, "height": 0.93,
	},
	"Katharina": {
		"name": "Katharina", "female": true, "face_id": float(Faces.MEN + 3), "skin": Color(0.52, 0.35, 0.24), "hair": Color(0.07, 0.05, 0.05),
		"hair2": Color(0.14, 0.10, 0.08), "eyes": Color(0.24, 0.15, 0.08),
		"top": Color(0.94, 0.76, 0.14), "top2": Color(0.12, 0.12, 0.14), "accent": Color(0.92, 0.91, 0.88),
		"legs": Color(0.13, 0.15, 0.30), "shoes": Color(0.13, 0.13, 0.14), "sole": Color(0.88, 0.88, 0.85),
		"top_style": 3, "leg_style": 2, "hair_style": 10, "acc": 32, "build": 1.04, "belly": 0.0, "height": 0.96,
	},
	"Sophie": {
		"name": "Sophie", "female": true, "face_id": float(Faces.MEN + 5), "skin": Color(0.95, 0.80, 0.70), "hair": Color(0.70, 0.28, 0.07),
		"hair2": Color(0.86, 0.42, 0.12), "eyes": Color(0.32, 0.46, 0.30),
		"top": Color(0.10, 0.36, 0.22), "top2": Color(0.05, 0.11, 0.09), "accent": Color(0.90, 0.80, 0.40),
		"legs": Color(0.15, 0.20, 0.34), "shoes": Color(0.38, 0.25, 0.16), "sole": Color(0.16, 0.10, 0.06),
		"top_style": 5, "leg_style": 1, "hair_style": 4, "acc": 4, "build": 0.95, "belly": 0.0, "height": 0.875,
	},
	"Caro": {
		"name": "Caro", "female": true, "face_id": float(Faces.MEN + 8), "skin": Color(0.87, 0.67, 0.53), "hair": Color(0.10, 0.07, 0.08),
		"hair2": Color(0.20, 0.13, 0.12), "eyes": Color(0.34, 0.22, 0.11),
		"top": Color(0.45, 0.07, 0.14), "top2": Color(0.45, 0.07, 0.14), "accent": Color(0.90, 0.72, 0.30),
		"legs": Color(0.09, 0.09, 0.10), "socks": Color(0.16, 0.13, 0.15), "shoes": Color(0.07, 0.06, 0.06), "sole": Color(0.04, 0.03, 0.03),
		"top_style": 2, "leg_style": 6, "hair_style": 7, "acc": 33, "build": 0.98, "belly": 0.0, "height": 0.945,
	},
	"Johannes": {
		"name": "Johannes", "face_id": 12.0, "skin": Color(0.93, 0.76, 0.64), "hair": Color(0.72, 0.54, 0.28), "hair2": Color(0.90, 0.76, 0.48),
		"eyes": Color(0.42, 0.46, 0.50), "top": Color(0.90, 0.90, 0.87), "top2": Color(0.14, 0.22, 0.46), "accent": Color(0.14, 0.22, 0.46),
		"legs": Color(0.68, 0.57, 0.38), "shoes": Color(0.24, 0.14, 0.08), "sole": Color(0.12, 0.08, 0.05),
		"print_id": 4.0, "top_style": 7, "leg_style": 0, "hair_style": 6, "acc": 4, "build": 0.9, "belly": 0.0, "height": 1.04,
	},
	"Pia": {
		"name": "Pia", "female": true, "face_id": float(Faces.MEN + 6), "skin": Color(0.90, 0.70, 0.57), "hair": Color(0.44, 0.18, 0.58),
		"hair2": Color(0.62, 0.34, 0.76), "eyes": Color(0.30, 0.45, 0.62),
		"top": Color(0.90, 0.42, 0.08), "top2": Color(0.50, 0.52, 0.55), "accent": Color(0.13, 0.17, 0.36),
		"legs": Color(0.36, 0.38, 0.23), "shoes": Color(0.62, 0.50, 0.34), "sole": Color(0.30, 0.22, 0.14),
		"hatc": Color(0.08, 0.50, 0.52), "top_style": 11, "leg_style": 3, "hair_style": 9, "hat": 4, "acc": 34,
		"build": 1.0, "belly": 0.0, "height": 0.91,
	},
}

# ---------------------------------------------------------------- random guests
# Every guest is one of the party types below (CAST_M / CAST_F): a coherent early-2000s outfit whose hair, hat, top, trousers,
# print and colours are drawn from that type's own short lists. The types come from a shuffled deck, men and women in
# turn, so people who are created together never look like copies. Height is gaussian per sex, build varies.
const SKINS := [Color(0.95, 0.78, 0.67), Color(0.90, 0.70, 0.57), Color(0.82, 0.62, 0.47), Color(0.70, 0.49, 0.35), Color(0.52, 0.35, 0.24), Color(0.38, 0.25, 0.18)]
const EYES := [Color(0.30, 0.50, 0.72), Color(0.32, 0.46, 0.30), Color(0.34, 0.22, 0.11), Color(0.42, 0.46, 0.50)]
# [hair, tips / highlights]; the first DARK entries also go with dark skin
const HAIRS := [[Color(0.10, 0.08, 0.08), Color(0.18, 0.13, 0.11)], [Color(0.17, 0.11, 0.08), Color(0.36, 0.20, 0.11)], [Color(0.12, 0.09, 0.08), Color(0.42, 0.24, 0.12)],
	[Color(0.33, 0.20, 0.11), Color(0.55, 0.36, 0.18)], [Color(0.42, 0.28, 0.15), Color(0.84, 0.68, 0.38)], [Color(0.72, 0.54, 0.28), Color(0.92, 0.80, 0.52)],
	[Color(0.88, 0.76, 0.50), Color(0.97, 0.90, 0.70)], [Color(0.56, 0.24, 0.10), Color(0.74, 0.38, 0.16)], [Color(0.42, 0.07, 0.10), Color(0.62, 0.12, 0.14)]]
const DARK := 3
const TIPS := Color(0.95, 0.86, 0.56)      # bleached tips on gelled hair
const BLACK := Color(0.11, 0.11, 0.12)
const WHITE := Color(0.88, 0.88, 0.86)
const GREY := Color(0.54, 0.55, 0.57)
const NAVY := Color(0.13, 0.17, 0.36)
const RED := Color(0.70, 0.12, 0.11)
const ORANGE := Color(0.88, 0.42, 0.10)
const YELLOW := Color(0.92, 0.76, 0.22)
const GREEN := Color(0.16, 0.42, 0.24)
const OLIVE := Color(0.36, 0.38, 0.23)
const SKY := Color(0.42, 0.64, 0.84)
const BLUE := Color(0.16, 0.32, 0.68)
const PINK := Color(0.90, 0.46, 0.62)
const LILAC := Color(0.62, 0.50, 0.78)
const TEAL := Color(0.12, 0.46, 0.48)
const BROWN := Color(0.38, 0.25, 0.16)
const SAND := Color(0.70, 0.60, 0.43)
const WINE := Color(0.42, 0.10, 0.17)
const DENIM := [Color(0.24, 0.34, 0.54), Color(0.15, 0.20, 0.34), Color(0.38, 0.48, 0.64), Color(0.16, 0.17, 0.21)]
const CARGO := [OLIVE, SAND, BLACK, GREY]
# type: hair styles, hats, tops, trousers (0 = none / style ids; repeats weight), cols = [top, top2, accent], prints, acc (one is drawn)
const CAST_M := [
	{"id": "skater", "hair": [6, 9, 0], "hat": [0, 0, 4, 2], "top": [12, 0, 4], "leg": [4, 7], "acc": [2, 16, 18], "print": [1, 2, 6],
		"cols": [[BLACK, GREY, RED], [RED, WHITE, YELLOW], [GREEN, WHITE, ORANGE], [NAVY, SAND, ORANGE]]},
	{"id": "clubber", "hair": [5, 5, 11], "hat": [0], "top": [6, 6, 7], "leg": [1, 0], "acc": [1, 5, 1], "print": [0, 2, 3],
		"cols": [[ORANGE, YELLOW, WHITE], [SKY, WHITE, WHITE], [BLACK, RED, WHITE], [WINE, PINK, BLACK]]},
	{"id": "football", "hair": [0, 5, 3], "hat": [0], "top": [8], "leg": [2, 1], "acc": [0, 4], "print": [0, 2, 4],
		"cols": [[RED, WHITE, WHITE], [SKY, WHITE, NAVY], [YELLOW, GREEN, GREEN], [ORANGE, BLACK, BLACK], [WHITE, NAVY, NAVY]]},
	{"id": "tracksuit", "hair": [3, 0, 3], "hat": [0, 1, 3], "top": [3], "leg": [2], "acc": [1, 0], "print": [0], "match": true,
		"cols": [[NAVY, SKY, WHITE], [BLACK, RED, WHITE], [GREEN, WHITE, YELLOW], [GREY, NAVY, WHITE]]},
	{"id": "hiphop", "hair": [3, 3, 0], "hat": [5, 2, 3], "top": [8, 0], "leg": [4], "acc": [1, 17], "print": [4, 0],
		"cols": [[WHITE, BLUE, BLUE], [WINE, YELLOW, YELLOW], [NAVY, GREY, WHITE], [BLACK, WHITE, ORANGE]]},
	{"id": "student", "hair": [8, 6, 9], "hat": [0], "top": [5, 6], "leg": [1, 0], "acc": [4], "print": [4],
		"cols": [[RED, BLACK, WHITE], [BLUE, WHITE, YELLOW], [GREEN, NAVY, YELLOW], [BROWN, SAND, RED]]},
	{"id": "rocker", "hair": [2, 9, 11], "hat": [0, 0, 5], "top": [0], "leg": [3, 1], "acc": [18, 19], "print": [6, 2, 1],
		"cols": [[BLACK, YELLOW, RED], [BLACK, WHITE, GREY], [BLACK, ORANGE, YELLOW]]},
	{"id": "smart", "hair": [0, 5], "hat": [0], "top": [7, 2], "leg": [0], "acc": [4], "print": [0, 2, 4],
		"cols": [[WHITE, NAVY, RED], [TEAL, WHITE, WHITE], [SAND, BROWN, BROWN], [PINK, WHITE, WHITE]]},
	{"id": "surfer", "hair": [6, 9, 8], "hat": [0, 3], "top": [6], "leg": [7], "acc": [2, 1], "print": [2],
		"cols": [[SKY, WHITE, WHITE], [RED, YELLOW, WHITE], [TEAL, YELLOW, WHITE]]},
	{"id": "vest", "hair": [0, 3, 5], "hat": [0, 4, 1], "top": [11, 4], "leg": [1, 3], "acc": [0], "print": [1],
		"cols": [[ORANGE, GREY, NAVY], [NAVY, WHITE, RED], [BLACK, WINE, GREY], [BLUE, GREY, YELLOW]]},
	{"id": "tee", "hair": [0, 8, 3], "hat": [0, 1], "top": [0], "leg": [1, 3], "acc": [4, 2], "print": [5, 7, 3, 4],
		"cols": [[WHITE, NAVY, RED], [YELLOW, BROWN, BROWN], [SKY, WHITE, NAVY], [GREY, WHITE, YELLOW]]},
]
const CAST_F := [
	{"id": "pop", "hair": [2, 9], "hat": [0], "top": [10], "leg": [5, 3], "acc": [41, 40], "print": [2, 4, 0],
		"cols": [[PINK, WHITE, WHITE], [WHITE, PINK, PINK], [SKY, WHITE, NAVY], [RED, WHITE, BLACK]]},
	{"id": "tank", "hair": [4, 10, 2], "hat": [0, 0, 5], "top": [9], "leg": [5, 1], "acc": [33, 97, 41], "print": [0, 2, 4],
		"cols": [[BLACK, WHITE, PINK], [TEAL, WHITE, WHITE], [WINE, PINK, PINK], [LILAC, WHITE, WHITE]]},
	{"id": "raver", "hair": [10, 7], "hat": [0, 3], "top": [9, 10], "leg": [3, 4], "acc": [66, 98], "print": [4, 2],
		"cols": [[ORANGE, YELLOW, YELLOW], [GREEN, WHITE, YELLOW], [WHITE, ORANGE, SKY]]},
	{"id": "sporty", "hair": [4, 4, 10], "hat": [0, 1], "top": [3], "leg": [2, 5], "acc": [32], "print": [0], "match": true,
		"cols": [[PINK, WHITE, WHITE], [SKY, NAVY, WHITE], [BLACK, PINK, WHITE], [WINE, SAND, WHITE]]},
	{"id": "skirt", "hair": [7, 9, 2], "hat": [0], "top": [0, 7], "leg": [6], "acc": [64, 32], "print": [2, 3, 5],
		"cols": [[RED, WHITE, WHITE], [BLACK, PINK, WHITE], [YELLOW, WHITE, BROWN], [WHITE, RED, BLACK]]},
	{"id": "hoodie", "hair": [4, 2, 9], "hat": [0, 0, 1], "top": [4], "leg": [1, 5], "acc": [32], "print": [1, 0],
		"cols": [[GREY, GREY, PINK], [NAVY, NAVY, WHITE], [LILAC, LILAC, WHITE], [WINE, WINE, SAND]]},
	{"id": "student", "hair": [7, 8, 10], "hat": [0], "top": [5, 2], "leg": [1, 0], "acc": [4], "print": [4],
		"cols": [[SKY, WHITE, NAVY], [RED, SAND, BLACK], [TEAL, SAND, ORANGE], [BROWN, SAND, ORANGE]]},
	{"id": "skater", "hair": [2, 9, 7], "hat": [4, 2, 0], "top": [12], "leg": [4, 7], "acc": [16, 18], "print": [2, 1, 7],
		"cols": [[BLACK, PINK, PINK], [RED, BLACK, YELLOW], [TEAL, WHITE, YELLOW]]},
	{"id": "glam", "hair": [9, 10, 7], "hat": [0], "top": [2, 9], "leg": [6, 0], "acc": [33, 32], "print": [0],
		"cols": [[WINE, SAND, YELLOW], [BLACK, WHITE, WINE], [SAND, BROWN, ORANGE]]},
	{"id": "vest", "hair": [2, 4, 8], "hat": [0, 4], "top": [11], "leg": [5, 1], "acc": [32], "print": [0],
		"cols": [[WHITE, PINK, SKY], [SKY, WHITE, WHITE], [PINK, GREY, WHITE], [BLACK, RED, GREY]]},
	{"id": "tee", "hair": [8, 4, 9], "hat": [0], "top": [0], "leg": [5, 3], "acc": [34, 40], "print": [1, 5, 4, 7],
		"cols": [[WHITE, RED, NAVY], [PINK, WHITE, WINE], [GREEN, YELLOW, WHITE], [SKY, BROWN, BROWN]]},
]
const SHOES := [[Color(0.86, 0.86, 0.84), Color(0.70, 0.70, 0.68)], [Color(0.13, 0.13, 0.14), Color(0.88, 0.88, 0.85)],
	[Color(0.62, 0.50, 0.34), Color(0.30, 0.22, 0.14)], [Color(0.55, 0.57, 0.60), Color(0.88, 0.88, 0.86)], [Color(0.16, 0.22, 0.42), Color(0.88, 0.88, 0.85)]]
const CROWN := 1.86              # crown height of the base mesh at scale 1 (metres)
const HEIGHT_M := [1.81, 0.055, 1.70, 1.94]   # men: mean, sd, lowest, highest (metres)
const HEIGHT_F := [1.70, 0.045, 1.62, 1.80]   # women

static var _deck := {true: [], false: []}
static var _turn := false
static var _last_face := -1

static func _any(rng: RandomNumberGenerator, a: Array) -> Variant:
	return a[rng.randi() % a.size()]

# Underage guests who slip into the party (15 to 17, 1.56 - 1.74 m; "kid": true): slim, ordinary teenage clothes, no
# jewellery. Body and face are never the female ones (no figure, no make-up, no beard); girls show by "girl" and
# their hair. jobs/kids_job.gd gives them a slightly bigger head.
const KID_FACES := [0, 3, 7]     # no beard, no shades; 7 wears glasses
const KID_HAIR := {false: [0, 6, 8, 3], true: [4, 4, 7, 2, 10, 9]}
const KID_CAST := {"hat": [0, 0, 0, 1, 2], "top": [0, 4, 4, 4, 12], "leg": [1, 1, 1, 4], "print": [1, 2, 4, 5, 7],
	"cols": [[RED, WHITE, WHITE], [SKY, WHITE, NAVY], [YELLOW, BLUE, BLUE], [GREEN, WHITE, YELLOW], [ORANGE, NAVY, WHITE], [NAVY, YELLOW, RED]]}

static func kid(rng: RandomNumberGenerator) -> Dictionary:
	var girl := rng.randf() < 0.5
	var h := rng.randf_range(1.56, 1.74)
	var hat: int = _any(rng, KID_CAST.hat)
	var hair_style: int = _any(rng, KID_HAIR[girl])
	if hat != 0 and hair_style == 8:
		hair_style = 0
	var t := {
		"name": "KID %s %.2fm" % ["F" if girl else "M", h], "kid": true, "girl": girl, "female": false,
		"hair_style": hair_style, "hat": hat, "top_style": _any(rng, KID_CAST.top), "leg_style": _any(rng, KID_CAST.leg),
		"acc": 0, "build": rng.randf_range(0.86, 0.92), "belly": 0.0, "height": h / CROWN, "height_m": h,
		"socks": WHITE, "_cast": KID_CAST,
	}
	recolour(t, rng)
	t["face_id"] = float(_any(rng, KID_FACES))
	return t

# A guest of that gender.
static func guest(rng: RandomNumberGenerator, female: bool) -> Dictionary:
	_turn = not female
	return random_guest(rng)

# The player's look, the same everywhere for a whole round: player.gd draws a new one when the house is built.
static var _avatar := {}

static func avatar() -> Dictionary:
	return _avatar if not _avatar.is_empty() else new_avatar()

# Bare forearms and no watch like the arms in first person; no hat, mane or print: the fight looks over their shoulder.
static func new_avatar() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_avatar = _an_avatar(rng, rng.randf() < 0.5)
	return _avatar

# Co-op: the look chosen in the lobby is this round's look.
static func set_avatar(t: Dictionary) -> void:
	_avatar = t

# Always the same look for the same number (scripts/net/looks.gd); the decks of the guests are left as they were.
static func seeded_avatar(number: int, female: bool) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = number
	var deck: Dictionary = _deck.duplicate(true)
	var turn: bool = _turn
	reset_decks()
	var t := _an_avatar(rng, female)
	_deck = deck
	_turn = turn
	return t

# Before a seeded series of random_guest(): the same people on every computer.
static func reset_decks() -> void:
	_deck = {true: [], false: []}
	_turn = false

static func _an_avatar(rng: RandomNumberGenerator, female: bool) -> Dictionary:
	var t := {}
	for i in 60:
		t = guest(rng, female)
		if int(t.top_style) in [0, 6, 7, 8, 9] and not int(t.hair_style) in [2, 8, 9]:
			break
	if not int(t.top_style) in [0, 6, 7, 8, 9]:
		t["top_style"] = 0
	if int(t.hair_style) in [2, 8, 9]:
		t["hair_style"] = 4 if female else 0
	t.merge({"name": "YOU", "hat": 0, "acc": 0, "print_id": 0.0, "belly": 0.0, "height": 1.0, "height_m": CROWN}, true)
	return t

static func random_guest(rng: RandomNumberGenerator) -> Dictionary:
	_turn = not _turn
	var female := _turn
	var deck: Array = _deck[female]
	var cast: Array = CAST_F if female else CAST_M
	if deck.is_empty():
		for i in cast.size():
			deck.insert(rng.randi() % (i + 1), i)
	var c: Dictionary = cast[deck.pop_back()]
	var hd: Array = HEIGHT_F if female else HEIGHT_M
	var h := clampf(rng.randfn(hd[0], hd[1]), hd[2], hd[3])
	var hair_style: int = _any(rng, c.hair)
	var hat: int = _any(rng, c.hat)
	if hat != 0 and hair_style in [5, 11]:
		hair_style = 0
	if hat != 0 and hair_style == 8:
		hair_style = 9
	var t := {
		"name": "GUEST %s %s %.2fm" % ["F" if female else "M", c.id, h],
		"female": female,
		"hair_style": hair_style, "hat": hat,
		"top_style": _any(rng, c.top), "leg_style": _any(rng, c.leg), "acc": _any(rng, c.acc),
		"build": rng.randf_range(0.93, 1.03) if female else rng.randf_range(0.92, 1.14),
		"belly": 0.0 if female or rng.randf() < 0.65 else rng.randf_range(0.015, 0.05),
		"height": h / CROWN, "height_m": h,
		"socks": _any(rng, [BLACK, BLACK, WINE, Color(0.20, 0.20, 0.24)]) if female else WHITE,
		"_cast": c,
	}
	recolour(t, rng)
	return t

# New face, skin, hair colour, clothes colours and print for the same cut of clothes and hair
# (extras.gd: every extra gets its own, on a shared mesh).
static func recolour(t: Dictionary, rng: RandomNumberGenerator) -> void:
	var c: Dictionary = t["_cast"]
	var female: bool = t.female
	var skin := rng.randi() % SKINS.size()
	if rng.randf() < 0.35:
		skin = rng.randi() % 3
	var hue := rng.randi() % (DARK if skin >= 3 else HAIRS.size())
	if hue >= HAIRS.size() - 2 and rng.randf() < 0.5:   # redheads are rare
		hue = rng.randi() % (HAIRS.size() - 2)
	var hairs: Array = HAIRS[hue]
	t["skin"] = SKINS[skin]
	t["eyes"] = EYES[2 if skin >= 3 else rng.randi() % EYES.size()]
	t["hair"] = hairs[0]
	t["hair2"] = TIPS if t.hair_style in [5, 11] and rng.randf() < 0.6 else hairs[1]
	var cols: Array = _any(rng, c.cols)
	t["top"] = cols[0]
	t["top2"] = cols[1]
	t["accent"] = cols[2]
	match int(t.leg_style):
		1, 4, 5: t["legs"] = _any(rng, DENIM)
		3, 7: t["legs"] = _any(rng, CARGO)
		2: t["legs"] = cols[0] if c.has("match") else _any(rng, [BLACK, NAVY, GREY])
		6: t["legs"] = _any(rng, [DENIM[0], DENIM[1], BLACK, WINE])
		_: t["legs"] = _any(rng, [SAND, BLACK, NAVY, BROWN, GREY])
	var shoe: Array = _any(rng, SHOES)
	t["shoes"] = shoe[0]
	t["sole"] = shoe[1]
	t["hatc"] = _any(rng, [cols[0], cols[1], BLACK, NAVY])
	if t["hatc"] == cols[2]:
		t["hatc"] = BLACK
	for k: String in ["top", "top2", "accent", "legs", "hatc"]:   # washed, faded or bought elsewhere: never quite the same shade
		var q: Color = t[k]
		q.h = fposmod(q.h + rng.randf_range(-0.03, 0.03), 1.0)
		q.v = clampf(q.v * rng.randf_range(0.85, 1.12), 0.08, 0.92)
		t[k] = q
	t["print_id"] = float(_any(rng, c.print))
	var n := Faces.WOMEN if female else Faces.MEN
	var f := rng.randi() % n
	if f == _last_face:
		f = (f + 1) % n
	_last_face = f
	t["face_id"] = float(f + (Faces.MEN if female else 0))
