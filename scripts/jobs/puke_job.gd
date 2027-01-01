# Job "puke": a drunk guest throws up. Kitchen key (hallway fridge) -> unlock -> trash bag from the cupboard ->
# hold click at the puddle -> full bag into the wheelie bin. Key, door and cupboard are the kitchen's (guarded).
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const Catalog := preload("res://scripts/props/catalog.gd")
const Rooms := preload("res://scripts/rooms.gd")
const L := preload("res://scripts/house_layout.gd")
const Garage := preload("res://scripts/garage.gd")
const SELF := "res://scripts/jobs/puke_job.gd"
const NET := ["net_release"]   # a friend lets the button go (Watch below)
const ID := "puke"
const CLEAN_T := 2.5
const KEY_WAIT := 60.0   # a flatmate waits this long for the player to return the key

var random := true
var jobs: Node
var _anchor: Node3D          # the puddle's place (stays until the job ends)
var _puddle: MeshInstance3D  # null once wiped up
var _bin: Node3D
var _spots: Array[Node] = []
var _cleaning := false
var _k := 0.0                # cleaning progress 0..1
var _helped := false
var _text := ""
var _t := 0.0
var _by: Node                # who wipes
var _let := false            # ... a friend who has let the button go
var _share_t := 0.0
var _seed := 0

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(func(id: String, _ok: bool) -> void:
		if id == ID:
			_clear()
			if j.key_at == "player":   # deferred: after the "job done" note
				for p: Node in Net.players():
					if p.keys.has("kitchen"):
						Net.flash.call_deferred(p, "Put the kitchen key back on the fridge", 4.0))

func _crowd() -> Node:
	return get_tree().get_first_node_in_group("crowd")

func _player() -> Node:
	return Net.who()

func _group(g: String) -> Node:
	return get_tree().get_first_node_in_group(g)

func _furniture(type: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") == type:
			return n as Node3D
	return null

func can_start(_id: String) -> bool:
	return _anchor == null and _crowd() != null

func start(_id: String) -> void:
	_anchor = Node3D.new()
	jobs.get_parent().add_child(_anchor)
	_anchor.global_position = _place()
	_seed = randi()
	_by = null
	_puddle = _make_puddle(_seed)
	_anchor.add_child(_puddle)
	Net.mirror.add(_puddle, SELF, {"seed": _seed, "by": 0})
	_bin = _furniture("wheelie_bin")
	if _bin == null:   # no bin in the furniture yet: a stand-in by the garage
		_bin = Node3D.new()
		_bin.set_meta("stand_in", true)
		jobs.get_parent().add_child(_bin)
		var shelf := _furniture("shelf_beer")
		_bin.global_position = shelf.global_position + shelf.global_basis.z * 1.0 if shelf != null else _crowd().street_exit()
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.6, 1.0, 0.6)
		mi.mesh = bm
		mi.position.y = 0.5
		_bin.add_child(mi)
	_k = 0.0
	_helped = false
	jobs.active[ID].title = "Puke: " + Rooms.words_for(place())
	_offer()
	_text = ""
	_update()

# Where the puddle is: the job's marker shows the next step (first of all the key on the fridge).
func place() -> Vector3:
	return _anchor.global_position

# ---------- where it lands ----------

func _place() -> Vector3:
	var c := _crowd()
	for i in 40:   # a heavy drinker (then anybody) with free floor in front of them: it lands where they throw up, or nobody is seen throwing up
		var hero: Node3D = c.pick_hero("drunk" if i < 20 else "") if c.has_method("pick_hero") else null
		if hero == null or hero.busy():
			continue
		for d: float in [0.5, 0.35]:
			var p := _valid(hero.global_position + hero.global_basis.z * d)
			if p != Vector3.INF:
				hero.puke()
				return p
	for _i in 80:
		var p := _valid(c.random_point())
		if p != Vector3.INF:
			return p
	return c.closest(Rooms.centre("0:Entrance")) + Vector3(0, 0.03, 0)

