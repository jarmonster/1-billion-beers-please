# Police (party.gd module). The moment danger hits 100 (party.raided) a patrol car arrives, siren on, whatever is going on;
# once it stops party.cops_here is true (the head meter blows up). The officers wait by the car until the player is out of
# games and the stage is free, then walk up. Every visit is a talk: the first time 2 of 3 right answers, later all 3 (aura
# forgives one). Right: event "police_left", they drive off. Wrong: arrest, a short cinematic (Space skips) with a stand-in
# for the player that ends when the car is out of the picture, then ending.show_ending("BUSTED"). While the ambulance is there (ambulance.on_site) they park on the street.
# The driveway around the car is kept empty meanwhile (crowd.keep_clear). No camera of the film is fixed: _find_shot() and
# _find_view() test places against everything solid and against the paths of the shot.
# Co-op: they go to the nearest free player, who answers for everybody; if that one leaves or blacks out, on to the next.
# A wrong answer holds everybody: the host plays the film and sends its camera, every computer shows it.
# Command line (tests): `-- --raid[=s]` danger is full after s s, `--answer=right|wrong` settles the talk without questions.
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Sfx = preload("res://scripts/sfx.gd")
const L = preload("res://scripts/house_layout.gd")
const Rooms = preload("res://scripts/rooms.gd")
const TALK := "res://scripts/minigames/talk.gd"
const TalkStage := preload("res://scripts/party/talk_stage.gd")

const WALK_LIMIT := 25.0    # s, then they are simply next to you
const WALK := 2.0
const PARK := Vector3(-4.0, 0.0, 17.0)   # clear of the driveway table at x -1.35
const IN := [Vector3(-22, 0, 25.0), Vector3(-4, 0, 25.5), PARK]        # bezier, nose first
const OUT := [PARK, Vector3(-4, 0, 25.5), Vector3(3, 0, 25.5)]         # backing out ...
const AWAY := [Vector3(3, 0, 25.5), Vector3(-12, 0, 25.5), Vector3(-30, 0, 25.5)]   # ... and off
const SEATS := [Vector3(-2.5, 0, 16.4), Vector3(-5.4, 0, 16.4)]        # where they get out
const DOOR_AT := Vector3(-2.25, 0, 17.75)                              # beside the rear door, clear of its swing ...
const BACK_SEAT := Vector3(-3.6, 0, 17.5)                              # ... and through the opening
# The same on the street (ambulance in the way): from the east, nose west, the rear door towards the house.
const STREET := Vector3(-9.0, -0.07, 25.5)
const STREET_IN := [Vector3(14, 0, 25.5), Vector3(0, 0, 25.5), STREET]
const STREET_OUT := [STREET, Vector3(-19, 0, 25.5), Vector3(-34, 0, 25.5)]
const STREET_SEATS := [Vector3(-8.2, 0, 24.0), Vector3(-10.2, 0, 24.0)]
# Kept free of people [x0, z0, x1, z1]: around the car during a visit (the table's guest at z 14.85 stays) ...
const YARD := [[-6.7, 13.3, -2.1, 15.6], [-8.6, 15.6, 0.2, 20.7]]
# ... and all that the film sees of the front yard.
const FILM_YARD := [[-8.6, 6.2, 0.0, 20.7], [0.0, 14.85, 8.0, 20.7]]
const FILM_STREET := [[-8.6, 15.0, 0.2, 20.7]]     # (car on the street: only who comes near it)
const ASIDE_T := 2.5        # s they get to step aside before the car turns in
# The film at the car, as for the driveway: from the nose along the east side to the rear door, the second one round the nose.
const WALK_ME := [Vector3(-2.68, 0, 13.9), Vector3(-2.6, 0, 16.6), DOOR_AT]
const WALK_0 := [Vector3(-2.68, 0, 13.15), Vector3(-2.5, 0, 16.7)]
const WALK_1 := [Vector3(-3.4, 0, 14.1), Vector3(-5.3, 0, 14.1), Vector3(-5.6, 0, 14.9), Vector3(-5.4, 0, 16.4)]
const VIEW := Vector3(-0.3, 2.1, 20.2)     # the camera there, if nothing is in the way
const SOLID := 1 | 1 << 11  # walls, furniture, door leaves (open ones, too)
const GATE := AABB(Vector3(-6.2, -1.0, 20.6), Vector3(6.6, 6.0, 0.25))   # the invisible wall at the end of the driveway
const CAR_BIT := 1 << 19    # the parked car, only while _find_view() looks
const NAG := 20.0           # s between two warnings about loud music after a visit ...
const NAG_FOR := 120.0      # ... for this long
const SIT_T := 8.0          # s the officers let a sitting player sit
const NET := ["net_siren", "net_put_away", "net_film", "net_cam", "net_photo"]

const CalmJob := preload("res://scripts/jobs/calm_job.gd")

var party: Node
var visits := 0
var car: Node3D
var officers: Array = []
var on_street := false      # this visit's car is parked on the street
var _visiting := false
var _skip := false
var _cine := false
var _space := false
var _target: Node = null    # co-op: who they are after
var _test := -1.0
var _answer := ""
var _cam: Camera3D          # co-op client: the film's camera ...
var _film: CanvasLayer      # ... and its bars

func setup(p: Node) -> void:
	party = p
	party.limit.connect(func(m: String) -> void:
		if m == "danger":
			visit())
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--raid"):
			_test = float(a.get_slice("=", 1)) if a.contains("=") else 1.0
		elif a.begins_with("--answer="):
			_answer = a.get_slice("=", 1)
	set_process(_test > 0.0)

