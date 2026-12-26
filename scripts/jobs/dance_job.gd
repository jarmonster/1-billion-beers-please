# Job "dance" (co-op): two players on the DJ room's dance floor. The first click waits there, the second starts it for both.
# The design (minigames/dance_a.gd lanes / dance_c.gd wall) is drawn each time the task comes up. Each computer judges its
# own keys and sends them here (net_hit); the host pairs them and books the aura. Everybody who only watches is shown the
# two by a "stage" node, which the mirror builds on every client (net_make / net_update).
# Quick lobby (Settings.quick): spots and sign are always there, without a job (no ticket), and no aura is lost.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const L = preload("res://scripts/house_layout.gd")
const Dance = preload("res://scripts/minigames/dance.gd")
const NET := ["net_hit"]
const DESIGNS := ["a", "c"]
const LEAD := 1500.0         # ms from the second click to beat 0
const AWAY := 2.2            # m: whoever waits and goes this far has walked away
const TIMEOUT := 32.0        # s: a dance that hangs (a lost connection) is dropped
const JOINT_AURA := 0.7      # for both, per move both hit
const MISS_AURA := 1.0       # for the one who missed, per move
const Sign = preload("res://scripts/jobs/dance_sign.gd")

var random := true
var jobs: Node
var _sign: Node3D = null      # the two glowing places on the floor, with the click boxes
var _spots: Array[Area3D] = []
var _stage: Node3D = null
var _design := "a"
var _phase := ""             # "" nobody there, "wait", "dance"
var _who: Array = []         # the player waiting / the two dancing
var _at := Vector3.ZERO      # where the waiting one stood
var _games: Array = []
var _run := 0
var _t := 0.0
var _dirs := {}              # beat -> move
var _got := {}               # beat -> [quality of the first, of the second], -1 open
var _hits: Array = []        # [dancer, beat, quality, move], as they came
var _joint := 0
var _missed := 0
var _own := [0, 0]
var _cleared := false        # crowd.keep_clear is ours

func setup(j: Node) -> void:
	jobs = j
	jobs.register("dance", self)

func _floor() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if is_instance_valid(n) and n.get_meta("type", "") == "dance_floor":
			return n
	return null

func can_start(_id: String) -> bool:
	return Net.running and Net.count() >= 2 and _floor() != null

func start(id: String) -> void:
	_design = DESIGNS.pick_random()
	var f := _floor()
	_drop_spot()
	_sign = Sign.net_make({})
	get_tree().current_scene.add_child(_sign)
	_sign.global_position = f.global_position
	Net.mirror.add(_sign, Sign.PATH, {})
	for at: Vector3 in Sign.PLACES:   # as high as a person: nobody has to aim at the floor
		_spots.append(Hotspot.make(_sign, Vector3(1.1, 2.2, 1.1), at + Vector3(0, 1.1, 0), _click))
	_spots.append(Hotspot.make(_sign, Vector3(4.0, 0.3, 2.6), Vector3(0, 0.15, 0), _click))
	for s: Area3D in _spots:
		s.set_meta("glow", _sign)
	_tell_sign("")
	jobs.set_step(id, "DJ room: two of you %s a glowing spot" % Settings.pad("click", "tap"), f.global_position)

func _drop_spot() -> void:
	if is_instance_valid(_sign):
		_sign.queue_free()
	_sign = null
	_spots.clear()

# What the sign and the click boxes say.
func _tell_sign(phase: String) -> void:
	if not is_instance_valid(_sign):
		return
	var first: Node = _who[0] if phase == "wait" and not _who.is_empty() else null
	var data := {"phase": phase, "id": Net.id_of(first) if first != null else -1, "name": Net.name_of(first) if first != null else ""}
	for s: Area3D in _spots:
		s.hint = "Dance duet (1 of 2 is here)" if first != null else "Start the dance duet"
	Net.mirror.update(_sign, data)
	Sign.net_update(_sign, data)

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _free(p: Node) -> bool:
	var party := _party()
	return not p.hands_full() and bool(Net.as_player(p, func() -> bool:
		return party.hands_free() and not (jobs.busy or jobs.locked)))

func _click() -> void:
	var p := Net.who()
	if _phase == "dance" or (_phase == "wait" and p == _who[0]):
		return
	if not _free(p):
		Net.flash(p, "Not now - your hands are busy")
	elif _phase == "wait":
		_begin(p)
	else:
		_phase = "wait"
		_who = [p]
		_at = (p as Node3D).global_position
		_hits = []
		_show("wait")
		Net.flash(p, "You are in! Your partner has to come here, too", 4.0)
		for q: Node in Net.players():
			if q != p:
				Net.flash(q, "%s waits on the dance floor (DJ room)" % Net.name_of(p), 5.0)

