# Trailer clips: the real ambulance visit (scripts/party/ambulance.gd _visit) recorded from the game, with two cameras:
# exterior driveway (backing in, flashers, doors, stretcher out) and hallway (kneel, lift, blanket, heave, carry off).
# Every frame is saved (native 320x240, game time 1/90 s per frame) with a phase tag in log.txt; a separate step cuts/encodes them.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 400 --path . --fixed-fps 90 -s res://scripts/tools/trailer/clip_ambulance.gd -- [--out=/tmp/tr_amb]
extends SceneTree

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const LIES := Vector3(8.2, 0.0, 7.7)
const EXT_FROM := Vector3(-0.3, 2.2, 19.6)
const EXT_TO := Vector3(-4.0, 1.1, 16.0)

var out := "/tmp/tr_amb"
var main: Node
var amb: Node
var cam := Camera3D.new()
var victim: CharacterBody3D
var spot := {}
var started := false
var elapsed := 0.0
var n := 0
var log: FileAccess
var hall_cam := Vector3.ZERO
var hall_at := Vector3.ZERO
var out_t := 0.0
var _step := 0

func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out)
	for f: String in DirAccess.get_files_at(out):
		DirAccess.remove_absolute(out.path_join(f))
	log = FileAccess.open(out.path_join("log.txt"), FileAccess.WRITE)
	change_scene_to_file("res://scenes/main.tscn")

func _process(dt: float) -> bool:
	if current_scene == null:
		return false
	main = current_scene
	if not main.get_node("Crowd").built:
		return false
	if _step == 0:
		_step = 1
		_setup()
		return false
	elapsed += dt
	for l: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if l.layer != 5:
			l.visible = false
	if _step == 1:
		if elapsed > 3.0 and amb._ready_:   # the guest has lain down, car and medics are built
			_step = 2
			spot = amb._spot(victim)
			_cams()
			amb._visit(victim)
		return false
	var st: String = amb.state
	var rec := false
	var tag := ""
	if amb.on_site and st in ["drive", "get out", "unload"]:
		rec = true
		tag = "ext"
		cam.global_position = EXT_FROM
		cam.look_at(EXT_TO)
		cam.fov = 52.0
	elif st == "lift" or (st == "out" and out_t < 1.5):
		if "--ext-only" in OS.get_cmdline_user_args():
			log.close()
			print("AMB EXT: %d frames" % n)
			return true
		rec = true
		tag = "hall"
		if st == "out":
			out_t += dt
		cam.global_position = hall_cam
		cam.look_at(hall_at)
		cam.fov = 52.0
	elif st == "" and elapsed > 5.0 and amb.visits > 0 and not amb._on:
		log.close()
		print("AMB: %d frames" % n)
		return true
	elif st == "out" and out_t >= 1.5:
		log.close()
		print("AMB: %d frames" % n)
		return true
	if elapsed > 120.0:
		log.close()
		print("AMB: timeout %d frames, state %s" % [n, st])
		return true
	if not rec:
		return false
	RenderingServer.force_draw(false)
	var img: Image = root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_size() != Vector2i(320, 240):
		img.resize(320, 240, Image.INTERPOLATE_NEAREST)
	img.save_png("%s/f_%05d.png" % [out, n])
	log.store_line("%d %.2f %s %s %.2f" % [n, elapsed, tag, st, amb._flat])
	n += 1
	return false

func _cams() -> void:
	var mid: Vector3 = spot.mid
	var side: Vector3 = spot.side
	var d: Vector3 = spot.dir
	var them: Vector3 = mid - side * 0.66
	hall_at = (them + mid) * 0.5 + Vector3(0, 0.35, 0)
	hall_cam = hall_at + d * 2.9 - side * 0.45 + Vector3(0, 1.55, 0)   # inside the hallway looking along the corridor at patient + stretcher
	print("SPOT mid=%s side=%s dir=%s cam=%s" % [mid, side, d, hall_cam])

func _setup() -> void:
	main.get_node("Player").process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("Player").global_position = Vector3(0, -60, 0)
	main.get_node("Jobs").process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("Party").process_mode = Node.PROCESS_MODE_DISABLED
	amb = main.get_node("Party").get_node("ambulance")
	amb.process_mode = Node.PROCESS_MODE_ALWAYS
	for c: Node3D in get_nodes_in_group("characters"):
		c.global_position.y -= 80.0
		c.set_process(false)
		c.set_physics_process(false)
	for f: Node in get_nodes_in_group("furniture"):
		if f.get_meta("type", "") == "beer_pong":
			f.queue_free()
	main.add_child(cam)
	cam.current = true
	var r := RandomNumberGenerator.new()
	r.seed = 41
	victim = Character.new()
	victim.setup(Templates.random_guest(r))
	main.add_child(victim)
	victim.global_position = LIES + Vector3(0, 0.02, 0)
	victim.rotation.y = deg_to_rad(90.0)
	victim.lie_down()
	amb._prepare()
