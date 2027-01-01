# Ambulance (party.gd module). Somebody lies passed out (jobs/fresh_air_job.gd) and nobody helps for WAIT s: siren, it backs
# into the driveway, two paramedics carry the stretcher in along the navmesh (stretcher_route.gd), lift the person on and carry
# them out; the crowd makes way (crowd.make_way). The game goes on meanwhile. The wait runs on in full-screen games, but the
# warning always comes first, HINT s before it. party.event("ambulance") when it arrives.
# The second visit of a night ends it: ending.show_ending("WASTED") once the stretcher is in the car, NIGHT_T s at the latest.
# Everything moves along a plan, nothing by physics: it cannot get stuck. No way there: they fade out and in again.
# Model, people and routes are made HINT s ahead, a bit per frame.
# Co-op: one count for the whole house (players' blackouts are no visits), so the second ambulance of the night ends it for
# everybody, however many play. The host runs the visit and tells the clients what the mirror cannot see (siren, doors, stretcher).
# Command line: `-- --ambulance[=visits so far]`: with somebody on the floor it comes at once.
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Merge = preload("res://scripts/merge.gd")
const Medic = preload("res://scripts/props/medic.gd")
const Route = preload("res://scripts/party/stretcher_route.gd")
const Sfx = preload("res://scripts/sfx.gd")

const ID := "fresh_air"
const WAIT := 100.0         # s on the floor, times party.patience()
const HINT := 25.0          # s before that: a warning
const RELIEF := 3.0         # s of it given back per second somebody is helping
const NIGHT_T := 60.0       # second visit: the night is over this long after the arrival at the latest
const FAST := 1.9           # m/s with the empty stretcher ...
const SLOW := 1.3           # ... and with somebody on it
const UP := 0.80            # height of the handles while they carry
const REACH := Vector2(0.55, 1.28)   # ... as low and as high as they get them to keep it level on the stairs
const GRIP := 1.12          # handles: from the middle, height, half width
const GRIP_Y := 0.55
const GRIP_X := 0.22
const FLOOR_H := 0.16       # handles above the floor when it lies there, legs folded
const REACH_BED := 0.17     # drawing up the blanket: this near to the middle from either end
const SIDE := 0.66          # person's middle -> stretcher's middle
const REAR := 2.66          # the car's middle -> its back doors
const PARK := Vector3(-4.0, 0.0, 17.0)
const LANE_Z := 29.0        # the far side of the street: the police use the near one
const IN := [Vector3(-36, 0, LANE_Z), Vector3(-14, 0, LANE_Z), Vector3(5, 0, LANE_Z)]   # past the driveway ...
const BACK := [Vector3(5, 0, LANE_Z), Vector3(-4, 0, LANE_Z), PARK]                      # ... and in backwards
const OUT := [PARK, Vector3(-4, 0, LANE_Z), Vector3(5, 0, LANE_Z)]
const AWAY := [Vector3(5, 0, LANE_Z), Vector3(20, 0, LANE_Z), Vector3(42, 0, LANE_Z)]
const LOAD_Z := PARK.z - REAR + 0.15 + 1.17   # the stretcher in the car
const LOAD_Y := 0.17                          # ... its height there
const OUT_Z := PARK.z - REAR - 0.55 - Route.HALF    # ... behind the car

var party: Node
var visits := 0
var on_site := false        # ambulance or paramedics on the property
var car: Node3D
var medics: Array[CharacterBody3D] = []
var stretcher: Node3D
var patient: CharacterBody3D
var state := ""             # for tests: what is going on
var _lying := 0.0
var _seen := 0.0            # jobs._clock up to which _lying has counted
var _who: Node = null
var _hinted := false
var _on := false
var _ready_ := false
var _building := false
var _router: Route
var _siren: AudioStreamPlayer3D
var _flat := 0.0
var _head := 1.0            # 1: the stretcher's head end is in front
var _loaded := false
var _now := false           # --ambulance
var _way_t := 0.0
var _thinking := false
var _car_way := -1.0        # the front end points away from the car (-1, on the way in) or at it

var _shape := {}            # the patient's outline for the blanket (medic.gd measure), empty: the plain one
var _measuring := false
var _up := 0.0              # they lie this much higher, so as not to sink into the mattress
var _covered: Array[Node3D] = []

const NET := ["net_rig"]
var _rig_t := 0.0

# The same person's body once more, but only its shapes: reading the real meshes back is slow (merge.gd).
class Body extends "res://scripts/character/character.gd":
	var parts := []   # [joint, triangles, origin]
	func _add(parent: Node3D, b: Buf, origin: Vector3) -> void:
		parts.append([String(parent.name), b.v, origin])
		if parent.name == &"hand_r":   # character.gd takes that hand's mesh in its hand
			parent.add_child(MeshInstance3D.new())

func setup(p: Node) -> void:
	party = p
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ambulance"):
			_now = true
			visits = int(a.get_slice("=", 1)) if a.contains("=") else 0

func _world() -> Node:
	return party.get_parent()

func _jobs() -> Node:
	return get_tree().get_first_node_in_group("jobs")

func _player() -> CharacterBody3D:
	return Net.who()

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _flash(text: String, secs := 5.0) -> void:
	Net.flash(null, text, secs)

# ---------- waiting ----------

