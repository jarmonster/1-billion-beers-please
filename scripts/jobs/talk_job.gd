# Guests who drag the player into a conversation (module of jobs.gd, no job entry of its own).
# Every 1:45 to 2:10 at the most often (start to start, WAIT; bad aura stretches it to 3:00 and more) a hero nearby walks up (brain.approach_player), grabs the player's arm and talks (minigames/talk.gd).
# The kind comes from their personality meters; a hot-headed one only picks a quarrel when party.fight_wanted(), else
# they are after a game or a chat. The party stage "talk" is held until everything that follows
# (table game, fight) is over; a friend's beer is fetched with the stage free. force(kind) is the F6 test hook.
# Each walk-up is rolled once (_walk_up): mostly a friend (any calm guest) who wants a beer or a cigarette, else
# four-choice questions, a challenge, a drunk's long pointless question that changes nothing, or a hothead. One request
# at a time, REQ_GAP s between two; while one is open others still walk up, only more rarely.
# Somebody who arrives while the player is busy (phone, pockets, key scene, both arms full) waits up to POLITE_T s.
# confront(hero) (bar: unserved, door: turned away, smoking, shoved): if the house is up for a fight the hero walks up
# angry; one or two answers, then the fight. Otherwise they grumble and that is it.
# A cool player (party.has_aura) is only picked on by the most aggressive guests and by whoever was shoved over and over.
# PRO: guests walk up more often (the low end of WAIT, never under 1:45). Practice house: nobody walks up by themselves and no peace is kept between fights.
# Co-op (host): every friend's talks are a child of this module (same script, _who = that friend), so two players can talk
# at once; walk-ups go to a random free player whose own WAIT is over. A garden fight is shown on every computer (Show below): the others see the
# fighter box the challenger, and whoever comes into the back yard joins in (duo.gd beat_up), which always wins it.
# Test: `-- --fight[=style]` starts a garden fight of the host's player, `--fight-friend` one of the first friend.
extends Node

const Talk := preload("res://scripts/minigames/talk.gd")
const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Punchout := preload("res://scripts/minigames/punchout.gd")
const TalkStage := preload("res://scripts/party/talk_stage.gd")
const L := preload("res://scripts/house_layout.gd")
const Duo := preload("res://scripts/character/duo.gd")
const Character := preload("res://scripts/character/character.gd")
const Templates := preload("res://scripts/character/templates.gd")
const RING_DIR := Vector3(0, 0, 1)   # punchout.gd: from the fighter to the challenger
const JOIN_T := 4.0       # s until who was in the yard already joins in
const FIGHT_AURA := 25.0
const WAIT := Vector2(105.0, 130.0)   # s from one walk-up of a player to their next, at good or neutral aura
const BAD_WAIT := 180.0    # ... WAIT.x at the worst aura (the whole wait is stretched alike)
const PRO_WAIT := 112.0    # PRO: the top of WAIT
const ROUND := Vector2(28.0, 48.0)   # s until the night's first walk-up; co-op: between two walk-ups anywhere in the house
const REQ_P := 0.85        # a friend with a request, when one may ask (about 45 % of all walk-ups)
const OTHERS := {"acquaintance": 0.36, "challenge": 0.27, "drunk": 0.15, "aggressive": 0.22}   # everybody else
const REQ_GAP := 40.0      # s after a request was settled before the next one
const FETCH_RATE := 0.35   # walk-ups come this much slower while a request is open
const POLITE_T := 15.0     # s a guest waits beside a busy player
const NEAR := 12.0
const APPROACH_T := 25.0
const FETCH_T := 90.0
const PRO_OFTEN := 1.3    # PRO: shorter ROUND
const NAMES := {false: ["Big Tobi", "Kev", "Dustin", "Basti", "Olli", "Murat", "Henning"],
	true: ["Sandra", "Aylin", "Mira", "Chantal", "Jule", "Steffi", "Nadja"]}   # female -> names
const GAMES := {"beer_pong": "beer pong", "rage_cage": "rage cage"}

signal confront_done(hero: Node)   # talked down, fought or never got there

var random := false
var jobs: Node
var last := {}             # outcome of the last talk, for tests: {"kind", "result"}
var _t := 0.0             # this player's clock to their next walk-up
var _round := 0.0         # co-op (boss): the house's clock
var _req_cd := 0.0
var _rng := RandomNumberGenerator.new()
var _hero: CharacterBody3D = null   # the guest of the running talk
var _on := false           # a talk is running (approach .. end)
var _still := false        # we froze the hero's mind (table game)
var _serial := 0           # bumped when a talk ends; stale coroutines compare and drop out
var _approach := -1.0      # s left to reach the player (< 0: arrived / idle)
var _froze := false
var _stage: Node = null     # talk_stage.gd: the player stands, the guest in view
var _last_id := 0
var _queued: Node = null   # one confrontation waiting for a free stage
var _angry: Node = null    # hero of the running confrontation
var _sure := false         # ... who wants it whatever the player's standing (shoved over and over)
var _queued_sure := false
var _fetch := {}           # pending request: {"hero", "want", "t", "spot", "warned", "set"}

var brawl := ""   # tutorial: a hothead swings whatever is said, in this style (punchout.gd STYLES)

