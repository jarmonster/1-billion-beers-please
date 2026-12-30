# Trailer shot: real "Toilet Unclogging" (unclog.gd) in the 70s brown-tiled 1st-floor bathroom. Inputs are driven deterministically:
# 1 comedic MISS, 2 HIT, then _hits = 4 and the winning 5th HIT -> the full WIN clip (heave, pop, murky -> clean water, plunger raised).
# Every frame at 30 fps -> previews/trailer/clips/unclog.mp4 (1280x960, nearest neighbour) + unclog_sheet.png.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 150 --path . --fixed-fps 30 -s res://scripts/tools/clip.gd -- ../trailer/clip_unclog
extends "res://scripts/tools/clips/base.gd"

const NAME := "unclog"

var game: Control
var layer := CanvasLayer.new()

func _init() -> void:
	first_person = false

func stage() -> void:
	look(Vector3(15.0, 20.0, 5.0), Vector3(15.0, 20.0, 4.0), 50.0)   # the house is only a backdrop: the game covers the picture
	layer.layer = 50
	scene.add_child(layer)
	hud_layers = [layer]
	var Unclog: GDScript = load("res://scripts/minigames/unclog.gd")
	game = Unclog.new()
	layer.add_child(game)
	game.begin({"key": "1:Bathroom"})
	await wait(0.2)

# Forces the next press to land (or not) on the green arc, then presses.
func _press(hit: bool) -> void:
	game._green = -PI * 0.5 - game._ang + (0.0 if hit else PI)
	game._try()

func act() -> void:
	await wait(0.25)
	_press(false)          # MISS: the cup skids, they pitch over the bowl, stumble back, shake their head
	await wait(1.3)
	_press(true)           # HIT 1
	await wait(0.9)
	_press(true)           # HIT 2
	await wait(0.9)
	game._hits = 4
	_press(true)           # the 5th, winning HIT -> WIN
	await wait(2.5)
	print("UNCLOG done, game freed: ", not is_instance_valid(game))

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
