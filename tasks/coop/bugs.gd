# Headless checks of the bug round 2027-01-01 (tasks/coop/bugs.sh <part>): grab | bag | couple | recv | sound. Prints "ok" / "BAD" / "probe".
extends SceneTree
var part := ""
var began := false
var S: Node
var c: Node
var j: Node
var p: Node
var pl: Node
func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.get_slice("=", 1)
	change_scene_to_file("res://scenes/loading.tscn" if part == "hints" else "res://scenes/main.tscn")
func check(ok: bool, what: String) -> void:
	print("%s %s" % ["ok " if ok else "BAD", what])
func _process(_dt: float) -> bool:
	if began or current_scene == null or current_scene.get_node_or_null("Crowd") == null or current_scene.get_node_or_null("Jobs") == null or current_scene.get_node_or_null("Party") == null: return false
	c = current_scene.get_node("Crowd"); j = current_scene.get_node("Jobs"); p = current_scene.get_node("Party"); pl = current_scene.get_node("Player")
	if part == "hints" and get_first_node_in_group("acts") == null: return false
	if not c.built or not c.ready_nav or not j.built: return false
	S = root.get_node("Settings")
	began = true
	_go()
	return false
func _go() -> void:
	await create_timer(1.0).timeout
	if part != "hints":
		for id: String in j.active.keys(): j.active.erase(id)
	await call(part)
	quit()
func ph(n := 2) -> void:
	for i in n: await physics_frame
func look(at: Vector3) -> void:
	var d: Vector3 = at - pl.cam.global_position
	pl.rotation.y = atan2(-d.x, -d.z)
	pl.cam.rotation = Vector3(atan2(d.y, Vector2(d.x, d.z).length()), 0, 0)
	pl.force_update_transform()
	pl.cam.force_update_transform()
func item(type: String, kind: String) -> Node3D:
	var n: Node3D = load("res://scripts/props/catalog.gd").make(type)
	n.set_meta("item", kind)
	return n

func cig() -> Node3D:
	var n: Node3D = load("res://scripts/character/character.gd").make_item("cigarette")
	n.set_meta("item", "cig")
	return n

# ---------- 8
func sound() -> void:
	var m: Node = p.get_node("crowd_sound")
	m.set_process(false)
	var had := {}
	for z: String in m._z: had[z] = {}
	for s in 20 * 900:   # 15 min of the party
		for z: String in m._z:
			for n: int in m._z[z].slots.size():
				var e: Dictionary = m._z[z].slots[n]
				e.t += 0.05
				if e.t >= e.end: m._play(e, m._pick(z, n))
				had[z][e.clip] = had[z].get(e.clip, 0.0) + 0.05
	for z: String in had:
		var want: Array = (m.BAR if z == "balcony" else m.CLIPS).duplicate()
		var got: Array = had[z].keys()
		want.sort(); got.sort()
		check(got == want, "%s: %s" % [z, str(had[z].keys().map(func(k: String) -> String: return "%s %ds" % [k, had[z][k]]))])

# ---------- 5
func grab() -> void:
	var air: Node = j.modules.fresh_air
	for mode: String in ["empty", "beer", "cig", "bystanders"]:
		var seen := 0
		var took := 0
		var n := 0
		for k in 12:
			if air.state != "": air._reset(true)
			j.active.erase("fresh_air")
			await ph()
			j.start("fresh_air")
			var g: Node3D = air.guest
			await ph(3)
			var dir := Vector3(1, 0, 0).rotated(Vector3.UP, TAU * k / 12.0)
			pl.set_physics_process(false)
			pl.global_position = g.global_position + dir * 1.3
			if pl.held != null: pl.take().queue_free()
			if pl.cig != null: pl._drop_cig()
			S.pane = false
			if mode == "beer":
				var b := item("beer_bottle", "beer"); b.set_meta("sips", 2); pl.hold(b)
			if mode == "cig": pl.hold(cig())
			if mode == "bystanders":
				var others: Array = c.guests.filter(func(o: Node) -> bool: return o != g and not c.is_gone(o)).slice(0, 2)
				for i in others.size():
					others[i].set_physics_process(false)
					others[i].global_position = g.global_position + dir * (0.6 + i * 0.25)   # right in the way
			await ph(3)
			look(g.global_position + Vector3(0, 0.25, 0))
			n += 1
			var a: Node = pl.aimed()
			if a != null and str(a.get("hint")) == "Help them up": seen += 1
			else:
				var eye: Vector3 = pl.cam.global_position
				var rq := PhysicsRayQueryParameters3D.create(eye, eye - pl.cam.global_basis.z * 2.5)
				rq.collide_with_areas = true; rq.exclude = [pl.get_rid()]
				for o: Node3D in get_nodes_in_group("characters"):
					if o is CollisionObject3D: rq.exclude = rq.exclude + [o.get_rid()]
				var hit: Dictionary = pl.get_world_3d().direct_space_state.intersect_ray(rq)
				var what: Node = hit.get("collider")
				var wall := what != null and what is StaticBody3D
				if wall: n -= 1   # no way to them from there
				print("probe %s %d sees %s (%s) %.2f m off, wall %s, guest at %s" % [mode, k, what, what.get_parent().name if what != null else "-", eye.distance_to(hit.get("position", eye)), wall, g.global_position.snapped(Vector3.ONE * 0.1)])
			S.pane = true   # a tap on the phone
			if pl.tap_consumes(): pass
			else: pl._interact()
			S.pane = false
			if air.state == "player": took += 1
			await ph()
			pl.set_physics_process(true)
		check(took == n, "grab %s: aimed %d, took %d of %d" % [mode, seen, took, n])

