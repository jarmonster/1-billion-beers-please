# Job "fridge": the hallway fridge has run empty (`empty`; pickups_job.gd refuses "Take a beer" meanwhile). Carry a
# beer crate from a garage shelf to the fridge and click it. Shelves and the crate are bar_shift_job.gd's, so a crate
# fetched for the bar fills the fridge just as well (and the other way round). Or send a flatmate.
# In the quick lobby (Settings.quick) the fridge takes a crate at any time, job or not.
# Filling is a short scene at the open fridge (props/fridge_door.gd): the player stands still while the bottles slide in.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Garage = preload("res://scripts/garage.gd")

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
var _by: Node                # who is filling it

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_clear())
	Net.friend_left.connect(func(peer: int, _name: String) -> void:
		if _t >= 0.0 and Net.id_of(_by) == peer:
			_stop())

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
	empty = true
	_make_spot()
	_offer()
	_text = ""
	_update()

func _make_spot() -> void:
	if is_instance_valid(_spot):   # the quick lobby's
		_spot.queue_free()
	_fridge = _find_fridge()
	# A bit proud of the "Take a beer" spot, but lower, so the key on top stays free. Only live with a crate in the arms.
	_spot = Hotspot.make(_fridge, Vector3(0.76, 1.6, 0.8), Vector3(0, 0.9, 0.06), _fill, "Fill the fridge")
	_spot.collision_layer = 0

func _offer() -> void:
	_drop_shelves()
	_shelves = _shift()._shelf_spots(SHELF)

func _drop_shelves() -> void:
	for n in _shelves:
		if is_instance_valid(n):
			n.queue_free()
	_shelves.clear()

func _has_crate(p: Node) -> bool:
	return p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")) == _shift().SHELF_ITEMS[SHELF][1]

func _carrying() -> bool:   # any of them
	return Net.players().any(_has_crate)

func _door() -> Node3D:
	return _fridge.get_node("FridgeDoor") as Node3D

# The night is over, or somebody else has the floor.
func _interrupted() -> bool:
	var party := get_tree().get_first_node_in_group("party")
	return party != null and (party.over or party.stage == "ending" or (party.stage in ["police", "ambulance", "blackout"] and not party.easy))

# The door and the bottles, on the other computers too.
func _doors(method: String, args := []) -> void:
	_door().callv(method, args)
	Garage.tell(get_tree(), "fridge", [method, args])

func _fill() -> void:
	var player := Net.who()
	if _t >= 0.0:
		if player != _by:
			Net.flash(player, "%s is filling it" % Net.name_of(_by), 1.5)
		return
	if not _has_crate(player):
		if Net.running:
			Net.flash(player, "The fridge is empty", 1.5)
		return
	if jobs.busy or jobs.locked or player.frozen or jobs.claimed.has(ID) or _interrupted():
		return
	_by = player
	_t = 0.0
	_taken = false
	_crate = player.held
	_spot.collision_layer = 0
	_beer_spot(false)
	_pinned = not player.pinned
	player.pinned = true
	var by: Vector3 = _stand(player) - player.global_position
	if not Net.is_local(player):   # their body is moved on their computer
		player.teleport(_stand(player))
	player.look_at_point(_fridge.to_global(LOOK) - by if Net.is_local(player) else _fridge.to_global(LOOK))   # as seen from where they step to
	_doors("open", [false])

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
	var player: Node = _by if is_instance_valid(_by) else null
	if player == null or Net.as_player(player, _interrupted) or player.frozen or player.talk_to != null or Net.state(player).locked \
			or not (_taken or (is_instance_valid(_crate) and player.held == _crate)):
		_stop()
		if _taken:   # only the door was still closing
			Net.as_player(player, jobs.complete.bind(ID, true))
		return
	var before := _t
	_t += dt
	var door := _door()
	if before < door.SWING:
		if Net.is_local(player):
			player.move_and_collide((_stand(player) - player.global_position) * minf(dt / maxf(door.SWING - before, dt), 1.0))
		if _t >= door.SWING:
			if Net.is_local(player):
				door.pour(_from_crate, POUR)
				Garage.tell(get_tree(), "fridge", ["pour", [_fridge.to_local(player.global_position) * Vector3(1, 0, 1) + Vector3(0, 0.95, -0.3), POUR]])
			else:
				_doors_pour(Vector3(STAND.x, 0.95, STAND.z - 0.3), POUR)
	var poured: float = door.SWING + door.pour_time(POUR)
	if not _taken and _t >= poured:
		_taken = true
		_bottles.clear()
		player.take().queue_free()
		_doors("close")
	if _t >= poured + door.SHUT:
		_stop()
		Net.as_player(player, jobs.complete.bind(ID, true))

# Bottles out of nowhere in front of the fridge (the crate is not to be seen here): a flatmate's and a friend's.
func _doors_pour(base: Vector3, stagger: float) -> void:
	_door().pour(func(i: int) -> Vector3: return base + Vector3(-0.08 if i % 2 == 0 else 0.08, 0.0, 0.0), stagger)
	Garage.tell(get_tree(), "fridge", ["pour", [base, stagger]])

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
			_doors("shut")
	var player: Node = _by if is_instance_valid(_by) else null
	if _pinned and player != null and not Net.state(player).locked:   # a shift that began meanwhile keeps them tied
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
		_doors("shut")
	_drop_shelves()
	if is_instance_valid(_spot):
		_spot.queue_free()
	_spot = null

func _process(dt: float) -> void:
	if _mate and _interrupted():
		_mate = false
		_doors("shut")
	if _t >= 0.0:
		_fill_step(dt)
		return
	if Settings.quick and Net.going and not jobs.active.has(ID):
		if _shift() == null or _find_fridge() == null:
			return
		if not is_instance_valid(_spot):
			_make_spot()
		_spot.collision_layer = Hotspot.LAYER if _carrying() else 0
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
		_doors("open", [false])
		_doors_pour(MATE_AT + Vector3(0, 0.95, -0.3), MATE_POUR)
	return 1

func _mate_leaves() -> void:
	if _mate:
		_mate = false
		_doors("close")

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