func _process(_dt: float) -> void:
	if Net.client():
		_nudge_player()   # the host's stretcher pushes this computer's own player
		return
	if _on or Settings.practice or party.stage == "ending":
		return
	var j := _jobs()
	var cr := _crowd()
	if j == null or cr == null or not cr.built or cr.field == null or not j.modules.has(ID):
		return
	var m: Node = j.modules[ID]
	var dt: float = j._clock - _seen   # this node stands still in a full-screen game, that clock does not
	_seen = j._clock
	if m.guest != _who:
		_who = m.guest
		_lying = 0.0
		_hinted = false
	if _who == null:
		return
	if m.state != "down":
		_lying = maxf(_lying - RELIEF * dt, 0.0)
		return
	var wait := WAIT * float(party.patience())
	_lying += dt
	if not _hinted:
		_lying = minf(_lying, wait - HINT)
	if j.busy and not Net.running:
		return
	if not _hinted and (_lying >= wait - HINT or _now):
		_hinted = true
		_prepare()
		if not _now:
			_flash("They don't look good. Get them some air!" if visits == 0 else "They don't look good. A second ambulance ends the party!", 6.0)
	if (_lying >= wait or _now) and _ready_ and not party.stage in (["ending"] if Net.running else ["ending", "blackout"]):
		var g: CharacterBody3D = m.hand_over()
		if g != null:
			_now = false
			_visit(g)

# Car, stretcher, two people and the maps for the route, one thing per frame. They wait out of sight and are kept.
func _prepare() -> void:
	if _ready_ or _building:
		return
	_building = true
	Sfx.generated("siren_ambulance", _make_siren)
	await get_tree().process_frame
	stretcher = Catalog.make("stretcher")
	_put_away(stretcher)
	await get_tree().process_frame
	car = Catalog.make("ambulance")
	_put_away(car)
	_car_solid(false)
	for look: Dictionary in Templates.PARAMEDIC:
		await get_tree().process_frame
		var c: CharacterBody3D = Character.new()
		c.setup(look)
		await get_tree().process_frame
		_put_away(c)
		c.set_physics_process(false)   # always moved by hand
		c.collision_layer = 0
		c.collision_mask = 0
		c.anim_speed = 0.0
		medics.append(c)
	var grids: Array = _crowd().field.grids
	_router = Route.new(grids)
	await _thread(func() -> void:
		for l in grids.size():
			_router._grid(l))
	_building = false
	_ready_ = true

func _put_away(n: Node3D) -> void:
	n.visible = false
	n.position = Vector3(0, -40, 60)
	n.process_mode = Node.PROCESS_MODE_DISABLED
	if n.get_parent() == null:
		_world().add_child(n)

func _bring(n: Node3D) -> void:
	n.visible = true
	n.process_mode = Node.PROCESS_MODE_INHERIT

func _thread(what: Callable) -> void:
	var task := WorkerThreadPool.add_task(what, false, "ambulance")
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)

# ---------- small steps ----------

# Next frame in which the world goes on; returns its length.
func _frame() -> float:
	await get_tree().process_frame
	while not is_inside_tree() or get_tree().paused or not can_process():
		if is_inside_tree():
			await get_tree().process_frame
		else:   # "Menu" or "Play again" while they are still on their way: this scene is about to be freed, so no frame comes any more
			await tree_entered
	return get_process_delta_time()

# Calls step(k) every frame for k 0..1.
func _run(secs: float, step: Callable = Callable()) -> void:
	var t := 0.0
	while t < secs:
		t += await _frame()
		if step.is_valid():
			step.call(minf(t / secs, 1.0))

static func _ease(k: float) -> float:
	return smoothstep(0.0, 1.0, k)

func _bezier(c: Array, t: float) -> Vector3:
	return (c[0] as Vector3).lerp(c[1], t).lerp((c[1] as Vector3).lerp(c[2], t), t)

func _drive(curve: Array, secs: float, reverse: bool, ease_in: float, ease_out: float) -> void:
	await _run(secs, func(k: float) -> void:
		var u := k
		if ease_in > 0.0 and ease_out > 0.0:
			u = _ease(k)
		elif ease_out > 0.0:
			u = 1.0 - (1.0 - k) * (1.0 - k)
		elif ease_in > 0.0:
			u = k * k
		var at := _bezier(curve, u)
		var dir := _bezier(curve, minf(u + 0.01, 1.0)) - _bezier(curve, maxf(u - 0.01, 0.0))
		at.y = -0.07 if at.z > 23.9 else 0.0
		var moved := Vector2(at.x - car.position.x, at.z - car.position.z).length()
		car.position = at
		if reverse:
			dir = -dir
		if dir.length() > 0.001:
			car.rotation.y = atan2(dir.x, dir.z)
		car.get_node("Flasher").roll(-moved if reverse else moved))

func _car_solid(on: bool) -> void:
	for n: Node in car.find_children("*", "StaticBody3D", true, false):
		(n as StaticBody3D).collision_layer = 1 if on else 0

func _player_at_car() -> bool:
	return _near_car(0.0)

# A player in the car's way (co-op: any of them), `front`: only those on the house's side of z.
func _near_car(front: float) -> bool:
	return (Net.players() if Net.running else [_player()]).any(func(p: Node3D) -> bool:
		var d: Vector3 = car.global_basis.inverse() * (p.global_position - car.global_position)
		return absf(d.x) < 1.4 and absf(d.z) < 3.0 and d.y < 2.5 and (front == 0.0 or p.global_position.z > front))

func _legs(k: float) -> void:   # 1 = standing on them, 0.1 = folded
	(stretcher.get_node("Legs") as Node3D).scale.y = k

# Straight over to `to`, turning to `yaw` on the last bit, at a walk.
func _step_to(who: Array, to: Array, yaw: Array, secs: float) -> void:
	var from := []
	var was := []
	for i in who.size():
		var c: CharacterBody3D = who[i]
		from.append(c.global_position)
		was.append(c.rotation.y)
		c.anim_speed = c.global_position.distance_to(to[i]) / secs / c.model.scale.x
	await _run(secs, func(k: float) -> void:
		for i in who.size():
			who[i].global_position = (from[i] as Vector3).lerp(to[i], _ease(k))
			who[i].rotation.y = lerp_angle(was[i], yaw[i], _ease(k)))
	for c: CharacterBody3D in who:
		c.anim_speed = 0.0