func _process(dt: float) -> void:
	if not Net.client() and (not Net.running or Net.going):
		_test -= dt
		if _test <= 0.0:
			set_process(false)
			party.add("danger", 200.0)

func _world() -> Node:
	return party.get_parent()

func _jobs() -> Node:
	return get_tree().get_first_node_in_group("jobs")

func _player() -> CharacterBody3D:
	return _target if _target != null and is_instance_valid(_target) else Net.who()

# f with Net.who() = the one they are after.
func _as_target(f: Callable) -> Variant:
	return Net.as_player(_player(), f)

func _flash(text: String, secs := 5.0) -> void:
	Net.flash(null, text, secs)

# Not in a minigame, the shot shift, a table game, or otherwise held.
func _free_to_act(pl: Node = null) -> bool:
	var j := _jobs()
	if pl == null:
		pl = _player()
	return pl != null and (j == null or not Net.as_player(pl, func() -> bool: return j.busy or j.locked)) \
		and not bool(pl.get("_sitting")) and not pl.frozen and pl.get("_mode") != "two"

# Co-op: the one they were after is gone, or their blackout came in between (drunk_fx.gd).
func _lost() -> bool:
	if not Net.running or _ended():
		return false
	return _target == null or not is_instance_valid(_target) or not Net.roster.has(Net.id_of(_target)) \
		or Net.state(_target).stage != "police"

func _drop_target() -> void:
	if _target != null and is_instance_valid(_target) and Net.roster.has(Net.id_of(_target)):
		if Net.state(_target).stage == "police":
			_target.frozen = false
			party.leave_stage("police", _target)
	_target = null
	for c: CharacterBody3D in officers:
		c.move_dir = Vector3.ZERO

func _sleep(secs: float) -> void:
	await get_tree().create_timer(secs, false).timeout

func _ended() -> bool:
	return party.stage == "ending"

# Waits until the player can be talked to; with `claim` also for the stage, taken in the same frame. False: lost (co-op).
func _wait_free(claim := false) -> bool:
	var sat := 0.0
	while not _ended():
		if claim and Net.running:
			if _pick_target():
				return true
		elif _lost():
			return false
		elif _free_to_act() and (not claim or party.take_stage("police")):
			return true
		var j := _jobs()
		for pl: Node in (Net.players() if claim and Net.running else [_player()]):
			if pl != null and bool(pl.get("_sitting")) and not get_tree().paused \
					and not (j != null and Net.as_player(pl, func() -> bool: return j.busy or j.locked)):
				sat += get_process_delta_time()
				if sat > SIT_T and pl.has_method("stand"):
					pl.call("stand")
		await get_tree().process_frame
	return false

# The free player nearest to the officers, whose stage is theirs from now on.
func _pick_target() -> bool:
	var at: Vector3 = officers[0].global_position
	var free: Array = party.free_players().filter(func(p: Node) -> bool: return _free_to_act(p))
	free.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(at) < b.global_position.distance_to(at))
	for p: Node in free:
		if party.take_stage("police", p):
			_target = p
			return true
	return false

func net_put_away() -> void:
	_put_away()

func _put_away() -> void:
	var j := _jobs()
	if j == null:
		return
	for n: String in ["phone", "inventory"]:
		var m: Node = j.get_node_or_null(n)
		if m != null and m.has_method("close"):
			m.call("close")

func visit() -> void:
	if _visiting or _ended():
		return
	_visiting = true
	visits += 1
	_flash("Blue lights outside. The police!", 6.0)
	await _arrive()
	party.cops_here = true
	await _sleep(0.6)
	var crowd := get_tree().get_first_node_in_group("crowd")
	while crowd != null and not bool(crowd.get("ready_nav")) and crowd.is_inside_tree() and int(crowd.get("HEROES")) > 0:
		await _sleep(0.5)
	_get_out()
	_target = null
	var passed: Variant = null
	while passed == null:
		if not await _wait_free(true):   # until then they wait by the car
			return
		passed = await _call_on()
		if _ended():
			return
		if passed == null:
			_drop_target()
	if passed:
		await _goodbye()
	else:
		await _arrest()

# Over to the one whose stage was just taken, and the questions: passed or not, null = lost them (co-op).
func _call_on() -> Variant:
	_as_target(func() -> void: party.easy = true)
	if not await _approach() or not await _wait_free():
		return null
	_as_target(func() -> void: party.easy = false)
	var pl := _player()
	if Net.is_local(pl):
		_put_away()
	else:
		Net.tell(pl, "police", "net_put_away")
	for i in 2:   # the player wandered off in the meantime
		if officers[i].global_position.distance_to(pl.global_position) > 3.5:
			_fade_in(officers[i], i)
	pl.frozen = true
	if Net.running:
		for other: Node in Net.players():
			if other != pl:
				Net.flash(other, "The police are questioning %s" % Net.name_of(pl), 5.0)
	var stage := TalkStage.stage(pl, officers[0])   # in view, and the player stands
	if visits > 1:
		officers[0].set_talking(true)
		_flash("Officer: You again. Better get every answer right.", 3.0)
		await _sleep(2.0)
		officers[0].set_talking(false)
	var passed: Variant = null if _lost() else await _questions()
	TalkStage.release(stage)
	return null if _lost() else passed

# ---------- arriving ----------

func _bezier(c: Array, t: float) -> Vector3:
	return (c[0] as Vector3).lerp(c[1], t).lerp((c[1] as Vector3).lerp(c[2], t), t)

# Calls step(k) every frame for k 0..1; a skipped cinematic jumps to the end.
func _run(secs: float, step: Callable = Callable()) -> void:
	var t := 0.0
	while t < secs and not (_cine and _skip):
		await get_tree().process_frame
		if get_tree().paused:
			continue
		t += get_process_delta_time()
		if step.is_valid():
			step.call(minf(t / secs, 1.0))
	if step.is_valid():
		step.call(1.0)

