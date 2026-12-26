# Base of a preview clip (see ../clip.gd). A clip overrides stage() (set the set, may await) and act() (the recorded part,
# ends when the clip ends) and optionally tick(dt) (every frame, also while staging).
# first_person = true: the real player.gd view with its arms (root viewport) beside an outside camera (SubViewport on the
# same world), where the player is a Character dressed by friend.gd wear() / fed by player.acted. Else one outside view.
extends Node

const FPS := 30
const FP_ONLY := 1 << 8      # visual layers: what only the first-person camera sees ...
const OUT_ONLY := 1 << 9     # ... and only the outside one
const ONCE := {"sip": "drink", "puff": "smoke_puff", "shot": "shot", "knock": "knock", "cup": "drink_cup"}

var clip_name := ""
var first_person := true
var scene: Node
var player: CharacterBody3D
var Character: GDScript
var Templates: GDScript
var Friend: GDScript
var Catalog: GDScript
var body: CharacterBody3D    # the player's body as the others see it
var body_root := Node3D.new()   # its puffs of smoke land in here, too
var out_cam := Camera3D.new()
var out_vp: SubViewport
var rng := RandomNumberGenerator.new()
var rec := false
var hud_layers: Array = []   # these stay on the picture (show_meters)
var _n := 0
var _frames: Array[Image] = []
var _was := Vector3.INF
var _last_dt := 1.0 / FPS

func run(s: Node) -> void:
	scene = s
	process_priority = 1000
	rng.seed = 7
	seed(7)
	Character = load("res://scripts/character/character.gd")
	Templates = load("res://scripts/character/templates.gd")
	Friend = load("res://scripts/net/friend.gd")
	Catalog = load("res://scripts/props/catalog.gd")
	player = scene.get_node("Player")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var crowd := scene.get_node("Crowd")
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		c.global_position.y -= 80.0   # an empty house: only who the clip brings
		c.set_process(false)
		c.set_physics_process(false)
	crowd.remove_from_group("crowd")
	crowd.visible = false
	crowd.process_mode = Node.PROCESS_MODE_DISABLED
	for n: String in ["Jobs", "Party"]:
		scene.get_node(n).process_mode = Node.PROCESS_MODE_DISABLED
	scene.add_child(body_root)
	if first_person:
		out_vp = SubViewport.new()
		out_vp.size = Vector2i(320, 240)
		out_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(out_vp)
		out_vp.world_3d = get_viewport().world_3d
		out_vp.add_child(out_cam)
		out_cam.cull_mask &= ~FP_ONLY
		player.cam.cull_mask &= ~OUT_ONLY
		body = make_body(my_look())
		player.acted.connect(func(kind: String) -> void:
			if ONCE.has(kind):
				body.net_act(ONCE[kind], []))
	else:
		player.global_position = Vector3(0, -60, 0)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.visible = false
		add_child(out_cam)
		out_cam.current = true
	out_cam.fov = 50.0
	await stage()
	await wait(1.5)
	rec = true
	await act()
	rec = false
	_write()
	get_tree().quit()

func my_look() -> Dictionary:   # the player from outside
	return Templates.avatar()

func stage() -> void:
	pass

func act() -> void:
	await wait(5.0)

func tick(_dt: float) -> void:
	pass

# ---------- helpers ----------

# The party meters with their notes, and the aura's pops, on both pictures.
func show_meters() -> void:
	var hud := scene.get_node("Jobs/hud")
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	var party := scene.get_node("Party")
	hud_layers = [hud._front, party.get_node("aura_pop")._layer]

# A key of the player's, really down (holding on needs it). Without a captured mouse a pane's own flag stands in.
func key(code: int, on: bool) -> void:
	var was: bool = Settings.pane
	Settings.pane = true
	Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = on
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	Settings.pane = was

func wait(secs: float) -> void:
	for i in maxi(int(round(secs * FPS)), 1):
		await get_tree().process_frame

func y(level: int) -> float:
	return 3.0 * level

# The camera of the outside picture.
func look(from: Vector3, at: Vector3, fov := 50.0) -> void:
	out_cam.fov = fov
	out_cam.global_position = from
	out_cam.look_at(at)

# The player at a spot, looking along yaw (0 = -z), pitch up, degrees.
func place(at: Vector3, yaw: float, pitch := 0.0) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.pinned = true
	player.rotation.y = deg_to_rad(yaw)
	player.cam.rotation.x = deg_to_rad(pitch)
	player._calm_view()
	if body != null:
		body.global_position = at
		body.rotation.y = player.rotation.y + PI
		_was = at

