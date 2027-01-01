# The player's tasks ("jobs"). Node "Jobs" in scenes/main.tscn, group "jobs".
# Job modules are child nodes loaded from MODULES (scripts/jobs/<name>.gd, skipped while missing). Each module:
#   func setup(jobs) -> void           # calls jobs.register(id, self) for every job id it handles
#   var random := true/false            # may it start on its own (random event)?
#   func can_start(id: String) -> bool
#   func hold_back(id) -> bool          # optional: true = it is on its way but no task yet (no ticket); the module calls start(id) again
#   func start(id: String) -> void      # puts the world into the job state (clogs a toilet, overheats a receiver)
# and calls jobs.set_step(id, text, where) as it goes and jobs.complete(id, ok) at the end.
# Flatmates (phone.gd sends them, crowd/flatmates.gd walks them) can do a module's work. Optional module interface:
#   func helper_tasks() -> Array        # [{"id", "label", "stops": [{"at": Vector3, "secs": float, "carry": catalogue type or ""}]}]
#                                       # what may be delegated right now ("carry" = what they hold after that stop)
#   func helper_begin(id)               # a flatmate took it: remove the player's hotspots
#   func helper_step(id, i)             # stop i is done (e.g. take the hot receiver out of its place)
#   func helper_takeover(id)            # optional: the player grabbed what they carry and goes on from there
#   func helper_finish(id) / helper_fail(id)   # done (complete the job) / given up (hotspots back)
# Minigames: play(game_id, ctx) hosts scripts/minigames/<game_id>.gd; `var ok: bool = await g.finished`.
# Command line: `-- --job=<id>` starts a job at launch, `--no-events` turns random events off.
extends Node

const Sfx = preload("res://scripts/sfx.gd")
const Pace = preload("res://scripts/pace.gd")
const Acts = preload("res://scripts/acts/acts.gd")

const JOBS := {   # id -> [number, title]
	"unclog": [1, "Unclog the bathroom"], "dj_overheat": [2, "DJ set overheated"],
	"room5_overheat": [3, "Nico's room overheated"], "beer_pong": [4, "Play beer pong"],
	"rage_cage": [5, "Play rage cage"], "bar_shift": [7, "Bar shift"],
	"garage_key": [8, "Find the garage key"], "restock_bar": [9, "Restock the bar"],
	"puke": [6, "Clean up the puke"], "couple": [10, "Bathroom blocked"], "door_shift": [11, "Shot shift"],
	"tidy": [12, "Collect the empties"], "fridge": [13, "Fill the hallway fridge"], "calm": [14, "Neighbours at the door"],
	"fresh_air": [15, "Fresh air"],
	"duo_bar": [16, "Duo bar shift"], "brawl": [17, "Break up the brawl"], "dance": [18, "Dance duet"],   # co-op only
}
const DUO := ["duo_bar", "brawl", "dance"]   # need two players (their can_start(): Net.count() >= 2)
const MODULES := ["unclog_job", "beer_pong_job", "rage_cage_job", "receiver_job", "bar_shift_job", "duo_bar_job", "brawl_job", "dance_job", "hand_over_job", "restock_job", "shots_job", "door_shift_job", "puke_job", "couple_job", "tidy_job", "fridge_job", "calm_job", "fresh_air_job", "kids_job", "cry_job", "neighbours_job", "posts_job", "pickups_job", "inventory", "talk_job", "hud", "phone", "guide", "debug"]
const WEIGHT := {"couple": 1.4, "dj_overheat": 0.6, "room5_overheat": 0.6, "puke": 1.6, "bar_shift": 1.5}     # random events: chance relative to the others (1)
const MANDATORY := ["dj_overheat", "room5_overheat"]   # only the player can do them; the bar shift of the slot is the third
const PRO_MANDATORY := 2                # PRO: never more of them open at once ...
const PRO_SECOND := 0.25                # ... and while one is, another is this likely, compared to usual. Else they ignore each other
const OVERDUE := 80.0                   # ... which doubles, triples ... with every so many s a job has not come up
const COOP_SHIFT := 0.5                 # co-op: the solo bar shift comes up this much less, the duo shift is the big one
const PER_PLAYER := 0.1                 # co-op: this many more tasks (and walk-ups of guests) per friend
const CLIENT := ["guide", "phone", "hand_over_job", "tickets", "hud", "inventory", "debug"]   # modules a co-op client runs, the rest runs on the host
const MIN_OPEN := 2                     # below this the next event comes within HURRY s
const HURRY := 10.0
const MAX_OPEN := 8                     # no new event while this many jobs wait
const QUEUE_GAP := 1.5                  # s between two events that came due while the player was tied up
const EVENT_T := Vector2(18.0, 40.0)   # seconds between random events
const BABY_PACE := 1.5                 # BABY: EVENT_T is this much longer ...
const BABY_HURRY := 25.0               # ... and this replaces HURRY: together about 2/3 of the jobs (simulated)

