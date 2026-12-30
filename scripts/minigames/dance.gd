# Dance duet: two people in the attic hit the same move on the same beat (4 direction keys). This file is the clock, the
# chart, the judging and the test set; dance_a.gd (lanes) and dance_c.gd (wall) are two looks of it.
# Played with jobs.play("dance_" + design, ctx), in the night by jobs/dance_job.gd. ctx, all optional:
#   seed        both computers get the same moves from it
#   me, mate    the two Characters, or the players (the local player gets a body of its own for the picture); without `mate`
#               a pretend partner dances along (`mate_skill`, share of beats it hits)
#   start_ms    beat 0 on the own clock (Time.get_ticks_msec); or start_in: ms from now (the two clocks are not the same)
#   net         co-op: my_hit goes to the job on the host, and a late partner is waited for, never counted as a miss
#   bot         0..1: plays by itself with this skill (also `-- --bot`)
#   side        0: I stand on the left of the picture, 1: on the right (the two computers need different ones)
#   mate_name
# Out: my_hit goes to the partner's computer and comes in there through mate_hit(). A beat counts when BOTH hit it (joint).
# The MISSES-th joint miss ends the dance. No meter is touched here: the host pairs the hits and books them.
# Guests have to stay out of CLEAR (from the middle of the dance floor): dancers and cameras are in there.
extends "res://scripts/minigames/minigame.gd"

signal my_hit(beat: int, quality: float)             # 0 miss, GOOD_Q, 1 perfect
signal joint(beat: int, both: bool, combo: int)

