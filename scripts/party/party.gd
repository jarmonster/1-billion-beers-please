# The party's four meters (0-100, drunk to DRUNK_MAX) and everything that moves them. Node "Party" in scenes/main.tscn, group "party".
#   drunk: how drunk the player is     fun: mood of the party     danger: trouble brewing     stress: the player's nerves
# THE FUN FORMULA (fun_rate(), runs every second, also in games and talks: tick()):
#   D = music - tasks, both counted in "normal open tasks".  D > 0: fun += SCALE * RISE * D * aura_factor()
#                                                            D < 0: fun += SCALE * D / aura_factor()  (x SLOWED in long_scene())
#   music: power(volume) of both party rooms, half each; a room with a dead receiver counts negative (sound.gd music()).
#   tasks: size x age of every open fun job (TASKS, AGE). Finishing one only stops the bleeding; quick work gives aura (SPEED_AURA).
# One-off fun (EVENTS, BAR_*) is written in MINUTES OF MEDIUM MUSIC (minute()), so it follows SCALE; give_fun() applies the aura.
# Loud music (from volume 5) raises danger, open windows multiply it; jobs cost stress, stress spoils timing.
# The shot shift, the passed-out guest and the neighbours raise danger instead of draining fun.
# The more jobs are open, the faster stress grows (burden).
# Other scripts report what happened with event("name"); ALL tuning numbers live in this file.
# Modules (scripts/party/<name>.gd, func setup(party)) react to limit(meter):
#   drunk_fx (drunk DRUNK_MAX: blackout), police (danger 100), ending (fun 0: WACK / LAME / BOOOOORING).
# The stage: big scenes that must not overlap (a talk, the fight, police, blackout, ending) call take_stage(name)
# first and leave_stage(name) at the end. While someone has it, no limit fires.
# Difficulty (Settings.difficulty): BABY gets 2/3 of the jobs (jobs.gd), NORMAL is the game as tuned, PRO also loses when the
# player sobers up: below PRO_DRUNK a countdown runs (sober_left), at its end the party is WACK.
# Aura (`aura`, hidden 0..100; aura_fx.gd makes the player glow) comes from winning, combos, close calls, smoking inside (AURA): conversations forgive more, only the most aggressive guests
# still start fights (has_aura) and due jobs wait longer (patience).
# Below 0 (aura_down, AURA_LOSS: lost games, bad talks, letting kids in) it works against the player: deficit().
# Every point of stress gained costs aura (STRESS_AURA); calming down gives none back and bad aura makes no stress.
# Guests follow the fun (target_share(): groups walk out below 40), and the emptier the house the less every GAIN counts (fullness()).
# The night: BABY and NORMAL are won after NIGHT s ("SURVIVED"), PRO goes on until it is lost and gets harder (hardness()); its
# best time is kept per player (Settings.best). At fun 0 it is over at once, also in the middle of a game (`over`).
# `kids`: children in the party; each makes everything that raises danger worse (kid_k).
# Breakdown (`meltdown`): stress at 100 stays there and the player cannot sprint until they cried in the shower
# (jobs/cry_job.gd -> calm_down()) or drank themselves up to DROWN.
# For now it never comes (BREAKDOWN): stress is hidden like the aura and only spoils the timing a little.
# Settings.practice (tutorial): events still move the meters, but nothing drifts, nags or ends.
# The night is written down for the recap: `tally` (event name -> times), `job_log`, `lost_by`.
# Command line: `-- --meters=fun,drunk,danger[,stress]` start values, e.g. --meters=60,80,0
extends Node

const Pace = preload("res://scripts/pace.gd")

signal changed(meter: String, amount: float)   # event() only, not the slow drift (HUD notes)
signal limit(meter: String)
signal happened(what: String, fun_got: float)   # every event(), with the fun it really moved (night_log.gd)
signal aura_up(amount: float)
signal aura_down(amount: float)   # > 0
signal broke_down(on: bool)   # meltdown began / is over

const MODULES := ["sound", "crowd_sound", "drunk_fx", "stress_fx", "aura_fx", "aura_pop", "police", "ambulance", "ending", "night_log", "fun_line", "smoke_fx", "clock"]

# event -> {meter: amount}; "fun" in minutes of medium music (minute(), about 7.5 fun), before the aura
const EVENTS := {
	"beer_sip": {"drunk": 4.0}, "long_sip": {"drunk": 5.0}, "cup": {"drunk": 12.0},
	"job_done": {}, "shift_failed": {"fun": -0.28}, "game_won": {"fun": 0.56}, "served": {"stress": 1.0},   # served: its fun is bar_serve()
	"shot": {"fun": 0.0, "drunk": 14.0}, "door_shot": {"drunk": 9.0}, "puff": {"stress": -10.0}, "own_job": {"stress": 8.0}, "helped": {"stress": -1.0},
	"text": {"stress": 3.0}, "nagged": {}, "calmed": {"danger": -15.0}, "key_missing": {"fun": -0.28, "stress": 5.0},
	"door_good_in": {"fun": 0.28}, "door_good_out": {"fun": -0.28}, "door_bad_in": {"danger": 8.0}, "door_bad_out": {},   # turning people away never lowers the danger
	"lost_beer_pong": {},   # only for the recap
	"close_call": {}, "combo": {}, "stacked": {},   # rage cage / beer pong: only aura
	"combo_hard": {"danger": 3.0},   # beer pong, from the 4th in a row on: the rival gets sour
	"receiver_down": {"fun": -0.75},   # the shock; from then on its room counts negative
	"ambulance": {"danger": 35.0, "fun": -0.94},   # somebody lay there too long (ambulance.gd)
	"kid_in": {"danger": 8.0}, "kid_out": {"fun": 0.19}, "kid_home": {"fun": 0.1},   # a child at the shot table let in / turned away, sent home later
	"bar_good": {"fun": 0.19}, "bar_bad": {"fun": -0.19},   # a question over the counter
	"scold": {"fun": 0.1}, "unserved": {"fun": -0.28, "danger": 4.0},
	"talk_good": {"fun": 0.375}, "talk_okay": {"fun": 0.19}, "talk_wrong": {"fun": -0.28}, "talk_angry": {"danger": 8.0},
	"gift": {"fun": 0.47}, "challenge": {"fun": 0.19}, "refuse": {"fun": -0.375}, "too_late": {"fun": -0.375},
	"fight_won": {"fun": 1.4, "danger": -15.0, "stress": -5.0}, "fight_lost": {"fun": -1.4, "danger": 10.0, "stress": 10.0},
	"shove": {"danger": 3.0},
	"cried": {},   # only for the recap
	"blackout": {"fun": -1.4, "drunk": -60.0}, "police_left": {"danger": -60.0},
}
const STAT_OF := {"job_done": "jobs", "game_won": "games", "fight_won": "fights_won", "fight_lost": "fights_lost",
	"served": "served", "shot": "shots", "door_shot": "shots", "talk_good": "talks", "talk_okay": "talks", "gift": "talks", "challenge": "talks"}
