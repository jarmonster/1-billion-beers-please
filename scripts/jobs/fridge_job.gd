# Job "fridge": the hallway fridge has run empty (`empty`; pickups_job.gd refuses "Take a beer" meanwhile). Carry a
# beer crate from a garage shelf to the fridge and click it. Shelves and the crate are bar_shift_job.gd's, so a crate
# fetched for the bar fills the fridge just as well (and the other way round). Or send a flatmate.
# Filling is a short scene at the open fridge (props/fridge_door.gd): the player stands still while the bottles slide in.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")

const ID := "fridge"
const SHELF := "shelf_beer"
const POUR := 0.08         # s between two bottles
const MATE_POUR := 0.14    # a flatmate takes their time
const STAND := Vector3(-0.15, 0, 1.3)     # fridge-local: clear of the swinging door
const MATE_AT := Vector3(-0.22, 0, 0.98)
const LOOK := Vector3(0, 0.6, 0.15)

var random := true
var jobs: Node
var empty := false
var _fridge: Node3D
var _spot: Area3D
var _shelves: Array[Node] = []
var _text := ""
var _t := -1.0              # s into the player's fill (< 0: not filling)
var _crate: Node3D          # the one being emptied
var _taken := false         # ... it is empty and gone: from here on the fridge counts as filled
var _bottles: Array = []    # its bottle mesh, hidden while the bottles are out
var _pinned := false        # player.pinned was set here
var _mate := false          # a flatmate is at the open fridge

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_clear())

func _shift() -> Node:
	return jobs.modules.get("bar_shift")

func _find_fridge() -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == "hall_fridge":
			return n as Node3D
	return null

func can_start(_id: String) -> bool:
	return _t < 0.0 and _shift() != null and _shift()._shelf_node(SHELF) != null and _find_fridge() != null

func start(_id: String) -> void:
	_fridge = _find_fridge()
	empty = true
	# A bit proud of the "Take a beer" spot, but lower, so the key on top stays free. Only live with a crate in the arms.
	_spot = Hotspot.make(_fridge, Vector3(0.76, 1.6, 0.8), Vector3(0, 0.9, 0.06), _fill, "Fill the fridge")
	_spot.collision_layer = 0
	_offer()
	_text = ""
	_update()

func _offer() -> void:
	_drop_shelves()
	_shelves = _shift()._shelf_spots(SHELF)

func _drop_shelves() -> void:
	for n in _shelves:
		if is_instance_valid(n):
			n.queue_free()
	_shelves.clear()

func _carrying() -> bool:
	return _shift()._held_item() == _shift().SHELF_ITEMS[SHELF][1]

func _door() -> Node3D:
	return _fridge.get_node("FridgeDoor") as Node3D

func _player() -> Node:
	return Net.who()

# The night is over, or somebody else has the floor.
func _interrupted() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	return party != null and (party.over or party.stage == "ending" or (party.stage in ["police", "ambulance", "blackout"] and not party.easy))

func _fill() -> void:
	var player := _player()
	if jobs.busy or jobs.locked or _t >= 0.0 or player.frozen or not _carrying() or jobs.claimed.has(ID) or _interrupted():
		return
	_t = 0.0
	_taken = false
	_crate = player.held
	_spot.collision_layer = 0
	_beer_spot(false)
	_pinned = not player.pinned
	player.pinned = true
	var by: Vector3 = _stand(player) - player.global_position
	player.look_at_point(_fridge.to_global(LOOK) - by)   # as seen from where they step to
	_door().open(false)

# "Take a beer" (pickups_job.gd) keeps quiet while the scene runs.
func _beer_spot(on: bool) -> void:
	for n: Node in _fridge.get_children():
		if n is Area3D and str(n.get("hint")) == "Take a beer":
			(n as Area3D).collision_layer = Hotspot.LAYER if on else 0

# Where the player steps to, so that the door misses them and they see in.
func _stand(player: Node3D) -> Vector3:
	var at := _fridge.to_local(player.global_position)
	return _fridge.to_global(Vector3(clampf(at.x, -0.45, STAND.x + 0.3), at.y, clampf(at.z, STAND.z, 1.8)))

