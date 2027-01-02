# Furniture/decor catalogue. Each category module (scripts/props/<category>.gd) declares
#   const ITEMS := {type: {"name": String, "size": Vector3 (w, h, d), "colorable": bool, "color": Color, "solid": bool}}
#   static func build(type: String, p) -> void    # p = prop.gd context (helpers + root/color/size/solid)
# Items are built around a local origin at the floor footprint centre, front facing +z. Wall decor
# (posters, mirrors) has its back at local z = 0 and is placed with pos.y = height above the floor.
extends RefCounted

const Prop = preload("res://scripts/props/prop.gd")
const MODULES := {
	"tables": preload("res://scripts/props/tables.gd"), "chairs": preload("res://scripts/props/chairs.gd"),
	"posters": preload("res://scripts/props/posters.gd"), "beds": preload("res://scripts/props/beds.gd"),
	"closets": preload("res://scripts/props/closets.gd"), "audio": preload("res://scripts/props/audio.gd"),
	"bathroom": preload("res://scripts/props/bathroom.gd"), "bar": preload("res://scripts/props/bar.gd"),
	"hallway": preload("res://scripts/props/hallway.gd"), "dj": preload("res://scripts/props/dj.gd"),
	"games": preload("res://scripts/props/games.gd"), "jobs": preload("res://scripts/props/jobs.gd"),
	"storage": preload("res://scripts/props/storage.gd"), "decor": preload("res://scripts/props/decor.gd"),
	"vehicles": preload("res://scripts/props/vehicles.gd"), "medic": preload("res://scripts/props/medic.gd"),
	"kitchen": preload("res://scripts/props/kitchen.gd"), "shots": preload("res://scripts/props/shots.gd"),
	"plants": preload("res://scripts/props/plants.gd"), "living": preload("res://scripts/props/living.gd"),
	"living_decor": preload("res://scripts/props/living_decor.gd"), "game_tables": preload("res://scripts/props/game_tables.gd"),
	"statues_c": preload("res://scripts/props/statues_c.gd"), "statues_d": preload("res://scripts/props/statues_d.gd"), "statues_e": preload("res://scripts/props/statues_e.gd"),
	"statues_a": preload("res://scripts/props/statues_a.gd"), "statues_b": preload("res://scripts/props/statues_b.gd"),
	"trophy_shelf": preload("res://scripts/props/trophy_shelf.gd"),
	"rooms_a": preload("res://scripts/props/rooms_a.gd"), "rooms_b": preload("res://scripts/props/rooms_b.gd"),
}

static var _items := {}

# type -> item dict (module ITEMS plus "category").
static func items() -> Dictionary:
	if _items.is_empty():
		for cat in MODULES:
			var its: Dictionary = MODULES[cat].ITEMS
			for type in its:
				var it: Dictionary = its[type].duplicate()
				it["category"] = cat
				_items[type] = it
	return _items

# Builds one item. color: Color, "#rrggbb" string or null (default); size: Vector3, [w, h, d] or null (default).
static func make(type: String, color: Variant = null, size: Variant = null) -> Node3D:
	var root := Node3D.new()
	root.name = type
	root.set_meta("type", type)
	root.set_meta("made", [type, color, size])   # co-op: made again on the other computers (net/mirror.gd)
	root.add_to_group("catalog")
	var it: Dictionary = items().get(type, {})
	if it.is_empty():
		push_warning("catalog: unknown type " + type)
		return root
	var c: Color = it.color
	if color is Color:
		c = color
	elif color is String and color != "":
		c = Color(color)
	var s: Vector3 = it.size
	if size is Vector3:
		s = size
	elif size is Array and size.size() == 3:
		s = Vector3(size[0], size[1], size[2])
	var p := Prop.new(root, c, s, it.get("solid", true))
	MODULES[it.category].build(type, p)
	return root

# Default mount height (m above the floor) for wall items (catalogue "wall": true); an item's own "wall_y" key wins,
# unlisted = 1.4, posters 1.5.
const WALL_Y := {"mirror": 1.25, "towel_radiator": 0.0, "towel_rail": 1.2, "hall_whiteboard": 1.35, "hall_wg_board": 1.2,
	"hall_wall_switch": 1.15, "hall_radiator": 0.0, "hall_wall_poster": 1.3, "hall_wall_picture": 1.55}

static func is_wall(type: String) -> bool:
	return bool(items().get(type, {}).get("wall", false))

static func wall_y(type: String) -> float:
	var it: Dictionary = items().get(type, {})
	if it.has("wall_y"):
		return float(it.wall_y)
	if it.get("category", "") == "posters":
		return 1.5
	return float(WALL_Y.get(type, 1.4))
