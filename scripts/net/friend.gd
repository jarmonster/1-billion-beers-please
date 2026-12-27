# Another player's body on this computer (Net). The look is the guests' rig (character.gd), dressed after what their own computer
# says (describe): what they carry, smoke, whether the phone is up; one-shots come by name (net_act).
# On the host it also answers for them: it has player.gd's methods and fields that job modules use, keeps the real things they carry, and
# passes the calls on to their computer (Net.do -> player.net_do). So a module only has to know WHICH player it serves.
# Group "player" on every computer (after the local one), group "bodies": the mirror leaves them alone.
extends CharacterBody3D

const Character = preload("res://scripts/character/character.gd")
const Catalog = preload("res://scripts/props/catalog.gd")
const Rooms = preload("res://scripts/rooms.gd")
const Mirror = preload("res://scripts/net/mirror.gd")
const SIPS := 6
const HANDS := {"beer": "beer", "long": "long_drink", "shot": "shot"}   # meta "item" -> character.gd make_item
const ONCE := {"sip": "drink", "puff": "smoke_puff", "shot": "shot", "knock": "knock", "cup": "drink_cup"}
const FOLLOW := 14.0
const GRIP := "heavy_piece"   # one end of a big piece (acts/pair_carry.gd): the arms hold it, the piece itself is shown by that

var body: Node3D              # the Character
var cam := Camera3D.new()     # never current: where they look
var held: Node3D = null       # host: the real thing in their hands
var cig: Node3D = null        # host: anything while they smoke
var keys := {}
var key_away := false
var frozen := false:
	set(v):
		if v != frozen:
			frozen = v
			Net.do(self, "net_set", ["frozen", v])
var pinned := false:
	set(v):
		if v != pinned:
			pinned = v
			Net.do(self, "net_set", ["pinned", v])
var lean_lock := false:
	set(v):
		if v != lean_lock:
			lean_lock = v
			Net.do(self, "net_set", ["lean_lock", v])
var lean_to := Vector3.INF:
	set(v):
		if v != lean_to:
			lean_to = v
			Net.do(self, "net_set", ["lean_to", v])
var lean_off := Callable()
var leaning: Node3D = null
var talk_to: Node3D = null
var _sitting := false
var _mode := ""
var _phone := false
var _pos := Vector3.INF
var _yaw := 0.0
var _pitch := 0.0
var _desc: Array = []
var _jumps := 0          # teleports sent; positions from before the last one are old news

func setup(player_name: String, look: Dictionary) -> void:
	look = look.duplicate(true)
	look["name"] = player_name
	body = Character.new()
	body.setup(look)
	body.set("puppet", true)
	body.collision_layer = 0
	body.collision_mask = 0
	body.add_to_group("bodies")
	body.add_child(Mirror.tag_label(player_name))
	add_child(body)
	body.top_level = true
	cam.position.y = 1.6
	add_child(cam)
	collision_layer = 1 << 13
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	add_to_group("player")

func _physics_process(dt: float) -> void:
	if _pos == Vector3.INF:
		return
	var was := global_position
	if was.distance_to(_pos) > 3.0:   # another room at once: no gliding through walls
		global_position = _pos
		was = _pos
	else:
		global_position = was.lerp(_pos, 1.0 - exp(-FOLLOW * dt))
	rotation.y = lerp_angle(rotation.y, _yaw, 1.0 - exp(-FOLLOW * dt))
	cam.rotation.x = lerpf(cam.rotation.x, _pitch, 1.0 - exp(-FOLLOW * dt))
	velocity = (global_position - was) / dt
	if body.has_method("net_to"):
		body.net_to(global_position, rotation.y + PI, velocity)   # the player looks along -z, the rig along +z
	else:
		body.global_position = global_position
		body.rotation.y = rotation.y + PI
		body.velocity = Vector3.ZERO
		body.set("anim_speed", Vector2(velocity.x, velocity.z).length())

# ---------- what their computer tells ----------

func net_moved(pos: Vector3, yaw: float, pitch: float, jumps: int) -> void:
	if jumps < _jumps:
		return
	if _pos == Vector3.INF:
		global_position = pos
	_pos = pos
	_yaw = yaw
	_pitch = clampf(pitch, -1.6, 1.6)