# A longer way on foot along points, both at once.
func _walk(who: Array, ways: Array, speed: float) -> void:
	var on := []
	for i in who.size():
		on.append(0)
	while true:
		var dt: float = await _frame()
		var busy := false
		for i in who.size():
			var c: CharacterBody3D = who[i]
			var left := speed * dt
			while on[i] < ways[i].size() and left > 0.0:
				var d: Vector3 = ways[i][on[i]] - c.global_position
				if d.length() <= left:
					c.global_position = ways[i][on[i]]
					left -= d.length()
					on[i] += 1
				else:
					c.global_position += d.normalized() * left
					c.rotation.y = lerp_angle(c.rotation.y, atan2(d.x, d.z), 1.0 - exp(-dt * 9.0))
					left = 0.0
			var going: bool = on[i] < ways[i].size()
			c.anim_speed = speed / c.model.scale.x if going else 0.0
			busy = busy or going
		if not busy:
			return

func _fade(who: Array, from: float, to: float, secs := 0.4) -> void:
	await _run(secs, func(k: float) -> void:
		for c: CharacterBody3D in who:
			c.set_ghost(lerpf(from, to, k)))

# ---------- the stretcher ----------

# Puts everything where it belongs with the stretcher's middle at `mid` (floor), front end towards yaw: stretcher, patient,
# and (as far as given) the carriers with their hands on the handles. hf, hr: handles above the floors yf, yr at both ends.
func _set_rod(mid: Vector3, yaw: float, yf: float, yr: float, hf: float, hr: float, front: CharacterBody3D, rear: CharacterBody3D, sway := 0.0) -> void:
	var d := Vector3(sin(yaw), 0, cos(yaw))
	var a := yf + hf
	var b := yr + hr
	var z := (d + Vector3.UP * (a - b) / (2.0 * GRIP)).normalized() * _head
	var x := Vector3.UP.cross(z).normalized()
	var basis_ := Basis(x, z.cross(x), z).rotated(z, sway)
	var st := Transform3D(basis_, Vector3(mid.x, (a + b) * 0.5, mid.z) - basis_.y * GRIP_Y)
	stretcher.global_transform = st
	_set_patient()
	for i in 2:
		var c := front if i == 0 else rear
		if c == null:
			continue
		var s := 1.0 - 2.0 * i
		c.global_position = Vector3(mid.x, yf if i == 0 else yr, mid.z) + d * Route.HALF * s
		c.rotation.y = yaw
		_grab(c, _head * s)

# Hands on the handles of the stretcher's end e (1 head, -1 feet).
func _grab(c: CharacterBody3D, e: float) -> void:
	var st := stretcher.global_transform
	c.hold_at(st * Vector3(-GRIP_X, GRIP_Y, GRIP * e), st * Vector3(GRIP_X, GRIP_Y, GRIP * e))

func _set_patient() -> void:
	if patient != null and _flat >= 1.0 and is_instance_valid(patient):   # head towards the pillow
		patient.global_transform = stretcher.global_transform.orthonormalized() * Transform3D(Basis(Vector3.UP, PI), Vector3(0, GRIP_Y + _up, 0))

# Carries it along a plan, in step.
func _carry(plan: Dictionary, speed: float, front: CharacterBody3D, rear: CharacterBody3D) -> void:
	var t := 0.0
	var idx := 0.0
	var length: float = plan.len
	_way_t = 0.0
	while t < length:
		var dt: float = await _frame()
		var v := speed * clampf(minf((t + 0.12) / 0.7, (length - t + 0.15) / 0.8), 0.0, 1.0)
		t = minf(t + v * dt, length)
		idx = Route.index(plan, t, idx)
		var at: Array = Route.at(plan, idx)
		var yf: float = at[2]
		var yr: float = at[3]
		var hf := clampf(UP + (yr - yf) * 0.5, REACH.x, REACH.y)   # level on the stairs as far as their arms allow
		var hr := clampf(UP + (yf - yr) * 0.5, REACH.x, REACH.y)
		for c: CharacterBody3D in [front, rear]:
			c.anim_speed = v
		rear._phase = front._phase
		var a := TAU * float(front._phase)
		var go := clampf(v / speed, 0.0, 1.0)
		var bob := 0.010 * go * cos(2.0 * a)
		_set_rod(at[0], at[1], yf, yr, hf + bob, hr + bob, front, rear, 0.022 * go * sin(a))
		_nudge_player()
		_way_t -= dt
		if _way_t <= 0.0:
			_way_t = 0.15
			_lane(plan, int(plan.first) + int(idx))
	for c: CharacterBody3D in [front, rear]:
		c.anim_speed = 0.0

# The crowd keeps free what lies ahead (and what the rear one still stands on).
func _lane(plan: Dictionary, i: int) -> void:
	var p: PackedVector3Array = plan.path
	var pts := PackedVector3Array()
	var k := maxi(i - roundi((2.0 * Route.HALF + 0.3) / Route.DS), 0)
	while k < mini(i + roundi(4.5 / Route.DS), p.size()):
		pts.append(p[k])
		k += 4
	_make_way(pts, stretcher.global_position)

func _make_way(pts: PackedVector3Array, look := Vector3.ZERO) -> void:
	var cr := _crowd()
	if cr != null:
		cr.make_way(pts, look)