const GAMES := ["beer_pong", "rage_cage"]

# --- the fun formula
const SCALE := 0.052         # fun per second that one normal open task costs
const RISE := 0.6            # fun rises this much slower than it falls
const MUSIC_QUIET := 2.0     # open tasks the music of both rooms cancels at volume 1 ...
const MUSIC_MID := 4.0       # ... at medium volume (3.2) ...
const MUSIC_LOUD := 5.0      # ... and at 10
const AGE := Vector2(0.5, 1.5)   # an open task counts its size times this: fresh .. ticket all red
const SLOWED := 0.5          # fun loss and new tasks in long scenes (long_scene())
const AURA_LOW := 0.5        # aura_factor() at -100 aura ...
const AURA_HIGH := 1.75      # ... and at 100: gains times this, losses divided by it
const AURA_CURVE := 0.7      # below 1: the first points count more than the last ones
const SPEED_AURA := 12.0     # aura for a normal task finished at once by the player, down to 0 when its ticket is all red
const BAR_FIRST := 0.075     # minutes of medium music for a served guest ...
const BAR_STEP := 0.043      # ... plus this much per fast one in a row before ...
const BAR_MAX := 0.375       # ... up to this
const OWN_GAME := 0.5        # beer pong / rage cage without having been challenged: this share of their fun
const CAGE_FUN := 0.5        # rage cage: this share of medium music on top while playing (nobody wins there)
const LONG := ["punchout", "beer_pong", "rage_cage", "unclog"]   # games that count as a long scene, besides the two shifts
const GLOBAL := ["intro", "ending", "ambulance"]   # these always hold everybody
const STILL := ["intro", "police", "blackout", "ambulance", "cry"]   # stages in which the fun stands still
# ---

const NIGHT := [600.0, 840.0]   # s of play until a BABY / NORMAL night is survived
const LAST_CALL := 60.0      # ... this many s before, the HUD says so
const PRO_HARDER := 1200.0   # PRO: after this many s open tasks cost twice as much and come twice as often ...
const PRO_HARDEST := 3.0     # ... up to this
const SHARE := [Vector2(5.0, 0.1), Vector2(20.0, 0.5), Vector2(40.0, 1.0)]   # fun -> share of the guests that stays
const GROUP := Vector2i(2, 5)       # that many go together ...
const GROUP_EVERY := Vector2(3.0, 6.0)   # ... every so many s, twice as often when far too many are left
const EMPTY_GAIN := 0.4      # fun gains in an empty house count this much
const ARRIVE_ABOVE := 70.0   # new guests come from this much fun on ...
const ARRIVE_EVERY := 8.0    # ... one every so many s

const DRUNK_MAX := 110.0     # blackout; the effects are at their worst from 100 on
const SOBER := 0.07          # drunk per second
const AFTER_SOBER := 0.5     # ... times this while cleaning up (act 3)
const CALM := 0.06           # danger per second
const HUSH := 0.04           # ... more per silent party room (nothing from volume 1 on)
const LOUD := 0.38            # danger per second and party room at volume 10, nothing up to 5 (sound.gd nuisance)
const WINDOW := 0.45          # ... plus this share per open window
const RELAX := 0.05          # stress per second
const LOAD_STRESS := 0.06    # stress per second and open job beyond the first (burden())
const BREAKDOWN := false     # stress is a hidden value for now: no breakdown at 100 (meltdown, jobs/cry_job.gd)
const LAG := 0.09           # s the hands react late in timing games at 100 stress (lag())
const ANSWER_T := Vector2(1.15, 0.7)   # answer_time(): times this at 0 .. 100 stress
const NERVES := 0.6          # focus() at 100 stress: the green zone shrinks to this
const SOOTHE := 0.5          # one point of drunk cancels this much stress
const DROWN := 75.0          # a sip that gets you this drunk ends a breakdown, too
const SMOKER := 0.03         # fun per second and person smoking inside
const RAID := 0.05           # fun per second while the kitchen stands open
const RAID_T := 30.0
# Open jobs: id -> ["fun", size (1 = a normal task), s until the ticket is all red], ["danger", danger per second once it is, s]
# or ["music", size for the aura only, s]: the dead receiver counts in the music. A fresh danger job does DRAIN_FROM of its rate.
const TASKS := {
	"unclog": ["fun", 1.4, 160.0], "couple": ["fun", 1.0, 160.0], "puke": ["fun", 1.4, 150.0],
	"dj_overheat": ["music", 1.0, 90.0], "room5_overheat": ["music", 1.0, 90.0],
	"restock_bar": ["fun", 1.0, 150.0], "bar_shift": ["fun", 1.0, 150.0],
	"tidy": ["fun", 0.7, 200.0], "fridge": ["fun", 0.7, 200.0],
	"door_shift": ["danger", 0.2, 130.0], "fresh_air": ["danger", 0.2, 150.0], "calm": ["danger", 0.15, 90.0],
	"duo_bar": ["fun", 1.0, 150.0], "brawl": ["danger", 0.35, 60.0], "dance": ["fun", 0.7, 200.0]}   # co-op
