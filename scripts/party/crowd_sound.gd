# Party module: the sound of the house, made only of the user's recordings. sounds/crowd_<n>.ogg wander: every zone (rooms
# where people stand) plays a main clip and a quieter second one, and when a clip is over (long ones: after TURN s, from a
# random place) the zone goes on with another one, at random, but each zone hears them all before one comes again (_bag).
# No two zones have the same main clip. The bar (Nico's balcony) has clips of its own, BAR, and never any of the others. A zone is louder the more people are in it,
# clear while the player is there, muffled (low-pass) and quieter from outside. In the party rooms the volume knob
# (party/sound.gd) turns it up and down. The clips are levelled alike. LEVEL = the whole house.
# Local co-op: player 1's copy alone plays it, each zone as for the player who hears it best; the others' copies stay silent.
# Silent (only the bus is made) in the other copies and in the tutorial (not the quick lobby).
extends Node

const Rooms = preload("res://scripts/rooms.gd")
const L = preload("res://scripts/house_layout.gd")
const Garage = preload("res://scripts/garage.gd")
const LEVEL := 1.0      # dB of everything here (a limiter keeps the sum from distorting)
const GARDEN := "outside"          # everywhere around the house at ground level
const GARDEN_AT := Vector3(7.0, 0.0, -7.0)
const ZONES := {
	"attic": ["2:Living room"], "room5": ["1:Room 5"], "hall0": ["0:Hallway", "0:Entrance"], "hall1": ["1:Hallway"],
	"garden": [GARDEN], "balcony": ["1:Balcony"],
}
const CLIPS := ["crowd_1", "crowd_2", "crowd_3", "crowd_4", "crowd_5", "crowd_6", "crowd_7", "crowd_8", "crowd_100", "crowd_101", "crowd_102", "crowd_103"]
const BAR := ["balcony", "bar_100", "bar_101", "bar_102"]
const TURN := 25.0                 # s a long clip plays before the next one has its turn
const SECOND := -7.0               # dB of the second clip
const CROSS := 1.5                 # s a clip fades out at its end and the next one fades in; the zone's other clip bridges it
const KNOB := 60.0                 # volume at which a party room is at its normal level
const KNOB_DB := Vector2(-16.0, 5.0)   # music off: people still talk .. full
const FULL := 10.0      # people in a zone for full volume
const FADE := 24.0      # dB per second
# heard from: the zone itself, the same floor, one floor away, two floors
const DB := [0.0, -9.0, -15.0, -22.0]
const CUT := [16000.0, 850.0, 420.0, 260.0]
const FALLOFF := 0.5    # dB per metre on the same floor, outside the zone

var party: Node
var people := {}        # zone -> guests in it
var _z := {}            # zone -> {"slots": [{"a": player, "clip", "t": s played, "k": 0..1}], "low": filter, "db": float, "at": Vector3, "level": int}
var _zone_of := {}      # room key -> zone
var _bag := {}          # zone -> clips it has not played yet in this round
var _streams := {}      # clip name -> stream
var _t := 0.0
var muffled := false    # behind a full-screen minigame (jobs.gd): everything as if from the next room
var _wall: AudioEffectLowPassFilter

func setup(p: Node) -> void:
	party = p
	_bus("crowd", "Master")
	var main := AudioServer.get_bus_index("crowd")
	AudioServer.set_bus_volume_db(main, LEVEL)
	if AudioServer.get_bus_effect_count(main) == 0:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = -4.0
		var wall := AudioEffectLowPassFilter.new()
		wall.cutoff_hz = 20500.0
		AudioServer.add_bus_effect(main, wall, 0)   # before the limiter; see `muffled`
		AudioServer.add_bus_effect(main, lim)
	if Settings.own_sound_only() or (Settings.practice and Settings.act == 0 and not Settings.quick):
		return
	for clip: String in CLIPS + BAR:
		_load(clip)
	for z: String in ZONES:
		var bus := "crowd_" + z
		var i := _bus(bus, "crowd")
		if AudioServer.get_bus_effect_count(i) == 0:
			AudioServer.add_bus_effect(i, AudioEffectLowPassFilter.new())
		var keys: Array = ZONES[z]
		for k: String in keys:
			_zone_of[k] = z
		var at: Vector3 = GARDEN_AT if keys[0] == GARDEN else Rooms.centre(keys[0])
		var slots := []
		for k in 2:
			var a := AudioStreamPlayer3D.new()
			a.bus = bus
			a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED   # _process does the distance
			a.attenuation_filter_cutoff_hz = 20500.0
			a.panning_strength = 0.5
			a.volume_db = -80.0
			a.position = at + Vector3(0, 1.5, 0)
			add_child(a)
			slots.append({"a": a, "clip": "", "t": 0.0, "from": 0.0, "end": 0.0, "k": 1.0})
		people[z] = 0
		_z[z] = {"slots": slots, "low": AudioServer.get_bus_effect(i, 0), "db": -80.0, "at": at, "level": L.level_at(at.y + 0.1)}
		for n in slots.size():
			_play(slots[n], _pick(z, n), true)

func _pool(z: String) -> Array:
	return (BAR if z == "balcony" else CLIPS).filter(func(clip: String) -> bool: return _streams.has(clip))

# The next clip for place n (0 main, 1 second) of a zone: another one than now, not the zone's other clip, and as a main
# clip none that is another zone's main clip.
func _pick(z: String, n: int) -> String:
	var mine: Array = _z[z].slots
	var free := _pool(z)
	for s: Dictionary in mine:
		free.erase(s.clip)
	var rest := free.duplicate()
	if n == 0:
		for o: String in _z:
			if o != z:
				free.erase(_z[o].slots[0].clip)
	if free.is_empty():
		free = rest
	if free.is_empty():
		return ""
	var left: Array = _bag.get(z, [])
	var new := free.filter(func(c: String) -> bool: return c in left)
	if new.is_empty():   # a new round
		left = _pool(z)
		new = free
	var clip := str(new.pick_random())
	left.erase(clip)
	_bag[z] = left
	return clip