# The player is pushed softly to the side of the stretcher; the carriers themselves do the rest (player.gd _squeeze).
func _nudge_player() -> void:
	var pl := _player()
	if pl == null or pl.frozen or stretcher == null or not is_instance_valid(stretcher) or not stretcher.visible:
		return
	var st := stretcher.global_transform
	var o := pl.global_position - st.origin
	if absf(o.y) > 1.2:
		return
	var z := Vector3(st.basis.z.x, 0, st.basis.z.z).normalized()
	var x := z.cross(Vector3.UP)
	var off := o.dot(x)
	if absf(o.dot(z)) < Route.HALF + 0.3 and absf(off) < 0.6:
		var to := x * (1.0 if off >= 0.0 else -1.0)
		var motion := to * 1.6 * get_process_delta_time()
		if pl.test_move(pl.global_transform, to * 0.25):   # a wall there: along it, let them pass
			motion = z * signf(o.dot(z)) * 1.6 * get_process_delta_time()
		pl.move_and_collide(motion)

# ---------- the visit ----------

func _visit(g: CharacterBody3D) -> void:
	_on = true
	patient = g
	_loaded = false
	_flat = 0.0
	_shape = {}
	_up = 0.0
	if Net.running:
		get_tree().process_frame.connect(_send_rig)
	await _drive_in()
	var second := visits >= 2
	if second:
		_last_call()
	party.event("ambulance")
	_flash("The ambulance again. This is going too far!" if second else "An ambulance is here. Make way for the paramedics!", 6.0)
	var phone: Node = _jobs().get_node_or_null("phone")
	if phone != null:   # the line above is gone when the player comes out of a game
		phone._say(phone.NAMES.pick_random(), "ambulance")
	_siren.stop()
	var spot := _spot(g)
	var ins := {}
	var pair := []   # inwards: [plan, near end] to both ends of the place beside them, the shorter one wins
	var start := [Vector3(PARK.x, 0, OUT_Z + Route.HALF), Vector3(PARK.x, 0, OUT_Z - Route.HALF)]
	await _get_out(func() -> void:
		for e: float in [-1.0, 1.0]:   # -1: their head comes first, the feet end is in front
			pair.append(_router.plan(start, spot.mid + spot.dir * Route.HALF * e, [spot.mid - spot.dir * Route.HALF * e])))
	var front := medics[0]
	var rear := medics[1]
	var e := -1.0
	for i in 2:
		var p: Dictionary = pair[i]
		if not p.is_empty() and (ins.is_empty() or float(p.len) < float(ins.len)):
			ins = p
			e = -1.0 + 2.0 * i
	_head = e   # e -1: the front one ends up at their feet, so the stretcher comes with its foot end in front
	await _open()
	await _unload(front, rear)
	state = "in"
	if ins.is_empty():
		await _beam(spot, front, rear, -e)
	else:
		await _carry(ins, FAST, front, rear)
	state = "lift"
	var feet: CharacterBody3D = front if e < 0.0 else rear    # who stands at which end
	var head: CharacterBody3D = rear if e < 0.0 else front
	var outs := []
	var dest := Vector3(PARK.x, 0, OUT_Z - Route.HALF)
	var last := Vector3(PARK.x, 0, OUT_Z + Route.HALF)
	await _lift(spot, head, feet, -e, func() -> void:
		for k: float in [1.0, -1.0]:   # feet first, if that is not the long way round
			var mid: Vector3 = spot.mid
			outs.append(_router.plan([mid - spot.dir * Route.HALF * k, mid + spot.dir * Route.HALF * k], dest, [last])))
	var out := {}
	var way := 1.0
	for i in 2:
		var p: Dictionary = outs[i]
		if not p.is_empty() and (out.is_empty() or float(p.len) + 1.5 < float(out.len)):
			out = p
			way = 1.0 - 2.0 * i
	_head = -way
	front = feet if way > 0.0 else head
	rear = head if way > 0.0 else feet
	await _pick_up(spot, front, rear, way)
	state = "out"
	if out.is_empty():
		await _beam({"mid": Vector3(PARK.x, 0, OUT_Z), "dir": Vector3.BACK, "y": 0.0}, front, rear, 1.0)
	else:
		await _carry(out, SLOW, front, rear)
	_make_way(PackedVector3Array())
	state = "load"
	await _load(front, rear)
	_loaded = true
	await _leave()
	if Net.running:
		get_tree().process_frame.disconnect(_send_rig)
		Net.tell(null, "ambulance", "net_rig", [false, [], 0.1, false, 1.0, 0.0, 1.0])
	state = ""
	_on = false

# ---------- co-op ----------

# Host, ten times a second: [siren, the car's back doors, stretcher legs, blanket on, its length, its place, pillow].
func _send_rig() -> void:
	_rig_t -= get_process_delta_time()
	if _rig_t > 0.0 or car == null or stretcher == null:
		return
	_rig_t = 0.1
	var doors: Array = car.get_node("Flasher").doors.map(func(d: Node3D) -> float: return d.rotation.y)
	var blanket: Node3D = stretcher.get_node("Blanket")
	var draped := stretcher.has_node("Drape") and (stretcher.get_node("Drape") as Node3D).visible
	Net.tell(null, "ambulance", "net_rig", [_siren != null and _siren.playing, doors, (stretcher.get_node("Legs") as Node3D).scale.y,
		blanket.visible or draped, 1.0 if draped else blanket.scale.z, 0.0 if draped else blanket.position.z,
		(stretcher.get_node("Pillow") as Node3D).scale.y])

