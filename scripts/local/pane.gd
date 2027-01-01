# Local co-op, one player's side (child of Net, `--pane=<port> --pane-n=<1..4>`): this copy of the game is hidden (a window off the
# screen) and joined with the others through Net. macOS stops the drawing of a window nobody can see (DisplayServer.window_can_draw()
# turns false after some seconds), so this node draws by itself: force_draw(), once per step (RATES). It
#   sends that picture (as large as the shell has room for: tall.gd; 320x240 while all look at one) to the shell (shell.gd),
#   turns what the player's phone says into the keys and mouse events a person would make,
#   says which controls fit right now ("layout").
# Messages both ways: u8 kind, u32 length, bytes. Kinds: PICTURE raw RGB8, TEXT one JSON object. The connection gone = the shell is gone: quit.
extends Node

const Tall = preload("res://scripts/local/tall.gd")
const PICTURE := 1
const TEXT := 2
const FAR := Vector2i(-6000, -6000)
const SHADOWS := 1024            # the moon's shadow map: at 320x240 that is plenty and saves a third of the drawing
const REST := 3.0                # pictures a second of players 2.. while all look at player 1's big one
const Trace = preload("res://scripts/local/trace.gd")
const RATES: Array[int] = [60, 30, 20]   # pictures a second, the same for every copy: the shell says which (shell.gd _set_rate())
const RIM := Vector2(0.86, 0.95)   # the stick runs from the second on, until it is back inside the first: a thumb is never quite still
const CATCH_UP := 2              # physics steps in one frame at most: catching up on 8 made a late copy ever later (12 pictures/s)
const CENTRE := Vector2(160, 120)
const LOOK := {"house": 3.5, "aim": 1.8}   # mouse counts per px of the finger: 180 px turn 90 degrees; the far cups are one swipe away
const EVEN := 0.018   # s, twice: looking about is spread over the next pictures. The finger comes in lumps: a third of the pictures got no turn, others two
const STATE_EVERY := 0.1
const SCROLL := 0.8              # px of the chat per px of the finger
# button of the phone -> [action of Settings.KEYS | key | mouse button]
const BUTTONS := {"use": MOUSE_BUTTON_LEFT, "press": MOUSE_BUTTON_LEFT, "punch_l": MOUSE_BUTTON_LEFT, "punch_r": MOUSE_BUTTON_RIGHT, "throw": MOUSE_BUTTON_LEFT, "hold": MOUSE_BUTTON_LEFT}
const ACTIONS := {"smoke": "smoke", "pockets": "bag", "phone": "phone", "dodge_l": "left", "dodge_r": "right", "block": "back", "forward": "forward", "jump": "jump"}
const KEYS := {"pause": KEY_ESCAPE, "back": KEY_ESCAPE, "ok": KEY_ENTER, "up": KEY_UP, "down": KEY_DOWN, "left": KEY_LEFT, "right": KEY_RIGHT,
	"swipe_l": KEY_LEFT, "swipe_r": KEY_RIGHT, "a1": KEY_1, "a2": KEY_2, "a3": KEY_3, "a4": KEY_4}
const GESTURES := ["pocket", "still", "away", "head_l", "head_r", "star", "page_l", "page_r", "close"]
const GAMES := {"dance_a": "dance", "dance_c": "dance", "beer_pong": "aim", "rage_cage": "aim", "door_check": "door", "punchout": "fight", "talk": "talk", "pour": "hold",
	"unclog": "hold", "volume": "volume"}

