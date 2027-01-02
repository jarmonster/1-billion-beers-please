# The statues: what counts for them, winning them and the shelf in Nico's room. Node "trophies" under Party (attach(), in
# every main.tscn). The list (ids, titles, order) is statues.gd; won ones are kept in Settings.statues (id -> date).
# Counted in real nights only (not practice, tutorial, quick games, test runs), for the player of this computer; in co-op
# the host passes the other players' deeds on (net_deed). Settings.night carries over the acts: "statues" = won this night,
# "sinned" = drank or smoked in act 1. A statue won in play is held up (jobs/item_get.gd) at the next quiet moment, one
# decided at the end of the night by the ending (night_over) or by the score screen (new_ones()). Test: tasks/acts/trophies_test.sh
extends Node

const Statues = preload("res://scripts/acts/statues.gd")
const ItemGet = preload("res://scripts/jobs/item_get.gd")
const Furniture = preload("res://scripts/furniture.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
# --- the rules (earned())
const SERVED := 30           # guanyin: guests served
const CIGARETTES := 6        # blacklung: cigarettes ...
const DRAGS := 6             # ... of this many drags (player.gd SIPS)
const ROW := 6               # combostar: sunk in a row at beer pong ...
const STACKS := 6            # ... or stacks put on others in one round of rage cage
const BRAWLS := 3            # pacifist: brawls broken up ...
const CALMED := 3            # ... or hotheads talked down without a fight
const DANCE := 18            # dirtydancing: moves in a row both hit; all of the wall's, the most both dances allow
const DRUNK := 75.0          # ironliver: this drunk ...
const DRUNK_SECS := 300.0    # ... for this long, survived, no blackout
const TALKS := 4             # diplomat: conversations, none wrong / angry / refused / missed, no fight, survived
const CLOG := 4              # fecal: misses in one go at one toilet
const FAILED := 4            # bum: tasks failed (FAILS, a lost beer pong or fight, a toilet given up)
const BLACKOUTS := 3         # alcoholic
const LOST_PONG := 2         # loser: beer pong games lost ...
const STACKED := 4           # ... or times stacked at rage cage
const DRY := 90.0            # death: s the bar stayed dry (the tickets' clock), not in act 1: it starts empty there
# ---
const FAILS := ["bar_shift", "duo_bar", "door_shift", "brawl", "calm", "fresh_air"]   # jobs that can end as failed
const NET := ["net_deed"]
const DRINKS := ["beer_sip", "long_sip", "cup", "shot"]   # not "door_shot": that one is poured without asking
const SHELF := {"id": 9990, "type": "trophy_shelf1", "level": 1, "pos": [14.0, 0.7, 4.4], "rot_y": 270.0}   # Nico's room, east wall (trophy_shelf3: y 0.45)
const SHELF_SH := "res://scripts/props/trophy_shelf.gd"
const AFTER := 2.0           # s between the deed and the statue

static var forced := false   # tests: count although this is a test run
static var dev := false      # tests: shown() as in the developer's game
static var kept := {}        # co-op client: "statues" / "sinned" of tonight; Net gives it a new Settings.night in every act

var party: Node
var counting := false
var c := fresh()
var pending: Array[String] = []   # won, not yet held up
var _wait := AFTER
var _shelf: Node3D
var _shelf_due := true

static func fresh() -> Dictionary:
	return {"served": 0, "puffs": 0, "drinks": 0, "row": 0, "rounds": {}, "stacks": 0, "brawls": 0, "calmed": 0, "dance": 0,
		"drunk_secs": 0.0, "blackout": false, "talks": 0, "bad": 0, "fights": 0, "sinned": false,
		"clog": 0, "fails": 0, "blackouts": 0, "lost_pong": 0, "stacked": 0, "dry": 0.0}

static func earned(n: Dictionary, survived: bool) -> Array:
	var ok := {
		"guanyin": n.served >= SERVED,
		"saint": survived and n.drinks == 0 and n.puffs == 0 and not n.sinned,
		"blacklung": n.puffs >= CIGARETTES * DRAGS,
		"combostar": n.row >= ROW or n.stacks >= STACKS,
		"pacifist": n.brawls >= BRAWLS or n.calmed >= CALMED,
		"dirtydancing": n.dance >= DANCE,
		"ironliver": survived and n.drunk_secs >= DRUNK_SECS and not n.blackout,
		"diplomat": survived and n.talks >= TALKS and n.bad == 0 and n.fights == 0,
		"fecal": n.clog >= CLOG,
		"bum": n.fails >= FAILED,
		"alcoholic": n.blackouts >= BLACKOUTS,
		"loser": n.lost_pong >= LOST_PONG or n.stacked >= STACKED,
		"death": n.dry > DRY}
	return ok.keys().filter(func(id: String) -> bool: return ok[id])

# What the shelf and the menu page show: id -> date. Run from the project (not the exported game, not tests) everything is
# there; only shown, never saved, so winning one still works as for everybody.
static func shown() -> Dictionary:
	var out: Dictionary = Settings.statues.duplicate()
	if OS.has_feature("editor") and (dev or not (DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy" or "godot-quiet" in OS.get_executable_path())):
		for s: Dictionary in Statues.LIST:
			if not out.has(s.id):
				out[s.id] = "developer"
	return out

# Ids won in this night.
static func new_ones() -> Array:
	return (Settings.night.get("statues", []) as Array).duplicate()

# party.gd _ready().
static func attach(p: Node) -> void:
	var me: Node = load("res://scripts/acts/trophies.gd").new()
	me.name = "trophies"
	me.party = p
	p.add_child(me)
	if Net.client():   # hears from the host about Marc and the score (acts/score_screen.gd)
		var finale: Node = load("res://scripts/acts/score_screen.gd").new()
		finale.name = "Finale"
		p.add_child(finale)

static func _find() -> Node:
	var p := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("party")
	return p.get_node_or_null("trophies") if p != null else null

# The games: what happened ("row", "stack", "brawl", "calm", "dance", "clog", "fail") to player p (null = this computer's).
static func note(what: String, p: Node = null, n := 1) -> void:
	var me := _find()
	if me == null:
		return
	if p != null and Net.running and not Net.is_local(p):
		Net.tell(p, "trophies", "net_deed", [what, n])
	else:
		me.net_deed(what, n)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # also counts while a full-screen game has switched the world off
	if Settings.act < 2:   # a new night
		Settings.night.erase("statues")
		Settings.night.erase("sinned")
		kept = {}
	elif Net.client():
		Settings.night.merge(kept, true)
	var log_: Node = party.get_node_or_null("night_log")
	counting = forced or (log_ != null and (log_.real or (Settings.act == 1 and not log_._test_run())))
	c.sinned = Settings.night.get("sinned", false)
	party.happened.connect(_on_happened)
	var jobs: Node = party._jobs()
	if jobs != null and not Net.client():
		jobs.completed.connect(_on_completed.bind(jobs))

func _on_happened(what: String, _got: float) -> void:
	var p := Net.who()
	if Net.running and p != null and not Net.is_local(p):
		Net.tell(p, "trophies", "net_deed", [what, 1])
	else:
		net_deed(what, 1)

# A job ended as failed: on whoever had it, nobody in particular = on everybody. Not when a flatmate was on it.
func _on_completed(id: String, ok: bool, jobs: Node) -> void:
	if ok or not id in FAILS or jobs.by_helper or jobs.claimed.has(id):
		return
	var p: Node = jobs.modules.bar_shift._worker if id == "bar_shift" else Net.acting
	for q: Node in ([p] if is_instance_valid(p) else Net.players()):
		note("fail", q)

func net_deed(what: String, n: int) -> void:
	if not counting:
		return
	if (what in DRINKS or what == "puff") and Settings.act == 1:
		Settings.night["sinned"] = true
		kept["sinned"] = true
	if Settings.practice and not forced:
		return
	match what:
		"served": c.served += 1
		"puff": c.puffs += 1
		"blackout":
			c.blackout = true
			c.blackouts += 1
		"lost_beer_pong":
			c.lost_pong += 1
			c.fails += 1
		"stacked": c.stacked += 1
		"clog": c.clog = maxi(c.clog, n)
		"fail": c.fails += 1
		"talk_good", "talk_okay", "gift", "challenge": c.talks += 1
		"talk_wrong", "talk_angry", "refuse", "too_late": c.bad += 1
		"fight_won": c.fights += 1
		"fight_lost":
			c.fights += 1
			c.fails += 1
		"brawl": c.brawls += 1
		"calm": c.calmed += 1
		"row": c.row = maxi(c.row, n)
		"dance": c.dance = maxi(c.dance, n)
		"stack":   # n = which round
			c.rounds[n] = int(c.rounds.get(n, 0)) + 1
			c.stacks = maxi(c.stacks, c.rounds[n])
		_:
			if what in DRINKS:
				c.drinks += 1
	award(earned(c, false))

# Won for good: saved, on the shelf, to be held up.
func award(ids: Array) -> void:
	var got: Array = ids.filter(func(id: String) -> bool: return not Settings.statues.has(id))
	if got.is_empty():
		return
	for id: String in got:
		Settings.statues[id] = Time.get_date_string_from_system()
		pending.append(id)
		Settings.night["statues"] = new_ones() + [id]
		kept["statues"] = new_ones()
	Settings.save()
	_fill()
	_wait = AFTER

func _fill() -> void:
	if is_instance_valid(_shelf):
		load(SHELF_SH).fill(_shelf, shown().keys())

func _process(dt: float) -> void:
	if _shelf_due:
		_place_shelf()
	var jobs := get_tree().get_first_node_in_group("jobs")
	if get_tree().paused or party.stage in ["intro", "ending"] or not (party.can_process() or (jobs != null and jobs.busy)):
		return
	if counting and not Settings.practice and party.drunk >= DRUNK and not party.stage in ["blackout", "police", "ambulance"]:
		c.drunk_secs += dt
	if counting and not Settings.practice and Settings.act != 1 and jobs != null and c.dry <= DRY:
		c.dry = maxf(c.dry, jobs.age("restock_bar"))
		if c.dry > DRY:
			award(earned(c, false))
	if pending.is_empty():
		return
	_wait -= dt
	if _wait > 0.0 or party.stage != "" or (jobs != null and (jobs.busy or jobs.locked)):
		return
	var test: Node = ItemGet.new()
	var free: bool = test._may_stage(get_tree(), party)
	test.free()
	if free:
		_hold_up(pending.pop_front())
		_wait = AFTER

func _place_shelf() -> void:
	var house: Node = party.get_parent().get_node_or_null("House")
	if house == null or not party.get_parent().has_node("Crowd") or not ResourceLoader.exists(SHELF_SH) or not Catalog.items().has(SHELF.type):
		_shelf_due = false
	elif house.built and party.get_parent().get_node("Crowd").built:   # not before: building it takes a moment of real time,
		# which would change on which frame the walking map is ready
		_shelf_due = false
		_shelf = Furniture.place(house, SHELF)
		_shelf.remove_from_group("nav_src")   # no obstacle: the walking map is that of a house without it
		_fill()

static func _statue(id: String) -> Dictionary:
	for s: Dictionary in Statues.LIST:
		if s.id == id:
			return s
	return {}

# The item-found scene; returns it (null = not shown). `staged` false: at the end of the night, past its own checks.
func _hold_up(id: String, staged := true) -> Node:
	var s := _statue(id)
	var prop := Catalog.make(s.type)
	var line: String = s.caption if s.has("joke") else s.text
	var scene := get_tree().current_scene
	var me: Node = null
	if staged:
		ItemGet.show(get_tree(), prop, str(s.title).to_upper(), [line])
	elif scene != null and get_tree().get_first_node_in_group("player") != null:
		me = ItemGet.new()
		me.process_priority = 20
		scene.add_child(me)
		me._begin(get_tree(), null, prop, str(s.title).to_upper(), line, true)
	prop.free()
	return me

# ending.gd, before the morning chat: what only the end decides, and whatever was not held up yet. `cover` hides meanwhile.
static func night_over(p: Node, cover: CanvasLayer) -> void:
	var me := _find()
	if me == null or not me.counting or Settings.practice and not forced:
		return
	me.award(earned(me.c, p.lost_by == "survived"))
	if Settings.act == 2 and p.lost_by == "survived":   # act 3 next: the score screen shows them
		me.pending.clear()
		return
	while not me.pending.is_empty():
		var show: Node = me._hold_up(me.pending.pop_front(), false)
		if show != null:
			cover.visible = false
			await show.tree_exited
			if not is_instance_valid(cover):
				return
			cover.visible = true
