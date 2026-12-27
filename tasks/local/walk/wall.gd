# A real player.gd body against walls and a guest, split screen (Settings.pane) against solo: speed after every step.
# <godot> --headless --path . --fixed-fps 60 -s res://tasks/local/walk/wall.gd
extends SceneTree

var S: Node
var p: CharacterBody3D
var guest: CharacterBody3D
var walls: Array[Node] = []

func _initialize() -> void:
	_run.call_deferred()

func _box(size: Vector3, pos: Vector3) -> Node:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = pos
	root.add_child(b)
	return b

func _stick(v: Vector2, run: bool) -> void:
	S.stick = v
	var e := InputEventKey.new()
	e.keycode = S.code("run")
	e.physical_keycode = e.keycode
	e.pressed = run and v != Vector2.ZERO
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _stand(at: Vector3, pane: bool) -> void:
	_stick(Vector2.ZERO, false)
	S.pane = pane
	p.global_position = at
	p.velocity = Vector3.ZERO
	p._calm()
	p._brake = 0.0
	p._shove = Vector3.ZERO
	for i in 20:
		await physics_frame

# speed after each of n steps
func _go(n: int) -> Array[float]:
	var out: Array[float] = []
	await physics_frame
	var last := p.global_position
	for i in n:
		await physics_frame
		var d := p.global_position - last
		last = p.global_position
		out.append(Vector2(d.x, d.z).length() * Engine.physics_ticks_per_second)
	return out

func _say(label: String, v: Array[float]) -> void:
	var end: float = v[-1]
	var t95 := -1
	var t99 := -1
	var drop := 0.0
	for i in v.size():
		if t95 < 0 and v[i] >= end * 0.95:
			t95 = i + 1
		if t99 < 0 and v[i] >= end * 0.99:
			t99 = i + 1
		if i:
			drop = maxf(drop, v[i - 1] - v[i])
	print("%-34s end %.2f m/s | 95%% after %.3f s, 99%% after %.3f s | first steps %s" % [label, end, t95 / 60.0, t99 / 60.0,
		" ".join(v.slice(0, 12).map(func(x: float) -> String: return "%.1f" % x))])

