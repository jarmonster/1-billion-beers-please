# The garden fight, Punch-Out style: the camera stands behind your see-through fighter, the opponent faces you.
#   left / right actions dodge, "back" blocks, left / right mouse = left / right punch, "forward" + punch = to the head,
#   "jump" = star uppercut (keys from Settings).
# Breath: every punch costs some (more when blocked), it comes back after a short rest; run dry and no punch comes for a
# while (dodge and block still work). Timing pays: hits on an open opponent do more, punches out of nowhere little, and
# the more of them in a row the likelier they are guarded; only a punch after a pause can stop a wind-up. The star uppercut costs no breath.
# The opponent winds up visibly. Dodge at the blow (a hook only AWAY from the raised fist) and they are open for a few
# punches. A long or held wind-up cocks the fist further back just before it flies (CUE). Some feint: the wind-up breaks
# off and a real blow follows. Hit them early in a wind-up: it breaks off and you earn a star. Blocking works against jabs
# and hooks, but the guard only stays up for BLOCK_T, then the arms need BLOCK_REST and a new press. You can get up twice and stay down at your third fall, each
# opponent after their own number (STYLES "downs", never shown); after ROUND seconds the fitter one wins.
# The champion always gets up three times.
# ctx: "npc" (the guest: their look, name), "style" (a STYLES key, see style_for), "downs". Without npc (test menu): a
# small set of its own; `-- --style=trick` picks the opponent there.
# Your fighter is the player's avatar, see-through. Both fighters are copies made for the fight; the real guest is hidden and held still meanwhile.
# The onlookers follow _excite (0..1: close fight, knockdowns, counting, stars, big hits; falls slowly): standing, then
# cheering, then going wild, with shocked gestures at the heavy moments. Looks and sound only.
extends "res://scripts/minigames/minigame.gd"

const Sfx = preload("res://scripts/sfx.gd")

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")

