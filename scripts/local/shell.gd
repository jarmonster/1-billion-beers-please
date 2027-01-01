# Local co-op: the one window everybody looks at (scenes/local.tscn). It has no house of its own: it lets the phones in
# (pad_server.gd, QR code; the lobby is shell_lobby.gd), starts one hidden copy of the game per player (pane.gd), shows their
# pictures next to each other, or one big one when all see the same (shell_night.gd), and passes the phones' touches on.
# Tests: `-- --windowed --stats[=60]` prints fps, the longest gap per second and the delay from touch to picture (and quits after 60 s of play).
extends Control

const PadServer = preload("res://scripts/local/pad_server.gd")
const Qr = preload("res://scripts/local/qr.gd")
const Pane = preload("res://scripts/local/pane.gd")
const Lobby = preload("res://scripts/local/shell_lobby.gd")
const Night = preload("res://scripts/local/shell_night.gd")
const Together = preload("res://scripts/menu/together.gd")
const MENU := "res://scenes/menu.tscn"
const NET_PORT := 24652         # not Net's own: an online night may run beside it
const PLACES := 4            # in the lobby; a night starts with those who are there, two at least
const HIDE := "res://data/local/hide.dylib"   # Mac: keeps the copies in the background (tasks/local/hide.m)
const FPS := 60
const LOOK_AROUND := 2.0        # s between two looks at the network
const START_MOST := 90.0        # s a copy may take until its first picture
const Trace = preload("res://scripts/local/trace.gd")
const RATES: Array[int] = [60, 30, 20]   # pictures a second, the same for all (_set_rate())
const ROOM_60 := 22.0           # ms of work per picture up to which 60 is tried (at 30 the chip idles along: 18 there was 13 at 60) ...
const ROOM_30 := 34.0           # ... and 30, coming from 20
# Copies and screen have clocks of their own: when a picture came in just when the window took it, one was shown twice and the next
# one never, again and again. So every copy is moved until its pictures come so many ms before (the first and last copy; the others between).
const AIM: Array[float] = [7.0, 10.0]   # not all at once: they share the chip
const AIM_OFF := 3.0            # ms that are left alone: a picture is never exactly on time
const AIM_EVERY := 45           # pictures between two looks; two have to say the same: a copy is late for a second now and then
const WAIT_MOST := 90           # refreshes in a row one picture may lie in wait: every one is shown a refresh later meanwhile
const START_WAIT := 1.0         # s the boss's START waits for a READY that is pressed in the same instant

# One hidden copy: its process, connection and newest picture. The thread reads, so a picture never waits for the window's next frame.
class Copy extends RefCounted:
	var n := 0
	var pid := 0
	var tcp: StreamPeerTCP
	var thread := Thread.new()
	var lock := Mutex.new()
	var io := Mutex.new()   # the socket is used by both threads: a failed write closes it under the reader's feet
	var run := true
	var pics: Array[PackedByteArray] = []   # not shown yet. Two came between two refreshes: the second waits for the next one, which may get none
	var waits := 0
	var texts: Array[Dictionary] = []
	var tex: ImageTexture
	var state := {}
	var room := Vector2i.ZERO   # how large its picture was asked to be
	var got := 0            # pictures this second
	var gap := 0            # longest wait between two of them, us
	var last := 0
	var ages := Vector2.ZERO   # how long its pictures lay there, as angles (0 = 16.7 ms), summed up
	var aged := 0
	var off := 0.0
	func read() -> void:
		while run:
			io.lock()
			tcp.poll()
			if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
				io.unlock()
				return
			if tcp.get_available_bytes() < 5:
				io.unlock()
				OS.delay_usec(500)
				continue
			var head: PackedByteArray = tcp.get_data(5)[1]
			var b := PackedByteArray()
			if head.size() == 5:
				b = tcp.get_data(head.decode_u32(1))[1]
			io.unlock()
			if head.size() < 5:
				return
			lock.lock()
			if head[0] == 1:
				pics.append(b)
				if pics.size() > 2:
					pics.pop_front()
				got += 1
				var now := Time.get_ticks_usec()
				if last > 0:
					gap = maxi(gap, now - last)
				last = now
			else:
				var d: Variant = JSON.parse_string(b.get_string_from_utf8())
				if d is Dictionary:
					texts.append(d)
			lock.unlock()
	func tell(d: Dictionary) -> void:
		if tcp == null:
			return
		var b := JSON.stringify(d).to_utf8_buffer()
		var head := PackedByteArray([2, 0, 0, 0, 0])
		head.encode_u32(1, b.size())
		io.lock()
		if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			tcp.put_data(head + b)
		io.unlock()
	func end() -> void:   # the process first, the socket last: a copy that sees it close would complain
		tell({"t": "quit"})
		run = false
		if thread.is_started():
			thread.wait_to_finish()
		if pid > 0 and OS.is_process_running(pid):
			OS.kill(pid)
		if tcp != null:
			tcp.disconnect_from_host()