func _run() -> void:
	S = root.get_node("Settings")
	Engine.physics_ticks_per_second = 60
	_box(Vector3(400, 1, 400), Vector3(0, -0.5, 0))
	p = load("res://scripts/player.gd").new()
	p.position = Vector3(100, 0, 100)
	root.add_child(p)
	for i in 30:
		await physics_frame
	for run: bool in [false, true]:
		var kind := "run" if run else "walk"
		for pane: bool in [false, true]:
			var who := "pane" if pane else "solo"
			await _stand(Vector3(100, 0, 100), pane)
			_stick(Vector2(0, -1), run)
			_say("free %s %s" % [kind, who], await _go(40))
	walls.append(_box(Vector3(200, 3, 1), Vector3(0, 1.5, -0.5)))   # its face: z = 0
	for run: bool in [false, true]:
		var kind := "run" if run else "walk"
		for deg: int in [20, 45, 60, 75]:
			for pane: bool in [false, true]:
				await _stand(Vector3(0, 0, 0.301), pane)
				var a := deg_to_rad(deg)   # from straight into the wall
				_stick(Vector2(sin(a), -cos(a)), run)
				_say("wall %d deg %s %s" % [deg, kind, "pane" if pane else "solo"], await _go(40))
	walls.append(_box(Vector3(1, 3, 200), Vector3(-30.5, 1.5, 0)))   # a corner with it: face x = -30
	# a wobbling thumb into the corner: stop and go (split screen, player.gd floor_block_on_wall)
	for run: bool in [false, true]:
		for how: String in ["blocked (Godot)", "as in the game"]:
			var flips := 0
			var stops := 0
			var most := 0.0
			var trail := ""
			for seed_ in 12:
				await _stand(Vector3(-29.55 + 0.01 * seed_, 0, 0.5), true)
				p.floor_block_on_wall = how != "as in the game"
				var rng := RandomNumberGenerator.new()
				rng.seed = seed_
				var v: Array[float] = []
				var last := p.global_position
				for i in 60:
					var w := deg_to_rad(45.0 + 25.0 * sin(i * 0.12 + seed_) + rng.randfn(0.0, 5.0))
					_stick(Vector2(-sin(w), -cos(w)), run)
					await physics_frame
					v.append((p.global_position - last).length() * 60.0)
					last = p.global_position
				for i in range(2, v.size()):
					flips += int((v[i] - v[i - 1]) * (v[i - 1] - v[i - 2]) < 0.0 and minf(absf(v[i] - v[i - 1]), absf(v[i - 1] - v[i - 2])) > 0.25)
				for i in range(1, v.size() - 1):
					stops += int(v[i] < 0.05 and v[i - 1] > 0.2 and v[i + 1] > 0.2)
				most = maxf(most, maxf(-29.7 - p.global_position.x, 0.3 - p.global_position.z))
				if seed_ == 3:
					trail = " ".join(v.slice(0, 26).map(func(x: float) -> String: return "%.1f" % x))
			print("into the corner %s, %s: flips %d, single stops %d, deepest into a wall %.4f m | %s" % ["run" if run else "walk", how, flips, stops, most, trail])
	# ... which must not make steep things climbable
	for deg: int in [55, 65, 80]:
		var slope := _box(Vector3(20, 1, 20), Vector3(50, 0, 100))
		slope.rotation.x = deg_to_rad(deg)
		slope.position.y = 0.0
		for blocked: bool in [true, false]:
			p.floor_block_on_wall = blocked
			await _stand(Vector3(50, 0, 106), true)
			_stick(Vector2(0, -1), true)
			var high := 0.0
			for i in 150:
				await physics_frame
				high = maxf(high, p.global_position.y)
			print("slope %d degrees, %s: up to %.2f m, stopped at z %.2f (its foot: %.2f)" % [deg, "blocked" if blocked else "as in the game", high, p.global_position.z, 100.0 + 0.5 / sin(deg_to_rad(deg))])
		slope.queue_free()
	p.floor_block_on_wall = false
	await _stand(Vector3(100, 0, 100), true)
	for run: bool in [false, true]:
		for pane: bool in [false, true]:
			var who := "%s %s" % ["run" if run else "walk", "pane" if pane else "solo"]
			await _stand(Vector3(-29.0, 0, 1.0), pane)
			_stick(Vector2(-1, -1).normalized(), run)
			var into := await _go(60)
			print("corner, pressing into it %-9s max of the last 30 steps %.3f m/s, at %s" % [who, into.slice(30).max(), str(p.global_position.snapped(Vector3.ONE * 0.001))])
			_stick(Vector2(1, -1).normalized(), run)
			_say("corner, out along one wall " + who, await _go(40))
	for w in walls:
		w.queue_free()
	guest = CharacterBody3D.new()
	guest.add_to_group("characters")
	root.add_child(guest)
	for side: float in [0.0, 0.3]:
		for pane: bool in [false, true]:
			guest.global_position = Vector3(side, 0, -500)
			await _stand(Vector3(0, 0, 6), pane)
			guest.global_position = Vector3(side, 0, 0)
			_stick(Vector2(0, -1), true)
			var near := 99.0
			var up := 0.0
			var down := 0.0
			var low := 99.0
			var trail: Array[String] = []
			await physics_frame
			var last := p.global_position
			var was := -1.0
			for i in 150:
				await physics_frame
				var d := p.global_position - last
				last = p.global_position
				var v := Vector2(d.x, d.z).length() * 60.0
				var e: Vector3 = p.cam.global_position
				near = minf(near, Vector2(e.x - side, e.z).length())
				if was >= 0.0 and i > 20:   # (running by then)
					up = maxf(up, v - was)
					down = maxf(down, was - v)
					low = minf(low, v)
					if absf(v - 6.0) > 0.05:
						trail.append("%.1f" % v)
				was = v
			print("guest %.1f m aside %s: largest change per step down %.2f up %.2f m/s | slowest %.2f | eye to guest at least %.3f m | passed %s\n    speeds while not 6: %s" % [side, "pane" if pane else "solo", down, up, low, near, str(p.global_position.z < -0.6), " ".join(trail)])
	quit()
