# Room keys and party rules (static). A room key is "<level>:<name>", e.g. "1:Room 5"; "" = outside.
# Rects come from house_layout.gd (data/layout.json): [x1, z1, x2, z2].
extends RefCounted

const L = preload("res://scripts/house_layout.gd")

const LOCKED := ["0:Room 1", "0:Room 2", "0:Room 3", "0:Kitchen", "1:Room 4", "1:Room 6", "1:Room 7", "2:Room 8"]
const PARTY := ["1:Room 5", "2:Living room"]
# The property outside the house (garden, driveway, garage): x1, z1, x2, z2 (hedges / street fence).
const PROPERTY := [-8.5, -13.3, 19.5, 20.6]

static var open_all := false   # acts 1 and 3: every room can be entered, its door locks by hand (acts/haul.gd)

static func key(lvl: int, name: String) -> String:
	return "%d:%s" % [lvl, name]

static func level_of(key_: String) -> int:
	return int(key_.get_slice(":", 0))

static func name_of(key_: String) -> String:
	return key_.substr(key_.find(":") + 1)

static func level_at(y: float) -> int:
	return L.level_at(y)

# Room key containing p, or "" outside every room.
static func room_at(p: Vector3) -> String:
	var lvl := L.level_at(p.y + 0.05)
	var rooms: Dictionary = L.LEVELS[lvl].rooms
	for n: String in rooms:
		var r: Array = rooms[n]
		if p.x >= float(r[0]) and p.x <= float(r[2]) and p.z >= float(r[1]) and p.z <= float(r[3]):
			return key(lvl, n)
	return ""

# [x1, z1, x2, z2] or [].
# What people call it.
static func shown(key_: String) -> String:
	return "Nico's room" if key_ == "1:Room 5" else name_of(key_)

# For the player: "Hallway, 1st floor". "outside" where no room is.
static func words_for(p: Vector3) -> String:
	var k := room_at(p)
	return "outside" if k == "" else "%s, %s" % [shown(k), ["ground floor", "1st floor", "attic"][level_of(k)]]

const FLOORS := ["ground floor", "1st floor", "attic"]
const SHORT_NAMES := {"Bathroom": "Bath", "Hallway": "Hall", "Living room": "Living", "Nico's room": "Nico's", "Entrance": "Entry", "Balcony": "Balc."}
const SHORT_FLOORS := {"ground floor": "gr. fl.", "1st floor": "1st fl.", "attic": "attic"}
const REPEATED := ["Bathroom", "Hallway", "Balcony"]   # on more than one floor

# Where to go: "Bathroom, 1st floor", "Garage", "Front door", "Garden", "Stairs"; "" = no place (INF).
static func place(p: Vector3) -> String:
	if p == Vector3.INF:
		return ""
	if room_at(p) != "":
		return words_for(p)
	var s: Array = L.STAIRWELL
	if p.x >= float(s[0]) and p.x <= float(s[2]) and p.z >= float(s[1]) and p.z <= float(s[3]):
		return "Stairs"
	var Garage: GDScript = load("res://scripts/garage.gd")   # (not preload: it needs the autoloads, tools started with -s do not have them yet)
	if p.x >= L.X0 - 5.675 and p.x < L.X0 and p.z >= Garage.Z0 and p.z <= Garage.Z1:
		return "Garage"
	if p.x >= L.X0 - 3.0 and p.x < L.X0 and p.z >= 9.5 and p.z <= 12.6:   # the door in the west wall and its step
		return "Front door"
	return "Garden"

static func place_short(p: Vector3) -> String:
	return _short(place(p))

static func _short(words: String) -> String:
	var parts := words.split(", ")
	for i in parts.size():
		parts[i] = str(SHORT_NAMES.get(parts[i], SHORT_FLOORS.get(parts[i], parts[i])))
	return " ".join(parts)

# What `text` does not say yet about where p is: all of place(p), only the room or the floor, or "".
static func place_beside(text: String, p: Vector3, short := false) -> String:
	var words := place(p)
	if words == "":
		return ""
	var parts := words.split(", ")
	var low := text.to_lower()
	var named := low.contains(parts[0].to_lower())
	var floored := parts.size() > 1 and low.contains(parts[1].to_lower())
	if named:
		words = parts[1] if not floored and parts[0] in REPEATED else ""
	elif floored:
		words = parts[0]
	return _short(words) if short else words

static func rect(key_: String) -> Array:
	if key_ == "":
		return []
	return L.room(level_of(key_), name_of(key_))

static func all_keys() -> Array:
	var out := []
	for lvl in L.LEVELS.size():
		for n: String in L.LEVELS[lvl].rooms:
			out.append(key(lvl, n))
	return out

static func centre(key_: String) -> Vector3:
	var r := rect(key_)
	if r.is_empty():
		return Vector3.ZERO
	return Vector3((float(r[0]) + float(r[2])) * 0.5, L.base(level_of(key_)), (float(r[1]) + float(r[3])) * 0.5)

static func is_locked(key_: String) -> bool:
	return key_ in LOCKED and not open_all

static func is_party(key_: String) -> bool:
	return key_ in PARTY

static func is_bathroom(key_: String) -> bool:
	return name_of(key_) == "Bathroom"

static func is_balcony(key_: String) -> bool:
	return name_of(key_) == "Balcony"

# Guests (heroes and extras) may stand here: not a locked room, not a bathroom (heroes enter those only to pee).
static func open_to_guests(key_: String) -> bool:
	return not is_locked(key_) and not is_bathroom(key_)

static func in_property(p: Vector3) -> bool:
	return p.x > PROPERTY[0] and p.x < PROPERTY[2] and p.z > PROPERTY[1] and p.z < PROPERTY[3]