# ---------- the dance ----------

func _begin(second: Node) -> void:
	_who = [_who[0], second]
	_phase = "dance"
	_run += 1
	_t = 0.0
	_got = {}
	_hits = []
	_joint = 0
	_missed = 0
	_own = [0, 0]
	_games = []
	var game := "dance_" + _design
	var start_at := Time.get_ticks_msec() + int(LEAD)
	var chart: Control = load("res://scripts/minigames/%s.gd" % game).new()
	var s := randi()
	chart._make_chart(s)
	_dirs = {}
	for c: Dictionary in chart.cues:
		_dirs[c.beat] = c.dir
	var stands: Array = chart._stands()
	chart.free()
	_party().slow_time("dance", 0.0 if Net.count() <= 2 else 0.4)
	var at := _floor().global_position
	_clear_floor(at)
	for i in 2:
		var p: Node3D = _who[i]
		var to: Vector3 = at + (stands[i] as Vector3) + Vector3(0, 0.02, 0)
		if p.has_method("teleport"):
			p.teleport(to, float(stands[2]) + PI)   # the player looks along -z, the rig along +z
		else:
			p.global_position = to
			p.rotation.y = float(stands[2]) + PI
			p.velocity = Vector3.ZERO
	_show("dance")
	for i in 2:
		var p: Node = _who[i]
		var g: Node = jobs.play(game, {"design": _design, "seed": s, "net": true, "side": i, "me": p, "mate": _who[1 - i],
			"mate_name": Net.name_of(_who[1 - i]),
			"start_at": start_at, "start_ms": start_at}, p)   # start_ms: Net turns start_at into the friend's clock
		if g == null:
			_stop("The dance did not start")
			return
		_games.append(g)
		g.finished.connect(_over.bind(_run, i))

# A game ended while the host still waits for hits: given up, blacked out, arrested or gone. No penalty for anybody.
func _over(_ok: bool, run: int, i: int) -> void:
	if run == _run and _phase == "dance":
		_stop("%s had to stop dancing" % Net.name_of(_who[i]) if is_instance_valid(_who[i]) else "Your partner is gone")

func net_hit(b: int, quality: float) -> void:
	var i := _who.find(Net.who())
	if _phase != "dance" or i < 0 or not _dirs.has(b):
		return
	var got: Array = _got.get_or_add(b, [-1.0, -1.0])
	if got[i] >= 0.0:
		return
	got[i] = clampf(quality, 0.0, 1.0)
	_hits.append([i, b, got[i], _dirs[b]])
	if got[1 - i] >= 0.0:
		if got[0] > 0.0 and got[1] > 0.0:
			_joint += 1
		else:
			_missed += 1
			for k in 2:
				_own[k] += int(got[k] <= 0.0)
		if _missed >= Dance.MISSES or b == Dance.STEPS[-1]:
			_finish()
			return
	_show("dance")

func _finish() -> void:
	var won := _missed < Dance.MISSES
	var party := _party()
	_phase = ""
	_show("over", won)
	_release()
	for i in 2:
		var aura := _joint * JOINT_AURA - int(_own[i]) * MISS_AURA
		Net.as_player(_who[i], func() -> void:
			if aura > 0.0:
				party.gain_aura(aura)
			elif aura < 0.0 and not Settings.quick:
				party.lose_aura(-aura))
	if won and not Settings.quick:
		_drop_spot()
		Net.as_player(_who[0], jobs.complete.bind("dance", true))
		return
	if Settings.quick:   # there for the next one at once
		_design = DESIGNS.pick_random()
		_tell_sign("")
	if not won:   # the ticket stays
		for p: Node in _who:
			Net.flash(p, "Out of step - try again", 3.0)

# Waiting or dancing is off, nothing is booked.
func _stop(why := "") -> void:
	if _phase == "":
		return
	_phase = ""
	_show("")
	_release()
	for g: Variant in _games:
		if is_instance_valid(g):
			g.end.call_deferred(false)
	_games = []
	for p: Variant in _who:
		if why != "" and is_instance_valid(p):
			Net.flash(p, why, 2.5)
	_who = []

# ---------- guests off the floor ----------

