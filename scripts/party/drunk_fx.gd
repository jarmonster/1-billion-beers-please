# Party module: the drunk screen effect (shaders/drunk.gdshader, hidden below 20 drunk) and the blackout at 100:
# fade out, wake up somewhere else in the house (whatever the player carries stays in their hands). It comes at once, also in
# the middle of a drinking game (given up) or the shot shift (door_shift_job.gd pass_out).
extends Node

const SHADER = preload("res://shaders/drunk.gdshader")
const FAR := 6.0     # wake up at least this far away

var party: Node
var _fx: ColorRect
var _due := false    # waiting for the stage
var _busy := false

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
		if meter == "drunk":
			_due = true)

static func _rect(layer: CanvasLayer) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(r)
	return r

func _process(_dt: float) -> void:
	var k := clampf((float(party.drunk) - 20.0) / 80.0, 0.0, 1.0)
	_fx.visible = k > 0.0
	if _fx.visible:
		(_fx.material as ShaderMaterial).set_shader_parameter("k", k)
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
	# eyes open: two lids part, blink once, then open wide
	var top := _rect(layer)
	var bottom := _rect(layer)
	top.anchor_bottom = 0.5
	bottom.anchor_top = 0.5
	black.visible = false
	for open: Array in [[0.3, 0.7], [0.08, 0.35], [1.0, 0.9]]:
		var o: float = open[0]
		var secs: float = open[1]
		var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		tw.tween_property(top, "anchor_bottom", 0.5 * (1.0 - o), secs)
		tw.tween_property(bottom, "anchor_top", 0.5 + 0.5 * o, secs)
		await tw.finished
	layer.queue_free()
	if is_instance_valid(player):
		player.frozen = false
	party.leave_stage("blackout")
	_busy = false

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
