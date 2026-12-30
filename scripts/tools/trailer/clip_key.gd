# Trailer shot 1D: the KITCHEN KEY item-get at the hall fridge, real scripts/jobs/item_get.gd, 30 fps, 1280x960.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 120 --path . --fixed-fps 30 -s res://scripts/tools/trailer/clip_key.gd
# Writes previews/trailer/clips/key_grab.mp4 + key_grab_sheet.png. Frames: $TMPDIR/trailer/key_grab/.
extends SceneTree

const NAME := "key_grab"
const FRAMES := 120          # 4.0 s
const PRE := 12              # 0.4 s of first person before the item-get
const AT := Vector3(12.78, 0.02, 7.65)

var main: Node
var _busy := false

func _process(_dt: float) -> bool:
	if main == null:
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		current_scene = main
		return false
	if not _busy:
		if not main.get_node("Crowd").built:
			return false
		_busy = true
		_run()
	return false

func _run() -> void:
	var crowd := main.get_node("Crowd")
	for c: Node3D in get_nodes_in_group("characters"):
		c.global_position.y -= 80.0   # an empty house
		c.set_process(false)
		c.set_physics_process(false)
	crowd.remove_from_group("crowd")
	crowd.visible = false
	crowd.process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("Jobs").process_mode = Node.PROCESS_MODE_DISABLED
	for l: Node in root.find_children("*", "CanvasLayer", true, false):
		if l.layer != 5:
			l.visible = false
	var player: CharacterBody3D = main.get_node("Player")
	player.global_position = AT
	player.velocity = Vector3.ZERO
	player.pinned = true
	player.rotation.y = 0.0   # -z: the fridge
	player.cam.rotation.x = deg_to_rad(9.0)
	player._calm_view()
	for i in 40:
		await process_frame
	var key: Node3D = null
	for n: Node3D in get_nodes_in_group("catalog"):
		if str(n.get_meta("type", "")) == "kitchen_key":
			key = n
	if key == null:
		print("NO KEY")
		quit(1)
		return
	var dir := OS.get_environment("TMPDIR").path_join("trailer/" + NAME)
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	var frames: Array[Image] = []
	for i in FRAMES:
		if i == PRE:
			var ig: GDScript = load("res://scripts/jobs/item_get.gd")
			var dead: Variant = ig.get("_double")   # waits under a disabled node: make a fresh avatar under the item-get itself
			if dead != null and is_instance_valid(dead):
				dead.free()
			ig.set("_double", null)
			ig.show(self, key, "KITCHEN KEY", ["It smells like garlic and responsibility."])
		await process_frame
		RenderingServer.force_draw(false)
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.save_png("%s/f_%04d.png" % [dir, i])
		frames.append(img)
	var out := ProjectSettings.globalize_path("res://previews/trailer/clips")
	var sheet := Image.create(640 * 3, 480 * 2, false, Image.FORMAT_RGB8)
	for k in 6:
		var f: Image = frames[int((k + 0.5) * FRAMES / 6.0)].duplicate()
		f.resize(640, 480, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(f, Rect2i(0, 0, 640, 480), Vector2i(640 * (k % 3), 480 * (k / 3)))
	sheet.save_png(out.path_join(NAME + "_sheet.png"))
	var code := OS.execute("/opt/homebrew/bin/ffmpeg", ["-v", "error", "-y", "-framerate", "30", "-i", dir + "/f_%04d.png", "-vf", "scale=1280:960:flags=neighbor",
		"-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out.path_join(NAME + ".mp4")])
	print("CLIP %s: %d frames, ffmpeg %d, size %s" % [NAME, frames.size(), code, frames[0].get_size()])
	quit()
