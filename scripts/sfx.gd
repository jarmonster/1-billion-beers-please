# Recorded one-shot sounds: sounds/<name>.ogg (cut and levelled copies of sound_effects/*.m4a).
#   const Sfx = preload("res://scripts/sfx.gd")
#   Sfx.play(self, "burp_huge")      Sfx.play_any(self, "fart")      Sfx.growl(self)   (the player failed at something)
# play_any picks one of <group>_1, _2 ... and never the same twice in a row. The player node hangs on the tree root, so the sound
# survives a closing minigame or a scene change. Small generated effects (knock, clink ...) live in party/sound.gd.
# Nothing may be read or computed while the game runs (it stutters): load_ahead(tree) reads every sound in the background, and
# the generated ones are files in sounds/gen/, written by scripts/tools/gen_sounds.gd (run it again after changing a _make_*).
extends RefCounted

const DIR := "res://sounds/"
const RATE := 44100
const TRACE := "--sfx-log"   # command line: print what plays

static var _cache := {}      # also filled by the background task: only under _lock
static var _lock := Mutex.new()
static var _loading := false
static var _count := {}      # group -> number of its sounds
static var _last := {}
static var _growl: Node = null

static func stream(name: String) -> AudioStream:
	if not _has(name):
		var path := DIR + name + ".ogg"
		var s: AudioStream = AudioStreamOggVorbis.load_from_file(path) if FileAccess.file_exists(path) else null
		if s == null and name != "smash":
			push_warning("sfx: missing " + path)
		_store(name, s)
	return _cached(name)

# A sound made by code: its file in sounds/gen/, without one made.call().
static func generated(name: String, make: Callable) -> AudioStream:
	if _cached(name) == null:
		var s: AudioStream = _read_gen(name)
		_store(name, s if s != null else make.call())
	return _cached(name)

static func _read_gen(name: String) -> AudioStreamWAV:
	var path := DIR + "gen/" + name + ".wav"
	if not FileAccess.file_exists(path):
		return null
	return AudioStreamWAV.load_from_file(path, {"compress/mode": 0, "edit/trim": false, "edit/normalize": false})

static func _has(name: String) -> bool:
	_lock.lock()
	var yes := _cache.has(name)
	_lock.unlock()
	return yes

static func _cached(name: String) -> AudioStream:
	_lock.lock()
	var s: AudioStream = _cache.get(name)
	_lock.unlock()
	return s

# The first one stays: somebody may be playing it.
static func _store(name: String, s: AudioStream) -> void:
	_lock.lock()
	if _cache.get(name) == null:
		_cache[name] = s
	_lock.unlock()

# All sounds into the cache, on another thread (crowd_sound.gd reads the crowd's own ones).
static func load_ahead(tree: SceneTree) -> void:
	if _loading:
		return
	_loading = true
	var task := WorkerThreadPool.add_task(_read_all, false, "sounds")
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	WorkerThreadPool.wait_for_task_completion(task)

static func _read_all() -> void:
	for f: String in DirAccess.get_files_at(DIR):
		if f.ends_with(".ogg") and not f.begins_with("crowd_") and f != "balcony.ogg" and not _has(f.get_basename()):
			_store(f.get_basename(), AudioStreamOggVorbis.load_from_file(DIR + f))
	for f: String in DirAccess.get_files_at(DIR + "gen"):
		if f.ends_with(".wav") and _cached(f.get_basename()) == null:
			_store(f.get_basename(), _read_gen(f.get_basename()))

static func play(node: Node, name: String, db := 0.0, pitch := 1.0) -> AudioStreamPlayer:
	return _start(node, stream(name), name, db, pitch)

static func play_any(node: Node, group: String, db := 0.0) -> AudioStreamPlayer:
	if not _count.has(group):
		var n := 0
		while FileAccess.file_exists("%s%s_%d.ogg" % [DIR, group, n + 1]):
			n += 1
		_count[group] = n
	var names := range(1, int(_count[group]) + 1).map(func(k: int) -> String: return "%s_%d" % [group, k])
	if names.is_empty():
		push_warning("sfx: no sounds for " + group)
		return null
	if names.size() > 1:
		names.erase(_last.get(group, ""))
	_last[group] = names.pick_random()
	return play(node, _last[group], db)

# Local co-op (all copies on one loudspeaker). A sound at a place in the world that every copy would make: only the copy whose
# player is nearest plays it, the same choice in every copy. Outside a pane always true. (Autoloads by path: tools load this file.)
static func mine(node: Node, at: Vector3) -> bool:
	var root := node.get_tree().root
	var cfg := root.get_node_or_null("Settings")
	if cfg == null or not cfg.pane:
		return true
	var net := root.get_node("Net")
	var best: Node3D = null
	var far := INF
	for p: Node3D in net.players():
		var d := p.global_position.distance_squared_to(at)
		if d < far or (d == far and net.id_of(p) < net.id_of(best)):
			best = p
			far = d
	return not cfg.own_sound_only() if best == null else best == net.local()