# Just above the floor at p, or INF: outside, locked rooms, bathrooms, stairs, doorways, furniture.
func _valid(p: Vector3) -> Vector3:
	var key := Rooms.room_at(p)
	if key == "" or Rooms.is_locked(key) or Rooms.is_bathroom(key):
		return Vector3.INF
	var lvl := Rooms.level_of(key)
	var at := Vector2(p.x, p.z)
	var s: Array = L.STAIRWELL
	if Rect2(float(s[0]), float(s[1]), float(s[2]) - float(s[0]), float(s[3]) - float(s[1])).grow(0.5).has_point(at):
		return Vector3.INF
	for w: Array in L.LEVELS[lvl].walls:
		var a := Vector2(w[0], w[1])
		var dir := (Vector2(w[2], w[3]) - a).normalized()
		for o: Array in w[5]:
			if str(o[2]).contains("door"):
				var from := a + dir * float(o[0])
				if Geometry2D.get_closest_point_to_segment(at, from, from + dir * float(o[1])).distance_to(at) < 0.9:
					return Vector3.INF
	var space := _anchor.get_world_3d().direct_space_state
	var base: float = L.base(lvl)
	var y := INF
	for d: Vector3 in [Vector3.ZERO, Vector3(0.38, 0, 0), Vector3(-0.38, 0, 0), Vector3(0, 0, 0.38), Vector3(0, 0, -0.38)]:
		var from := Vector3(p.x, base + 0.6, p.z) + d
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 1.2, 0), 1))
		if hit.is_empty():
			return Vector3.INF
		var hy: float = (hit["position"] as Vector3).y
		if d == Vector3.ZERO:
			y = hy
		if absf(hy - base) > 0.08 or absf(hy - y) > 0.03:
			return Vector3.INF
		if d != Vector3.ZERO:
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 0.1, p.z), Vector3(p.x, y + 0.1, p.z) + d * 1.2, 1)
			if not space.intersect_ray(q).is_empty():
				return Vector3.INF
	return Vector3(p.x, y + 0.03, p.z)   # above floor coverings

static func _make_puddle(seed_: int) -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var blobs := [[12, 12, 8.0], [17, 9, 4.0], [7, 16, 4.5], [8, 7, 3.0], [18, 17, 3.0], [21, 4, 1.5], [3, 9, 1.2]]
	for y in 24:
		for x in 24:
			for b: Array in blobs:
				if Vector2(x - int(b[0]), y - int(b[1])).length() <= float(b[2]):
					var r := rng.randf()
					var col := Color(0.62, 0.55, 0.2) if r > 0.3 else Color(0.5, 0.42, 0.14)
					if r > 0.9:
						col = Color(0.82, 0.62, 0.35) if r > 0.95 else Color(0.38, 0.45, 0.16)
					img.set_pixel(x, y, col)
					break
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	m.roughness = 0.6
	var q := PlaneMesh.new()
	q.size = Vector2(0.75, 0.75)
	q.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.rotation.y = rng.randf() * TAU
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

# ---------- the player ----------

func _offer() -> void:
	_drop_spots()
	if _puddle != null:
		_spots.append(Hotspot.make(_anchor, Vector3(0.9, 0.3, 0.9), Vector3(0, 0.12, 0), _scrub, "Clean up the puke (hold click)"))
	var size := Vector3(0.6, 1.0, 0.6)
	if Catalog.items().has("wheelie_bin"):
		size = Catalog.items()["wheelie_bin"].size
	_spots.append(Hotspot.make(_bin, size + Vector3(0.15, 0.1, 0.15), Vector3(0, size.y * 0.5, 0), _throw, "Wheelie bin"))

func _drop_spots() -> void:
	for n in _spots:
		if is_instance_valid(n):
			n.queue_free()
	_spots.clear()

# ---------- co-op: the puddle on a friend's computer ----------

static func net_make(data: Dictionary) -> Node3D:
	var p := _make_puddle(int(data.seed))
	var w := Watch.new()
	w.name = "Watch"
	p.add_child(w)
	return p

static func net_update(n: Node3D, data: Dictionary) -> void:
	n.get_node("Watch").by = int(data.by)

# Tells the host when the one wiping lets the button go: the host cannot see their mouse.
class Watch extends Node:
	var by := 0

	func _process(_dt: float) -> void:
		if by == Net.me() and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
			by = 0
			Net.ask("puke_job", "net_release")

func net_release() -> void:
	if Net.who() == _by:
		_let = true

func _share() -> void:
	if _puddle != null:
		Net.mirror.update(_puddle, {"seed": _seed, "by": Net.id_of(_by) if _cleaning else 0})

# ---------- the player ----------

func _held(p: Node) -> String:
	if p == null or p.held == null or not is_instance_valid(p.held):
		return ""
	return str(p.held.get_meta("item", ""))

# A bag in the pockets (inventory.gd): the job goes on, but wiping and the bin need it in the hand.
# (only the pockets on this computer: a friend's are on theirs)
func _pocketed(item: String, p: Node) -> bool:
	var inv: Node = jobs.get_node_or_null("inventory")
	return inv != null and Net.is_local(p) and inv.pocketed(item)

