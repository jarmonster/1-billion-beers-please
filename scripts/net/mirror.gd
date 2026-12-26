# Shows the host's world on the clients (child "Mirror" of the autoload Net). The host finds things by itself, nothing has to be reported:
#   characters  every visible Character in the world (group "characters"): place at 15 Hz, actions (signal acted), lasting state (net_state).
#               A client's copy is a puppet: no Brain, no physics.
#   props       everything made by Catalog.make() that is not placed furniture (group "catalog"): place, visibility.
#   hotspots    all of hotspot.gd: place, size, hint. On a client only these copies can be clicked; the click runs on the host with
#               Net.who() = that player.
# What the scan cannot know, the owner of the thing reports (host):
#   add(node, maker, data)   a home-made prop: res:// script `maker` has static func net_make(data) -> Node3D and may have
#                            static func net_update(node, data); update(node, data) sends new data. Goes when the node goes.
#   thing(key, node)         call it on EVERY computer for something all of them build (door, window, receiver ...); then on the host
#   push(key, data)          -> node.net_apply(data) on the clients, the last data also for a thing that comes later.
#   crowd(bytes)             the extras, packed by crowd.gd -> crowd.net_extras(bytes).
# enc() / dec(): values for the wire; characters, props and players inside them travel as their number.
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const SCAN := 0.2
const MOVE := 1.0 / 15.0
const REACH := 5.0       # m from their body a client may click (2.5 plus what the wire hides)

var _ids := {}           # host: instance id -> number
var _nodes := {}         # number -> node (host: the real one, client: the copy)
var _sent := {}          # host: number -> what was sent last
var _things := {}        # key -> node
var _data := {}          # key -> last push
var _next := 0
var _asked := {}         # client: spot number -> ms of a click the host has not answered yet
var _scan_t := 0.0
var _move_t := 0.0
var _root: Node3D        # client: the copies hang here

func clear() -> void:
	_ids.clear()
	_nodes.clear()
	_sent.clear()
	_things.clear()
	_data.clear()
	_asked.clear()
	_next = 0
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null

# ---------- host ----------

func tick(dt: float) -> void:
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = SCAN
		_scan()
	_move_t -= dt
	if _move_t <= 0.0:
		_move_t = MOVE
		_places()

func _world() -> Node:
	return get_tree().current_scene

func _shown(n: Node3D) -> bool:
	return n.is_inside_tree() and n.is_visible_in_tree() and not n.is_queued_for_deletion() and _world() != null \
		and _world().is_ancestor_of(n) and n.get_viewport() == get_tree().root

# Part of a body or a view: shown with that, not by itself.
func _worn(n: Node) -> bool:
	var p := n.get_parent()
	while p != null and p != _world():
		if p is Character or p is Camera3D or p.is_in_group("player") or p.is_in_group("catalog"):
			return true
		p = p.get_parent()
	return false

func _number(n: Node) -> int:
	var i := n.get_instance_id()
	if not _ids.has(i):
		_next += 1
		_ids[i] = _next
		_nodes[_next] = n
	return _ids[i]