# One at a time.
static func growl(node: Node) -> void:
	if _growl != null and is_instance_valid(_growl):
		return
	_growl = play_any(node, "grr")

static func _start(node: Node, s: AudioStream, name: String, db: float, pitch: float) -> AudioStreamPlayer:
	if s == null or not node.is_inside_tree():
		return null
	if TRACE in OS.get_cmdline_user_args():
		print("sfx: ", name)
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.pitch_scale = pitch
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.autoplay = true
	p.finished.connect(p.queue_free)
	node.get_tree().root.add_child.call_deferred(p)
	return p

# A fist landing (soft: into the guard), generated.
static func thud(node: Node, soft := false) -> void:
	var key := "thud_soft" if soft else "thud"
	_start(node, generated(key, _make_thud.bind(soft)), key, -11.0 if soft else -5.0, randf_range(0.9, 1.12))

static func _make_thud(soft: bool) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(int(RATE * 0.16) * 2)
	var low := 0.0
	for i in b.size() / 2:
		var k := i / float(RATE)
		low += (randf_range(-1.0, 1.0) - low) * (0.12 if soft else 0.4)
		var v := sin(TAU * (95.0 - 260.0 * k) * k) * exp(-k * 26.0) * 0.8 + low * exp(-k * (45.0 if soft else 60.0)) * 1.3
		b.encode_s16(i * 2, int(tanh(v * 1.4) * 28000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	return w

# A bottle bursting: sounds/smash.ogg if there is one, else generated (warm_up() builds it ahead of time).
static func smash(node: Node) -> void:
	warm_up()
	_start(node, _cached("smash"), "smash", -2.0, randf_range(0.92, 1.1))

static func warm_up() -> void:
	if stream("smash") == null:
		generated("smash", _make_smash)

# Knock, crack, a shower of ringing splinters, then beer foam fizzing out.
static func _make_smash() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(RATE * 1.05))
	var low := 0.0
	for i in d.size():
		var k := i / float(RATE)
		var n := randf_range(-1.0, 1.0)
		var v := sin(TAU * 135.0 * k) * exp(-k * 38.0) * 0.55          # knock of the thick bottom
		v += n * exp(-k * 75.0) * 0.8                                   # crack
		if k > 0.02:
			v += n * exp(-(k - 0.02) * 16.0) * 0.16                     # debris
		low += (n - low) * 0.35                                         # fizz: the noise without its low part, crackling
		var fizz := smoothstep(0.12, 0.3, k) * (1.0 - smoothstep(0.6, 1.05, k))
		v += (n - low) * fizz * 0.085 * (1.8 if randf() < 0.04 else 1.0)
		d[i] = v
	for s in 13:   # splinters: inharmonic partials, dense at first, later ones smaller and higher
		var at := 0.005 + 0.62 * pow(s / 13.0, 1.6) + randf() * 0.03
		var f := randf_range(1900.0, 4200.0) * (1.0 + s * 0.05)
		var amp := randf_range(0.12, 0.26) * (1.0 - s * 0.045)
		var decay := randf_range(16.0, 42.0)
		var from := int(at * RATE)
		for i in mini(int(RATE * 0.22), d.size() - from):
			var k := i / float(RATE)
			d[from + i] += amp * exp(-k * decay) * (sin(TAU * f * k) + 0.55 * sin(TAU * f * 2.32 * k) * exp(-k * 20.0) + 0.3 * sin(TAU * f * 3.86 * k) * exp(-k * 45.0))
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in d.size():
		b.encode_s16(i * 2, int(tanh(d[i] * 1.25) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	return w

# ---------- the cry in the shower (jobs/cry_job.gd), generated ----------

static func _wav(d: PackedFloat32Array) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in d.size():
		b.encode_s16(i * 2, int(clampf(d[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	return w

static func _make_water() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	var n := RATE * 2
	var fade := RATE / 10
	d.resize(n + fade)
	var low := 0.0
	var lower := 0.0
	var drop := 0.0
	var freq := 1000.0
	var ph := 0.0
	for i in d.size():
		var white := randf_range(-1.0, 1.0)
		low += (white - low) * 0.45
		lower += (low - lower) * 0.08
		if randf() < 0.0009:   # single drops slapping on the tiles
			drop = randf_range(0.1, 0.3)
			freq = randf_range(600.0, 2200.0)
		drop *= 0.994
		ph += TAU * freq / RATE
		d[i] = (low - lower) * 0.55 + lower * 0.3 + sin(ph) * drop
	for i in fade:   # the tail runs into the start: no click at the loop point
		d[i] = lerpf(d[n + i], d[i], i / float(fade))
	d.resize(n)
	return _wav(d)

# Running shower water (loops). The player is a child of `node`: it stops with it; the caller frees it.
static func water(node: Node) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	var s: AudioStreamWAV = generated("water", _make_water)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = s.data.size() / 2
	p.stream = s
	p.volume_db = -14.0
	p.autoplay = true
	node.add_child(p)
	if TRACE in OS.get_cmdline_user_args():
		print("sfx: water")
	return p

static func _make_sob() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(RATE * 0.85))
	var ph := 0.0
	var low := 0.0
	for i in d.size():
		var k := i / float(RATE)
		var v := 0.0
		low += (randf_range(-1.0, 1.0) - low) * 0.2
		for part: Array in [[0.0, 0.2, 390.0, 1.0], [0.27, 0.15, 350.0, 0.7], [0.47, 0.3, 300.0, 0.55]]:   # start, length, pitch, level
			var u: float = (k - float(part[0])) / float(part[1])
			if u > 0.0 and u < 1.0:
				var env: float = sin(PI * pow(u, 0.6)) * float(part[3])
				ph += TAU * float(part[2]) * (1.0 - 0.22 * u + 0.04 * sin(TAU * 11.0 * k)) / RATE
				v = env * (sin(ph) * 0.5 + sin(ph * 2.0) * 0.22 + sin(ph * 3.0) * 0.1 + low * 0.7)
		d[i] = v * 0.7
	return _wav(d)

# A wet, shaky "hh-huh-huh".
static func sob(node: Node) -> void:
	_start(node, generated("sob", _make_sob), "sob", -7.0, randf_range(0.9, 1.12))

static func _make_sniff() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(RATE * 0.42))
	var low := 0.0
	for i in d.size():
		var u := i / float(d.size())
		var white := randf_range(-1.0, 1.0)
		low += (white - low) * lerpf(0.12, 0.4, u)
		var high := white - low
		d[i] = (low * 0.8 + high * 0.15) * pow(u, 1.5) * (1.0 - smoothstep(0.82, 1.0, u)) * (1.0 + 0.5 * sin(TAU * 38.0 * u * 0.42))
	return _wav(d)

static func sniff(node: Node) -> void:
	_start(node, generated("sniff", _make_sniff), "sniff", -6.0, randf_range(0.95, 1.1))

# ---------- stress (party/stress_fx.gd), generated ----------

static func _make_heart() -> AudioStreamWAV:
	var d := PackedFloat32Array()
	d.resize(int(RATE * 0.36))
	for i in d.size():
		var k := i / float(RATE)
		var v := 0.0
		for part: Array in [[0.0, 62.0, 1.0], [0.17, 78.0, 0.65]]:   # start, pitch, level
			var u: float = k - float(part[0])
			if u > 0.0:
				var a: float = TAU * float(part[1]) * (u - 1.6 * u * u)
				v += float(part[2]) * smoothstep(0.0, 0.012, u) * exp(-u * 24.0) * (sin(a) + 0.45 * sin(a * 2.0) + 0.2 * sin(a * 3.0))
		d[i] = v * 0.75 * (1.0 - smoothstep(0.3, 0.36, k))
	return _wav(d)

# One "lub-dub". Both thumps rise from zero and the tail is faded out: no click. The overtones carry on small speakers.
static func heartbeat_stream() -> AudioStreamWAV:
	return generated("heart", _make_heart)

# ---------- the storm over a guest who waits too long (jobs/thought_bubble.gd), generated ----------

static var _rumble: Node = null

# A soft low rumble, rolling a few times before it dies away. `which` 1..3.
static func _make_thunder(which: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + which
	var d := PackedFloat32Array()
	d.resize(int(RATE * (1.7 + 0.25 * which)))
	var rolls := PackedFloat32Array([0.0, rng.randf_range(0.2, 0.4), rng.randf_range(0.55, 0.75), rng.randf_range(0.9, 1.2)])
	var low := 0.0
	var lower := 0.0
	var mid := 0.0
	var peak := 0.001
	for i in d.size():
		var k := i / float(RATE)
		var n := rng.randf_range(-1.0, 1.0)
		low += (n - low) * 0.022                       # the body, about 150 Hz
		lower += (low - lower) * 0.012
		mid += (n - mid) * 0.075                       # what small speakers can still play
		var env := 0.0
		for r in rolls.size():
			var u := k - rolls[r]
			if u > 0.0:
				env += smoothstep(0.0, 0.07, u) * exp(-u * 3.2) * (1.0 - 0.18 * r)
		var v := ((low - lower * 0.6) * 3.0 + (mid - low) * 0.45 * exp(-k * 2.5)) * env
		v *= 1.0 - smoothstep(0.75, 1.0, i / float(d.size()))
		d[i] = v
		peak = maxf(peak, absf(v))
	for i in d.size():
		d[i] *= 0.9 / peak
	return _wav(d)

# One at a time, quiet under the music.
static func thunder(node: Node) -> void:
	var cfg := node.get_tree().root.get_node_or_null("Settings")
	if cfg != null and cfg.own_sound_only():   # the house's weather: one copy plays it
		return
	if _rumble != null and is_instance_valid(_rumble):
		return
	var key := "thunder_%d" % randi_range(1, 3)
	_rumble = _start(node, generated(key, _make_thunder.bind(key.right(1).to_int())), key, -14.0, randf_range(0.92, 1.08))