var _boss: Node = null     # a friend's child: the module
var _who: Node = null      # ... and whose talks these are
var _mates := {}           # peer id -> that child
var _show: Node3D = null   # the garden fight as everybody sees it
var _mg: Node = null       # its punch-out
var _pulled: Array = []    # the friends who joined in (players)
var _early: Array = []     # who was in the yard when it began
var _fight_t := 0.0
var _debug_fight := ""     # command line: the style
var _debug_friend := false

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()
	_t = _next_round()
	_round = _t
	if _boss != null:
		return
	Net.friend_left.connect(_friend_left)
	for a: String in OS.get_cmdline_user_args():
		if a == "--fight" or a.begins_with("--fight=") or a.begins_with("--fight-friend"):
			_debug_fight = a.get_slice("=", 1) if "=" in a else "tank"
			_debug_friend = a.begins_with("--fight-friend")
			_fight_t = 0.0

# ---------- whose talk ----------

func _me() -> Node3D:
	if _who != null and is_instance_valid(_who):
		return _who
	return Net.local() if Net.running else Net.who()

func _is_friend() -> bool:
	return _who != null and not Net.is_local(_who)

func _as(f: Callable) -> Variant:
	return Net.as_player(_me(), f)

func _stage_now() -> String:
	return _as(func() -> String: return _party().stage)

func _busy() -> bool:
	return _as(func() -> bool: return jobs.busy)

func _set_easy(on: bool) -> void:
	_as(func() -> void: _party().easy = on)

func _is_easy() -> bool:
	return _as(func() -> bool: return _party().easy)

func _has_aura() -> bool:
	return _as(func() -> bool: return _party().has_aura())

func _sessions() -> Array:
	return [self] + _mates.values()

# The talks of player p.
func _session(p: Node) -> Node:
	return self if _boss != null or not Net.running or p == null or Net.is_local(p) else _mates.get(Net.id_of(p), self)

func _sync_mates() -> void:
	for p: Node in Net.players():
		var id := Net.id_of(p)
		if Net.is_local(p) or _mates.has(id):
			continue
		var s: Node = get_script().new()
		s.name = "Talk%d" % id
		s._boss = self
		s._who = p
		add_child(s)
		s.setup(jobs)
		s.confront_done.connect(func(h: Node) -> void: confront_done.emit(h))
		_mates[id] = s

# Gone: whatever they were in the middle of is put back.
func _friend_left(id: int, _n: String) -> void:
	var s: Node = _mates.get(id)
	_mates.erase(id)
	if s != null:
		if s._on:
			s._finish()
		s._drop_fetch()
		if s._queued != null:
			s._done_confront(s._queued)
		s.queue_free()

func _next_wait() -> float:
	return _rng.randf_range(WAIT.x, PRO_WAIT if Settings.difficulty == 2 else WAIT.y)

func _next_round() -> float:
	return _rng.randf_range(ROUND.x, ROUND.y) / (PRO_OFTEN if Settings.difficulty == 2 else 1.0)

# The player's own clock, slower with a stinky aura (theirs, as it is now) and while their request is open.
func _tick_gap(dt: float) -> void:
	var deficit: float = _as(func() -> float: return _party().deficit())
	_t -= dt * (1.0 if _fetch.is_empty() else FETCH_RATE) * WAIT.x / lerpf(WAIT.x, BAD_WAIT, deficit)

func _aggr(hero: Node) -> int:
	return int(_brain(hero).meters.aggressive)

# Would this guest be too impressed by the player to start something?
func _impressed(hero: Node, sure: bool) -> bool:
	return not sure and _has_aura() and _aggr(hero) < 5

# May it come to a fight with this guest now (no dice)?
func _fights(hero: Node, sure: bool) -> bool:
	return Settings.practice or (_party().fight_ready() and not _impressed(hero, sure))

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _brain(hero: Node) -> Node:
	return hero.get_node_or_null("Brain")

# May somebody grab the player right now?
func _player_free(confronting_ := false) -> bool:
	var p := _me()
	if p == null or _busy() or p.frozen or p.get("_sitting") == true or p.get("_mode") == "two" or p.get("noclip") == true:
		return false
	if p.get("leaning") != null:   # dragging somebody out: nobody interrupts that (they would be dropped)
		return false
	var door: Node = jobs.get_node_or_null("door_shift_job")
	var at_table: bool = not confronting_ and door != null and not door._lane_of(p).is_empty()   # at the shot table themself
	if _is_friend():   # their phone and pockets are on their computer; behind a counter they are pinned
		return not (at_table or p.get("pinned") == true or p.get("_phone") == true) and _stage_now() in ["", "talk"]
	if at_table or (not confronting_ and jobs.modules.has("bar_shift") and jobs.modules.bar_shift._on):
		return false
	var phone: Node = jobs.get_node_or_null("phone")
	return phone == null or phone.get("open") != true

# Nothing in the way of a talk right now? (brain.may_grab: no grabbing before that.)
func player_ready(confronting_ := false) -> bool:
	var inv: Node = jobs.get_node_or_null("inventory")
	var s := _session(Net.who())
	if s != self:
		return s.player_ready(confronting_)
	return _player_free(confronting_) and (_is_friend() or inv == null or inv.get("open") != true)

func _close_toys() -> void:
	if _is_friend():
		return
	for n: String in ["phone", "inventory"]:
		var mod: Node = jobs.get_node_or_null(n)
		if mod != null and mod.get("open") == true:
			mod.close()

