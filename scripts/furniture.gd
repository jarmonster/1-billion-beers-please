# Places catalogue items from data/furniture.json. Called from house_builder.INTERIOR: build(h).
# Entry: {"id": int, "type": String, "level": int, "pos": [x, y, z] (y = height above that level's floor),
#         "rot_y": degrees, "color": "#rrggbb" or null (catalogue default), "size": [w, h, d] or null}
# The editor edits `items` in memory and calls save_data(); the game reads the file once per run.
extends RefCounted

const Pace = preload("res://scripts/pace.gd")
const L = preload("res://scripts/house_layout.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const PATH := "res://data/furniture.json"

static var items: Array = []
static var _loaded := false
# This night only (acts/acts.gd prepare()), never saved: more pieces, and id -> {pos, rot_y, level} for some that stand elsewhere.
static var extra: Array = []
static var patch := {}
static var skip := {}   # id -> true: not there tonight

static func load_data(force := false) -> void:
	if _loaded and not force:
		return
	_loaded = true
	items = []
	# furniture.json wins; without it, all per-area part files data/furniture_<area>.json are merged
	var files := [PATH]
	if not FileAccess.file_exists(PATH):
		files = []
		for f in DirAccess.get_files_at("res://data"):
			if f.begins_with("furniture_") and f.ends_with(".json"):
				files.append("res://data/" + f)
	for path: String in files:
		if not FileAccess.file_exists(path):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if d is Array:
			items.append_array(d)
		else:
			push_warning(path + " unreadable")
	for e: Dictionary in items:   # JSON numbers come back as floats
		e["id"] = int(e.get("id", 0))
		e["level"] = int(e.get("level", 0))

static func save_data() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://data"))
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(items, "\t"))

static func next_id() -> int:
	var m := 0
	for e: Dictionary in items:
		m = maxi(m, int(e.id))
	return m + 1

static func build(h) -> void:
	load_data()
	for e0: Dictionary in items + extra:
		if skip.has(int(e0.id)):
			continue
		var e := e0
		if patch.has(int(e0.id)):
			e = e0.duplicate()
			e.merge(patch[int(e0.id)], true)
		if h.shows(int(e.level)):
			place(h, e)
			if Pace.due(): await Pace.rest(h)

# Spawns entry e under h (replacing any node already placed for its id) and returns the node.
static func place(h, e: Dictionary) -> Node3D:
	var id := int(e.id)
	if h.furniture.has(id) and is_instance_valid(h.furniture[id]):
		h.furniture[id].queue_free()
	var n := Catalog.make(e.type, e.get("color"), e.get("size"))
	apply_transform(n, e)
	n.set_meta("fid", id)
	n.add_to_group("nav_src")   # furniture colliders are navmesh obstacles
	n.add_to_group("furniture")   # meta "type" (Catalog.make) + "fid"
	h.add_child(n)
	h.furniture[id] = n
	return n

static func apply_transform(n: Node3D, e: Dictionary) -> void:
	var p: Array = e.pos
	n.position = Vector3(p[0], L.base(int(e.level)) + float(p[1]), p[2])
	n.rotation.y = deg_to_rad(float(e.get("rot_y", 0.0)))
