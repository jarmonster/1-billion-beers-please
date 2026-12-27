# The night in three acts (Settings.act: 1 = before, 2 = the party, 3 = after; 0 = just the party, nothing of this is there).
# Every act loads the house fresh through scenes/loading.tscn (intro/loader.gd). prepare() sets the house up before it is built,
# start_values() hands act 1's work to the party, collect() keeps the party for act 3. In acts 1 and 3 this node ("Acts", group
# "acts", child of main) runs the clock, the furniture (`haul`) and the act's own tasks (`part`: before.gd / after.gd).
# part: setup(acts), todo() -> [{"id", "text", "n", "of"}] for the HUD, done() -> 0..1 (weighted), finish() when the act is over.
# Co-op (Net.running): every computer builds the house and has haul, part and HUD; clock and rules run on the host only. todo() = the
# list for the player of this computer (the host makes one for everybody, 2 x a second). next() takes everybody along.
# Net.tell / Net.ask reach "Acts", "Haul", "Part" and any node name under them (their const NET lists the methods).
# Settings.night.own: peer id -> {"drunk", "stress", "aura"}.
# Test: `res://scenes/loading.tscn -- --act=1|3 [--act-secs=20] [--no-film]`.
extends Node

signal changed              # todo() or the furniture has changed
signal over                 # time is up or the player is done

const Rooms = preload("res://scripts/rooms.gd")
const Furniture = preload("res://scripts/furniture.gd")
const L = preload("res://scripts/house_layout.gd")
const LOADING := "res://scenes/loading.tscn"
const NET := ["net_sync"]
const SYNC := 0.5                      # s between two lists for the friends
const LIVING := "res://data/furniture_acts.json"   # what the player carries (haul.gd)
const DECOR := "res://data/living_decor.json"      # the rest of the living room: "stays" also during the party, "on" = lies on that piece, else the flatmates clear it away (crew())
const ROOMS := "res://data/flatmate_rooms.json"    # room -> {version, owner}: the design data/rooms/<room>_<version>.json it has in acts 1 and 3
const TIMES := {1: "dusk", 3: "morning"}
# --- everything to tune
const LENGTH := {1: 240.0, 3: 240.0}   # s
const LAST := 30.0                     # s before the end the HUD counts loudly
const FUN := Vector2(45.0, 68.0)       # start of the party: nothing .. everything done (just the party: 60, 10, 0)
const DANGER := Vector2(28.0, 4.0)
const STRESS := Vector2(25.0, 0.0)
const LATE := 180.0                    # s into the party until flatmates have set up a game table nobody brought in
const LEFT := 0.1                      # share of danger and stress that is left after a perfect clean-up
# where the game tables stand without a party: beer pong is the living room table, rage cage waits in the garage
const HOMES := {430: {"level": 2, "pos": [12.2, 0.0, 7.0], "rot_y": 0.0}, 431: {"level": 0, "pos": [-2.75, 0.0, -0.4], "rot_y": 90.0}}
# ---

var main: Node3D
var act := 0
var left := 0.0
var running := false
var haul: Node3D
var part: Node
var _list: Array = []      # client: what the host says is to do
var _sync_t := 0.0
var _busy := {}             # flatmates with something to do of their own (part)

static func _read(path: String) -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Array else []

# Before main.tscn is instantiated, in every night (loader.gd), and in the menu, so that nothing of the last night stays.
static func prepare() -> void:
	var act_ := Settings.act
	Rooms.open_all = act_ in [1, 3]
	Furniture.extra = []
	Furniture.patch = {}
	Furniture.skip = {}
	var night := Settings.night
	match act_:
		1:
			Furniture.extra = _read(LIVING) + _read(DECOR)
			Furniture.patch = HOMES.duplicate(true)
		2:
			for e: Dictionary in _read(LIVING):   # what was left lying about is in the way; the rooms are locked
				var p: Dictionary = night.get("places", {}).get(int(e.id), {})
				if not p.is_empty() and not p.room in Rooms.LOCKED and p.room != "":
					Furniture.extra.append(_at(e, p))
			Furniture.extra += _read(DECOR).filter(func(e: Dictionary) -> bool: return e.stays and not e.has("on"))
		3:
			Furniture.extra = _read(DECOR)
			if not night.has("places"):
				night["places"] = _pretend()
			for e: Dictionary in _read(LIVING):
				Furniture.extra.append(_at(e, night.places[int(e.id)]))
	if act_ != 0:
		_flatmate_rooms(act_ == 2)

