# The pretend friend of co-op, both sides of it (net.gd):
#   Bot (this node)   `--bot` with `--join`: an ordinary client that plays by itself, child of Net. It does what a person does:
#                     walks (a navmesh of its own, baked like crowd.gd's), presses the movement keys, clicks the mirrored
#                     hotspots by their hint, holds, sips, and plays the minigames with key / mouse events. Every GOAL_LOG s
#                     it prints "probe bot ..." (quick start only). It quits with the connection (net.gd).
#   Keeper            on the host, node Net/Bots: starts the hidden instances (Net.add_bot()), and ends them when they are
#                     removed, when the host leaves or quits. It only ever kills processes it started. A crashed host: the bot
#                     loses the connection and quits by itself.
# A hidden instance has its own user:// (HOME / APPDATA), so it never writes over the player's settings and records.
extends Node

const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const NAMES := ["Bot Benni", "Bot Mona", "Bot Karl"]
const FPS := 30
const SKILL := 0.85                # timing games
const THINK := 0.25
const POLICY := "/usr/sbin/taskpolicy"
const BAR_SLOW := Vector2(0.5, 1.1)   # s more behind the bar, looking for the guest or the glass, like a person
const GOAL_LOG := 4.0
const GIVE_UP := 30.0              # s on one goal without getting anywhere with it
const SHUN := 25.0                 # ... then it is left alone for this long
const CHORE_AFTER := 14.0          # s a chore is left to the human first
const NEAR := 1.6                  # m (flat) a click is made from
const YARD := Vector3(6.6, 0.0, -6.2)
const OUTSIDE := [Vector3(-3.8, 0, 11.0), Vector3(6.0, 0, -4.0), Vector3(16.0, 0, 2.0), Vector3(16.0, 3.0, 2.0)]   # front door, garden, balconies
# chores: hint begins with -> the name in the log
const CHORES := {"Collect the empty": "empties", "Empties crate": "empties crate", "Close the window": "window",
	"Talk to the neighbours": "neighbours", "Knock": "couple", "Send them home": "kid", "Help them up": "fresh air",
	"Tell them to smoke outside": "scold", "Do a shot together": "shot"}

var _t := 0.0
var _think := 0.0
var _log_t := 0.0
var _keys := {}                    # keycode -> true while held
var _taps: Array = []              # keycodes to let go next frame
var _goal := {}                    # {"id", "at", "reach", "do", "prio"}
var _since := 0.0                  # s on this goal id
var _tries := 0
var _react := 0.0                  # s until the click
var _cool := {}                    # id -> _t until which it is not wanted
var _seen := {}                    # id -> _t first seen
var _path := PackedVector3Array()
var _path_t := 0.0
var _path_to := Vector3.INF
var _was := Vector3.ZERO
var _stuck_t := 0.0
var _stucks := 0
var _jumps := 0                    # times lifted over something on the way to this goal
var _side := 0.0                   # s left of a sidestep
var _side_key := KEY_A
var _region: NavigationRegion3D
var _nav := false
var _game: Node = null
var _gt := 0.0                     # s in this game
var _g := {}                       # its own notes
var _drink_t := 8.0
var _sip_t := 6.0
var _social_t := 20.0
var _out_to := Vector3.INF         # dragging: where to
var _doing := "lobby"
var _by_human := 0.0               # s the human has stood at the dance floor

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -50   # its keys are down before the games look
	Engine.max_fps = FPS
	Engine.physics_ticks_per_second = FPS
	get_tree().root.set_meta("bot_skill", SKILL)   # beer pong, rage cage (dance.gd reads --bot itself)

# ---------- input, as a person's ----------

func _press(code: int, on: bool) -> void:
	if _keys.has(code) == on:
		return
	if on:
		_keys[code] = true
	else:
		_keys.erase(code)
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.pressed = on
	Input.parse_input_event(e)

func _hold(action: String, on: bool) -> void:
	_press(Settings.code(action), on)

func _tap(code: int) -> void:
	_press(code, true)
	_taps.append(code)

func _click(button: int) -> void:
	for on: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button as MouseButton
		e.pressed = on
		Input.parse_input_event(e)

func _let_go() -> void:
	for code: int in _keys.keys():
		_press(code, false)

# ---------- the loop ----------