func _scan() -> void:
	var here := {}
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if not _shown(c) or c.is_in_group("bodies") or c.has_meta("net_local") or _worn(c):
			continue
		var id := _number(c)
		here[id] = true
		if not _sent.has(id):
			var look: Dictionary = c.template.duplicate()
			for k: Variant in look.keys():
				if str(k).begins_with("_"):
					look.erase(k)
			var tag: Label3D = null
			for l: Node in c.get_children():
				if l is Label3D:
					tag = l
			_sent[id] = []
			_char.rpc(id, look, c.global_position, c.global_rotation.y, tag.text if tag != null else "", str(c.name))
			if c.has_signal("acted") and not c.has_meta("net_on"):
				c.set_meta("net_on", true)
				c.connect("acted", func(a: String, d: Array) -> void:
					if _sent.has(id) and Net.going:
						_act.rpc(id, a, enc(d)))
		if c.has_method("net_state"):
			var st: Array = c.net_state()
			if st != _sent[id]:
				_sent[id] = st
				_state.rpc(id, enc(st))
	for n: Node3D in get_tree().get_nodes_in_group("catalog"):
		if n.is_in_group("furniture") or not _shown(n) or n.has_meta("net_local") or _worn(n):
			continue
		var id := _number(n)
		here[id] = true
		var m: Array = n.get_meta("made", [])
		if not _sent.has(id) and m.size() == 3:
			_sent[id] = n.global_transform
			_prop.rpc(id, str(m[0]), m[1], m[2], n.global_transform)
	for h: Area3D in get_tree().get_nodes_in_group("hotspots"):
		if not h.is_inside_tree() or h.is_queued_for_deletion() or h.collision_layer == 0 or h.has_meta("net_local") or not (h.on_interact as Callable).is_valid():
			continue
		var id := _number(h)
		here[id] = true
		var size: Vector3 = ((h.get_child(0) as CollisionShape3D).shape as BoxShape3D).size
		var now := [h.global_transform, size, h.hint]
		if not _sent.has(id) or not _sent[id] is Array or not (_sent[id] as Array).size() == 3 or _sent[id][1] != size or _sent[id][2] != h.hint \
				or not (_sent[id][0] as Transform3D).is_equal_approx(h.global_transform):
			_sent[id] = now
			_spot.rpc(id, now[0], size, h.hint)
	for id: int in _sent.keys():
		if _sent[id] is String:   # add(): goes with its node
			if is_instance_valid(_nodes[id]) and not (_nodes[id] as Node).is_queued_for_deletion():
				continue
		elif here.has(id):
			continue
		_drop(id)

func _drop(id: int) -> void:
	_sent.erase(id)
	var i: Variant = _ids.find_key(id)
	if i != null:
		_ids.erase(i)
	_nodes.erase(id)
	_free.rpc(id)

# number (u16), x y z (cm, s16), yaw (u8): 9 bytes each.
func _places() -> void:
	var b := PackedByteArray()
	for id: int in _sent:
		var n: Variant = _nodes.get(id)
		if not is_instance_valid(n) or not n is Node3D or n is Area3D:
			continue
		var n3 := n as Node3D
		if n3 is Character:
			var at := b.size()
			b.resize(at + 9)
			b.encode_u16(at, id)
			for k in 3:
				b.encode_s16(at + 2 + k * 2, clampi(roundi(n3.global_position[k] * 100.0), -32000, 32000))
			b.encode_u8(at + 8, int(fposmod(n3.global_rotation.y, TAU) / TAU * 256.0) % 256)
		elif _sent[id] is Transform3D and n3.is_inside_tree() and not (_sent[id] as Transform3D).is_equal_approx(n3.global_transform):
			_sent[id] = n3.global_transform
			_moved.rpc(id, n3.global_transform)
	if not b.is_empty():
		_walk.rpc(b)

func add(n: Node3D, maker: String, data := {}) -> void:
	if not Net.running or not Net.is_host():
		return
	n.set_meta("net_local", true)
	var id := _number(n)
	_sent[id] = maker
	_made.rpc(id, maker, enc(data), n.global_transform)

func update(n: Node3D, data: Dictionary) -> void:
	if Net.running and Net.is_host() and _ids.has(n.get_instance_id()):
		_changed.rpc(_ids[n.get_instance_id()], enc(data), n.global_transform)

func thing(key: String, n: Node) -> void:
	if not Net.running:
		return
	_things[key] = n
	if _data.has(key) and Net.client():
		n.net_apply.call_deferred(_data[key])

func push(key: String, data: Array) -> void:
	if Net.running and Net.is_host() and _data.get(key) != data:
		_data[key] = data.duplicate(true)
		_push.rpc(key, enc(data))