func _take_out_text(what: String) -> String:
	return "%s: take the %s out of your pockets" % [Settings.key_name("bag"), what]

# For the guide: the bag key puts away first, and only opens the pockets with nothing left to put away.
func _from_pockets(what: String) -> Array:
	var inv: Node = jobs.get_node_or_null("inventory")
	if inv.action() == "put away":
		return [{"label": "%s: put away what is in your hand" % Settings.key_name("bag")}]
	return [{"label": _take_out_text(what)}]

# May p wipe with what is in the hands now? Without a cupboard in the house, empty hands do.
func _equipped(p: Node) -> bool:
	return _held(p) == "trash_bag" or (_held(p) == "" and _group("trash_cupboard") == null)

func _scrub() -> void:
	var p := Net.who()
	if _cleaning and p != _by:
		Net.flash(p, "%s is on it" % Net.name_of(_by), 1.5)
		return
	if _equipped(p):
		_cleaning = true
		_let = false
		_by = p
		_share()
	elif _pocketed("trash_bag", p):
		Net.flash(p, _take_out_text("trash bag"), 2.5)
	else:
		Net.flash(p, "You need a trash bag for this", 2.5)

func _wipe_up() -> void:
	_cleaning = false
	if _puddle != null:
		_puddle.queue_free()
		_puddle = null

func _full_bag() -> Node3D:
	var n: Node3D
	if Catalog.items().has("trash_bag_full"):
		n = Catalog.make("trash_bag_full")
	else:
		n = Node3D.new()
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.44
		sm.radial_segments = 8
		sm.rings = 4
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.08, 0.08, 0.09)
		sm.material = m
		mi.mesh = sm
		mi.position.y = 0.22
		n.add_child(mi)
	n.set_meta("item", "trash_bag_full")
	return n

func _bagged(p: Node) -> void:
	_wipe_up()
	_drop_spots()
	_offer()
	if _held(p) == "trash_bag":
		p.take().queue_free()
	p.hold(_full_bag())
	Net.flash(p, "Got it. Now to the bin.", 2.5)

func _throw() -> void:
	var p := Net.who()
	if _held(p) != "trash_bag_full" and _pocketed("trash_bag_full", p):
		Net.flash(p, _take_out_text("full bag"), 2.5)
		return
	if _held(p) != "trash_bag_full":
		Net.flash(p, "Nothing to throw away yet", 2.0)
		return
	p.take().queue_free()
	_lid()
	jobs.complete(ID, true)

func _lid() -> void:
	Garage.tell(get_tree(), "lid")
	var lid := _bin.find_child("*id*", true, false) as Node3D
	if lid != null and lid.name.to_lower() == "lid":
		var t := lid.create_tween()
		t.tween_property(lid, "rotation:x", lid.rotation.x - 1.4, 0.25)
		t.tween_property(lid, "rotation:x", lid.rotation.x, 0.35).set_delay(0.4)

func _clear() -> void:
	_cleaning = false
	_drop_spots()
	if _anchor != null:
		_anchor.queue_free()
		_anchor = null
	_puddle = null
	if _bin != null and is_instance_valid(_bin) and _bin.has_meta("stand_in"):
		_bin.queue_free()
	_bin = null

func _process(dt: float) -> void:
	if _anchor == null:
		return
	if Net.running:   # blacked out: the bag goes on the floor beside them
		for p: Node in Net.players():
			if Garage.down(p) and _held(p).begins_with("trash_bag"):
				var bag: Node3D = p.take()
				jobs.get_parent().add_child(bag)
				bag.global_position = Net.local().bag_at(bag.get_world_3d().direct_space_state, p.global_position, p.global_position)
				Net.local().make_pickup(bag)
	if _cleaning:
		var p: Node = _by if is_instance_valid(_by) else null
		var far: bool = p != null and p.global_position.distance_to(_anchor.global_position) > 2.3
		var pressed := false
		if p != null:
			pressed = (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)) if Net.is_local(p) else not _let
		if _puddle == null or p == null or Garage.down(p) or not pressed or not _equipped(p) or far:
			_cleaning = false
			if _puddle != null and p != null and _equipped(p):
				Net.flash(p, "Get closer" if far else Settings.pad("Hold the button to clean", "Hold still to clean"), 1.5)
			_share()
		else:
			_k += dt / CLEAN_T
			_puddle.scale = Vector3.ONE * lerpf(1.0, 0.25, minf(_k, 1.0))
			Net.flash(p, "Cleaning... %d%%" % mini(int(_k * 100.0), 100), 0.3)
			if _k >= 1.0:
				_bagged(p)
			else:
				_share_t -= dt
				if _share_t <= 0.0:
					_share_t = 0.1
					_share()
	if _helped:
		_helper_wipes()
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.2
		_update()