# forced: somebody told to stand somewhere with nobody waiting for it (crowd.add_guest) will do as well.
func _suitable(hero: Node, forced := false) -> bool:
	if not is_instance_valid(hero) or not hero.visible:
		return false
	var b := _brain(hero)
	if b == null or hero.has_meta("brawling") or b.get("is_flatmate") == true or b.get("talk_on") == true or hero.has_meta("door_guest") or hero.has_meta("kid"):
		return false
	var post: Dictionary = b.get("post")
	if not post.is_empty() and not (forced and not (post.cb as Callable).is_valid()):
		return false
	return not (b.task_name() in ["stagger", "pee", "leave"])   # (on their way home they never arrive)

# The nearest suitable guest, for force().
func _nearest() -> CharacterBody3D:
	var p := _me()
	var best: CharacterBody3D = null
	var best_d := INF
	for h: CharacterBody3D in _guests(true):
		var d := _distance(h, p)
		if d < best_d:
			best = h
			best_d = d
	return best

func _guests(forced := false) -> Array:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null or _me() == null or not crowd.ready_nav:
		return []
	return crowd.guests.filter(func(h: CharacterBody3D) -> bool:
		return _suitable(h, forced) and (forced or h.get_instance_id() != _last_id) \
			and not (crowd.has_method("is_gone") and crowd.is_gone(h)))

# Metres to the player, another floor counting as far.
func _distance(h: Node3D, p: Node3D) -> float:
	var same := L.level_at(h.global_position.y + 0.3) == L.level_at(p.global_position.y + 0.3)
	return h.global_position.distance_to(p.global_position) + (0.0 if same else 100.0)

# Who walks up and what for: [hero, kind], or [] when nobody close by will do.
func _walk_up() -> Array:
	var p := _me()
	var calm: Array = []
	var drunk: Array = []
	var hot: Array = []
	for h: CharacterBody3D in _guests():
		if _distance(h, p) > NEAR:
			continue
		if _aggr(h) >= 4:
			hot.append(h)
			continue
		calm.append(h)
		if int(_brain(h).meters.alcoholic) >= 4:
			drunk.append(h)
	var want := "friend"
	if not _fetch.is_empty() or _req_cd > 0.0 or _rng.randf() >= REQ_P:
		var k := _rng.randf()
		for o: String in OTHERS:
			want = o
			k -= float(OTHERS[o])
			if k <= 0.0:
				break
	var fighter: CharacterBody3D = null
	if want == "aggressive":
		fighter = _weighted(hot)
		if fighter == null or not _as(func() -> bool: return _party().fight_wanted(1.0, _aggr(fighter))):
			want = "challenge"
	if want == "drunk" and drunk.is_empty():
		want = "challenge"
	if want == "challenge" and (_is_friend() or _tables().is_empty()):
		want = "acquaintance" if drunk.is_empty() else "drunk"
	var hero: CharacterBody3D = fighter if want == "aggressive" else _weighted(drunk if want == "drunk" else calm)
	if hero == null:
		return []
	if want == "challenge":
		want = "drunk" if drunk.has(hero) else "acquaintance_game"
	elif want == "drunk":
		want = "ramble"
	return [hero, want]

# The chatty ones come more often.
func _weighted(pool: Array) -> CharacterBody3D:
	var total := 0.0
	for h: CharacterBody3D in pool:
		total += float(_brain(h).meters.chatty)
	var k := _rng.randf() * total
	for h: CharacterBody3D in pool:
		k -= float(_brain(h).meters.chatty)
		if k <= 0.0:
			return h
	return null

func force(kind: String) -> bool:
	var s := _session(Net.who())
	if s != self:
		return s.force(kind)
	var party := _party()
	if party == null or _stage_now() != "" or _busy() or _on:
		return false
	_drop_fetch()
	var h := _nearest()
	if h == null:
		return false
	_bring_close(h)
	_begin(h, kind)
	return true

# Test hook and tutorial: don't wait for a walk across the house.
func _bring_close(h: Node3D) -> void:
	var p := _me()
	if h.global_position.distance_to(p.global_position) > 6.0:
		var crowd := get_tree().get_first_node_in_group("crowd")
		h.global_position = crowd.closest(p.global_position - p.global_basis.z * 2.0)

func _process(dt: float) -> void:
	var party := _party()
	if party == null:
		return
	if _boss == null and Net.running:
		if not Net.going:
			return
		_sync_mates()
		_walks(dt)
	if _debug_fight != "":
		_debug_start(dt)
	if _show != null:
		_tick_fight(dt)
	_req_cd = maxf(_req_cd - dt, 0.0)
	if _on or Net.running:   # start to start: the talk counts too (co-op: all the time)
		_tick_gap(dt)
	if _on:
		var lost: bool = not _busy() and (not is_instance_valid(_hero) or _stage_now() != "talk")
		if _approach >= 0.0 and not _busy():
			_approach -= dt
			lost = lost or _approach < 0.0
		lost = lost or (party.raided and _is_easy() and not _busy())   # still on their way: the police come first
		if lost:
			_finish()
		return
	if _queued != null:
		if not is_instance_valid(_queued) or not _queued.visible or party.stage == "ending" or not _fights(_queued, _queued_sure):
			var gone := _queued
			_queued = null
			_done_confront(gone)
		elif _stage_now() == "" and _player_free(true):
			var next := _queued
			_queued = null
			_start_confront(next, _queued_sure)
			return
	if not _fetch.is_empty():
		_tick_fetch(dt)
	if Net.running or Settings.practice or not jobs.events or jobs.busy or party.stage != "" or party.raided:
		return
	_tick_gap(dt)
	if _t > 0.0:
		return
	_t = 5.0   # nobody suitable: look again soon
	if not _player_free():
		return
	_walk_in()

