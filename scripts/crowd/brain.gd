# One guest's mind (child node of its Character). Five personality meters (1-5) make urges grow; a per-guest
# priority list of tasks (scripts/crowd/tasks.gd) decides what the guest does:
#   [stagger, approach (the player), errand (flatmates)]  always on top; then pee (bladder <= 20), dispose, window
#   [smoke, drink, dance, chat]  sorted by this guest's meters, highest first (ties random)
#   [wander]  random walking between rooms, the always-wanted fallback
# walk_to() swaps the list for [stagger, approach, goto] (stay where told) until free_mind().
# Every THINK seconds the first task in the list that wants to run takes over, but only if it sits above the
# current one. Steering: NavigationAgent3D (path + avoidance) -> Character.move_dir.
extends Node

const Tasks = preload("res://scripts/crowd/tasks.gd")
const Character = preload("res://scripts/character/character.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const PRESETS_PATH := "res://data/personalities.json"
const METERS := ["chatty", "party", "alcoholic", "aggressive", "smoking"]
const NEED_OF := {"smoking": "smoke", "alcoholic": "drink", "party": "dance", "chatty": "chat"}   # meter -> task
const URGE_T := [600.0, 300.0, 180.0, 100.0, 50.0]   # mean seconds for an urge to build up, meter 1..5
const THINK := 0.5
const STUCK_T := 4.0
const PRIORITY := 0.5   # avoidance: whoever is on an errand (1.0) goes first

const PUNCH_AT := {1: 99, 2: 6, 3: 4, 4: 3, 5: 2}   # aggressive meter -> shoves by the player before they want to fight
const BUMP_CD := 1.5
const BUMP_DECAY := 20.0
const FIGHT_PAUSE := 75.0   # s before the same guest confronts the player again
# how drunk a full guest is (0..100); flatmates and children never
const SIP := [1.8, 2.6, 4.0, 6.5, 8.5]   # per sip, alcoholic meter 1..5
const SOBER := 0.025       # per second
const CREEP := 0.1         # per second: a heavy drinker (meter 4, 5) who already wobbles keeps sinking
const WOBBLY := 45.0       # from here on it shows (walk)
const TOO_DRUNK := 90.0    # ready to lie down (jobs/fresh_air_job.gd)
const WOBBLERS := 4        # at most this many at once

static var log_tasks := false
static var debug := false
static var fast := false   # --crowd-fast: urges build 60x quicker (testing)
static var _f3_frame := -1

var me: CharacterBody3D
var crowd: Node3D
var agent := NavigationAgent3D.new()
var rng := RandomNumberGenerator.new()
var preset := ""
var meters := {}       # meter -> 1..5
var urges := {}        # task name -> 0.. (>= 1: the guest wants it)
var bladder := 100.0   # 100 empty .. 0 desperate; the pee task wants to run at <= Tasks.PEE_AT
var tasks: Array = []  # the hierarchy, highest priority first
var current: Tasks.Task = null
var speed := Character.WALK_SPEED
var _think := 0.0
var _moving := false
var _stuck := 0.0
var _push_t := 0.0     # s left of walking straight through people (jammed on an errand)
var drunk := 0.0
var down := false           # passed out, led or sitting it off: jobs/fresh_air_job.gd moves the body
var recover_t := 0.0        # s of sitting left in the fresh air
var _drunk_k := 0.0         # last value given to set_drunk
var _sway := 0.0
var beer_sips := -1       # -1 no beer in hand, > 0 sips left, 0 empty (dispose it)
var sip_t := 0.0
var hit_pending := false
var attacker: Node3D = null
var bump_count := 0
var _bump_at := -99.0   # time of the last shove
var _bump_decay := BUMP_DECAY
var fight_t := 0.0     # s until this guest may confront the player again
var _was_hit := false
var is_flatmate := false
var post := {}              # walk_to's order (tasks.gd Goto): {"goal", "face", "cb", "t", "failed"}
var life: Array = []        # the normal task list, restored by free_mind()
var window: Node3D = null   # a window to open (crowd.gd hands it out)
var window_stand := Vector3.ZERO   # where to stand for it
var outside_only := false   # told off: smokes outside (until nobody else is left to light up, crowd.gd)
var smoke_at := Vector3.INF   # indoor smoking spot the crowd picked (tasks.gd SmokeInside), INF = none
var _scold_spot: Area3D = null
var _ember: MeshInstance3D = null
var _puff_t := 0.0
var _haze_t := 0.0     # s to the next puff of lasting smoke (indoors only)
var _exhale_t := 2.0   # s to the next breath out
static var _glow_mesh: QuadMesh
static var _puff_mesh: SphereMesh
var errand := {}            # flatmates.gd's job for this one (tasks.gd Errand), {} = free
var talk_on := false        # wants the player's attention / has it (tasks.gd Approach)
var _talk_cb := Callable()  # not called yet while valid
var _talk_t := 0.0
var _still := false
const APPROACH_MAX := 20.0
var _label: Label3D
var talk_to: Node3D = null   # co-op: the player approach_player() is bound to

static func load_presets() -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PRESETS_PATH)) if FileAccess.file_exists(PRESETS_PATH) else null
	if d is Array and not (d as Array).is_empty():
		return d
	return [{"name": "Guest", "chatty": 3, "party": 3, "alcoholic": 3, "aggressive": 2, "smoking": 2}]