const DRAIN_FROM := 0.15
const DRAIN_K := [0.6, 1.0, 1.25]   # what open tasks cost, by difficulty
const HOT := 0.5             # from this heat on the puke gets a warning
const QUEUE_T := 45.0        # a bar guest may wait this long
const QUEUE := 0.1           # then fun drops this much per second
const QUEUE_NERVES := 0.08
const HELPED := 0.4          # an open job counts this much while a flatmate is on it
const PUKE_FROM := 50.0      # nobody throws up at a boring party: the puke job only comes from this much fun
const PRO_DRUNK := 35.0      # PRO: stay at least this drunk
const PRO_HOLD := 12.0       # ... of which this many s are left for after a game or the shot shift
const PRO_T := 30.0          # ... or be back up within this many s
const PRO_SLOW := Vector2(55.0, 0.5)   # ... and from this drunk on every drink only counts this much: no quick blackout
const PRO_FREE := 150.0      # ... counts once you have been that drunk, or from this second on
const AURA := {"puff": 9.0, "close_call": 15.0, "combo": 6.0, "game_won": 15.0, "fight_won": 25.0, "bar_good": 3.0, "kid_out": 4.0, "kid_home": 4.0}   # event -> aura (puff: only inside the house)
const AURA_LOSS := {"talk_wrong": 6.0, "talk_angry": 10.0, "refuse": 4.0, "bar_bad": 4.0, "fight_lost": 18.0,
	"lost_beer_pong": 12.0, "stacked": 5.0, "nagged": 6.0, "kid_in": 12.0, "blackout": 15.0}
const AURA_FADE := 0.12      # ... back towards 0 per second
const STRESS_AURA := 0.5     # aura lost per point of stress gained
const LOW_TIME := 0.8        # at -100 aura: answer_time() times this
const LOW_TALK := 0.5        # ... fights are this much likelier
const KID := 0.25            # per child: danger gained by event() ...
const KID_MAX := 2.0         # ... at most times this
const AURA_FROM := 40.0      # from here on it counts (has_aura)
const AURA_WAIT := 1.75      # deadlines are up to this much longer
const FIGHT_FROM := 25.0      # below this danger nobody starts a fight
const FIGHT_PAUSE := Vector2(180.0, 60.0)   # s of peace after a fight: at low .. full danger

var built := false          # (pace.gd)
# Of the player being served (Net.who(); alone: the player). scripts/net/player_state.gd
var drunk: float:
	get: return Net.state().drunk
	set(v): Net.state().drunk = v
var stress: float:
	get: return Net.state().stress
	set(v): Net.state().stress = v
var meltdown: bool:       # see above
	get: return Net.state().meltdown
	set(v): Net.state().meltdown = v
var aura: float:          # -100..100, hidden, never shown as a number that is true
	get: return Net.state().aura
	set(v): Net.state().aura = v
var fun := 60.0
var danger := 10.0
var kids := 0               # children in the party (jobs/kids_job.gd counts them)
var _open_t := 0.0          # s the kitchen has been unlocked
var stats := {"time": 0.0, "drinks": 0, "jobs": 0, "games": 0, "served": 0, "shots": 0, "talks": 0, "fights_won": 0, "fights_lost": 0}
var tally := {}              # event name -> how often tonight
var job_log: Array[Dictionary] = []   # {"id", "ok": bool, "who": flatmate or "" = the player, "t": s}
var lost_by := ""            # "fun", "sober", "police", "ambulance" or "survived" once it is over
var over := false            # the fun is gone: nothing counts any more, the ending comes
var survived := false        # NIGHT is reached: nothing can go wrong any more, the ending waits for a free moment
var sober_left := -1.0       # PRO: s left to get drunk again, -1 = drunk enough
var _pro_on := false
var raided := false          # danger hit 100: it stays there, the police come, only talking them out of it (event police_left) ends it
var cops_here := false       # ... and they are here: the head blows up (police.gd sets it, head_fx.gd shows it)
var easy: bool:            # the stage is taken, but whoever has it is still on their way: the player may do as they like
	get: return Net.state().easy
	set(v): Net.state().easy = v
var leak := 0.0              # fun per second lost to smokers, the open kitchen and the bar queue (today, not aura-scaled)
var everybody := ""         # co-op: a scene that holds all players (GLOBAL, seize())
var stage: String:              # who has the stage ("" = free), the scene of all players first
	get: return everybody if everybody != "" else Net.state().stage
	set(v):
		if v in GLOBAL:
			everybody = v
		else:
			if v == "":
				everybody = ""
			Net.state().stage = v
var _fight_at := -1000.0     # stats.time of the last fight
var _sips := 0
var _flow := 0.0             # part of the next arriving guest
var _group_t := 0.0          # s until the next group may go
var _most := 0               # most guests there were tonight
var _left_told := 0          # 1 = said that they start to leave, 2 = that half of them are gone
var _raid_told := false
var _call_told := false
var _puke_told := false
var _hit := {}               # meter -> true: reached its limit, waiting for a free stage to fire

func _init() -> void:
	Net.fresh_states()

