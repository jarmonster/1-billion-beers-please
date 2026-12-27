# Records the films between the acts (scripts/acts/films/<name>.gd) as they look in the game: previews/acts/<name>.mp4 (30 fps,
# 640x480, no sound) and .png (one still). Captions and fade as in intro/loader.gd.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 120 --path . --fixed-fps 30 -s res://scripts/tools/clips/film_rec.gd -- <name> [--still=8.0]
#   [--sheet=1,2.5,4 --out=/path/x.png]   only these moments, on one sheet, nothing else is written; a SEAMLESS film (in_hand.gd) adds its
#   last picture and what the player sees after it, and says how much they differ
# With --headless: --test plays the films named, one to the end, once more with skip() in the middle, and compares the scene.
extends SceneTree

const GOLD := Color(1.0, 0.78, 0.2)
var names: Array[String] = []
var still := -1.0
var sheet: Array = []
var out := ""
var test := false
var main: Node
var cam := Camera3D.new()
var film: Node
var layer := CanvasLayer.new()
var fade := ColorRect.new()
var big: Label
var small: Label
var _big_t := 0.0
var _fade_to := 0.0
var _fade_v := 0.0
var n := 0
var frames: Array = []
var _busy := false

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--still="):
			still = float(a.get_slice("=", 1))
		elif a.begins_with("--sheet="):
			sheet = Array(a.get_slice("=", 1).split(",")).map(func(s: String) -> float: return float(s))
		elif a.begins_with("--out="):
			out = a.get_slice("=", 1)
		elif a == "--test":
			test = true
		else:
			names.append(a)

func _process(dt: float) -> bool:
	if main == null:
		root.get_node("Settings").practice = true   # an empty house, as acts 1 and 3 have it
		if names[0].begins_with("open_"):   # with act 1's furniture
			root.get_node("Settings").act = 1
			load("res://scripts/acts/acts.gd").prepare()
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		return false
	if not _busy:
		if not main.get_node("Crowd").built:
			return false
		_busy = true
		_ready_to_go()
		return false
	if film != null and film.stage != null:
		_captions(dt)
	return false

func _ready_to_go() -> void:
	for s: String in ["Jobs", "Party", "Player"]:
		main.get_node(s).process_mode = Node.PROCESS_MODE_DISABLED
	for l: Node in root.find_children("*", "CanvasLayer", true, false):
		if l.layer != 5:   # (5: the picture filter)
			l.visible = false
	main.add_child(cam)
	layer.layer = 100
	root.add_child(layer)
	big = _label(Vector2(0, 168), 30, GOLD)
	small = _label(Vector2(0, 206), 8, Color.WHITE)
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(fade)
	for i in 20:
		await process_frame
	if test:
		await _test()
		quit()
		return
	await _play(names[0])
	quit()

func _start(who: String) -> void:
	film = load("res://scripts/acts/films/%s.gd" % who).new()
	root.add_child(film)
	film.play(main, cam, func(b: String, s: String) -> void:
		big.text = b
		small.text = s
		_big_t = 0.0, func(a: float, secs: float) -> void:
		_fade_to = a
		_fade_v = 1e9 if secs <= 0.0 else 1.0 / secs)

func _captions(dt: float) -> void:
	_big_t += dt
	big.pivot_offset = big.size * 0.5
	big.scale = Vector2.ONE * (1.0 + 0.8 * pow(maxf(1.0 - _big_t / 0.18, 0.0), 2.0))
	fade.color.a = move_toward(fade.color.a, _fade_to, _fade_v * dt)