func _process(dt: float) -> void:
	_t += dt
	for code: int in _taps:
		_press(code, false)
	_taps.clear()
	var scene := get_tree().current_scene
	if scene != null and scene.scene_file_path.ends_with("menu.tscn"):   # no lobby to look at: wait in an empty room
		scene.queue_free()
		get_tree().current_scene = null
	_log_t -= dt
	var p := Net.local() as CharacterBody3D
	if not Net.running or not Net.going or p == null or not p.is_inside_tree():
		_doing = "lobby" if not Net.running else "loading"
		_reset_night()
		_report(null)
		return
	var jobs := get_tree().get_first_node_in_group("jobs")
	var party := get_tree().get_first_node_in_group("party")
	if jobs == null or party == null or not jobs.built:
		return
	if _region == null:
		_bake()
	p.collision_mask &= ~(1 << 11)   # open door leaves: the navmesh does not know them (nor do guests)
	_report(p)
	var game: Node = jobs.current
	if game != null and is_instance_valid(game):
		_play(game, dt)
		return
	if _game != null:
		_game = null
		_let_go()
	if p.frozen:
		_let_go()
		_doing = "held"
		return
	_drink_t -= dt
	_sip_t -= dt
	_social_t -= dt
	_think -= dt
	if _think <= 0.0:
		_think = THINK
		_choose(p, jobs)
	_act(p, dt)

func _reset_night() -> void:
	if _region != null:
		_region.queue_free()
		_region = null
	_nav = false
	_game = null
	_goal = {}
	_cool.clear()
	_seen.clear()
	_let_go()

func _report(p: Node3D) -> void:
	if _log_t > 0.0 or not Net.quick:
		return
	_log_t = GOAL_LOG
	var at := "-" if p == null else str(p.global_position.snapped(Vector3.ONE * 0.1))
	var held: Variant = p.get("held") if p != null else null
	print("probe bot %s t=%.0f doing=%s at=%s held=%s game=%s nav=%s" % [Net.roster.get(Net.me(), {}).get("name", "?"), _t, _doing, at,
		held.get_meta("item", "?") if held != null and is_instance_valid(held) else "-", _game.id if is_instance_valid(_game) else "-", _nav])

# ---------- the way ----------

# A navmesh as crowd.gd bakes it for the guests (a client has none).
func _bake() -> void:
	var map := get_viewport().find_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, 0.1)
	NavigationServer3D.map_set_cell_height(map, 0.05)
	var nm := NavigationMesh.new()
	nm.cell_size = 0.1
	nm.cell_height = 0.05
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.25
	nm.agent_max_slope = 45.0
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	nm.geometry_source_group_name = &"nav_src"
	var pr: Array = Rooms.PROPERTY
	nm.filter_baking_aabb = AABB(Vector3(pr[0], -0.5, pr[1]), Vector3(pr[2] - pr[0], L.base(L.LEVELS.size() - 1) + 3.5, pr[3] - pr[1]))
	_region = NavigationRegion3D.new()
	_region.navigation_mesh = nm
	add_child(_region)
	_region.bake_finished.connect(func() -> void: _nav = true)
	_region.bake_navigation_mesh.call_deferred(true)

func _mesh_point(at: Vector3) -> Vector3:
	var floor_ := Vector3(at.x, L.base(L.level_at(at.y + 0.05)), at.z)
	return NavigationServer3D.map_get_closest_point(get_viewport().find_world_3d().navigation_map, floor_) if _nav else floor_

func _route(from: Vector3, to: Vector3) -> PackedVector3Array:
	if not _nav:
		return PackedVector3Array()
	# (`from` as it is: on the stairs the floor of "its level" is the one below)
	return NavigationServer3D.map_get_path(get_viewport().find_world_3d().navigation_map, from, _mesh_point(to), true)

static func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

# One tick towards `to`. True: there (or as near as the floor goes).
func _walk(p: CharacterBody3D, to: Vector3, reach: float, dt: float) -> bool:
	var me := p.global_position
	if me.y < -1.0:   # fallen out of the house
		p.global_position = OUTSIDE[0] + Vector3(0, 0.1, 0)
		return false
	var off := to - me
	if _flat(off) <= reach and off.y > -1.6 and off.y < 2.2:
		_stop()
		return true
	_path_t -= dt
	if _path_t <= 0.0 or to.distance_to(_path_to) > 0.6:
		_path_t = 1.0
		_path_to = to
		_path = _route(me, to)
	while not _path.is_empty() and _flat(_path[0] - me) < 0.18 and absf(_path[0].y - me.y) < 1.0:
		_path.remove_at(0)
	if _path.is_empty():
		var end := _mesh_point(to)
		if _flat(end - me) < 0.4 and absf(end.y - me.y) < 1.0:
			_stop()
			return _flat(off) <= reach + 1.5
		_path = PackedVector3Array([to])
	var d := _path[0] - me
	if _flat(d) > 0.05:
		p.rotation.y = lerp_angle(p.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-12.0 * dt))
	p.cam.rotation.x = lerpf(p.cam.rotation.x, 0.0, 1.0 - exp(-4.0 * dt))
	var turned := absf(angle_difference(p.rotation.y, atan2(-d.x, -d.z)))
	_hold("forward", turned < 1.0)
	_side -= dt
	_press(_side_key, _side > 0.0)
	_watch(p, dt)
	return false