func _ready() -> void:
	add_to_group("party")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--meters="):
			var v := a.get_slice("=", 1).split_floats(",")
			if v.size() >= 3:
				stress = v[3] if v.size() > 3 else 0.0
				fun = v[0]
				drunk = v[1]
				danger = v[2]
				for m: String in ["fun", "drunk", "danger", "stress"]:
					_move(m, 0.0)
	for m: String in MODULES:
		var path := "res://scripts/party/%s.gd" % m
		if not ResourceLoader.exists(path):
			continue
		var n: Node = load(path).new()
		n.name = m
		add_child(n)
		n.setup(self)
		if Pace.due(): await Pace.rest(self)
	load("res://scripts/acts/trophies.gd").attach(self)
	built = true
	var j := _jobs()
	if j != null:
		j.completed.connect(_job_done)

func _jobs() -> Node:
	return get_tree().get_first_node_in_group("jobs") if is_inside_tree() and get_tree().get_first_node_in_group("jobs") != null \
		else get_parent().get_node_or_null("Jobs")

func _job_done(id: String, ok: bool) -> void:
	job_log.append({"id": id, "ok": ok, "who": _jobs().last_helper if _jobs().by_helper else "", "t": stats["time"]})
	if ok and id == "rage_cage":
		return   # no winner: its fun comes while playing (CAGE_FUN)
	if ok:
		event("game_won" if id in GAMES else "job_done")
		if not id in GAMES:
			event("helped" if _jobs().by_helper else "own_job")
			if not _jobs().by_helper:
				_quick_work(id)
	elif id == "bar_shift":
		event("shift_failed")

# Something happened: move the meters (see EVENTS).
func event(what: String, p: Node = null) -> void:
	if p != null and p != Net.who():
		Net.as_player(p, func() -> void: event(what))
		return
	if stage == "ending" or over:
		return
	if Net.client():   # the host books it
		Net.ask_event(what)
		return
	if not EVENTS.has(what):
		push_warning("party: unknown event " + what)
		return
	tally[what] = int(tally.get(what, 0)) + 1
	if what == "police_left":
		raided = false
		cops_here = false
	var got := 0.0
	for m: String in EVENTS[what]:
		var v := float(EVENTS[what][m])
		if m == "fun":
			v = in_fun(v) * (game_share() if what == "game_won" else 1.0)
			got = v
		elif m == "danger" and v > 0.0:
			v *= kid_k()
		add(m, v)
	happened.emit(what, got)
	if what == "puff":
		var smoker := Net.who()
		if smoker != null and smoker.has_method("smoking_inside") and smoker.smoking_inside():
			gain_aura(AURA["puff"])
	elif AURA.has(what):
		gain_aura(AURA[what])
	elif AURA_LOSS.has(what):
		lose_aura(AURA_LOSS[what])
	if what == "blackout":
		Net.state().hit_drunk = false   # a last cup on the way down does not count twice
	if what.begins_with("fight_"):
		_fight_at = stats["time"]
	if STAT_OF.has(what):
		stats[STAT_OF[what]] += 1
	if what == "cup":
		stats["drinks"] += 1
	elif what in ["beer_sip", "long_sip"]:
		_sips += 1
		if _sips % 6 == 0:
			stats["drinks"] += 1

# ---------- the fun formula ----------

# Open tasks that the music of both rooms would cancel at `volume` 0..10: MUSIC_QUIET at 1, MUSIC_MID at 3.2, MUSIC_LOUD at 10.
static func power(volume: float) -> float:
	if volume < 1.0:
		return MUSIC_QUIET * maxf(volume, 0.0)
	var x := log(minf(volume, 10.0)) / log(10.0)
	var a := 4.0 * (MUSIC_MID - MUSIC_QUIET) - (MUSIC_LOUD - MUSIC_QUIET)
	return MUSIC_QUIET + a * x + (MUSIC_LOUD - MUSIC_QUIET - a) * x * x

# Fun of one minute of medium music without open tasks and aura: the unit of all one-off fun.
static func minute() -> float:
	return MUSIC_MID * RISE * SCALE * 60.0

# AURA_LOW .. 1 .. AURA_HIGH
func aura_factor() -> float:
	return _factor(aura)

# ... of the whole team, for what nobody did alone: the average.
func team_factor() -> float:
	if Net.client():
		return net_team[0]
	var v := 0.0
	for id: int in _team():
		v += _factor(Net.state_of(id).aura)
	return v / _team().size()

func _team() -> Array:
	return Net.roster.keys() if Net.running else [1]

func _factor(aura: float) -> float:
	return lerpf(1.0, AURA_HIGH if aura >= 0.0 else AURA_LOW, pow(absf(aura) / 100.0, AURA_CURVE))

# Minutes of medium music -> fun, with the aura: gains times the factor (and the empty house), losses divided by it.
func in_fun(minutes: float) -> float:
	return minutes * minute() * (aura_factor() * fullness() if minutes > 0.0 else 1.0 / aura_factor())

# Share of its fun that the running (or just finished) table game gives.
func game_share() -> float:
	var jobs := _jobs()
	return 1.0 if jobs == null or jobs.challenged else OWN_GAME

# PRO: 1 at the start, growing with the time.
func hardness() -> float:
	return minf(1.0 + float(stats["time"]) / PRO_HARDER, PRO_HARDEST) if Settings.difficulty == 2 else 1.0

# Share of tonight's guests that stays at this much fun.
static func target_share(at: float) -> float:
	for i in range(1, SHARE.size()):
		if at < SHARE[i].x:
			return clampf(remap(at, SHARE[i - 1].x, SHARE[i].x, SHARE[i - 1].y, SHARE[i].y), SHARE[0].y, 1.0)
	return 1.0