# p: preset {"name", "chatty", "party", "alcoholic", "aggressive", "smoking"}; each meter jitters by +-1.
func setup(c: Node3D, p: Dictionary, r: RandomNumberGenerator) -> void:
	crowd = c
	me = get_parent()
	fast = OS.get_cmdline_user_args().has("--crowd-fast")
	rng.seed = r.randi()
	preset = p.get("name", "Guest")
	for m: String in METERS:
		meters[m] = clampi(int(p.get(m, 3)) + rng.randi_range(-1, 1), 1, 5)
	var order: Array = NEED_OF.keys()
	for m: String in order:
		urges[NEED_OF[m]] = rng.randf() * 0.8   # staggered starts
	bladder = rng.randf_range(0.0, 100.0)
	_sway = rng.randf() * TAU
	drunk = rng.randf() * 55.0   # the party has been going for a while
	_build_life()
	agent.path_desired_distance = 0.5
	agent.target_desired_distance = 0.6
	agent.radius = 0.35
	agent.height = 1.8
	agent.max_speed = Character.RUN_SPEED
	agent.avoidance_enabled = true
	agent.avoidance_priority = PRIORITY
	agent.use_3d_avoidance = true   # guests on other floors are not neighbours
	agent.neighbor_distance = 3.0
	agent.max_neighbors = 8
	agent.time_horizon_agents = 1.0
	agent.velocity_computed.connect(_on_velocity)
	me.add_child(agent)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.004
	_label.font_size = 36
	_label.outline_size = 8
	_label.position = Vector3(0, 2.15, 0)
	_label.visible = debug
	me.add_child(_label)

# The normal task list, sorted by this guest's meters.
func _build_life() -> void:
	var order: Array = NEED_OF.keys()
	var tie := {}
	for m: String in order:
		tie[m] = rng.randf()
	order.sort_custom(func(a: String, b: String) -> bool:
		return meters[a] > meters[b] or (meters[a] == meters[b] and tie[a] > tie[b]))
	if me.has_meta("kid"):   # only runs around
		life = [Tasks.make("wander")]
		tasks = life
		return
	life = []
	for n: String in ["stagger", "approach", "errand", "smoke_in", "pee", "dispose", "window"]:
		life.append(Tasks.make(n))
	for m: String in order:
		life.append(Tasks.make(NEED_OF[m]))
	life.append(Tasks.make("wander"))
	tasks = life

func meter(task_name: String) -> int:
	for m: String in NEED_OF:
		if NEED_OF[m] == task_name:
			return meters[m]
	return 3