var pads: Node
var copies := {}            # place -> Copy
var ready_ := {}            # place -> true: pressed READY
const QUICK := 3   # the "level" that is the quick lobby
var level := 1
var started := false
var places := PLACES         # during a night: how many play it
var _asked := 0.0            # the boss pressed START: for so long it counts
var note := ""              # what the lobby has to say about the last night
var asking := false         # "End the night?"
var night_names := {}       # place -> name, as the night began
var qr: Array = []          # [address, ImageTexture], the likeliest first
var _lobby: Lobby
var _night: Night
var _door := TCPServer.new()   # the copies ring here
var _addresses: Array[String] = []
var _look_t := 0.0
var _serving := false
var _sent := ""                 # the last "lobby" message to the phones
var _night_t := 0.0
var _stats := false
var _trace: RefCounted   # trace.gd
var film := ""             # tests: `--film=a` shows this one while the copies load (house_film.gd)
var _stats_for := 0.0
var _stats_t := 0.0
var _delays: Array[float] = []
var _played := 0.0
var _lobby_t := 0.0
var _was := []
var _rate := 1               # where in RATES
var _slow_t := 0.0           # s somebody has been too slow for it
var _easy_t := 0.0           # s everybody has had room for the next faster one
var _new_t := 0.0            # s until the copies' counters show the new rate
var _wait_t := 0.0           # s until that may be tried again
var _wait := 10.0

func _ready() -> void:
	var w := get_window()
	_was = [w.content_scale_mode, w.mode, Engine.max_fps]
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_NEAREST
	Fried.visible = false        # the copies' pictures have it already
	w.disable_3d = true
	Engine.max_fps = FPS
	if Trace.folder() != "":
		_trace = Trace.new("shell")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--film="):
			film = a.trim_prefix("--film=")
		if a.begins_with("--stats"):
			_stats = true
			_stats_for = float(a.get_slice("=", 1)) if "=" in a else 0.0
	if not OS.get_cmdline_user_args().has("--windowed"):
		w.mode = Window.MODE_FULLSCREEN
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pads = PadServer.new()
	pads.places = PLACES
	add_child(pads)
	pads.told.connect(_told)
	pads.came.connect(func(_p: int) -> void: _sent = "")
	pads.went.connect(func(p: int) -> void:
		ready_.erase(p)
		if copies.has(p):
			copies[p].tell({"t": "free"}))
	_look_around()
	_open_lobby()

# The network may change while the lobby is open (hotspot joined, Wi-Fi switched).
func _look_around() -> void:
	_look_t = LOOK_AROUND
	if not _serving:
		var why: String = pads.start()
		_serving = why == ""
		if not _serving:
			note = why
	var now := PadServer.addresses()
	if now == _addresses:
		return
	_addresses = now
	qr.clear()
	for a: String in now.slice(0, 2):
		qr.append([a, ImageTexture.create_from_image(Qr.image(a))])
		print("local: phones open ", a)

func _open_lobby() -> void:
	_lobby = Lobby.new()
	add_child(_lobby)
	_lobby.setup(self)