func net_rig(wail: bool, doors: Array, legs: float, covered: bool, long: float, at: float, pillow: float) -> void:
	car = _copy("ambulance")
	stretcher = _copy("stretcher")
	if car != null:
		var f: Node = car.get_node("Flasher")
		for i in mini(doors.size(), f.doors.size()):
			f.doors[i].rotation.y = doors[i]
		var siren := car.get_node_or_null("Siren") as AudioStreamPlayer3D
		if siren == null and wail:
			siren = _make_player()
		if siren != null and siren.playing != wail and not Settings.own_sound_only():
			siren.playing = wail
	if stretcher != null:
		(stretcher.get_node("Legs") as Node3D).scale.y = legs
		(stretcher.get_node("Pillow") as Node3D).scale.y = pillow
		var blanket: Node3D = stretcher.get_node("Blanket")
		blanket.visible = covered
		blanket.scale.z = long
		blanket.position.z = at

func _copy(type: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("catalog"):
		var made: Array = n.get_meta("made", [])
		if not n.is_in_group("furniture") and made.size() == 3 and str(made[0]) == type:
			return n
	return null

func _make_player() -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	a.name = "Siren"
	a.stream = Sfx.generated("siren_ambulance", _make_siren)
	(a.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	(a.stream as AudioStreamWAV).loop_end = (a.stream as AudioStreamWAV).data.size() / 2
	a.unit_size = 14.0
	a.volume_db = -6.0
	a.process_mode = Node.PROCESS_MODE_ALWAYS   # heard through a full-screen game, too
	car.add_child(a)
	return a

# Not while the police car is in the driveway or on its way there.
func _police_there() -> bool:
	var p: Node = party.get_node_or_null("police")
	return p != null and p.get("car") != null and is_instance_valid(p.car) and not bool(p.get("on_street"))

func _drive_in() -> void:
	state = "drive"
	_bring(car)
	car.position = IN[0]
	var f: Node = car.get_node("Flasher")
	f.on = true
	f.set_door(0.0)
	if _siren == null:
		_siren = _make_player()
	_siren.play()
	_flash("A siren. Somebody called an ambulance!", 4.0)
	await _drive(IN, 4.2, false, 0.0, 1.0)
	while _police_there():
		_siren.stop()
		await _frame()
	on_site = true
	visits += 1
	await _run(0.35)
	await _drive(BACK, 4.0, true, 1.0, 1.0)
	_car_solid(not _player_at_car())

# Second visit: nothing else starts any more, and the night ends with the stretcher in the car or after NIGHT_T.
func _last_call() -> void:
	var t := 0.0
	while not party.take_stage("ambulance"):
		if party.stage == "ending":
			return
		t += await _frame()
	for p: Node in (Net.players() if Net.running else [null]):   # the game goes on for all of them
		Net.as_player(p, func() -> void: party.easy = true)
	while not _loaded and t < NIGHT_T:
		t += await _frame()
	if party.stage == "ending":
		return
	party.lost_by = "ambulance"
	party.get_node("ending").show_ending("WASTED")

# Out of the cab, round to the back, doors open. `think` runs on another thread meanwhile.
func _get_out(think: Callable) -> void:
	state = "get out"
	_plan_ahead(think)
	var sides := [1.0, -1.0]
	for i in 2:
		var c := medics[i]
		_bring(c)
		c.let_go()
		c.global_position = PARK + Vector3(1.42 * sides[i], 0, 1.7)
		c.rotation.y = PI
		c.anim_speed = 0.0
		if not c.is_in_group("guests"):
			c.add_to_group("guests")   # doors open for them
		if not c.is_in_group("characters"):
			c.add_to_group("characters")
		c.set_ghost(1.0)
	_door_sound()
	await _fade(medics, 1.0, 0.0, 0.35)
	var back := PARK.z - REAR
	await _walk(medics, [[Vector3(PARK.x + 1.42, 0, back - 0.3), Vector3(PARK.x + 0.5, 0, back - 1.0)],
		[Vector3(PARK.x - 1.42, 0, back - 0.3), Vector3(PARK.x - 0.5, 0, back - 1.0)]], 2.2)
	while _thinking:
		await _frame()

func _open() -> void:
	_bring(stretcher)
	(stretcher.get_node("Blanket") as Node3D).visible = false
	(stretcher.get_node("Pillow") as Node3D).scale.y = 1.0
	if stretcher.has_node("Drape"):
		(stretcher.get_node("Drape") as Node3D).visible = false
	_car_way = -1.0
	_in_car(LOAD_Z)
	_door_sound()
	var f: Node = car.get_node("Flasher")
	await _run(0.7, func(k: float) -> void:
		for c: CharacterBody3D in medics:
			c.rotation.y = lerp_angle(c.rotation.y, 0.0, k)
		f.set_door(_ease(k)))

func _plan_ahead(think: Callable) -> void:
	_thinking = true
	await _thread(think)
	_thinking = false

func _door_sound() -> void:
	var s: Node = party.get_node_or_null("sound")
	if s != null:
		s.sfx("door", car.global_position + Vector3(0, 1, 0))

# How far out it is: the legs unfold as it leaves the car (it rolls on them, a bit above the ground).
func _in_car(z: float) -> void:
	stretcher.global_transform = Transform3D(Basis.IDENTITY if _head * _car_way > 0.0 else Basis(Vector3.UP, PI), Vector3(PARK.x, LOAD_Y, z))
	_legs(lerpf(1.38, 0.1, clampf((z - (PARK.z - REAR - 0.75)) / 1.1, 0.0, 1.0)))
	_set_patient()

func _unload(front: CharacterBody3D, rear: CharacterBody3D) -> void:
	state = "unload"
	var x := PARK.x
	var edge := PARK.z - REAR - 0.42
	await _step_to([front, rear], [Vector3(x, 0, edge), Vector3(x - 1.0, 0, OUT_Z + 0.7)], [0.0, PI * 0.5], 0.7)
	front._lean_dir = -1.0   # walks backwards
	await _run(2.2, func(k: float) -> void:
		var z := lerpf(LOAD_Z, OUT_Z, _ease(k))
		_in_car(z)
		var at := minf(edge, z - Route.HALF)
		front.anim_speed = 1.2 if at < edge else 0.0
		front.global_position = Vector3(x, 0, at)
		_grab(front, _head))
	front._lean_dir = 1.0
	front.anim_speed = 0.0
	front.let_go()
	await _step_to([front, rear], [front.global_position, Vector3(x, 0, OUT_Z + Route.HALF)], [PI, PI], 0.7)
	await _run(0.6, func(k: float) -> void:
		_set_rod(Vector3(x, 0, OUT_Z), PI, 0.0, 0.0, lerpf(GRIP_Y + LOAD_Y, UP, _ease(k)), lerpf(GRIP_Y + LOAD_Y, UP, _ease(k)), front, rear)
		_legs(lerpf(1.38, 0.1, _ease(k))))

# The place for the stretcher beside somebody on the floor: {"mid", "dir": towards their feet, "side": from them to it, "y"}.
func _spot(g: CharacterBody3D) -> Dictionary:
	var dir := Vector3(g.global_basis.z.x, 0, g.global_basis.z.z).normalized()
	var here := g.global_position
	here.y = Route.floor_y(here, here.y)
	var space := g.get_world_3d().direct_space_state
	var best := {}
	var most := -INF
	for s: float in [1.0, -1.0]:
		for shift: float in [0.0, 0.3, -0.3, 0.6, -0.6]:
			var side := dir.cross(Vector3.UP) * s
			var mid := here + side * SIDE + dir * shift
			var free := 0.0
			for h: float in [0.3, 1.0]:
				var from := here + Vector3(0, h, 0)
				var over := mid + Vector3(0, h, 0)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from, over + side * 0.25, 1)).is_empty():
					free -= 3.0
				for e: float in [1.0, -1.0]:
					for w: float in [-0.25, 0.25]:
						var a := over + side * w
						var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + dir * e * (Route.HALF + 0.3), 1))
						free += 1.0 if hit.is_empty() else a.distance_to(hit.position) / (Route.HALF + 0.3)
			free -= 0.3 * absf(shift)
			if free > most:
				most = free
				best = {"mid": mid, "dir": dir, "side": side, "y": here.y}
	return best

