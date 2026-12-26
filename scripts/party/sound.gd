# Party module: the music of the two party rooms and all small sound effects.
#   volume[key] 0-10 per room (Rooms.PARTY). It starts at 1 and creeps up by itself (grow(), called by party.tick()): x GROW every
#   second up to 10, where the neighbours come (jobs/calm_job.gd). Frozen while the receiver is dead. E on the DJ mixer / the
#   Room 5 receiver opens the knob (minigames/volume.gd). music(key) = what the room gives the fun formula of party.gd.
#   loud(key) 0-100 = how loud it sounds, 0 while that room's receiver is dead.
#   signal too_loud(key): above TOO_LOUD for LOUD_T s (the phone turns it into a flatmate's message).
#   sfx(name, at): knock, door, window, message, clink, lock. at = Vector3.INF: in your ear.
# Music: only the user's own files, music/attic.ogg|mp3|wav and music/room5.ogg|mp3|wav. Without them the room's volume
# is heard in the recordings of crowd_sound.gd. Never generate music.
extends Node

signal too_loud(key: String)

const Rooms = preload("res://scripts/rooms.gd")
const L = preload("res://scripts/house_layout.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Garage = preload("res://scripts/garage.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const SETS := {"2:Living room": ["dj_mixer", "attic", Vector3(1.0, 0.45, 0.6)],
	"1:Room 5": ["av_receiver", "room5", Vector3(0.6, 0.35, 0.55)]}   # furniture type, file, hotspot
const START := 1.0
const TOP := 10.0
const GROW := 1.006          # per second: 3.2 after 3:15, 10 after 6:25
const DANGER_FROM := 5.0     # louder than this raises danger
const HEARD := Vector2(40.0, 100.0)   # loud() at volume 1 .. 10
const TOO_LOUD := 8.0        # a flatmate writes that it is getting loud
const LOUD_T := 20.0
const REMIND_T := 75.0
const RATE := 22050
# Co-op: the volumes are the host's (garage.gd's echo takes them to everybody); a friend's knob is turned on their computer;
# knocks and clinks made by the host's modules are heard everywhere, each computer from its own player.
const NET := ["net_open", "net_set", "net_closed", "sfx"]
const SHARED := ["knock", "clink"]   # (doors and windows make their sound wherever they move)
# Local co-op: what every copy makes at a place, so only the nearest player's copy plays it (the ambulance's "door" is the host's only).
const HERE := ["knock", "clink", "window", "lock"]

var _heard := {}     # client: [name, place] -> ms, so a sound sent twice (garage.gd sfx) plays once

var party: Node
var volume := {}
var _players := {}   # key -> AudioStreamPlayer3D
var _low := {}       # key -> AudioEffectLowPassFilter
var _spots := {}     # key -> hotspot
var _over := {}      # key -> s above TOO_LOUD (negative: already told)
var muffled := false   # behind a full-screen minigame (jobs.gd)
var _scan := 0.0
var _fx := {}

func setup(p: Node) -> void:
	party = p
	for key: String in SETS:
		volume[key] = START
		_over[key] = 0.0
		var bus: String = SETS[key][1]
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
			AudioServer.add_bus_effect(AudioServer.bus_count - 1, AudioEffectLowPassFilter.new())
		_low[key] = AudioServer.get_bus_effect(AudioServer.get_bus_index(bus), 0)
		var a := AudioStreamPlayer3D.new()
		a.stream = _music(SETS[key][1])
		a.bus = bus
		a.unit_size = 7.0
		a.max_distance = 60.0
		a.attenuation_filter_cutoff_hz = 20500.0
		add_child(a)
		a.position = Rooms.centre(key) + Vector3(0, 1.2, 0)
		if Settings.pane:   # _mix does the distance, from the best placed player
			a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
			a.max_distance = 0.0
		if a.stream != null and not Settings.own_sound_only():
			a.finished.connect(a.play)   # files that do not loop by themselves
			a.play.call_deferred()
		_players[key] = a

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _playing(key: String) -> bool:
	var c := _crowd()
	return c == null or c.party_on(key)