func _stop() -> void:
	_hold("forward", false)
	_press(_side_key, false)
	_side = 0.0
	_stuck_t = 0.0

# Walking but not moving: a door leaf, a chair, somebody in the way.
func _watch(p: CharacterBody3D, dt: float) -> void:
	_stuck_t += dt
	if _stuck_t < 1.5:
		return
	_stuck_t = 0.0
	if _flat(p.global_position - _was) < 0.35 and p.leaning == null:
		_stucks += 1
		_press(_side_key, false)
		_side_key = Settings.code("left" if randf() < 0.5 else "right") as Key
		_side = randf_range(0.3, 0.8)
		if _stucks % 2 == 0:
			_tap(Settings.code("jump"))
		_path_t = 0.0
		if _stucks >= 6:   # the last way out, so that it is never stuck for good
			_stucks = 0
			_jumps += 1
			print("probe bot unstuck from %s" % p.global_position.snapped(Vector3.ONE * 0.1))
			if not _path.is_empty():
				p.global_position = _path[0] + Vector3(0, 0.05, 0)
			if _jumps >= 3:
				_shun(str(_goal.get("id", "")))
	else:
		_stucks = 0
	_was = p.global_position

# ---------- what to do ----------

func _shun(id: String, secs := SHUN) -> void:
	_cool[id] = _t + secs
	if str(_goal.get("id", "")) == id:
		_goal = {}

func _want(out: Array, prio: int, id: String, at: Vector3, act := Callable(), reach := NEAR) -> void:
	if float(_cool.get(id, 0.0)) <= _t:
		out.append({"prio": prio, "id": id, "at": at, "do": act, "reach": reach})

# The clickable spots of the host, as shown here: [{"a": Area3D, "hint", "at"}].
func _spots() -> Array:
	var out := []
	var root: Variant = Net.mirror.get("_root")
	if root == null or not is_instance_valid(root):
		return out
	for n: Node in (root as Node).get_children():
		if n is Area3D and (n as Area3D).collision_layer != 0 and not n.is_queued_for_deletion():
			out.append({"a": n, "hint": str(n.get("hint")), "at": (n as Area3D).global_position})
	return out

# The things the host shows that were made by `script` (brawl, garden fight).
func _shown(script: String) -> Array:
	var root: Variant = Net.mirror.get("_root")
	if root == null or not is_instance_valid(root):
		return []
	return (root as Node).get_children().filter(func(n: Node) -> bool:
		return not n.is_queued_for_deletion() and str(n.get_meta("net_maker", "")).ends_with(script))

static func _find(spots: Array, hint: String, near: Vector3) -> Dictionary:
	var best := {}
	var d := INF
	for s: Dictionary in spots:
		if (s.hint as String).begins_with(hint) and near.distance_to(s.at) < d:
			d = near.distance_to(s.at)
			best = s
	return best

func _human(p: Node3D) -> Node3D:
	var best: Node3D = null
	var d := INF
	for f: Node3D in Net.players():
		if f == p or Net.name_of(f).begins_with("Bot "):
			continue
		var k := p.global_position.distance_to(f.global_position)
		if k < d:
			d = k
			best = f
	return best

static func _item(p: Node) -> String:
	return str(p.held.get_meta("item", "")) if p.held != null and is_instance_valid(p.held) else ""

# A click like anybody's: the others see the hand go out.
func _use(p: CharacterBody3D, s: Dictionary) -> void:
	var a: Variant = s.get("a")
	if not is_instance_valid(a):
		return
	var d: Vector3 = (a as Area3D).global_position - p.cam.global_position
	p.rotation.y = atan2(-d.x, -d.z)
	p.cam.rotation.x = clampf(atan2(d.y, _flat(d)), -1.2, 1.2)
	p.press_t = 0.0
	p.acted.emit("press")
	(a as Area3D).interact()

func _spot_goal(out: Array, p: CharacterBody3D, prio: int, id: String, s: Dictionary, reach := NEAR) -> void:
	if not s.is_empty():
		_want(out, prio, id, s.at, _use.bind(p, s), reach)

