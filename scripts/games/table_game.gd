# Base of the party table games (pong_game.gd, cage_game.gd): one node per placed table, running in the real world.
# NPCs (full Characters, group "table_players") play all the time; join() puts the player on HUMAN_SEAT and that
# seat's NPC steps aside, leave() gives the seat back.
#
# A subclass overrides:
#   _seats() -> Array                 table-local [Vector3 floor position, Vector3 look-at point] per seat
#   targets(seat) -> Array[Node3D]    the cups `seat` may hit now (origin = base centre, Games.CUP_H high)
#   _begin()                          (re)start a match: reset cups and state. Called by setup() and restart()
#   _tick(dt)                         turn logic: call npc_throw(seat) when an NPC should throw
#   _resolved(seat, cup)              a throw of `seat` ended: cup = the Node3D it sank in, or null (miss)
#   _launched(seat, ball)             a ball just left the seat (effects)
#   _npc_form(seat) -> float          factor on npc_skill
#   needs_bounce                      rage cage: throws bounce on the table first
# The subclass emits game_over(human_won) when a match ends while the player is in (rage cage: always true), and restarts NPC matches itself.
extends Node3D

const Sfx = preload("res://scripts/sfx.gd")

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Ball = preload("res://scripts/games/ball.gd")
const Games = preload("res://scripts/props/games.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const CUP_CATCH := 0.045   # a throw landing this close to a cup's centre sinks
const HUMAN_SEAT := 0
const RIVAL_SEAT := 1      # beer pong: opposite the player; rage cage: the neighbour
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Zone = preload("res://scripts/games/zone.gd")

signal game_over(human_won: bool)
signal message(text: String)   # shown by the minigame HUD while the player is in

var table: Node3D
var size := Vector3(2.4, 0.76, 1.2)
var needs_bounce := false
var npc_skill := 0.35          # chance that an NPC throw goes in
var seats: Array = []          # [world floor position, world look-at]
var npcs: Array = []           # Character per seat
var human := false             # the player holds HUMAN_SEAT
var rng := RandomNumberGenerator.new()

var _player: Node = null       # null in the test menu
var _cam: Camera3D
var _queue: Array = []         # per seat: Array of [action, args...] waiting for the rig to be free
var _pending: Array = []       # per seat: target of the throw being animated, or null
var _flying: Array = []        # per seat: balls in the air
var _gen := 0                  # match number
var _home: Array = []          # per seat: where its NPC should stand
var _regular := {}             # RIVAL_SEAT's own look while a challenger() stands there
var _yes: Node = null          # the player's cheer that is playing
var _said: Node = null         # voice()
var near_miss := INF           # m from the last missed throw to the nearest cup it could have sunk in
var _sunk := 0                 # cheer() calls

# Call once this node and `table_` are in the tree. parent space = world.
func setup(table_: Node3D) -> void:
	table = table_
	rng.randomize()
	size = Catalog.items()[table.get_meta("type")].size
	for s: Array in _seats():
		var p: Vector3 = table.global_transform * (s[0] as Vector3)
		seats.append([p, table.global_transform * (s[1] as Vector3)])
		var c: CharacterBody3D = Character.new()
		c.setup(Templates.random_guest(rng))
		c.name = "Player%d" % npcs.size()
		c.add_to_group("table_players")
		add_child(c)
		c.global_position = p + Vector3(0, 0.05, 0)
		c.face(seats[-1][1])
		c.ball_released.connect(_released.bind(npcs.size()))
		npcs.append(c)
		_queue.append([])
		_pending.append(null)
		_flying.append(0)
		_home.append(p)
	_begin()

func restart() -> void:
	_gen += 1   # balls still in the air belong to the old match: they no longer count
	for i in seats.size():
		_flying[i] = 0
		_queue[i].clear()
		_pending[i] = null
	_begin()

# A guest who challenged the player takes RIVAL_SEAT: its NPC is rebuilt with `template`; {} brings the old one back.
func challenger(template: Dictionary) -> void:
	if template.is_empty():
		if _regular.is_empty():
			return
		template = _regular
		_regular = {}
	elif _regular.is_empty():
		_regular = npcs[RIVAL_SEAT].template
	var old: CharacterBody3D = npcs[RIVAL_SEAT]
	var c: CharacterBody3D = Character.new()
	c.setup(template)
	var nm := old.name
	old.name = "Gone"
	c.name = nm
	c.add_to_group("table_players")
	add_child(c)
	c.global_transform = old.global_transform
	c.ball_released.connect(_released.bind(RIVAL_SEAT))
	for h: Node in old.get_children():   # the job's "join the table" hotspot
		if h.get_script() == Hotspot:
			old.remove_child(h)
			c.add_child(h)
	npcs[RIVAL_SEAT] = c
	if _pending[RIVAL_SEAT] != null:   # the old rig was mid-throw: throw again
		(_queue[RIVAL_SEAT] as Array).push_front(["throw", _pending[RIVAL_SEAT]])
		_pending[RIVAL_SEAT] = null
	old.remove_from_group("table_players")
	old.remove_from_group("characters")
	remove_child(old)
	old.queue_free()

# ---------- overridden ----------

func _seats() -> Array:
	return []

func targets(_seat: int) -> Array:
	return []

func _begin() -> void:
	pass

func _tick(_dt: float) -> void:
	pass

func _resolved(_seat: int, _cup: Node3D) -> void:
	pass

func _launched(_seat: int, _ball: Node3D) -> void:
	pass

func _npc_form(_seat: int) -> float:
	return 1.0

# The player sank one: a "yes!" for every second time, and whenever `always`. Never two at once.
func cheer(always := false) -> void:
	_sunk += 1
	if (not always and _sunk % 2 == 0) or (_yes != null and is_instance_valid(_yes)):
		return
	_yes = Sfx.play_any(self, "yes")

# The player says something: "combo", "shit_talk" or "moan". Goes over a "yes", never over another of these.
func voice(group: String) -> void:
	if not human or (_said != null and is_instance_valid(_said)):
		return
	if _yes != null and is_instance_valid(_yes):
		_yes.queue_free()
	_said = Sfx.play_any(self, group)

# ---------- the player ----------

# player: player.gd, or null in the test menu; cam: the camera the ball leaves from. Restarts the match.
func join(player: Node, cam: Camera3D) -> void:
	human = true
	Zone.clear(table)
	_player = player
	_cam = cam
	var p: Vector3 = seats[HUMAN_SEAT][0]
	var look: Vector3 = seats[HUMAN_SEAT][1]
	var back := (p - look) * Vector3(1, 0, 1)
	back = back.normalized()
	_home[HUMAN_SEAT] = p + back.cross(Vector3.UP) * 0.95 + back * 0.15   # the NPC watches from beside the seat
	if player != null:
		npcs[HUMAN_SEAT].global_position = _home[HUMAN_SEAT] + Vector3(0, 0.05, 0)   # out of the way at once: the player lands there
		player.sit(p, look)
	restart()

func leave() -> void:
	if not human:
		return
	human = false
	if _player != null and is_instance_valid(_player):
		_player.stand()
	_player = null
	_cam = null
	_home[HUMAN_SEAT] = seats[HUMAN_SEAT][0]
	restart()

func is_human(seat: int) -> bool:
	return human and seat == HUMAN_SEAT

# ---------- throwing, drinking ----------

# A throw of `seat` is queued, being animated, or in the air.
func throwing(seat: int) -> bool:
	return int(_flying[seat]) > 0 or _pending[seat] != null or \
		(_queue[seat] as Array).any(func(a: Array) -> bool: return a[0] == "throw")

# Nothing left to do for this seat (no throw, no drink, rig idle).
func idle(seat: int) -> bool:
	if throwing(seat) or not (_queue[seat] as Array).is_empty():
		return false
	return is_human(seat) or not npcs[seat].busy()

func npc_throw(seat: int) -> void:
	var ts := targets(seat)
	if ts.is_empty() or throwing(seat):
		return
	var cup: Node3D = ts[rng.randi() % ts.size()]
	var p := cup.global_position
	if rng.randf() > npc_skill * _npc_form(seat):   # a believable miss: just outside the rim, and not in the cup next to it
		for i in 40:
			p = cup.global_position + Vector3(rng.randf_range(0.07, 0.2 + 0.01 * i), 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
			if cup_at(seat, p) == null:
				break
	(_queue[seat] as Array).append(["throw", p])

# Called by the minigame's aim UI: world point the player's ball goes to.
func human_throw(point: Vector3) -> void:
	if not human or throwing(HUMAN_SEAT):
		return
	if _player != null:   # the ball leaves the hand in the middle of the throw (_released)
		_pending[HUMAN_SEAT] = point
		_player.throw_anim(_released.bind(HUMAN_SEAT))
		return
	var b := _cam.global_basis
	_launch(HUMAN_SEAT, _cam.global_position - b.z * 0.35 + b.x * 0.16 - b.y * 0.12, point)

# The seat drinks a cup (NPC: character.drink_cup, player: drink_anim).
func drink(seat: int) -> void:
	if is_human(seat):
		if _player != null:
			_player.drink_anim("cup")
	else:
		(_queue[seat] as Array).append(["drink"])

func _released(from: Vector3, seat: int) -> void:
	if _pending[seat] == null:
		return
	var p: Vector3 = _pending[seat]
	_pending[seat] = null
	_launch(seat, from, p)

func _launch(seat: int, from: Vector3, point: Vector3) -> void:
	var cup := cup_at(seat, point)
	near_miss = INF
	for c: Node3D in targets(seat):
		near_miss = minf(near_miss, Vector2(c.global_position.x - point.x, c.global_position.z - point.z).length())
	var top := table.global_position.y + size.y
	var to := Vector3(point.x, top + Ball.R, point.z)
	if cup != null:
		to = cup.global_position + Vector3(0, 0.05, 0)
	elif not over_table(point):
		to.y = table.global_position.y + Ball.R
	var ball: Node3D = Ball.new()
	ball.top_y = top
	ball.floor_y = table.global_position.y
	ball.over_table = over_table
	add_child(ball)
	var bounce := Vector3.INF
	if needs_bounce:   # two thirds of the way from the hand, but always on the table
		bounce = from.lerp(to, 0.62)
		var l := table.to_local(bounce)
		bounce = table.to_global(Vector3(clampf(l.x, -size.x / 2 + 0.05, size.x / 2 - 0.05), 0, clampf(l.z, -size.z / 2 + 0.05, size.z / 2 - 0.05)))
		bounce.y = top + Ball.R
	_flying[seat] += 1
	var gen := _gen
	ball.landed.connect(func(_p: Vector3) -> void:
		if gen != _gen:
			ball.fall()
			return
		_flying[seat] -= 1
		var hit: Node3D = cup if cup != null and is_instance_valid(cup) and targets(seat).has(cup) else null
		if hit != null:
			ball.queue_free()
		else:
			ball.fall()
			if human and seat == HUMAN_SEAT:
				Sfx.growl(self)
		_resolved(seat, hit))
	ball.throw(from, to, bounce)
	_launched(seat, ball)

# The cup `seat` would sink in with a ball landing at world point p, or null.
func cup_at(seat: int, p: Vector3) -> Node3D:
	var best: Node3D = null
	var bd := CUP_CATCH
	for c: Node3D in targets(seat):
		var d := Vector2(c.global_position.x - p.x, c.global_position.z - p.z).length()
		if d <= bd:
			bd = d
			best = c
	return best

# Visual only: a copy of `cup` is picked up and glides to the seat (call it before hiding the cup).
func cup_to_seat(cup: Node3D, seat: int) -> void:
	var c := cup.duplicate() as Node3D
	add_child(c)
	c.global_position = cup.global_position
	var to := cup.global_position.lerp(seats[seat][0], 0.8)
	to.y = table.global_position.y + 1.15
	var tw := c.create_tween()
	tw.tween_method(func(u: float) -> void: c.global_position = cup.global_position.lerp(to, u) + Vector3(0, 0.12 * sin(PI * u), 0),
		0.0, 1.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(c.queue_free)

func over_table(p: Vector3) -> bool:
	var l := table.to_local(p)
	return absf(l.x) <= size.x / 2 and absf(l.z) <= size.z / 2

# ---------- per tick ----------

func _physics_process(dt: float) -> void:
	if table == null:
		return
	if not is_instance_valid(table) or not table.is_inside_tree():   # removed in the editor
		queue_free()
		return
	for i in npcs.size():
		_steer(i)
		var q: Array = _queue[i]
		if not q.is_empty() and not npcs[i].busy() and _pending[i] == null and _at_home(i):
			var a: Array = q.pop_front()
			if a[0] == "throw":
				_pending[i] = a[1]
				npcs[i].throw_ball(a[1])
			else:
				npcs[i].drink_cup()
	_tick(dt)

func _at_home(i: int) -> bool:
	var d: Vector3 = _home[i] - npcs[i].global_position
	return Vector2(d.x, d.z).length() < 0.25

# Walk back to the seat after a shove or a seat change; otherwise face the table.
func _steer(i: int) -> void:
	var c: CharacterBody3D = npcs[i]
	var d: Vector3 = _home[i] - c.global_position
	d.y = 0.0
	if d.length() > (0.08 if c.move_dir != Vector3.ZERO else 0.25):
		c.move_dir = d.normalized() * minf(1.1, d.length() * 3.0)
	else:
		c.move_dir = Vector3.ZERO
		if not c.busy():
			c.face(seats[i][1])