func loud(key: String) -> float:
	if not _playing(key):
		return 0.0
	var v: float = volume[key]
	return HEARD.x * v if v < 1.0 else lerpf(HEARD.x, HEARD.y, log(v) / log(TOP))

# This room's half of the music in the fun formula, in open tasks it cancels: negative while its receiver is dead.
func music(key: String) -> float:
	var half: float = party.power(volume[key]) / SETS.size()
	return half if _playing(key) else -half

func grow(dt: float) -> void:
	for key: String in SETS:
		if _playing(key) and float(volume[key]) > 0.0:
			set_volume(key, maxf(float(volume[key]), 0.3) * pow(GROW, dt))

# How much of the music is a nuisance: 0 up to DANGER_FROM, 1 per room at 10.
func nuisance() -> float:
	var s := 0.0
	for key: String in SETS:
		if _playing(key):
			s += maxf(0.0, float(volume[key]) - DANGER_FROM) / (TOP - DANGER_FROM)
	return s

# 0 with music everywhere (from volume 1 on), 1 per silent room. A dead receiver counts as volume 0.
func silence() -> float:
	var s := 0.0
	for key: String in SETS:
		s += 1.0 - minf(float(volume[key]), 1.0) if _playing(key) else 1.0
	return s

func set_volume(key: String, v: float) -> void:
	volume[key] = clampf(v, 0.0, TOP)
	if Net.client():
		Net.ask("sound", "net_set", [key, volume[key]])

func net_set(key: String, v: float) -> void:
	if SETS.has(key) and is_finite(v):
		set_volume(key, v)

func net_open(key: String, v: float) -> void:
	volume[key] = v
	var jobs := get_tree().get_first_node_in_group("jobs")
	var g: Node = jobs.play("volume", {"key": key, "sound": self}) if jobs != null else null
	if g != null:
		await g.finished
	Net.ask("sound", "net_closed")

func net_closed() -> void:
	Net.state().busy = false

func _process(dt: float) -> void:
	_mix()
	_scan -= dt
	if _scan <= 0.0:
		_scan = 1.0
		_knobs()
	var jobs := get_tree().get_first_node_in_group("jobs")
	if party.stage == "ending" or (jobs != null and jobs.busy):
		return
	for key: String in SETS:
		if float(volume[key]) <= TOO_LOUD or not _playing(key):
			_over[key] = 0.0
			continue
		_over[key] += dt
		if _over[key] >= LOUD_T:
			_over[key] = LOUD_T - REMIND_T
			too_loud.emit(key)

func _mix() -> void:
	var cam := get_viewport().get_camera_3d()
	var ears: Array[Vector3] = []
	if cam != null:
		ears.append(cam.global_position - Vector3(0, 1.4, 0))
	if Settings.pane:   # one loudspeaker: as loud and as clear as for whoever is best placed
		for p: Node3D in Net.players():
			if p != Net.local():
				ears.append(p.global_position)
	var wall := muffled and (not Settings.pane or Garage.all_busy())
	for key: String in SETS:
		var v := loud(key)
		var a: AudioStreamPlayer3D = _players[key]
		var db := -80.0
		var away := 1 + absi(-1 - Rooms.level_of(key))   # no camera: as from nowhere
		for i in ears.size():
			var ear := ears[i]
			var n := 0 if Rooms.room_at(ear) == key else 1
			var lvl := L.level_at(maxf(0.0, ear.y))
			if n == 1 and lvl != Rooms.level_of(key):
				n += absi(lvl - Rooms.level_of(key))
			var here := -80.0 if v < 1.0 else linear_to_db(pow(v / 100.0, 1.6)) - 7.0 * n
			if Settings.pane and v >= 1.0:   # what the engine does with the distance
				var d := (ear + Vector3(0, 1.4, 0)).distance_to(a.position)
				here = minf(here + linear_to_db(a.unit_size / maxf(d, 0.1)) + linear_to_db(maxf(1.0 - d / 60.0, 0.001)), 3.0)
			if i == 0 or here > db or (here == db and n < away):
				db = here
				away = n
		a.volume_db = db
		_low[key].cutoff_hz = lerpf(_low[key].cutoff_hz, [18000.0, 1100.0, 420.0, 240.0][maxi(mini(away, 3), 2 if wall else 0)], 0.08)