func _choose(p: CharacterBody3D, jobs: Node) -> void:
	var out := []
	var spots := _spots()
	var me := p.global_position
	var human := _human(p)
	var item := _item(p)
	if p.leaning != null:
		_drag(p, out)
	else:
		_out_to = Vector3.INF
		_friend_down(p, out, spots, item)
		_fights(p, out, spots, human, item)
		_bar(p, out, spots, jobs, human, item)
		_together(p, out, spots, jobs, human)
		_chores(p, out, spots, jobs, human, item)
		_leisure(p, out, spots, human, item)
	var best := {}
	for g: Dictionary in out:
		if best.is_empty() or g.prio > best.prio or (g.prio == best.prio and me.distance_to(g.at) < me.distance_to(best.at) - 1.0):
			best = g
	if str(best.get("id", "")) != str(_goal.get("id", "")):
		_since = 0.0
		_tries = 0
		_react = randf_range(0.35, 0.9)
		if str(best.get("id", "")).begins_with("serve ") or str(best.get("id", "")) in ["take a beer", "pour"]:
			_react += randf_range(BAR_SLOW.x, BAR_SLOW.y)
		_stucks = 0
		_jumps = 0
	_goal = best
	_doing = str(best.get("id", "nothing"))

func _act(p: CharacterBody3D, dt: float) -> void:
	if _goal.is_empty():
		_stop()
		return
	var id: String = _goal.id
	_since += dt
	if _since > GIVE_UP and not id in ["follow", "behind the bar", "fresh air (dragging)", "holding a fighter", "join the yard", "dance: wait"]:
		print("probe bot gives up %s" % id)
		_shun(id)
		return
	if id == "behind the bar" or p.pinned:   # served from the post
		_stop()
		if _goal.do.is_valid():
			_click_goal(p, id, dt)
		return
	if p.lean_lock:
		_stop()
		return
	if not _walk(p, _goal.at, _goal.reach, dt):
		return
	if _goal.do.is_valid():
		_click_goal(p, id, dt)

func _click_goal(p: CharacterBody3D, id: String, dt: float) -> void:
	_react -= dt
	if _react > 0.0:
		return
	_react = randf_range(0.5, 1.1)
	_tries += 1
	if Net.quick:
		print("probe bot click %s #%d t=%.1f held=%s" % [id, _tries, _t, _item(p) if p.held != null else "-"])
	(_goal.do as Callable).call()
	if _tries >= 6:   # nothing comes of it
		_shun(id)
	_path_t = 0.0

# ---------- 1. a friend who passed out ----------

func _friend_down(p: CharacterBody3D, out: Array, spots: Array, item: String) -> void:
	var s := _find(spots, "Drag ", p.global_position)
	if s.is_empty():
		return
	if p.held != null:
		_want(out, 101, "put it down", p.global_position, func() -> void: p.call("_put_down"))
	else:
		_spot_goal(out, p, 100, "help %s" % s.hint, s)

func _drag(p: CharacterBody3D, out: Array) -> void:
	if _out_to == Vector3.INF:
		var best := INF
		for at: Vector3 in OUTSIDE:
			var path := _route(p.global_position, at)
			if path.is_empty() or _flat(path[-1] - at) > 1.5 or absf(path[-1].y - at.y) > 0.6:
				continue
			var length := 0.0
			for i in range(1, path.size()):
				length += path[i].distance_to(path[i - 1])
			if length < best:
				best = length
				_out_to = path[-1]
		if _out_to == Vector3.INF:
			_out_to = OUTSIDE[0]
	if _flat(p.global_position - _out_to) < 0.6 and p.velocity.length() < 0.2:   # there, and they still trail indoors: further
		_out_to = _mesh_point(_out_to + Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0)))
	_want(out, 110, "fresh air (dragging)", _out_to, Callable(), 0.4)

# ---------- 2. fights ----------