func _drive(curve: Array, secs: float, reverse := false, ease_k := 0.0) -> void:
	await _run(secs, func(k: float) -> void:
		var u := lerpf(k, 1.0 - (1.0 - k) * (1.0 - k) if ease_k > 0.0 else k * k, absf(ease_k))
		var at := _bezier(curve, u)
		var dir := _bezier(curve, minf(u + 0.01, 1.0)) - _bezier(curve, maxf(u - 0.01, 0.0))
		at.y = -0.07 if at.z > 23.9 else 0.0
		var moved := Vector2(at.x - car.position.x, at.z - car.position.z).length()
		car.position = at
		if reverse:
			dir = -dir
		if dir.length() > 0.001:
			car.rotation.y = atan2(dir.x, dir.z)
		car.get_node("Flasher").roll(-moved if reverse else moved))

func _car_solid(on: bool) -> void:
	for n: Node in car.get_children():
		if n is StaticBody3D:
			(n as StaticBody3D).collision_layer = 1 if on else 0

# Two-tone wail, one loopable period (a whole number of cycles).
static func _make_siren() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.6)
	var b := PackedByteArray()
	b.resize(n * 2)
	var ph := 0.0
	for i in n:
		ph += TAU * (950.0 - 350.0 * cos(TAU * i / n)) / rate
		b.encode_s16(i * 2, int((sin(ph) * 0.7 + sin(ph * 2.0) * 0.2) * 24000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = b
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w

func _siren() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	var wail := Sfx.generated("siren", _make_siren) as AudioStreamWAV
	wail.loop_mode = AudioStreamWAV.LOOP_FORWARD   # the file does not keep it
	wail.loop_end = wail.data.size() / 2
	a.stream = wail
	a.unit_size = 14.0
	a.volume_db = -6.0
	a.process_mode = Node.PROCESS_MODE_ALWAYS   # heard through a full-screen game, too
	a.autoplay = not Settings.own_sound_only()
	car.add_child(a)
	return a

# Co-op client: the siren on the copy of the car (it comes with the mirror a moment later).
func net_siren(secs: float) -> void:
	for i in 120:
		car = _copy("police_car")
		if car != null:
			break
		await get_tree().process_frame
	if car == null:
		return
	var a := _siren()
	await _sleep(secs)
	if is_instance_valid(a):
		a.queue_free()

func _copy(type: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("catalog"):
		var made: Array = n.get_meta("made", [])
		if not n.is_in_group("furniture") and made.size() == 3 and str(made[0]) == type:
			return n
	return null

func _arrive() -> void:
	var amb: Node = party.get_node_or_null("ambulance")
	on_street = amb != null and bool(amb.get("on_site"))
	var curve: Array = STREET_IN if on_street else IN
	car = Catalog.make("police_car")
	car.position = curve[0]
	_world().add_child(car)
	_car_solid(false)
	var siren := _siren()
	if not on_street:   # heard, not seen yet: time to step aside
		car.visible = false
		await _clear_yard(YARD, ASIDE_T)
		car.visible = true
	Net.tell(null, "police", "net_siren", [(0.0 if on_street else ASIDE_T) + 4.5])
	await _drive(curve, 4.5, false, 1.0)
	siren.queue_free()
	_car_solid(Net.players().all(func(p: Node3D) -> bool:
		var d: Vector3 = car.global_basis.inverse() * (p.global_position - car.global_position)
		return absf(d.x) > 1.3 or absf(d.z) > 2.7 or d.y > 2.0))

func _rects(list: Array) -> Array:
	return list.map(func(r: Array) -> PackedVector2Array:
		return PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])]))

# Everybody leaves the place and keeps out of it; after `secs` the last ones simply stand beside it.
func _clear_yard(rects: Array, secs: float) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null:
		return
	crowd.keep_clear(_rects(rects))
	var t := 0.0
	while t < secs and crowd.in_clear():
		await get_tree().process_frame
		if not get_tree().paused:
			t += get_process_delta_time()
	crowd.clear_now()

func _yard_free() -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		crowd.keep_clear([])

func _get_out() -> void:
	var script: GDScript = Templates
	var looks: Array = script.get_script_constant_map().get("POLICE", [])
	var seats: Array = STREET_SEATS if on_street else SEATS
	officers = []
	for i in 2:
		var c: CharacterBody3D = Character.new()
		c.position = seats[i]
		_world().add_child(c)
		c.setup(looks[i] if looks.size() > i else _look_copy(Color(0.08, 0.11, 0.26), Color(0.08, 0.09, 0.14), i))
		c.add_to_group("guests")   # doors open for them
		c.set_meta("police", true)   # (crowd.keep_clear)
		c.face(_player().global_position)
		officers.append(c)

# Fallback / stand-in look: a plain shirt and trousers on one of the fixed templates.
func _look_copy(top: Color, legs: Color, face := 0) -> Dictionary:
	var t: Dictionary = Templates.ALL["NEIGHBOUR" if face == 1 else "HOST"].duplicate()
	t.merge({"top": top, "top2": top.lightened(0.2), "accent": top.darkened(0.3), "legs": legs, "top_style": 0, "leg_style": 0, "belly": 0.0, "build": 1.0}, true)
	return t

func _path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_player().get_world_3d().navigation_map, from, to, true)

