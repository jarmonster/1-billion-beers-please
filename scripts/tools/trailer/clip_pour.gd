# Trailer shot: hero "Long Drink Pouring" (pour.gd + pour/fizz.gd) over the live 1st-floor balcony pallet bar with lively guests behind it.
# Every frame at 30 fps -> previews/trailer/clips/pour_perfect.mp4 (1280x960, nearest neighbour) + pour_perfect_sheet.png.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 150 --path . --fixed-fps 30 -s res://scripts/tools/clip.gd -- ../trailer/clip_pour   (clip.gd loads clips/<name>.gd at run time, when the autoloads exist)
extends "res://scripts/tools/clips/base.gd"

const NAME := "pour_perfect"
const BAND := 0.72
const AMBER := Color(1.0, 0.52, 0.08)
const ME := Vector3(15.0, 3.0, 4.78)
const BAR := Vector3(15.3, 3.0, 4.2)
const SPOTS := [[14.6, 3.4], [15.25, 3.0], [15.95, 3.4], [16.6, 3.55], [14.55, 2.5], [15.9, 2.35]]

var game: Control
var layer := CanvasLayer.new()
var frames := 0
var guests: Array = []
var held := false
var _release_t := -1.0
var _tt := 0.0

func _init() -> void:
	first_person = false

func stage() -> void:
	var mate: CharacterBody3D = Character.new()
	mate.setup(load("res://scripts/net/looks.gd").look(3))
	scene.add_child(mate)
	mate.global_position = Vector3(16.5, 3.02, 5.0)
	mate.rotation.y = deg_to_rad(180.0)
	mate.pour(3.0)
	for i in SPOTS.size():
		var at := Vector3(SPOTS[i][0], 3.0, SPOTS[i][1])
		var g := guest(at, face_yaw(at, BAR), 100 + i)
		g.set_talking(i % 2 == 0)
		if i % 3 != 2:
			g.set_dance(1 + i % 2)
		guests.append(g)
	look(Vector3(15.15, 4.55, 5.5), Vector3(15.45, 3.95, 3.0), 62.0)
	layer.layer = 50
	scene.add_child(layer)
	hud_layers = [layer]
	await wait(0.5)

func act() -> void:
	await wait(0.4)   # the bar, before the pour
	var Pour: GDScript = load("res://scripts/minigames/pour.gd")
	game = Pour.new()
	layer.add_child(game)
	game.begin({"colour": AMBER})
	game._band = BAND
	game._view._band = BAND
	game._half = 0.035
	await wait(0.1)   # armed: needs a first frame without a key down
	key(KEY_SPACE, true)
	var guard := 0
	while game._fill < BAND - 0.004 and guard < 200:
		await get_tree().process_frame
		guard += 1
	key(KEY_SPACE, false)
	await wait(1.5)
	print("POUR done, game freed: ", not is_instance_valid(game))

func _process(dt: float) -> void:
	_last_dt = dt
	if player == null:
		return
	tick(dt)
	for c: CanvasLayer in _canvas_layers(get_tree().root):
		c.visible = c in hud_layers
	if rec:
		RenderingServer.force_draw(false)
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		_frames.append(img)

func _write() -> void:
	var dir := OS.get_environment("TMPDIR").path_join("trailer").path_join(NAME)
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for i in _frames.size():
		_frames[i].save_png("%s/f_%04d.png" % [dir, i])
	var out := ProjectSettings.globalize_path("res://previews/trailer/clips")
	DirAccess.make_dir_recursive_absolute(out)
	var code := OS.execute("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-y", "-framerate", "30", "-i", dir + "/f_%04d.png",
		"-vf", "scale=1280:960:flags=neighbor", "-r", "30", "-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p",
		"-movflags", "+faststart", out.path_join(NAME + ".mp4")])
	print("CLIP %s: %d frames (%.2f s), %dx%d, ffmpeg %d" % [NAME, _frames.size(), _frames.size() / 30.0, _frames[0].get_width(), _frames[0].get_height(), code])
