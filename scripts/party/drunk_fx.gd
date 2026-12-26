# Party module: the drunk screen effect (shaders/drunk.gdshader, hidden below 20 drunk) and the blackout at 100:
# fade out, wake up somewhere else in the house (whatever the player carries stays in their hands). It comes at once, also in
# the middle of a drinking game (given up) or the shot shift (door_shift_job.gd pass_out).
# Co-op: no waking up elsewhere. The host keeps who is down: DOWN_T s on the floor where they stood (their own computer looks up
# from there, the others see their body go over), then up again at the same place, at the usual cost. Dragging them (drag_guest.gd)
# stops the clock; out in the fresh air they are up at once and the party keeps its fun.
# Command line: `-- --blackout[=s]`: after s s of the night the last friend (alone: the player) is full, with
# `--blackout-host` the host.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const DOWN_T := 7.0
const NET := ["net_down", "net_up", "net_dragged"]

const SHADER = preload("res://shaders/drunk.gdshader")
const FAR := 6.0     # wake up at least this far away

var party: Node
var _fx: ColorRect
var _due := false    # waiting for the stage
var _busy := false
var _queue: Array = []   # co-op, host: players whose blackout is due
var _down := {}          # co-op, host: peer id -> {"helper": who drags them, "fresh": bool, "spot": Area3D}
var _view: Camera3D      # co-op, this computer's player is down: the view from the floor ...
var _dragged := false    # (... or their own, while pulled along)
var _lids: CanvasLayer   # ... and the dark over it
var _test := -1.0

func setup(p: Node) -> void:
	party = p
	var layer := CanvasLayer.new()
	layer.layer = 10   # under the HUD (20) and the minigames (50): text stays readable
	add_child(layer)
	_fx = _rect(layer)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	_fx.material = m
	_fx.visible = false
	party.limit.connect(func(meter: String) -> void:
		if meter != "drunk":
			return
		if Net.running:
			_queue.append(Net.who())
		else:
			_due = true)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--blackout"):
			_test = float(a.get_slice("=", 1)) if a.contains("=") else 1.0

static func _rect(layer: CanvasLayer) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(r)
	return r

func _process(dt: float) -> void:
	if _test > 0.0 and not Net.client() and (not Net.running or Net.going):
		_test -= dt
		if _test <= 0.0:
			var p: Node = Net.players()[0] if "--blackout-host" in OS.get_cmdline_user_args() else Net.players().back()
			Net.as_player(p, func() -> void: party.add("drunk", 200.0))
	var k := clampf((float(party.drunk) - 20.0) / 80.0, 0.0, 1.0)
	_fx.visible = k > 0.0
	if _fx.visible:
		(_fx.material as ShaderMaterial).set_shader_parameter("k", k)
	if Net.running:
		_coop()
		return
	if _busy:
		return
	if not _due:
		return
	var player := Net.who()
	var jobs := get_tree().get_first_node_in_group("jobs")
	var crowd := get_tree().get_first_node_in_group("crowd")
	if player == null or (crowd != null and not crowd.ready_nav):
		return
	if player.frozen and not (jobs != null and (jobs.busy or jobs.locked)):
		return
	if party.take_stage("blackout"):
		_blackout(player, jobs)

func _blackout(player: Node, jobs: Node) -> void:
	_busy = true
	_due = false
	player.frozen = true
	var game: Node = jobs.current if jobs != null else null
	if game != null:
		game.process_mode = Node.PROCESS_MODE_DISABLED   # the hands stop here
	if jobs != null and jobs.locked:
		jobs.get_node("door_shift_job").pass_out()
	var layer := CanvasLayer.new()
	layer.layer = 60   # over the HUD and the minigames: the lights are out
	add_child(layer)
	var black := _rect(layer)
	black.modulate.a = 0.0
	await _fade(black, "modulate:a", 1.0, 1.4)
	if game != null and is_instance_valid(game):
		if game.decided():
			game.end(game._won)
		else:
			game.give_up()
		player.frozen = true
	_wake_somewhere(player)
	var text := Label.new()
	text.text = "...where am I?"
	text.add_theme_font_size_override("font_size", 12)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.modulate.a = 0.0
	layer.add_child(text)
	await _fade(text, "modulate:a", 1.0, 0.6)
	await get_tree().create_timer(1.4).timeout
	party.event("blackout")
	await _fade(text, "modulate:a", 0.0, 0.4)
	black.visible = false
	await _open_eyes(layer)
	layer.queue_free()
	if is_instance_valid(player):
		player.frozen = false
	party.leave_stage("blackout")
	_busy = false