# What a player.gd looks like from outside: [right hand, what is left of the cigarette in swallows (0 = none), both hands: catalogue
# type, phone up, seated, drink / cigarette stays at the mouth].
static func describe(p: Node) -> Array:
	var one := ""
	var two := ""
	var h: Node3D = p.held if p.held != null and is_instance_valid(p.held) else null
	if h != null:
		var item: String = h.get_meta("item", "")
		if HANDS.has(item):
			one = HANDS[item]
		else:
			two = GRIP if item == GRIP else str(h.get_meta("type", ""))
	var cig_left := maxf(snappedf(p.sips_left(p.cig), 0.05), 0.01) if p.cig != null else 0.0
	return [one, cig_left, two, bool(p._phone), bool(p._sitting), p.held_at_mouth()]

static func wear(c: Node3D, d: Array) -> void:
	var kind := str(d[0])
	var now := str(c.held.name) if c.held != null and is_instance_valid(c.held) else ""
	if now != kind:
		if c.held != null and is_instance_valid(c.held):
			c.held.queue_free()
		c.held = null
		if kind in HANDS.values():
			c.held = Character.make_item(kind)
			c.held.name = kind
			c.held.top_level = true
			c.add_child(c.held)
	if bool(d[1]) != (c.held_l != null):
		if d[1]:
			c.held_l = Character.make_item("cigarette")
			c.held_l.top_level = true
			(c.held_l.get_node("ember") as Node3D).visible = true
			c.add_child(c.held_l)
		else:
			c.drop_cigarette()
	if c.held_l != null:
		c.held_l.set_meta("told", true)
		Character.burn(c.held_l, float(d[1]) / SIPS)
	c.set("at_mouth", d.size() > 5 and bool(d[5]))
	var two := str(d[2])
	if two != str(c.get_meta("carries", "")):
		c.set_meta("carries", two)
		var load_: Node3D = Catalog.make(two) if Catalog.items().has(two) else null
		if two == GRIP:
			load_ = load("res://scripts/acts/pair_carry.gd").handle()
		if load_ != null:   # only to look at: it would push the players
			for b: Node in load_.find_children("*", "CollisionObject3D", true, false):
				(b as CollisionObject3D).collision_layer = 0
				(b as CollisionObject3D).collision_mask = 0
		c.carry(load_)
	if c.has_method("texting"):
		c.texting(bool(d[3]))

func net_body(d: Array) -> void:
	if d.size() < 5:
		return
	_desc = d
	_phone = bool(d[3])
	_sitting = bool(d[4])
	if d[1] and cig == null:
		cig = Node3D.new()
		add_child(cig)
	elif not d[1] and cig != null:
		cig.queue_free()
		cig = null
	wear(body, d)

func net_act(kind: String) -> void:
	if ONCE.has(kind):
		if body.has_method("net_act"):
			body.net_act({"sip": "drink", "puff": "smoke_puff", "shot": "shot", "knock": "knock", "cup": "drink_cup"}[kind], [])
		else:
			body.call(ONCE[kind])

# ---------- player.gd for the host's modules ----------

# Things go over by what they are (catalogue type / drink) and are made anew there; the real one stays here, out of sight.
func _hand_over(n: Node3D, how: String, args: Array) -> void:
	if held != null and is_instance_valid(held):
		return
	grip(n)
	_mode = "two" if how == "hold_two_handed" else ("one" if str(n.get_meta("item", "")) in ["beer", "long", "shot"] else ("bag" if str(n.get_meta("item", "")).begins_with("trash_bag") else "free"))
	Net.do(self, how, [_what(n)] + args)

# The thing is in their hands on this computer, out of sight. Their own computer is not told: it does the same by itself
# (furniture, acts/haul.gd). gave_up() takes it back.
func grip(n: Node3D) -> void:
	held = n
	_mode = "two"
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	add_child(n)
	n.visible = false
	n.process_mode = Node.PROCESS_MODE_DISABLED
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		b.set_meta("layer_was", (b as CollisionObject3D).collision_layer)
		(b as CollisionObject3D).collision_layer = 0

# A thing for the wire: enough to make it again (player.net_do -> unpack).
static func _what(n: Node3D) -> Dictionary:
	var metas := {}
	for k: StringName in n.get_meta_list():
		var v: Variant = n.get_meta(k)
		if not v is Object and not v is Callable:
			metas[str(k)] = v
	return {"kind": str(n.get_meta("kind", "")), "made": n.get_meta("made", []), "metas": metas, "from": n.global_transform if n.is_inside_tree() else Transform3D.IDENTITY}