func _exit_tree() -> void:
	print("local: lobby closed")
	_end_copies()
	var w := get_window()
	w.content_scale_mode = _was[0]
	w.mode = _was[1]
	w.disable_3d = false
	Fried.visible = true
	Engine.max_fps = _was[2]
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE

# Back to the menu's TOGETHER page (a note makes the menu go there instead of booting).
func _leave() -> void:
	print("local: Esc, back to the menu")
	Together.note = " "
	get_tree().scene_changed.connect(_at_together, CONNECT_ONE_SHOT)
	get_tree().change_scene_to_file(MENU)

static func _at_together() -> void:
	var menu: Node = (Engine.get_main_loop() as SceneTree).current_scene
	menu.together.say("")
	menu.fade.color.a = 0.0

func _input(e: InputEvent) -> void:   # nobody plays with these; the night ends only after a question: a cat may sit on the keyboard
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var key: Key = (e as InputEventKey).keycode
	if not started:
		if key == KEY_ESCAPE:
			_leave()
		elif key == KEY_H:
			_lobby.help = not _lobby.help
	elif key == KEY_ESCAPE:
		asking = not asking
	elif asking and key in [KEY_ENTER, KEY_KP_ENTER]:
		_end_night("")

# ---------- the phones ----------

func _told(place: int, d: Dictionary) -> void:
	match str(d.get("t", "")):
		"":
			return
		"hi":   # name or look changed
			pads.phones[place].name = Settings.clean_name(str(d.get("name", "")))
			pads.phones[place].look = int(d.get("look", 0))
		"lobby":
			if started:
				return
			if d.has("name"):
				pads.phones[place].name = Settings.clean_name(str(d.name))
			if d.has("look"):
				pads.phones[place].look = int(d.look)
			var boss: int = pads.boss()
			if place == boss and d.has("level"):
				level = clampi(int(d.level), 0, QUICK)
			if place == boss and d.has("acts"):
				Settings.acts = int(d.acts) == 1
				Settings.save()
			if d.has("ready"):
				ready_[place] = bool(d.ready)
			if place != boss or int(d.get("start", 0)) != 1:
				return
			ready_[place] = true
			# started by _process(): not while pad_server.gd is going through the phones (they change places), and the others'
			# READY of the same instant may still be on the way
			_asked = START_WAIT
		_:
			if not copies.has(place):
				return
			d["at"] = Time.get_ticks_usec()
			if _trace != null:
				_trace.line(["t", place, d.t, d.get("x", 0.0), d.get("y", 0.0), d.get("ts", 0.0)])
			copies[place].tell(d)
			if _together() and d.t == "b":   # one big picture: whoever presses on does it for all
				for i: int in copies:
					if i != place:
						copies[i].tell({"t": "b", "id": d.id, "on": d.on})

# Two at least, and everybody who is there has pressed READY.
func all_ready() -> bool:
	var here: Array = pads.here()
	return here.size() >= 2 and here.all(func(i: int) -> bool: return ready_.get(i, false))

# ---------- the copies ----------

func _start() -> void:
	if started or not all_ready():
		return
	_asked = 0.0
	note = ""
	if _door.listen(0, "127.0.0.1") != OK:
		note = "The night cannot start"
		return
	started = true
	_night_t = 0.0
	_rate = 0 if pads.here().size() == 2 else 1   # as pane.gd starts
	_slow_t = 0.0
	_easy_t = 0.0
	_wait_t = 0.0
	_wait = 10.0
	_lobby.queue_free()
	_lobby = null
	if not OS.get_cmdline_user_args().has("--windowed"):
		Settings.mouse_mode = Input.MOUSE_MODE_HIDDEN
	night_names.clear()
	var here: Array = pads.here()
	places = here.size()
	pads.seat(here)   # numbered 1..n: copy 1 is the host and has the big picture
	ready_.clear()
	for i in range(1, places + 1):
		var p: Dictionary = pads.phones.get(i, {})
		night_names[i] = p.name if p.get("name", "") != "" else "Player %d" % i
		var c := Copy.new()
		c.n = i
		c.pid = _launch(i, _door.get_local_port())
		copies[i] = c
	_night = Night.new()
	add_child(_night)
	_night.setup(self)