func _fill_step(dt: float) -> void:
	var player := _player()
	if player == null or _interrupted() or player.frozen or player.talk_to != null or jobs.locked \
			or not (_taken or (is_instance_valid(_crate) and player.held == _crate)):
		_stop()
		if _taken:   # only the door was still closing
			jobs.complete(ID, true)
		return
	var before := _t
	_t += dt
	var door := _door()
	if before < door.SWING:
		player.move_and_collide((_stand(player) - player.global_position) * minf(dt / maxf(door.SWING - before, dt), 1.0))
		if _t >= door.SWING:
			door.pour(_from_crate, POUR)
	var poured: float = door.SWING + door.pour_time(POUR)
	if not _taken and _t >= poured:
		_taken = true
		_bottles.clear()
		player.take().queue_free()
		door.close()
	if _t >= poured + door.SHUT:
		_stop()
		jobs.complete(ID, true)

# Where bottle i comes from: its place in the crate the player holds, row by row. The crate's own bottles go as they leave.
func _from_crate(i: int) -> Vector3:
	if i == 0:
		_bottles = _crate.find_children("*", "MeshInstance3D", false, false).filter(
			func(mi: MeshInstance3D) -> bool: return mi.get_aabb().end.y > 0.21)
		for mi: MeshInstance3D in _bottles:
			mi.visible = false
	return _fridge.to_local(_crate.to_global(Vector3(-0.08 if i % 2 == 0 else 0.08, 0.03, [-0.15, 0.0, 0.15][(i / 2) % 3])))

# Ends the player's fill, finished or cut short (then the crate keeps its bottles).
func _stop() -> void:
	if _t < 0.0:
		return
	_t = -1.0
	for mi: Variant in _bottles:
		if is_instance_valid(mi):
			mi.visible = true
	_bottles.clear()
	if is_instance_valid(_fridge):
		_beer_spot(true)
		if not _door().is_shut():
			_door().shut()
	var player := _player()
	if _pinned and player != null and not jobs.locked:   # a shift that began meanwhile keeps them tied
		player.pinned = false
	_pinned = false

func _update() -> void:
	var text := "Get a beer crate from the garage"
	var where: Vector3 = _fridge.global_position
	if jobs.claimed.has(ID):
		text = "%s is on it" % jobs.claimed[ID]
	elif _carrying():
		text = "Fill the hallway fridge"
	else:
		where = _shift()._shelf_node(SHELF).global_position
	if text != _text:
		_text = text
		jobs.set_step(ID, text, where)

func _clear() -> void:
	empty = false
	_stop()
	if _mate:   # done some other way
		_mate = false
		_door().shut()
	_drop_shelves()
	if is_instance_valid(_spot):
		_spot.queue_free()
	_spot = null

func _process(dt: float) -> void:
	if _mate and _interrupted():
		_mate = false
		_door().shut()
	if _t >= 0.0:
		_fill_step(dt)
		return
	if not jobs.active.has(ID) or not is_instance_valid(_spot):
		return
	_spot.collision_layer = Hotspot.LAYER if _carrying() and not jobs.claimed.has(ID) else 0
	_update()

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if not jobs.active.has(ID) or _t >= 0.0 or _shift()._shelf_node(SHELF) == null:
		return []
	return [{"id": ID, "label": "Fill the fridge", "stops": [
		{"at": _shift()._shelf_front(SHELF), "secs": 3.0, "carry": _shift().SHELF_ITEMS[SHELF][0]},
		{"at": _fridge.to_global(MATE_AT), "face": _fridge.global_position, "secs": 4.0, "carry": "", "wait": _mate_arrived}]}]

# The flatmate is there (tasks.gd asks before they start to work): the door opens, the bottles go in.
func _mate_arrived(_dt: float) -> int:
	if not _interrupted():
		_mate = true
		_door().open(false)
		_door().pour(func(i: int) -> Vector3: return MATE_AT + Vector3(-0.08 if i % 2 == 0 else 0.08, 0.95, -0.3), MATE_POUR)
	return 1

func _mate_leaves() -> void:
	if _mate:
		_mate = false
		_door().close()

func helper_begin(id: String) -> void:
	_drop_shelves()
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _fridge.global_position)
	_text = ""

# The player takes the crate off the flatmate and fills the fridge themself.
func helper_takeover(_id: String) -> void:
	_mate_leaves()
	jobs.modules["restock_bar"].give("beer")
	if jobs.active.has(ID):
		_offer()
		_text = ""
		_update()

func untouched(_id: String) -> bool:
	return not _carrying()

func helper_finish(_id: String) -> void:
	_mate_leaves()
	jobs.complete(ID, true)

func helper_fail(_id: String) -> void:
	_mate_leaves()
	if jobs.active.has(ID):
		_offer()
		_text = ""