func wants(task_name: String) -> bool:
	return float(urges.get(task_name, 0.0)) >= 1.0

func satisfy(task_name: String) -> void:
	urges[task_name] = 0.0

func task_name() -> String:
	return current.name if current != null else ""

# ---------- conversations, fights, leaving ----------

# Walk up to the player and grab them (pull_in), then cb.call(true); cb.call(false) if that fails within 20 s.
# Afterwards the guest stays put, facing the player, until end_talk().
func approach_player(cb: Callable, who: Node = null) -> void:
	if talk_on or down or crowd.is_gone(me) or crowd.in_couple(me):
		cb.call(false)
		return
	smoke_at = Vector3.INF
	talk_to = (who if who != null else Net.who()) as Node3D
	talk_on = true
	_talk_cb = cb
	_talk_t = 0.0
	clear_bumps()
	_think = 0.0

func end_talk() -> void:
	talk_on = false
	answer_talk(false)
	if current != null and current.name == "approach":
		_switch(null)

# Arrived: may they grab the player's arm, or is the player busy (then they stand by, talk_job.gd waits)?
func may_grab() -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var talk: Node = jobs.get_node_or_null("talk_job") if jobs != null else null
	return talk == null or bool(Net.as_player(talk_to if is_instance_valid(talk_to) else null, talk.player_ready.bind(true)))

# Calls the approach callback, once.
func answer_talk(ok: bool) -> void:
	var cb := _talk_cb
	_talk_cb = Callable()
	if cb.is_valid():
		Net.as_player(talk_to if is_instance_valid(talk_to) else null, func() -> void: cb.call(ok))

# Freeze the mind (fight, table game): no tasks, no steering, no hits or bumps.
func hold_still(on: bool) -> void:
	if on == _still or down:
		return
	_still = on
	if on:
		smoke_at = Vector3.INF
		_switch(null)
		agent.velocity = Vector3.ZERO
	hit_pending = false
	clear_bumps()

# Walk to p and stay there (facing `face`); cb.call(true) on arrival, cb.call(false) if that fails. A new call
# replaces the order without calling the old cb. Hits and talks interrupt, then they walk back.
func walk_to(p: Vector3, cb: Callable, face := Vector3.INF) -> void:
	if down or crowd.is_gone(me) or (not tasks.is_empty() and tasks[0].name == "leave"):   # thrown out: no more orders
		if cb.is_valid():
			cb.call_deferred(false)
		return
	_still = false
	end_talk()
	_switch(null)
	window = null
	smoke_at = Vector3.INF
	post = {"goal": p, "face": face, "cb": cb, "t": 0.0, "failed": false}
	tasks = [_task("stagger"), _task("approach"), Tasks.make("goto")]
	_think = 0.0

# Back to normal guest life.
func free_mind() -> void:
	if down or crowd.is_gone(me) or (not tasks.is_empty() and tasks[0].name == "leave"):
		return
	_still = false
	end_talk()
	_switch(null)
	post = {}
	tasks = life
	_think = 0.0

func _task(n: String) -> Tasks.Task:
	for t: Tasks.Task in life:
		if t.name == n:
			return t
	return Tasks.make(n)

# Free for somebody's job: living their own life and not in the middle of something.
func available() -> bool:
	return not is_flatmate and not down and not me.has_meta("kid") and not talk_on and not _still and post.is_empty() and errand.is_empty() \
		and tasks == life and not (task_name() in ["stagger", "pee", "window"]) and not crowd.in_couple(me)

# ---------- smoking indoors ----------

func inside(p: Vector3) -> bool:
	var k := Rooms.room_at(p)
	return k != "" and not Rooms.is_balcony(k)