# Walks one officer a frame along `path`; true while still under way.
func _follow(c: CharacterBody3D, path: PackedVector3Array) -> bool:
	while path.size() > 0 and Vector2(path[0].x - c.global_position.x, path[0].z - c.global_position.z).length() < 0.25:
		path.remove_at(0)
	if path.is_empty():
		c.move_dir = Vector3.ZERO
		return false
	var d := path[0] - c.global_position
	d.y = 0.0
	c.move_dir = d.normalized() * WALK
	return true

# Both officers walk to the player; after WALK_LIMIT the first one (at least) fades in beside them.
func _approach() -> bool:
	var t := 0.0
	var repath := 0.0
	var paths := [PackedVector3Array(), PackedVector3Array()]
	var there := [false, false]
	while not there[0] and t < WALK_LIMIT:
		await get_tree().physics_frame
		if _lost():
			return false
		var j := _jobs()
		if (j != null and _as_target(func() -> bool: return j.busy)) or get_tree().paused:
			continue
		var dt := get_physics_process_delta_time()
		t += dt
		repath -= dt
		var pl := _player()
		for i in 2:
			var c: CharacterBody3D = officers[i]
			var d := pl.global_position - c.global_position
			there[i] = absf(d.y) < 1.0 and Vector2(d.x, d.z).length() < 1.4 + 0.7 * i
			if there[i]:
				c.move_dir = Vector3.ZERO
				c.face(pl.global_position)
				continue
			if repath <= 0.0:
				paths[i] = _path(c.global_position, pl.global_position)
			var path: PackedVector3Array = paths[i]
			_follow(c, path)
			paths[i] = path
		if repath <= 0.0:
			repath = 0.5
	for i in 2:
		officers[i].move_dir = Vector3.ZERO
		if not there[i]:
			_fade_in(officers[i], i)
	return true

func _fade_in(c: CharacterBody3D, i: int) -> void:
	var pl := _player()
	var map := pl.get_world_3d().navigation_map
	var at := pl.global_position
	for a: float in [0.0, 0.8, -0.8, 1.6, -1.6, 2.4, -2.4, PI]:
		var want := pl.global_position + (-pl.global_basis.z).rotated(Vector3.UP, a + 0.5 * i) * (1.2 + 0.3 * i)
		var q := NavigationServer3D.map_get_closest_point(map, want)
		if Vector2(q.x - want.x, q.z - want.z).length() < 0.3 and absf(q.y - pl.global_position.y) < 0.6:
			at = q
			break
	c.global_position = at
	c.velocity = Vector3.ZERO
	c.face(pl.global_position)
	c.set_ghost(1.0)
	create_tween().tween_method(c.set_ghost, 1.0, 0.0, 0.8)

# ---------- questions ----------

func _questions() -> bool:
	if not ResourceLoader.exists(TALK) or _answer != "":
		if _answer != "":
			await _sleep(1.0)
		return _answer != "wrong"
	var talk = load(TALK)
	var cool: bool = _as_target(party.has_aura)   # settled here: it may fade below the line while they ask
	var need := (2 if visits == 1 else 3) - int(cool)
	var ctx: Dictionary = talk.pick_set("police").duplicate()
	ctx["npc"] = officers[0]
	ctx["name"] = "Officer"
	ctx["stop_on_wrong"] = need == 3
	ctx["time"] = float(ctx.get("time", talk.POLICE_T)) * (1.0 + 0.5 * float(_as_target(party.aura_k)))
	ctx["cool"] = cool
	var g: Node = _jobs().play("talk", ctx, _player())
	while g == null:   # something else got in first: ask after it
		await _sleep(0.5)
		if not await _wait_free():
			return false
		g = _jobs().play("talk", ctx, _player())
	await g.finished
	var res: Dictionary = g.result
	return not res.get("quit", false) and int(res.get("right", 0)) >= need

func _goodbye() -> void:
	var pl := _player()
	party.event("police_left", pl)
	_as_target(func() -> void: party.easy = true)   # the player goes on, the stage stays theirs until the car is gone
	pl.frozen = false
	_flash("Officer: Keep it down. Good night.", 5.0)
	_watch_music()
	var paths := []
	for i in 2:
		paths.append(_path(officers[i].global_position, (STREET_SEATS if on_street else SEATS)[i]))
	var t := 0.0
	var walking := 2
	while walking > 0 and t < 14.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		walking = 0
		for i in 2:
			var path: PackedVector3Array = paths[i]
			if _follow(officers[i], path):
				walking += 1
			paths[i] = path
	for c: CharacterBody3D in officers:
		if c.global_position.distance_to(car.position) > 3.0:   # stuck or too slow: they are just gone
			c.set_ghost(1.0)
		c.queue_free()
	officers = []
	_car_solid(false)
	await _drive_off(3.5, 3.0)
	car.queue_free()
	car = null
	_yard_free()
	if _target == null or is_instance_valid(_target):
		party.leave_stage("police", _target)
	_target = null
	_visiting = false
	if party.raided:   # full again while they were still leaving
		visit()

# After they left: as long as it is still loud, say so every NAG s (danger is back at 100 within two minutes).
func _watch_music() -> void:
	var left := NAG_FOR
	var wait := 6.0
	while left > 0.0:
		await _sleep(1.0)
		if _ended() or party.raided:
			return
		left -= 1.0
		wait -= 1.0
		var jobs := _jobs()
		if wait > 0.0 or jobs == null or (jobs.busy and not Net.running):
			continue
		var snd: Node = party.get_node_or_null("sound")
		if snd == null or snd.nuisance() <= 0.0:
			return
		var loud := []
		for key: String in snd.volume:
			if float(snd.volume[key]) > snd.DANGER_FROM and snd.music(key) >= 0.0:
				loud.append(CalmJob.NAMES[key])
		_flash("Still too loud (%s)! Turn it down to 5 or the police come back." % " and ".join(loud), 5.0)
		wait = NAG