func _walk_in() -> void:
	var who := _walk_up()
	if who.is_empty():
		return
	_begin(who[0], who[1])
	_t = _next_wait()

# Co-op: one clock for the house, a tenth faster per friend, each walk-up to somebody who is free and due (own clock).
func _walks(dt: float) -> void:
	var party := _party()
	if Settings.practice or not jobs.events or party.raided:
		return
	var open := _sessions().any(func(s: Node) -> bool: return not s._fetch.is_empty())
	_round -= dt * (FETCH_RATE if open else 1.0) * (1.0 + jobs.PER_PLAYER * (Net.count() - 1))
	if _round > 0.0:
		return
	_round = 5.0
	var free := _sessions().filter(func(s: Node) -> bool: return s._t <= 0.0 and not s._on and s._stage_now() == "" and s._player_free())
	if not free.is_empty():
		var s: Node = free[_rng.randi() % free.size()]
		s._walk_in()
		if s._on:
			_round = _next_round()

func _begin(hero: CharacterBody3D, kind: String) -> void:
	if not _party().take_stage("talk", _me()):
		return
	_hero = hero
	_on = true
	_last_id = hero.get_instance_id()
	_approach = APPROACH_T
	_set_easy(true)   # until they stand there
	var cb := _arrived.bind(_serial, kind)
	var b := _brain(hero)
	if b.has_method("approach_player"):
		_as(b.approach_player.bind(cb))
	else:
		cb.call_deferred(true)

# The hero is angry: walks up, argues, fights. Queued (one at most) while the player or the stage is busy.
# sure: they want it anyway (repeated shoving, or the caller rolled already and set meta "confront_intro"), only the peace
# after the last fight holds them back. False: no fight (they grumble), hero gone, or somebody else is already waiting.
func confront(hero: Node, sure := false) -> bool:
	if _boss == null and Net.running:
		if confronting(hero):
			return true
		var s := _session(Net.who())
		if s != self:
			return s.confront(hero, sure)
	var party := _party()
	if party == null or party.stage == "ending" or not is_instance_valid(hero) or _brain(hero) == null or not hero.visible:
		return false
	if confronting(hero):
		return true
	var wanted: bool = _fights(hero, sure) if sure or hero.has_meta("confront_intro") else party.fight_wanted(1.5, _aggr(hero))
	if not wanted:
		hero.remove_meta("confront_intro")
		if _impressed(hero, sure):
			_let_it_go(hero)
		elif hero.has_method("threaten"):
			if _rng.randf() < 0.5:
				hero.threaten()
			else:
				hero.shrug()
		return false
	if _fetch.get("hero") == hero:
		_drop_fetch()
	if not _on and _stage_now() == "" and _player_free(true):
		_start_confront(hero, sure)
		return _angry == hero
	if _queued != null:
		hero.remove_meta("confront_intro")
		return false
	_queued = hero
	_queued_sure = sure
	return true

# Not worth it with somebody like that: they laugh it off, shrug or grumble.
func _let_it_go(hero: Node3D) -> void:
	var how: String = ["laugh", "shrug", "shrug"][_rng.randi() % 3]
	if hero.has_method(how):
		hero.call(how)
	var p := _me()
	if p != null and hero.global_position.distance_to(p.global_position) < 9.0:
		_flash("\"%s\"" % Talk.cool_line("cool"), 3.0)

# Is this hero's confrontation still to come or running?
func confronting(hero: Node) -> bool:
	return is_instance_valid(hero) and (_queued == hero or _angry == hero \
		or _mates.values().any(func(s: Node) -> bool: return s.confronting(hero)))

func _start_confront(hero: Node, sure := false) -> void:
	if _brain(hero).has_method("hold_still"):
		_brain(hero).hold_still(false)
	if Settings.practice:
		_bring_close(hero)
	_angry = hero
	_sure = sure
	_begin(hero, "confront")
	if not _on:
		_angry = null
		_done_confront(hero)

# The one way out of a talk: everything the talk changed is put back.
func _finish() -> void:
	_serial += 1
	_approach = -1.0
	_end_fight()
	TalkStage.release(_stage)
	if is_instance_valid(_hero):
		_hero.visible = true
		var b := _brain(_hero)
		if b != null:
			if _still and b.has_method("hold_still"):
				b.hold_still(false)
			if _fetch.get("hero") != _hero and b.has_method("end_talk"):
				b.end_talk()
	var angry := _angry
	_angry = null
	_hero = null
	_on = false
	_still = false
	if _froze:
		_froze = false
		var p := _me()
		if p != null:
			p.frozen = false
	var party := _party()
	if party != null:
		party.leave_stage("talk", _me())
	if angry != null:
		_done_confront(angry)

# Untyped: the hero may be gone already.
func _done_confront(hero: Variant) -> void:
	if is_instance_valid(hero):
		hero.remove_meta("confront_intro")
	confront_done.emit(hero)

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs, false).timeout