# No way there: all three fade out and in again at the place (end: which way the front one looks along dir).
func _beam(spot: Dictionary, front: CharacterBody3D, rear: CharacterBody3D, end: float) -> void:
	await _fade([front, rear], 0.0, 1.0)
	var d: Vector3 = spot.dir * end
	_set_rod(spot.mid, atan2(d.x, d.z), spot.y, spot.y, UP, UP, front, rear)
	await _fade([front, rear], 1.0, 0.0)

# ---------- lifting them on ----------

func _watchers(spot: Dictionary) -> void:
	var d: Vector3 = spot.dir
	var mid: Vector3 = spot.mid
	var them: Vector3 = mid - spot.side * SIDE
	_make_way(PackedVector3Array([them - d * 1.2, them - d * 0.6, them, them + d * 0.6, them + d * 1.2, mid + d * 1.2, mid + d * 0.6, mid, mid - d * 0.6, mid - d * 1.2]), them)

# Up to `want` m from somebody's middle, but not in a wall.
func _room(from: Vector3, dir: Vector3, want: float) -> float:
	var space := stretcher.get_world_3d().direct_space_state
	var free := want + 0.3
	for h: float in [0.35, 0.9]:
		var a := from + Vector3(0, h, 0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + dir * free, 1))
		if not hit.is_empty():
			free = a.distance_to(hit.position)
	return clampf(free - 0.3, 0.75, want)

# Stretcher down, over to the person, on one knee, "one, two, three", up and across, blanket over them.
func _lift(spot: Dictionary, head: CharacterBody3D, feet: CharacterBody3D, front_way: float, think: Callable) -> void:
	_plan_ahead(think)
	_watchers(spot)
	var d: Vector3 = spot.dir
	var side: Vector3 = spot.side
	var mid: Vector3 = spot.mid
	var y: float = spot.y
	var g := patient
	var body: Vector3 = g.global_position      # the middle of them
	var to_feet := atan2(d.x, d.z)
	var front := feet if front_way > 0.0 else head
	var rear := head if front_way > 0.0 else feet
	var yaw := to_feet if front_way > 0.0 else to_feet + PI
	await _run(0.9, func(k: float) -> void:
		var h := lerpf(UP, FLOOR_H, _ease(k))
		_set_rod(mid, yaw, y, y, h, h, front, rear))
	for c: CharacterBody3D in medics:
		c.let_go()
	var at_head := body - d * _room(body, -d, 1.18)
	var at_feet := body + d * _room(body, d, 1.22)
	at_head.y = y
	at_feet.y = y
	await _run(0.35)
	await _step_to([head, feet], [at_head, at_feet], [to_feet, to_feet + PI], 1.0)
	var hold := func(at: Vector3, h: float, kneel: float) -> void:   # hands under their shoulders / ankles
		var up := Vector3(0, h + 0.05, 0)
		head.hold_at(at - d * 0.60 + side * 0.19 + up, at - d * 0.60 - side * 0.19 + up, kneel)
		feet.hold_at(at + d * 0.66 + side * 0.11 + up, at + d * 0.66 - side * 0.11 + up, kneel)
	if Net.players().any(func(p: Node3D) -> bool: return head.global_position.distance_to(p.global_position) < 9.0):
		_flash("Paramedic: One ... two ... three!", 2.6)
	await _run(1.0, func(k: float) -> void:   # they lay them straight
		hold.call(body, 0.06, _ease(minf(k * 2.0, 1.0)))
		if is_instance_valid(g):
			g.lie_flat(_ease(k)))
	_measure(g)
	await _run(0.9, func(k: float) -> void:
		hold.call(body, 0.06 + 0.03 * absf(sin(k * PI * 2.0)), 1.0))
	var over := mid - body
	over.y = 0.0
	var pillow: Node3D = stretcher.get_node("Pillow")
	head.anim_speed = 0.45
	feet.anim_speed = 0.45
	await _run(1.9, func(k: float) -> void:
		var h := 0.36 * _ease(minf(k / 0.35, 1.0))
		if k > 0.68:
			h = lerpf(0.36, FLOOR_H + _up, _ease((k - 0.68) / 0.32))   # the mattress
			pillow.scale.y = lerpf(1.0, _shape.get("press", 1.0), _ease((k - 0.68) / 0.32))
		var across := over * _ease(clampf((k - 0.22) / 0.5, 0.0, 1.0))
		if is_instance_valid(g):
			g.global_position = body + across + Vector3(0, h, 0)
		head.global_position = at_head + across
		feet.global_position = at_feet + across
		hold.call(body + across, h, 1.0 - _ease(minf(k / 0.35, 1.0)) if k < 0.6 else _ease((k - 0.68) / 0.32)))
	head.anim_speed = 0.0
	feet.anim_speed = 0.0
	_flat = 1.0
	while _measuring:
		await _frame()
	_set_patient()
	if _shape.is_empty():
		await _plain_blanket(mid, d, side, head, feet)
	else:
		await _draw_up(head, feet)
	for c: CharacterBody3D in medics:
		c.let_go()
	while _thinking:
		await _frame()