func _drive_off(out_t: float, away_t: float) -> void:
	if on_street:
		await _drive(STREET_OUT, out_t + away_t, false, -1.0)
	else:
		await _drive(OUT, out_t, true, -1.0)
		await _drive(AWAY, away_t, false, -1.0)

# The end of the film: the camera follows the car onto the street, then stays behind until it has left the picture.
func _drive_away(cam: Camera3D) -> void:
	var st := {"out": on_street, "behind": false}   # out of the driveway, camera stays behind
	var follow := func() -> void:
		st.out = st.out or car.position.x > 1.0
		st.behind = st.behind or st.out and car.position.x < (-13.0 if on_street else -1.0)
		if not st.behind:
			cam.look_at(car.position + Vector3(0, 0.8, 0))
			cam.fov = lerpf(cam.fov, 50.0, 0.05)
	get_tree().process_frame.connect(follow)
	await _drive_off(2.6, 1.0 if on_street else 2.2)
	get_tree().process_frame.disconnect(follow)
	var t := 0.0
	while _in_picture(cam) and t < 4.0:   # still to be seen: on down the street, and the camera turns away from it
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		car.position.x -= 14.0 * dt
		cam.global_rotate(Vector3.UP, (1.0 if (cam.global_transform.affine_inverse() * car.position).x > 0.0 else -1.0) * 0.6 * dt)

func _in_picture(cam: Camera3D) -> bool:
	for x: float in [-2.6, 2.6]:
		for y: float in [0.1, 1.7]:
			for z: float in [-1.0, 1.0]:
				if cam.is_position_in_frustum(car.position + Vector3(x, y, z)):
					return true
	return false

# The arrest as a picture for the ending (the newspaper prints it), without the black bars.
func _photo() -> void:
	if DisplayServer.get_name() == "headless":   # (nothing is drawn there, the signal never comes)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img != null and not img.is_empty():
		var bar := img.get_height() / 10
		party.get_node("ending").picture = ImageTexture.create_from_image(img.get_region(Rect2i(0, bar, img.get_width(), img.get_height() - 2 * bar)))

# ---------- arrest cinematic ----------

func _input(e: InputEvent) -> void:
	if _cine and Settings.hit(e, "jump"):
		_skip = true
		get_viewport().set_input_as_handled()

func _still(c: CharacterBody3D, at: Vector3, yaw: float) -> void:
	c.set_physics_process(false)
	c.velocity = Vector3.ZERO
	c.move_dir = Vector3.ZERO
	c.global_position = at
	c.rotation.y = yaw

# Moves characters along their paths (arrays of points) for `secs`, playing the walk.
func _march(who: Array, paths: Array, secs: float, cam: Camera3D, watch: Node3D) -> void:
	var lens := []
	for i in who.size():
		var c: CharacterBody3D = who[i]
		var len := 0.0
		for k in range(1, paths[i].size()):
			len += (paths[i][k] as Vector3).distance_to(paths[i][k - 1])
		lens.append(len)
		c.anim_speed = len / secs / c.model.scale.x
	await _run(secs, func(k: float) -> void:
		for i in who.size():
			var c: CharacterBody3D = who[i]
			var at := _along(paths[i], k)
			var d := _along(paths[i], minf(k + 0.03, 1.0)) - _along(paths[i], minf(k, 0.97))
			c.global_position = at
			if d.length() > 0.001:
				c.rotation.y = atan2(d.x, d.z)
		cam.look_at(watch.global_position + Vector3(0, 1.1, 0)))
	for c: CharacterBody3D in who:
		c.anim_speed = -1.0

# Height of the roof over the back seat, from below (car coordinates; whatever car it is, without its light bar).
func _roof() -> float:
	var low := 3.0
	for m: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		var to := car.global_transform.affine_inverse() * m.global_transform
		if m.mesh == null or not (to * m.get_aabb()).intersects(AABB(Vector3(-0.75, 1.0, -0.8), Vector3(0.7, 2.0, 0.4))):
			continue
		var tris := m.mesh.generate_triangle_mesh()
		if tris == null:
			continue
		var inv := to.affine_inverse()
		for x: float in [-0.68, -0.5, -0.3, -0.1]:
			for z: float in [-0.75, -0.6, -0.45]:
				var hit := tris.intersect_segment(inv * Vector3(x, 1.0, z), inv * Vector3(x, 3.0, z))
				if not hit.is_empty():
					low = minf(low, (to * (hit.position as Vector3)).y)
	return low if low < 3.0 else 1.38

# Bends down (k 0..1) until the head fits under `roof`: knees and back together, the walk goes on.
func _duck(c: CharacterBody3D, k: float, roof: float) -> void:
	var top := lerpf(1.8, minf(1.8, (roof - 0.08) / c.model.scale.y), k)
	var d := 0.0
	var hip := 0.92
	var back := 0.06
	while d < 1.0:   # hips, back (0.58 m) and head (0.3 m) one on the other
		hip = 0.92 - 0.5 * d
		back = 0.06 + 0.95 * d
		if hip + 0.58 * cos(back + 0.1) + 0.3 * cos(back + 0.48 - 0.55 * d) <= top:
			break
		d += 0.04
	c.pose = {"hip": hip, "pz": -0.12 * d, "sp": back, "np": -0.55 * d, "ny": 0.0, "nz": 0.0,
		"l": Vector3(0.1, 0.9, -0.1), "r": Vector3(-0.1, 0.9, -0.1), "fl": Vector3.ZERO, "fr": Vector3.ZERO}

