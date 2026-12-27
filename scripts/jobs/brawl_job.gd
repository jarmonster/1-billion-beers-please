# Co-op job "brawl": two guests scuffle (duo.gd brawl). Two players each have to hold one of them back: click a fighter,
# click again or walk off to let go. Nobody holding: danger rises (party.gd TASKS); one held: more slowly; both for
# CALM_T: they give up. Not solved in LIMIT: it ends by itself, a loss. Flatmates cannot do it. `-- --job=brawl` (2+ players).
# The rules run on the host; Scene is what every computer shows (net/mirror.gd add / update).
extends Node

const Duo := preload("res://scripts/character/duo.gd")
const Character := preload("res://scripts/character/character.gd")
const Templates := preload("res://scripts/character/templates.gd")
const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const L := preload("res://scripts/house_layout.gd")
const Rooms := preload("res://scripts/rooms.gd")
const ID := "brawl"
const NET := ["let_go"]                   # what a client may call
const COOL := Vector2(150.0, 240.0)       # s between two of them: rarer than the other tasks
const FIRST := 120.0
const LIMIT := 100.0                      # s x party.patience()
const ONE := 0.6                          # share of the danger one held fighter takes away
const CALM_T := 1.8                       # s both held
const REACH := 1.9                        # m from the fighter: further off = let go
const AURA := 4.0                         # for each of the two
const HOLD_HINT := "Hold them back"
const LET_HINT := "Let go"

var random := false
var jobs: Node
var _cool := FIRST
var _rng := RandomNumberGenerator.new()
var _scene: Node3D = null
var _heroes: Array = []
var _who: Array = [null, null]     # the players holding
var _spots: Array = []
var _grace: Array = [0.0, 0.0]
var _both := 0.0
var _t := 0.0

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:   # also from outside (debug panel)
		if id == ID and _scene != null and not _scene.d.calm:
			_end())
	Net.friend_left.connect(func(peer: int, _n: String) -> void:
		for i in 2:
			if _who[i] != null and (not is_instance_valid(_who[i]) or Net.id_of(_who[i]) == peer):
				_release(i))

func can_start(_id: String) -> bool:
	return Net.running and Net.is_host() and Net.count() >= 2 and _scene == null and not _pair().is_empty()

# ---------- finding two and a place ----------

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _party() -> Node:
	return get_tree().get_first_node_in_group("party")

func _fit(h: Node3D) -> bool:
	if not is_instance_valid(h) or not h.visible or _crowd().is_gone(h) or h.has_meta("door_guest") or h.has_meta("kid"):
		return false
	var b := h.get_node_or_null("Brain")
	return b != null and not b.is_flatmate and not b.talk_on and not b._still and not b.down and b.post.is_empty() \
		and not (b.task_name() in ["stagger", "pee", "leave"]) and not _crowd().in_couple(h)

# Room for two that scuffle and two behind them.
func _room(p: Vector3) -> bool:
	var space := (_crowd() as Node3D).get_world_3d().direct_space_state
	var mid := p + Vector3(0, 0.9, 0)
	for k in 8:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, mid + Vector3(1.45, 0, 0).rotated(Vector3.UP, TAU * k / 8.0), 1)).is_empty():
			return false
	return not space.intersect_ray(PhysicsRayQueryParameters3D.create(mid, p - Vector3(0, 0.3, 0), 1)).is_empty()

# [a, b, where] or [].
func _pair() -> Array:
	var crowd := _crowd()
	if crowd == null or not crowd.ready_nav:
		return []
	var pool: Array = crowd.guests.filter(_fit)
	if pool.size() < 2:
		return []
	pool.shuffle()
	pool.sort_custom(func(x: Node, y: Node) -> bool: return int(x.get_node("Brain").meters.aggressive) > int(y.get_node("Brain").meters.aggressive))
	var a: Node3D = pool[_rng.randi() % mini(pool.size(), 4)]
	pool.erase(a)
	pool.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.global_position.distance_squared_to(a.global_position) < y.global_position.distance_squared_to(a.global_position))
	var at: Vector3 = a.global_position
	for i in 40:
		if _room(at):
			return [a, pool[0], at]
		at = crowd.random_point()
	return []

# ---------- the rules (host) ----------