# Their outline as they lie there now, for the blanket.
func _measure(g: CharacterBody3D) -> void:
	_measuring = true
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3(0, GRIP_Y, 0)) * g.global_transform.affine_inverse()
	var at := {}
	for n: String in g.joints:
		at[n] = turn * (g.joints[n] as Node3D).global_transform
	var parts := []
	for mi: MeshInstance3D in g.model.find_children("*", "MeshInstance3D", true, false):   # whatever else they have on them: its box
		if mi.material_override != g.mat and mi.mesh != null and mi.is_visible_in_tree():
			var bm := BoxMesh.new()
			var box := mi.get_aabb()
			bm.size = box.size
			parts.append([mi, _faces(Merge.of(bm), turn * mi.global_transform * Transform3D(Basis(), box.get_center()))])
	var look: Dictionary = g.template
	var out := {}
	await _thread(func() -> void:
		var b := Body.new()
		b.setup(look)
		for p: Array in b.parts:
			if at.has(p[0]):
				parts.append([p[0], (at[p[0]] as Transform3D) * Transform3D(Basis(), -(p[2] as Vector3)) * (p[1] as PackedVector3Array)])
		b.free()
		out.merge(Medic.measure(parts)))
	_shape = out
	_up = out.get("up", 0.0)
	_measuring = false

static func _faces(a: Array, xf: Transform3D) -> PackedVector3Array:
	var v: PackedVector3Array = xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var out := PackedVector3Array()
	for i: int in a[Mesh.ARRAY_INDEX]:
		out.append(v[i])
	return out

# The blanket cut to them, drawn up from the feet: the one there as far as they can reach, the other one takes the rest.
func _draw_up(head: CharacterBody3D, feet: CharacterBody3D) -> void:
	var from: float = float(_shape.z0) + 0.03
	var was := [feet.pose.duplicate(), head.pose.duplicate()]
	await _run(1.1, func(k: float) -> void:
		var hem := lerpf(from, Medic.HEM, _ease(clampf((k - 0.16) / 0.84, 0.0, 1.0)))   # once the hands are there
		if k > 0.16:
			Medic.drape(stretcher, _shape, hem)
		_on_cloth(feet, minf(hem - 0.05, -REACH_BED), smoothstep(-0.8, -0.3, hem), was[0], _ease(minf(k / 0.16, 1.0)))
		_on_cloth(head, maxf(hem - 0.03, REACH_BED), 1.0 - smoothstep(0.3, 0.42, hem), was[1], _ease(minf(k / 0.55, 1.0))))
	_cover(true)

# Both hands on the blanket at z, bent far over (0..1) to get there; w 0..1 from the pose before.
func _on_cloth(c: CharacterBody3D, z: float, far: float, was: Dictionary, w: float) -> void:
	var y := 0.0
	for x: float in [-0.21, -0.13, 0.13, 0.21]:
		for dz: float in [-0.09, 0.09]:
			y = maxf(y, Medic.cloth_y(_shape, x, z + dz))
	y += 0.06 + 0.08 * smoothstep(0.5, 0.8, absf(z))   # near themselves the fingers point down
	var st := stretcher.global_transform
	c.hold_at(st * Vector3(-0.19, y, z), st * Vector3(0.19, y, z), 1.0)
	c.pose["sp"] = lerpf(c.pose["sp"], 1.15, far)
	c.pose["np"] = lerpf(c.pose["np"], -0.45, far)
	c.pose["pz"] = lerpf(c.pose["pz"], 0.07, far)
	c.pose["fl"] = Vector3(0.03, 0.04, -0.34)   # both knees down, not one in the blanket
	c.pose["fp"] = [1.05 * w, 1.05]
	if w < 1.0:
		for k: String in ["sp", "np", "pz", "hip", "l", "r", "fl", "fr"]:
			c.pose[k] = lerp(was[k], c.pose[k], w)
		for k: String in ["l", "r"]:   # over the body, not through it
			c.pose[k] += Vector3(0, 0.14 * sin(PI * w), 0)