const RING := Vector3(5.0, 0.0, -8.4)   # the player's spot on the lawn; the opponent stands towards the house
const GAP := 1.12
const ROUND := 90.0
const DODGE_T := 0.5
const DODGE_OK := Vector2(0.04, 0.42)    # a blow misses this long after the dodge began
const DODGE_X := 0.42                    # m to the side
const PUNCH_GAP := 0.48
const BLOCK_T := 1.0                     # s the guard stays up at most ...
const BLOCK_REST := 1.2                  # ... and s until it can go up again, however it came down
const BREATH := 100.0                    # full breath
const BREATH_PUNCH := 16.0               # one punch
const BREATH_BLOCKED := 8.0              # extra when it lands on their guard
const BREATH_REGEN := 14.0               # per second ...
const BREATH_REST := 0.5                 # ... after this long without a punch
const WINDED_T := 1.6                    # s without punches once it is empty
const WINDED_BACK := 50.0                # breath afterwards
const OPEN_BONUS := 1.5                  # damage on an open opponent
const SWING := 0.4                       # damage of a punch out of nowhere
const GUARD_STEP := 0.2                  # their guard chance rises by this per earlier punch ...
const GUARD_WINDOW := 1.5                # ... thrown within this many seconds
const CATCH_CALM := 1.0                  # only a punch after this long without one can stop a wind-up and earn a star
const REMEMBER := 0.4                    # s a click made during another move is kept and then carried out
const EARLY := 0.25                      # s a click made just before the round (re)starts is kept
const MARK_T := 0.18                     # s the burst of a landed punch shows
const PLAIN := {"wind": 0.08, "dmg": 5.0, "head": 6.5}
const DOWNS := 3                        # falls until the player stays down
const CUE := 0.3                        # s before the strike: the fist cocks further back
const CUE_FROM := 0.75                  # wind-ups at least this long (and every held one) show that cue
# Attacks: [move, side (their own: 1 right), head, wind-up s, damage].
#   downs: falls until they stay down, rolled from x..y   hp: per round   gap: pause between attacks   open: stun after a dodge
#   guard: block chance against a punch out of nowhere   stop: your punch breaks a wind-up off within this share of it
#   combo / chain: chance of a combination / its most blows   jitter: irregular wind-ups   whiff: misses on their own
#   hold: chance the raised fist is held 0.3 - 0.9 s longer   feint: chance the wind-up breaks off, a real blow follows
const STYLES := {
	"light": {"title": "THE LIGHTWEIGHT", "downs": Vector2i(1, 1), "hp": [80.0], "gap": Vector2(1.5, 2.4), "open": 1.9, "guard": 0.15,
		"stop": 0.7, "combo": 0.0, "chain": 1, "jitter": 0.0, "whiff": 0.0, "hold": 0.0, "feint": 0.0, "moves": [
		["hook", 1, true, 1.1, 8.0], ["hook", -1, true, 1.1, 8.0], ["jab", 1, true, 0.9, 6.0]]},
	"wild": {"title": "THE DRUNK", "downs": Vector2i(1, 2), "hp": [90.0, 55.0], "gap": Vector2(0.3, 2.4), "open": 1.45, "guard": 0.65,
		"stop": 0.6, "combo": 0.3, "chain": 2, "jitter": 0.45, "whiff": 0.25, "hold": 0.0, "feint": 0.0, "moves": [
		["hook", 1, true, 0.5, 15.0], ["hook", -1, true, 0.95, 15.0], ["uppercut", -1, true, 0.7, 22.0], ["jab", 1, true, 0.9, 10.0],
		["hook", 1, true, 0.75, 15.0]]},
	"jab": {"title": "THE JABBER", "downs": Vector2i(2, 2), "hp": [100.0, 55.0], "gap": Vector2(0.7, 1.4), "open": 1.15, "guard": 0.7,
		"stop": 0.6, "combo": 0.85, "chain": 3, "jitter": 0.0, "whiff": 0.0, "hold": 0.0, "feint": 0.0, "moves": [
		["jab", 1, true, 0.42, 7.0], ["jab", -1, true, 0.42, 7.0], ["jab", 1, true, 0.52, 7.0], ["jab", -1, false, 0.5, 9.0]]},
	"tank": {"title": "THE TANK", "downs": Vector2i(2, 2), "hp": [120.0, 70.0], "gap": Vector2(1.5, 2.4), "open": 1.55, "guard": 0.85,
		"stop": 0.3, "combo": 0.0, "chain": 1, "jitter": 0.0, "whiff": 0.0, "hold": 0.0, "feint": 0.0, "moves": [
		["hook", 1, true, 1.0, 24.0], ["hook", -1, true, 1.0, 24.0], ["uppercut", 1, true, 1.2, 32.0]]},
	"trick": {"title": "THE TRICKSTER", "downs": Vector2i(2, 3), "hp": [100.0, 60.0, 45.0], "gap": Vector2(0.8, 1.6), "open": 1.2, "guard": 0.7,
		"stop": 0.6, "combo": 0.15, "chain": 2, "jitter": 0.0, "whiff": 0.0, "hold": 0.55, "feint": 0.25, "moves": [
		["hook", 1, true, 0.55, 14.0], ["hook", -1, true, 0.55, 14.0], ["jab", 1, true, 0.45, 10.0], ["jab", -1, true, 0.45, 10.0],
		["uppercut", 1, true, 0.75, 20.0]]},
	"champ": {"title": "THE CHAMPION", "downs": Vector2i(4, 4), "hp": [110.0, 65.0, 50.0, 40.0], "gap": Vector2(0.5, 1.4), "open": 1.05, "guard": 0.8,
		"stop": 0.5, "combo": 0.4, "chain": 3, "jitter": 0.2, "whiff": 0.0, "hold": 0.3, "feint": 0.15, "moves": [
		["jab", 1, true, 0.42, 11.0], ["jab", -1, true, 0.42, 11.0], ["hook", 1, true, 0.65, 18.0], ["hook", -1, true, 0.8, 18.0],
		["uppercut", -1, true, 0.85, 26.0]]},
}
# Who turns up, by the house's fight mood: [mood, weight per style]. No champion below mood 0.6. Over moods 0 .. 1 about
# 45 % stay down after the first fall, 35 % after the second, 20 % after the third.
const MIX := [
	[0.0, {"light": 0.6, "wild": 0.4, "jab": 0.0, "tank": 0.0, "trick": 0.0, "champ": 0.0}],
	[0.3, {"light": 0.4, "wild": 0.36, "jab": 0.07, "tank": 0.05, "trick": 0.12, "champ": 0.0}],
	[0.6, {"light": 0.22, "wild": 0.22, "jab": 0.10, "tank": 0.10, "trick": 0.26, "champ": 0.10}],
	[1.0, {"light": 0.06, "wild": 0.10, "jab": 0.10, "tank": 0.12, "trick": 0.32, "champ": 0.30}],
]
const FOE_NAME := "OPPONENT"
const CHEER_AT := 0.28                  # excitement from which an onlooker cheers ...
const WILD_AT := 0.62                   # ... and goes wild (each a bit earlier or later)
const EXCITE_UP := 0.8                  # per second
const EXCITE_DOWN := 0.05
const CROWD_DB := 3.0                   # the recorded crowd, louder by this much at full excitement
const HEAVY := 15.0                     # a hit this hard makes them gasp

var _root: Node3D
var _cam: Camera3D
var _me: Node3D
var _foe: Node3D
var _fans: Array = []             # onlookers: {"c", "off", "calm", "mid", "wild", "gasp", "tier", "wait", "in"}
var _excite := 0.0
var _gasp_cd := 0.0
var _fan_rng := RandomNumberGenerator.new()
var _bus := -1                    # the house's "crowd" audio bus
var _bus_db := 0.0
var _player: Node = null
var _npc: Node = null
var _style: Dictionary
var _rng := RandomNumberGenerator.new()
var _dir := Vector3(0, 0, 1)      # player -> opponent
var _side := Vector3.LEFT         # the player's right hand side
var _base_me := Vector3.ZERO
var _base_foe := Vector3.ZERO

var _phase := "intro"             # intro, fight, me_down, foe_down, over
var _t := 0.0                     # time in the phase
var _left := ROUND
var _hp := 100.0
var _foe_hp := 100.0
var _downs := 0
var _foe_downs := 0
var _need := 2                    # falls until the opponent stays down
var _foe_max := 100.0             # their hp this round
var _stars := 0
var _mash := 0.0
var _count := 0
var _up_at := 0                   # the count at which the opponent gets up