func _clear_floor(at: Vector3) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null or not crowd.has_method("keep_clear") or _party().everybody != "" or bool(crowd.get("_kept")):
		return
	var a: Vector3 = at + Dance.CLEAR.position
	var b: Vector3 = at + Dance.CLEAR.end
	crowd.keep_clear([PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, a.z), Vector2(b.x, b.z), Vector2(a.x, b.z)])], L.level_at(at.y + 0.1))
	_cleared = true
	if crowd.has_method("clear_now"):   # at once: the camera cuts there now
		crowd.clear_now()

func _release() -> void:
	_party().slow_time("dance", 1.0)
	if not _cleared:
		return
	_cleared = false
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null and _party().everybody == "":   # (the police have it now)
		crowd.keep_clear([])

# ---------- host ----------

func _process(dt: float) -> void:
	if jobs.active.has("dance") and Net.count() < 2:
		_stop()
		_drop_spot()
		jobs.by_helper = true   # nobody's fault: no growl
		jobs.complete("dance", false)
		jobs.by_helper = false
	elif not jobs.active.has("dance") and not Settings.quick and (_phase != "" or _sign != null):
		_stop()
		_drop_spot()
	if Settings.quick and Net.going and _sign == null and _floor() != null:
		start("dance")   # without a job: set_step() does nothing
	if _phase == "":
		return
	var party := _party()
	var here := Net.players()
	for p: Variant in _who:
		if not is_instance_valid(p) or not p in here:
			_stop("Your partner is gone")
			return
	if _phase == "wait":
		var p: Node3D = _who[0]
		if p.global_position.distance_to(_at) > AWAY or not _free(p):
			_stop()
		return
	_t += dt
	if _t > TIMEOUT or party.everybody != "" or party.stage == "ending" or _who.any(func(p: Node) -> bool: return Net.state(p).stage == "blackout"):
		_stop("The dance is over")

# ---------- what the others see ----------

func _show(phase: String, won := false) -> void:
	_tell_sign(phase)
	var data := {"run": _run, "who": _who.duplicate(), "phase": phase, "design": _design, "hits": _hits.duplicate(true), "won": won}
	if _stage == null or not is_instance_valid(_stage):
		_stage = Node3D.new()
		add_child(_stage)
		Net.mirror.add(_stage, "res://scripts/jobs/dance_job.gd")
	Net.mirror.update(_stage, data)
	net_update(_stage, data)

static func net_make(_data: Dictionary) -> Node3D:
	return Node3D.new()

# On every computer. A dancer's own game gets the partner's hits; everybody else sees the two friends' bodies move.
static func net_update(node: Node3D, data: Dictionary) -> void:
	if not data.has("who"):
		return
	var who: Array = data.who
	var run := "%d %s" % [data.run, "wait" if data.phase == "wait" else "dance"]
	var seen: int = node.get_meta("seen", 0) if node.get_meta("run", "") == run else 0
	var hits: Array = data.hits
	node.set_meta("run", run)
	node.set_meta("seen", maxi(seen, hits.size()))
	var mine := who.find(Net.local())
	var shown: Array = []   # bodies this function moves
	if mine < 0:
		for p: Variant in who:
			var body: Variant = p.get("body") if p != null and is_instance_valid(p) else null
			shown.append(body)
	for body: Variant in node.get_meta("ready", []):
		if is_instance_valid(body) and not body in shown:
			body.dance_ready(false)
	node.set_meta("ready", shown if data.phase in ["wait", "dance"] else [])
	if mine >= 0:
		var game: Variant = Net.state(Net.local()).current   # (jobs.current is that of whoever is being served)
		if is_instance_valid(game) and game.has_method("mate_hit") and str(game.id).begins_with("dance_") and data.phase in ["dance", "over"]:
			for h: Array in hits.slice(seen):
				if h[0] != mine:
					game.mate_hit(h[1], h[2])
		return
	if data.phase in ["wait", "dance"]:
		for body: Variant in shown:
			if body != null:
				body.dance_ready(true)
	for h: Array in hits.slice(seen):
		var body: Variant = shown[h[0]] if h[0] < shown.size() else null
		if body == null:
			continue
		var dir: String = h[3]
		if data.design == "c" and dir in ["left", "right"]:   # as dance.gd faces_camera
			dir = "right" if dir == "left" else "left"
		if h[2] > 0.0:
			body.dance_step(dir, true)
		else:
			body.dance_miss()
	if data.phase == "over":
		for body: Variant in shown:
			if body != null:
				body.call("dance_finish" if data.won else "dance_miss")
	if data.phase in ["over", ""]:
		for body: Variant in shown:
			if body != null:
				body.dance_ready(false)
