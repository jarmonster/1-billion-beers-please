# Party module: writes the night down to balance the game with, format in tasks/NIGHTS.md.
# One row per second of play and the events, saved to feedback/nights/ (user://nights/ in an exported game) every SAVE_T s,
# at the end, on quitting and on closing the window. Not in the tutorial, not in test runs without a window (unless
# `-- --night-log=<folder>`), not for nights under MIN_T s.
# It runs on while a full-screen game has switched the world off; the pause menu does not count.
extends Node

const Rooms = preload("res://scripts/rooms.gd")

const SAVE_T := 10.0
const MIN_T := 30.0
const SAMPLE_T := 0.25   # rate and leak of a row: the mean over its second
const CONSTANTS := ["SCALE", "RISE", "MUSIC_QUIET", "MUSIC_MID", "MUSIC_LOUD", "AGE", "SLOWED", "AURA_LOW", "AURA_HIGH",
	"AURA_CURVE", "SPEED_AURA", "BAR_FIRST", "BAR_STEP", "BAR_MAX", "CAGE_FUN", "LONG", "STILL",
	"OWN_GAME", "STRESS_AURA", "SHARE", "EMPTY_GAIN", "NIGHT", "PRO_HARDER"]
const COLUMNS := ["t", "fun", "rate", "music", "dead", "tasks", "leak", "vol_attic", "vol_room5", "aura", "drunk",
	"danger", "stress", "open", "slow", "speed", "room", "heads", "full", "frame"]   # frame: the longest one of that second, ms
const ROOM_KEYS := {"2:Living room": "attic", "1:Room 5": "room5"}

var party: Node
var path := ""           # "" = this night is not recorded
var t := 0.0             # s of play
var rows := PackedStringArray()   # each already as JSON: saving costs next to nothing
var events: Array[Dictionary] = []
var _head := {}
var _end: Variant = null
var _jobs: Node
var _next_row := 0.0
var _next_sample := 0.0
var _next_save := SAVE_T
var _rate := 0.0         # sums of the samples since the last row
var _leak := 0.0
var _samples := 0
var _frame := 0.0        # s, the longest since the last row
var _game: Node          # the running minigame
var _claimed := []       # job ids a flatmate is on
var _event: Dictionary   # the last "event" and its frame: the aura that comes with it is added there
var _event_frame := -1
var _task := -1          # the writing thread
var real := false        # not the tutorial, not a test: this night counts (records, splash)
var deeds := {}          # co-op, host: peer id -> {"name": String, "n": {event -> times}}

func setup(p: Node) -> void:
	party = p
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Net.running:
		party.happened.connect(_deed)
	real = not Settings.practice and not _test_run()
	var folder := _folder()
	if folder == "":
		set_process(false)
		return
	var player := str(Settings.get("player_name")).strip_edges() if Settings.get("player_name") != null else ""
	if player == "":
		player = "Player"
	var now := Time.get_datetime_string_from_system(false, true)
	path = folder.path_join("%s_%s.json" % [now.replace(" ", "_").replace(":", "-"),
		player.validate_filename().replace(" ", "_").replace(".", "_").left(24)])
	var constants := {}
	var all: Dictionary = party.get_script().get_script_constant_map()
	for c: String in CONSTANTS:
		if all.has(c):
			constants[c] = [all[c].x, all[c].y] if all[c] is Vector2 else (all[c].map(func(v: Vector2) -> Array: return [v.x, v.y]) if c == "SHARE" else all[c])
	_head = {"version": 2, "player": player, "started": now, "difficulty": Settings.difficulty, "constants": constants, "columns": COLUMNS}
	party.happened.connect(_on_happened)
	party.aura_up.connect(_on_aura)
	party.aura_down.connect(func(a: float) -> void: _on_aura(-a))

# Where to write, "" = not at all.
func _folder() -> String:
	if Settings.practice:
		return ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--night-log="):
			var f := a.substr(a.find("=") + 1)
			DirAccess.make_dir_recursive_absolute(f)
			return f
	if _test_run() or Net.client():   # (co-op: the host has the whole night)
		return ""
	if OS.has_feature("editor"):   # run from the project
		var f := ProjectSettings.globalize_path("res://feedback/nights")
		if DirAccess.make_dir_recursive_absolute(f) == OK:
			return f
	DirAccess.make_dir_recursive_absolute("user://nights")
	return "user://nights"

# Tests: headless, or tasks/quiet/godot.sh (its own copy of Godot, no sound).
func _test_run() -> bool:
	return DisplayServer.get_name() == "headless" or AudioServer.get_driver_name() == "Dummy" or "godot-quiet" in OS.get_executable_path()

# Co-op: what each player did, for the group chat (recap.gd).
func _deed(what: String, _got: float) -> void:
	var p := Net.who()
	if p == null:
		return
	var id := Net.id_of(p)
	if not deeds.has(id):
		deeds[id] = {"name": Net.name_of(p), "n": {}}
	deeds[id].n[what] = int(deeds[id].n.get(what, 0)) + 1

func _process(dt: float) -> void:
	if _jobs == null:
		_find_jobs()
		if _jobs == null:
			return
	var live := party.can_process()   # false: a full-screen game (or the loader) has switched the world off
	if get_tree().paused or party.stage == "intro" or not (live or _jobs.busy):
		return
	if _jobs.current != _game and _jobs.current != null:
		_game_start(_jobs.current)
	if party.stage == "ending":
		_end = _ending()
		_save()
		set_process(false)
		return
	t += dt
	_frame = maxf(_frame, dt)
	if t >= _next_sample:
		_next_sample = t + SAMPLE_T
		var still: bool = party.stage in party.STILL and not party.easy
		_rate += 0.0 if still else float(party.fun_rate().rate) * 60.0
		_leak += float(party.leak) * 60.0 if live else 0.0
		_samples += 1
	if t >= _next_row:
		_next_row += 1.0
		_row()
		if t >= _next_save:
			_next_save = t + SAVE_T
			_save()

