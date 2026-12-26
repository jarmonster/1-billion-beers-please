# The neighbours who come to the front door about the noise (part of job "calm", calm_job.gd drives it; no job of its own).
# visit(): one or two of them walk up from the street and knock; a click on one opens a short exchange (minigames/talk.gd,
# the "ask" form) -> signal talked(cheeky). gesture(): impatient. leave(happy): back to the street, gone.
extends Node

const Character := preload("res://scripts/character/character.gd")
const Templates := preload("res://scripts/character/templates.gd")
const Faces := preload("res://scripts/character/faces.gd")
const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const TalkStage := preload("res://scripts/party/talk_stage.gd")
const Garage := preload("res://scripts/garage.gd")

signal talked(cheeky: bool)

const STREET := Vector3(-3.0, 0.0, 20.0)
const DOOR := Vector3(-0.85, 0.0, 11.6)    # on the doorstep (front door: west wall, x = 0)
const SPOTS := [DOOR, Vector3(-1.75, 0.0, 11.15)]
const INSIDE := Vector3(0.9, 0.0, 11.6)    # where a flatmate answers it
const WALK := 1.15
const WALK_LIMIT := 18.0                   # then they are simply there
const KNOCK_T := 9.0
const TALK_T := 15.0
# [their name, intro, question, polite answer, cheeky answer, after polite, after cheeky]
const LINES := [
	["Mrs. Krause", "Do you have any idea what time it is?", "We can hear every word of every song. Will you turn that down?",
		"So sorry. It goes down right now.", "It's a party, not a library.", "Thank you. We will wait right here.", "Oh, a comedian. We wait. Not long."],
	["Mr. Krause", "My wife sent me. So here I am. In slippers.", "The bed is shaking. Can you turn it down and shut the windows?",
		"Of course. Give me a minute.", "Have you tried dancing to it?", "Good lad. Quickly, please.", "I have a hip. Turn. It. Down."],
	["Mrs. Krause", "Young man. I was asleep.", "The glasses are walking off my shelf. Will you turn it down?",
		"Right away. Sorry for waking you.", "Want a shot? Helps you sleep.", "Well. At least you have manners.", "I have the police on speed dial."],
]

var random := false
var jobs: Node
var _come: Array = []      # {"c", "path", "t", "there", "to"}
var _go: Array = []
var _spoken := false
var _knock := 0.0
var _rng := RandomNumberGenerator.new()
var _line := 0
var _by: Node              # who is talking to them

func setup(j: Node) -> void:
	jobs = j
	_rng.randomize()

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func is_here() -> bool:
	return not _come.is_empty()

func arrived() -> bool:
	return is_here() and bool(_come[0].there)

# The one the flatmate or the guide goes to.
func targets() -> Array:
	return [] if _spoken else _come.map(func(w: Dictionary) -> Node3D: return w.c)

# ---------- looks: older, straight out of bed, not party guests ----------

func _looks() -> Array:
	var man: Dictionary = Templates.ALL["NEIGHBOUR"].duplicate()
	man.merge({"face_id": 1, "hair": Templates.GREY, "hair_style": 1, "acc": 4,   # bald, glasses
		"top": Templates.WINE, "top2": Templates.SKY, "accent": Templates.SAND, "top_style": 6,   # gown over the pyjama top
		"legs": Templates.SKY, "leg_style": 2, "shoes": Templates.BROWN, "sole": Templates.BROWN,
		"build": 1.14, "belly": 0.08, "height": 0.97}, true)
	var woman: Dictionary = Templates.ALL["NEIGHBOUR"].duplicate()
	woman.merge({"female": true, "face_id": float(Faces.MEN + 3), "hair": Templates.GREY, "hair_style": 10, "acc": 4,
		"top": Templates.LILAC, "top2": Templates.WHITE, "accent": Templates.WHITE, "top_style": 6,   # cardigan
		"legs": Templates.PINK.lightened(0.3), "leg_style": 2, "shoes": Templates.PINK, "sole": Templates.PINK,
		"build": 1.02, "belly": 0.04, "height": 0.91}, true)
	return [man, woman]

# ---------- coming and going ----------

func visit() -> void:
	if is_here():
		return
	_spoken = false
	_knock = 0.0
	_line = _rng.randi() % LINES.size()
	var looks := _looks()
	var first := 0 if str(LINES[_line][0]).begins_with("Mr.") else 1
	for i in (2 if _rng.randf() < 0.6 else 1):
		var c: CharacterBody3D = Character.new()
		c.position = STREET + Vector3(i * 0.8, 0.05, i * 0.5)
		get_tree().current_scene.add_child(c)
		c.setup(looks[(first + i) % 2])
		c.collision_mask &= ~c.collision_layer   # they push through the crowd at the door instead of getting stuck
		Hotspot.make(c, Vector3(0.85, 1.9, 0.85), Vector3(0, 0.95, 0), talk, "Talk to the neighbours")
		_come.append(_walker(c, SPOTS[i]))