signal changed                          # active list / steps changed (HUD)
signal completed(id: String, ok: bool)
signal started(id: String)              # the phone turns it into a message

var built := false    # all modules are there (pace.gd)
var active := {}    # id -> {"number": int, "title": String, "step": String, "where": Vector3 (INF = none)}
var modules := {}   # id -> module node
var by_helper := false   # true while a flatmate's finished work is being booked
var claimed := {}   # helper task id -> flatmate name
var _helper_of := {}   # helper task id -> module
# Of the player being served (Net.who()), see scripts/net/player_state.gd:
var busy: bool:   # a minigame is running
	get: return Net.state().busy
	set(v): Net.state().busy = v
var challenged: bool:   # the last one was started by a guest's challenge (ctx "challenged")
	get: return Net.state().challenged
	set(v): Net.state().challenged = v
var current: Node:   # the running minigame, or null
	get: return Net.state().current if is_instance_valid(Net.state().current) else null
	set(v): Net.state().current = v
var locked: bool:   # the player is tied to a job (shot shift): no phone, no inventory, police wait
	get: return Net.state().locked
	set(v): Net.state().locked = v
var key_at := "fridge"   # the one kitchen key: "fridge", "player" or a flatmate's name (move_key)
var key_player := 0      # ... "player": whose (peer id)
signal key_moved(to: String)
var events := true
var pace := 1.0        # see BABY_PACE
var done_age := 0.0     # s the job that is being booked had been open, up to its urgent part (party.gd: aura for quick work)
var last_helper := ""  # who did the work that is being booked (by_helper)
var _event_t := 0.0
var _due := 0          # events that wait for the player to be free (_let_in)
var _due_t := 0.0      # s until the next one of them may start
var _clock := 0.0      # seconds played, see tick()
var _came := {}        # job id -> _clock when it last came up
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group("jobs")
	_rng.randomize()
	pace = BABY_PACE if Settings.difficulty == 0 else 1.0
	_event_t = _rng.randf_range(EVENT_T.x, EVENT_T.y) * pace
	events = not OS.get_cmdline_user_args().has("--no-events") and not Settings.practice
	if Net.client():
		events = false
	for m: String in MODULES:
		if Net.client() and not m in CLIENT:
			continue
		var path := "res://scripts/jobs/%s.gd" % m
		if not ResourceLoader.exists(path):
			continue
		var n: Node = load(path).new()
		n.name = m
		add_child(n)
		if n.has_method("setup"):
			n.setup(self)
		if Pace.due(): await Pace.rest(self)
	built = true
	if Net.running and Net.is_host():
		changed.connect(func() -> void: Net.send_tickets.call_deferred(net_pack()))
		key_moved.connect(func(_to: String) -> void: Net.send_tickets.call_deferred(net_pack()))
		Net.begun.connect(func() -> void: Net.send_tickets(net_pack()))
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--job="):
			_start_later(a.get_slice("=", 1))

func _start_later(id: String) -> void:
	for _i in 600:   # after the navmesh bake and the crowd spawn (up to ~10 s)
		var cr := get_tree().get_first_node_in_group("crowd")
		if cr == null or (cr.ready_nav and cr.field != null):
			break
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	if not start(id):
		push_warning("jobs: cannot start " + id)