func crowd(b: PackedByteArray) -> void:
	if Net.going and Net.is_host():
		_crowd.rpc(b)

# ---------- client ----------

func _home() -> Node3D:
	if _root == null or not is_instance_valid(_root):
		_root = Node3D.new()
		_root.name = "Mirrored"
		_world().add_child(_root)
	return _root

func _put(id: int, n: Node3D) -> void:
	if _nodes.has(id) and is_instance_valid(_nodes[id]):
		(_nodes[id] as Node).queue_free()
	_nodes[id] = n
	_home().add_child(n)

@rpc("authority", "call_remote", "reliable")
func _char(id: int, look: Dictionary, pos: Vector3, yaw: float, tag: String, name_: String) -> void:
	var c: Node3D = Character.new()
	c.setup(look)
	c.name = name_
	c.set("puppet", true)
	c.collision_layer = 0
	c.collision_mask = 0
	c.add_to_group("guests")
	_put(id, c)
	c.global_position = pos
	c.rotation.y = yaw
	if tag != "":
		c.add_child(tag_label(tag))

static func tag_label(text: String) -> Label3D:   # as flatmates.gd
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.003
	l.font_size = 40
	l.outline_size = 10
	l.position = Vector3(0, 2.05, 0)
	return l

@rpc("authority", "call_remote", "reliable")
func _act(id: int, action: String, data: Array) -> void:
	var c: Node = _nodes.get(id)
	if c != null and c.has_method("net_act"):
		c.net_act(action, dec(data))

@rpc("authority", "call_remote", "reliable")
func _state(id: int, st: Array) -> void:
	var c: Node = _nodes.get(id)
	if c != null and c.has_method("net_apply"):
		c.net_apply(dec(st))

@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _walk(b: PackedByteArray) -> void:
	for at in range(0, b.size() - 8, 9):
		var c: Node3D = _nodes.get(b.decode_u16(at))
		if c == null or not is_instance_valid(c):
			continue
		var p := Vector3(b.decode_s16(at + 2), b.decode_s16(at + 4), b.decode_s16(at + 6)) * 0.01
		var yaw := b.decode_u8(at + 8) / 256.0 * TAU
		if c.has_method("net_to"):
			var was: Vector3 = c.get_meta("net_at", p)
			c.set_meta("net_at", p)
			c.net_to(p, yaw, (p - was) / MOVE)
		else:
			c.global_position = p
			c.rotation.y = yaw

@rpc("authority", "call_remote", "reliable")
func _prop(id: int, type: String, color: Variant, size: Variant, xf: Transform3D) -> void:
	var n := Catalog.make(type, color, size)
	for b: Node in n.find_children("*", "CollisionObject3D", true, false):
		(b as CollisionObject3D).collision_layer = 0
	_put(id, n)
	n.global_transform = xf

@rpc("authority", "call_remote", "reliable")
func _moved(id: int, xf: Transform3D) -> void:
	var n: Node3D = _nodes.get(id)
	if n != null and is_instance_valid(n):
		n.global_transform = xf

@rpc("authority", "call_remote", "reliable")
func _made(id: int, maker: String, data: Dictionary, xf: Transform3D) -> void:
	if not maker.begins_with("res://scripts/"):
		return
	var n: Node3D = load(maker).net_make(dec(data))
	n.set_meta("net_maker", maker)
	_put(id, n)
	n.global_transform = xf

@rpc("authority", "call_remote", "reliable")
func _changed(id: int, data: Dictionary, xf: Transform3D) -> void:
	var n: Node3D = _nodes.get(id)
	if n != null and is_instance_valid(n):
		n.global_transform = xf
		load(str(n.get_meta("net_maker"))).net_update(n, dec(data))

