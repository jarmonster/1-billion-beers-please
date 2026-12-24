# House layout data. Metres. x: west(X0) -> east(W), z: north/back yard(N) -> south/street(D).
# Defaults live here; the editor edits these static vars at runtime and saves them to res://data/layout.json,
# which load_data() reads back on the next start (missing file => defaults). Callers just use L.X.
extends RefCounted

const PATH := "res://data/layout.json"
const SLAB := 0.2        # floor slab thickness

static var X0 := 0.0     # west edge
static var W := 18.0     # east edge
static var N := -1.7     # north edge (garden side)
static var D := 14.85    # south edge (street side)
static var HEIGHTS := [3.0, 3.0, 3.0]   # floor-to-floor height per level (top level: eaves height of the roof base)

static var STAIRWELL := [0.0, 5.7, 3.9, 9.75]         # x1, z1, x2, z2 (same on every level; shares the hallway band)
static var BALCONY := [14.175, -1.7, 18.0, 5.7]       # ground + 1st floor, stacked
static var SLAB_PIECES := [[0.0, -1.7, 3.9, 5.7], [0.0, 9.75, 3.9, 14.85], [3.9, -1.7, 14.175, 14.85], [14.175, 5.7, 18.0, 14.85]]

# Gambrel roof profile (x, y absolute) across the house; ridge runs north-south.
static var ROOF := [[-0.9, 6.0], [2.1, 10.8], [9.0, 13.8], [15.9, 10.8], [18.9, 6.0]]

# Gable window centre x: north gable, south gable (above the kitchen / Room 7 windows at x = 10.2).
static var GABLE_WINDOWS := [9.0, 10.2]

# opening kinds: [bottom, top] above the floor
const OPEN := {"door": [0.0, 2.3], "glass_door": [0.0, 2.4], "window": [1.0, 2.3], "small_window": [1.5, 2.2], "bath_window": [1.2, 2.25]}

# wall: [x1, z1, x2, z2, material, [[t_from_start, width, kind], ...], optional height (clamped to the level)]
# "stucco" = exterior wall (thick, full level height); "plaster" = interior.
static var LEVELS := [
	{
		"name": "Ground floor",
		"rooms": {
			"Room 1": [2.85, -1.7, 7.95, 5.7], "Room 2": [10.05, -1.7, 14.175, 5.7], "Balcony": [14.175, -1.7, 18.0, 5.7],
			"Hallway": [3.9, 5.7, 13.2, 9.75], "Entrance": [0.0, 9.75, 5.1, 12.0], "Bathroom": [0.0, 12.0, 5.1, 14.85],
			"Kitchen": [7.8, 9.75, 12.6, 14.85], "Room 3": [13.2, 5.7, 18.0, 14.85],
		},
		"solids": [[0.0, -1.7, 2.85, 5.7], [7.95, -1.7, 10.05, 5.7], [5.1, 9.75, 7.8, 14.85], [12.6, 9.75, 13.2, 14.85]],
		"walls": [
			[0.0, -1.7, 14.175, -1.7, "stucco", [[5.4, 1.8, "window"], [12.75, 1.8, "window"]]],
			[0.0, -1.7, 0.0, 14.85, "stucco", [[12.575, 1.5, "door"], [15.2, 0.9, "small_window"]]],
			[0.0, 14.85, 18.0, 14.85, "stucco", [[10.2, 1.8, "window"], [15.6, 1.8, "window"]]],
			[18.0, 5.7, 18.0, 14.85, "stucco", [[4.575, 1.8, "window"]]],
			[14.175, -1.7, 14.175, 5.7, "stucco", [[4.55, 2.4, "glass_door"]]],
			[14.175, 5.7, 18.0, 5.7, "stucco", [[1.9125, 1.35, "glass_door"]]],
			[0.0, 5.7, 14.175, 5.7, "plaster", [[6.9, 1.35, "door"], [10.95, 1.35, "door"]]],
			[13.2, 5.7, 13.2, 14.85, "plaster", [[2.025, 1.35, "door"]]],
			[5.1, 9.75, 13.2, 9.75, "plaster", [[4.35, 1.35, "door"]]],
			[0.0, 9.75, 3.9, 9.75, "plaster", []],
			[0.0, 12.0, 5.1, 12.0, "plaster", [[3.9, 1.2, "door"]]],
			[1.05, 7.725, 3.9, 7.725, "plaster", [], 9.0],         # stair centre wall (full level height)
		],
	},
	{
		"name": "1st floor",
		"rooms": {
			"Room 4": [1.65, -1.7, 7.2, 5.7], "Room 5": [7.65, -1.7, 14.175, 5.7], "Balcony": [14.175, -1.7, 18.0, 5.7],
			"Hallway": [3.9, 5.7, 13.2, 9.75], "Bathroom": [0.0, 9.75, 5.1, 14.85],
			"Room 7": [7.8, 9.75, 12.6, 14.85], "Room 6": [13.2, 5.7, 18.0, 14.85],
		},
		"solids": [[0.0, -1.7, 1.65, 5.7], [7.2, -1.7, 7.65, 5.7], [5.1, 9.75, 7.8, 14.85], [12.6, 9.75, 13.2, 14.85]],
		"walls": [
			[0.0, -1.7, 14.175, -1.7, "stucco", [[4.5, 1.8, "window"]]],
			[0.0, -1.7, 0.0, 14.85, "stucco", [[13.1, 1.2, "small_window"]]],
			[0.0, 14.85, 18.0, 14.85, "stucco", [[10.2, 1.8, "window"], [15.6, 1.8, "window"]]],
			[18.0, 5.7, 18.0, 14.85, "stucco", [[4.575, 1.8, "window"]]],
			[14.175, -1.7, 14.175, 5.7, "stucco", [[2.6, 1.8, "window"], [4.3, 1.0, "glass_door"]]],
			[14.175, 5.7, 18.0, 5.7, "stucco", []],
			[0.0, 5.7, 14.175, 5.7, "plaster", [[5.55, 1.35, "door"], [10.5, 1.35, "door"]]],
			[13.2, 5.7, 13.2, 14.85, "plaster", [[2.025, 1.35, "door"]]],
			[0.0, 9.75, 13.2, 9.75, "plaster", [[4.5, 0.9, "door"], [10.2, 1.35, "door"]]],
			[1.05, 7.725, 3.9, 7.725, "plaster", [], 9.0],
		],
	},
	{
		"name": "2nd floor",
		"rooms": {
			"Room 8": [1.5, -1.7, 18.0, 5.7], "Bathroom": [1.5, 9.75, 3.9, 14.85], "Living room": [3.9, 5.7, 18.0, 14.85],
		},
		"solids": [[13.2, 13.35, 16.5, 14.85]],
		"walls": [
			[1.5, -1.7, 1.5, 5.7, "plaster", []],                 # west knee walls; east side: the sloped ceiling runs down to the facade band
			[1.5, 9.75, 1.5, 14.85, "plaster", []],
			[1.5, 5.7, 18.0, 5.7, "plaster", [[6.75, 1.35, "door"]]],
			[3.9, 9.75, 3.9, 14.85, "plaster", [[2.55, 1.2, "door"]]],
			[1.5, 9.75, 3.9, 9.75, "plaster", []],
			[3.9, 7.725, 3.9, 9.75, "plaster", []],          # railing over stair void
			[0.0, 5.7, 1.5, 5.7, "plaster", []],                   # close the space behind the knee walls (stair void side)
			[0.0, 9.75, 1.5, 9.75, "plaster", []],
			[1.05, 7.725, 3.9, 7.725, "plaster", [], 1.0],
		],
	},
]