# Back to the lobby, everybody still in, nobody ready.
func _end_night(why: String) -> void:
	_end_copies()
	note = why
	asking = false
	ready_.clear()
	_night.free()   # at once: it must not draw another frame with the lobby's four places
	_night = null
	_asked = 0.0
	places = PLACES
	pads.places = PLACES
	pads.locked = false
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in range(1, PLACES + 1):
		pads.layout(i, "lobby")
	_open_lobby()

func _launch(i: int, port: int) -> int:
	var p: Dictionary = pads.phones.get(i, {"name": "", "look": i})
	var args := PackedStringArray(["--resolution", "320x240", "--position", "%d,%d" % [Pane.FAR.x, Pane.FAR.y]])
	if OS.has_feature("editor"):
		args.append_array(["--path", ProjectSettings.globalize_path("res://")])
	args.append_array(["--", "--pane=%d" % port, "--pane-n=%d" % i, "--port=%d" % NET_PORT, "--difficulty=%d" % (1 if level == QUICK else level),
		"--name=" + night_names[i], "--look=%d" % p.look, "--acts=%d" % int(Settings.acts)])
	if AudioServer.get_driver_name() == "Dummy":   # quiet tests
		args = PackedStringArray(["--audio-driver", "Dummy"]) + args
	args.append("--host=%d" % places if i == 1 else "--join=127.0.0.1")
	args.append("--crew=%d" % places)
	if _trace != null:
		args.append("--trace=" + Trace.folder())
	if level == QUICK:
		args.append("--quick")
	if _stats:
		args.append("--net-log")
		for a: String in OS.get_cmdline_user_args():   # tests: forced scenes
			if ["--act-secs", "--end", "--raid", "--open", "--job", "--fight", "--meters", "--ambulance", "--blackout"].any(func(k: String) -> bool: return a.begins_with(k)):
				args.append(a)
	# its own user:// : no shared settings, records or log file
	var home := OS.get_user_data_dir().path_join("pane%d" % i)
	DirAccess.make_dir_recursive_absolute(home)
	var was := {}
	var env := {"HOME": home, "APPDATA": home}
	if OS.has_feature("macos") and FileAccess.file_exists(HIDE):
		var at := OS.get_user_data_dir().path_join("hide.dylib")   # a real file: in the finished game it lies in the package
		var bytes := FileAccess.get_file_as_bytes(HIDE)
		if FileAccess.get_file_as_bytes(at) != bytes:   # never while the first copy may still be loading it: that kills it
			var f := FileAccess.open(at, FileAccess.WRITE)
			f.store_buffer(bytes)
			f.close()
		env["DYLD_INSERT_LIBRARIES"] = at
	for v: String in env:
		was[v] = OS.get_environment(v) if OS.has_environment(v) else null
		OS.set_environment(v, env[v])
	var pid := OS.create_process(OS.get_executable_path(), args)
	for v: String in was:
		if was[v] == null:
			OS.unset_environment(v)
		else:
			OS.set_environment(v, was[v])
	print("local: player %d is process %d" % [i, pid])
	return pid

func _end_copies() -> void:
	for c: Copy in copies.values():
		c.end()
	copies.clear()
	_door.stop()
	started = false

# Player 1 sees what everybody should see (pane.gd shared()): one big picture, theirs.
func _together() -> bool:
	return not copies.is_empty() and copies.has(1) and copies[1].state.get("shared", true)