# Told to take it outside: sorry (or not), then only ever smokes outside. Nobody else lights up for a while.
func scold() -> void:
	if outside_only:
		return
	outside_only = true
	_drop_scold_spot()
	crowd.pause_smoking()
	var p := get_tree().get_first_node_in_group("party")
	if p != null:
		p.event("scold")
	if meters["aggressive"] >= 5 or (meters["aggressive"] == 4 and rng.randf() < 1.0 / 3.0):
		var jobs := get_tree().get_first_node_in_group("jobs")
		var talk: Node = jobs.get_node_or_null("talk_job") if jobs != null else null
		if talk != null and talk.has_method("confront") and talk.confront(me):
			me.drop_cigarette()
			return
	if me.has_method("embarrassed"):
		me.embarrassed()

func _smoke_spot() -> void:
	var on: bool = me.held_l != null and not outside_only and not is_flatmate and inside(me.global_position)
	if on and _scold_spot == null:
		_scold_spot = Hotspot.make(me, Vector3(0.75, 1.9, 0.75), Vector3(0, 0.95, 0), scold, "Tell them to smoke outside")
	elif not on:
		_drop_scold_spot()

func _drop_scold_spot() -> void:
	if _scold_spot != null:
		_scold_spot.queue_free()
		_scold_spot = null

# A lit cigarette that shows from across the room: a glowing tip and low-poly smoke puffs drifting up. Indoors also
# lasting smoke (_haze_fx).
func _smoke_fx(dt: float) -> void:
	var tip: Node3D = me.held_l.get_node_or_null("ember") if me.held_l != null else null
	if tip == null or not tip.visible:
		return
	if _ember == null or not is_instance_valid(_ember) or _ember.get_parent() != tip:
		if _glow_mesh == null:
			_make_fx_meshes()
		_ember = MeshInstance3D.new()
		_ember.mesh = _glow_mesh
		_ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tip.add_child(_ember)
	if not outside_only and not is_flatmate and inside(me.global_position):
		_haze_fx(dt)
	_puff_t -= dt
	if _puff_t > 0.0:
		return
	_puff_t = rng.randf_range(0.5, 0.8)
	var q := MeshInstance3D.new()
	q.mesh = _puff_mesh
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.transparency = 0.1
	q.scale = Vector3.ONE * 0.6
	crowd.add_child(q)
	q.global_position = tip.global_position + Vector3(0, 0.05, 0)
	var drift := Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.8, 1.05), rng.randf_range(-0.18, 0.18))
	var tw := q.create_tween().set_parallel(true)
	tw.tween_property(q, "global_position", q.global_position + drift, 2.4)
	tw.tween_property(q, "scale", Vector3.ONE * 2.1, 2.4)
	tw.tween_property(q, "transparency", 1.0, 2.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(q.queue_free)

# Indoors the smoke hangs about: big soft puffs by turns at head height and under the ceiling, about 8 s each, seen
# from the far end of a hallway, and every few seconds a thick breath out ahead of the smoker.
func _haze_fx(dt: float) -> void:
	_haze_t -= dt
	_exhale_t -= dt
	if _haze_t > 0.0 and _exhale_t > 0.0:
		return
	var box := Rooms.rect(Rooms.room_at(me.global_position))
	if box.is_empty():
		return
	var lvl := L.level_at(me.global_position.y + 0.1)
	var y0 := L.base(lvl)
	var y1 := y0 + L.wall_h(lvl)
	var at := Vector3(me.global_position.x, y0, me.global_position.z)
	if _haze_t <= 0.0:
		_haze_t = rng.randf_range(0.5, 0.65)
		var high := rng.randf() < 0.45
		var off := Vector3(rng.randf_range(-0.7, 0.7), y1 - y0 - 0.35 if high else rng.randf_range(1.45, 1.9), rng.randf_range(-0.7, 0.7))
		crowd.haze_puff(at + off, box, y0, y1, Vector3(rng.randf_range(-0.5, 0.5), 0.15, rng.randf_range(-0.5, 0.5)),
			1.2, 2.7, 8.0, 1.0)
	if _exhale_t <= 0.0:
		_exhale_t = rng.randf_range(3.0, 4.5)
		var fwd := -me.global_transform.basis.z
		crowd.haze_puff(at + Vector3(0, me.global_position.y - y0 + 1.6, 0) + fwd * 0.25, box, y0, y1,
			fwd * 0.8 + Vector3(0, 0.3, 0), 0.25, 1.0, 2.5, 0.85)

static func _make_fx_meshes() -> void:
	var g := StandardMaterial3D.new()
	g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 0.85, 0.25, 1.0), Color(1.0, 0.25, 0.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.45, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 16
	tex.height = 16
	g.albedo_texture = tex
	_glow_mesh = QuadMesh.new()
	_glow_mesh.size = Vector2(0.075, 0.075)
	_glow_mesh.material = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.66, 0.67, 0.74, 0.85)
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 0.09
	_puff_mesh.height = 0.18
	_puff_mesh.radial_segments = 5
	_puff_mesh.rings = 2
	_puff_mesh.material = m