var port := 0
var number := 1
var crew := 2            # how many play (`--crew=`, shell.gd)
var _tcp := StreamPeerTCP.new()
var _keys := {}          # keycode -> true while down
var _mouse := 0          # button mask
var _look := Vector2.ZERO
var _look_on := Vector2.ZERO   # on its way through _even()
var _look_late := Vector2.ZERO
var _trace: RefCounted
var _cursor := CENTRE    # where the pretend mouse is, for games with a pointer (door check)
var _layout := ""
var _state_t := 0.0
var _draw_t := 0.0
var _draws := RATES[0]
var _shift := 0.0        # ms its pictures still have to come later (< 0: earlier), see _nudge()
var _was_on := false
var _resting := false
var tall := Tall.new()
var _room := Vector2i(320, 240)   # how large the shell wants it
var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _next := PackedByteArray()      # the newest picture, not sent yet
var _texts: Array[PackedByteArray] = []
var _run := true
var _stamps: Array = []             # touches waiting for the next picture: the shell measures the delay
var _shown: Array = []              # ... that the drawn one shows
var _overlap := false               # fetch a picture only right before the next one (_think_overlap)
var _work := 0.0                    # ms per picture, evened out
var _drawn := Vector2i(320, 240)    # how large the drawn one is
var _began := 0                     # us, when this step's work started
var _costs: Array = []              # per picture since the last state: [work ms, draw ms, waiting for the chip ms]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -50          # its keys are down before the games look
	Settings.pane = true
	Settings.pane_n = number
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--crew="):
			crew = int(a.get_slice("=", 1))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(320, 240))
	DisplayServer.window_set_position(FAR)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # nobody sees that window
	Engine.max_physics_steps_per_frame = CATCH_UP
	if _tcp.connect_to_host("127.0.0.1", port) != OK:
		get_tree().quit()
		return
	var until := Time.get_ticks_msec() + 5000
	while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < until:
		OS.delay_msec(5)
		_tcp.poll()
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		get_tree().quit()
		return
	_tcp.set_no_delay(true)
	say({"t": "pane", "n": number, "pid": OS.get_process_id()})
	_thread.start(_send)
	RenderingServer.render_loop_enabled = false
	_set_rate(RATES[0 if crew <= 2 else 1])
	if Trace.folder() != "":
		_trace = Trace.new("p%d" % number)
	RenderingServer.directional_shadow_atlas_set_size(SHADOWS if crew <= 2 else SHADOWS / 2, true)
	get_tree().physics_frame.connect(_begin)
	get_tree().process_frame.connect(_begin)
	add_child(tall)
	Settings.tall = tall
	Net.begun.connect(_lighten)
	_draw_soon()