func _play(who: String) -> void:
	_start(who)
	var over := [false]
	film.finished.connect(func() -> void: over[0] = true)
	var dir := OS.get_environment("TMPDIR").path_join("acts/films/" + who)
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var want := sheet.duplicate()
	var shown: Image = null
	while not over[0]:
		await process_frame
		if not sheet.is_empty() and film.get("SEAMLESS") == true and want.is_empty():
			continue
		if not sheet.is_empty():
			if want.is_empty():
				break
			if film.t < float(want[0]):
				continue
			want.pop_front()
		RenderingServer.force_draw(false)
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		if sheet.is_empty():
			img.save_jpg("%s/f_%04d.jpg" % [dir, n], 0.97)
			if still >= 0.0 and shown == null and film.t >= still:
				shown = img
		else:
			frames.append(img)
		n += 1
	print("FILM %s: %.2f s, %d frames" % [who, film.t, n])
	if not sheet.is_empty():
		if film.get("SEAMLESS") == true:
			await _hand_over()
		var cols := 4
		var s := Image.create(320 * cols, 240 * int(ceil(frames.size() / float(cols))), false, Image.FORMAT_RGB8)
		for i in frames.size():
			s.blit_rect(frames[i], Rect2i(0, 0, 320, 240), Vector2i(320 * (i % cols), 240 * (i / cols)))
		s.save_png(out)
		return
	var to := ProjectSettings.globalize_path("res://previews/acts/" + who)
	if shown != null:
		shown.resize(640, 480, Image.INTERPOLATE_NEAREST)
		shown.save_png(to + ".png")
	var code := OS.execute("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-y", "-framerate", "30", "-i", dir + "/f_%04d.jpg", "-vf", "scale=640:480:flags=neighbor",
		"-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", to + ".mp4"])
	print("ffmpeg %d" % code)

# The film's last picture beside the player's first one.
func _hand_over() -> void:
	RenderingServer.force_draw(false)
	frames.append(root.get_texture().get_image())
	var player := main.get_node("Player")
	player.global_transform = film.start_at()
	var room: Node = film._show.get("node")
	var gear: Array = film._hidden.filter(func(n: Node) -> bool: return room != null and n is Node3D and (n in room._spots.map(func(s: Dictionary) -> Node: return s.pivot) or str(n.get_meta("type", "")).begins_with("dj_") or str(n.get_meta("type", "")) in ["led_wall", "truss_gate", "dance_floor", "pc_monitor"]))
	film.clean_up()
	if room != null:   # (the act keeps the DJs' things away at first, too)
		room._party = 0.0
		main.get_node("Crowd")._party[room.ROOM_KEY] = false
		for n: Node3D in gear:
			n.visible = false
	player.show_arms(true)
	player.cam.current = true
	await process_frame
	RenderingServer.force_draw(false)
	frames.append(root.get_texture().get_image())
	var d := 0
	var worst := 0.0
	for y in 240:
		for x in 320:
			var a: Color = (frames[-1] as Image).get_pixel(x, y)
			var b: Color = (frames[-2] as Image).get_pixel(x, y)
			var e := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
			worst = maxf(worst, e)
			d += int(e > 0.1)
	print("HANDOVER: %.1f %% of the pixels differ visibly, at most by %.2f" % [d / 768.0, worst])
	for i in [-1, -2]:
		(frames[i] as Image).convert(Image.FORMAT_RGB8)

func _label(at: Vector2, size: int, col: Color) -> Label:   # loader.gd _caption
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var l := Label.new()
	l.position = at
	l.size = Vector2(320, size + 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if size > 20:
		l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.12, 0.04, 0.0))
	l.add_theme_constant_override("outline_size", 6 if size > 20 else 3)
	layer.add_child(l)
	return l

# ---------- the test ----------

func _snap() -> Dictionary:
	var d := {}
	_note(main, d)
	d["#root"] = root.get_child_count()
	return d

func _note(x: Node, d: Dictionary) -> void:
	var key := str(main.get_path_to(x))
	var v: Variant = x.get("visible")
	var place := ""
	# (interior/party_room.gd: haze and show lamps drift all the time, there only `visible` counts)
	# (nor do the player's arms, a SEAMLESS film leaves the fingers as it showed them, and the doors shut)
	if x is Node3D and not main.get_node("Player").arms.is_ancestor_of(x) and not x.get_parent().is_in_group("house_doors") and not x.is_in_group("characters") and x != cam and not x.get_parent().get("_haze") is Array:
		place = str((x as Node3D).transform.origin.snapped(Vector3.ONE * 0.02), (x as Node3D).rotation.snapped(Vector3.ONE * 0.01))
	d[key] = [v, x.process_mode, x.is_physics_processing(), x.is_processing(), place]
	for c: Node in x.get_children():
		_note(c, d)

