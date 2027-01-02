# Job "unclog": a toilet clogs; E on it plays the unclog minigame.
# Quick lobby (Settings.quick): every toilet starts the game on a tap, clogged or not.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const SELF := "res://scripts/jobs/unclog_job.gd"
var random := true
var jobs: Node
var _key := ""
var _clog: Node3D
var _spot: Node
var _pos := Vector3.ZERO   # stand point at the clogged toilet
var _toilet: Node3D
var _playing := false
var _by: Node              # who is at it
var _quick := {}           # quick lobby: toilet key -> its hotspot
var _quick_by := {}        # ... -> who is playing there

func setup(j: Node) -> void:
	jobs = j
	jobs.register("unclog", self)
	j.completed.connect(func(id: String, _ok: bool) -> void:   # closed from outside (tutorial, F6)
		if id == "unclog":
			_clear())

# Three bathrooms share the name: say the floor.
func _where() -> String:
	return ["the ground floor", "the 1st floor", "the attic (next to the DJs)"][clampi(int(_key.get_slice(":", 0)), 0, 2)]

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _pick() -> Dictionary:
	var c := _crowd()
	if c == null:
		return {}
	var ok := []
	var busy := []   # in use right now: only if nothing else is free (a hero finishes first)
	for t: Dictionary in c.toilets():
		if not c.clogged(t.key):
			(busy if c.bathroom_occupied(t.key) else ok).append(t)
	if ok.is_empty():
		ok = busy
	return {} if ok.is_empty() else ok[randi() % ok.size()]

func can_start(_id: String) -> bool:
	return _key == "" and not _pick().is_empty()

func start(id: String) -> void:
	var t := _pick()
	_key = t.key
	_crowd().set_clogged(_key, true)
	var toilet: Node3D = t.toilet
	_clog = net_make({})
	_clog.position = Vector3(0, 0.36, 0.11)
	toilet.add_child(_clog)
	Net.mirror.add(_clog, SELF)
	_toilet = toilet
	_pos = t.pos
	_offer()

# The lump in the bowl (also the copy a co-op client shows).
static func net_make(_data: Dictionary) -> Node3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.12
	m.height = 0.1
	m.radial_segments = 8
	m.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.18, 0.08)
	m.material = mat
	mi.mesh = m
	return mi

func _offer() -> void:
	_spot = Hotspot.make(_toilet, Vector3(0.7, 1.0, 1.1), Vector3(0, 0.5, 0.15), _use.bind("unclog"), "Unclog the toilet")
	jobs.set_step("unclog", "Unclog the toilet: " + _where(), _pos)

func _use(id: String) -> void:
	var who := Net.who()
	if _playing:
		if who != _by:
			Net.flash(who, "%s is on it" % Net.name_of(_by), 1.5)
		return
	var g: Node = jobs.play("unclog", {"key": _key})
	if g == null:
		return
	_playing = true
	_by = who
	var ok: bool = await g.finished
	_playing = false
	if ok:
		Net.as_player(who, _done)
	else:
		load("res://scripts/acts/trophies.gd").note("fail", who)

func _done() -> void:
	if _key != "":
		jobs.complete("unclog", true)

func _clear() -> void:
	if _key == "":
		return
	_crowd().set_clogged(_key, false)
	_clog.queue_free()
	if is_instance_valid(_spot):
		_spot.queue_free()
	_key = ""

# ---------- quick lobby ----------

func _process(_dt: float) -> void:
	if not Settings.quick or not Net.going or _crowd() == null:
		return
	for t: Dictionary in _crowd().toilets():
		if not _quick.has(t.key):
			_quick[t.key] = Hotspot.make(t.toilet, Vector3(0.7, 1.0, 1.1), Vector3(0, 0.5, 0.15), _try.bind(t.key), "Unclog the toilet")
		_quick[t.key].collision_layer = 0 if t.key == _key else Hotspot.LAYER   # the job's own is there

func _try(key: String) -> void:
	var who := Net.who()
	if _quick_by.has(key):
		if _quick_by[key] != who:
			Net.flash(who, "%s is on it" % Net.name_of(_quick_by[key]), 1.5)
		return
	var g: Node = jobs.play("unclog", {"key": key})
	if g == null:
		return
	_quick_by[key] = who
	await g.finished
	_quick_by.erase(key)

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if _key == "" or _playing:
		return []
	return [{"id": "unclog", "label": "Unclog toilet", "stops": [{"at": _pos, "secs": 12.0, "carry": ""}]}]

func helper_begin(id: String) -> void:
	_spot.queue_free()
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _pos)

func helper_finish(_id: String) -> void:
	_done()

func helper_fail(_id: String) -> void:
	if _key != "":
		_offer()