var _act := ""                    # mine: "", dodge, punch, star, hurt
var _act_t := 0.0
var _act_len := 0.0
var _dodge_side := 0
var _blocking := false
var _guard_t := 0.0               # how long it has been up
var _guard_rest := 0.0            # s until it can go up again
var _guard_spent := false         # it ran out: the key has to be let go first
var _hit_head := false
var _saw_open := false            # they were open when I clicked: the punch counts even if that ends before it lands
var _next := Callable()           # the remembered move
var _next_t := 0.0
var _breath := BREATH
var _winded := 0.0                # > 0: out of breath
var _calm := 0.0                  # s since my last punch
var _fresh := true                # the punch under way came after CATCH_CALM
var _swings: Array = []           # time left of GUARD_WINDOW for each recent punch
var _marks: Array = []            # {"at", "t", "size", "col"}

var _fs := "wait"                 # the opponent: wait, wind, feint, recover, open
var _ft := 0.0
var _fwait := 1.5
var _move: Array = []
var _wind := 0.0                  # this wind-up, the hold included
var _break_at := -1.0             # >= 0: it is a feint and breaks off then
var _chain := 0                   # blows still to come in this combination
var _gen := 0                     # a broken-off blow no longer counts
var _blow_gen := -1

var _shake := 0.0
var _lean := 0.0
var _fade := 1.0
var _msg := ""
var _msg_t := 0.0
var _flash := 0.0
var _ui: Control
var _name := FOE_NAME
var _test := true

var _back := Transform3D.IDENTITY   # where the player stood before the fight

func _init() -> void:
	super()
	overlay = true
	capture_mouse = true

# Which opponent a guest makes: meters (brain.gd, may be empty) shift the mix, mood is party.fight_mood().
static func style_for(meters: Dictionary, mood: float, rng: RandomNumberGenerator) -> String:
	var i := 0
	while i < MIX.size() - 2 and mood > float(MIX[i + 1][0]):
		i += 1
	var k := clampf(inverse_lerp(float(MIX[i][0]), float(MIX[i + 1][0]), mood), 0.0, 1.0)
	var w := {}
	var total := 0.0
	for s: String in STYLES:
		var v := lerpf(float(MIX[i][1][s]), float(MIX[i + 1][1][s]), k)
		if s == "champ" and mood < 0.6:
			v = 0.0
		if s == "wild" and int(meters.get("alcoholic", 1)) >= 4:
			v *= 2.0
		if int(meters.get("aggressive", 1)) >= 5:
			v *= 0.5 if s in ["light", "wild"] else 1.3
		w[s] = v
		total += v
	var pick := rng.randf() * total
	for s: String in w:
		pick -= float(w[s])
		if pick < 0.0:
			return s
	return "wild"

func begin(c: Dictionary) -> void:
	super.begin(c)
	_rng.randomize()
	var want := str(c.get("style", ""))
	if c.get("test", false):
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--style="):
				want = a.get_slice("=", 1)
	if want == "slow":
		want = "tank"
	if not STYLES.has(want):
		want = STYLES.keys()[_rng.randi() % STYLES.size()]
	_style = STYLES[want]
	if int((_style.downs as Vector2i).x) >= 4:   # four rounds need more time
		_left = ROUND + 45.0
	var d: Vector2i = _style.downs
	_need = int(c.get("downs", _rng.randi_range(d.x, d.y)))
	_foe_max = _style.hp[0]
	_foe_hp = _foe_max
	_root = Node3D.new()
	_root.name = "Fight"
	_player = Net.who()
	_test = _player == null
	var ring := RING
	if _test:
		ring = Vector3.ZERO
		_test_set().add_child(_root)
	else:
		get_tree().current_scene.add_child(_root)
		_npc = c.get("npc")
	_base_me = ring
	_base_foe = ring + _dir * GAP
	var look: Dictionary = Templates.random_guest(_rng)
	if _npc != null and is_instance_valid(_npc):
		look = _npc.template
		_npc.visible = false
		_npc.global_position = ring + _dir * 3.0 + _side * 1.5 + Vector3(0, 0.05, 0)
		var b: Node = _npc.get_node_or_null("Brain")
		if b != null and b.has_method("hold_still"):
			b.hold_still(true)
	_name = str(c.get("name", _style.title)).to_upper()
	_me = _fighter(Templates.avatar().duplicate(true), _base_me, _base_foe)
	_me.set_ghost(0.6)
	_foe = _fighter(look, _base_foe, _base_me)
	for f: Node3D in [_me, _foe]:
		f.box_stance(true)
	_me.blow.connect(_my_blow)
	_foe.blow.connect(_foe_blow)
	for i in 6:   # half a ring of onlookers behind the opponent
		var a := lerpf(-1.25, 1.25, i / 5.0)
		var p := _base_foe + (_dir * cos(a) * 2.1 + _side * sin(a) * 2.6)
		var s := _fighter(Templates.random_guest(_rng), p, _base_foe)
		if i % 2 == 0:
			s.grab("beer")
		_add_fan(s, i)
	_bus = AudioServer.get_bus_index("crowd")
	if _bus >= 0:
		_bus_db = AudioServer.get_bus_volume_db(_bus)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.88, 0.66)
	lamp.light_energy = 4.5
	lamp.omni_range = 7.0
	_root.add_child(lamp)
	lamp.position = _base_me + _dir * 0.4 - _side * 1.2 + Vector3(0, 3.0, 0)
	_cam = Camera3D.new()
	_cam.fov = 54.0
	_cam.near = 0.05
	_root.add_child(_cam)
	_cam.current = true
	_aim_cam()
	if not _test:
		_player.visible = false
		_player.velocity = Vector3.ZERO
		_back = _player.global_transform
		_player.global_position = _base_me - _dir * 0.4 + Vector3(0, 0.05, 0)
		_player.rotation.y = atan2(-_dir.x, -_dir.z)
	_ui = Control.new()
	_ui.set_anchors_preset(PRESET_FULL_RECT)
	_ui.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	add_child(_ui)
	_say(_name, 1.6)