func register(id: String, module: Node) -> void:
	modules[id] = module

func title(id: String) -> String:
	return JOBS[id][1] if JOBS.has(id) else id

func can_start(id: String) -> bool:
	if Settings.act == 2 and Acts.not_ready(id, float(get_tree().get_first_node_in_group("party").stats["time"])):
		return false
	return modules.has(id) and not active.has(id) and modules[id].can_start(id)

func start(id: String) -> bool:
	if not can_start(id):
		return false
	if modules[id].has_method("hold_back") and modules[id].hold_back(id):
		return true
	active[id] = {"number": int(JOBS.get(id, [0])[0]), "title": title(id), "step": "", "where": Vector3.INF, "at": _clock}
	_came[id] = _clock
	modules[id].start(id)
	changed.emit()
	started.emit(id)
	return true

func move_key(to: String) -> void:
	if to == key_at and (to != "player" or key_player == Net.id_of(Net.who())):
		return
	key_at = to
	key_player = Net.id_of(Net.who()) if to == "player" else 0
	for p: Node in Net.players():
		if to == "player" and Net.id_of(p) == key_player:
			p.keys["kitchen"] = true
		else:
			p.keys.erase("kitchen")
	key_moved.emit(to)

func set_step(id: String, text: String, where := Vector3.INF) -> void:
	if not active.has(id):
		return
	active[id].step = text
	active[id].where = where
	changed.emit()

func complete(id: String, ok := true) -> void:
	if not active.has(id):
		return
	if not ok and not by_helper and not claimed.has(id):
		Sfx.growl(self)
	done_age = float(active[id].get("waited", age(id)))
	active.erase(id)
	changed.emit()
	completed.emit(id, ok)

# The urgent part of job `id` is done, the rest may take its time: its age starts again.
func renew(id: String) -> void:
	if active.has(id):
		if not active[id].has("waited"):
			active[id]["waited"] = age(id)
		active[id].at = _clock
		changed.emit()

# Seconds since job `id` started (0 if it is not active).
func age(id: String) -> float:
	return _clock - float(active[id].at) if active.has(id) else 0.0

# ---------- flatmates ----------

# Everything a flatmate could be sent to do now (not claimed yet).
func helper_tasks() -> Array:
	var out := []
	for m: Node in get_children():
		if not m.has_method("helper_tasks"):
			continue
		for t: Dictionary in m.helper_tasks():
			if not claimed.has(t.id):
				_helper_of[t.id] = m
				out.append(t)
	return out

func helper_begin(id: String, who: String) -> void:
	claimed[id] = who
	_helper_of[id].helper_begin(id)
	changed.emit()

func helper_step(id: String, i: int) -> void:
	if claimed.has(id) and _helper_of[id].has_method("helper_step"):
		_helper_of[id].helper_step(id, i)

func helper_end(id: String, ok: bool) -> void:
	if not claimed.has(id):
		return
	last_helper = claimed[id]
	claimed.erase(id)
	if ok:
		by_helper = true
		_helper_of[id].helper_finish(id)
		by_helper = false
	else:
		_helper_of[id].helper_fail(id)
	changed.emit()

# The player takes the work out of the flatmate's hands: it is theirs from this step on (module: helper_takeover(id)).
func helper_takeover(id: String) -> bool:
	if not claimed.has(id) or not _helper_of[id].has_method("helper_takeover"):
		return false
	claimed.erase(id)
	_helper_of[id].helper_takeover(id)
	changed.emit()
	return true

func _weight(id: String) -> float:
	return float(WEIGHT.get(id, 1.0)) * (COOP_SHIFT if Net.running and id == "bar_shift" else 1.0) * (1.0 + (_clock - float(_came.get(id, 0.0))) / OVERDUE)

func _pick_event(ids: Array) -> String:
	var total := 0.0
	for id: String in ids:
		total += _weight(id)
	var k := _rng.randf() * total
	for id: String in ids:
		k -= _weight(id)
		if k <= 0.0:
			return id
	return ids[-1]

