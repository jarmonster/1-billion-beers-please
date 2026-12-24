# Guests who drag the player into a conversation (module of jobs.gd, no job entry of its own).
# Every WAIT seconds a hero nearby walks up (brain.approach_player), grabs the player's arm and talks (minigames/talk.gd).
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
# PRO: guests walk up more often. Practice house: nobody walks up by themselves and no peace is kept between fights.
extends Node

const Talk := preload("res://scripts/minigames/talk.gd")
const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Punchout := preload("res://scripts/minigames/punchout.gd")
const TalkStage := preload("res://scripts/party/talk_stage.gd")
const L := preload("res://scripts/house_layout.gd")
const WAIT := Vector2(28.0, 48.0)   # s between walk-ups (with walk and talk of about 14 s: one every 52 s)
const REQ_P := 0.85        # a friend with a request, when one may ask (about 45 % of all walk-ups)
const OTHERS := {"acquaintance": 0.36, "challenge": 0.27, "drunk": 0.15, "aggressive": 0.22}   # everybody else
const REQ_GAP := 40.0      # s after a request was settled before the next one
const FETCH_RATE := 0.35   # walk-ups come this much slower while a request is open
const POLITE_T := 15.0     # s a guest waits beside a busy player
const NEAR := 12.0
const APPROACH_T := 25.0
const FETCH_T := 90.0
const PRO_OFTEN := 1.3    # PRO: shorter wait, about a quarter more walk-ups (talk and walk time do not shrink)
const NAMES := {false: ["Big Tobi", "Kev", "Dustin", "Basti", "Olli", "Murat", "Henning"],
	true: ["Sandra", "Aylin", "Mira", "Chantal", "Jule", "Steffi", "Nadja"]}   # female -> names
const GAMES := {"beer_pong": "beer pong", "rage_cage": "rage cage"}

signal confront_done(hero: Node)   # talked down, fought or never got there

var random := false
var jobs: Node
var last := {}             # outcome of the last talk, for tests: {"kind", "result"}
var _t := 0.0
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

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()
	_t = _next_wait()

func _next_wait() -> float:
	return _rng.randf_range(WAIT.x, WAIT.y) / (PRO_OFTEN if Settings.difficulty == 2 else 1.0)

func _aggr(hero: Node) -> int:
	return int(_brain(hero).meters.aggressive)

# Would this guest be too impressed by the player to start something?
func _impressed(hero: Node, sure: bool) -> bool:
	return not sure and _party().has_aura() and _aggr(hero) < 5

# May it come to a fight with this guest now (no dice)?
func _fights(hero: Node, sure: bool) -> bool:
	return Settings.practice or (_party().fight_ready() and not _impressed(hero, sure))

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _player() -> Node3D:
	return Net.who()

func _brain(hero: Node) -> Node:
	return hero.get_node_or_null("Brain")

# May somebody grab the player right now?
func _player_free(confronting_ := false) -> bool:
	var p := _player()
	if p == null or jobs.busy or p.frozen or p.get("_sitting") == true or p.get("_mode") == "two" or p.get("noclip") == true:
		return false
	if p.get("leaning") != null:   # dragging somebody out: nobody interrupts that (they would be dropped)
		return false
	var door: Node = jobs.get_node_or_null("door_shift_job")
	if not confronting_ and ((jobs.modules.has("bar_shift") and jobs.modules.bar_shift._on) or (door != null and door.running)):
		return false
	var phone: Node = jobs.get_node_or_null("phone")
	return phone == null or phone.get("open") != true

# Nothing in the way of a talk right now? (brain.may_grab: no grabbing before that.)
func player_ready(confronting_ := false) -> bool:
	var inv: Node = jobs.get_node_or_null("inventory")
	return _player_free(confronting_) and (inv == null or inv.get("open") != true)

func _close_toys() -> void:
	for n: String in ["phone", "inventory"]:
		var mod: Node = jobs.get_node_or_null(n)
		if mod != null and mod.get("open") == true:
			mod.close()

# forced: somebody told to stand somewhere with nobody waiting for it (crowd.add_guest) will do as well.
func _suitable(hero: Node, forced := false) -> bool:
	if not is_instance_valid(hero) or not hero.visible:
		return false
	var b := _brain(hero)
	if b == null or b.get("is_flatmate") == true or b.get("talk_on") == true or hero.has_meta("door_guest") or hero.has_meta("kid"):
		return false
	var post: Dictionary = b.get("post")
	if not post.is_empty() and not (forced and not (post.cb as Callable).is_valid()):
		return false
	return not (b.task_name() in ["stagger", "pee", "leave"])   # (on their way home they never arrive)