func _fighter(look: Dictionary, at: Vector3, to: Vector3) -> Node3D:
	var f: Node3D = Character.new()
	f.setup(look)
	f.set_meta("net_local", true)   # co-op: the others get their own picture of the fight (talk_job.gd Show)
	_root.add_child(f)
	f.global_position = at + Vector3(0, 0.02, 0)
	f.face(to)
	return f

# ---------- onlookers ----------

func _add_fan(s: Node3D, i: int) -> void:
	if i == 0:
		_fan_rng.randomize()
	var holds := i % 2 == 0   # a bottle in the right hand: cheers with the left
	s.tempo = _fan_rng.randf_range(0.86, 1.18)
	s._boff = _fan_rng.randf() * 4.0
	var calm: int = [1, 0, 1, 2, 0, 1][i]
	s.set_dance(calm)
	_fans.append({"c": s, "off": _fan_rng.randf_range(-0.1, 0.1), "calm": calm,
		"mid": "fist" if holds else ["clap", "pump", "fist"][i / 2],
		"wild": ["roar", "wild", "lean", "flail", "jump", "wild"][i],
		"gasp": ["mouth", "head", "back", "mouth", "head", "back"][i], "tier": 0, "wait": 0.3, "in": -1.0})

func _stir(amount: float) -> void:
	_excite = minf(1.0, _excite + amount)

# A heavy moment: some of them are shocked, each a moment later than the others.
func _shock(share: float) -> void:
	if _gasp_cd > 0.0 and share < 0.6:
		return
	_gasp_cd = 2.5
	for f: Dictionary in _fans:
		if _fan_rng.randf() < share:
			f["in"] = _fan_rng.randf_range(0.02, 0.4)

# How exciting the fight is on its own right now.
func _heat() -> float:
	if _phase == "intro":
		return 0.0
	var mine := _hp / 100.0
	var theirs := _foe_hp / float(_style.hp[0])
	var low := 1.0 - maxf(mine, theirs)
	var near := clampf(1.0 - 2.0 * absf(mine - theirs), 0.0, 1.0) * clampf(1.6 * (1.0 - (mine + theirs) * 0.5), 0.0, 1.0)
	var k := low * 0.6 + near * 0.3 + 0.25 * (1.0 - minf(mine, theirs)) + 0.08 * (_downs + _foe_downs) + 0.05 * _stars
	if _phase != "fight":   # counting, the end
		k = maxf(k, 0.85)
	return clampf(k, 0.0, 1.0)

func _tick_crowd(dt: float) -> void:
	var goal := _heat()
	_excite = move_toward(_excite, goal, dt * (EXCITE_UP if goal > _excite else EXCITE_DOWN))
	_gasp_cd -= dt
	for f: Dictionary in _fans:
		var c: Node3D = f.c
		if float(f["in"]) >= 0.0:
			f["in"] -= dt
			if float(f["in"]) < 0.0:
				c.gasp(f.gasp, _fan_rng.randf_range(0.6, 1.5))
		var k := _excite + float(f.off)
		var tier := 2 if k > WILD_AT else (1 if k > CHEER_AT else 0)
		if tier == int(f.tier):
			continue
		f.wait -= dt
		if f.wait <= 0.0:
			f.wait = _fan_rng.randf_range(0.2, 0.9)
			f.tier = tier
			c.set_cheer("" if tier == 0 else str(f.mid if tier == 1 else f.wild), int(f.calm) if tier == 0 else 3 + tier)
	if _bus >= 0:
		AudioServer.set_bus_volume_db(_bus, _bus_db + CROWD_DB * _excite)

func _exit_tree() -> void:
	if _bus >= 0:
		AudioServer.set_bus_volume_db(_bus, _bus_db)
		_bus = -1
	super()

func _test_set() -> SubViewport:
	var vp := make_world(Color(0.03, 0.04, 0.08), 0.6)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(20, 0.2, 20)
	cs.shape = bs
	cs.position.y = -0.1
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.2, 0.09)
	pm.material = m
	mi.mesh = pm
	body.add_child(mi)
	vp.add_child(body)
	return vp

# ---------- input ----------

func _input(e: InputEvent) -> void:
	super(e)
	if _done or not (e is InputEventMouseButton or e is InputEventKey) or not e.is_pressed() or e.is_echo():
		return
	var jump: bool = Settings.hit(e, "jump")
	if _phase == "me_down":
		if jump or e is InputEventMouseButton:
			_mash += 9.0 - 2.0 * _downs
		return
	if _phase != "fight":
		if e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and _phase != "over":
			_next = _punch.bind(-1 if e.button_index == MOUSE_BUTTON_LEFT else 1, Settings.down("forward"), false)
			_next_t = EARLY
		return
	if e is InputEventMouseButton:
		if _winded > 0.0:   # nothing comes, and nothing is remembered
			return
		if e.button_index == MOUSE_BUTTON_LEFT:
			_order(_punch.bind(-1, Settings.down("forward"), _fs == "open"))
		elif e.button_index == MOUSE_BUTTON_RIGHT:
			_order(_punch.bind(1, Settings.down("forward"), _fs == "open"))
	elif jump:
		if _winded <= 0.0:
			_order(_star)
	elif Settings.hit(e, "left"):
		_order(_dodge.bind(-1))
	elif Settings.hit(e, "right"):
		_order(_dodge.bind(1))