func _walker(c: CharacterBody3D, to: Vector3) -> Dictionary:
	var path := NavigationServer3D.map_get_path(c.get_world_3d().navigation_map, c.global_position, to, true)
	return {"c": c, "to": to, "path": path, "t": 0.0, "there": false}

# One physics frame of walking; true once there.
func _walk(w: Dictionary, dt: float) -> bool:
	var c: CharacterBody3D = w.c
	w.t += dt
	if (w.path as PackedVector3Array).is_empty() and float(w.t) < 2.0:   # the navmesh was not ready yet: ask again
		w.path = NavigationServer3D.map_get_path(c.get_world_3d().navigation_map, c.global_position, w.to, true)
		if (w.path as PackedVector3Array).is_empty():
			c.move_dir = Vector3.ZERO
			return false
	var path: PackedVector3Array = w.path
	while path.size() > 0 and Vector2(path[0].x - c.global_position.x, path[0].z - c.global_position.z).length() < 0.25:
		path.remove_at(0)
	w.path = path
	if path.is_empty() or float(w.t) > WALK_LIMIT:
		c.move_dir = Vector3.ZERO
		if Vector2(c.global_position.x - w.to.x, c.global_position.z - w.to.z).length() > 0.5:
			c.global_position = w.to
		return true
	var d := path[0] - c.global_position
	d.y = 0.0
	c.move_dir = d.normalized() * WALK
	return false

func _physics_process(dt: float) -> void:
	for w: Dictionary in _come:
		if not w.there and _walk(w, dt):
			w.there = true
			w.c.face(Vector3(0.0, 0.0, (w.to as Vector3).z))
			if w == _come[0]:
				Net.flash(null, "Knock knock. The neighbours are at the front door.", 4.0)
	for w: Dictionary in _go.duplicate():
		if _walk(w, dt):
			_go.erase(w)
			w.c.queue_free()
	if arrived() and not _spoken and not Garage.all_busy() and not _talking():
		_knock -= dt
		if _knock <= 0.0:
			_knock = KNOCK_T
			_rap()

func _rap() -> void:
	var c: CharacterBody3D = _come[0].c
	c.knock()
	Garage.sfx(get_tree(), "knock", Vector3(0.0, 1.3, DOOR.z))

func gesture() -> void:
	if not is_here():
		return
	for w: Dictionary in _come:
		if w.there:
			w.c.threaten()
	if not _spoken and arrived():
		_knock = KNOCK_T
		_rap.call_deferred()

func leave(happy: bool) -> void:
	for w: Dictionary in _come:
		var c: CharacterBody3D = w.c
		_no_hotspot(c)
		if happy:
			c.shrug()
		else:
			c.threaten()
		_go.append(_walker(c, STREET))
	_come.clear()

func _no_hotspot(c: Node) -> void:
	var h := c.get_node_or_null("Hotspot")
	if h != null:
		h.free()

# Somebody has spoken to them (the player, or a flatmate).
func hush() -> void:
	_spoken = true
	for w: Dictionary in _come:
		_no_hotspot.call_deferred(w.c)

# ---------- the exchange ----------

func _talking() -> bool:
	return _by != null and is_instance_valid(_by)

func talk() -> void:
	var who := Net.who()
	if _talking() and who != _by and not _spoken:
		Net.flash(who, "%s is talking to them" % Net.name_of(_by), 1.5)
		return
	var party := get_tree().get_first_node_in_group("party")
	if _spoken or not is_here() or jobs.busy or (party != null and (not party.hands_free() or party.stage == "ambulance")):
		if not _spoken and is_here() and not jobs.busy:
			Net.flash(who, "Not now", 1.5)
		return
	var c: CharacterBody3D = _come[0].c
	var player := Net.who()
	if player != null:
		c.face(player.global_position)
	var l: Array = LINES[_line]
	var g: Node = jobs.play("talk", {"npc": c, "name": l[0], "intro": l[1], "time": TALK_T,
		"ask": {"line": l[2], "answers": [l[3], l[4]], "good": l[5], "bad": l[6]}})
	if g == null:
		return
	_by = player
	var stage: Node = null
	if player != null:
		if Net.is_local(player):
			stage = TalkStage.stage(player, c, false)   # they stay on the doorstep
		else:
			player.hold_talk(c)
	var ok: bool = await g.finished
	TalkStage.release(stage)
	_by = null
	if player != null and is_instance_valid(player) and not Net.is_local(player):
		player.hold_talk(null)
	if g.result.get("quit", false) or _spoken or not is_here() or (Net.running and not ok and g.result.is_empty()):   # (left mid-talk)
		return
	hush()
	Net.as_player(player, func() -> void: talked.emit(int(g.result.get("choice", 0)) != 0))