# Share of tonight's guests still here (those on their way out do not count), 1 while there is no crowd.
func guests_left() -> float:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if Settings.practice or crowd == null or crowd.field == null or not crowd.has_method("staying"):
		return 1.0
	var n: int = crowd.staying()
	_most = maxi(_most, n)
	return float(n) / _most if _most > 0 else 1.0

# What fun gains count: 1 in a full house .. EMPTY_GAIN in an empty one.
func fullness() -> float:
	return lerpf(EMPTY_GAIN, 1.0, guests_left())

# One-off fun that is no event of its own. Returns what it gave.
func give_fun(minutes: float, what: String) -> float:
	var v := in_fun(minutes)
	add("fun", v)
	happened.emit(what, v)
	return v

# A guest got their drink; fast = how many fast serves in a row came right before this one; share: the duo shift gives less.
func bar_serve(fast: int, share := 1.0) -> float:
	return give_fun(minf(BAR_FIRST + BAR_STEP * maxi(fast, 0), BAR_MAX) * share, "bar")

# Playing without winning (rage cage): call every tick, returns the fun it gave. No note over the meter.
func play_fun(dt: float) -> float:
	var v := in_fun(CAGE_FUN) * game_share() / 60.0 * dt
	_move("fun", v)
	return v

# Is the player stuck in something long (a fight, a table game, the toilet, one of the two shifts)?
# Co-op: only while every one of them is.
func long_scene() -> bool:
	if Net.count() > 1:
		return Net.players().all(func(p: Node) -> bool: return Net.as_player(p, _in_long))
	return _in_long()

func _in_long() -> bool:
	var jobs := _jobs()
	if jobs == null:
		return false
	if jobs.busy and jobs.current != null and str(jobs.current.id) in LONG:
		return true
	var door: Node = jobs.get_node_or_null("door_shift_job")
	if door != null and jobs.locked and bool(door.get("running")):
		return true
	var bar: Node = jobs.get_node_or_null("bar_shift_job")
	return bar != null and bar.has_method("working") and bar.working()

# The mandatory bar shift is open and nobody is behind the bar.
func _shift_missed() -> bool:
	var bar: Node = _jobs().get_node_or_null("bar_shift_job") if _jobs() != null else null
	return bar != null and bar.missed()

# What open job `id` counts right now, in normal tasks (0: it drains no fun).
func load_of(id: String) -> float:
	var jobs := _jobs()
	if jobs == null or not TASKS.has(id) or TASKS[id][0] != "fun" or _on_it(jobs, id) or (id in ["bar_shift", "duo_bar"] and _shift_missed()):
		return 0.0
	return float(TASKS[id][1]) * lerpf(AGE.x, AGE.y, heat(id)) * float(DRAIN_K[Settings.difficulty]) * hardness() * (HELPED if jobs.claimed.has(id) else 1.0)

# THE formula. music / dead / tasks in normal open tasks (dead <= 0: rooms with a dead receiver), rate = fun per second
# without the leaks, slow = long scene, aura = the factor, full = fullness().
func fun_rate() -> Dictionary:
	var jobs := _jobs()
	var snd := get_node_or_null("sound")
	var music := 0.0
	var dead := 0.0
	if snd != null:
		for key: String in snd.SETS:
			var m: float = snd.music(key)
			if m < 0.0:
				dead += m
			else:
				music += m
		if _shift_missed():   # as much as one dead receiver: its half of the music gone and against you
			var v := 0.0
			for key: String in snd.SETS:
				v += float(snd.volume[key]) / snd.SETS.size()
			dead -= power(v)
	var tasks := 0.0
	if jobs != null:
		for id: String in jobs.active:
			tasks += load_of(id)
	var d := music + dead - tasks
	var k := team_factor()
	var slow := long_scene()
	var full := fullness()
	var rate := SCALE * (RISE * d * k * full if d > 0.0 else d / k * (SLOWED if slow else 1.0))
	return {"music": music, "dead": dead, "tasks": tasks, "rate": rate, "slow": slow, "aura": k, "full": full}

# How fast the night goes on, 1 = normal: tasks, their age, fun, danger and the clock (tick() here and in jobs.gd; modules with
# timers of their own multiply by it). slow_time("duo_bar", 0.4) until slow_time("duo_bar", 1.0); the slowest counts.
var time_k := 1.0
var _slow := {}

func slow_time(why: String, k: float) -> void:
	if k >= 1.0:
		_slow.erase(why)
	else:
		_slow[why] = k
	time_k = 1.0
	for v: float in _slow.values():
		time_k = minf(time_k, v)

# The clock of the party: time, sobering up, aura fading, volume and fun. Runs from _process(), and from jobs.gd while a full-screen game has switched the
# world off. Volume and fun stand still in the tutorial and in the scenes of STILL.
func tick(dt: float) -> void:
	if stage == "ending" or over or survived:
		return
	if Net.client():
		return
	dt *= time_k
	stats["time"] += dt
	_night_clock()
	for p: Node in (Net.players() if Net.running else [null]):
		Net.as_player(p, func() -> void:
			_move("drunk", -SOBER * (AFTER_SOBER if Settings.act == 3 else 1.0) * dt)
			aura = move_toward(aura, 0.0, AURA_FADE * dt))
	if Settings.practice or (stage in STILL and not easy):
		return
	var snd := get_node_or_null("sound")
	if snd != null:
		snd.grow(dt)
	_move("fun", fun_rate().rate * dt)
	if _hit.has("fun") and not stage in STILL:
		_party_over()

# The fun is gone: a running game is closed, _process() brings the ending.
func _party_over() -> void:
	over = true
	var jobs := _jobs()
	for p: Node in (Net.players() if Net.running else [null]):
		Net.as_player(p, func() -> void:
			if jobs != null and jobs.busy and jobs.current != null:
				jobs.current.end.call_deferred(false))

func night() -> float:
	return NIGHT[mini(Settings.difficulty, 1)]

