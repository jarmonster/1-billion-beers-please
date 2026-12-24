# Animation previews: loads the real house, stages one clip (clips/<name>.gd) and writes previews/<name>.mp4 + .png.
# usage: tasks/quiet/godot.sh 100 --path . --fixed-fps 30 -s res://scripts/tools/clip.gd -- <name>
# Frames go to $TMPDIR/coop/clips/<name>/. Not headless.
extends SceneTree

var _name := ""
var _scene: Node
var _clip: Node

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			_name = a

func _process(_dt: float) -> bool:
	if _scene == null:   # first frame: the autoloads exist by now
		_scene = load("res://scenes/main.tscn").instantiate()
		root.add_child(_scene)
		current_scene = _scene
	elif _clip == null:
		var crowd := _scene.get_node("Crowd")
		if crowd.built:
			_clip = load("res://scripts/tools/clips/%s.gd" % _name).new()
			_clip.clip_name = _name
			root.add_child(_clip)
			_clip.run(_scene)
	return false
