# Trailer clip: the real police arrest cinematic (scripts/party/police.gd _arrest) recorded from the running game.
# Shot A: hallway, officers[0].cuff(me) + me.set_cuffed(true), letterbox bars. Shot B: driveway march, _duck into the patrol car,
# door slam, car pulls away. Every frame of the cinematic is saved (native 320x240) with the camera's fov and a phase tag;
# a separate step (tasks in /tmp, see the board) cuts and encodes them.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 400 --path . --fixed-fps 90 -s res://scripts/tools/trailer/clip_police.gd -- --raid=1 --answer=wrong [--out=/tmp/tr_police]
# (90 fps game time per frame: encoding every 3rd frame gives real time, every frame gives 3x slow-motion-free speed-up)
extends SceneTree

var out := "/tmp/tr_police"
var main: Node
var police: Node
var n := 0
var waited := 0.0
var seen := false
var log: FileAccess
var cam: Camera3D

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
	var crowd: Node = main.get_node("Crowd")
	if not crowd.built:
		return false
	if police == null:
		police = main.get_node("Party").get_node_or_null("police")
		return false
	waited += dt
	var cine: bool = police.get("_cine")
	var offs: Array = police.get("officers")
	if cine:
		seen = true
	if seen and not cine and offs.is_empty():
		log.close()
		print("POLICE: %d frames" % n)
		return true
	if waited > 330.0:
		log.close()
		print("POLICE: timeout, %d frames" % n)
		return true
	if not (seen and (cine or not offs.is_empty())):
		return false
	for l: CanvasLayer in police.find_children("*", "CanvasLayer", true, false):
		var s: Node = l.get_node_or_null("Skip")
		if s != null:
			(s as CanvasItem).visible = false
	if cam == null or not is_instance_valid(cam):
		for c: Node in police.get_children():
			if c is Camera3D:
				cam = c
	RenderingServer.force_draw(false)
	var img: Image = root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	if img.get_size() != Vector2i(320, 240):
		img.resize(320, 240, Image.INTERPOLATE_NEAREST)
	img.save_png("%s/f_%05d.png" % [out, n])
	log.store_line("%d %.0f %s" % [n, cam.fov if cam != null else -1.0, "cine" if cine else "away"])
	n += 1
	return false