# SEAMLESS: is the last picture the player's, and has the player room there?
func _handover_ok() -> String:
	var player: CharacterBody3D = main.get_node("Player")
	var was := player.global_transform
	player.global_transform = film.start_at()
	var eye: Transform3D = player.global_transform * Transform3D(Basis(), player.EYE)
	var out := "\n  camera off by %.4f m, %.3f degrees, fov %.2f" % [eye.origin.distance_to(cam.global_position), rad_to_deg(eye.basis.get_rotation_quaternion().angle_to(cam.global_basis.get_rotation_quaternion())), absf(cam.fov - player.FOV_BASE)]
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = player.col.shape
	q.transform = player.global_transform * player.col.transform.translated(Vector3(0, 0.03, 0))
	q.exclude = [player.get_rid()]
	q.collision_mask = player.collision_mask
	var space := player.get_world_3d().direct_space_state
	out += ", in the way: %s" % str(space.intersect_shape(q).map(func(h: Dictionary) -> String: return str(h.collider.name)))
	var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + Vector3.DOWN * 2.0))
	out += ", floor %.3f m under the eyes" % (eye.origin.y - (down.position as Vector3).y if not down.is_empty() else -1.0)
	for who: String in film._doubles:
		var c: Node3D = film._real(who)
		out += ", %s %.1f m" % [who, c.global_position.distance_to(player.global_position)]
	player.global_transform = was
	return out + "\n"

func _test() -> void:
	var Daylight: GDScript = load("res://scripts/acts/daylight.gd")
	main.get_node("Crowd").process_mode = Node.PROCESS_MODE_DISABLED
	cam.position = Vector3(1.2, 1.7, 10.875)
	cam.current = true
	Daylight.apply(main, "night")
	for i in 60:
		await physics_frame
		await process_frame
	var a := _snap()   # what moves by itself (haze, lamps) does not count
	for i in 60:
		await physics_frame
		await process_frame
	var b := _snap()
	var alive := a.keys().filter(func(k: String) -> bool: return a[k] != b.get(k))
	print("moving by themselves: ", alive.size(), " ", alive.slice(0, 40))
	for who: String in names:
		for cut: float in [INF, 0.5]:
			for i in 30:
				await physics_frame
				await process_frame
			var was := _snap()
			var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
			_start(who)
			var over := [0]
			film.finished.connect(func() -> void: over[0] += 1)
			while over[0] == 0:
				await process_frame
				if film.t > film.length * cut:
					film.skip()
			var secs: float = film.t
			var handed := _handover_ok() if film.get("SEAMLESS") == true else ""
			film.skip()   # once more must do nothing
			film.clean_up()
			film.clean_up()
			film.queue_free()
			film = null
			cam.position = Vector3(1.2, 1.7, 10.875)   # (the attic's lamps follow the camera)
			Daylight.apply(main, "night")   # (the caller's part)
			for i in 30:
				await physics_frame
				await process_frame
			var now := _snap()
			var bad: Array = []
			for k: String in was:
				if k in alive:
					continue
				if not now.has(k):
					bad.append("gone " + k)
				elif now[k] != was[k]:
					bad.append("%s %s -> %s" % [k, was[k], now[k]])
			for k: String in now:
				if not was.has(k):
					bad.append("new " + k)
			print("TEST %s %s: %.1f s, finished %d, nodes %d -> %d, orphans %d -> %d, differences %d %s%s" % [who, "skipped" if cut < 1.0 else "whole", secs, over[0], was.size(), now.size(),
				orphans, Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), bad.size(), bad.slice(0, 12), handed])