# A Character as friend.gd makes a player's body.
func make_body(look_: Dictionary) -> CharacterBody3D:
	var c: CharacterBody3D = Character.new()
	c.setup(look_.duplicate(true))
	c.puppet = true
	c.collision_layer = 0
	c.collision_mask = 0
	body_root.add_child(c)
	return c

# A guest standing there, the face along yaw (0 = +z), degrees.
func guest(at: Vector3, yaw := 0.0, seed_ := -1) -> CharacterBody3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_ if seed_ >= 0 else rng.randi()
	var c: CharacterBody3D = Character.new()
	c.setup(Templates.random_guest(r))
	scene.add_child(c)
	c.global_position = at + Vector3(0, 0.02, 0)
	c.rotation.y = deg_to_rad(yaw)
	return c

func face_yaw(from: Vector3, to: Vector3) -> float:   # for guest(): degrees
	return rad_to_deg(atan2(to.x - from.x, to.z - from.z))

func yaw_to(from: Vector3, to: Vector3) -> float:    # for place(): degrees
	return rad_to_deg(atan2(from.x - to.x, from.z - to.z))

# ---------- every frame ----------

func _layers(n: Node, bit: int) -> void:
	if n is VisualInstance3D and not n is Light3D:
		(n as VisualInstance3D).layers = bit
	for c: Node in n.get_children():
		_layers(c, bit)

func _process(dt: float) -> void:
	_last_dt = dt
	if player == null:
		return
	tick(dt)
	if first_person and body != null:
		var at := player.global_position
		var vel := (at - _was) / dt if _was != Vector3.INF else Vector3.ZERO
		_was = at
		body.net_to(at, player.rotation.y + PI, vel)
		Friend.wear(body, Friend.describe(player))
		_layers(player, FP_ONLY)
		for c: Node in scene.get_children():
			if c is CPUParticles3D:   # the player's own puff; the body blows its own
				(c as CPUParticles3D).layers = FP_ONLY
		_layers(body_root, OUT_ONLY)
		for c: Node in body_root.find_children("*", "StaticBody3D", true, false):   # friend.gd wear(): a carried crate is still solid
			(c as StaticBody3D).collision_layer = 0
	for c: CanvasLayer in _canvas_layers(get_tree().root):
		c.visible = c in hud_layers
	if rec:
		_n += 1
		if _n % 2 == 0:
			_grab()

func _canvas_layers(n: Node, out: Array = []) -> Array:
	if n is CanvasLayer and not (n.get_parent() != null and n.get_parent().is_in_group("thought_bubbles")):
		out.append(n)
	for c: Node in n.get_children():
		_canvas_layers(c, out)
	return out

func _grab() -> void:
	RenderingServer.force_draw(false)
	var main := get_viewport().get_texture().get_image()
	main.convert(Image.FORMAT_RGB8)
	if not first_person:
		_frames.append(main)
		return
	var out: Image
	if hud_layers.is_empty():
		out = out_vp.get_texture().get_image()
	else:   # the same meters over the outside picture, then back
		for c: CanvasLayer in hud_layers:
			c.custom_viewport = out_vp
		RenderingServer.force_draw(false)
		out = out_vp.get_texture().get_image()
		for c: CanvasLayer in hud_layers:
			c.custom_viewport = get_tree().root
	out.convert(Image.FORMAT_RGB8)
	var both := Image.create(642, 240, false, Image.FORMAT_RGB8)
	both.blit_rect(out, Rect2i(0, 0, 320, 240), Vector2i(0, 0))
	both.blit_rect(main, Rect2i(0, 0, 320, 240), Vector2i(322, 0))
	_frames.append(both)

func _write() -> void:
	var dir := OS.get_environment("TMPDIR").path_join("coop/clips").path_join(clip_name)
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for i in _frames.size():
		_frames[i].save_png("%s/f_%04d.png" % [dir, i])
	var rows := 2 if first_person else 1
	var sheet := Image.create(320 * 6, 240 * rows, false, Image.FORMAT_RGB8)
	for k in 6:
		var f := _frames[int((k + 0.5) * _frames.size() / 6.0)]
		sheet.blit_rect(f, Rect2i(0, 0, 320, 240), Vector2i(320 * k, 0))
		if first_person:
			sheet.blit_rect(f, Rect2i(322, 0, 320, 240), Vector2i(320 * k, 240))
	var out := ProjectSettings.globalize_path("res://previews")
	sheet.save_png(out.path_join(clip_name + ".png"))
	var code := OS.execute("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-y", "-framerate", "15", "-i", dir + "/f_%04d.png",
		"-vf", "scale=iw*3:ih*3:flags=neighbor", "-c:v", "libx264", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
		out.path_join(clip_name + ".mp4")])
	print("CLIP %s: %d frames, ffmpeg %d" % [clip_name, _frames.size(), code])