# Eyes open: two lids part, blink once, then open wide.
func _open_eyes(layer: CanvasLayer) -> void:
	var top := _rect(layer)
	var bottom := _rect(layer)
	top.anchor_bottom = 0.5
	bottom.anchor_top = 0.5
	for open: Array in [[0.3, 0.7], [0.08, 0.35], [1.0, 0.9]]:
		var o: float = open[0]
		var secs: float = open[1]
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tw.tween_property(top, "anchor_bottom", 0.5 * (1.0 - o), secs)
		tw.tween_property(bottom, "anchor_top", 0.5 + 0.5 * o, secs)
		await tw.finished

func _fade(n: CanvasItem, prop: String, to: float, secs: float) -> void:
	var tw := create_tween()
	tw.tween_property(n, prop, to, secs)
	await tw.finished

# A random open spot away from here, looking down the longest free line.
func _wake_somewhere(player: Node) -> void:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null:
		return
	var from: Vector3 = player.global_position
	var to: Vector3 = crowd.random_point()
	for _i in 8:
		if to.distance_to(from) >= FAR:
			break
		to = crowd.random_point()
	player.global_position = to + Vector3(0, 0.05, 0)
	player.velocity = Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var eye := to + Vector3(0, 1.2, 0)
	var best := 0.0
	var yaw := 0.0
	for i in 8:
		var a := TAU * i / 8.0
		var q := PhysicsRayQueryParameters3D.create(eye, eye + Vector3(-sin(a), 0, -cos(a)) * 8.0)
		q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		var d: float = 8.0 if hit.is_empty() else eye.distance_to(hit["position"])
		if d > best:
			best = d
			yaw = a
	player.rotation.y = yaw
	player.cam.rotation.x = 0.0

# ---------- co-op ----------

func _coop() -> void:
	_floor_view()
	for p: Variant in _queue.duplicate():
		if not is_instance_valid(p) or not p in Net.players() or _down.has(Net.id_of(p)):
			_queue.erase(p)
		elif not party.over and party.stage != "ending":
			Net.as_player(p, _try.bind(p))

func _try(p: Node) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	if p.frozen and not (jobs != null and (jobs.busy or jobs.locked)):
		return
	if party.stage == "police" and party.easy:   # still on their way: they turn to somebody else (police.gd)
		party.leave_stage("police")
	if party.take_stage("blackout"):
		_queue.erase(p)
		_knock_out(p, jobs)

func _knock_out(p: Node, jobs: Node) -> void:
	var id := Net.id_of(p)
	var st := {"helper": null, "fresh": false, "spot": null}
	_down[id] = st
	_probe("%s down" % Net.name_of(p))
	if jobs != null:
		if jobs.locked and jobs.has_node("door_shift_job"):
			jobs.get_node("door_shift_job").pass_out()
		var game: Node = jobs.current if jobs.busy else null
		if game != null:
			if game.decided():
				game.end(game._won)
			else:
				game.give_up()
	p.frozen = true
	net_down(p)
	Net.tell(null, "drunk_fx", "net_down", [p])
	for other: Node in Net.players():
		if other != p:
			Net.flash(other, "%s passed out" % Net.name_of(p), 4.0)
	_offer_drag(p, st)
	var left := DOWN_T
	while left > 0.0 and is_instance_valid(p) and Net.roster.has(id) and not st.fresh and not party.over and party.stage != "ending":
		await get_tree().process_frame
		if st.helper == null:
			left -= get_process_delta_time()
		if is_instance_valid(st.spot):
			(st.spot as Area3D).global_position = (p as Node3D).global_position + Vector3(0, 0.3, 0)
			(st.spot as Area3D).collision_layer = Hotspot.LAYER if st.helper == null else 0
	if is_instance_valid(st.spot):
		(st.spot as Area3D).get_parent().queue_free()
	if st.helper != null and _drag() != null:   # up again in somebody's hands
		_drag().release_player(p)
	_down.erase(id)
	_probe("player up, fresh=%s left=%.1f" % [st.fresh, left])
	if not is_instance_valid(p) or not Net.roster.has(id):
		return
	Net.as_player(p, func() -> void:
		var had: float = party.fun
		party.event("blackout")
		if st.fresh and had > party.fun:   # fresh air: the party never noticed
			party.add("fun", had - party.fun)
		p.frozen = false
		party.leave_stage("blackout"))
	net_up(p)
	Net.tell(null, "drunk_fx", "net_up", [p])

func _probe(text: String) -> void:   # (tests)
	if Net.quick:
		print("probe blackout t=%.1f: %s" % [party.stats["time"], text])

# Who is down (host).
func is_down(p: Node) -> bool:
	return _down.has(Net.id_of(p))

# Dragging (jobs/fresh_air_job.gd does the pulling): a spot on the body, and the job's word on how it goes.
func _drag() -> Node:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var m: Node = jobs.modules.get("fresh_air") if jobs != null else null
	return m if m != null and m.has_method("drag_player") else null