func _process(dt: float) -> void:
	tick(dt)

# The clock of the tasks: their ages and the next event. Goes on in games, talks and fights (party.tick() does the same for
# the fun), stands still at the end and in the scenes of party.STILL. The tutorial's stands still in games.
func tick(dt: float) -> void:
	var party := get_tree().get_first_node_in_group("party")
	if Net.running and not Net.going:   # nobody starts without the others
		return
	if Net.client():   # the host's clock (Net), running on between two messages
		_clock += dt * (party.time_k if party != null else 1.0)
		return
	if party != null:
		dt *= party.time_k
	if Settings.practice:
		if busy:
			return
	elif party != null and (party.stage == "ending" or (party.stage in party.STILL and not party.easy)):
		return
	_clock += dt
	if not events:
		return
	_event_t -= dt * (party.SLOWED if party != null and party.long_scene() else 1.0) * (party.hardness() if party != null else 1.0) * (1.0 + PER_PLAYER * (Net.count() - 1))
	if active.size() + _due < MIN_OPEN:
		_event_t = minf(_event_t, BABY_HURRY if pace > 1.0 else HURRY)
	if _event_t <= 0.0:
		_event_t = _rng.randf_range(EVENT_T.x, EVENT_T.y) * pace
		if active.size() + _due < MAX_OPEN:
			_due += 1
	_let_in(party, dt)

func mandatory_open() -> int:
	var n := int(modules.has("bar_shift") and modules.bar_shift.has_method("on_duty") and modules.bar_shift.on_duty())
	for id: String in MANDATORY:
		n += int(active.has(id))
	return n

# May chance bring one (more) mandatory task?
func _another_mandatory() -> bool:
	var n := mandatory_open()
	if Settings.difficulty != 2 or n == 0:
		return true
	return n < PRO_MANDATORY and _rng.randf() < PRO_SECOND

# Starts what is due, one after another, as soon as the player is free.
func _let_in(party: Node, dt: float) -> void:
	_due_t -= dt
	if _due == 0 or _due_t > 0.0 or (party.free_to_nag(self).is_empty() if party != null else busy):
		return
	_due -= 1
	_due_t = QUEUE_GAP
	if active.size() >= MAX_OPEN:   # filled up meanwhile
		return
	var ids := []
	for id: String in modules:
		if bool(modules[id].get("random")) and can_start(id) and (party == null or party.may_happen(id)) \
				and (not id in MANDATORY or _another_mandatory()):
			ids.append(id)
	if not ids.is_empty():
		start(_pick_event(ids))

# Lives beside a full-screen minigame and keeps both clocks going while the world is off. Stops with the tree (pause, F notes).
class WorldClock extends Node:
	var jobs: Node

	func _process(dt: float) -> void:
		if not is_instance_valid(jobs) or jobs.can_process():   # the world is on: it ticks itself
			return
		var party := get_tree().get_first_node_in_group("party")
		if party != null:
			party.tick(dt)
		jobs.tick(dt)

# The party's sound goes on, muffled, while a full-screen minigame has switched the world off.
func _music_through_the_wall(on: bool) -> void:
	var party := get_tree().get_first_node_in_group("party")
	for n: String in ["sound", "crowd_sound"]:
		var m: Node = party.get_node_or_null(n) if party != null else null
		if m != null:
			m.muffled = on
			m.process_mode = Node.PROCESS_MODE_ALWAYS if on else Node.PROCESS_MODE_INHERIT

# ---------- minigame host ----------