func _fights(p: CharacterBody3D, out: Array, spots: Array, human: Node3D, item: String) -> void:
	for s: Node in _shown("talk_job.gd"):
		var d: Dictionary = s.get("d")
		if int(d.get("p", Net.me())) != Net.me() and not d.has("ids") and not p.pinned:
			_want(out, 90, "join the yard", YARD + Vector3(randf() * 0.1, 0, 0), Callable(), 0.8)
	for s: Node in _shown("brawl_job.gd"):
		var d: Dictionary = s.get("d")
		if d.calm:
			continue
		var who: Array = d.who
		if Net.me() in who:
			_want(out, 95, "holding a fighter", p.global_position, Callable(), 5.0)
			continue
		var id := "brawl"
		if not _seen.has(id) or _t - float(_seen[id]) > 120.0:
			_seen[id] = _t
		var one: bool = who[0] != 0 or who[1] != 0
		if p.pinned or item.begins_with("crate_") or (not one and _t - float(_seen[id]) < 10.0 and (human == null or human.global_position.distance_to(d.at) > 3.0)):
			continue
		for i in 2:
			var f: Variant = d.a if i == 0 else d.b
			if who[i] == 0 and f != null and is_instance_valid(f):
				var spot := _find(spots, "Hold them back", (f as Node3D).global_position + Vector3(0, 0.9, 0))
				if not spot.is_empty():
					_spot_goal(out, p, 85, "hold back a fighter", spot, 1.2)
					break

# ---------- 3. the bar ----------

func _bar(p: CharacterBody3D, out: Array, spots: Array, jobs: Node, human: Node3D, item: String) -> void:
	var me := p.global_position
	var crate := item.begins_with("crate_")
	var counter := {}
	for h: String in ["Restock the bar", "Join the bar shift", "Get behind the bar", "Go and fetch a crate", "Start the duo bar shift"]:
		if counter.is_empty():
			counter = _find(spots, h, me)
	if crate:
		if not counter.is_empty():
			_spot_goal(out, p, 80, "bring the crate", counter)
		return
	if p.pinned:
		var serves := spots.filter(func(s: Dictionary) -> bool: return (s.hint as String).begins_with("Serve ") and me.distance_to(s.at) < 5.0)
		var crate_spot: Dictionary = {}
		var keg: Dictionary = {}
		for s: Dictionary in spots:
			if me.distance_to(s.at) > 3.5:
				continue
			var box: Vector3 = ((s.a as Area3D).get_child(0) as CollisionShape3D).shape.size
			if (s.hint == "Take a beer" or s.hint == "No beer left") and box.x > 1.0:
				crate_spot = s
			elif s.hint == "Pour a long drink" or s.hint == "The kegs are empty":
				keg = s
		if crate_spot.is_empty() and keg.is_empty():
			return   # pinned somewhere else: the shot table
		_want(out, 75, "behind the bar", me)
		if not counter.is_empty() and counter.hint == "Go and fetch a crate" and item == "" and not _shelf(spots, me, jobs.get_node("hud").tickets.bar).is_empty():
			_spot_goal(out, p, 79, "go for a crate", counter, 5.0)
			return
		var mine := "Serve a beer" if item == "beer" else ("Serve a long drink" if item == "long" else "")
		if mine != "":
			var guest := _find(serves, mine, me)
			if not guest.is_empty():
				_spot_goal(out, p, 78, mine.to_lower(), guest, 5.0)
			elif not (keg if item == "long" else crate_spot).is_empty():
				_spot_goal(out, p, 76, "put it back", keg if item == "long" else crate_spot, 5.0)
			return
		if item != "":
			_want(out, 79, "put it down", me, func() -> void: p.call("_put_down"))
			return
		var no_beer: bool = not crate_spot.is_empty() and crate_spot.hint == "No beer left"
		var no_long: bool = not keg.is_empty() and keg.hint == "The kegs are empty"
		var wants := serves.filter(func(s: Dictionary) -> bool:
			return not (no_beer if s.hint == "Serve a beer" else no_long))
		if wants.is_empty():
			return
		var first: Dictionary = wants[0]
		var src: Dictionary = crate_spot if first.hint == "Serve a beer" else keg
		if not src.is_empty():
			_spot_goal(out, p, 77, "take a beer" if first.hint == "Serve a beer" else "pour", src, 5.0)
		return
	var sent_off: bool = not counter.is_empty() and counter.hint == "Get behind the bar" and jobs.active.has("duo_bar")
	if jobs.active.has("restock_bar") or sent_off:
		var shelf := _shelf(spots, me, jobs.get_node("hud").tickets.bar)
		if not shelf.is_empty() and item == "":
			_spot_goal(out, p, 74, "fetch a crate", shelf)
		elif sent_off:
			_spot_goal(out, p, 74, "back behind the bar", counter)
		return
	if jobs.active.has("duo_bar") and not counter.is_empty():
		var waiting: bool = counter.hint == "Join the bar shift" or (human != null and human.global_position.distance_to(counter.at) < 3.5)
		if waiting:
			if item != "":
				_want(out, 73, "put it down", me, func() -> void: p.call("_put_down"))
			else:
				_spot_goal(out, p, 72, "join the duo bar", counter)