func _offer_drag(p: Node, st: Dictionary) -> void:
	var drag := _drag()
	if drag == null:
		return
	if not drag.is_connected("picked_up", _picked_up):
		drag.connect("picked_up", _picked_up)
		drag.connect("let_go", _let_go)
		drag.connect("fresh_air", _fresh)
	var home := Node3D.new()
	party.get_parent().add_child(home)
	st.spot = Hotspot.make(home, Vector3(1.4, 0.6, 1.4), Vector3.ZERO, _take.bind(p), "Drag %s out" % Net.name_of(p))
	(st.spot as Area3D).global_position = (p as Node3D).global_position + Vector3(0, 0.3, 0)

func _take(p: Node) -> void:
	var who := Net.who()
	var drag := _drag()
	if drag != null and who != p and not is_down(who):
		drag.drag_player(who, p)

func _picked_up(p: Node, by: Node) -> void:
	_probe("%s picked up by %s" % [Net.name_of(p), Net.name_of(by)])
	if _down.has(Net.id_of(p)):
		_down[Net.id_of(p)].helper = by
		Net.as_player(by, func() -> void: party.happened.emit("dragged", 0.0))
		net_dragged(p, true)
		Net.tell(null, "drunk_fx", "net_dragged", [p, true])

func _let_go(p: Node) -> void:
	_probe("%s let go" % Net.name_of(p))
	if _down.has(Net.id_of(p)):
		_down[Net.id_of(p)].helper = null
		net_dragged(p, false)
		Net.tell(null, "drunk_fx", "net_dragged", [p, false])

func _fresh(p: Node) -> void:
	_probe("%s in the fresh air" % Net.name_of(p))
	if _down.has(Net.id_of(p)):
		_let_go(p)
		_down[Net.id_of(p)].fresh = true

# Their own computer: pulled along, they see it through their own eyes (drag_guest.gd moves them).
func net_dragged(p: Node, on: bool) -> void:
	if p == null or p != Net.local() or _view == null or not is_instance_valid(_view):
		return
	_dragged = on
	p.cam.current = on
	if not on:
		p.cam.position = Vector3(0, 1.6, 0)
		p.cam.rotation = Vector3.ZERO
		_view.current = true

# On every computer: player p goes down.
func net_down(p: Node) -> void:
	if p == null:
		return
	if p != Net.local():
		if p.get("body") != null:
			p.body.black_out()
		return
	p.show_arms(false)
	p.cam.visible = false
	_view = Camera3D.new()
	_view.fov = 75.0
	_view.near = 0.05
	party.get_parent().add_child(_view)
	_view.global_transform = p.cam.global_transform
	_view.current = true
	_lids = CanvasLayer.new()
	_lids.layer = 60
	add_child(_lids)
	var black := _rect(_lids)
	black.name = "Black"
	black.modulate.a = 0.0
	var text := Label.new()
	text.text = "You passed out"
	text.add_theme_font_size_override("font_size", 12)
	text.set_anchors_preset(Control.PRESET_FULL_RECT)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.modulate.a = 0.0
	_lids.add_child(text)
	var tw := _lids.create_tween()
	tw.tween_property(black, "modulate:a", 1.0, 1.4)
	tw.tween_property(text, "modulate:a", 1.0, 0.4)
	tw.tween_interval(0.6)
	tw.tween_property(black, "modulate:a", 0.45, 1.2)   # eyes half open: the ceiling, legs going by
	tw.parallel().tween_property(text, "modulate:a", 0.0, 0.6)

# Their own eyes on the floor (also while somebody drags them).
func _floor_view() -> void:
	if _view == null or not is_instance_valid(_view):
		return
	var p := Net.local() as Node3D
	if p == null:
		return
	p.set("frozen", true)   # a game or the pause menu ending meanwhile does not get them up
	if _dragged:
		return
	var want := Transform3D(Basis.from_euler(Vector3(1.0, p.rotation.y, 0.45)), p.global_position + Vector3(0, 0.25, 0))
	_view.global_transform = _view.global_transform.interpolate_with(want, 1.0 - exp(-4.0 * get_process_delta_time()))

func net_up(p: Node) -> void:
	if p == null:
		return
	if p != Net.local():
		if p.get("body") != null:
			p.body.wake_up()
		return
	if _view != null and is_instance_valid(_view):
		_view.queue_free()
	_view = null
	_dragged = false
	p.cam.visible = true
	p.cam.current = true
	p.show_arms(true)
	p.set("frozen", false)
	var layer := _lids
	_lids = null
	if layer == null:
		return
	for c: Node in layer.get_children():
		c.queue_free()
	await _open_eyes(layer)
	layer.queue_free()

# The night is over while somebody is down.
func clear() -> void:
	for id: int in _down:
		if _drag() != null and Net.player(id) != null:
			_drag().release_player(Net.player(id))
	_dragged = false
	_queue.clear()
	if _view != null and is_instance_valid(_view):
		_view.queue_free()
		var p := Net.local()
		if p != null:
			p.cam.visible = true
			p.cam.current = true
	_view = null
	if _lids != null:
		_lids.queue_free()
	_lids = null