# The knob's hotspot: only while the room plays (a dead receiver has its own).
func _knobs() -> void:
	for key: String in SETS:
		var s: Variant = _spots.get(key)
		var on := _playing(key)
		if s != null and is_instance_valid(s):
			if not on:
				(s as Node).queue_free()
			continue
		if not on:
			continue
		for n: Node in get_tree().get_nodes_in_group("furniture"):
			if n.get_meta("type", "") == SETS[key][0] and Rooms.room_at((n as Node3D).global_position) == key:
				_spots[key] = Hotspot.make(n as Node3D, SETS[key][2], Vector3(0, 0.12, 0), _open.bind(key), "Change the volume")

func _open(key: String) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and party.hands_free():
		if Net.is_local(Net.who()):
			jobs.play("volume", {"key": key, "sound": self})
		elif not jobs.busy:   # the knob is on their computer
			jobs.busy = true
			Net.tell(Net.who(), "sound", "net_open", [key, volume[key]])
	elif jobs != null and jobs.has_node("hud"):
		Net.flash(Net.who(), "Not now", 1.5)

# ---------- streams ----------

func _music(file: String) -> AudioStream:
	for ext: String in ["ogg", "mp3", "wav"]:
		var path := "res://music/%s.%s" % [file, ext]
		if not FileAccess.file_exists(path):
			continue
		var s: AudioStream
		match ext:
			"ogg":
				s = AudioStreamOggVorbis.load_from_file(path)
			"mp3":
				s = AudioStreamMP3.load_from_file(path)
			_:
				s = AudioStreamWAV.load_from_file(path)
		if s != null:
			if "loop" in s:
				s.set("loop", true)
			return s
		push_warning("sound: cannot read " + path)
	return null

func _wav(d: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in d.size():
		b.encode_s16(i * 2, int(clampf(d[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = b
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = d.size()
	return s

func _effect(name_: String) -> AudioStreamWAV:
	var spec: Array = {   # length, tone Hz, noise, decay, repeats, gap
		"knock": [0.09, 170.0, 0.5, 55.0, 3, 0.17], "door": [0.18, 95.0, 0.5, 26.0, 1, 0.0], "window": [0.12, 320.0, 0.5, 38.0, 1, 0.0],
		"message": [0.09, 1050.0, 0.0, 22.0, 2, 0.1], "clink": [0.25, 2350.0, 0.05, 16.0, 1, 0.0], "lock": [0.05, 900.0, 0.6, 90.0, 2, 0.12]}.get(name_, [])
	if spec.is_empty():
		push_warning("sound: unknown effect " + name_)
		return null
	var d := PackedFloat32Array()
	d.resize(int(RATE * (float(spec[0]) + float(spec[5]) * (int(spec[4]) - 1))))
	for r in int(spec[4]):
		var from := int(RATE * float(spec[5]) * r)
		for i in int(RATE * float(spec[0])):
			if from + i < d.size():
				var k := i / float(RATE)
				d[from + i] += (sin(TAU * float(spec[1]) * k) * (1.0 - float(spec[2])) + randf_range(-1.0, 1.0) * float(spec[2])) * exp(-k * float(spec[3])) * 0.7
	return _wav(d)

func sfx(name_: String, at := Vector3.INF) -> void:
	if at != Vector3.INF and name_ in SHARED and Net.running:
		if Net.is_host():
			Net.tell(null, "sound", "sfx", [name_, at])
		else:
			var k := [name_, at.snapped(Vector3.ONE * 0.1)]
			if Time.get_ticks_msec() - int(_heard.get(k, -1000)) < 300:
				return
			_heard[k] = Time.get_ticks_msec()
	if at != Vector3.INF and name_ in HERE and not Sfx.mine(self, at):
		return
	if not _fx.has(name_):
		_fx[name_] = _effect(name_)
	if _fx[name_] == null:
		return
	var a: Node
	if at == Vector3.INF:
		a = AudioStreamPlayer.new()
		a.volume_db = -8.0
	else:
		a = AudioStreamPlayer3D.new()
		a.unit_size = 5.0
		a.position = at
	a.stream = _fx[name_]
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()
