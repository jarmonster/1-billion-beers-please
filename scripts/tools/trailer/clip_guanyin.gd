# Trailer shot 3C: the GUANYIN item-get in the attic DJ room, real scripts/jobs/item_get.gd, 30 fps, 1280x960.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 120 --path . --fixed-fps 30 -s res://scripts/tools/trailer/clip_guanyin.gd
# Writes previews/trailer/clips/guanyin_receive.mp4 + guanyin_receive_sheet.png. Frames: $TMPDIR/trailer/guanyin_receive/.
extends SceneTree

const NAME := "guanyin_receive"
const FRAMES := 120          # 4.0 s
const PRE := 12              # 0.4 s of first person before the item-get
const AT := Vector3(10.0, 6.02, 7.6)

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
		c.global_position.y -= 80.0   # an empty house, then only our dancers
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
	player.rotation.y = PI   # +z: the LED wall
	player.cam.rotation.x = deg_to_rad(4.0)
	player._calm_view()
	for i in 40:
		await process_frame
	var Character: GDScript = load("res://scripts/character/character.gd")
	var Templates: GDScript = load("res://scripts/character/templates.gd")
	var Catalog: GDScript = load("res://scripts/props/catalog.gd")
	var spots: Array = [Vector3(8.7, 6.02, 11.6), Vector3(9.6, 6.02, 12.6), Vector3(10.6, 6.02, 11.9), Vector3(11.4, 6.02, 12.9), Vector3(10.0, 6.02, 10.9), Vector3(8.9, 6.02, 13.1)]
	for i in spots.size():
		var r := RandomNumberGenerator.new()
		r.seed = 11 + i * 5
		var c: CharacterBody3D = Character.new()
		c.setup(Templates.random_guest(r))
		main.add_child(c)
		c.global_position = spots[i]
		c.rotation.y = deg_to_rad(180.0 + (i - 3) * 12.0)
		c.set_dance(4 + i % 2)
	for i in 20:
		await process_frame
	var key: Node3D = Catalog.make("statue_guanyin_5")
	main.add_child(key)
	key.global_position = Vector3(0, -50, 0)   # parked out of sight: item_get copies its meshes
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
			ig.show(self, key, "GUANYIN WITH 100 HANDS", ["30 guests served in one night"])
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