func start(_id: String) -> void:
	var pair := _pair()
	_heroes = [pair[0], pair[1]]
	var at: Vector3 = pair[2]
	for i in 2:
		var h: Node3D = _heroes[i]
		h.set_meta("brawling", true)
		h.get_node("Brain").hold_still(true)
		h.global_position = at + Vector3(-0.55 if i == 0 else 0.55, 0.02, 0)
		h.reset_physics_interpolation()
	_who = [null, null]
	_both = 0.0
	_t = 0.0
	_scene = Scene.new()
	_scene.d = {"a": _heroes[0], "b": _heroes[1], "at": at, "who": [0, 0], "calm": false}
	get_tree().current_scene.add_child(_scene)
	Net.mirror.add(_scene, "res://scripts/jobs/brawl_job.gd", _scene.d)
	_scene.done.connect(_end)
	_spots = []
	for i in 2:
		_spots.append(Hotspot.make(_heroes[i], Vector3(0.8, 1.8, 0.8), Vector3(0, 0.9, 0), _grab.bind(i), HOLD_HINT))
	var title := "Brawl: " + Rooms.words_for(at)
	jobs.active[ID].title = title
	jobs.set_step(ID, "Two of you: hold one each", at)
	Net.flash(null, title + "! Two of you: hold one each", 4.0)

func _free_hands() -> bool:
	return _party().stage == "" and not jobs.busy and not jobs.locked

func _grab(i: int) -> void:
	var p := Net.who()
	if _scene == null or _scene.d.calm or p == null:
		return
	if _who[i] == p:
		_release(i)
		return
	if _who[i] != null or not _free_hands():
		return
	if _who[1 - i] == p:   # nobody holds both
		_release(1 - i)
	_who[i] = p
	_grace[i] = 2.5   # the way round to their back
	_spots[i].hint = LET_HINT
	_send()

# A client's player walked off.
func let_go() -> void:
	for i in 2:
		if _who[i] == Net.who():
			_release(i)

func _release(i: int) -> void:
	if _who[i] == null:
		return
	_who[i] = null
	if _scene != null:
		if i < _spots.size() and is_instance_valid(_spots[i]):
			_spots[i].hint = HOLD_HINT
		_send()

func _send() -> void:
	if _scene._s != null and is_instance_valid(_scene._s):
		_scene.d.x = _scene._s._x   # the scuffle turns: everybody's from the same side
	_scene.d.who = _who.map(func(p: Variant) -> int: return Net.id_of(p) if p != null and is_instance_valid(p) else 0)
	Net.mirror.update(_scene, _scene.d)

func _process(dt: float) -> void:
	if Net.client() or not Net.running or not Net.going:
		return
	var party := _party()
	if party == null:
		return
	if _scene == null:
		_cool -= dt * party.time_k
		random = _cool <= 0.0
		return
	if party.over or party.stage in ["ending", "ambulance", "police"]:
		_drop(true)
		return
	if _scene.d.calm:
		return
	for h: Variant in _heroes:
		if not is_instance_valid(h) or _crowd().is_gone(h):
			_drop(false)
			return
	for i in 2:
		if _who[i] == null:
			continue
		_grace[i] -= dt
		var p: Variant = _who[i]
		if not is_instance_valid(p) or not Net.as_player(p, _free_hands) \
				or (_grace[i] <= 0.0 and (p as Node3D).global_position.distance_to((_heroes[i] as Node3D).global_position) > REACH):
			_release(i)
	var n: int = int(_scene.holds(0)) + int(_scene.holds(1))
	if n > 0:   # party.gd adds the full danger: take part of it back
		var rate: float = party.TASKS[ID][1] * lerpf(party.DRAIN_FROM, 1.0, party.heat(ID)) * party.DRAIN_K[Settings.difficulty] * party.hardness() * party.kid_k()
		party.add("danger", -rate * (ONE if n == 1 else 1.0) * dt * party.time_k)
	_both = _both + dt if n == 2 else 0.0
	if _both >= CALM_T:
		_solve()
		return
	_t += dt * party.time_k
	if _t >= LIMIT * party.patience():
		party.event("too_late")
		Net.flash(null, "They fought it out. Great party.", 4.0)
		_drop(false)