func _night_clock() -> void:
	if Settings.practice or Settings.difficulty == 2:
		return
	var t: float = stats["time"]
	if t >= night():
		stats["time"] = night()
		survived = true
	elif t >= night() - LAST_CALL and not _call_told and _say("One more minute. Hold on.", 4.0):
		_call_told = true

# A line of the HUD; false while there is none to be seen.
func _say(text: String, secs: float) -> bool:
	var jobs := _jobs()
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	if hud == null or not hud.can_process():
		return false
	Net.flash(null, text, secs)
	return true

# The player finished job `id` themself: the fresher its ticket, the more aura. Never a loss.
func _quick_work(id: String) -> void:
	if not TASKS.has(id) or (id == "bar_shift" and float(_jobs().done_age) < 1.0):   # a shift of one's own accord was no task
		return
	var h := clampf(float(_jobs().done_age) / (float(TASKS[id][2]) * patience()), 0.0, 1.0)
	var size: float = TASKS[id][1] if TASKS[id][0] != "danger" else 1.0
	var got := SPEED_AURA * size * (1.0 - h)
	if got >= 0.5:
		gain_aura(got)

func gain_aura(amount: float) -> void:
	aura = minf(aura + amount, 100.0)
	if Net.pass_on("aura_up", [amount], Net.who()):
		aura_up.emit(amount)

func lose_aura(amount: float) -> void:
	aura = maxf(aura - amount, -100.0)
	if Net.pass_on("aura_down", [amount], Net.who()):
		aura_down.emit(amount)

# 0..1, for looks and shades of forgiveness; has_aura() is the threshold for the rest.
func aura_k() -> float:
	return maxf(aura, 0.0) / 100.0

# 0 .. 1 at -100 aura: nerves, less time to answer, touchier people.
func deficit() -> float:
	return maxf(-aura, 0.0) / 100.0

func kid_k() -> float:
	return minf(1.0 + KID * kids, KID_MAX)

func has_aura() -> bool:
	return aura >= AURA_FROM

# Factor for every deadline (nagging jobs, guests waiting at the shot table, neighbours at the door): 1 .. AURA_WAIT.
func patience() -> float:
	var a := aura
	if Net.count() > 1:   # everybody's guests: the average
		a = 0.0
		for id: int in _team():
			a += Net.state_of(id).aura / _team().size()
	return lerpf(1.0, AURA_WAIT, clampf((a - AURA_FROM) / (100.0 - AURA_FROM), 0.0, 1.0)) if a >= AURA_FROM else 1.0

# May random event `id` come up now?
func may_happen(id: String) -> bool:
	return id != "puke" or fun >= PUKE_FROM

# Is staying drunk part of the game, and from which level on is it enough? (HUD) 0 = no.
func drunk_needed() -> float:
	return PRO_DRUNK * Net.count() if Settings.difficulty == 2 else 0.0

# What counts for it: co-op = everybody's together.
func team_drunk() -> float:
	if Net.client():
		return net_team[1]
	var v := 0.0
	for id: int in _team():
		v += Net.state_of(id).drunk
	return v

func _tied(jobs: Node) -> bool:
	return (Net.players() if Net.running else [null]).any(func(p: Node) -> bool: return Net.as_player(p, func() -> bool: return jobs.busy or jobs.locked))

func _stay_drunk(jobs: Node, dt: float) -> void:
	if Settings.difficulty != 2:
		return
	var tied := _tied(jobs)
	var enough := team_drunk() >= drunk_needed()
	_pro_on = _pro_on or enough or (stats["time"] > PRO_FREE and not tied)
	if not _pro_on or enough:
		sober_left = -1.0
		return
	var before := PRO_T if sober_left < 0.0 else sober_left
	sober_left = before - dt
	if tied:   # nobody loses in the middle of a game or the shot shift: the last seconds wait until it is over
		sober_left = maxf(sober_left, minf(before, PRO_HOLD))
	if sober_left <= 0.0:
		sober_left = 0.0
		lost_by = "sober"
		get_node("ending").show_ending("WACK")

# How much the house is up for a fight, 0 (nobody would) .. 1. THE place that decides about fights: whoever wants to start
# one asks fight_wanted() and lets the guest grumble and walk off otherwise.
func fight_mood() -> float:
	return clampf((danger - FIGHT_FROM) / (100.0 - FIGHT_FROM), 0.0, 1.0)

# Is the peace after the last fight over?
# Nobody starts one while the police are on their way or here, or the neighbours stand at the door.
func fight_ready() -> bool:
	var jobs := _jobs()
	if raided or _anywhere("police") or (jobs != null and jobs.active.has("calm") and jobs.modules["calm"].at_door()):
		return false
	return stats["time"] - _fight_at >= lerpf(FIGHT_PAUSE.x, FIGHT_PAUSE.y, danger / 100.0)

func _anywhere(who: String) -> bool:
	return everybody == who or _team().any(func(id: int) -> bool: return Net.state_of(id).stage == who)

# Dice: does it come to a fight now? eager = how badly this guest wants one (1 normal, 2 = furious); aggressive = their
# meter: nobody below 5 picks a fight with somebody who has aura.
func fight_wanted(eager := 1.0, aggressive := 0) -> bool:
	if has_aura() and aggressive < 5:
		return false
	return fight_ready() and randf() < fight_mood() * eager * (1.0 + LOW_TALK * deficit())

func add(meter: String, amount: float) -> void:
	_move(meter, amount)
	if Net.pass_on("changed", [meter, amount], null if meter in ["fun", "danger"] else Net.who()):
		changed.emit(meter, amount)

func set_meter(meter: String, v: float) -> void:
	if meter == "stress" and v < 100.0:
		calm_down()
	add(meter, v - float(get(meter)))