func _process(dt: float) -> void:
	if not started:
		_look_t -= dt
		if _look_t <= 0.0:
			_look_around()
		if _asked > 0.0:
			_asked -= dt
			if all_ready():
				_start()
		if _stats:
			_lobby_t += dt
			for a: String in OS.get_cmdline_user_args():
				if a.begins_with("--lobby-shot=") and _lobby_t > 9.0:
					get_viewport().get_texture().get_image().save_png(a.trim_prefix("--lobby-shot="))
					get_tree().quit()
	while _door.is_listening() and _door.is_connection_available():
		_welcome(_door.take_connection())
	var news := ["r"]
	for i: int in copies:
		var c: Copy = copies[i]
		c.lock.lock()
		var age := Time.get_ticks_usec() - c.last
		var pic := PackedByteArray()
		var took := 0
		if not c.pics.is_empty():
			pic = c.pics.pop_front()
			took = 1
		c.waits = 0 if c.pics.is_empty() else c.waits + 1
		if c.waits > WAIT_MOST:
			pic = c.pics.pop_front()
			took = 2
			c.waits = 0
		news.append(took)
		var texts := c.texts
		c.texts = []
		c.lock.unlock()
		if c.tcp != null and c.room != _night.room():
			c.room = _night.room()
			c.tell({"t": "room", "wide": c.room.x, "high": c.room.y})
		if pic.size() > 2:
			var wide := pic.decode_u16(pic.size() - 2)
			pic.resize(pic.size() - 2)
			_night.dirty = true
			_aim(c, age / 1000.0)
			if _stats and c.tex == null:
				print("local: player %d shows a picture after %.0f s" % [i, _night_t])
			var img := Image.create_from_data(wide, pic.size() / (wide * 3), false, Image.FORMAT_RGB8, pic)
			if c.tex == null or Vector2i(c.tex.get_size()) != img.get_size():
				c.tex = ImageTexture.create_from_image(img)
			else:
				c.tex.update(img)
		for d: Dictionary in texts:
			if d.t == "state":
				c.state = d
				pads.layout(i, d.layout, int(d.get("n", -1)), d.has("hold"))
			elif d.t == "seen":
				_delays.append((Time.get_ticks_usec() - float(d.at)) / 1000.0)
	if started and _trace != null:
		_trace.line(news)
	if started:
		_watch(dt)
	if started:
		_think_rate(dt)
	_tell_lobby()
	if _stats:
		_measure(dt)

# See AIM.
func _aim(c: Copy, age: float) -> void:
	if _together() or _new_t > 0.0:
		c.ages = Vector2.ZERO
		c.aged = 0
		return
	var ms := 1000.0 / FPS
	c.aged += 1
	if c.aged > 0:
		c.ages += Vector2.from_angle(age / ms * TAU)
	if c.aged < AIM_EVERY:
		return
	var is_ := fposmod(c.ages.angle() / TAU, 1.0) * ms
	var want := lerpf(AIM[0], AIM[1], (c.n - 1.0) / maxf(places - 1.0, 1.0))
	var off := wrapf(is_ - want, -ms * 0.5, ms * 0.5)   # > 0: too early
	c.ages = Vector2.ZERO
	c.aged = 0
	if _trace != null:
		_trace.line(["a", c.n, is_, off])
	if absf(off) > AIM_OFF and absf(wrapf(off - c.off, -ms * 0.5, ms * 0.5)) < 2.0:
		c.tell({"t": "nudge", "ms": off})
		c.aged = -AIM_EVERY / 2   # it takes a moment to get there
		off = 0.0
	c.off = off

# One rate for all: a copy that runs faster than the others takes the chip's time from the slowest (the first: it moves the crowd, too).
# An even 30 is what counts, but one hitch (the counters show it for a second) is no reason to leave 60. 60 only when everybody has clear room, and not again soon if that did not last.
func _think_rate(dt: float) -> void:
	_wait_t = maxf(_wait_t - dt, 0.0)
	_new_t = maxf(_new_t - dt, 0.0)
	if _together() or _new_t > 0.0:   # loading, films: only one draws
		_slow_t = 0.0
		_easy_t = 0.0
		return
	var slow := false
	var easy := _rate > 0 and _wait_t <= 0.0
	for c: Copy in copies.values():
		slow = slow or float(c.state.get("steps", 0)) < RATES[_rate] * 0.87
		var cost: Array = c.state.get("cost", [])
		if cost.is_empty() or float(cost[1]) > (ROOM_60 if _rate == 1 else ROOM_30):
			easy = false
	_slow_t = _slow_t + dt if slow else 0.0
	_easy_t = _easy_t + dt if easy else maxf(_easy_t - dt * 3.0, 0.0)   # (one busy moment does not start it all over)
	if _slow_t > (2.2 if _rate == 0 else 4.0) and _rate < RATES.size() - 1:
		_set_rate(_rate + 1)
		_wait_t = _wait
		_wait = minf(_wait * 2.0, 160.0)
	elif _easy_t > (3.0 if _rate == 1 else 6.0):
		_set_rate(_rate - 1)