# Now, or as soon as the move before it is over.
func _order(move: Callable) -> void:
	if _free():
		_next_t = 0.0
		move.call()
	else:
		_next = move
		_next_t = REMEMBER

func _free() -> bool:
	return _phase == "fight" and _act == ""

func _begin_act(a: String, secs: float) -> void:
	_act = a
	_act_t = 0.0
	_act_len = secs
	_set_block(false)

func _set_block(on: bool) -> void:
	if on == _blocking:
		return
	_blocking = on
	_me.block(on)
	if on:
		_guard_t = 0.0
	else:
		_guard_rest = BLOCK_REST

func _guard(dt: float) -> void:
	var held := Settings.down("back")
	if not held:
		_guard_spent = false
	_guard_rest = maxf(0.0, _guard_rest - dt)
	if _blocking:
		_guard_t += dt
		if _guard_t >= BLOCK_T:
			_guard_spent = true
			_say("GUARD DOWN!", 0.5)
	_set_block(held and _act == "" and not _guard_spent and _guard_rest <= 0.0)

func _dodge(side: int) -> void:
	if not _free():
		return
	_begin_act("dodge", DODGE_T)
	_dodge_side = side
	_me.dodge(side)

func _punch(side: int, head: bool, saw_open: bool) -> void:
	if not _free() or _winded > 0.0:
		return
	_begin_act("punch", PUNCH_GAP)
	_fresh = _calm >= CATCH_CALM
	_calm = 0.0
	_spend(BREATH_PUNCH)
	_hit_head = head
	_saw_open = saw_open
	_me.box("jab" if _hit_head else "hook", side, PLAIN.wind + lag() * 0.6, _hit_head)   # stress: the fist comes a little later

func _star() -> void:
	if not _free() or _stars == 0:
		return
	_begin_act("star", 0.95)
	_calm = 0.0
	_hit_head = true
	_me.box("uppercut", 1, 0.38, true)

func _spend(amount: float) -> void:
	if _winded > 0.0:
		return
	_breath = maxf(0.0, _breath - amount)
	if _breath <= 0.0:
		_winded = WINDED_T
		_next_t = 0.0

func _catch_breath() -> void:
	_breath = BREATH
	_winded = 0.0
	_guard_rest = 0.0
	_swings.clear()

func _breathe(dt: float) -> void:
	_calm += dt
	for i in range(_swings.size() - 1, -1, -1):
		_swings[i] -= dt
		if _swings[i] <= 0.0:
			_swings.remove_at(i)
	if _winded > 0.0:
		_winded -= dt
		if _winded <= 0.0:
			_breath = WINDED_BACK
			_calm = 0.0   # gasping is not the pause that sets up a wind-up stopper
	elif _calm >= BREATH_REST:
		_breath = minf(BREATH, _breath + BREATH_REGEN * dt)

# ---------- blows ----------

func _my_blow(_m: String, side: int) -> void:
	if _phase != "fight" or not (_act in ["punch", "star"]):
		return
	if _act == "star":
		var dmg := 12.0 + 8.0 * _stars
		_stars = 0
		_shake = 0.35
		_say("STAR PUNCH!", 0.8)
		_stir(0.3)
		_hurt_foe(dmg, side, true)
		_open_foe(0.8)
		return
	var hurt: float = PLAIN.head if _hit_head else PLAIN.dmg
	var earlier := _swings.size()
	_swings.append(GUARD_WINDOW)
	match "open" if _saw_open and _fs == "wait" else _fs:
		"open":
			_hurt_foe(hurt * OPEN_BONUS, side, _hit_head)
		"wind":
			if not _fresh:   # flailing into a wind-up: no flinch, the blow still comes
				_swing(hurt, side, false)
			elif _ft < float(_move[3]) * float(_style.stop):   # caught them early
				_gen += 1
				_stars = mini(_stars + 1, 3)
				_stir(0.12)
				_say("STAR!", 0.7)
				_hurt_foe(hurt, side, _hit_head)
				_open_foe(0.75)
			else:
				_hurt_foe(hurt * 0.5, side, _hit_head, false)   # too late to stop it
		_:
			_swing(hurt, side, float(_style.stop) >= 0.5, earlier)

# A punch out of nowhere: often guarded, the more often the more of them came just before; little damage if not.
func _swing(hurt: float, side: int, flinch: bool, earlier := _swings.size() - 1) -> void:
	if _rng.randf() < float(_style.guard) + GUARD_STEP * earlier:
		_spend(BREATH_BLOCKED)
		if _fs != "wind":
			_foe.block(true)
		_mark(_hit_head, side, 0.0)
		_say("BLOCKED!", 0.45)
		get_tree().create_timer(0.25, false).timeout.connect(func() -> void:
			if is_instance_valid(_foe) and _fs in ["wait", "recover"]:
				_foe.block(false))
	else:
		_hurt_foe(hurt * SWING, side, _hit_head, flinch)