# The breakdown is over, the head is empty.
func calm_down() -> void:
	stress = 0.0
	if meltdown:
		meltdown = false
		if Net.pass_on("broke_down", [false], Net.who()):
			broke_down.emit(false)

func _move(meter: String, amount: float) -> void:
	if over or survived:
		return
	if (meter == "stress" and meltdown) or (meter == "danger" and raided):
		return
	if meter == "drunk" and amount > 0.0 and Settings.difficulty == 2:
		var full := clampf(PRO_SLOW.x - drunk, 0.0, amount)
		amount = full + (amount - full) * PRO_SLOW.y
	var top := DRUNK_MAX if meter == "drunk" else 100.0
	var was: float = get(meter)
	var v := clampf(was + amount, 0.0, top)
	set(meter, v)
	if meter == "stress" and v > was and not Settings.practice:
		aura = maxf(aura - (v - was) * STRESS_AURA, -100.0)   # quietly, no aura_down
	if meter == "drunk" and team_drunk() >= PRO_DRUNK * Net.count():
		sober_left = -1.0   # at once, also in the middle of a game or a talk
	if meter == "drunk" and amount > 0.0 and v >= DROWN and meltdown:
		calm_down()
	if meter == "stress" and v >= 100.0 and BREAKDOWN and not Settings.practice:
		meltdown = true
		if Net.pass_on("broke_down", [true], Net.who()):
			broke_down.emit(true)
	if meter == "danger":
		if v >= top and not Settings.practice and stage != "ending":
			raided = true
			limit.emit.call_deferred("danger")
		return
	if v <= 0.0 if meter == "fun" else v >= top:   # remembered: the slow drift would undo it before the check
		if meter == "drunk":
			Net.state().hit_drunk = true
		else:
			_hit[meter] = true

func take_stage(who: String, p: Node = null) -> bool:
	if p != null and p != Net.who():
		return Net.as_player(p, take_stage.bind(who))
	if stage != "" and stage != who:
		return false
	if who in GLOBAL and Net.running:   # ... nobody else may be in a scene either
		for id: int in _team():
			if not Net.state_of(id).stage in ["", who] and not Net.state_of(id).easy:
				return false
	if stage != who:
		easy = false
	stage = who
	if Net.client() and not who in GLOBAL:
		Net.ask_stage(who, true)
	return true

# Everybody's stage, whatever they are doing: running games are closed (the arrest, the end).
func seize(who: String) -> void:
	for p: Node in (Net.players() if Net.running else [null]):
		Net.as_player(p, func() -> void:
			var jobs := _jobs()
			if Net.running and jobs != null and jobs.busy and jobs.current != null:
				jobs.current.end.call_deferred(false)
			easy = false)
	everybody = who

# May the player use phone, pockets and the like? Whoever takes the stage and still has to walk over sets `easy` = true
# right after take_stage() and back to false once they stand there.
func hands_free(p: Node = null) -> bool:
	if p != null and p != Net.who():
		return Net.as_player(p, hands_free)
	return stage == "" or easy

# Free to be bothered, called over, given a task (co-op: which of them is).
func free_players() -> Array:
	var jobs := _jobs()
	return Net.players().filter(func(p: Node) -> bool: return Net.as_player(p, func() -> bool:
		return hands_free() and not (jobs != null and (jobs.busy or jobs.locked))))

func leave_stage(who: String, p: Node = null) -> void:
	if p != null and p != Net.who():
		Net.as_player(p, leave_stage.bind(who))
		return
	if everybody == who:
		everybody = ""
		easy = false
		if Net.state().stage == who:
			Net.state().stage = ""
	elif Net.state().stage == who:
		Net.state().stage = ""
		easy = false
		if Net.client():
			Net.ask_stage(who, false)

func _process(dt: float) -> void:
	if stage == "ending":
		return
	if Net.client() or (Net.running and not Net.going):   # shown as the host says (net_apply); nobody starts without the others
		return
	leak = 0.0
	tick(dt)
	if Settings.practice:
		return
	for p: Node in (Net.players() if Net.running else [null]):
		Net.as_player(p, func() -> void:
			if Net.state().hit_drunk and stage == "":   # does not wait for the end of a game
				Net.state().hit_drunk = false
				limit.emit("drunk"))
	dt *= time_k
	_guests(dt)   # also during overlays and shifts; after a full-screen game they catch up
	var jobs := _jobs()
	if jobs != null and (hands_free() or Net.running):
		_stay_drunk(jobs, dt)   # also during games and shifts
	if survived and _nobody_in_a_scene(jobs):
		lost_by = "survived"
		get_node("ending").show_ending("SURVIVED")
		return
	var here: Array = free_to_nag(jobs)
	if jobs == null or here.is_empty():
		return   # nothing nags while the player is tied up
	var weight := burden(jobs)
	for p: Node in here:
		Net.as_player(p, func() -> void: _move("stress", (LOAD_STRESS * weight - RELAX) * dt))
	var snd := get_node_or_null("sound")
	_move("danger", ((snd.nuisance() * LOUD * (1.0 + WINDOW * open_windows()) if snd != null else 0.0) - CALM - HUSH * (snd.silence() if snd != null else 0.0)) * dt)
	if not jobs.active.has("puke"):
		_puke_told = false
	for id: String in jobs.active:
		if TASKS.has(id) and TASKS[id][0] == "danger" and not _on_it(jobs, id):
			_move("danger", TASKS[id][1] * lerpf(DRAIN_FROM, 1.0, heat(id)) * DRAIN_K[Settings.difficulty] * hardness() * (HELPED if jobs.claimed.has(id) else 1.0) * kid_k() * dt)
		elif id == "puke" and heat(id) > HOT and not _puke_told and jobs.has_node("hud"):
			_puke_told = true
			Net.flash(null, "The puke is ruining the party", 4.0)
	_nuisances(jobs, dt)
	for m: String in ["fun"]:
		if _hit.has(m) and stage == "":
			_hit.erase(m)
			limit.emit(m)