func _arrived(ok: bool, serial: int, kind: String) -> void:
	if serial != _serial:
		return
	_approach = -1.0
	if not ok or not is_instance_valid(_hero):
		_finish()
		return
	var confront_ := kind == "confront"
	var waited := false
	var left := POLITE_T
	while not player_ready(confront_) and left > 0.0:   # they wait beside the player (easy stays: phone and pockets work)
		waited = true
		await _wait(0.2)
		if serial != _serial:
			return
		if not is_instance_valid(_hero):
			_finish()
			return
		if not _busy():
			left -= 0.2
	_close_toys()
	if not _player_free(confront_):
		_finish()
		return
	var hero := _hero
	var p := _me()
	if waited and _distance(hero, p) > 2.0 and _brain(hero).has_method("approach_player"):   # the player moved on
		_brain(hero).end_talk()
		_approach = APPROACH_T
		_as(_brain(hero).approach_player.bind(_arrived.bind(serial, kind)))
		return
	_set_easy(false)
	_stage = TalkStage.stage(p, hero)
	p.tug(hero.global_position)   # held: only the shake
	p.frozen = true
	_froze = true
	await _wait(0.7)
	if serial != _serial:
		return
	var game := ""
	var table_game: Node = null
	if kind in ["drunk", "acquaintance_game"]:
		var found := [] if _is_friend() else _tables()
		if found.is_empty():
			kind = "friend" if kind == "drunk" else "acquaintance"   # no table to play at
		else:
			var pick: Array = found[_rng.randi() % found.size()]
			game = pick[0]
			table_game = pick[1]
	var c := Talk.pick_set("aggressive" if kind == "confront" else kind)
	c["npc"] = hero
	c["name"] = "???" if kind.begins_with("acquaintance") else (("Some girl" if _female(hero) else "Some guy") if kind == "aggressive" else _name_of(hero))
	if kind == "confront":
		c.rounds = (c.rounds as Array).slice(0, _rng.randi_range(1, 2))
		c.intro = str(hero.get_meta("confront_intro", "Oi. You. We're not done."))
		c.name = _name_of(hero)
	elif kind == "aggressive" and brawl != "":
		c.rounds = (c.rounds as Array).slice(0, 1)
	c["cool"] = _impressed(hero, kind == "confront" and _sure)   # talk.gd: milder answers to a wrong one
	if game != "":
		if game == "rage_cage":   # nobody wins there: no "I beat you"
			c.ask.line = c.ask.get("rage", c.ask.line)
		c.ask.line = str(c.ask.line).replace("{game}", GAMES[game])
	var mg: Node = jobs.play("talk", c, p)
	if mg == null:
		_finish()
		return
	if _is_friend():   # their game is on their computer: the mouth moves here too
		hero.set_talking(true)
	await mg.finished
	if serial != _serial:
		return
	if _is_friend() and is_instance_valid(hero):
		hero.set_talking(false)
	var r: Dictionary = mg.result
	last = {"kind": kind, "result": r}
	_froze = false   # jobs.play unfroze the player
	if not is_instance_valid(_hero):
		_finish()
		return
	match kind:
		"acquaintance":
			_acquaintance(r)
		"friend":
			await _friend(r, str(c.get("want", "beer")), serial)
		"drunk", "acquaintance_game":
			await _drunk(r, game, table_game)
		"ramble":   # no meters, no verdict: they just drift off
			_react("laugh" if _rng.randf() < 0.5 else "shrug")
		"aggressive":
			await _aggressive(r, serial)
		"confront":
			await _aggressive(r, serial)
	if serial == _serial:
		_finish()

func _react(anim: String) -> void:
	if is_instance_valid(_hero) and _hero.has_method(anim):
		_hero.call(anim)

func _event(what: String) -> void:
	_party().event(what, _me())

func _acquaintance(r: Dictionary) -> void:
	for i in int(r.wrong):
		_event("talk_wrong")
	if r.get("quit", false):
		_event("talk_wrong")
	elif int(r.right) >= 3:
		_event("talk_good")
	elif int(r.right) == 2:
		_event("talk_okay")
	_react("laugh" if int(r.right) >= 2 or _has_aura() else "shrug")

# ---------- friend: a beer or a cigarette ----------

# The pockets, when they hold one that is still unopened.
func _pockets(want: String) -> Node:
	if not Net.is_local(Net.who()):   # (a friend's pockets are on their computer)
		return null
	var inv: Node = jobs.get_node_or_null("inventory")
	return inv if inv != null and inv.has_method("count") and inv.count(want) > 0 else null

func _has_item(want: String, p: Node3D) -> bool:
	if Net.as_player(p, _pockets.bind(want)) != null:
		return true
	if want == "cig":
		return is_instance_valid(p.get("cig"))
	var h: Variant = p.get("held")
	return is_instance_valid(h) and h.get_meta("item", "") == "beer" and int(h.get_meta("sips", 1)) > 0

# Takes the item from the player (pockets or hand) and into the hero's hand.
func _give(hero: CharacterBody3D, want: String, p: Node3D) -> void:
	var inv: Node = Net.as_player(p, _pockets.bind(want))
	if inv != null:
		inv.use_up(want)
	elif want == "cig":
		p._drop_cig()
	else:
		var n: Node = p.take()
		if n != null:
			n.queue_free()
	_party().event("gift", p)
	if hero.has_method("hand_over"):
		hero.hand_over()
	await _wait(0.8)
	if not is_instance_valid(hero):
		return
	if want == "cig":
		hero.grab("cigarette")
		await _wait(12.0)
		if is_instance_valid(hero) and is_instance_valid(hero.held) and _brain(hero).get("beer_sips") == -1:
			hero.held.queue_free()
			hero.held = null
	elif hero.held == null and not hero.busy():
		hero.grab("beer")
		_brain(hero).set("beer_sips", 6)   # the brain sips and disposes of it