func _set_rate(n: int) -> void:
	_rate = n
	_new_t = 2.5
	_slow_t = 0.0
	_easy_t = 0.0
	if _stats:
		print("local: %d pictures/s for all" % RATES[n])
	for c: Copy in copies.values():
		c.tell({"t": "rate", "hz": RATES[n]})

# A copy that is gone ends the night: by itself after the ending (or "to the menu"), or because it crashed or never came up.
func _watch(dt: float) -> void:
	_night_t += dt
	for c: Copy in copies.values():
		if c.pid > 0 and not OS.is_process_running(c.pid):
			var fine: bool = OS.get_process_exit_code(c.pid) == 0 and c.tex != null
			_end_night("The night is over" if fine else "The night broke off")
			return
		if c.tex == null and _night_t > START_MOST:
			_end_night("The night broke off")
			return

# Who is in, for the phones' own lobby page: whenever it changes.
func _tell_lobby() -> void:
	var list := []
	for i in range(1, PLACES + 1):
		var p: Dictionary = pads.phones.get(i, {})
		if p.get("ws") != null:
			list.append({"n": i, "name": p.name if p.name != "" else "Player %d" % i, "ready": ready_.get(i, false)})
	var d := {"t": "lobby", "players": list, "level": level, "acts": int(Settings.acts), "night": started, "boss": pads.boss()}
	var now := JSON.stringify(d)
	if now != _sent:
		_sent = now
		for i in range(1, PLACES + 1):
			pads.tell(i, d)

func _welcome(tcp: StreamPeerTCP) -> void:   # its first message says who it is
	tcp.set_no_delay(true)
	var head: PackedByteArray = tcp.get_data(5)[1]
	var d: Variant = null
	if head.size() == 5:
		d = JSON.parse_string((tcp.get_data(head.decode_u32(1))[1] as PackedByteArray).get_string_from_utf8())
	if not d is Dictionary or not copies.has(int(d.get("n", 0))):
		tcp.disconnect_from_host()
		return
	var c: Copy = copies[int(d.n)]
	c.tcp = tcp
	c.thread.start(c.read)
	if not OS.has_environment("DYLD_INSERT_LIBRARIES"):   # (quiet tests stay quiet) in case a copy came to the front
		get_window().grab_focus()

func _measure(dt: float) -> void:
	_stats_t += dt
	if _stats_t < 1.0:
		return
	_stats_t = 0.0
	var out := []
	for c: Copy in copies.values():
		c.lock.lock()
		out.append("p%d fps %d gap %.0f steps %d ms %s %s cost %s" % [c.n, c.got, c.gap / 1000.0, c.state.get("steps", 0), c.state.get("ms", []), c.state.get("layout", "-"), str(c.state.get("cost", [])).replace(" ", "")])
		c.got = 0
		c.gap = 0
		c.lock.unlock()
	_delays.sort()
	print("stats shell %d | %s | delay median %.0f max %.0f n %d" % [Engine.get_frames_per_second(), " | ".join(out),
		_delays[_delays.size() / 2] if _delays else 0.0, _delays[-1] if _delays else 0.0, _delays.size()])
	_delays.clear()
	if _stats_for > 0.0 and copies.values().any(func(c: Copy) -> bool: return c.state.get("layout", "watch") != "watch"):
		_played += 1.0
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--shot=") and _played == 12.0:
				get_viewport().get_texture().get_image().save_png(a.trim_prefix("--shot="))
		if _played >= _stats_for:
			get_tree().quit()