static func unpack(d: Dictionary) -> Node3D:
	var n: Node3D
	var m: Array = d.get("made", [])
	if m.size() == 3:
		n = Catalog.make(str(m[0]), m[1], m[2])
	else:
		n = Character.make_item(str(d.get("kind", "beer")))
	for k: String in d.get("metas", {}):
		n.set_meta(k, d.metas[k])
	return n

func hold(n: Node3D, at := Vector3(0.24, -0.3, -0.6), s := 1.0) -> void:
	if str(n.get_meta("item", "")) == "cig":
		Net.do(self, "hold", [_what(n), at, s])
		n.queue_free()
		return
	_hand_over(n, "hold", [at, s])

func hold_two_handed(n: Node3D, no_sprint := false) -> void:
	_hand_over(n, "hold_two_handed", [no_sprint])

func take() -> Node3D:
	var n := held
	held = null
	_mode = ""
	if n == null or not is_instance_valid(n):
		return null
	Net.do(self, "take")
	return _back(n)

func _back(n: Node3D) -> Node3D:
	remove_child(n)
	n.visible = true
	n.transform = Transform3D.IDENTITY
	n.process_mode = Node.PROCESS_MODE_INHERIT
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		(b as CollisionObject3D).collision_layer = int(b.get_meta("layer_was", 1))
	return n

# Their computer put it down / used it up by itself (player.gd): the real one comes back here, null if there was none.
func gave_up() -> Node3D:
	var n := held
	held = null
	_mode = ""
	return _back(n) if n != null and is_instance_valid(n) else null

func _drop_cig(_keep := false) -> Node3D:
	Net.do(self, "drop_cig")
	if cig != null:   # gone at once: a second giver's click must not find it
		cig.queue_free()
		cig = null
	return null

func sit(at: Vector3, look: Vector3) -> void:
	_sitting = true
	Net.do(self, "sit", [at, look])

func stand() -> void:
	_sitting = false
	Net.do(self, "stand")

func tug(from: Vector3) -> void:
	Net.do(self, "tug", [from])

func get_hit(from: Vector3) -> void:
	Net.do(self, "get_hit", [from])
	if body.has_method("net_act"):
		body.net_act("hit", [])

func look_at_point(p: Vector3, secs := 0.4) -> void:
	Net.do(self, "look_at_point", [p, secs])

func hold_talk(who: Node3D) -> void:
	talk_to = who
	Net.do(self, "hold_talk", [who])

func show_arms(on: bool) -> void:
	Net.do(self, "show_arms", [on])

func phone(on: bool) -> void:
	Net.do(self, "phone", [on])

func drink_shot() -> void:
	Net.do(self, "drink_shot")

func drink_anim(kind := "") -> void:
	Net.do(self, "drink_anim", [kind])

func knock() -> void:
	Net.do(self, "knock")

func throw_anim(_release := Callable()) -> void:
	Net.do(self, "throw_anim")

func lean_on(who: Node3D) -> void:
	leaning = who
	lean_lock = false
	lean_to = Vector3.INF
	lean_off = Callable()
	Net.do(self, "lean_on", [who])

# Puts them somewhere else (a module that moves "the" player by global_position calls this for a friend).
func teleport(at: Vector3, yaw := INF) -> void:
	_pos = at
	global_position = at
	if is_finite(yaw):
		_yaw = yaw
		rotation.y = yaw
	_jumps += 1
	Net.do(self, "teleport", [at, yaw])

func hands_full() -> bool:
	return held != null and is_instance_valid(held) and _mode == "two"

func can_smoke() -> bool:
	return cig == null and _mode != "two" and not (keys.has("kitchen") and not key_away)

func no_smoke_why() -> String:
	return "The key is in your left hand" if keys.has("kitchen") and not key_away else "Your left hand is full"

func smoking_inside() -> bool:
	if cig == null:
		return false
	var key := Rooms.room_at(global_position)
	return key != "" and not Rooms.is_balcony(key)

func drunk_k() -> float:
	return clampf((Net.state(self).drunk - 20.0) / 80.0, 0.0, 1.0)

func phone_k() -> float:
	return 1.0 if _phone else 0.0