# The flatmates' rooms: furnished as picked, or empty (the party: they are locked, it saves the frames).
static func _flatmate_rooms(empty: bool) -> void:
	Furniture.load_data()
	L.load_data()
	var there := {}
	for e: Dictionary in Furniture.items:
		there[int(e.id)] = e
	var picks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROOMS))
	for room: String in picks:
		if empty:
			for key: String in Rooms.LOCKED:
				if key.ends_with("Room " + room):
					for id: int in there:
						var p: Array = there[id].pos
						if Rooms.room_at(Vector3(p[0], L.base(int(there[id].level)) + 0.1, p[2])) == key:
							Furniture.skip[id] = true
			continue
		for e: Dictionary in _read("res://data/rooms/%s_%d.json" % [room, int(picks[room].version)]):
			e["id"] = int(e.id)
			e["level"] = int(e.level)
			if there.has(e.id):
				Furniture.patch[e.id] = e
			else:
				Furniture.extra.append(e)

static func _at(e: Dictionary, p: Dictionary) -> Dictionary:
	var out := e.duplicate()
	for k: String in ["level", "pos", "rot_y"]:
		out[k] = p[k]
	return out

# Tests (--act=3 without a night before it): everything stands in the attic room.
static func _pretend() -> Dictionary:
	var out := {}
	var x := 2.0
	for e: Dictionary in _read(LIVING):
		out[int(e.id)] = {"level": 2, "pos": [x, 0.0, 1.0], "rot_y": 90.0, "room": "2:Room 8", "type": e.type}
		x += 1.7
	return out

# Act 2, when the intro is over (loader.gd).
static func start_values(m: Node) -> void:
	if Settings.act != 2 or Net.client():
		return
	var n := Settings.night
	print("act 2 begins, night ", str(n).left(200))
	var k: float = n.get("done", 0.6)
	var party := m.get_node("Party")
	party.fun = lerpf(FUN.x, FUN.y, k)
	party.danger = lerpf(DANGER.x, DANGER.y, k)
	for p: Node in Net.players():
		Net.as_player(p, func() -> void:
			party.stress = lerpf(STRESS.x, STRESS.y, k)
			party.drunk = n.get("own", {}).get(Net.id_of(p), {}).get("drunk", n.get("drunk", 0.0)))
	var bar := m.get_node("Jobs").get_node_or_null("bar_shift_job")
	if bar != null and n.has("stock"):
		await m.get_tree().create_timer(1.0).timeout   # it has found its counter by then
		if not is_instance_valid(bar):
			return
		bar._beer = bar.STOCK if n.stock.get("beer", true) else 0
		bar._long = bar.STOCK if n.stock.get("long", true) else 0
		bar._stock_changed()
		var jobs := m.get_node("Jobs")
		if (bar._beer == 0 or bar._long == 0) and jobs.can_start("restock_bar"):
			jobs.start("restock_bar")

# A game table nobody brought in is not ready for the first LATE s of the party (jobs.gd can_start).
static func not_ready(id: String, secs: float) -> bool:
	return Settings.act == 2 and secs < LATE and id in Settings.night.get("late", [])

# The end of act 2 (ending.gd): what act 3 and the final score need.
static func collect(m: Node) -> void:
	var party := m.get_node("Party")
	var jobs := m.get_node("Jobs")
	var n := Settings.night
	n["party"] = {"fun": party.fun, "drunk": party.drunk, "danger": party.danger, "stress": party.stress, "aura": party.aura,
		"tally": party.tally.duplicate(true), "stats": party.stats.duplicate(true), "job_log": party.job_log.duplicate(true)}
	n["own"] = _own()
	n["open"] = jobs.active.keys()
	n["empties"] = m.get_tree().get_nodes_in_group("empties").size()

# What belongs to every player alone.
static func _own() -> Dictionary:
	var out := {}
	for p: Node in Net.players():
		var s := Net.state(p)
		out[Net.id_of(p)] = {"drunk": s.drunk, "stress": s.stress, "aura": s.aura}
	return out

static func next(tree: SceneTree, n: int) -> void:
	if Net.running:
		Net.next_act(n)
		return
	Settings.enter_act(n)
	tree.change_scene_to_file(LOADING)

# ---------- acts 1 and 3 ----------

# goals: id -> where it has to go, {} = into any flatmate's room.
func _goals() -> Dictionary:
	var out := {}
	for e: Dictionary in _read(LIVING):
		out[int(e.id)] = {} if act == 1 else e
	for id: int in HOMES:
		if act == 3:
			out[id] = HOMES[id]
		else:
			for e: Dictionary in Furniture.items:
				if int(e.id) == id:
					out[id] = e
	return out