func _hurt_foe(dmg: float, side: int, head: bool, flinch := true) -> void:
	_foe_hp -= dmg
	_shake = maxf(_shake, 0.12)
	_mark(head, side, dmg)
	if dmg >= HEAVY and _foe_hp > 0.0:
		_stir(0.15)
		_shock(0.4)
	if flinch:
		_foe.box_hit(side, head)
	if _foe_hp <= 0.0:
		_foe_hp = 0.0
		_foe_downs += 1
		_gen += 1
		_foe.stunned(false)
		_foe.knockdown()
		_shake = 0.4
		_set_phase("foe_down")
		_chain = 0
		_up_at = 99 if _foe_downs >= _need else mini(_rng.randi_range(4, 7) + _foe_downs, 9)
		_say("DOWN!", 1.0)
		_stir(0.5)
		_shock(0.75)

func _open_foe(secs: float) -> void:
	if _phase != "fight":
		return
	_fs = "open"
	_ft = 0.0
	_fwait = secs
	_chain = 0
	_foe.stunned(true)

func _foe_blow(_m: String, _s: int) -> void:
	if _phase != "fight" or _blow_gen != _gen or _fs != "wind":
		return
	_fs = "recover"
	_ft = 0.0
	_fwait = 0.45
	var move: String = _move[0]
	# their right fist (side 1) comes from the left of the screen: dodge to the right, away from it
	var right_way: bool = move != "hook" or _dodge_side == int(_move[1])
	if _act == "dodge" and _act_t >= DODGE_OK.x and _act_t <= DODGE_OK.y and right_way:
		_act_len = minf(_act_len, _act_t + 0.12)   # back at once for the counter
		if _chain == 0:   # inside a combination the next blow is already coming
			_say("NOW!", 0.5)
			_open_foe(_style.open)
		return
	if _rng.randf() < float(_style.whiff):
		_say("MISSED!", 0.6)
		_open_foe(_style.open)
		return
	_fwait = 0.25 if _chain > 0 else 0.45
	if _blocking and move != "uppercut":
		_hp -= float(_move[4]) * 0.15
		_shake = maxf(_shake, 0.1)
	else:
		Sfx.play_any(self, "hurt", -2.0)
		_hp -= float(_move[4])
		_shake = 0.3
		_flash = 1.0
		if float(_move[4]) >= HEAVY and _hp > 0.0:
			_stir(0.15)
			_shock(0.4)
		_begin_act("hurt", 0.4)
		_me.box_hit(int(_move[1]), bool(_move[2]))
		_stars = 0
	if _hp <= 0.0:
		_hp = 0.0
		_downs += 1
		_act = ""
		_me.knockdown()
		_mash = 0.0
		_set_phase("me_down")
		Sfx.growl(self)
		_say("GET UP! MASH %s" % Settings.pad(Settings.key_name("jump").to_upper(), "TAPPING") if _downs < DOWNS else "", 9.0)
		_stir(0.5)
		_shock(0.75)

# ---------- flow ----------

# A burst where the fist lands, with a thud; dmg 0 = into the guard (grey and dull).
func _mark(head: bool, side: int, dmg: float) -> void:
	Sfx.thud(self, dmg <= 0.0)
	var at := _cam.unproject_position(_foe.global_position + Vector3(0, 1.55 if head else 1.12, 0) - _dir * 0.2 + _side * side * 0.07)
	_marks.append({"at": Settings.on_frame(at * Settings.picture(50).size.x / _cam.get_viewport().get_visible_rect().size.x, 50), "t": MARK_T,
		"size": 11.0 if dmg <= 0.0 else clampf(12.0 + dmg * 0.7, 14.0, 30.0), "col": Color(0.75, 0.78, 0.85) if dmg <= 0.0 else Color(1.0, 0.85, 0.15)})

func _draw_marks() -> void:
	for m: Dictionary in _marks:
		var k: float = m.t / MARK_T
		for layer: Array in [[1.0, m.col], [0.55, Color.WHITE]]:
			var pts := PackedVector2Array()
			for i in 16:
				pts.append((m.at as Vector2) + Vector2.from_angle(TAU * i / 16.0 + 0.2) * float(m.size) * float(layer[0]) * (1.25 - 0.45 * k) * (1.0 if i % 2 == 0 else 0.5))
			_ui.draw_colored_polygon(pts, layer[1])

func _set_phase(p: String) -> void:
	if p != "fight":
		_next_t = 0.0
	_phase = p
	_t = 0.0
	_count = 0

func _say(text: String, secs: float) -> void:
	_msg = text
	_msg_t = secs

# follow: the next blow of a combination or the real one after a feint (never held, never a feint).
func _attack(follow := false) -> void:
	_move = _style.moves[_rng.randi() % (_style.moves as Array).size()]
	if not follow:
		_chain = _rng.randi_range(1, int(_style.chain) - 1) if _rng.randf() < float(_style.combo) else 0
	_wind = float(_move[3])
	var j: float = _style.jitter
	if j > 0.0:
		_wind = maxf(0.42, _wind * _rng.randf_range(1.0 - j, 1.0 + j))
	_break_at = _rng.randf_range(0.2, 0.36) if not follow and _rng.randf() < float(_style.feint) else -1.0
	var held := not follow and _break_at < 0.0 and _rng.randf() < float(_style.hold)
	if held:
		_wind += _rng.randf_range(0.3, 0.9)
	_fs = "wind"
	_ft = 0.0
	_gen += 1
	_blow_gen = _gen
	_foe.box(_move[0], int(_move[1]), _wind, bool(_move[2]), CUE if held or _wind >= CUE_FROM else 0.0)