# Out of the party: walk to the street and vanish.
func go_home() -> void:
	revive()
	_still = false
	end_talk()
	_switch(null)
	errand = {}
	post = {}
	window = null
	smoke_at = Vector3.INF
	beer_sips = -1
	_drop_scold_spot()
	tasks = [Tasks.make("leave")]
	_think = 0.0

# Bumps before this guest throws a punch: trouble at the party shortens tempers (never for meter 1).
func punch_at() -> int:
	var m: int = meters["aggressive"]
	var n: int = PUNCH_AT[m]
	if m <= 1:
		return n
	var p := get_tree().get_first_node_in_group("party")
	var d: float = p.danger if p != null else 0.0
	return maxi(1, n - (2 if d >= 80.0 else (1 if d >= 50.0 else 0)))

func report(what: String) -> void:
	var p := get_tree().get_first_node_in_group("party")
	if p != null:
		p.event(what)

func _physics_process(dt: float) -> void:
	if me == null:
		return
	_smoke_fx(dt)
	_drunk_tick(dt)
	if talk_on and _talk_cb.is_valid():
		_talk_t += dt
		if _talk_t > APPROACH_MAX:
			end_talk()
	if _still:
		return
	for t: String in urges:
		urges[t] = float(urges[t]) + dt / (URGE_T[meter(t) - 1] / (30.0 if fast else 1.0)) * rng.randf_range(0.5, 1.5)
	bladder = maxf(0.0, bladder - dt * (60.0 if fast else 0.5))
	_track_hit()
	_bumps(dt)
	_sip(dt)
	_think -= dt
	if _think <= 0.0 or current == null:
		_think = THINK
		_choose()
		_smoke_spot()
		if debug:
			_update_label()
	if current != null and current.tick(self, dt):
		_switch(null)
	_steer(dt)

func _choose() -> void:
	for t: Tasks.Task in tasks:
		if t == current:
			return
		if t.wants(self):
			_switch(t)
			return

func _switch(t: Tasks.Task) -> void:
	if current != null:
		current.stop(self)
	if log_tasks and t != null:
		print("%3.0f %s [%s] %s -> %s" % [Engine.get_physics_frames() / 60.0, me.name, preset, task_name(), t.name])
	current = t
	stop_moving()
	if t != null:
		t.start(self)

# ---------- steering (tasks call these) ----------

func go_to(p: Vector3, run := false) -> void:
	agent.target_position = p
	speed = Character.RUN_SPEED * 0.8 if run else Character.WALK_SPEED
	_moving = true
	_stuck = 0.0

func stop_moving() -> void:
	_moving = false
	me.move_dir = Vector3.ZERO

# Where this one is heading.
func heading() -> Vector3:
	if not _moving:
		return me.global_position
	return agent.target_position

func moving() -> bool:
	return _moving

func near(p: Vector3, r := 0.7) -> bool:
	return me.global_position.distance_to(p) < r