func begin(m: Node3D) -> void:
	print("act %d begins, night %s" % [Settings.act, str(Settings.night).left(200)])
	main = m
	act = Settings.act
	name = "Acts"
	add_to_group("acts")
	left = LENGTH[act]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--act-secs="):
			left = float(a.get_slice("=", 1))
	var party := main.get_node("Party")
	party.fun = 60.0
	if act == 3:
		var was: Dictionary = Settings.night.get("party", {"fun": 70.0, "drunk": 50.0, "danger": 80.0, "stress": 40.0, "aura": 10.0})
		for k: String in was:
			party.set(k, was[k])
		for p: Node in Net.players():
			var own: Dictionary = Settings.night.get("own", {}).get(Net.id_of(p), {})
			for k: String in own:
				Net.state(p).set(k, own[k])
	_lay_on()
	haul = load("res://scripts/acts/haul.gd").new()
	haul.name = "Haul"
	add_child(haul)
	haul.setup(self, _goals())
	haul.put_down.connect(func(_id: int) -> void: changed.emit())
	haul.door_locked.connect(func(_k: String, _on: bool) -> void: changed.emit())
	part = load("res://scripts/acts/%s.gd" % ("before" if act == 1 else "after")).new()
	part.name = "Part"
	add_child(part)
	part.setup(self)
	if ResourceLoader.exists("res://scripts/acts/act_hud.gd"):
		var hud: Node = load("res://scripts/acts/act_hud.gd").new()
		hud.name = "ActHud"
		add_child(hud)
		hud.setup(self)
	running = true
	changed.connect(func() -> void: _sync_t = 0.0)
	changed.emit()

# Cushions and blankets go where their sofa goes.
func _lay_on() -> void:
	var nodes: Dictionary = main.get_node("House").furniture
	var own := {}
	for e: Dictionary in _read(LIVING):
		own[int(e.id)] = Transform3D(Basis(Vector3.UP, deg_to_rad(float(e.rot_y))), Vector3(e.pos[0], e.pos[1], e.pos[2]))
	for e: Dictionary in _read(DECOR):
		if e.has("on") and nodes.has(int(e.id)) and nodes.has(int(e.on)):
			var n: Node3D = nodes[int(e.id)]
			n.reparent(nodes[int(e.on)], false)
			n.transform = (own[int(e.on)] as Transform3D).affine_inverse() * Transform3D(Basis(Vector3.UP, deg_to_rad(float(e.rot_y))), Vector3(e.pos[0], e.pos[1], e.pos[2]))

# The small things in the living room that the flatmates clear away in act 1 and bring back in act 3: id -> node.
func crew() -> Dictionary:
	var nodes: Dictionary = main.get_node("House").furniture
	var out := {}
	for e: Dictionary in _read(DECOR):
		if not e.stays and not e.has("on") and nodes.has(int(e.id)):
			out[int(e.id)] = nodes[int(e.id)]
	return out

# Big things stand somewhere else now: the people's walking map follows (baked in the background).
func rebake() -> void:
	var crowd := main.get_node("Crowd")
	if crowd.region.bake_finished.is_connected(crowd._on_baked):
		crowd.region.bake_finished.disconnect(crowd._on_baked)
	if crowd.region.is_baking():
		await crowd.region.bake_finished
	crowd.region.bake_navigation_mesh(true)

func is_busy(who: String) -> bool:
	return _busy.has(who)

func todo() -> Array:
	return _list if Net.client() else part.todo()

func _process(dt: float) -> void:
	if not running:
		return
	left = maxf(left - dt, 0.0)
	if Net.client():
		return
	_sync_t -= dt
	if Net.running and _sync_t <= 0.0:
		_sync()
	if left <= 0.0:
		end()

func _sync() -> void:
	_sync_t = SYNC
	for p: Node in Net.players():
		if not Net.is_local(p):
			Net.tell(p, "Acts", "net_sync", [left, running, Net.as_player(p, part.todo)])

func net_sync(secs: float, on: bool, list: Array) -> void:
	left = secs
	_list = list
	changed.emit()
	if running and not on:
		running = false
		over.emit()

func end() -> void:
	if not running or Net.client():
		return
	running = false
	_sync()
	over.emit()
	await part.finish()

# Act 1 is over: what it was worth goes to the party.
func to_party(done: float, stock: Dictionary) -> void:
	var late := []
	for id: int in {430: "beer_pong", 431: "rage_cage"}:
		if not haul.pieces[id].done:
			late.append({430: "beer_pong", 431: "rage_cage"}[id])
	Settings.night.merge({"done": done, "places": haul.where(), "stock": stock, "late": late, "drunk": main.get_node("Party").drunk, "own": _own()}, true)
	next(get_tree(), 2)