# The point at share k (0..1) of a path.
func _along(path: Array, k: float) -> Vector3:
	var len := 0.0
	for i in range(1, path.size()):
		len += (path[i] as Vector3).distance_to(path[i - 1])
	var left := len * k
	for i in range(1, path.size()):
		var d := (path[i] as Vector3).distance_to(path[i - 1])
		if left <= d:
			return (path[i - 1] as Vector3).lerp(path[i], left / maxf(d, 0.001))
		left -= d
	return path[path.size() - 1]

# ---------- where the camera stands ----------

func _clear_line(a: Vector3, b: Vector3, mask := SOLID) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.hit_from_inside = true
	var space := _player().get_world_3d().direct_space_state
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and GATE.has_point(hit.position):   # nothing to see there: go on behind it
		q.from = (hit.position as Vector3) + (b - a) * minf(0.2 / maxf(absf(b.z - a.z), 0.2), 1.0)
		hit = space.intersect_ray(q)
	return hit.is_empty() and not _soft_hit(a, b)

func _room_for(shape: Shape3D, at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = SOLID
	return _player().get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _room_for_cam(at: Vector3) -> bool:
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	return _room_for(ball, at) and not _soft_hit(at - Vector3(0.2, 0, 0), at + Vector3(0.2, 0, 0)) and not _soft_hit(at - Vector3(0, 0, 0.2), at + Vector3(0, 0, 0.2))

# The floor point under p if somebody can stand there, else INF.
func _stand(p: Vector3) -> Vector3:
	var hit := _player().get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), p - Vector3(0, 0.3, 0), 1))
	if hit.is_empty() or absf(hit.position.y - p.y) > 0.12:
		return Vector3.INF
	var body := CapsuleShape3D.new()
	body.radius = 0.28
	body.height = 1.6
	return hit.position if _room_for(body, hit.position + Vector3(0, 0.98, 0)) else Vector3.INF

# Furniture without a collider (lamps, signs, shelves on the wall) hides people, too: its boxes around `at`.
var _soft: Array[AABB] = []

func _find_soft(at: Vector3, r: float) -> void:
	_soft.clear()
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if not n is Node3D or (n as Node3D).global_position.distance_to(at) > r or not n.is_visible_in_tree() \
				or not n.find_children("*", "StaticBody3D", true, false).is_empty():
			continue
		var box := AABB()
		for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var b := m.global_transform * m.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		if box.size != Vector3.ZERO:
			_soft.append(box)

func _soft_hit(a: Vector3, b: Vector3) -> bool:
	for box: AABB in _soft:
		if box.has_point(a) or box.intersects_segment(a, b):
			return true
	return false

# Is p in the picture (letterbox and a margin off) of a camera at `eye` looking at `to`?
func _in_frame(eye: Vector3, to: Vector3, fov: float, p: Vector3) -> bool:
	var q := Transform3D(Basis.IDENTITY, eye).looking_at(to).affine_inverse() * p
	var t := tan(deg_to_rad(fov * 0.5))
	return q.z < -0.3 and absf(q.y / q.z) < t * 0.78 and absf(q.x / q.z) < t * 1.2

# The first shot at or as near as possible to `at`: {"me", "yaw", "o0", "o1", "cam", "to"}: everybody has room to stand
# and is seen from head to hip. {} = nowhere.
func _find_shot(at: Vector3, yaw: float) -> Dictionary:
	_find_soft(at, 12.0)
	var out := _shot_at(at, yaw)
	if not out.is_empty():
		return out
	var lvl := L.level_at(at.y + 0.1)
	var floors := [lvl]
	if at.y - L.base(lvl) > 0.3 and lvl + 1 < L.LEVELS.size():   # on the stairs: either end
		floors.append(lvl + 1)
	var map := _player().get_world_3d().navigation_map
	var here := NavigationServer3D.map_get_closest_point(map, at)
	var places := []   # [way there, floor point]
	for f: int in floors:
		for r: float in [0.3, 0.6, 0.9, 1.3, 1.8, 2.4, 3.2, 4.2, 5.5, 7.0, 9.0]:
			for k in 12:
				var want := Vector3(at.x, L.base(f), at.z) + Vector3(r, 0, 0).rotated(Vector3.UP, TAU * k / 12.0 + r)
				var q := NavigationServer3D.map_get_closest_point(map, want)
				if Vector2(q.x - want.x, q.z - want.z).length() > 0.35 or absf(q.y - want.y) > 0.3:
					continue
				var way := 0.0
				var path := NavigationServer3D.map_get_path(map, here, q, true)
				for i in range(1, path.size()):
					way += path[i].distance_to(path[i - 1])
				places.append([way, Vector3(q.x, want.y, q.z)])
	places.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for e: Array in places:
		out = _shot_at(e[1], yaw)
		if not out.is_empty():
			return out
	return {}

func _shot_at(p: Vector3, yaw0: float) -> Dictionary:
	var me := _stand(p)
	if me == Vector3.INF:
		return {}
	var best := {}
	var least := INF
	for turn in 8:
		var yaw: float = yaw0 + [0.0, 0.785, -0.785, 1.57, -1.57, 2.356, -2.356, PI][turn]
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		var side := fwd.cross(Vector3.UP)
		var o0 := _stand(me - fwd * 0.6)
		if o0 == Vector3.INF:
			continue
		for v in 3:   # the second officer: in front, or half beside
			var o1 := _stand(me + ([fwd * 1.3 + side * 0.3, fwd * 0.75 + side * 0.85, fwd * 0.75 - side * 0.85][v] as Vector3))
			if o1 == Vector3.INF or not _clear_line(me + Vector3(0, 1.1, 0), o1 + Vector3(0, 1.1, 0)):
				continue
			var cost := 0.15 * turn + 0.25 * v
			if cost >= least:
				continue
			var people := [me, o0, o1]
			var to := me.lerp((o0 + o1) * 0.5, 0.6) + Vector3(0, 1.05, 0)
			for k in 16:
				var dir := fwd.rotated(Vector3.UP, 1.3 + TAU * k / 16.0)
				for far: float in [2.7, 2.3, 1.9]:
					for up: float in [1.65, 2.05]:
						var c := cost + absf(dir.dot(fwd)) + (2.7 - far) * 0.8 + (up - 1.65)
						var eye := Vector3(to.x, me.y + up, to.z) + dir * far
						if c < least and _shows(eye, to, people):
							least = c
							best = {"me": me, "yaw": yaw, "o0": o0, "o1": o1, "cam": eye, "to": to}
	return best