# What lies wholly under the blanket need not be drawn (and cannot show through while they carry it).
func _cover(on: bool) -> void:
	if on and is_instance_valid(patient):
		for id: Variant in _shape.under:
			if id is MeshInstance3D:
				_covered.append(id)
			else:
				for mi: Node in (patient.joints[id] as Node3D).get_children():
					if mi is MeshInstance3D and (mi as MeshInstance3D).material_override == patient.mat:
						_covered.append(mi)
	for mi: Node3D in _covered:
		if is_instance_valid(mi):
			mi.visible = not on
	if not on:
		_covered.clear()

# If they could not be measured: a blanket of fixed size.
func _plain_blanket(mid: Vector3, d: Vector3, side: Vector3, head: CharacterBody3D, feet: CharacterBody3D) -> void:
	var blanket: Node3D = stretcher.get_node("Blanket")
	blanket.visible = true
	await _run(1.1, func(k: float) -> void:   # drawn up from the feet
		var u := maxf(_ease(k), 0.04)
		blanket.scale.z = u
		blanket.position.z = -0.93 * (1.0 - u)
		var hem: Vector3 = mid + d * (0.66 - 0.45 * _ease(k)) + Vector3(0, 0.36, 0)
		feet.hold_at(hem + side * 0.2, hem - side * 0.2, 1.0)
		head.hold_at(mid - d * 0.62 + side * 0.2 + Vector3(0, 0.3, 0), mid - d * 0.62 - side * 0.2 + Vector3(0, 0.3, 0), 1.0))
	blanket.scale.z = 1.0
	blanket.position.z = 0.0

# Both take their end, up together. way: 1 = feet first.
func _pick_up(spot: Dictionary, front: CharacterBody3D, rear: CharacterBody3D, way: float) -> void:
	var d: Vector3 = spot.dir * way
	var yaw := atan2(d.x, d.z)
	var mid: Vector3 = spot.mid
	var y: float = spot.y
	var a := mid + d * Route.HALF
	var b := mid - d * Route.HALF
	a.y = y
	b.y = y
	await _step_to([front, rear], [a, b], [yaw, yaw], 0.8)
	await _run(0.5, func(_k: float) -> void: _set_rod(mid, yaw, y, y, FLOOR_H, FLOOR_H, front, rear))
	await _run(1.2, func(k: float) -> void:   # a short heave, then all the way
		var h := lerpf(FLOOR_H, UP, _ease(k)) + 0.02 * sin(k * PI * 3.0) * (1.0 - k)
		_set_rod(mid, yaw, y, y, h, h, front, rear))

# ---------- back into the car, and off ----------

func _load(front: CharacterBody3D, rear: CharacterBody3D) -> void:
	_car_way = 1.0
	var x := PARK.x
	await _run(0.6, func(k: float) -> void:
		var h := lerpf(UP, GRIP_Y + LOAD_Y, _ease(k))
		_set_rod(Vector3(x, 0, OUT_Z), 0.0, 0.0, 0.0, h, h, front, rear)
		_legs(lerpf(0.1, 1.38, _ease(k))))
	front.let_go()
	await _step_to([front], [Vector3(x + 1.05, 0, OUT_Z + 0.75)], [-PI * 0.5], 0.7)
	var edge := PARK.z - REAR - 0.30
	await _run(2.4, func(k: float) -> void:
		var z := lerpf(OUT_Z, LOAD_Z, _ease(k))
		_in_car(z)
		var at := minf(edge, z - Route.HALF)
		rear.anim_speed = 1.2 if at < edge else 0.0
		rear.global_position = Vector3(x, 0, at)
		_grab(rear, -_head))
	rear.anim_speed = 0.0
	rear.let_go()
	var back := PARK.z - REAR
	await _step_to([rear, front], [Vector3(x - 0.75, 0, back - 1.0), Vector3(x + 0.75, 0, back - 1.0)], [0.0, 0.0], 0.8)
	var f: Node = car.get_node("Flasher")
	await _run(0.6, func(k: float) -> void: f.set_door(1.0 - _ease(k)))
	_door_sound()

func _leave() -> void:
	var g := patient
	patient = null
	stretcher.visible = false
	_cover(false)
	if g != null and is_instance_valid(g):
		_crowd().vanish(g)
	_put_away(stretcher)
	var back := PARK.z - REAR
	await _walk([medics[1], medics[0]] if medics[1].global_position.x > medics[0].global_position.x else medics,
		[[Vector3(PARK.x + 1.42, 0, back - 0.3), PARK + Vector3(1.42, 0, 1.7)], [Vector3(PARK.x - 1.42, 0, back - 0.3), PARK + Vector3(-1.42, 0, 1.7)]], 2.2)
	await _fade(medics, 0.0, 1.0, 0.35)
	for c: CharacterBody3D in medics:
		for n: String in ["guests", "characters"]:
			c.remove_from_group(n)
		c.set_ghost(0.0)
		_put_away(c)
	_door_sound()
	while _near_car(PARK.z):   # not over the player
		await _frame()
	_car_solid(false)
	_siren.play()
	on_site = false   # (the police come past on the other lane)
	await _drive(OUT, 3.4, false, 1.0, 0.0)
	await _drive(AWAY, 2.6, false, 0.0, 0.0)
	_siren.stop()
	_put_away(car)

# "Ta-tue-ta-ta": two notes a fourth apart, a second each, with a few overtones; one loop.
static func _make_siren() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 2
	var b := PackedByteArray()
	b.resize(n * 2)
	for i in n:
		var t := float(i) / rate
		var f := 440.0 if fmod(t, 1.0) < 0.5 else 586.0
		var edge := minf(fmod(t, 0.5), 0.5 - fmod(t, 0.5))
		var s := 0.0
		for k: int in [1, 2, 3, 5]:
			s += sin(TAU * f * k * t) / k
		b.encode_s16(i * 2, int(s * 0.42 * minf(edge / 0.01, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = b
	return w
