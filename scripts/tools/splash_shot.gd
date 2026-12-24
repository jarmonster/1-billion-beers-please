# Preview of one splash screen variant over a real picture of the game (scripts/party/splash/).
# usage: tasks/quiet/godot.sh 90 --path . --fixed-fps 30 -s res://scripts/tools/splash_shot.gd -- busted_1 <out_dir> <shot.png> [seconds] [every]
# Saves <out_dir>/f_000.png ... (every `every`th frame at 30 fps) and prints the slowest frames and the cues.
extends SceneTree

var args := PackedStringArray()
var splash: Control
var frame := 0
var saved := 0
var last := 0
var worst_build := 0
var worst_run := 0

func _init() -> void:
	args = OS.get_cmdline_user_args()

func _start() -> void:   # first frame: autoloads exist by now
	var pic: Texture2D = null
	if args.size() > 2 and FileAccess.file_exists(args[2]):
		pic = ImageTexture.create_from_image(Image.load_from_file(args[2]))
	splash = load("res://scripts/party/splash/%s.gd" % args[0]).new()
	root.add_child(splash)
	splash.connect("cue", func(n: String) -> void: print("cue %.2f %s" % [splash.get("t"), n]))
	splash.call("play", pic)

func _process(_dt: float) -> bool:
	var now := Time.get_ticks_usec()
	if splash == null:
		_start()
		last = Time.get_ticks_usec()
		print("first frame of play(): %d ms" % ((last - now) / 1000))
		return false
	if not splash.visible:
		worst_build = maxi(worst_build, now - last)
		last = Time.get_ticks_usec()
		return false
	var secs := float(args[3]) if args.size() > 3 else 4.0
	var every := int(args[4]) if args.size() > 4 else 2
	if frame > 1:
		worst_run = maxi(worst_run, now - last)
	if args.size() > 1 and args[1] != "-" and frame % every == 0:
		root.get_texture().get_image().save_png("%s/f_%03d.png" % [args[1], saved])
		saved += 1
	frame += 1
	last = Time.get_ticks_usec()
	if frame >= int(secs * 30.0):
		print("slowest frame: building %d ms, running %d ms; HOLD %.1f" % [worst_build / 1000, worst_run / 1000, splash.get_script().get_script_constant_map().get("HOLD", -1.0)])
		return true
	return false