func _process(dt: float) -> void:
	if _done or _root == null or not is_instance_valid(_root):
		return
	_t += dt
	if _phase != "fight":
		_next_t -= dt
	_msg_t -= dt
	_shake = maxf(0.0, _shake - dt)
	_flash = maxf(0.0, _flash - dt * 4.0)
	for m: Dictionary in _marks:
		m.t -= dt
	_marks = _marks.filter(func(m: Dictionary) -> bool: return m.t > 0.0)
	_fade = move_toward(_fade, 0.0, dt * 2.0)
	match _phase:
		"intro":
			if _t > 1.9:
				_set_phase("fight")
				_say("FIGHT!", 0.8)
		"fight":
			_fight(dt)
		"foe_down":
			_counting(_up_at, func() -> void:
				_foe_max = _style.hp[mini(_foe_downs, (_style.hp as Array).size() - 1)]
				_foe_hp = _foe_max
				_foe.get_up())
		"me_down":
			if _downs < DOWNS:
				_mash = maxf(0.0, _mash - dt * 8.0)
			_counting(_count if _mash >= 60.0 and _downs < DOWNS else 99, func() -> void:
				_hp = [100.0, 60.0, 45.0][mini(_downs, 2)]
				_me.get_up())
	_tick_crowd(dt)
	_aim_cam()
	_ui.queue_redraw()

# The referee counts to 10. up_at: the count at which the fallen one gets up.
func _counting(up_at: int, up: Callable) -> void:
	if _count < 0:   # getting up
		if _t > 1.3:
			_set_phase("fight")
			_catch_breath()
			_fs = "wait"
			_ft = 0.0
			_fwait = 1.0
		return
	_count = int(maxf(0.0, _t - 0.8) / 0.75)
	if _count >= 1 and _count >= up_at:
		up.call()
		_t = 0.0
		_count = -1
		_msg_t = 0.0
	elif _count >= 10 or (_count >= 2 and _phase == "me_down" and _downs >= DOWNS):   # theirs: the full count, K.O.
		_finish(_phase == "foe_down", "K.O.!" if _count >= 10 else "T.K.O.!")

func _fight(dt: float) -> void:
	_left -= dt
	if _left <= 0.0:
		_left = 0.0
		var won := _foe_downs > _downs or (_foe_downs == _downs and _foe_hp / _foe_max < _hp / 100.0)
		_finish(won, "TIME!")
		return
	_breathe(dt)
	if _act != "":
		_act_t += dt
		if _act_t >= _act_len:
			_act = ""
	_next_t -= dt
	if _act == "" and _next_t > 0.0:
		_next_t = 0.0
		_next.call()
	_guard(dt)
	_ft += dt
	match _fs:
		"wait":
			if _ft >= _fwait:
				_attack()
		"wind":
			if _break_at >= 0.0 and _ft >= _break_at:   # a feint
				_gen += 1
				_foe.box_break()
				_fs = "feint"
				_ft = 0.0
				_fwait = _rng.randf_range(0.2, 0.4)
				_chain = 0
			elif _ft > _wind + 0.6:   # the blow never came (broken off by the rig)
				_fs = "wait"
				_ft = 0.0
		"feint":
			if _ft >= _fwait:
				_attack(true)
		"recover":
			if _ft >= _fwait:
				if _chain > 0:
					_chain -= 1
					_attack(true)
				else:
					_rest()
		"open":
			if _ft >= _fwait:
				_foe.stunned(false)
				_rest()

func _rest() -> void:
	_fs = "wait"
	_ft = 0.0
	var g: Vector2 = _style.gap
	_fwait = _rng.randf_range(g.x, g.y) * (0.75 if _foe_downs == 2 else 1.0)

func _finish(won: bool, text: String) -> void:
	_set_phase("over")
	_won = won
	_gen += 1
	_say(text, 9.0)
	_foe.stunned(false)
	(_me if won else _foe).victory()
	if won:
		Sfx.play_any(self, "yes")
	await get_tree().create_timer(1.3, false).timeout
	if _done:
		return
	if not won:
		Sfx.growl(self)
	_say("YOU WIN!" if won else "YOU LOSE", 9.0)
	await get_tree().create_timer(2.0, false).timeout
	end(won)

func end(success: bool) -> void:
	if _done:
		return
	if not _test:
		if is_instance_valid(_player):
			_player.visible = true
			_player.velocity = Vector3.ZERO
			_player.cam.current = true
			var jobs := get_tree().get_first_node_in_group("jobs")
			if jobs != null and jobs.modules.has("bar_shift") and jobs.modules.bar_shift._on:   # back behind the bar, the queue is waiting
				_player.global_transform = _back
		if _npc != null and is_instance_valid(_npc):
			_npc.visible = true
			var b: Node = _npc.get_node_or_null("Brain")
			if b != null and b.has_method("hold_still"):
				b.hold_still(false)
		var party := get_tree().get_first_node_in_group("party")
		if party != null:
			party.event("fight_won" if success else "fight_lost")
		var crowd := get_tree().get_first_node_in_group("crowd")
		if success and not Net.running and _npc != null and is_instance_valid(_npc) and crowd != null and crowd.has_method("kick_out"):
			crowd.kick_out(_npc)
	if is_instance_valid(_root):
		_root.queue_free()
	super.end(success)

# ---------- view ----------

