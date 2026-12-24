# Shared screenshot tool for agents (cost rule: native 320x240 images, ~100 tokens each).
# usage: tasks/quiet/godot.sh --path . --fixed-fps 30 -s res://scripts/tools/shot.gd -- <out_prefix> "x,y,z,yaw,pitch" ... [--scene=res://scenes/x.tscn] [--wait=12]
# Saves <out_prefix>_<i>.png per camera. Player is parked out of view. Not headless (needs rendering).
extends SceneTree

var cams := []
var prefix := ""
var wait := 12
var cam: Camera3D
var frame := 0
var idx := 0

func _init() -> void:
	var scene := "res://scenes/main.tscn"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--scene="):
			scene = a.trim_prefix("--scene=")
		elif a.begins_with("--wait="):
			wait = int(a.trim_prefix("--wait="))
		elif prefix == "":
			prefix = a
		else:
			cams.append(Array(a.split(",")).map(func(s: String) -> float: return float(s)))
	_scene = scene

var _scene := ""

func _start() -> void:   # first frame: autoloads (Settings) exist by now, so player.gd compiles
	var sc: Node = load(_scene).instantiate()
	root.add_child(sc)
	var pl := sc.get_node_or_null("Player")
	if pl:
		pl.process_mode = Node.PROCESS_MODE_DISABLED
		pl.position = Vector3(0, -50, 0)
	cam = Camera3D.new()
	cam.fov = 75
	root.add_child(cam)

func _process(_dt: float) -> bool:
	if cam == null:
		_start()
	frame += 1
	if idx >= cams.size():
		return true
	var c: Array = cams[idx]
	cam.position = Vector3(c[0], c[1], c[2])
	cam.rotation_degrees = Vector3(c[4], c[3], 0)
	cam.current = true
	if frame % wait == 0:
		root.get_texture().get_image().save_png("%s_%d.png" % [prefix, idx])
		idx += 1
	return false