func _find_jobs() -> void:
	_jobs = party._jobs()
	if _jobs == null:
		return
	_jobs.started.connect(func(id: String) -> void: _add("job_start", id))
	_jobs.completed.connect(_on_completed)
	_jobs.changed.connect(_on_changed)

func _heads() -> int:
	var crowd := get_tree().get_first_node_in_group("crowd")
	return crowd.staying() if crowd != null and crowd.field != null and crowd.has_method("staying") else 0

func _row() -> void:
	var f: Dictionary = party.fun_rate()
	var sound: Node = party.get_node_or_null("sound")
	var player := Net.who() as CharacterBody3D
	var speed := 0.0
	var room := ""
	if player != null:
		room = Rooms.room_at(player.global_position)
		if player.can_process() and not player.get("frozen"):
			speed = Vector2(player.velocity.x, player.velocity.z).length()
	var n := float(maxi(_samples, 1))
	rows.append(JSON.stringify([_r(t), _r(party.fun), _r(_rate / n), _r(f.music), _r(f.dead), _r(f.tasks), _r(_leak / n),
		_r(sound.volume["2:Living room"]) if sound != null else 0.0, _r(sound.volume["1:Room 5"]) if sound != null else 0.0,
		_r(party.aura), _r(party.drunk), _r(party.danger), _r(party.stress), _jobs.active.size(), int(f.slow), _r(speed), room, _heads(), _r(f.full), roundi(_frame * 1000.0)]))
	_frame = 0.0
	_rate = 0.0
	_leak = 0.0
	_samples = 0

static func _r(v: float) -> float:
	return snappedf(v, 0.001)

func _add(kind: String, what: String, more := {}) -> Dictionary:
	var e := {"t": snappedf(t, 0.01), "kind": kind, "what": what}
	e.merge(more)
	events.append(e)
	return e

func _on_happened(what: String, got: float) -> void:
	_event = _add("event", what, {"fun": _r(got), "aura": 0.0})
	_event_frame = Engine.get_process_frames()

func _on_aura(amount: float) -> void:
	if _event_frame == Engine.get_process_frames():
		_event.aura = _r(float(_event.aura) + amount)

func _on_completed(id: String, ok: bool) -> void:
	_add("job_done" if ok else "job_failed", id, {"age": _r(_jobs.done_age), "by": _jobs.last_helper if _jobs.by_helper else "player"})

# A job id that is newly claimed: a flatmate was sent. (The two bar crates are the job "restock_bar".)
func _on_changed() -> void:
	var now := []
	for id: String in _jobs.claimed:
		var job := "restock_bar" if id.begins_with("restock_") else id
		if job in now:
			continue
		now.append(job)
		if not job in _claimed:
			_add("send", job, {"by": str(_jobs.claimed[id])})
	for job: String in _claimed:
		if not job in now and (job == "restock_bar" or _jobs.active.has(job)):   # given up or botched; the job is open again
			_add("send_over", job)
	_claimed = now

func _game_start(g: Node) -> void:
	_game = g
	var id := str(g.get("id"))
	if id == "talk" and party.stage == "police" and not party.easy:   # its `ok` says nothing: event police_left or the end does
		id = "police_talk"
	var from := t
	_add("game_start", id, {"challenged": true} if _jobs.challenged else {})
	var sound: Node = party.get_node_or_null("sound")
	var key := str(g.ctx.get("key", "")) if id == "volume" else ""
	var vol := float(sound.volume[key]) if sound != null and key != "" else 0.0
	var knob: Variant = g.get("_v")
	g.finished.connect(func(ok: bool) -> void:
		_game = null
		_add("game_end", id, {"ok": ok, "secs": _r(t - from), "fun": _r(float(g.result.get("fun", 0.0)))})   # rage cage: party.play_fun
		if key != "" and sound != null:
			var turned: bool = g.get("_v") != knob if knob != null else absf(float(sound.volume[key]) - vol) > 0.2
			if turned:
				_add("volume", ROOM_KEYS.get(key, key), {"from": _r(vol), "to": _r(sound.volume[key])}))

func _ending() -> Dictionary:
	return {"t": _r(t), "why": party.lost_by if party.lost_by != "" else "quit", "fun": _r(party.fun)}

# ---------- the file ----------

# Temporary file, then rename: a crash never leaves half a file. `now`: on this thread, the game is going away.
func _save(now := false, end: Variant = _end) -> void:
	if path == "" or t < MIN_T:
		return
	var lines := PackedStringArray()
	for e: Dictionary in events:
		lines.append(JSON.stringify(e, "", false))
	var text := "%s,\n\"seconds\": [\n%s\n],\n\"events\": [\n%s\n],\n\"end\": %s}\n" % [JSON.stringify(_head, "", false).trim_suffix("}"),
		",\n".join(rows), ",\n".join(lines), JSON.stringify(end, "", false)]
	_wait()
	if now:
		_write(path, text)
	else:
		_task = WorkerThreadPool.add_task(_write.bind(path, text))

static func _write(to: String, text: String) -> void:
	var f := FileAccess.open(to + ".tmp", FileAccess.WRITE)
	if f == null:
		push_warning("night_log: cannot write " + to)
		return
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(to + ".tmp", to)

func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

# Closing the window, or leaving for the menu: what is there goes to the file.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _end == null and party != null:
			_save(true, _ending())
		_wait()