# Starts scripts/minigames/<game_id>.gd and returns it (null if missing or one is already running).
# Rip-out games disable the world (main scene process off, root 3D rendering off); overlays freeze the player.
# p: who plays, default the player being served (Net.who()). A friend's game runs on their computer: what comes back is a stand-in with
# the same `finished` and `result` (net/remote_game.gd); nodes in ctx arrive as their copies, Callables do not.
func play(game_id: String, ctx := {}, p: Node = null) -> Node:
	if p != null and p != Net.who():
		return Net.as_player(p, play.bind(game_id, ctx))
	var path := "res://scripts/minigames/%s.gd" % game_id
	if busy or not ResourceLoader.exists(path):
		return null
	if not Net.is_local(Net.who()):
		var s := Net.state()
		s.busy = true
		s.challenged = bool(ctx.get("challenged", false))
		var far: Node = Net.play(Net.who(), self, game_id, ctx)
		s.current = far
		far.finished.connect(func(ok: bool) -> void:
			s.busy = false
			s.current = null
			_lost(ok, game_id, far))
		return far
	busy = true
	challenged = bool(ctx.get("challenged", false))
	var g: Control = load(path).new()
	current = g
	g.id = game_id
	var layer := CanvasLayer.new()
	layer.layer = 50
	get_tree().root.add_child(layer)
	_game_layer = layer
	var scene := get_tree().current_scene
	var player := Net.local() if Net.local() != null else Net.who()
	var mouse := Settings.mouse_mode
	layer.add_child(g)
	if g.overlay:
		if player != null:
			player.frozen = true
	elif Net.running:   # co-op: only the picture is off, the night goes on
		get_tree().root.disable_3d = true
		if player != null:
			player.frozen = true
		_music_through_the_wall(true)
		layer.add_child(Fried.filter())
	else:
		scene.process_mode = Node.PROCESS_MODE_DISABLED
		get_tree().root.disable_3d = true
		_music_through_the_wall(true)
		var clock := WorldClock.new()
		clock.jobs = self
		layer.add_child(clock)
		layer.add_child(Fried.filter())
	g.finished.connect(func(ok: bool) -> void:
		busy = false
		current = null
		_lost(ok, game_id, g)
		if is_instance_valid(scene):
			scene.process_mode = Node.PROCESS_MODE_INHERIT
		_music_through_the_wall(false)
		get_tree().root.disable_3d = false
		if player != null and is_instance_valid(player):
			player.frozen = false
		Settings.mouse_mode = mouse
		layer.queue_free())
	g.begin(ctx)
	return g

var _game_layer: CanvasLayer

# The house goes while a game is open (quick lobby -> real night): the game hangs under root and would come along.
func _exit_tree() -> void:
	if is_instance_valid(_game_layer) and not _game_layer.is_queued_for_deletion():
		_music_through_the_wall(false)
		get_tree().root.disable_3d = false
		_game_layer.queue_free()

func _lost(ok: bool, game_id: String, g: Node) -> void:
	if Net.client():   # booked on the host
		return
	if not ok and game_id == "beer_pong" and (g.threw or Settings.practice):   # lost or given up, not just looked in (rage cage has no loser)
		var party := get_tree().get_first_node_in_group("party")
		if party != null:
			party.event("lost_" + game_id)

# ---------- co-op ----------

# The tickets as the clients show them. `at` is on the host's clock (Net keeps _clock in step).
func net_pack() -> Dictionary:
	return {"active": active, "claimed": claimed, "key_at": key_at, "key_player": key_player, "helpers": helper_ids()}

func helper_ids() -> Array:   # what a flatmate could be sent to do: for the phone of a client
	return helper_tasks().map(func(t: Dictionary) -> Dictionary: return {"id": t.id, "label": t.get("label", "")})

var net_helpers: Array = []   # client: helper_ids() of the host

func net_apply(d: Dictionary) -> void:
	var was := active
	active = d.active
	claimed = d.claimed
	net_helpers = d.helpers
	if key_at != d.key_at or key_player != int(d.key_player):
		key_at = d.key_at
		key_player = d.key_player
		var p := Net.local()
		if p != null:
			if key_at == "player" and key_player == Net.me():
				p.keys["kitchen"] = true
			else:
				p.keys.erase("kitchen")
		key_moved.emit(key_at)
	changed.emit()
	for id: String in active:
		if not was.has(id):
			started.emit(id)
	for id: String in was:
		if not active.has(id):
			completed.emit(id, true)
