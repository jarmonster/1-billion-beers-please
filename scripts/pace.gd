# Loading without freezing the picture. progress(), every frame: the menu has the scene and the scripts of the
# night read in the background. add_house(main): puts main.tscn's nodes into the tree piece by piece (loader.gd, tutorial.gd): whoever builds a
# lot asks `if Pace.due(): await Pace.rest(self)` between two pieces. Away from the loading screen (on = false: tests, the
# editor, main.tscn alone) nothing ever waits and everything is there after _ready as usual.
extends RefCounted

const MAIN := "res://scenes/main.tscn"
const DIRS := ["res://scripts/jobs", "res://scripts/party", "res://scripts/crowd", "res://scripts/games", "res://scripts/minigames"]
const SLICE := 9000   # us of work per frame

static var on := false
static var standing := false   # the house is up, the guests may come
static var _from := 0
static var _todo: Array[String] = []   # still to be read, the last one first
static var _all := 0
static var _now := ""                  # being read
static var _kept: Array[Resource] = []

# One file after the other: many at once hold up the menu.
static func preload_all() -> void:
	if _all > 0:
		return
	for d: String in DIRS:
		for f: String in ResourceLoader.list_directory(d):
			if f.ends_with(".gd"):
				_todo.append(d + "/" + f)
	_todo.append_array(["res://scenes/tutorial.tscn", "res://scenes/loading.tscn", MAIN])
	_all = _todo.size()

# Call it every frame. 0 .. 1; at 1 everything is in memory and stays there.
static func progress() -> float:
	preload_all()
	if _now != "":
		var st := ResourceLoader.load_threaded_get_status(_now)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return float(_kept.size()) / _all * 0.99
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_kept.append(ResourceLoader.load_threaded_get(_now))
		_now = ""
	while _now == "" and not _todo.is_empty():
		var next: String = _todo.pop_back()
		if ResourceLoader.has_cached(next):
			_kept.append(load(next))
		elif ResourceLoader.load_threaded_request(next) == OK:
			_now = next
	return 1.0 if _now == "" else float(_kept.size()) / _all * 0.99

static func due() -> bool:
	return on and Time.get_ticks_usec() - _from > SLICE

static func rest(n: Node) -> void:
	await n.get_tree().process_frame
	_from = Time.get_ticks_usec()

# `main` (not in the tree yet) becomes the current scene; `step` (0 .. 1) is called on the way.
static func add_house(main: Node, tree: SceneTree, step: Callable) -> void:
	on = true
	standing = false
	var parts := main.get_children()
	for n: Node in parts:
		n.owner = null
		main.remove_child(n)
	tree.root.add_child(main)
	tree.current_scene = main
	for i in parts.size():
		await rest(main)
		main.add_child(parts[i])
		while parts[i].get("built") == false and parts[i].name != &"Crowd":
			await tree.process_frame
		step.call(float(i + 1) / (parts.size() + 3))
	standing = true
	var crowd := main.get_node("Crowd")
	while not crowd.built:
		await tree.process_frame
	on = false
	step.call(1.0)