# ---------- 6
func bag() -> void:
	var space: PhysicsDirectSpaceState3D = pl.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new(); cap.radius = 0.25; cap.height = 1.6
	var ball := SphereShape3D.new(); ball.radius = 0.16
	var n := 0; var stuck := 0; var blind := 0; var far := 0; var gone := 0; var told := 0
	pl.set_physics_process(false)
	for room: Array in [[7.5, 10.0, 12.3, 14.5], [4.2, 6.0, 13.0, 9.4]]:
		var x: float = room[0]
		while x < room[2]:
			var z: float = room[1]
			while z < room[3]:
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = cap; q.collision_mask = 1; q.transform.origin = Vector3(x, 0.95, z)
				if space.intersect_shape(q, 1).is_empty():
					for yaw in 8:
						for pitch: float in [-1.2, -0.8, -0.4, 0.0, 0.5]:
							pl.global_position = Vector3(x, 0.02, z); pl.rotation.y = TAU * yaw / 8.0; pl.cam.rotation = Vector3(pitch, 0, 0)
							pl.force_update_transform()
							if pl.held != null: pl.take().queue_free()
							var b := item("trash_bag_full", "trash_bag_full")
							pl.hold(b)
							await ph(1)
							pl._put_down()
							if pl.held == b: gone += 1; continue
							await ph(1)
							n += 1
							var at := b.global_position
							q = PhysicsShapeQueryParameters3D.new()
							q.shape = ball; q.collision_mask = 1; q.transform.origin = at + Vector3(0, 0.22, 0)
							var bad := not space.intersect_shape(q, 1).is_empty()
							if bad: stuck += 1
							look(at + Vector3(0, 0.25, 0))
							var a: Node = pl.aimed()
							var no: bool = a == null or a.get_parent() != b
							if no: blind += 1
							if at.distance_to(pl.global_position) > 2.6: far += 1
							if (no or (bad and told < 4)) and told < 14:
								told += 1
								print("probe %s from (%.1f %.1f) yaw %d pitch %.1f at %s aims %s" % ["blind" if no else "stuck", x, z, yaw * 45, pitch, at.snapped(Vector3.ONE * 0.01), a.get("hint") if a != null else "-"])
							b.queue_free()
				z += 0.55
			x += 0.55
	check(stuck + blind + far == 0, "bag: %d put down, %d in something solid, %d not clickable, %d out of reach, %d kept" % [n, stuck, blind, far, gone])

# ---------- 4
func couple() -> void:
	Engine.time_scale = 4.0
	var R: Script = load("res://scripts/rooms.gd")
	var m: Node = j.modules.couple
	var heard: Array = []
	j.started.connect(func(id: String) -> void: heard.append(id))
	for run in 4:
		for b: Node in c.guests: b.get_node("Brain").bladder = 100.0
		heard.clear()
		check(j.start("couple") and not j.active.has("couple"), "couple %d: sent off, no ticket" % run)
		var early := false
		var t := 0.0
		while not j.active.has("couple") and t < 100.0:
			await physics_frame
			t += 1.0 / 30.0
			early = early or (not heard.is_empty() and not m._locked)
		if not j.active.has("couple"):
			check(not m.under_way() and c._couple.is_empty(), "no show after %.0f s: silent, nothing left" % t)
			continue
		var key: String = m._key
		var inside: Array = c._couple.who.map(func(g: Node3D) -> bool: return R.room_at(g.global_position + Vector3(0, 0.1, 0)) == key)
		check(inside == [true, true] and not early and heard == ["couple"], "ticket after %.0f s in %s, inside %s, '%s'" % [t, key, inside, j.active.couple.step])
		for i in 200:
			if not j.active.has("couple"): break
			m._knock()
			await physics_frame
		check(not j.active.has("couple") and not m._locked, "knocked out")
		while not c._couple.is_empty(): await physics_frame
	# nobody gets in
	j.start("couple")
	m._time = 89.9
	await create_timer(3.0).timeout
	check(not j.active.has("couple") and not m.under_way() and m._spot == null, "called off without a word")