func _steer(dt: float) -> void:
	if not _moving:
		agent.velocity = Vector3.ZERO
		return
	if agent.is_navigation_finished():
		stop_moving()
		return
	var d := agent.get_next_path_position() - me.global_position
	d.y = 0.0
	agent.velocity = d.normalized() * speed * (1.0 - 0.45 * _drunk_k) if d.length() > 0.01 else Vector3.ZERO
	# give up a leg that makes no progress (blocked doorway, unreachable target)
	_stuck = _stuck + dt if Vector2(me.velocity.x, me.velocity.z).length() < 0.15 and not me.busy() else 0.0
	_push_t -= dt
	if _stuck > 1.0 and not errand.is_empty():
		_push_t = 2.0
	if _stuck > STUCK_T:
		stop_moving()

func _on_velocity(safe: Vector3) -> void:
	if _still:
		return
	if _push_t > 0.0 and not errand.is_empty():
		safe = agent.velocity
	me.move_dir = _wobbled(Vector3(safe.x, 0.0, safe.z)) if _moving else Vector3.ZERO

# ---------- hits, bumps, sips, invitations ----------

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F3 and OS.has_feature("editor") and Engine.get_process_frames() != _f3_frame:
		_f3_frame = Engine.get_process_frames()
		debug = not debug
	if _label != null:
		_label.visible = debug
		if debug:
			_update_label()

func _update_label() -> void:
	var m := ""
	for k: String in METERS:
		m += str(meters[k])
	_label.text = "%s\n%s\n%s b%d" % [preset, task_name(), m, bump_count]

func _track_hit() -> void:
	var h: bool = me._action == "hit"
	if h and not _was_hit:
		hit_pending = true
	_was_hit = h

# Called by a puncher after its blow lands (the character's own get_hit already ran).
func on_hit(from: Node3D) -> void:
	if down:
		return
	hit_pending = true
	attacker = from

func clear_bumps() -> void:
	bump_count = 0

# Another guest asks this one to chat; accepted only while wandering.
func invite(from: Node, mid: Vector3) -> bool:
	if _still or talk_on or current != null and current.name != "wander":
		return false
	var t: Tasks.Task = null
	for x: Tasks.Task in tasks:
		if x.name == "chat":
			t = x
	if t == null:
		return false
	t.follow(from, mid)
	_switch(t)
	return true

func _bumps(dt: float) -> void:
	_bump_decay -= dt
	fight_t = maxf(0.0, fight_t - dt)
	if _bump_decay <= 0.0:
		_bump_decay = BUMP_DECAY
		bump_count = maxi(0, bump_count - 1)
	var now := Time.get_ticks_msec() * 0.001
	if me.has_meta("kid") or meters["aggressive"] < 4:
		return   # only running into a hot-headed one is a shove
	for p: Node in Net.players():
		var s := p as CharacterBody3D
		var fast_one: bool = s.sprinting if "sprinting" in s else Vector2(s.velocity.x, s.velocity.z).length() > 4.5   # (a friend)
		if not fast_one or absf(s.global_position.y - me.global_position.y) > 1.0:
			continue
		var d := me.global_position - s.global_position
		d.y = 0.0
		if d.length() > 0.7 or d.length() < 0.001:
			continue
		var rel := s.velocity - me.velocity
		rel.y = 0.0
		var sv := Vector3(s.velocity.x, 0.0, s.velocity.z)
		if rel.dot(d.normalized()) <= 0.3 or sv.length() < 0.5 or sv.normalized().dot(d.normalized()) < 0.7:
			continue   # the player must head straight at this guest
		if now - _bump_at < BUMP_CD:
			return
		_bump_at = now
		Net.as_player(s, _shoved)
		return

# Run into by player Net.who().
func _shoved() -> void:
	bump_count += 1
	report("shove")
	if log_tasks:
		print("%s bumped by the player (%d)" % [me.name, bump_count])
	var need := punch_at()
	var party := get_tree().get_first_node_in_group("party")
	if party != null and party.has_aura() and meters["aggressive"] < 5:
		need = maxi(need, 3)   # a cool player has to really keep at it
	if bump_count >= need and fight_t <= 0.0 and not talk_on:
		var jobs := get_tree().get_first_node_in_group("jobs")
		var talk: Node = jobs.get_node_or_null("talk_job") if jobs != null else null
		if talk != null and talk.confront(me, true):   # shoved over and over: whatever the mood
			fight_t = FIGHT_PAUSE
			bump_count = 0