# The shelf with what the bar is out of, {} if there is nothing to fetch (or a flatmate is at it).
func _shelf(spots: Array, me: Vector3, bar: Dictionary) -> Dictionary:
	if bar.get("job", "") == "duo_bar":   # its crates are there all shift: the kind there is less of
		return _find(spots, "Take a crate of beer" if int(bar.beer) <= int(bar.long) else "Take a long drink crate", me)
	var out := {}
	if not _find(spots, "No beer left", me).is_empty():
		out = _find(spots, "Take a crate of beer", me)
	if out.is_empty() and not _find(spots, "The kegs are empty", me).is_empty():
		out = _find(spots, "Take a long drink crate", me)
	if out.is_empty() and _find(spots, "No beer left", me).is_empty():   # the restock job of the day
		out = _find(spots, "Take a crate of beer", me)
		if out.is_empty():
			out = _find(spots, "Take a long drink crate", me)
	return out

# ---------- 4. dance, table games, the shot table ----------

func _together(p: CharacterBody3D, out: Array, spots: Array, jobs: Node, human: Node3D) -> void:
	var me := p.global_position
	if human == null or p.pinned:
		return
	var there := human.global_position
	var dance := _find(spots, "Dance duet", me)
	if not dance.is_empty() and jobs.active.has("dance") and there.distance_to(dance.at) < 2.6:
		_by_human += THINK
		if _by_human > 1.0:
			var at: Vector3 = dance.at + Vector3(0.9 if there.x < (dance.at as Vector3).x else -0.9, 0, 0)
			_want(out, 70, "dance", at, func() -> void:
				_use(p, dance)
				_shun("dance", 4.0)
				_cool["dance: wait"] = 0.0, 0.5)
			_want(out, 69, "dance: wait", at, Callable(), 0.6)
	else:
		_by_human = 0.0
	for game: String in ["Play beer pong", "Play rage cage"]:
		var table := _find(spots, game, there)
		if not table.is_empty() and there.distance_to(table.at) < 2.2 and bool(human.get("_sitting")):
			_spot_goal(out, p, 65, game.to_lower(), table, 2.0)
	for hint: String in ["Join the shot table", "Start the shot shift"]:
		var table := _find(spots, hint, me)
		if not table.is_empty() and there.distance_to(table.at) < 3.0:
			_spot_goal(out, p, 66, hint.to_lower(), table, 2.0)

# ---------- 5. tasks nobody is on ----------

func _chores(p: CharacterBody3D, out: Array, spots: Array, _jobs: Node, human: Node3D, item: String) -> void:
	if p.pinned or item.begins_with("crate_") or not _find(spots, "Get behind the bar", p.global_position).is_empty():
		return
	for s: Dictionary in spots:
		var name := ""
		for hint: String in CHORES:
			if (s.hint as String).begins_with(hint):
				name = CHORES[hint]
		if name == "":
			continue
		var id := "%s %d" % [name, (s.a as Node).get_instance_id() % 10000]
		if not _seen.has(id):
			_seen[id] = _t
		if _t - float(_seen[id]) < CHORE_AFTER or (human != null and human.global_position.distance_to(s.at) < 3.0):
			continue
		if name == "shot" and (item != "" or randf() > 0.02):
			continue
		if name == "fresh air" and item != "":
			_want(out, 45, "put it down", p.global_position, func() -> void: p.call("_put_down"))
			continue
		_spot_goal(out, p, 40 if name != "empties crate" else 39, id, s, 2.2)

# ---------- 6. otherwise: near the human ----------