# For the tutorial's guide: the next thing to click, in the order of _update().
func guide_targets(_id: String) -> Array:
	if _anchor == null or _spots.is_empty():
		return []
	var item := _held(_player())
	if _puddle == null:
		if item == "trash_bag_full":
			return [_spots[-1]]
		if _pocketed("trash_bag_full", _player()):
			return _from_pockets("full bag")
		return _free_hands([_lying("trash_bag_full")])
	if _equipped(_player()):
		return [_spots[0]]
	if _pocketed("trash_bag", _player()):
		return _from_pockets("trash bag")
	if _lying("trash_bag") != null:
		return _free_hands([_lying("trash_bag")])
	var door := _group("kitchen_door")
	if door != null and not door.unlocked:
		if _player().keys.has("kitchen"):
			return [door]
		if jobs.key_at == "fridge":
			for n: Node in get_tree().get_nodes_in_group("furniture"):
				for c: Node in n.get_children():
					if c.has_method("_use"):   # the key (its own item on the fridge)
						return [c]
		return []
	return _free_hands([_group("trash_cupboard")])

func _free_hands(to: Array) -> Array:
	var p := _player()
	if p.held != null and is_instance_valid(p.held):
		return [{"label": Settings.pad("%s: put down what you carry" % Settings.key_name("drop"), "SWIPE DOWN: put away what you carry")}]
	return to

# A bag the player has put down (player.gd groups them), or null.
func _lying(item: String) -> Node3D:
	for n: Node in get_tree().get_nodes_in_group("trash_bags"):
		if str(n.get_meta("item", "")) == item and not n.is_queued_for_deletion() and not n.get_parent().is_in_group("player"):
			return n as Node3D
	return null

func _update() -> void:
	var text := ""
	var at := _anchor.global_position
	var p: Node = _player()   # whose hands the ticket speaks of: whoever has a bag
	for q: Node in Net.players():
		if _held(q).begins_with("trash_bag"):
			p = q
			break
	var item := _held(p)
	if _puddle == null:
		if item == "trash_bag_full":
			text = "Take the full bag to the wheelie bin"
			at = _bin.global_position
		elif _pocketed("trash_bag_full", p):
			text = _take_out_text("full bag")
			at = _bin.global_position
		else:
			var bag := _lying("trash_bag_full")
			if bag == null:   # lost (tidied away): a new one where the puddle was
				bag = _drop_full_bag()
			text = "Pick up the full trash bag"
			at = bag.global_position
	elif _equipped(p):
		text = Settings.pad("Clean up the puke (hold click)", "Clean up the puke (hold still)")
	elif _pocketed("trash_bag", p):
		text = _take_out_text("trash bag")
	elif _lying("trash_bag") != null:
		text = "Pick up the trash bag"
		at = _lying("trash_bag").global_position
	else:
		var door := _group("kitchen_door")
		var keyed: bool = Net.players().any(func(q: Node) -> bool: return q.keys.has("kitchen"))
		var cupboard := _group("trash_cupboard") as Node3D
		if door != null and not door.unlocked:
			if keyed:
				text = "Unlock the kitchen"
				at = door.centre
			elif jobs.key_at != "fridge":
				text = "%s has the kitchen key" % jobs.key_at
				at = door.centre
			else:
				text = "Get the kitchen key from the hallway fridge"
				var fridge := _furniture("hall_fridge")
				if fridge != null:
					at = fridge.global_position
		elif cupboard != null:
			text = "Take a trash bag from the kitchen cupboard"
			at = cupboard.global_position
		else:
			text = "Free your hands, then clean up the puke"
	var full := "%s %s" % [text, at]
	if full != _text:
		_text = full
		jobs.set_step(ID, text, at)

func _drop_full_bag() -> Node3D:
	var n := _full_bag()
	jobs.get_parent().add_child(n)
	n.global_position = _anchor.global_position
	if Net.local() != null:
		Net.local().make_pickup(n)
	return n

# ---------- flatmates ----------

func helper_tasks() -> Array:
	if _anchor == null or _puddle == null or _helped or _cleaning:
		return []
	return [{"id": ID, "label": "Clean up the mess", "plan": _route, "stops": []}]

