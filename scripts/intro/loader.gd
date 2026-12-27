# scenes/loading.tscn: from the menu into the night. Loads main.tscn behind the group chat (group_chat.gd) and lets the
# party fill up; nothing counts yet (Jobs asleep, the stage taken, the player frozen). Then, after a key, the intro: the
# attic, the bar, the line outside, and the main character at the shot table; the camera flies into their eyes and the
# opening shot shift begins (door_shift_job.open_night). Any key skips the intro.
# Co-op (Net.running): the chat waits until everybody has loaded and closes by itself after CHAT_AUTO; every computer
# plays its own intro. A client has no door job and only a copy of the crowd: _friend_shots(). The films of acts 1 and 3 are
# the same everywhere and at the same time: the host picks and is the only one to skip (FilmSync).
extends Node

const Pace = preload("res://scripts/pace.gd")
const MAIN := "res://scenes/main.tscn"
const CHAT := "res://scripts/intro/group_chat.gd"
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Acts = preload("res://scripts/acts/acts.gd")
const Daylight = preload("res://scripts/acts/daylight.gd")
const FILMS := {1: ["open_c", "open_d", "open_e"], 3: ["morning_a", "morning_b"]}   # acts 1 and 3 open with one of these, by turns, instead of the intro (acts/films/)
const Together = preload("res://scripts/menu/together.gd")
const PHOTO := Vector3(-1.9, 0.0, 8.6)   # driveway, in front of the garage door
const SETTLE := 3.0        # s the guests get to spread out
const CHAT_MIN := 7.0      # s the chat is up at least
const CHAT_AUTO := 6.0     # co-op: s after everybody is in
const GOLD := Color(1.0, 0.78, 0.2)

var layer := CanvasLayer.new()   # chat, captions, fade
var fade := ColorRect.new()
var chat: Control
var main: Node
var cam := Camera3D.new()
var hero: Node3D
var _t := 0.0
var _skip := false
var _intro := false
var _big: Label
var _small: Label

# Co-op: what the host says about the film. A child of Party: there is no "Acts" yet (Net._run looks there, too).
class FilmSync extends Node:
	const NET := ["net_film", "net_skip"]
	var number := -1
	var skipped := false
	func net_film(n: int) -> void:
		number = n
	func net_skip() -> void:
		skipped = true