# ---------- 1
func recv() -> void:
	p.set_process(false)
	j.set_process(false)
	var m: Node = j.modules.dj_overheat
	for night in 3:
		var starts := []
		var fixed := []
		m._count = 0
		m._fixed = -240.0
		for s in 840:
			p.stats["time"] = float(s)
			for id: String in ["dj_overheat", "room5_overheat"]:
				if j.can_start(id) and randf() < 0.02:
					j.start(id)
					starts.append(s)
				elif j.active.has(id) and s - starts[-1] > 50:
					m._unplug(m._st[id]); m._st[id].node.queue_free(); m._install(id); m._finish(id)
					fixed.append(s)
			if s % 20 == 0: await process_frame
		check(starts.size() <= 2 and (starts.size() < 2 or starts[1] - fixed[0] >= 240), "overheats at %s, fixed at %s" % [starts, fixed])

# ---------- 3: what can be clicked in acts 1 and 3 (bugs.sh hints_<n> --act=<n>)
func hints() -> void:
	var seen := {}
	await create_timer(6.0).timeout
	for h: Node in get_nodes_in_group("hotspots"):
		if h.collision_layer != 0: seen[str(h.hint)] = true
	var bad: Array = seen.keys().filter(func(t: String) -> bool: return t.begins_with("Play ") or t.contains("bar shift"))
	check(bad.is_empty() and not j.can_start("bar_shift") and not j.can_start("beer_pong") and not j.can_start("rage_cage"), "act %d: %s" % [S.act, seen.keys()])
	if S.act == 1:
		var m: Node = j.modules.restock_bar
		for kind: String in ["beer", "long"]:
			pl.hold_two_handed(item(kind + "_crate", "crate_" + kind))
			await create_timer(1.2).timeout
			var box: Node3D = j.modules.bar_shift._counter_spots[0]
			pl.global_position = box.global_position + box.global_basis.z * 1.1 - Vector3(0, 1.0, 0)
			await ph(2)
			look(box.global_position)
			await ph(2)
			var a: Node = pl.aimed()
			check(a != null and a.hint == "Restock the bar", "act 1: the counter can be clicked with the %s crate, aims at %s" % [kind, a.hint if a != null else "-"])
			if a != null: a.interact()
			await create_timer(0.3).timeout
		await create_timer(3.0).timeout
		var on: Array = j.modules.bar_shift._counter_spots.filter(func(h: Node) -> bool: return h.collision_layer != 0)
		check(not j.active.has("restock_bar") and on.is_empty(), "act 1: bar stocked, counter off, %d boxes on" % on.size())
	else:
		var mess: Node = get_first_node_in_group("acts").part.mess
		var b: Dictionary = mess.left("trash")[0]
		b.node.global_position = Vector3(9.7, 1.0, 14.77)   # the kitchen window sill, half in the wall
		await create_timer(0.6).timeout
		check(pl.bag_fits(pl.get_world_3d().direct_space_state, b.node.global_position) and b.node.global_position.y < 0.1, "act 3: the stuck bag stands free at %s" % b.node.global_position)

# ---------- swipe down in the quick lobby: into the pocket, and out of the bar during a shift
func swipe() -> void:
	S.quick = true
	var inv: Node = j.get_node("inventory")
	await create_timer(2.0).timeout
	var b: Node3D = item("beer_bottle", "beer")
	b.set_meta("sips", 2)
	pl.hold(b)
	await ph(10)
	var had: bool = pl.held == b
	inv.swipe_down()
	await create_timer(1.0).timeout
	check(had and pl.held == null and inv.things.size() == 1, "beer: in hand %s, then in the pocket %d" % [had, inv.things.size()])
	if pl.held != null: pl.take().queue_free()
	await ph(5)
	var crate: Node3D = item("beer_crate", "crate_beer")
	pl.hold_two_handed(crate)
	await ph(20)
	had = pl.held == crate
	inv.swipe_down()
	await create_timer(1.0).timeout
	check(had and pl.held == null, "crate: in the arms %s, then put down %s" % [had, pl.held == null])
	# a shift, standing behind the counter
	var shift: Node = j.modules.bar_shift
	shift._break_t = 0.0
	shift._counter()
	await create_timer(2.5).timeout
	var on: bool = shift._on
	inv.swipe_down()
	await create_timer(1.5).timeout
	check(on and not shift._inside(), "bar shift: began %s, swiped out of the bar %s" % [on, not shift._inside()])