# What stands or walks under a roof is in the moon's shadow anyway: it need not be drawn into the shadow map, too.
func _lighten() -> void:
	var roots := get_tree().get_nodes_in_group("furniture")
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		roots.append(crowd)
	for r: Node in roots:
		for g: Node in r.find_children("*", "GeometryInstance3D", true, false):
			(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _exit_tree() -> void:
	_run = false
	_wake.post()
	if _thread.is_started():
		_thread.wait_to_finish()
	_tcp.disconnect_from_host()

# ---------- to the shell ----------

# So many pictures a second, and as many steps of movement: every picture shows exactly one step, as in single player. (With 30 steps
# and 60 pictures the ones between were guessed from the speed: at every guest, wall or wobble of the thumb the view jumped 10-20 cm.)
func _set_rate(hz: int) -> void:
	_draws = hz
	_shift = 0.0
	_tick(hz)

func _tick(hz: int) -> void:
	Engine.max_fps = hz
	Engine.physics_ticks_per_second = hz if _draws >= 30 else hz * 2

# The shell wants the pictures a bit later or earlier (shell.gd _aim()): for some pictures the clock, steps and all, runs slower or faster.
func _nudge() -> void:
	if _shift == 0.0:
		return
	var hz := _draws - 1 if _shift > 0.0 else _draws + 1
	var by := 1000.0 / hz - 1000.0 / _draws
	if absf(_shift) < absf(by) * 0.5:
		_shift = 0.0
		_tick(_draws)
		return
	_tick(hz)
	_shift -= by

# At the end of every step (timers come after all nodes and their moved transforms): a touch is seen in the picture of the same step.
func _draw_soon() -> void:
	get_tree().create_timer(0.0, true, false, true).timeout.connect(func() -> void:
		_draw_now()
		_draw_soon())

func _begin() -> void:
	if _began == 0:
		_began = Time.get_ticks_usec()

func _draw_now() -> void:
	_draw_step()
	_began = 0

func _draw_step() -> void:
	_nudge()
	var dt := get_process_delta_time()
	_draw_t += dt
	if _draw_t < 1.0 / _draws - 0.004 or (number > 1 and _resting and _draw_t < 1.0 / REST):
		return
	tall.lens()
	var t0 := Time.get_ticks_usec()
	if _overlap:   # the last one: the chip worked on it while the scripts ran
		_picture()
	var t1 := Time.get_ticks_usec()
	RenderingServer.force_draw(false, _draw_t)
	if _trace != null and Net.local() != null:
		var p := Net.local()
		var e: Vector3 = p.cam.global_position
		_trace.line([Engine.get_physics_frames(), e.x, e.y, e.z, p.rotation.y, p.cam.rotation.x, Settings.stick.length(), _layout, p.cam.fov, int(p.is_on_wall()), p._brake])
	var t2 := Time.get_ticks_usec()
	_draw_t = 0.0 if _draw_t > 2.0 / _draws else maxf(_draw_t - 1.0 / _draws, 0.0)
	_drawn = Vector2i(tall.wide, tall.high)
	_shown.append_array(_stamps)
	_stamps.clear()
	if not _overlap:
		_picture()
	var t3 := Time.get_ticks_usec()
	_costs.append([(t3 - _began) / 1000.0, (t2 - t1) / 1000.0, (t1 - t0 + t3 - t2) / 1000.0])
	_think_overlap(_costs[-1][0])

# Waiting for the chip at once costs a third of a step in which the scripts could run already. When time gets short the picture is
# fetched right before the next one is drawn instead (measured: 95 pictures/s instead of 80, touch to picture the same). With time to
# spare it would only come later.
func _think_overlap(ms: float) -> void:
	if _resting:
		_overlap = false
		return
	_work = lerpf(_work, ms, 0.05)
	var room := 1000.0 / _draws
	if not _overlap and _work > room * 0.7:
		_overlap = true
	elif _overlap and _work < room * 0.4:
		_overlap = false

func _picture() -> void:
	if _drawn != Vector2i(tall.wide, tall.high):   # another size since then: that picture is gone
		return
	var img := get_tree().root.get_texture().get_image()
	if img == null or img.is_empty():
		return
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	_lock.lock()
	_next = img.get_data()
	_next.append(img.get_width() & 255)   # how wide it is, last
	_next.append(img.get_width() >> 8)
	_lock.unlock()
	_wake.post()
	while not _shown.is_empty():
		say({"t": "seen", "at": _shown.pop_front()})

func say(d: Dictionary) -> void:
	_lock.lock()
	_texts.append(JSON.stringify(d).to_utf8_buffer())
	_lock.unlock()
	_wake.post()

func _send() -> void:   # thread: a slow shell never holds up the game
	while _run:
		_wake.wait()
		_lock.lock()
		var pic := _next
		_next = PackedByteArray()
		var texts := _texts
		_texts = []
		_lock.unlock()
		if not pic.is_empty():
			_put(PICTURE, pic)
		for b: PackedByteArray in texts:
			_put(TEXT, b)

func _put(kind: int, b: PackedByteArray) -> void:
	var head := PackedByteArray([kind, 0, 0, 0, 0])
	head.encode_u32(1, b.size())
	if _tcp.put_data(head) != OK or _tcp.put_data(b) != OK:
		_run = false

# ---------- from the phone ----------

func _process(dt: float) -> void:
	_tcp.poll()
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED or not _run:
		OS.kill(OS.get_process_id())   # not quit(): in the middle of loading that waits for ever, and a hidden copy would stay behind
		return
	while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED and _tcp.get_available_bytes() >= 5:
		var head: PackedByteArray = _tcp.get_data(5)[1]
		var d: Variant = JSON.parse_string((_tcp.get_data(head.decode_u32(1))[1] as PackedByteArray).get_string_from_utf8())
		if d is Dictionary:
			_told(d)
	if _layout == "house":
		_even(dt)
	_move_mouse()   # all of a frame's finger movement at once
	if _layout == "house":   # what has not been turned yet waits for the next picture
		_look = _look_late
		_look_late = Vector2.ZERO
	_was_on = _was_on or Net.going
	if _was_on and not Net.on:   # the night is over and this copy is back in the menu: the shell has the lobby
		get_tree().quit()
	_state_t -= dt
	_resting = shared()
	# three and four: the WG board would be unreadable 240 high, its page is drawn as large as on a tall picture
	var large := Vector2i(320, 240) if _resting else (Vector2i(320, 416) if crew > 2 and _open_board() != null else _room)
	tall.set_size(large.x, large.y)
	var now := layout()
	if now != _layout:
		if _layout == "house":
			_look = Vector2.ZERO
			_look_on = Vector2.ZERO
		_layout = now
		let_go()
		_state_t = 0.0
	if _state_t <= 0.0:
		_state_t = STATE_EVERY
		_state()

# Two soft steps one after the other: nothing is lost, it is all there about 0.04 s later.
func _even(dt: float) -> void:
	var k := 1.0 - exp(-dt / EVEN)
	_look_on += _look * k
	_look_late = _look * (1.0 - k)
	_look = _look_on * k
	_look_on -= _look
	if _look_late.length() + _look_on.length() < 0.02:   # the rest at once: it ends
		_look += _look_late + _look_on
		_look_late = Vector2.ZERO
		_look_on = Vector2.ZERO

func _move_mouse() -> void:
	if _look == Vector2.ZERO:
		return
	if _layout == "list":   # the finger drags the chat
		var phone := _module("phone")
		if phone != null and phone.get("open") == true:
			phone._scroll_by(_look.y * SCROLL)
		_look = Vector2.ZERO
		return
	var e := InputEventMouseMotion.new()
	e.relative = _look * float(LOOK.get(_layout, LOOK.house))
	e.screen_relative = e.relative
	e.button_mask = _mouse
	_cursor = (_cursor + _look).clamp(Vector2.ZERO, Vector2(319, 239))
	_send_event(e)
	_look = Vector2.ZERO

func _told(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"b":
			_button(str(d.id), int(d.on) != 0)
		"s":
			var v := Vector2(float(d.x), float(d.y)).limit_length(1.0)
			Settings.stick = v if v.length() > 0.12 else Vector2.ZERO
			_key(Settings.code("run"), v.length() >= (RIM.x if _keys.has(Settings.code("run")) else RIM.y))
		"l":
			_look += Vector2(float(d.x), float(d.y))
		"v":   # the slider: where the finger is = where the knob is
			if is_instance_valid(Feedback.minigame) and Feedback.minigame.has_method("place"):
				Feedback.minigame.place(float(d.x))
		"rate":
			_set_rate(clampi(int(d.hz), 10, 60))
		"nudge":
			_shift = clampf(float(d.ms), -10.0, 10.0)
		"room":
			_room = Vector2i(clampi(int(d.wide), 320, 480), clampi(int(d.high), 240, 440))
		"free":
			let_go()
		"quit":
			get_tree().quit()
	if d.has("at"):
		_stamps.append(d.at)

func _button(id: String, on: bool) -> void:
	if _layout != "house":
		_move_mouse()   # what the finger did before this comes first (a card let go, a throw)
	if BUTTONS.has(id):
		var b: int = BUTTONS[id]
		var bit := 1 << (b - 1)
		if bool(_mouse & bit) == on:
			return
		if on and _mouse == 0:
			_cursor = CENTRE   # looking about moved it, too: a card would be grabbed at the edge, or by a wrong button
		_mouse ^= bit
		var e := InputEventMouseButton.new()
		e.button_index = b as MouseButton
		e.pressed = on
		e.button_mask = _mouse
		_send_event(e)
	elif GESTURES.has(id):
		if on or id == "still":
			_gesture(id, on)
	elif id == "page":
		if on and is_instance_valid(Feedback.minigame) and Feedback.minigame.has_method("other_page"):
			Feedback.minigame.other_page()
	elif ACTIONS.has(id):
		_key(Settings.code(ACTIONS[id]), on)
	elif id == "ok" and (_layout == "talk" or _layout == "watch" and _police()):   # a line or the police film is skipped with the jump key
		_key(Settings.code("jump"), on)
	elif id == "left" and _layout == "list" and get_tree().get_first_node_in_group("pause_menu") == null:   # phone, pockets: back; the pause menu's values keep it
		_key(KEY_ESCAPE, on)
	elif KEYS.has(id):
		_key(KEYS[id], on)

# What is not simply one key: swipes and the like.
func _gesture(id: String, on: bool) -> void:
	match id:
		"pocket":
			var inv := _module("inventory")
			if inv != null and _layout == "house":
				inv.swipe_down()
		"still":   # the finger rests: held down only where something wants it, or to drink / smoke on
			var p := Net.local()
			var n: Node = p.aimed() if on and _layout == "house" and p != null else null
			if not on or n != null and str(n.get("hint")).ends_with("(hold click)") or _taps_drink():
				_button("press", on)
		"away":
			for m: String in ["phone", "inventory"]:
				var n := _module(m)
				if n != null and n.get("open") == true:
					_tap_key(Settings.code("phone" if m == "phone" else "bag"))
					return
			_tap_key(KEY_ESCAPE)
		"head_l", "head_r":
			var side := "punch_l" if id == "head_l" else "punch_r"
			_key(Settings.code("forward"), true)
			_button(side, true)
			_button(side, false)
			_key(Settings.code("forward"), false)
		"star":
			var g: Node = Feedback.minigame
			if is_instance_valid(g) and int(g.get("_stars")) > 0 or is_instance_valid(g) and str(g.get("_phase")) == "me_down":
				_tap_key(Settings.code("jump"))
			else:
				_button("punch_r", true)
				_button("punch_r", false)
		"page_l", "page_r", "close":
			var b := _open_board()
			if b != null:
				if id == "close":
					b.close()
				else:
					b.turn(1 if id == "page_r" else -1)

# A resting finger drinks / smokes on (and may look about meanwhile): not where a job wants the hold.
func _taps_drink() -> bool:
	var p := Net.local()
	if _layout != "house" or p == null or not p.tap_consumes():
		return false
	var n: Node = p.aimed()
	return n == null or not str(n.get("hint")).ends_with("(hold click)")

func _tap_key(code: int) -> void:
	_key(code, true)
	_key(code, false)

# This copy's open WG board (wg_board.gd), or null.
func _open_board() -> Node:
	for n: Node in get_tree().get_nodes_in_group("wg_board"):
		if n.get("open") == true:
			return n
	return null

func _police() -> bool:   # its film is on
	var party := get_tree().get_first_node_in_group("party")
	var police: Node = party.get_node_or_null("police") if party != null else null
	return police != null and is_instance_valid(police.get("_film"))

func _key(code: int, on: bool) -> void:
	if _keys.has(code) == on:
		return
	if on:
		_keys[code] = true
	else:
		_keys.erase(code)
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _send_event(e: InputEventMouse) -> void:
	var at := _cursor + Vector2(tall.left_of(50), tall.top_of(50))   # the games' layer
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()   # in this frame's picture, not the next one's

# The phone is gone, or has other buttons now.
func let_go() -> void:
	Settings.stick = Vector2.ZERO
	_look = Vector2.ZERO
	for code: int in _keys.keys():
		_key(code, false)
	for id: String in BUTTONS:
		_button(id, false)

# ---------- what is going on ----------

func _module(n: String) -> Node:
	var jobs := get_tree().get_first_node_in_group("jobs")
	return jobs.get_node_or_null(n) if jobs != null else null

# Everybody sees the same: group chat and intro, the police film, ending and recap. The shell then shows one big picture.
func shared() -> bool:
	if not Net.going or get_tree().root.has_node("Loading"):   # (the house is the current scene long before the loading screen goes)
		return true
	var party := get_tree().get_first_node_in_group("party")
	return party == null or (party.everybody in ["intro", "ending"] and not party.easy) or _police()

func layout() -> String:
	if Net.local() == null or shared():
		return "watch"
	if get_tree().get_first_node_in_group("pause_menu") != null:
		return "list"
	if is_instance_valid(Feedback.minigame):
		return GAMES.get(Feedback.minigame.id, "hold")
	for m: String in ["phone", "inventory"]:
		var n := _module(m)
		if n != null and n.get("open") == true:
			return "list"
	var quick := get_tree().get_first_node_in_group("quick")
	if quick != null and quick.get("open") == true:   # which night?
		return "list"
	if _open_board() != null:
		return "board"
	return "house"

# Is there something to look at? The quick lobby has no group chat: the shell's film stays until the house is ready.
func _up() -> bool:
	var loading := get_tree().root.has_node("Loading")
	return Net.going and not loading if Settings.quick else Net.going or loading

func _state() -> void:
	var d := {"t": "state", "layout": _layout, "shared": shared(), "up": _up(), "steps": Engine.get_frames_per_second(),
		"ms": [snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1), snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1)]}
	if not _costs.is_empty():
		var sum := [0.0, 0.0, 0.0]
		for c: Array in _costs:
			for k in 3:
				sum[k] += c[k] / _costs.size()
		d["cost"] = [_costs.size(), snappedf(sum[0], 0.1), snappedf(sum[1], 0.1), snappedf(sum[2], 0.1),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), int(_overlap)]
		_costs.clear()
	if _taps_drink():
		d["hold"] = 1
	if is_instance_valid(Feedback.minigame):
		if _layout == "talk":
			d["n"] = Feedback.minigame.choices()   # answers to tap now, 0 = OK goes on
		elif _layout == "volume":
			d["v"] = Feedback.minigame.knob()   # 0..1, where the slider starts
	say(d)