func _leisure(p: CharacterBody3D, out: Array, spots: Array, human: Node3D, item: String) -> void:
	var me := p.global_position
	if p.pinned:
		return
	var outside := Rooms.room_at(me) == ""
	if item == "beer" or item == "long":
		if _sip_t <= 0.0:
			_sip_t = randf_range(9.0, 25.0)
			p.call("_sip")
	elif item != "" and not item.begins_with("crate_"):
		_want(out, 30, "put it down", me, func() -> void: p.call("_put_down"))
	elif item == "" and _drink_t <= 0.0:
		var beers := spots.filter(func(s: Dictionary) -> bool:
			return s.hint == "Take a beer" and ((s.a as Area3D).get_child(0) as CollisionShape3D).shape.size.x < 1.0)
		var beer := _find(beers, "Take a beer", me)
		if not beer.is_empty():
			_want(out, 25, "get a beer", beer.at, func() -> void:
				_use(p, beer)
				_drink_t = randf_range(70.0, 150.0))
	if outside and randf() < 0.004:
		p.call("_puff")
	if human == null:
		return
	var give := {}
	var jobs := get_tree().get_first_node_in_group("jobs")
	var hand: Node = jobs.get_node_or_null("hand_over_job")
	if hand != null and _social_t <= 0.0:
		var a: Variant = (hand.get("_spots") as Dictionary).get(human)
		if a != null and is_instance_valid(a):
			var hint := str(a.get("hint"))
			if hint.begins_with("Clink") or (hint.begins_with("Give") and hint.ends_with("the beer") and me.distance_to(human.global_position) < 6.0):
				give = {"a": a, "at": human.global_position, "hint": hint}
	if not give.is_empty():
		_want(out, 20, "clink" if (give.hint as String).begins_with("Clink") else "hand over a beer", give.at, func() -> void:
			_use(p, give)
			_social_t = randf_range(60.0, 120.0), 1.4)
	var d := me.distance_to(human.global_position)
	_want(out, 10, "follow", human.global_position, Callable(), 2.2 if d > 3.5 else 3.5)

# ---------- minigames ----------

func _play(g: Node, dt: float) -> void:
	if g != _game:
		_game = g
		_gt = 0.0
		_g = {}
		_let_go()
		_stop()
	_gt += dt
	_doing = "game " + str(g.id)
	var table: bool = g.id in ["rage_cage", "beer_pong"]
	if table:   # as long as the human plays
		var h := _human(Net.local())
		_g["alone"] = 0.0 if h != null and bool(h.get("_sitting")) else float(_g.get("alone", 0.0)) + dt
	if _gt > (600.0 if table else (150.0 if g.id == "punchout" else 60.0)) or float(_g.get("alone", 0.0)) > 15.0:
		_game = null
		g.give_up()
		return
	match str(g.id):
		"talk":
			_talk(g, dt)
		"pour":
			_pour(g)
		"door_check":
			_door(g, dt)
		"punchout":
			_box(g, dt)
		"beer_pong", "rage_cage", "dance_a", "dance_c":
			pass   # they play themselves (bot_skill, --bot)
		_:
			if _gt > 3.0:
				g.give_up()

func _talk(g: Node, dt: float) -> void:
	var phases: Dictionary = (g.get_script() as Script).get_script_constant_map()["P"]
	if g._phase != phases["ASK"]:
		_g.erase("in")
		return
	if not _g.has("in"):
		_g["in"] = minf(randf_range(1.2, 3.5), g._limit * 0.7)
	_g["in"] -= dt
	if _g["in"] > 0.0:
		return
	_g["in"] = 1.0
	var r: Dictionary = g._rounds[g._i]
	var n: int = g._n_tiles()
	var k := randi() % n
	if g._ask:
		k = 0 if randf() < 0.9 else 1
	elif r.has("right") and randf() < 0.88:
		k = int(r.right)
	_tap(KEY_1 + k)

func _pour(g: Node) -> void:
	if g._over:
		_hold("jump", false)
		return
	if not _g.has("to"):
		_g["to"] = g._band + randfn(0.0, g._half * 0.65)
	var lead: float = (0.14 + 0.42 * g._held_t) * (2.0 / FPS + g.lag())
	_hold("jump", g._armed and g._fill + lead < float(_g["to"]))

func _door(g: Node, dt: float) -> void:
	if not _g.has("in"):
		var profile: Dictionary = g.ctx.get("profile", {})
		var no: bool = (g.get_script() as Script).call("is_underage", profile) or int(profile.get("meters", {}).get("aggressive", 1)) >= 4
		if randf() > 0.9:
			no = not no
		_g["no"] = no
		_g["in"] = randf_range(3.0, 7.0)
	_g["in"] -= dt
	if _g["in"] <= 0.0 and g._fly < 0.0:
		_g["in"] = 1.0
		_tap(KEY_LEFT if _g["no"] else KEY_RIGHT)