@rpc("authority", "call_remote", "reliable")
func _spot(id: int, xf: Transform3D, size: Vector3, hint: String) -> void:
	var h: Area3D = _nodes.get(id)
	if h == null or not is_instance_valid(h):
		h = Hotspot.copy(size, hint, _press.bind(id))
		_put(id, h)
	h.global_transform = xf
	h.set("hint", hint)
	((h.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = size

@rpc("authority", "call_remote", "reliable")
func _free(id: int) -> void:
	var n: Variant = _nodes.get(id)
	_nodes.erase(id)
	if is_instance_valid(n):
		(n as Node).queue_free()

@rpc("authority", "call_remote", "reliable")
func _push(key: String, data: Array) -> void:
	_data[key] = dec(data)
	if _things.has(key) and is_instance_valid(_things[key]):
		_things[key].net_apply(_data[key])

@rpc("authority", "call_remote", "unreliable_ordered", 4)
func _crowd(b: PackedByteArray) -> void:
	var c := get_tree().get_first_node_in_group("crowd")
	if c != null and c.has_method("net_extras"):
		c.net_extras(b)

# A second click on the same spot while the first is still on the way would do it again (a beer taken and put back).
func _press(id: int) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_asked.get(id, -20000)) < 15000:   # (longer than a line may hang; a lost answer does not lock the spot)
		return
	_asked[id] = now
	_click.rpc_id(1, id)

# Sent behind everything the click did (same reliable channel).
@rpc("authority", "call_remote", "reliable")
func _answered(id: int) -> void:
	_asked.erase(id)

@rpc("any_peer", "call_remote", "reliable")
func _click(id: int) -> void:
	_clicked(id)
	if multiplayer.get_remote_sender_id() in multiplayer.get_peers():
		_answered.rpc_id(multiplayer.get_remote_sender_id(), id)

func _clicked(id: int) -> void:
	var f := Net.player(multiplayer.get_remote_sender_id())
	var h: Variant = _nodes.get(id)
	if not Net.is_host() or f == null or f == Net.local() or not is_instance_valid(h) or not h is Area3D:
		return
	var a := h as Area3D
	var size: Vector3 = ((a.get_child(0) as CollisionShape3D).shape as BoxShape3D).size
	if a.collision_layer == 0 or a.global_position.distance_to(f.global_position) > REACH + size.length() * 0.5:
		return
	Net.as_player(f, a.interact)

# For --net-log: how many of what are shown, and where all characters stand (sum).
func census() -> String:
	var n := {"chars": 0, "props": 0, "spots": 0}
	var sum := Vector3.ZERO
	for id: int in _nodes:
		var x: Variant = _nodes[id]
		if not is_instance_valid(x):
			continue
		if x is Character:
			n.chars += 1
			sum += (x as Node3D).global_position
		elif x is Area3D:
			n.spots += 1
		else:
			n.props += 1
	return "%s at %s" % [n, sum.snapped(Vector3.ONE * 0.1)]

# ---------- values for the wire ----------

func enc(v: Variant) -> Variant:
	if v is Object:
		if not is_instance_valid(v):
			return null
		if v is Node and (v as Node).is_in_group("player"):
			return {"@p": Net.id_of(v)}
		if v is Node and _ids.has((v as Node).get_instance_id()):
			return {"@": _ids[(v as Node).get_instance_id()]}
		for id: int in _nodes:   # a client's copy
			if is_same(_nodes[id], v):
				return {"@": id}
		return null
	if v is Callable or v is Signal:
		return null
	if v is Array:
		return (v as Array).map(enc)
	if v is Dictionary:
		var out := {}
		for k: Variant in v:
			out[k] = enc(v[k])
		return out
	return v

func dec(v: Variant) -> Variant:
	if v is Array:
		return (v as Array).map(dec)
	if v is Dictionary:
		if v.size() == 1 and v.has("@"):
			var n: Variant = _nodes.get(v["@"])
			return n if is_instance_valid(n) else null
		if v.size() == 1 and v.has("@p"):
			return Net.player(int(v["@p"]))
		var out := {}
		for k: Variant in v:
			out[k] = dec(v[k])
		return out
	return v
