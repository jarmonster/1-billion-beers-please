# Underage guests (15 to 17) who got into the party. Registers no job: it counts the ones inside (party.kids, only written here) and
# puts "Send them home" on each of them.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Character = preload("res://scripts/character/character.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Sfx = preload("res://scripts/sfx.gd")

const SCAN := 0.25          # s between looks
const HEAD_K := 1.04        # a teenager's head is slightly bigger
const PACE := 1.15          # they keep moving: walking speed times this
const MAX_PAUSE := 2.0      # s they stand around at most (also at the bar)
const MOAN_T := 60.0        # s inside until the house chat complains
const LINE := "You: Party's over for you. Home."
const ANSWERS := ["But I'm nearly eighteen!", "Can I at least take a pizza?", "My mum thinks I'm revising.", "I was only looking for the toilet.",
	"This party was boring anyway.", "It's only a few months!", "Fine. Your music is old.", "Five more minutes?",
	"I'm telling my big brother.", "I had a shift at the bakery for this!"]

var random := false
var jobs: Node
var _spots := {}            # underage guest -> hotspot
var _inside_t := {}         # underage guest -> s inside
var _t := 0.0
var _warned := false
var _moaned := false

func setup(j: Node) -> void:
	jobs = j

func _exit_tree() -> void:
	var p := get_tree().get_first_node_in_group("party")
	if p != null:
		p.kids = 0

func _process(dt: float) -> void:
	_t += dt
	if _t < SCAN:
		return
	var step := _t
	_t = 0.0
	var found: Array = get_tree().get_nodes_in_group("guests").filter(_is_inside)
	for k: Variant in _spots.keys():
		if not k in found:
			_drop(k)
	for k: CharacterBody3D in found:
		if not _spots.has(k):
			_add(k)
		_inside_t[k] += step
		_keep_moving(k)
		if _inside_t[k] >= MOAN_T and not _moaned:
			_moaned = true
			var phone: Node = jobs.get_node_or_null("phone")
			if phone != null:
				phone.message("Sophie", "Why is there someone UNDERAGE at our party?? Send them home!")
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		party.kids = _spots.size()
	if not _warned and not _spots.is_empty():
		_warned = true
		_flash("Someone underage got in. Everything gets more dangerous.")

# In the house or garden, not waiting at the shot table and not already on the way home.
func _is_inside(g: Node) -> bool:
	if not g.has_meta("kid") or g.has_meta("door_guest") or g.has_meta("gone"):
		return false
	var b := g.get_node_or_null("Brain")
	if b == null or (not b.tasks.is_empty() and b.tasks[0].name == "leave"):
		return false
	var p: Vector3 = (g as Node3D).global_position
	return Rooms.room_at(p) != "" or Rooms.in_property(p)

func _add(k: CharacterBody3D) -> void:
	k.joints["neck"].scale = Character.HEAD_S * HEAD_K
	var h: float = 1.85 * float(k.template.get("height", 0.8))
	_spots[k] = Hotspot.make(k, Vector3(0.65, h, 0.65), Vector3(0, h * 0.5, 0), _send_home.bind(k), "Send them home")
	_inside_t[k] = 0.0

func _drop(k: Variant) -> void:
	if is_instance_valid(_spots[k]):
		_spots[k].queue_free()
	_spots.erase(k)
	_inside_t.erase(k)

func _keep_moving(k: CharacterBody3D) -> void:
	var b := k.get_node("Brain")
	if b.current == null or b.current.name != "wander":
		return
	if b.moving():
		b.speed = Character.WALK_SPEED * PACE
	else:
		b.current.pause = minf(b.current.pause, MAX_PAUSE)

func _send_home(k: CharacterBody3D) -> void:
	if not _spots.has(k):
		return
	_drop(k)
	var who := str(k.get_meta("guest_name", "Teen"))
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		party.kids = _spots.size()
		party.event("kid_home")
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		crowd.kick_out(k)
	_flash(LINE, 1.6)
	Sfx.play_any(self, "kid_reject")   # the user's recordings; at the shot table: door_shift_job.gd
	await get_tree().create_timer(1.6, false).timeout
	_flash(who + ": " + ANSWERS[randi() % ANSWERS.size()], 3.5)

func _flash(text: String, secs := 4.0) -> void:
	var hud: Node = jobs.get_node_or_null("hud")
	if hud != null:
		hud.flash(text, secs)