func _ready() -> void:
	Acts.prepare()
	layer.layer = 100
	Feedback.layer.visible = false   # its crosshair
	add_child(layer)
	if ResourceLoader.exists(CHAT) and not Settings.quick:
		chat = load(CHAT).new()
		chat.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(chat)
		chat.start({1: "before", 3: "after"}.get(Settings.act, ""))
	if Net.running:
		Net.host_lost.connect(_host_lost)
	fade.color = Color(0, 0, 0, 0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	_run()

func _process(dt: float) -> void:
	_t += minf(dt, 0.1)

func _exit_tree() -> void:
	Feedback.layer.visible = true

func _progress(k: float) -> void:
	if chat != null:
		chat.set_progress(k)

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

func _run() -> void:
	while Pace.progress() < 1.0 or _t < 0.5:   # as a rule the menu had it read long ago
		_progress(0.3 * Pace.progress())
		await get_tree().process_frame
	main = (load(MAIN) as PackedScene).instantiate()
	Daylight.apply(main, Acts.TIMES.get(Settings.act, "night"))
	_progress(0.35)
	await get_tree().process_frame
	await get_tree().process_frame
	var jobs := main.get_node("Jobs")
	var party := main.get_node("Party")
	var player := main.get_node("Player")
	for n: Node in [jobs, party, player]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	player.frozen = true
	await Pace.add_house(main, get_tree(), func(k: float) -> void: _progress(0.35 + 0.45 * k))   # this node stays beside it until the shift begins
	party.take_stage("intro")
	var overlays: Array = jobs.find_children("*", "CanvasLayer", true, false).filter(func(l: CanvasLayer) -> bool: return l.visible)
	for l: CanvasLayer in overlays:   # lists, meters, phone
		l.visible = false
	Daylight.apply(main, Acts.TIMES.get(Settings.act, "night"))   # (the moon is there by now)
	player.show_arms(false)
	add_child(cam)
	var crowd := main.get_node("Crowd")
	_progress(0.8)
	await get_tree().physics_frame
	var client: bool = Net.client()
	var door: Node = jobs.get_node_or_null("door_shift_job")
	var alone: bool = Settings.act in [1, 3]   # an empty house, no guests, no shot shift
	var opening: bool = not client and not Settings.quick and not alone and door.prepare_opening()
	var shots := []
	if opening:
		_place_hero(door, player)
		_line_up(crowd)
		shots = _shots(door, crowd)
	elif client and not Settings.quick and not alone:
		shots = _friend_shots(player)
	# look at every place of the intro behind the chat, so that nothing has to be compiled during it
	cam.current = true
	var from := _t
	for s: Dictionary in shots:
		if s.has("friend"):   # placed when its turn comes
			continue
		for k: float in [0.0, 1.0]:
			_aim(s, k)
			await get_tree().process_frame
			await get_tree().process_frame
	if not Settings.quick and Settings.act != 1:   # (they have no ending)
		await party.get_node("ending").warm()
	while (_t - from < SETTLE or _t < CHAT_MIN) and not Settings.quick and not OS.get_cmdline_user_args().has("--no-chat"):
		_progress(0.8 + 0.2 * minf((_t - from) / SETTLE, 1.0))
		await get_tree().process_frame
	var coop: bool = Net.running
	if coop:
		await _wait_for_all()
	if chat != null and OS.get_cmdline_user_args().has("--no-chat"):   # tests: straight in
		chat.queue_free()
		chat = null
	if chat != null:
		_progress(1.0)
		chat.set_ready()
		if coop:
			await _closed_or_late()
		else:
			await chat.closed
		await _fade_to(1.0, 0.25)
		chat.queue_free()
	party.process_mode = Node.PROCESS_MODE_INHERIT   # the sound comes on
	Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not shots.is_empty():
		await _play_intro(shots, player)
		hero.queue_free()
	var beside := false   # co-op: see below
	if alone and not OS.get_cmdline_user_args().has("--no-film"):
		var films: Array = FILMS[Settings.act]
		var sync: FilmSync = null
		if coop:
			sync = FilmSync.new()
			sync.name = "FilmSync"
			party.add_child(sync)
			await Net.meet("film_in")   # everybody can be told
		var seen: int
		if client:
			while sync.number < 0:
				await get_tree().process_frame
			seen = sync.number
		else:
			seen = Settings.films.get(Settings.act, 0)
			Settings.films[Settings.act] = seen + 1
			Settings.save()
			Net.tell(null, "FilmSync", "net_film", [seen])
		if coop:
			print("film ", films[seen % films.size()])
		beside = await _film(films[seen % films.size()], sync)
		Daylight.apply(main, Acts.TIMES[Settings.act])
		if fade.color.a > 0.0:   # (a seamless film that was not skipped has none)
			_fade_to(0.0, 0.25)
	else:
		fade.color.a = 0.0
	player.cam.current = true
	cam.queue_free()
	player.show_arms(true)
	for l: CanvasLayer in overlays:
		l.visible = true
	if not client:
		for m: Dictionary in crowd.flatmates._mates.values():
			m.b.free_mind()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.frozen = false
	if beside and Net.running:   # the film left everybody in the same spot: side by side, not inside each other
		player.move_and_collide(player.global_basis.x * 0.7 * maxi(Net.roster.keys().find(Net.me()), 0))
	jobs.process_mode = Node.PROCESS_MODE_INHERIT
	party.leave_stage("intro")
	Acts.start_values(main)
	if alone:
		await Net.meet("film")   # the act begins for all at once
		var acts: Node = Acts.new()
		main.add_child(acts)
		acts.begin(main)
	if Settings.pane:
		var board: Node = load("res://scripts/local/wg_board.gd").new()
		board.name = "WgBoard"
		main.add_child(board)
	if Settings.quick:
		var quick: Node = load("res://scripts/local/quick.gd").new()
		quick.name = "Quick"
		main.add_child(quick)
	if opening:
		door.open_night()
	queue_free()

func _place_hero(door: Node, player: Node3D) -> void:
	var s: Dictionary = door._spots()
	var at: Vector3 = s.player
	var to: Vector3 = (s.guest as Vector3) + Vector3(0, 1.4, 0) - (at + Vector3(0, 1.6, 0))
	player.global_position = at + Vector3(0, 0.02, 0)
	player.rotation.y = atan2(-to.x, -to.z)
	player.cam.rotation.x = atan2(to.y, Vector2(to.x, to.z).length())
	hero = Character.new()
	hero.setup(Templates.avatar())
	main.add_child(hero)
	hero.global_position = at + Vector3(0, 0.02, 0)
	hero.face(s.guest)

# ---------- co-op ----------

func _wait_for_all() -> void:
	Net.loaded()
	while not Net.going:
		if chat != null:
			var names: Array[String] = []
			for id: int in Net.roster:
				if id != Net.me() and not Net.roster[id].loaded:
					names.append(str(Net.roster[id].name))
			chat.waiting = "Waiting for " + (", ".join(names) if not names.is_empty() else "the others")
		await get_tree().process_frame
	if chat != null:
		chat.waiting = ""

# Any key as before, at the latest CHAT_AUTO after everybody is in.
func _closed_or_late() -> void:
	var done := [false]
	chat.closed.connect(func() -> void: done[0] = true)
	var from := _t
	while not done[0] and _t - from < CHAT_AUTO:
		await get_tree().process_frame

# The host is gone while loading or in the intro: Net goes back to the menu, this node must not stay behind.
func _host_lost() -> void:
	Together.note = "The host has left"
	queue_free()

# A client's intro: no line and no shot table of its own, so the house, the flatmates' spot and yourself.
func _friend_shots(player: Node3D) -> Array:
	hero = Character.new()
	hero.setup(Templates.avatar())
	main.add_child(hero)
	hero.visible = false
	var attic := Rooms.centre("2:Living room")
	return [
		{"a": attic + Vector3(-3.2, 2.1, 1.6), "b": attic + Vector3(-1.2, 1.9, 1.0), "la": attic + Vector3(1.0, 1.0, -0.6), "lb": attic + Vector3(2.4, 1.1, -0.8),
			"fov": 80.0, "secs": 2.6, "big": "FULL HOUSE", "small": "and it is not even midnight"},
		{"a": PHOTO + Vector3(-1.2, 1.3, 3.0), "b": PHOTO + Vector3(0.5, 1.5, 2.5), "la": PHOTO + Vector3(-0.2, 1.25, 0), "lb": PHOTO + Vector3(0.0, 1.3, 0),
			"fov": 72.0, "secs": 3.0, "big": _mates_line(), "small": "most of them already drinking"},
		{"a": PHOTO, "b": PHOTO, "la": PHOTO, "lb": PHOTO, "fov": 58.0, "secs": 3.0, "big": "AND YOU", "small": "your friend's house, your problem too", "hero": true, "friend": player},
	]

# The hero where the player stands now (the host may have moved them), the camera in front, short of any wall.
func _stand_hero(s: Dictionary, player: Node3D) -> void:
	var at := player.global_position
	var fwd := -player.global_basis.z
	var side := fwd.cross(Vector3.UP)
	var head := at + Vector3(0, 1.5, 0)
	var ray := PhysicsRayQueryParameters3D.create(head, head + fwd * 2.0, 1, [(player as CollisionObject3D).get_rid()])
	var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
	var d := clampf(head.distance_to(hit.position) - 0.2 if not hit.is_empty() else 1.6, 0.5, 1.6)
	hero.global_position = at
	hero.face(at + fwd)
	hero.visible = true
	s.a = at + fwd * d + side * d * 0.4 + Vector3(0, 1.2, 0)
	s.b = at + fwd * d * 0.8 + side * d * 0.15 + Vector3(0, 1.5, 0)
	s.la = at + Vector3(0, 1.35, 0)
	s.lb = at + Vector3(0, 1.55, 0)

func _mates_line() -> String:
	return "%d FLATMATES" % (Net.MATES - Net.count() + 1)

# The seven flatmates in front of the garage, four and three behind, like a band photo.
func _line_up(crowd: Node) -> void:
	var i := 0
	for m: Dictionary in crowd.flatmates._mates.values():
		var back := i >= 4
		var at: Vector3 = crowd.closest(PHOTO + Vector3((i - 5.0) * 0.8 if back else (i - 1.5) * 0.75, 0, -0.75 if back else 0.0))
		m.c.global_position = at + Vector3(0, 0.05, 0)
		m.c.face(at + Vector3(0, 0, 3))
		m.b.walk_to(at, Callable(), at + Vector3(0, 0, 3))
		i += 1

# ---------- the intro ----------

# {"a", "b": camera from / to, "la", "lb": looks at, "fov", "secs", "big", "small"}
func _shots(door: Node, crowd: Node) -> Array:
	var s: Dictionary = door._spots()
	var n: int = door._line.size()
	var at: Vector3 = s.player
	var ax: Vector3 = s.axis               # from the main character towards the guests
	var side := ax.cross(Vector3.UP)
	var end: Vector3 = door._line_place(n - 1)
	var attic := Rooms.centre("2:Living room")
	return [
		{"a": attic + Vector3(-3.2, 2.1, 1.6), "b": attic + Vector3(-1.2, 1.9, 1.0), "la": attic + Vector3(1.0, 1.0, -0.6), "lb": attic + Vector3(2.4, 1.1, -0.8),
			"fov": 80.0, "secs": 2.6, "big": "%d GUESTS" % (crowd.head_count() - n), "small": "and it is not even midnight"},
		{"a": PHOTO + Vector3(-1.2, 1.3, 3.0), "b": PHOTO + Vector3(0.5, 1.5, 2.5), "la": PHOTO + Vector3(-0.2, 1.25, 0), "lb": PHOTO + Vector3(0.0, 1.3, 0),
			"fov": 72.0, "secs": 3.0, "big": _mates_line(), "small": "most of them already drinking"},
		{"a": end + side * 2.2 + Vector3(0, 1.0, 0) + ax * 1.0, "b": at + side * 2.4 + ax * 2.6 + Vector3(0, 1.3, 0), "la": end + Vector3(0, 1.3, 0), "lb": at + ax * 1.5 + Vector3(0, 1.2, 0),
			"fov": 68.0, "secs": 2.8, "big": "%d MORE OUTSIDE" % n, "small": "somebody has to check them"},
		{"a": at + ax * 1.5 + side * 0.9 + Vector3(0, 1.15, 0), "b": at + ax * 1.15 + side * 0.35 + Vector3(0, 1.5, 0), "la": at + Vector3(0, 1.35, 0), "lb": at + Vector3(0, 1.55, 0),
			"fov": 58.0, "secs": 3.0, "big": "AND YOU", "small": "your house, your problem", "hero": true},
	]

func _aim(s: Dictionary, k: float) -> void:
	k = smoothstep(0.0, 1.0, k)
	cam.fov = s.fov
	cam.look_at_from_position((s.a as Vector3).lerp(s.b, k), (s.la as Vector3).lerp(s.lb, k))

func _play_intro(shots: Array, player: Node3D) -> void:
	_intro = true
	_big = _caption(Vector2(0, 168), 30, GOLD)
	_small = _caption(Vector2(0, 206), 8, Color.WHITE)
	for s: Dictionary in shots:
		if _skip:
			break
		_big.text = s.big
		_small.text = s.small
		if s.has("friend"):
			_stand_hero(s, s.friend)
		if s.has("hero"):
			hero.shot()
		_fade_to(0.0, 0.2)
		var t := 0.0
		while t < float(s.secs) and not _skip:
			t += get_process_delta_time()
			_aim(s, minf(t / float(s.secs), 1.0))
			_big.pivot_offset = _big.size * 0.5
			_big.scale = Vector2.ONE * (1.0 + 0.8 * pow(maxf(1.0 - t / 0.18, 0.0), 2.0))   # stamped on
			await get_tree().process_frame
		if not s.has("hero"):
			await _fade_to(1.0, 0.0 if _skip else 0.12)
	_big.queue_free()
	_small.queue_free()
	fade.color.a = 0.0
	# round the head and into the eyes
	var eye: Transform3D = player.cam.global_transform
	var head := eye.origin
	var start := cam.global_position
	var a0 := atan2(start.x - head.x, start.z - head.z)
	var a1 := atan2(eye.basis.z.x, eye.basis.z.z)     # behind the head
	var r0 := Vector2(start.x - head.x, start.z - head.z).length()
	var fov := cam.fov
	var from := cam.global_transform
	var t := 0.0
	while t < 1.5 and not _skip:
		t += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, minf(t / 1.5, 1.0))
		var turn := a0 + angle_difference(a0, a1) * smoothstep(0.0, 0.7, k)
		var r := lerpf(lerpf(r0, 1.3, smoothstep(0.0, 0.5, k)), 0.0, smoothstep(0.55, 1.0, k))
		var p := head + Vector3(sin(turn) * r, lerpf(start.y - head.y, 0.0, k) + 0.15 * sin(PI * k), cos(turn) * r)
		var look := Transform3D(from.basis, p)
		if r > 0.05:
			look = look.looking_at(head + (-eye.basis.z) * lerpf(0.0, 2.0, smoothstep(0.4, 0.9, k)))
		cam.global_transform = Transform3D(Basis(look.basis.get_rotation_quaternion().slerp(eye.basis.get_rotation_quaternion(), smoothstep(0.7, 1.0, k))), p)
		cam.fov = lerpf(fov, player.cam.fov, k)
		hero.visible = r > 0.45
		await get_tree().process_frame
	_intro = false