func _box(g: Node, dt: float) -> void:
	_g["next"] = float(_g.get("next", 0.0)) - dt
	if g._phase == "me_down":
		if _g["next"] <= 0.0:
			_g["next"] = 0.22
			_tap(Settings.code("jump"))
		return
	if g._phase != "fight":
		return
	if g._fs == "wind":
		if _g.get("gen", -1) != g._blow_gen or not _g.has("at"):
			_g["gen"] = g._blow_gen
			_g["at"] = g._wind - 0.25 + randfn(0.0, 0.07) if randf() < SKILL else INF
			_g["dodged"] = false
		if not _g["dodged"] and g._ft >= float(_g["at"]):
			_g["dodged"] = true
			var side := int(g._move[1]) if str(g._move[0]) == "hook" else (1 if randf() < 0.5 else -1)
			_tap(Settings.code("right" if side > 0 else "left"))
		return
	_g.erase("at")
	if _g["next"] > 0.0:
		return
	if g._fs == "open":
		_g["next"] = randf_range(0.45, 0.65)
		if g._stars > 0 and randf() < 0.5:
			_tap(Settings.code("jump"))
		else:
			_click(MOUSE_BUTTON_LEFT if randf() < 0.5 else MOUSE_BUTTON_RIGHT)
	else:
		_g["next"] = randf_range(1.2, 2.4)
		if randf() < 0.5:
			_click(MOUSE_BUTTON_LEFT if randf() < 0.5 else MOUSE_BUTTON_RIGHT)

# ---------- host: the hidden instances ----------

class Keeper extends Node:
	const KILL_AFTER := 3.0      # s a removed one has to go by itself
	var bots := {}               # name -> pid, processes this game started
	var _going := {}             # pid -> s left

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func add() -> bool:
		if not Net.on or not Net.is_host() or Net.running:
			return false
		var waiting := bots.keys().filter(func(n: String) -> bool: return not _ids().has(n)).size()
		if Net.roster.size() + waiting >= Net.MAX or bots.size() >= Net.MAX - 1:
			return false
		var free: Array = NAMES.filter(func(n: String) -> bool: return not bots.has(n))
		if free.is_empty():
			return false
		var name: String = free[0]
		var used: Array = Net.roster.values().map(func(r: Dictionary) -> int: return int(r.look))
		var looks := range(Net.Looks.COUNT).filter(func(i: int) -> bool: return not i in used)
		var args := PackedStringArray(["--headless", "--max-fps", str(FPS)])
		if OS.has_feature("editor"):   # run from the project folder; an exported game has its data with it
			args.append_array(["--path", ProjectSettings.globalize_path("res://")])
		args.append_array(["--", "--join=127.0.0.1", "--port=%d" % Net._port, "--bot", "--name=" + name,
			"--look=%d" % (looks.pick_random() if not looks.is_empty() else randi() % Net.Looks.COUNT)])
		# its own user:// : no shared settings, records or log file
		var home := OS.get_user_data_dir().path_join("bot")
		var was := {}
		for v: String in ["HOME", "APPDATA"]:   # macOS / Linux, Windows
			was[v] = OS.get_environment(v) if OS.has_environment(v) else null
			OS.set_environment(v, home)
		var exe := OS.get_executable_path()
		if FileAccess.file_exists(POLICY):   # Mac: only on the slow cores, the host's own game needs the fast ones (it ran at half speed)
			args = PackedStringArray(["-b", exe]) + args
			exe = POLICY
		var pid := OS.create_process(exe, args)
		for v: String in was:
			if was[v] == null:
				OS.unset_environment(v)
			else:
				OS.set_environment(v, was[v])
		if pid <= 0:
			return false
		bots[name] = pid
		Net.roster_changed.emit()
		return true

	func _ids() -> Dictionary:   # name -> peer id, those who have joined
		var out := {}
		for id: int in Net.roster:
			out[str(Net.roster[id].name)] = id
		return out

	func remove_last() -> void:
		if bots.is_empty():
			return
		var name: String = bots.keys()[-1]
		var pid: int = bots[name]
		bots.erase(name)
		var id: int = _ids().get(name, 0)
		if id > 1:   # it hears that and quits by itself
			Net.multiplayer.multiplayer_peer.disconnect_peer(id)
			_going[pid] = KILL_AFTER
		else:
			_end(pid)
		Net.roster_changed.emit()

	func _end(pid: int) -> void:
		if OS.is_process_running(pid):   # ours and still there (this also reaps it)
			OS.kill(pid)

	func kill_all() -> void:
		for pid: int in bots.values() + _going.keys():
			_end(pid)
		bots.clear()
		_going.clear()

	func _process(dt: float) -> void:
		if (bots.is_empty() and _going.is_empty()):
			return
		if not Net.on or not Net.is_host():   # left the lobby or the night
			kill_all()
			return
		for pid: int in _going.keys():
			_going[pid] -= dt
			if _going[pid] <= 0.0 or not OS.is_process_running(pid):
				_end(pid)
				_going.erase(pid)
		for name: String in bots.keys():
			if not OS.is_process_running(bots[name]):
				bots.erase(name)
				Net.roster_changed.emit()

	func _exit_tree() -> void:
		kill_all()