func _solve() -> void:
	_scene.d.calm = true
	Net.mirror.update(_scene, _scene.d)
	_free_spots()
	var party := _party()
	var two := _who.duplicate()
	Net.as_player(two[0], func() -> void: jobs.complete(ID, true))
	for p: Node in two:
		load("res://scripts/acts/trophies.gd").note("brawl", p)
		Net.as_player(p, func() -> void: party.gain_aura(AURA))

func _free_spots() -> void:
	for s: Variant in _spots:
		if is_instance_valid(s):
			s.queue_free()
	_spots = []

# Cut short: the ticket goes, too.
func _drop(ok: bool) -> void:
	var active: bool = jobs.active.has(ID)
	_end()
	if active:
		jobs.complete(ID, ok)

func _end() -> void:
	if _scene == null:
		return
	_free_spots()
	_scene.queue_free()
	_scene = null
	_who = [null, null]
	for h: Variant in _heroes:
		if is_instance_valid(h):
			h.remove_meta("brawling")
			var b: Node = h.get_node_or_null("Brain")
			if b != null:
				b.hold_still(false)
	_heroes = []
	_cool = _rng.randf_range(COOL.x, COOL.y)
	random = false

static func net_make(data: Dictionary) -> Node3D:
	var s := Scene.new()
	s.d = data
	return s

static func net_update(n: Node3D, data: Dictionary) -> void:
	n.d = data

# d: {"a", "b" the fighters, "at", "who": [peer id or 0, ...], "calm", "x": the host's axis at the last change}. The same on every computer; on the holder's own
# one their body is not drawn and they stay behind the fighter until they press a movement key.
class Scene extends Node3D:
	signal done
	const MOVES := ["forward", "back", "left", "right"]
	var d := {}
	var _s: Node = null            # duo.gd Brawl
	var _held := [0, 0]            # who holds, as the scene knows it
	var _avatar: Character = null  # mine
	var _mine := -1                # which one I hold
	var _since := 0.0

	func holds(i: int) -> bool:
		return _s != null and is_instance_valid(_s) and _s.held(i)

	func _ready() -> void:
		if d.a != null and d.b != null:
			_s = Duo.brawl(self, d.a, d.b, d.at)
			_s.finished.connect(func() -> void:
				_s = null
				done.emit())

	func _process(dt: float) -> void:
		if _s == null or not is_instance_valid(_s):
			return
		if d.has("x") and _s.by[0] == null and _s.by[1] == null:
			_s._x = d.x
		for i in 2:
			var id: int = d.who[i]
			if id == _held[i]:
				continue
			if _held[i] != 0:
				_s.release(i)
				if _mine == i:
					_mine = -1
			_held[i] = 0
			if id == 0 or d.calm:
				_held[i] = id
				continue
			var c: Character = _character(id, i)
			if c == null:
				_held[i] = id
				continue
			if not _s.by.has(c):   # (else still stepping back from the other one: next frame)
				_s.hold(i, c)
				if _s.by[i] == c:
					_held[i] = id
		if d.calm:
			_s.calm()
		_keep_me(dt)

	func _character(id: int, i: int) -> Character:
		if id != Net.me():
			var p := Net.player(id)
			return p.get("body") if p != null else null
		var me := Net.local() as Node3D
		if _avatar == null:
			_avatar = Character.new()
			_avatar.setup(Templates.avatar().duplicate(true))
			_avatar.set_meta("net_local", true)
			_avatar.collision_layer = 0
			add_child(_avatar)
			_avatar.visible = false
		_avatar.global_position = me.global_position
		_mine = i
		_since = 0.0
		return _avatar

	func _keep_me(dt: float) -> void:
		var me := Net.local() as Node3D
		if _mine < 0 or me == null or _avatar == null or d.calm:
			return
		_since += dt
		if _since > 0.6 and (Settings.stick != Vector2.ZERO or MOVES.any(func(a: String) -> bool: return Settings.down(a))):
			_mine = -1
			Net.ask("brawl_job", "let_go")
			return
		var at := _avatar.global_position
		me.global_position = me.global_position.lerp(Vector3(at.x, me.global_position.y, at.z), 1.0 - exp(-dt * 8.0))
		var f: Node3D = d.a if _mine == 0 else d.b
		if _since < 1.2 and is_instance_valid(f):
			me.look_at_point(f.global_position + Vector3(0, 1.4, 0), 0.3)