# A film of the acts (contract in tasks/agent_brief.md): it moves `cam` itself, a key skips it.
func _film(which: String, sync: FilmSync = null) -> bool:   # true: it left the player in its own spot
	var film: Node = load("res://scripts/acts/films/%s.gd" % which).new()
	add_child(film)
	_intro = true
	_big = _caption(Vector2(0, 168), 30, GOLD)
	_small = _caption(Vector2(0, 206), 8, Color.WHITE)
	var over := [false]
	film.finished.connect(func() -> void: over[0] = true)
	film.play(main, cam, func(big: String, small: String) -> void:
		_big.text = big
		_small.text = small, _fade_to)
	while not over[0]:
		if sync != null and Net.client():
			_skip = sync.skipped   # own keys do not count
			sync.skipped = false
		if _skip:
			if sync != null:
				print("film skipped")
			_skip = false
			Net.tell(null, "FilmSync", "net_skip")
			film.skip()
		await get_tree().process_frame
	var seamless: bool = film.get("SEAMLESS") == true
	if seamless:   # it ends in the player's eyes, without a black picture
		var player: Node3D = main.get_node("Player")
		player.global_transform = film.start_at()
		player.cam.rotation = Vector3.ZERO
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
	film.clean_up()
	film.queue_free()
	_big.queue_free()
	_small.queue_free()
	_intro = false
	return seamless

func _caption(at: Vector2, size: int, col: Color) -> Label:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var l := Label.new()
	l.position = at
	l.size = Vector2(320, size + 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if size > 20:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.0))
	l.add_theme_constant_override("outline_size", 6 if size > 20 else 3)
	layer.add_child(l)
	layer.move_child(l, 0)
	return l

func _fade_to(a: float, secs: float) -> Signal:
	if secs <= 0.0:
		fade.color.a = a
		return get_tree().process_frame
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, secs)
	return tw.finished

func _input(e: InputEvent) -> void:
	if not _intro:
		return
	if (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventMouseButton and e.pressed) or (e is InputEventJoypadButton and e.pressed):
		_skip = true
		get_viewport().set_input_as_handled()