func _aim_cam() -> void:
	var x := 0.0
	if _act == "dodge":
		x = sin(PI * clampf(_act_t / _act_len, 0.0, 1.0)) * _dodge_side
	_lean = lerpf(_lean, x, 0.4)
	_me.global_position = _base_me + _side * _lean * DODGE_X + Vector3(0, _me.global_position.y - _base_me.y, 0)
	var j := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * _shake * 0.12
	_cam.global_position = _base_me - _dir * 1.25 + _side * (_lean * 0.1 + 0.62) + Vector3(0, 2.3, 0) + j
	_cam.look_at(_base_foe + Vector3(0, 1.12, 0) - _side * 0.06 + _side * _lean * 0.05 + j * 0.5)

func _text(at: Vector2, text: String, size := 8, col := Color.WHITE, centre := false) -> void:
	var f := ThemeDB.fallback_font
	var w := 320.0 if centre else -1.0
	var al := HORIZONTAL_ALIGNMENT_CENTER if centre else HORIZONTAL_ALIGNMENT_LEFT
	_ui.draw_string_outline(f, at, text, al, w, size, 4 if size > 8 else 3, Color.BLACK)
	_ui.draw_string(f, at, text, al, w, size, col)

func _bar(r: Rect2, k: float, col: Color, from_right := false) -> void:
	_ui.draw_rect(r.grow(1), Color.BLACK)
	_ui.draw_rect(r, Color(0.3, 0.05, 0.05))
	var w := r.size.x * clampf(k, 0.0, 1.0)
	_ui.draw_rect(Rect2(r.position.x + (r.size.x - w if from_right else 0.0), r.position.y, w, r.size.y), col)

func _draw_ui() -> void:
	if _flash > 0.0:
		_ui.draw_rect(Settings.picture(50), Color(0.8, 0.0, 0.0, 0.35 * _flash))
	_draw_marks()
	_text(Vector2(6, 11), "YOU")
	_bar(Rect2(6, 14, 110, 7), _hp / 100.0, Color(0.25, 0.85, 0.35))
	_text(Vector2(204, 11), _name)
	_bar(Rect2(204, 14, 110, 7), _foe_hp / _foe_max, Color(0.95, 0.6, 0.15), true)
	var blink := _winded > 0.0 and fmod(_winded, 0.3) > 0.15
	_bar(Rect2(6, 24, 80, 4), _breath / BREATH, Color(0.35, 0.7, 1.0))
	if blink:
		_ui.draw_rect(Rect2(6, 24, 80, 4), Color(1.0, 0.3, 0.2))
	_text(Vector2(90, 29), "BREATH", 8, Color(1.0, 0.4, 0.3) if _winded > 0.0 else Color(0.7, 0.85, 1.0))
	var up := 1.0 - _guard_t / BLOCK_T if _blocking else 1.0 - _guard_rest / BLOCK_REST
	var ready_ := _blocking or _guard_rest <= 0.0
	_bar(Rect2(6, 32, 80, 4), up, Color(0.95, 0.85, 0.4) if ready_ else Color(0.5, 0.47, 0.4))
	_text(Vector2(90, 38), "GUARD", 8, Color(1.0, 0.92, 0.6) if ready_ else Color(1.0, 0.4, 0.3))
	for i in _foe_downs:   # knockdowns scored
		_ui.draw_rect(Rect2(6 + i * 7, 40, 5, 5), Color(1.0, 0.85, 0.2))
	for i in _downs:
		_ui.draw_rect(Rect2(309 - i * 7, 32, 5, 5), Color(1.0, 0.85, 0.2))
	if _winded > 0.0 and _phase == "fight":
		_text(Vector2(0, 88), "OUT OF BREATH!", 16, Color.WHITE if blink else Color(1.0, 0.35, 0.25), true)
	var t := ceili(_left)
	_text(Vector2(0, 21), "%d:%02d" % [t / 60, t % 60], 12, Color.WHITE, true)
	if _stars > 0:
		_text(Vector2(68, 48), Settings.pad("STAR x%d (%s)" % [_stars, Settings.key_name("jump").to_upper()], "STAR x%d - tap both sides" % _stars), 8, Color(1.0, 0.9, 0.3))
	if _phase in ["me_down", "foe_down"] and _count > 0:
		_text(Vector2(0, 100), str(_count), 32, Color(1.0, 0.9, 0.3), true)
	if _phase == "me_down" and _downs < DOWNS and _count >= 0:
		_bar(Rect2(110, 150, 100, 8), _mash / 60.0, Color(0.3, 0.8, 1.0))
	if _msg_t > 0.0 and _msg != "":
		_text(Vector2(0, 66), _msg, 16, Color(1.0, 0.95, 0.8), true)
	if _phase in ["intro", "fight"] and _t < 12.0:
		_text(Vector2(0, 222), Settings.pad(Settings.fill("{left} / {right} dodge away from the fist    {back} block, 1 s at most"), "Swipe left / right: dodge    Swipe down: block, 1 s at most"), 8, Color.WHITE, true)
		_text(Vector2(0, 233), Settings.pad(Settings.fill("Mouse L / R punch    + {forward} head    {jump} star punch"), "Tap: punch    Swipe up: head    Tap both sides: star punch"), 8, Color.WHITE, true)
	if _fade > 0.0:
		_ui.draw_rect(Settings.picture(50), Color(0, 0, 0, _fade))