# Those who are not tied up by a game or a scene ([null] = the player, alone).
func free_to_nag(jobs: Node) -> Array:
	return (Net.players() if Net.running else [null]).filter(func(p: Node) -> bool: return Net.as_player(p, func() -> bool:
		return not (jobs != null and jobs.busy) and hands_free()))

func _nobody_in_a_scene(jobs: Node) -> bool:
	return (Net.players() if Net.running else [null]).all(func(p: Node) -> bool: return Net.as_player(p, func() -> bool:
		return stage == "" and (jobs == null or not (jobs.busy or jobs.locked))))

# How long open job `id` has waited: 0 fresh .. 1 as bad as it gets. Colours its ticket, too (jobs/tickets.gd).
func heat(id: String) -> float:
	var jobs := _jobs()
	if jobs == null or not TASKS.has(id):
		return 0.0
	if id in ["bar_shift", "duo_bar"] and _shift_missed():
		return 1.0
	return clampf(jobs.age(id) / (float(TASKS[id][2]) * patience()), 0.0, 1.0)

# The two shifts take their time: nothing drains while the player is working them.
func _on_it(jobs: Node, id: String) -> bool:
	var m: Node = jobs.get_node_or_null({"door_shift": "door_shift_job", "bar_shift": "bar_shift_job", "duo_bar": "duo_bar_job"}.get(id, "-"))
	return m != null and bool(m.get("running" if id == "door_shift" else "_on"))

# Open jobs beyond the first; those a flatmate is on weigh less.
func burden(jobs: Node) -> float:
	var n := 0.0
	for id: String in jobs.active:
		n += HELPED if jobs.claimed.has(id) else 1.0
	return maxf(n - 1.0, 0.0)

# Smokers inside, an open kitchen, a waiting bar queue: fixed amounts, outside the formula.
func _nuisances(jobs: Node, dt: float) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	var smokers := 0
	if crowd != null and crowd.has_method("inside_smokers"):
		smokers += int(crowd.inside_smokers())
	for player: Node in get_tree().get_nodes_in_group("player"):
		if player.has_method("smoking_inside") and player.smoking_inside():
			smokers += 1
	leak += SMOKER * smokers
	var door := get_tree().get_first_node_in_group("kitchen_door")
	_open_t = _open_t + dt if door != null and door.unlocked else 0.0
	if _open_t > RAID_T:
		leak += RAID
		_raid_told = _raid_told or _say("The kitchen is open. They are eating everything.", 4.0)
	elif _open_t == 0.0:
		_raid_told = false
	var bar: Node = jobs.get_node_or_null("bar_shift_job")
	if bar != null and bar.has_method("queue_wait") and bar.queue_wait() > QUEUE_T:
		leak += QUEUE
		_move("stress", QUEUE_NERVES * dt)
	_move("fun", -leak * dt)

func open_windows() -> int:
	var n := 0
	for w: Node in get_tree().get_nodes_in_group("windows"):
		n += int(w.open)
	return n

# 0 calm .. 1 at 100 stress, in a straight line; being drunk soothes it.
func strain() -> float:
	return clampf(stress - drunk * SOOTHE, 0.0, 100.0) / 100.0

# Every timing game asks these two. Size of the green zone, 1 .. NERVES:
func focus() -> float:
	return lerpf(1.0, NERVES, strain())

# Seconds to answer a question: a bit more than asked for when calm, less and less in a straight line with the stress.
func answer_time(secs: float) -> float:
	return secs * lerpf(ANSWER_T.x, ANSWER_T.y, strain()) * lerpf(1.0, LOW_TIME, deficit())

# Seconds between the click and the hand doing it, 0 .. LAG.
func lag() -> float:
	return LAG * strain()

# Low fun: groups go home until only target_share() of tonight's guests is left. High fun: new ones arrive one by one.
func _guests(dt: float) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if Settings.practice or over or crowd == null or crowd.field == null or not crowd.has_method("leave_group"):
		return
	var left := guests_left()
	if fun > ARRIVE_ABOVE:
		_flow += dt / ARRIVE_EVERY
		if _flow >= 1.0:
			_flow -= 1.0
			crowd.arrive(1)
		return
	_group_t -= dt
	var too_many := roundi((left - target_share(fun)) * _most)
	if too_many < GROUP.x or _group_t > 0.0:
		return
	_group_t = randf_range(GROUP_EVERY.x, GROUP_EVERY.y) * (0.5 if too_many > 2 * GROUP.y else 1.0)
	if crowd.leave_group(randi_range(GROUP.x, mini(GROUP.y, too_many))) == 0:
		return
	if _left_told == 0 and _say("People are starting to leave", 4.0):
		_left_told = 1
	elif _left_told == 1 and left <= 0.5 and _say("Half the guests are gone", 4.0):
		_left_told = 2

# ---------- co-op ----------

# What the clients show (Net, five times a second). Per player things go separately.
func net_pack() -> Array:
	return [fun, danger, stats["time"], time_k, sober_left, raided, cops_here, over, survived, kids, everybody, leak, team_factor(), team_drunk()]

func net_apply(a: Array) -> void:
	fun = a[0]
	danger = a[1]
	stats["time"] = a[2]
	time_k = a[3]
	sober_left = a[4]
	raided = a[5]
	cops_here = a[6]
	over = a[7]
	survived = a[8]
	kids = a[9]
	everybody = a[10]
	leak = a[11]
	net_team = [a[12], a[13]]

var net_team := [1.0, 0.0]   # client: the host's team_factor(), team_drunk()