# From `eye` everybody in `people` (floor points) is in the picture from head to hip, nothing and nobody in front of them.
func _shows(eye: Vector3, to: Vector3, people: Array) -> bool:
	for p: Vector3 in people:
		if not _in_frame(eye, to, 65.0, p + Vector3(0, 1.75, 0)) or not _in_frame(eye, to, 65.0, p + Vector3(0, 0.8, 0)):
			return false
		var a := Vector2(eye.x, eye.z)
		var b := Vector2(p.x, p.z)
		for o: Vector3 in people:
			var q := Vector2(o.x, o.z)
			if o != p and q.distance_to(a) < b.distance_to(a) and q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)) < 0.24:
				return false
	var room := Rooms.room_at(eye)
	if not _room_for_cam(eye) or people.any(func(p: Vector3) -> bool: return Rooms.room_at(p) != room):   # (no door may shut in between)
		return false
	for p: Vector3 in people:
		var across := (p - eye).cross(Vector3.UP).normalized() * 0.2
		for q: Vector3 in [Vector3(0, 1.72, 0), Vector3(0, 0.75, 0), Vector3(0, 1.3, 0) + across, Vector3(0, 1.3, 0) - across]:
			if not _clear_line(eye, p + q):
				return false
	return true

# The camera at the car (t: driveway -> where it stands): VIEW, or the place nearest to it that sees the whole way to the
# door and the car driving off, and that nobody drives over.
func _find_view(t: Transform3D, ways: Array) -> Vector3:
	_find_soft(t * VIEW, 16.0)
	var drive := []   # [position, direction] along the way the car takes
	for c: Array in ([STREET_OUT] if on_street else [OUT, AWAY]):
		for k in 9:
			var u := k / 8.0
			drive.append([_bezier(c, u), (_bezier(c, minf(u + 0.05, 1.0)) - _bezier(c, maxf(u - 0.05, 0.0))).normalized()])
	var places := []
	for x: float in [0.0, 0.6, -0.6, 1.2, -1.2, 2.0, 3.0, 4.0]:
		for z: float in [0.0, 0.7, -0.7, 1.4, -1.4, -2.2, -3.0, -4.0, 2.2, 3.0]:
			for y: float in [0.0, 0.35, -0.35, 0.8, 1.3]:   # (up: a taller car)
				places.append(Vector3(x, y, z))
	places.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length() < b.length())
	var best := t * VIEW
	var least := 1 << 30
	for n: Node in car.get_children():
		if n is StaticBody3D:
			(n as StaticBody3D).collision_layer = CAR_BIT
	for p: Vector3 in places:
		var eye: Vector3 = t * (VIEW + p)
		var bad := 0 if _room_for_cam(eye) else 100
		for d: Array in drive:
			if bad >= least:
				break
			var o: Vector3 = eye - d[0]
			var along := absf(o.dot(d[1]))
			if along < 3.0 and absf(o.dot((d[1] as Vector3).cross(Vector3.UP))) < 1.6:
				bad += 50
			if (d[0] as Vector3).distance_to(eye) < 16.0 and not _clear_line(eye, d[0] + Vector3(0, 1.1, 0)):
				bad += 1
		for i in ways.size():
			for k in 7:
				var q := _along(ways[i], k / 6.0)
				for h: float in ([1.72, 1.2, 0.75] if i < 2 else [1.8]):   # the second officer goes round the car: his cap is enough
					if bad < least and not _clear_line(eye, q + Vector3(0, h, 0), SOLID | CAR_BIT):
						bad += 1
		if bad < least:
			least = bad
			best = eye
		if bad == 0:
			break
	_car_solid(false)
	return best

# Nobody between the camera and the three, nor in the camera: whoever is there stands beside it, from one frame to the next.
func _clear_shot(eye: Vector3, people: Array) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null:
		return
	var pts := PackedVector2Array()
	for p: Vector3 in people + [eye]:
		for k in 8:
			pts.append(Vector2(p.x, p.z) + Vector2(0.65, 0).rotated(TAU * k / 8.0))
	crowd.keep_clear([Geometry2D.convex_hull(pts)], L.level_at((people[0] as Vector3).y + 0.1))
	crowd.clear_now(true)

# No HUD, no hands, no bodies of the players: what every computer does before the film (the letterbox, too).
func _film_on() -> CanvasLayer:
	var j := _jobs()
	var hud: Node = j.get_node_or_null("hud") if j != null else null
	if hud != null:   # no meters or hints over the film (the ending keeps it that way)
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		hud.layer.visible = false
	Feedback.layer.visible = false   # the crosshair (ending.gd brings it back)
	for n: Node in get_tree().get_nodes_in_group("thought_bubbles"):
		n.set_process(false)
		n._layer.visible = false
	var pl := Net.local()
	if pl.has_method("show_arms"):
		pl.call("show_arms", false)
	pl.cam.visible = false   # first-person arms and anything carried
	for p: Node in Net.players():
		if p.get("body") != null:
			p.body.visible = false
	return _bars()