func _friend(r: Dictionary, want: String, serial: int) -> void:
	TalkStage.release(_stage)   # they may have to walk for it
	_req_cd = REQ_GAP   # settled at once, unless it stays open (_fetch)
	if r.get("quit", false) or int(r.get("choice", 1)) != 0:
		_event("refuse")
		_react("shrug")
		return
	var hero := _hero
	if _has_item(want, _me()):
		_give(hero, want, _me())
		await _wait(1.6)
		return
	var thing := "beer" if want == "beer" else "cigarette"
	var spot := Hotspot.make(hero, Vector3(0.75, 1.8, 0.75), Vector3(0, 0.9, 0), _hand_in, "Give the " + thing)
	_fetch = {"hero": hero, "want": want, "t": FETCH_T, "spot": spot, "warned": false}
	_flash("Bring them a %s (%d s)" % [thing, int(FETCH_T)])
	if serial == _serial:
		_finish()   # stage free while the player is fetching; the hero keeps waiting

func _flash(text: String, secs := 6.0) -> void:
	Net.flash(_me(), text, secs)

func _hand_in() -> void:
	if _fetch.is_empty() or not is_instance_valid(_fetch.hero):
		return
	var want: String = _fetch.want
	var p: Node3D = Net.who()   # anybody may bring it
	if not _has_item(want, p):
		Net.flash(p, "You have no %s on you" % ("beer" if want == "beer" else "cigarette"), 6.0)
		return
	var hero: CharacterBody3D = _fetch.hero
	if is_instance_valid(_fetch.spot):
		_fetch.spot.queue_free()
	_fetch = {}
	_req_cd = REQ_GAP
	await _give(hero, want, p)
	if is_instance_valid(hero) and hero != _hero and _brain(hero).has_method("end_talk"):
		_brain(hero).end_talk()

func _tick_fetch(dt: float) -> void:
	var party := _party()
	if not is_instance_valid(_fetch.hero) or not _fetch.hero.visible or party.stage == "ending":
		_drop_fetch()
		return
	if _busy() or _stage_now() != "":
		return
	_fetch.t -= dt
	if _fetch.t <= 30.0 and not _fetch.warned:
		_fetch.warned = true
		_flash("Still waiting for that %s (30 s)" % ("beer" if _fetch.want == "beer" else "cigarette"))
	if _fetch.t <= 0.0:
		_event("too_late")
		_flash("Too late. They gave up waiting.")
		var hero: Node = _fetch.hero
		_drop_fetch()
		if hero.has_method("shrug"):
			hero.shrug()

# Ends a pending request: hotspot gone, hero free to go.
func _drop_fetch() -> void:
	if _fetch.is_empty():
		return
	if is_instance_valid(_fetch.spot):
		_fetch.spot.queue_free()
	if is_instance_valid(_fetch.hero):
		var b := _brain(_fetch.hero)
		if b != null and b.has_method("end_talk"):
			b.end_talk()
	_fetch = {}
	_req_cd = REQ_GAP

# ---------- drunk or acquaintance: a challenge ----------

# [[job id, TableGame], ...] of the tables that are running.
func _tables() -> Array:
	var out := []
	for id: String in GAMES:
		var mod: Node = jobs.get_node_or_null(id + "_job")
		if mod == null:
			continue
		for g: Variant in mod._games.values():
			if is_instance_valid(g):
				out.append([id, g])
				break
	return out

func _drunk(r: Dictionary, game: String, g: Node) -> void:
	TalkStage.release(_stage)
	if r.get("quit", false) or int(r.get("choice", 1)) != 0 or not is_instance_valid(g):
		_event("refuse")
		_react("shrug")
		return
	_event("challenge")
	var hero := _hero
	var b := _brain(hero)
	if g.has_method("challenger") and hero.get("template") is Dictionary:
		g.challenger(hero.template)
	if b.has_method("hold_still"):
		b.hold_still(true)
		_still = true
	hero.visible = false
	var mg: Node = jobs.play(game, {"game": g, "challenged": true}, _me())
	var won := false
	if mg != null:
		won = await mg.finished
	if is_instance_valid(g) and g.has_method("challenger"):
		g.challenger({})
	if won:
		if not jobs.active.has(game):
			jobs.start(game)
		jobs.complete(game, true)

# ---------- aggressive: fight in the garden ----------

func _aggressive(r: Dictionary, serial: int) -> void:
	if brawl == "" and not r.get("quit", false) and int(r.wrong) == 0:
		_event("talk_good")
		load("res://scripts/acts/trophies.gd").note("calm", _me())
		_react("laugh")
		return
	var sure := _angry != null and _sure
	if brawl == "" and not _fights(_hero, sure):   # still peace after the last one, or they let a cool one off: leave it
		_event("talk_wrong")
		_react("laugh" if _impressed(_hero, sure) and _rng.randf() < 0.5 else "shrug")
		return
	if _yard_taken():   # one fight at a time in the garden
		_react("threaten")
		return
	_event("talk_angry")
	_react("threaten")
	var p := _me()
	p.frozen = true
	_froze = true
	await _wait(1.4)
	if serial != _serial or not is_instance_valid(_hero):
		return
	TalkStage.release(_stage)
	p.frozen = false
	_froze = false
	var style: String = brawl if brawl != "" else Punchout.style_for(_brain(_hero).meters, _party().fight_mood(), _rng)
	await _fight(style, serial)

