# README pictures: stages moments in the real game and saves native 320x240 PNGs (make_pictures.sh scales them).
# usage: tasks/quiet/godot.sh 200 --path . --fixed-fps 30 -s res://scripts/tools/readme/capture.gd -- <out_dir> <step> ... --difficulty=1 --no-events
# step = a function below without the "s_". Not headless.
extends SceneTree

var _node: Node

func _process(_dt: float) -> bool:
	if _node == null:   # first frame: autoloads exist by now
		_node = load("res://scripts/tools/readme/stage.gd").new()
		root.add_child(_node)
	return false