const KEYS := ["X0", "W", "N", "D", "HEIGHTS", "STAIRWELL", "BALCONY", "SLAB_PIECES", "ROOF", "GABLE_WINDOWS", "LEVELS"]
static var _loaded := false

# Floor y of level i.
static func base(i: int) -> float:
	var y := 0.0
	for k in i:
		y += float(HEIGHTS[k])
	return y

# Interior wall height of level i (floor up to the underside of the slab above).
static func wall_h(i: int) -> float:
	return float(HEIGHTS[i]) - SLAB

# Level index containing height y (clamped).
static func level_at(y: float) -> int:
	for i in LEVELS.size():
		if y < base(i + 1) - 0.1:
			return i
	return LEVELS.size() - 1

# Reads data/layout.json once per run (force: reload). Missing/broken file keeps the defaults.
static func load_data(force := false) -> void:
	if _loaded and not force:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary:
		push_warning("layout.json unreadable, using defaults")
		return
	from_dict(d)

static func save_data() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(to_dict(), "\t"))

static func to_dict() -> Dictionary:
	return {"X0": X0, "W": W, "N": N, "D": D, "HEIGHTS": HEIGHTS, "STAIRWELL": STAIRWELL, "BALCONY": BALCONY,
		"SLAB_PIECES": SLAB_PIECES, "ROOF": ROOF, "GABLE_WINDOWS": GABLE_WINDOWS, "LEVELS": LEVELS}.duplicate(true)

static func from_dict(d: Dictionary) -> void:
	X0 = d.get("X0", X0)
	W = d.get("W", W)
	N = d.get("N", N)
	D = d.get("D", D)
	HEIGHTS = d.get("HEIGHTS", HEIGHTS).duplicate(true)
	STAIRWELL = d.get("STAIRWELL", STAIRWELL).duplicate(true)
	BALCONY = d.get("BALCONY", BALCONY).duplicate(true)
	SLAB_PIECES = d.get("SLAB_PIECES", SLAB_PIECES).duplicate(true)
	ROOF = d.get("ROOF", ROOF).duplicate(true)
	GABLE_WINDOWS = d.get("GABLE_WINDOWS", GABLE_WINDOWS).duplicate(true)
	LEVELS = d.get("LEVELS", LEVELS).duplicate(true)

# Room rect [x1, z1, x2, z2] by name on a level (empty if missing).
static func room(level: int, name: String) -> Array:
	return LEVELS[level].rooms.get(name, [])