func _fight(style: String, serial: int) -> void:
	var hero := _hero
	var mg: Node = jobs.play("punchout", {"npc": hero, "style": style}, _me())
	if mg == null:
		return
	if not Net.running:
		await mg.finished
		return
	_mg = mg
	_pulled = []
	_early = _in_yard().map(func(p: Node) -> int: return Net.id_of(p))
	_fight_t = 0.0
	hero.visible = false   # the others see a copy of them (Show), the fighter their own (punchout.gd)
	_brain(hero).hold_still(true)
	_show = Show.new()
	var look: Dictionary = hero.template.duplicate()
	for k: Variant in look.keys():
		if str(k).begins_with("_"):
			look.erase(k)
	_show.d = {"p": Net.id_of(_me()), "look": look}
	get_tree().current_scene.add_child(_show)
	Net.mirror.add(_show, "res://scripts/jobs/talk_job.gd", _show.d)
	var won: bool = await mg.finished
	_mg = null
	if serial != _serial or _show == null:
		return
	if _pulled.is_empty():
		_end_fight()
		if won:
			_throw_out(hero)
		return
	await _beating(serial)

# ---------- the garden fight, co-op ----------

func _yard_taken() -> bool:
	var root: Node = _boss if _boss != null else self
	return root._sessions().any(func(s: Node) -> bool: return s._show != null)

# Players in the back yard with nothing else on their hands, the fighter left out.
func _in_yard() -> Array:
	return Net.players().filter(func(p: Node3D) -> bool:
		var at := p.global_position
		return p != _me() and at.z < L.N - 0.2 and at.y < 1.5 and at.x > L.X0 - 7.5 and at.x < L.W + 0.5 \
			and Net.as_player(p, func() -> bool: return _party().stage == "" and not jobs.busy and not jobs.locked))

func _tick_fight(dt: float) -> void:
	if _mg == null or not is_instance_valid(_mg) or not _pulled.is_empty() or _mg.decided():
		return
	_fight_t += dt
	var there := _in_yard()
	var ids: Array = there.map(func(p: Node) -> int: return Net.id_of(p))
	_early = _early.filter(func(id: int) -> bool: return id in ids)
	if there.is_empty() or (_fight_t < JOIN_T and ids.all(func(id: int) -> bool: return id in _early)):
		return
	_pulled = there.slice(0, 3)
	_mg.end(true)   # won: the fighter is rewarded by their punch-out

func _beating(serial: int) -> void:
	var hero := _hero
	hero.visible = false
	_brain(hero).hold_still(true)
	_pulled = _pulled.filter(func(p: Variant) -> bool: return is_instance_valid(p))
	var ids := [Net.id_of(_me())]
	var spots: Array = [Punchout.RING]
	for p: Node3D in _pulled:
		ids.append(Net.id_of(p))
		spots.append(Vector3(p.global_position.x, Punchout.RING.y, p.global_position.z))
		var party := _party()
		party.take_stage("talk", p)
		Net.as_player(p, func() -> void:
			party.gain_aura(FIGHT_AURA)
			party.add("stress", -5.0))
	_show.d["ids"] = ids
	_show.d["spots"] = spots
	Net.mirror.update(_show, _show.d)
	await _show.done
	if serial != _serial:
		return
	_end_fight()
	_throw_out(hero)

func _throw_out(hero: CharacterBody3D) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if is_instance_valid(hero) and crowd != null:
		crowd.kick_out(hero)

# Takes the shown fight down and gives everybody back (also when it is cut short).
func _end_fight() -> void:
	if _show == null:
		return
	_show.queue_free()
	_show = null
	_mg = null
	for p: Variant in _pulled:
		if is_instance_valid(p):
			_party().leave_stage("talk", p)
	_pulled = []
	if is_instance_valid(_hero):
		_hero.global_position = Punchout.RING + RING_DIR + Vector3(0, 0.05, 0)
		_hero.visible = true
		_brain(_hero).hold_still(false)

# The co-op copies (net/mirror.gd).
static func net_make(data: Dictionary) -> Node3D:
	var s := Show.new()
	s.d = data
	return s

static func net_update(n: Node3D, data: Dictionary) -> void:
	n.d = data

# ---------- test hook ----------

func _debug_start(dt: float) -> void:
	_fight_t += dt
	if _fight_t < 3.0 or _guests(true).is_empty() and not _debug_friend:
		return
	var s: Node = self
	if _debug_friend:
		if _mates.is_empty():
			return
		s = _mates.values()[0]
	if s.force_fight(_debug_fight):
		_debug_fight = ""

# Straight into the garden with the nearest guest, no talk before it.
func force_fight(style := "tank") -> bool:
	var h := _nearest()
	if h == null or _on or _stage_now() != "" or _busy() or not _party().take_stage("talk", _me()):
		return false
	_drop_fetch()
	_hero = h
	_on = true
	_last_id = h.get_instance_id()
	var serial := _serial
	var run := func() -> void:
		await _fight(style, serial)
		if serial == _serial:
			_finish()
	run.call()
	return true