func _arrest() -> void:
	var pl := _player()
	if Net.running:
		party.seize("police")   # everybody watches
		for p: Node in Net.players():
			p.frozen = true
		Net.as_player(pl, func() -> void: party.happened.emit("busted", 0.0))
	pl.frozen = true
	_cine = true
	_skip = false
	var yaw := pl.rotation.y + PI   # characters face +z, the player -z
	var at: Vector3 = pl.global_position
	var look: Dictionary = _look_copy(Color(0.45, 0.47, 0.5), Color(0.24, 0.34, 0.54))
	if Net.running:
		look = load("res://scripts/net/looks.gd").look(int(Net.roster[Net.id_of(pl)].look))
	await get_tree().process_frame   # their games are closed now
	await get_tree().process_frame
	Net.tell(null, "police", "net_film", [true])
	var bars := _film_on()
	var me: CharacterBody3D = Character.new()
	me.set_meta("police", true)
	_world().add_child(me)
	me.setup(look)
	for c: CharacterBody3D in officers:
		c.set_ghost(0.0)
	var cam := Camera3D.new()
	cam.fov = 65.0
	add_child(cam)
	cam.current = true
	var door := [0.0]
	var send := func() -> void:
		Net.tell(null, "police", "net_cam", [cam.global_transform, cam.fov, door[0]])
	if Net.running:
		get_tree().process_frame.connect(send)
	var shot := _find_shot(at, yaw)
	if not shot.is_empty():
		yaw = shot.yaw
		_still(me, shot.me, yaw)
		_still(officers[0], shot.o0, yaw)
		_still(officers[1], shot.o1, 0.0)
		officers[1].face(shot.me)
		cam.global_position = shot.cam
		cam.look_at(shot.to)
		_clear_shot(shot.cam, [shot.me, shot.o0, shot.o1])
		officers[0].cuff(me)
		await _run(1.2)
		if not _skip:
			Net.tell(null, "police", "net_photo")
			await _photo()
		await _run(0.4)
		me.set_cuffed(true)
		await _run(1.6)
	else:
		me.set_cuffed(true)

	# lead them to the car (positions as for the driveway, carried over to wherever it stands)
	var flasher: Node = car.get_node("Flasher")
	_car_solid(false)
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:   # the cut: nobody is in the picture there
		crowd.keep_clear(_rects(FILM_STREET if on_street else FILM_YARD))
		crowd.clear_now(not on_street)
	var t := car.transform * Transform3D(Basis(Vector3.UP, PI), PARK).affine_inverse()
	var ways := [WALK_ME, WALK_0, WALK_1].map(func(w: Array) -> Array: return w.map(func(p: Vector3) -> Vector3: return t * p))
	var cast := [me, officers[0], officers[1]]
	for i in 3:
		_still(cast[i], ways[i][0], 0.0)
	cam.fov = 60.0
	cam.global_position = _find_view(t, ways)
	cam.look_at(me.global_position + Vector3(0, 1.1, 0))
	await _march(cast, ways, 3.6, cam, me)
	me.face(me.global_position + t.basis * Vector3(-1, 0, 0))
	var roof := _roof()
	await _run(0.7, func(k: float) -> void:
		door[0] = k
		flasher.set_door(k)
		_duck(me, smoothstep(0.3, 1.0, k), roof))
	await _march([me], [[me.global_position, t * BACK_SEAT]], 1.1, cam, me)
	me.visible = false
	await _run(0.6, func(k: float) -> void:
		door[0] = 1.0 - k
		flasher.set_door(1.0 - k))
	await _run(0.3)
	for c: CharacterBody3D in officers:
		c.visible = false
	await _run(0.6)
	_cine = false   # Space gets here at most: they always drive off before the ending
	bars.get_node("Skip").visible = false
	await _drive_away(cam)
	bars.queue_free()
	for c: CharacterBody3D in officers:
		c.queue_free()
	officers = []
	me.queue_free()
	car.visible = false
	flasher.on = false
	if Net.running:
		get_tree().process_frame.disconnect(send)
		Net.tell(null, "police", "net_film", [false])
	party.leave_stage("police")
	party.get_node("ending").show_ending("BUSTED")

# Co-op client: the host's film, seen through the host's camera (the people and the car come with the mirror).
func net_film(on: bool) -> void:
	if not on:
		if _film != null:
			_film.queue_free()
		_film = null
		return
	get_tree().call_group("pause_menu", "queue_free")
	_film = _film_on()
	_film.get_node("Skip").visible = false
	_cam = Camera3D.new()
	add_child(_cam)
	_cam.global_transform = Net.local().cam.global_transform
	_cam.current = true

func net_cam(xf: Transform3D, fov: float, door: float) -> void:
	if _cam == null:
		return
	_cam.global_transform = xf
	_cam.fov = fov
	var c := _copy("police_car")
	if c != null:
		c.get_node("Flasher").set_door(door)

func net_photo() -> void:
	_photo()

# Letterbox + skip hint.
func _bars() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 30
	add_child(layer)
	for y: float in [0.0, 216.0]:
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.position = Vector2(0, y)
		r.size = Vector2(320, 24)
		layer.add_child(r)
	var l := Label.new()
	l.name = "Skip"
	l.text = "%s: skip" % Settings.pad(Settings.key_name("jump"), "Press on")
	l.position = Vector2(198, 224)
	l.size = Vector2(118, 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.add_theme_font_size_override("font_size", 8)
	l.modulate = Color(0.6, 0.6, 0.6)
	layer.add_child(l)
	return layer