const Sfx = preload("res://scripts/sfx.gd")
const Dj = preload("res://scripts/props/dj.gd")
const PartyRoom = preload("res://scripts/interior/party_room.gd")
const BEAT := 0.5            # s; party_room.gd BPS
const LENGTH := 20.0
const PERFECT := 0.09        # s off the beat
const GOOD := 0.17
const GOOD_Q := 0.6
const PHONE_LATE := 0.05
const NEAR := 0.3            # an early press this close to a beat gets an answer
const MISSES := 8            # two who hit 85 % each get through: 23 moves about 7 times out of 10, the wall's 18 about 9
const WAIT := 1.0            # s the partner's hit may take to arrive
const OUTRO := 2.6
const CLEAR := AABB(Vector3(-4.0, -0.2, -4.6), Vector3(8.0, 3.0, 6.9))
# beats with a move: every second one, then three in a row and a rest; the last one at 19 s (dance_job.gd ends on it)
const STEPS := [4, 6, 8, 10, 12, 14, 16, 18, 20, 21, 22, 24, 25, 26, 28, 29, 30, 32, 33, 34, 36, 37, 38]
const DIRS := ["up", "down", "left", "right"]
const ACTION := {"up": "forward", "down": "back", "left": "left", "right": "right"}
const ARROWS := {"up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT}
const COL := {"up": Color(0.45, 0.95, 0.25), "down": Color(0.2, 0.75, 1.0), "left": Color(1.0, 0.3, 0.62), "right": Color(1.0, 0.6, 0.12)}
const GOLD := Color(1.0, 0.85, 0.2)
const RED := Color(1.0, 0.36, 0.28)
const DIM := Color(0.62, 0.62, 0.66)

var clock := Callable()      # tests: another clock (ms)
var cues: Array = []         # [{beat, dir, mine, mate (-1 open), mine_at, mate_at, done, done_at, both}]
var me: Node3D
var mate: Node3D
var side := 0
var mate_name := "PARTNER"
var cam: Camera3D
var floor_at := Vector3(10.0, 6.0, 10.3)   # middle of the dance floor
var combo := 0
var joints := 0
var missed := 0
var best := 0
var beat := -4.0             # now, in beats
var faces_camera := true     # the rig's directions are those of somebody in front of the dancer
var led := 1.0               # brightness and pattern of the LED wall
var led_mode := 0
var finish_after := 0.0      # s until the last pose

var _phase := "dance"        # dance | over
var _start := 0.0
var _over_at := 0.0
var _presses: Array = []     # [[due (s), dir]]: a stressed hand comes late
var _pretend := false
var _skill := 0.85
var _plan := {}              # pretend partner: beat -> [when (s), quality]
var _rng := RandomNumberGenerator.new()
var _ticked := -1
var _bounce := 0             # the dancers start bouncing on this beat, 0 = they do
var _posed := false
var _tick: AudioStreamPlayer
var _clap: AudioStreamPlayer
var _prev: Camera3D
var _paused_at := -1.0
var _said := ["", ""]        # last word on me / the partner
var _said_at := [-9.0, -9.0]
var _crowd: Array = []       # test set: the people around
var _net := false
var _bot := {}               # beat -> [when (s), quality]
var _arms: Node = null       # the local player whose arms are hidden

func _init() -> void:
	super()
	overlay = true
	process_priority = 10    # after party_room.gd: the LED wall answers the dancers

# ---------- the looks override these ----------

# Where the two stand, left one of the picture first: offsets from the middle of the dance floor, yaw.
func _stands() -> Array:
	return [Vector3(0.9, 0, -0.3), Vector3(-0.9, 0, -0.3), PI]

func _steps() -> Array:   # also asked before the node is in the tree
	return STEPS

func _build() -> void:
	pass

func _look(_dt: float) -> void:
	pass

func _judged(_mine: bool, _cue: Dictionary) -> void:
	pass

func _joined(_cue: Dictionary) -> void:
	pass

func _hud() -> void:
	pass

# ---------- start ----------

func begin(c: Dictionary) -> void:
	super.begin(c)
	side = int(c.get("side", 0))
	_prev = get_viewport().get_camera_3d()
	if c.get("me") != null:
		var scene := get_tree().current_scene
		_find_floor(scene.get_node_or_null("House") if scene != null else null)
		me = _dancer(c.me)
		mate = _dancer(c.get("mate"))
	else:
		_test_set()
	_pretend = c.get("mate") == null
	_skill = float(c.get("mate_skill", 0.85))
	mate_name = str(c.get("mate_name", "KATHARINA" if _pretend else mate_name)).to_upper()
	_net = bool(c.get("net", false))
	_make_chart(int(c.get("seed", randi())))
	_make_bot(float(c.get("bot", 0.85 if OS.get_cmdline_user_args().has("--bot") else -1.0)))
	if _net:
		my_hit.connect(func(b: int, q: float) -> void: Net.ask("dance_job", "net_hit", [b, q]))
	var st := _stands()
	for w: Array in [[me, side], [mate, 1 - side]]:
		if w[0] != null:
			(w[0] as Node3D).global_position = floor_at + (st[w[1]] as Vector3)
			(w[0] as Node3D).rotation.y = st[2]
	_tick = _player("dance_tick", _make_tick, -15.0)
	_clap = _player("dance_clap", _make_clap, -9.0)
	cam = Camera3D.new()
	add_child(cam)
	_build()
	cam.make_current()
	_start = _ms() + float(c.start_in) if c.has("start_in") else float(c.get("start_ms", _ms() + 1500.0))
	_bounce = mini(floori(now() / BEAT) + 1, -1)
	_keep()

# A player in ctx: a friend has a body (net/friend.gd), the local one gets a stand-in with the own look.
func _dancer(who: Variant) -> Node3D:
	if who == null or not (who as Node).is_in_group("player"):
		return who
	if who.get("body") != null:
		return who.body
	if who.has_method("show_arms") and who.get("_arms_shown"):
		_arms = who
		who.show_arms(false)
	var T := load("res://scripts/character/templates.gd")
	var look: Dictionary = load("res://scripts/net/looks.gd").look(int(Net.roster[Net.me()].look)) if Net.running else T.avatar()
	var g: Node3D = load("res://scripts/character/character.gd").new()
	g.setup(look)
	g.set("puppet", true)
	g.collision_layer = 0
	g.collision_mask = 0
	add_child(g)
	return g

func _make_bot(skill: float) -> void:
	if skill < 0.0:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for c: Dictionary in cues:
		var q := (1.0 if rng.randf() < 0.6 else GOOD_Q) if rng.randf() < skill else 0.0
		_bot[c.beat] = [c.beat * BEAT + (rng.randfn(0.0, 0.04) if q > 0.0 else GOOD), q]

func _find_floor(house: Node) -> void:
	if house == null or house.get("furniture") == null:
		return
	for n: Variant in (house.furniture as Dictionary).values():
		if is_instance_valid(n) and (n as Node3D).get_meta("type", "") == "dance_floor":
			floor_at = (n as Node3D).global_position

# The same for both computers. The first four are all different, later no move comes three times in a row.
func _make_chart(s: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	_rng.seed = s + 1
	var first := DIRS.duplicate()
	for i in range(3, 0, -1):
		var j := rng.randi_range(0, i)
		var x: String = first[i]
		first[i] = first[j]
		first[j] = x
	var steps := _steps()
	for i in steps.size():
		var free := DIRS.duplicate()
		if i > 0 and (i < 8 or cues[i - 1].dir == cues[i - 2].dir):
			free.erase(cues[i - 1].dir)
		var d: String = first[i] if i < 4 else free[rng.randi_range(0, free.size() - 1)]
		cues.append({"beat": steps[i], "dir": d, "mine": -1.0, "mate": -1.0, "mine_at": 0.0, "mate_at": 0.0, "done": false, "done_at": 0.0, "both": false})
		var hits := _rng.randf() < float(ctx.get("mate_skill", 0.85))
		_plan[steps[i]] = [steps[i] * BEAT + (_rng.randfn(0.0, 0.05) if hits else GOOD), (1.0 if _rng.randf() < 0.6 else GOOD_Q) if hits else 0.0]

# ---------- clock ----------

func _ms() -> float:
	return float(clock.call()) if clock.is_valid() else float(Time.get_ticks_msec())

# Seconds since beat 0.
func now() -> float:
	return (_ms() - _start) / 1000.0

# Only the pause of a single player stops the clock; with several nobody is paused.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_paused_at = _ms()
	elif what == NOTIFICATION_UNPAUSED and _paused_at >= 0.0:
		_start += _ms() - _paused_at
		_paused_at = -1.0

func time_left() -> float:
	return clampf(LENGTH - now(), 0.0, LENGTH)

# ---------- judging ----------

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		for d: String in DIRS:
			if Settings.hit(e, ACTION[d]) or (e as InputEventKey).keycode == ARROWS[d]:
				get_viewport().set_input_as_handled()
				press(d)
				return
	super(e)

func press(dir: String) -> void:
	if _phase == "dance":
		_presses.append([now() + lag() - _late(), dir])

# On a phone: the picture is shown a little late and the touch takes its way through the Wi-Fi.
func _late() -> float:
	return PHONE_LATE if Settings.pane else 0.0

func perfect() -> float:
	return PERFECT * focus()

func good() -> float:
	return GOOD * lerpf(0.55, 1.0, focus())

func _step(dir: String, t: float) -> void:
	for c: Dictionary in cues:
		if c.mine >= 0.0:
			continue
		var off: float = t - c.beat * BEAT
		if off < -good():
			if off > -NEAR:
				_say(0, "TOO EARLY")
			return
		if off > good():   # its time is just over
			continue
		var q := 0.0
		if dir == c.dir:
			q = 1.0 if absf(off) <= perfect() else GOOD_Q
		_mine(c, q, dir)
		return

func _mine(c: Dictionary, q: float, pressed := "") -> void:
	c.mine = q
	c.mine_at = now()
	_say(0, "PERFECT" if q >= 1.0 else ("GOOD" if q > 0.0 else ("MISS" if pressed == "" else "WRONG WAY")))
	_move(me, c.dir if q > 0.0 else pressed, q)
	my_hit.emit(c.beat, q)
	_judged(true, c)

# The partner's computer says how it went there.
func mate_hit(b: int, quality: float) -> void:
	for c: Dictionary in cues:
		if c.beat == b and c.mate < 0.0:
			c.mate = maxf(quality, 0.0)
			c.mate_at = now()
			_say(1, "PERFECT" if quality >= 1.0 else ("GOOD" if quality > 0.0 else "MISS"))
			_move(mate, c.dir if quality > 0.0 else "", quality)
			_judged(false, c)

# The body: a clean step, the wrong one half-heartedly, or a stumble.
func _move(who: Node3D, dir: String, q: float) -> void:
	if who == null or not is_instance_valid(who):
		return
	if not faces_camera and dir in ["left", "right"]:
		dir = "right" if dir == "left" else "left"
	if q > 0.0 or dir != "":
		if who.has_method("dance_step"):
			who.dance_step(dir, q > 0.0)
	elif who.has_method("dance_miss"):
		who.dance_miss()

func _say(i: int, text: String) -> void:
	_said[i] = text
	_said_at[i] = now()

func _resolve(c: Dictionary) -> void:
	c.done = true
	c.done_at = now()
	c.both = c.mine > 0.0 and c.mate > 0.0
	if c.both:
		combo += 1
		joints += 1
		best = maxi(best, combo)
		if _net:
			load("res://scripts/acts/trophies.gd").note("dance", null, combo)
		_clap.pitch_scale = 1.0 + minf(combo, 10.0) * 0.02
		_clap.play()
	else:
		combo = 0
		missed += 1
		Sfx.thud(self, true)
	_keep()
	for g: Node3D in _crowd:
		g.set_dance(clampi(1 + combo / 2, 1, 4))
	joint.emit(c.beat, c.both, combo)
	_joined(c)
	if missed >= MISSES or c == cues[-1]:
		_finish()

func _both(what: String, args := []) -> void:
	for who: Variant in [me, mate]:
		if who != null and is_instance_valid(who) and who.has_method(what):
			who.callv(what, args)

func _keep() -> void:
	result = {"joint": joints, "misses": missed, "best": best, "ended_early": missed >= MISSES}

func _finish() -> void:
	_phase = "over"
	_over_at = now()
	_won = missed < MISSES
	if _won:
		_presses.clear()
		Sfx.play_any(self, "yes")
	else:
		Sfx.growl(self)

func give_up() -> void:
	result.ended_early = true
	super()

func _process(dt: float) -> void:
	if _done or cam == null:
		return
	var t := now()
	beat = t / BEAT
	if _phase == "dance":
		var heard := floori((t + AudioServer.get_output_latency()) / BEAT)
		if heard > _ticked and heard >= 0:
			_ticked = heard
			_tick.pitch_scale = 1.25 if heard % 4 == 0 else 1.0
			if not (_net and Settings.own_sound_only()):
				_tick.play()
		while not _presses.is_empty() and float(_presses[0][0]) <= t:
			var p: Array = _presses.pop_front()
			_step(p[1], p[0])
		for c: Dictionary in cues:
			if c.done:
				continue
			var at: float = c.beat * BEAT
			if c.mine < 0.0 and _bot.has(c.beat) and t >= float(_bot[c.beat][0]):
				_mine(c, _bot[c.beat][1], c.dir if _bot[c.beat][1] > 0.0 else "")
			if c.mine < 0.0 and t > at + good() + _late():
				_mine(c, 0.0)
			if _pretend and c.mate < 0.0 and t >= float(_plan[c.beat][0]):
				mate_hit(c.beat, _plan[c.beat][1])
			if c.mine >= 0.0 and (c.mate >= 0.0 or (not _net and t > at + WAIT)):
				if c.mate < 0.0:
					mate_hit(c.beat, 0.0)
				_resolve(c)
				if _phase == "over":
					break
			elif at > t:
				break
	elif t > _over_at + OUTRO:
		end(_won)
		return
	elif not _posed and t >= _over_at + (finish_after if _won else 0.0):
		_posed = true
		_both("dance_finish" if _won else "dance_miss")
	if _bounce != 0 and beat >= _bounce:
		_bounce = 0
		_both("dance_ready", [true])
	_club()
	_look(dt)
	queue_redraw()

func _exit_tree() -> void:
	super()
	_both("dance_ready", [false])
	if _arms != null and is_instance_valid(_arms):
		_arms.show_arms(true)
	if _prev != null and is_instance_valid(_prev) and _prev.is_inside_tree():
		_prev.make_current()

# ---------- shared by the looks ----------

# The last beat both know the outcome of, {} if none.
func last_done() -> Dictionary:
	var out := {}
	for c: Dictionary in cues:
		if c.done:
			out = c
	return out

# 1 right after a joint hit / miss .. 0
func flash(both: bool, secs := 0.5) -> float:
	var c := last_done()
	return 0.0 if c.is_empty() or c.both != both else clampf(1.0 - (now() - float(c.done_at)) / secs, 0.0, 1.0)

# LED wall, booth and trims on the dancers' own beat: gold when both hit, red when not.
func _club() -> void:
	var pal: Array = PartyRoom.PALETTES[int(maxf(beat, 0.0) / 16.0) % PartyRoom.PALETTES.size()]
	var g := flash(true, 0.45)
	var r := flash(false, 0.6)
	var c: Array = []
	for i in 2:
		var l := (pal[i] as Color).lerp(GOLD, g).lerp(RED, r).srgb_to_linear() * lerpf(led, 1.0, maxf(g, r))
		c.append(Vector3(l.r, l.g, l.b))
	Dj.club_sync(c[0], c[1], fposmod(beat, 2048.0), exp(-fposmod(beat, 1.0) * 2.6), 1.0, led_mode)

# What the last beat was worth, for both.
func verdict() -> Array:
	var c := last_done()
	if c.is_empty() or now() - float(c.done_at) > 0.9:
		return ["", GOLD]
	if c.both:
		return ["TOGETHER!", GOLD]
	if c.mine > 0.0:
		return ["ONLY YOU", RED]
	return ["ONLY " + mate_name, RED] if c.mate > 0.0 else ["BOTH MISSED", RED]

func draw_verdict(y: float) -> void:
	var v := verdict()
	if v[0] == "" or _phase != "dance":
		return
	var w := ThemeDB.fallback_font.get_string_size(v[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 8.0
	draw_rect(Rect2(roundf(160 - w * 0.5), y - 11, roundf(w), 14), Color(0, 0, 0, 0.6))
	text(Vector2(160, y), v[0], 12, v[1], 1)

func text(at: Vector2, s: String, size := 8, col := Color.WHITE, align := 0) -> void:   # align -1 right edge, 0 left edge, 1 centred on at
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	at.x = roundf(clampf(at.x - (w if align < 0 else w * 0.5 if align > 0 else 0.0), 3.0, 317.0 - w))
	var line := Color(0, 0, 0, col.a)
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4 if size > 8 else 3, line)
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

# "0:14" and the misses that are left, one square each.
func clock_and_misses(at: Vector2) -> void:
	var t := ceili(time_left())
	text(at + Vector2(-8, 0), "%d:%02d" % [t / 60, t % 60], 12, Color.WHITE, -1)
	for i in MISSES:
		var r := Rect2(at.x + i * 9.0, at.y - 8.0, 7, 7)
		var gone := i >= MISSES - missed
		draw_rect(r.grow(1), Color.BLACK)
		draw_rect(r, Color(0.3, 0.05, 0.05) if gone else GOLD)
		if gone:
			draw_line(r.position + Vector2(1, 1), r.end - Vector2(1, 1), RED, 1.0)
			draw_line(r.position + Vector2(6, 1), r.position + Vector2(1, 6), RED, 1.0)

func word_colour(i: int) -> Color:
	var s: String = _said[i]
	var c: Color = {"PERFECT": GOLD, "GOOD": Color(0.5, 1.0, 0.45), "TOO EARLY": DIM}.get(s, RED)
	c.a = clampf((0.7 - (now() - float(_said_at[i]))) * 4.0, 0.0, 1.0)
	return c

# The word on one dancer: PERFECT, GOOD, MISS ...
func word(i: int, at: Vector2, align := 1, size := 8) -> void:
	var c := word_colour(i)
	if c.a > 0.0 and _said[i] != "":
		text(at - Vector2(0, 3.0 * clampf(1.0 - (now() - float(_said_at[i])) * 8.0, 0.0, 1.0)), _said[i], size, c, align)

const ARROW := [Vector2(0, -7), Vector2(7, 0.5), Vector2(3, 0.5), Vector2(3, 7), Vector2(-3, 7), Vector2(-3, 0.5), Vector2(-7, 0.5)]
const TURN := {"up": 0.0, "right": PI / 2, "down": PI, "left": -PI / 2}

func arrow(at: Vector2, dir: String, k := 1.0, col := Color.WHITE) -> void:
	var pts := PackedVector2Array()
	for p: Vector2 in ARROW:
		pts.append(at + p.rotated(TURN[dir]) * k)
	draw_colored_polygon(pts, col)

# Count-in, rules and the end, the same in every look.
func announce(y: float, rules_y := 233.0) -> void:
	if _phase == "over":
		text(Vector2(160, y), "WHAT A DUET!" if _won else "OUT OF STEP!", 16, GOLD if _won else RED, 1)
		text(Vector2(160, y + 14), "%d OF %d TOGETHER   BEST STREAK %d" % [joints, cues.size(), best], 8, Color.WHITE, 1)
		return
	if beat < 4.0 and beat > -1.0:
		var n := floori(beat)
		text(Vector2(160, y), "READY?" if n < 1 else str(4 - n), 16 if n < 1 else 24, GOLD, 1)
	if beat < 11.0:
		text(Vector2(160, rules_y - 11), "Hit the move on the beat. It only counts if you BOTH do.", 8, Color.WHITE, 1)
		text(Vector2(160, rules_y), Settings.pad(Settings.fill("{forward} up   {left} left   {back} down   {right} right"), "Tap the same arrow on your phone."), 8, Color.WHITE, 1)

func _draw() -> void:
	if cam != null and not _done:
		_hud()

# Where a point of the room is in the picture.
func on_screen(p: Vector3) -> Vector2:
	return Settings.on_frame(cam.unproject_position(p), 50) if not cam.is_position_behind(p) else Vector2(-99, -99)

# ---------- sounds (sounds/gen/dance_*.wav, see sfx.gd) ----------

func _player(key: String, make: Callable, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.generated(key, make)
	p.volume_db = db
	add_child(p)
	return p

static func _make_tick() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(Sfx.RATE * 0.05))
	for i in d.size():
		var k := i / float(Sfx.RATE)
		d[i] = (sin(TAU * 1150.0 * k) * 0.6 + randf_range(-0.25, 0.25) * exp(-k * 500.0)) * smoothstep(0.0, 0.001, k) * exp(-k * 110.0)
	return Sfx._wav(d)

static func _make_clap() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(Sfx.RATE * 0.2))
	var low := 0.0
	var lower := 0.0
	for i in d.size():
		var k := i / float(Sfx.RATE)
		var n := randf_range(-1.0, 1.0)
		low += (n - low) * 0.3
		lower += (low - lower) * 0.1
		var env := 0.0
		for at: float in [0.0, 0.011, 0.023]:   # several hands
			if k >= at:
				env = maxf(env, exp(-(k - at) * (120.0 if at < 0.02 else 26.0)))
		d[i] = (low - lower) * env * 1.3 * (1.0 - smoothstep(0.16, 0.2, k))
	return Sfx._wav(d)

# ---------- test menu: the real room without the rest of the house ----------

func _test_set() -> void:
	var T := load("res://scripts/character/templates.gd")
	var C := load("res://scripts/character/character.gd")
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.02, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.3, 0.38, 0.58)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.14)
	env.fog_density = 0.018
	we.environment = env
	add_child(we)
	var house: Node3D = load("res://scripts/house_builder.gd").new()
	house.only_level = 2
	house.outdoors = false
	add_child(house)
	_find_floor(house)
	var make := func(t: Dictionary, at: Vector3, level: int) -> Node3D:
		var g: Node3D = C.new()
		g.setup(t)
		add_child(g)
		g.global_position = floor_at + at
		g.rotation.y = PI if at.z > 2.5 else atan2(-at.x, -0.5 - at.z)
		g.set_dance(level)
		return g
	me = make.call(T.avatar(), Vector3.ZERO, 0)
	mate = make.call(T.FLATMATES.Katharina, Vector3.ZERO, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for p: Vector2 in [Vector2(-0.45, 3.75), Vector2(0.5, 3.75)]:   # the DJs
		make.call(T.random_guest(rng), Vector3(p.x, 0.3, p.y), 3)
	for p: Vector2 in [Vector2(3.4, 2.05), Vector2(2.5, 2.1), Vector2(-2.6, 2.1), Vector2(-3.5, 2.0), Vector2(-4.1, 1.0), Vector2(-4.2, -0.1), Vector2(-4.3, -1.3)]:
		_crowd.append(make.call(T.random_guest(rng), Vector3(p.x, 0.0, p.y), 1))
	var a := AudioStreamPlayer.new()   # in the house party/crowd_sound.gd plays the recordings
	a.stream = AudioStreamOggVorbis.load_from_file("res://sounds/crowd_%d.ogg" % randi_range(1, 8))
	a.autoplay = true
	add_child(a)