func _sip(dt: float) -> void:
	if beer_sips < 0:
		return
	if me.held == null:
		beer_sips = -1
		return
	if beer_sips == 0 or me.busy() or current == null or current.name == "stagger":
		return
	sip_t -= dt
	if sip_t <= 0.0:
		me.drink()
		_drink_in()
		beer_sips -= 1
		sip_t = rng.randf_range(8.0, 15.0) / (10.0 if fast else 1.0)

# ---------- drunk ----------

func _drink_in() -> void:
	if is_flatmate or me.has_meta("kid"):
		return
	var to := minf(drunk + float(SIP[int(meters["alcoholic"]) - 1]), 100.0)
	if drunk < WOBBLY and to >= WOBBLY and crowd.wobblers() >= WOBBLERS:
		to = WOBBLY - 1.0
	drunk = to

func _drunk_tick(dt: float) -> void:
	if is_flatmate or me.has_meta("kid"):
		drunk = 0.0
	elif down:
		if recover_t > 0.0:
			recover_t -= dt
			drunk = move_toward(drunk, 15.0, dt * 75.0 / 60.0)
			if recover_t <= 0.0:
				revive()
				free_mind()
		return
	else:
		var sink := CREEP if drunk >= WOBBLY and int(meters["alcoholic"]) >= 4 else 0.0
		drunk = clampf(drunk + (sink - SOBER) * dt, 0.0, 100.0)
	_set_drunk(0.0 if drunk < WOBBLY else lerpf(0.35, 1.0, clampf(inverse_lerp(WOBBLY, TOO_DRUNK, drunk), 0.0, 1.0)))

func _set_drunk(k: float) -> void:
	if absf(k - _drunk_k) < 0.02 and (k > 0.0) == (_drunk_k > 0.0):
		return
	_drunk_k = k
	if me.has_method("set_drunk"):
		me.set_drunk(k)

# The curvy walk: the heading swings, but only where that still leads over walkable floor.
func _wobbled(v: Vector3) -> Vector3:
	if _drunk_k <= 0.0 or v.length() < 0.05:
		return v
	var t := Time.get_ticks_msec() * 0.001 + _sway
	var turned := v.rotated(Vector3.UP, _drunk_k * (0.55 * sin(t * 2.1) + 0.3 * sin(t * 0.9)))
	var p: Vector3 = me.global_position + turned.normalized() * 0.5
	var q: Vector3 = crowd.closest(p)
	return turned if Vector2(q.x - p.x, q.z - p.z).length() < 0.08 else v

# Passed out: mind off, body still and out of everybody's way. jobs/fresh_air_job.gd moves it from here on.
func go_down() -> void:
	if down:
		return
	end_talk()
	hold_still(true)
	_still = true
	down = true
	recover_t = 0.0
	post = {}
	tasks = life
	_drop_scold_spot()
	_set_drunk(0.0)
	me.set_dance(0)
	me.set_talking(false)
	me.drop_cigarette()
	beer_sips = -1   # lie_down leaves the drink on the floor
	me.move_dir = Vector3.ZERO
	me.velocity = Vector3.ZERO
	me.set_physics_process(false)
	me.collision_layer = 0
	me.collision_mask = 0
	if me.has_method("lie_down"):
		me.lie_down()

# Back on their feet (the caller then gives them their mind back with free_mind()).
func revive() -> void:
	if not down:
		return
	down = false
	recover_t = 0.0
	_still = false
	if me.has_method("lean_on"):
		me.lean_on(null)
	if me.has_method("get_on_feet"):
		me.get_on_feet()
	me.velocity = Vector3.ZERO
	me.set_physics_process(true)
	me.collision_layer = me.LAYER
	me.collision_mask = 1 | me.LAYER