# somewhere: start in the middle of the clip (when the game begins, so that not everything changes at once). s.end: when its
# turn is over.
func _play(s: Dictionary, clip: String, somewhere := false) -> void:
	if not _streams.has(clip):
		return
	var a: AudioStreamPlayer3D = s.a
	s.clip = clip
	a.stream = _streams[clip]
	var long := a.stream.get_length()
	s.t = randf() * long * 0.7 if somewhere else (randf() * (long - TURN) if long > TURN * 1.5 else 0.0)
	s.from = s.t
	s.end = minf(long, s.t + TURN) if long > TURN * 1.5 else long
	a.play.call_deferred(s.t)

# The knob of a party room, in dB (0 everywhere else).
func _knob(z: String) -> float:
	var snd: Node = party.get_node_or_null("sound")
	if snd == null or not z in ["attic", "room5"]:
		return 0.0
	var v: float = snd.loud(ZONES[z][0])
	return clampf(linear_to_db(pow(maxf(v, 1.0) / KNOB, 1.3)), KNOB_DB.x, KNOB_DB.y)

func _bus(name_: String, send: String) -> int:
	var i := AudioServer.get_bus_index(name_)
	if i < 0:
		AudioServer.add_bus()
		i = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, name_)
		AudioServer.set_bus_send(i, send)
	return i

func _load(clip: String) -> void:
	var path := "res://sounds/%s.ogg" % clip
	if not FileAccess.file_exists(path):
		push_warning("crowd_sound: missing " + path)
		return
	var s := AudioStreamOggVorbis.load_from_file(path)
	if s != null:
		s.loop = false
		_streams[clip] = s

func _count() -> void:
	for z: String in people:
		people[z] = 0
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null:
		return
	for g: Variant in crowd.guests:
		if is_instance_valid(g) and not crowd.is_gone(g):
			_add(g.global_position)
	if Net.client():   # the guests here are the mirror's copies
		for c: Node3D in get_tree().get_nodes_in_group("characters"):
			if c.is_visible_in_tree() and not c.is_in_group("bodies") and not c in crowd.guests:
				_add(c.global_position)
	var f: RefCounted = crowd.field
	if f != null:
		for i: int in f.pos.size():
			if f.gone[i] == 0:
				_add(f.pos[i])

func _zone_at(p: Vector3) -> String:
	var k := Rooms.room_at(p)
	if k == "" and p.y < 1.5 and (p.x < L.X0 or p.x > L.W or p.z < L.N or p.z > L.D):
		k = GARDEN
	return _zone_of.get(k, "")

func _add(p: Vector3) -> void:
	var z := _zone_at(p)
	if z != "":
		people[z] += 1

# How one with their feet at `ear` hears zone z: x = dB, y = how far away (index of DB and CUT).
func _hears(z: String, e: Dictionary, ear: Vector3) -> Vector2:
	var away := 0 if z == _zone_at(ear) else mini(1 + absi(L.level_at(maxf(0.0, ear.y)) - int(e.level)), 3)
	var goal := -80.0
	if people[z] > 0 or z == "balcony":
		goal = float(DB[away]) + _knob(z)
		if z != "balcony":
			goal += linear_to_db(clampf(sqrt(people[z] / FULL), 0.25, 1.0))
		if away == 1:
			var at: Vector3 = e.at
			goal -= FALLOFF * Vector2(ear.x - at.x, ear.z - at.z).length()
	return Vector2(goal, away)

func _process(dt: float) -> void:
	if _z.is_empty():
		return
	if _wall == null:
		var bus := AudioServer.get_bus_index("crowd")
		_wall = AudioServer.get_bus_effect(bus, 0)
	_wall.cutoff_hz = lerpf(_wall.cutoff_hz, 480.0 if muffled and (not Settings.pane or Garage.all_busy()) else 20500.0, 1.0 - exp(-6.0 * dt))
	_t -= dt
	if _t <= 0.0:
		_t = 0.7
		_count()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ears: Array[Vector3] = [cam.global_position - Vector3(0, 1.4, 0)]
	if Settings.pane:
		for p: Node3D in Net.players():
			if p != Net.local():
				ears.append(p.global_position)
	for z: String in _z:
		var e: Dictionary = _z[z]
		var away := 3
		var goal := -INF
		for ear: Vector3 in ears:   # the loudest and clearest of them (the fades below carry it over from one to the next)
			var h := _hears(z, e, ear)
			if h.x > goal or (h.x == goal and int(h.y) < away):
				goal = h.x
				away = int(h.y)
		e.db = move_toward(maxf(float(e.db), -45.0), maxf(goal, -45.0), FADE * dt)
		e.low.cutoff_hz = lerpf(e.low.cutoff_hz, CUT[away], minf(1.0, dt * 6.0))
		for n: int in e.slots.size():
			var c: Dictionary = e.slots[n]
			var a: AudioStreamPlayer3D = c.a
			if a.stream != null:
				c.t += dt
				if c.t >= c.end:
					_play(c, _pick(z, n))
				c.k = clampf(minf(c.t - c.from, c.end - c.t) / CROSS, 0.0, 1.0)
			a.volume_db = -80.0 if e.db <= -44.9 or c.k <= 0.001 else float(e.db) + n * SECOND + linear_to_db(sqrt(c.k))