# The nearest suitable guest, for force().
func _nearest() -> CharacterBody3D:
	var p := _player()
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
	if crowd == null or _player() == null or not crowd.ready_nav:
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
	var p := _player()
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
		if fighter == null or not _party().fight_wanted(1.0, _aggr(fighter)):
			want = "challenge"
	if want == "drunk" and drunk.is_empty():
		want = "challenge"
	if want == "challenge" and _tables().is_empty():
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
	var party := _party()
	if party == null or party.stage != "" or jobs.busy or _on:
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
	var p := _player()
	if h.global_position.distance_to(p.global_position) > 6.0:
		var crowd := get_tree().get_first_node_in_group("crowd")
		h.global_position = crowd.closest(p.global_position - p.global_basis.z * 2.0)

func _process(dt: float) -> void:
	var party := _party()
	if party == null:
		return
	_req_cd = maxf(_req_cd - dt, 0.0)
	if _on:
		var lost: bool = not jobs.busy and (not is_instance_valid(_hero) or party.stage != "talk")
		if _approach >= 0.0 and not jobs.busy:
			_approach -= dt
			lost = lost or _approach < 0.0
		lost = lost or (party.raided and party.easy and not jobs.busy)   # still on their way: the police come first
		if lost:
			_finish()
		return
	if _queued != null:
		if not is_instance_valid(_queued) or not _queued.visible or party.stage == "ending" or not _fights(_queued, _queued_sure):
			var gone := _queued
			_queued = null
			_done_confront(gone)
		elif party.stage == "" and _player_free(true):
			var next := _queued
			_queued = null
			_start_confront(next, _queued_sure)
			return
	if not _fetch.is_empty():
		_tick_fetch(dt)
	if Settings.practice or not jobs.events or jobs.busy or party.stage != "" or party.raided:
		return
	_t -= dt * (1.0 if _fetch.is_empty() else FETCH_RATE)
	if _t > 0.0:
		return
	_t = 5.0   # nobody suitable: look again soon
	if not _player_free():
		return
	var who := _walk_up()
	if who.is_empty():
		return
	_begin(who[0], who[1])
	_t = _next_wait()

func _begin(hero: CharacterBody3D, kind: String) -> void:
	if not _party().take_stage("talk"):
		return
	_hero = hero
	_on = true
	_last_id = hero.get_instance_id()
	_approach = APPROACH_T
	_party().easy = true   # until they stand there
	var cb := _arrived.bind(_serial, kind)
	var b := _brain(hero)
	if b.has_method("approach_player"):
		b.approach_player(cb)
	else:
		cb.call_deferred(true)

# The hero is angry: walks up, argues, fights. Queued (one at most) while the player or the stage is busy.
# sure: they want it anyway (repeated shoving, or the caller rolled already and set meta "confront_intro"), only the peace
# after the last fight holds them back. False: no fight (they grumble), hero gone, or somebody else is already waiting.
func confront(hero: Node, sure := false) -> bool:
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
	if not _on and party.stage == "" and _player_free(true):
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
	var p := _player()
	if p != null and hero.global_position.distance_to(p.global_position) < 9.0:
		_flash("\"%s\"" % Talk.cool_line("cool"), 3.0)

# Is this hero's confrontation still to come or running?
func confronting(hero: Node) -> bool:
	return is_instance_valid(hero) and (_queued == hero or _angry == hero)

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
		var p := _player()
		if p != null:
			p.frozen = false
	var party := _party()
	if party != null:
		party.leave_stage("talk")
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
		if not jobs.busy:
			left -= 0.2
	_close_toys()
	if not _player_free(confront_):
		_finish()
		return
	var hero := _hero
	var p := _player()
	if waited and _distance(hero, p) > 2.0 and _brain(hero).has_method("approach_player"):   # the player moved on
		_brain(hero).end_talk()
		_approach = APPROACH_T
		_brain(hero).approach_player(_arrived.bind(serial, kind))
		return
	_party().easy = false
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
		var found := _tables()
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
	var mg: Node = jobs.play("talk", c)
	if mg == null:
		_finish()
		return
	await mg.finished
	if serial != _serial:
		return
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
	_party().event(what)