# `who`'s walk. With the kitchen locked: key from the fridge, unlock, bag, puddle, bin (job done), lock up, key back.
func _route(who: String) -> Array:
	var door := _group("kitchen_door") as Node3D
	var cupboard := _group("trash_cupboard") as Node3D
	var work := [{"at": _anchor.global_position, "secs": 9.0, "carry": "trash_bag_full", "do": _helper_wipe},
		{"at": _bin.global_position, "secs": 3.0, "carry": "", "report": true}]
	if cupboard == null:
		return work
	var stops := [{"at": cupboard.global_position, "secs": 4.0, "carry": "trash_bag"}] + work
	var fridge := _furniture("hall_fridge")
	var c := _crowd()
	if door == null or fridge == null or c._find_kitchen().is_empty():
		return stops
	var outer: Vector3 = c._find_kitchen().outer
	var by_fridge := fridge.global_position + fridge.global_basis.z * 0.75 + fridge.global_basis.x * 0.5
	var top := fridge.global_position + Vector3(0, 1.8, 0)
	var waited := {"t": 0.0, "said": 0, "holder": ""}
	stops.push_front({"at": outer, "face": door.centre, "secs": 1.0, "carry": "", "do": _unlock.bind(who)})
	stops.push_front({"at": by_fridge, "face": top, "secs": 1.0, "carry": "",
		"skip": func() -> bool: return door.unlocked or jobs.key_at == who,
		"wait": _wait_key.bind(who, waited)})
	var no_key := func() -> bool: return jobs.key_at != who
	stops.append({"at": outer, "face": door.centre, "secs": 1.0, "carry": "", "skip": no_key, "do": _lock_up.bind(who)})
	stops.append({"at": by_fridge, "face": top, "secs": 1.0, "carry": "", "skip": no_key,
		"do": func() -> void:
			if jobs.key_at == who:
				jobs.move_key("fridge")})
	return stops

func _say(who: String, key: String) -> void:
	var phone: Node = jobs.get_node_or_null("phone")
	if phone != null:
		phone._say(who, key)

# At the fridge: 1 = got the key, 0 = keep waiting, -2 = given up (already said why).
func _wait_key(dt: float, who: String, w: Dictionary) -> int:
	var at: String = jobs.key_at
	if at == who:
		return 1
	if at == "fridge":
		jobs.move_key(who)
		if w.said > 0:
			_say(who, "key_thanks")
		return 1
	if at != w.holder:
		w.holder = at
		w.t = 0.0
		w.said = 0
	w.t = float(w.t) + dt
	if at == "player":
		if w.said == 0:
			w.said = 1
			_say(who, "key_missing")
		elif w.said == 1 and w.t >= KEY_WAIT * 0.5:
			w.said = 2
			_say(who, "key_reminder")
		elif w.t >= KEY_WAIT:
			var party := _group("party")
			if party != null:
				party.event("key_missing")
			_say(who, "key_gave_up")
			return -2
		return 0
	if w.said == 0:   # another flatmate has it: wait politely
		w.said = 1
		_say(who, "key_waiting")
	elif w.t >= KEY_WAIT * 3.0:
		_say(who, "key_gave_up_mate")
		return -2
	return 0

# At the kitchen door on the way in. Locked and no key (any more): back to the fridge.
func _unlock(who: String) -> Variant:
	var door := _group("kitchen_door")
	if not door.unlocked:
		if jobs.key_at != who:
			return 0
		door.set_unlocked(true)
		_crowd()._kitchen_tick()
	return null

# On the way out: lock up unless the player or anybody else is in there.
func _lock_up(who: String) -> void:
	var door := _group("kitchen_door")
	if jobs.key_at == who and not _crowd()._player_in("0:Kitchen") and door.inside_name(who) == "":
		door.set_unlocked(false)

func _helper_wipe() -> void:
	if _helped:
		_wipe_up()

func helper_begin(id: String) -> void:
	_helped = true
	_drop_spots()
	jobs.set_step(id, "%s is on it" % jobs.claimed[id], _anchor.global_position)

func _helper_wipes() -> void:
	var c := _crowd()
	if _puddle == null or c == null or c.get("flatmates") == null or not c.flatmates.has_method("character"):
		return
	var who: CharacterBody3D = c.flatmates.character(str(jobs.claimed.get(ID, "")))
	# (not while they are on their way somewhere: wiping holds them there, and they would never get on)
	if who != null and who.has_method("wipe") and not who.busy() and not who.get_node("Brain").moving() and who.velocity.length() < 0.1 \
			and who.global_position.distance_to(_anchor.global_position) < 1.5:
		who.wipe(2.0)

func helper_finish(_id: String) -> void:
	if _anchor == null:
		return
	_lid()
	jobs.complete(ID, true)

func helper_fail(_id: String) -> void:
	if _anchor == null:
		return
	_helped = false
	_offer()
	_text = ""
	_update()