# The fight as every computer shows it. d: {"p": the fighter's id, "look": the challenger's}, then for the beating
# "ids" (fighter first) and "spots". Built by the host and, through the mirror, by the clients: the same everywhere.
class Show extends Node3D:
	signal done
	const UP_AT := 0.8      # s after the beating they get up ...
	const GONE_AT := 2.3    # ... and the show is over
	var d := {}
	var foe: Character
	var _scene: Node = null
	var _cam: Camera3D = null
	var _avatar: Character = null   # my own body, for a fight I am in
	var _player: Node3D = null
	var _bodies: Array = []
	var _after := -1.0
	var _wait := 0.5
	var _side := 0

	func _ready() -> void:
		var at := Punchout.RING + Vector3(0, 0.02, 0)
		foe = _make(d.look, at + RING_DIR * 0.75, at)
		foe.box_stance(true)
		foe.visible = int(d.p) != Net.me()
		var b := _body(int(d.p)) if foe.visible else null
		if b != null:
			b.box_stance(true)
			_bodies = [b]

	func _make(look: Dictionary, at: Vector3, to: Vector3) -> Character:
		var c := Character.new()
		c.setup(look)
		c.set_meta("net_local", true)
		c.collision_layer = 0
		add_child(c)
		c.global_position = at
		c.face(to)
		return c

	# Somebody else's body; null for my own (first person) or who is gone.
	func _body(id: int) -> Character:
		var p := Net.player(id)
		return p.get("body") if p != null and id != Net.me() else null

	func _process(dt: float) -> void:
		if _scene == null and _after < 0.0:
			if d.has("ids"):
				_beat()
			else:
				_spar(dt)
		elif _cam != null and is_instance_valid(_scene):
			_cam.global_transform = _scene.cam
		if _after >= 0.0:
			var was := _after
			_after += dt
			if was < UP_AT and _after >= UP_AT:
				foe.get_up()
			if was < GONE_AT and _after >= GONE_AT:
				done.emit()

	# Looks only: they trade blows until the punch-out is over.
	func _spar(dt: float) -> void:
		if not foe.visible or _bodies.is_empty() or not is_instance_valid(_bodies[0]):
			return
		_wait -= dt
		if _wait > 0.0:
			return
		var mine: Character = _bodies[0]
		if _side == 0:
			_side = 1 if randf() < 0.5 else -1
			var who: Character = foe if randf() < 0.5 else mine
			who.box("hook" if randf() < 0.5 else "jab", _side, 0.25, true)
			set_meta("hit", mine if who == foe else foe)
			_wait = 0.4
		else:
			var other: Character = get_meta("hit")
			if is_instance_valid(other):
				if randf() < 0.5:
					other.box_hit(_side, true)
				else:
					other.dodge(_side)
			_side = 0
			_wait = randf_range(0.5, 1.2)

	func _beat() -> void:
		var mates: Array = []
		var ids: Array = d.ids
		for i in ids.size():
			var c: Character = _body(int(ids[i]))
			if int(ids[i]) == Net.me():
				_player = Net.local()
				_avatar = _make(Templates.avatar().duplicate(true), d.spots[i], Punchout.RING + RING_DIR)
				c = _avatar
			if c != null:
				c.global_position = (d.spots[i] as Vector3) + Vector3(0, 0.02, 0)
				mates.append(c)
		_bodies = mates
		foe.visible = true
		var at := Punchout.RING + RING_DIR + Vector3(0, 0.02, 0)
		foe.global_position = at
		if not mates.is_empty():
			foe.face(mates[0].global_position)
		_scene = Duo.beat_up(self, foe, mates, at, RING_DIR)
		_scene.finished.connect(_beaten)
		if _player != null:
			var phone := get_tree().get_first_node_in_group("jobs").get_node_or_null("phone")
			if phone != null and phone.get("open") == true:
				phone.close()
			_player.frozen = true
			_player.visible = false
			_cam = Camera3D.new()
			_cam.fov = 55.0
			add_child(_cam)
			_cam.global_transform = _scene.cam
			_cam.current = true

	func _beaten() -> void:
		if _avatar != null and is_instance_valid(_player):
			_player.global_position = _avatar.global_position + Vector3(0, 0.05, 0)
			_player.rotation.y = _avatar.rotation.y + PI
		_give_back()
		_after = 0.0

	func _give_back() -> void:
		for c: Variant in _bodies:
			if is_instance_valid(c):
				c.box_stance(false)
		_bodies = []
		if _cam != null:
			_cam.queue_free()
			_cam = null
		if _avatar != null:
			_avatar.queue_free()
			_avatar = null
		if _player != null and is_instance_valid(_player):
			_player.visible = true
			_player.frozen = false
			_player.cam.current = true
		_player = null

	func _exit_tree() -> void:
		_give_back()

func _female(hero: Node) -> bool:
	return bool(hero.template.get("female", false))

# Every guest keeps the name they once introduced themselves with (door guests: the one on their card).
func _name_of(hero: Node) -> String:
	if not hero.has_meta("guest_name"):
		var list: Array = NAMES[_female(hero)]
		hero.set_meta("guest_name", list[_rng.randi() % list.size()])
	return str(hero.get_meta("guest_name"))