func _acquaintance(r: Dictionary) -> void:
	for i in int(r.wrong):
		_event("talk_wrong")
	if r.get("quit", false):
		_event("talk_wrong")
	elif int(r.right) >= 3:
		_event("talk_good")
	elif int(r.right) == 2:
		_event("talk_okay")
	_react("laugh" if int(r.right) >= 2 or _party().has_aura() else "shrug")

# ---------- friend: a beer or a cigarette ----------

# The pockets, when they hold one that is still unopened.
func _pockets(want: String) -> Node:
	var inv: Node = jobs.get_node_or_null("inventory")
	return inv if inv != null and inv.has_method("count") and inv.count(want) > 0 else null

func _has_item(want: String) -> bool:
	if _pockets(want) != null:
		return true
	var p := _player()
	if want == "cig":
		return is_instance_valid(p.get("cig"))
	var h: Variant = p.get("held")
	return is_instance_valid(h) and h.get_meta("item", "") == "beer" and int(h.get_meta("sips", 1)) > 0

# Takes the item from the player (pockets or hand) and into the hero's hand.
func _give(hero: CharacterBody3D, want: String) -> void:
	var p := _player()
	var inv := _pockets(want)
	if inv != null:
		inv.use_up(want)
	elif want == "cig":
		p._drop_cig()
	else:
		var n: Node = p.take()
		if n != null:
			n.queue_free()
	_event("gift")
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
	if r.get("quit", false) or int(r.choice) != 0:
		_event("refuse")
		_react("shrug")
		return
	var hero := _hero
	if _has_item(want):
		_give(hero, want)
		await _wait(1.6)
		return
	var thing := "beer" if want == "beer" else "cigarette"
	var spot := Hotspot.make(hero, Vector3(0.75, 1.8, 0.75), Vector3(0, 0.9, 0), _hand_in, "Give the " + thing)
	_fetch = {"hero": hero, "want": want, "t": FETCH_T, "spot": spot, "warned": false}
	_flash("Bring them a %s (%d s)" % [thing, int(FETCH_T)])
	if serial == _serial:
		_finish()   # stage free while the player is fetching; the hero keeps waiting

func _flash(text: String, secs := 6.0) -> void:
	var hud: Node = jobs.get_node_or_null("hud")
	if hud != null and hud.has_method("flash"):
		hud.flash(text, secs)

func _hand_in() -> void:
	if _fetch.is_empty() or not is_instance_valid(_fetch.hero):
		return
	var want: String = _fetch.want
	if not _has_item(want):
		_flash("You have no %s on you" % ("beer" if want == "beer" else "cigarette"))
		return
	var hero: CharacterBody3D = _fetch.hero
	if is_instance_valid(_fetch.spot):
		_fetch.spot.queue_free()
	_fetch = {}
	_req_cd = REQ_GAP
	await _give(hero, want)
	if is_instance_valid(hero) and hero != _hero and _brain(hero).has_method("end_talk"):
		_brain(hero).end_talk()

func _tick_fetch(dt: float) -> void:
	var party := _party()
	if not is_instance_valid(_fetch.hero) or not _fetch.hero.visible or party.stage == "ending":
		_drop_fetch()
		return
	if jobs.busy or party.stage != "":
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
	if r.get("quit", false) or int(r.choice) != 0 or not is_instance_valid(g):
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
	var mg: Node = jobs.play(game, {"game": g, "challenged": true})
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
		_react("laugh")
		return
	var sure := _angry != null and _sure
	if brawl == "" and not _fights(_hero, sure):   # still peace after the last one, or they let a cool one off: leave it
		_event("talk_wrong")
		_react("laugh" if _impressed(_hero, sure) and _rng.randf() < 0.5 else "shrug")
		return
	_event("talk_angry")
	_react("threaten")
	var p := _player()
	p.frozen = true
	_froze = true
	await _wait(1.4)
	if serial != _serial or not is_instance_valid(_hero):
		return
	TalkStage.release(_stage)
	p.frozen = false
	_froze = false
	var style: String = brawl if brawl != "" else Punchout.style_for(_brain(_hero).meters, _party().fight_mood(), _rng)
	var mg: Node = jobs.play("punchout", {"npc": _hero, "style": style})
	if mg != null:
		await mg.finished

func _female(hero: Node) -> bool:
	return bool(hero.template.get("female", false))

# Every guest keeps the name they once introduced themselves with (door guests: the one on their card).
func _name_of(hero: Node) -> String:
	if not hero.has_meta("guest_name"):
		var list: Array = NAMES[_female(hero)]
		hero.set_meta("guest_name", list[_rng.randi() % list.size()])
	return str(hero.get_meta("guest_name"))
