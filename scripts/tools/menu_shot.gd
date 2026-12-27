# Pictures of the menu: title, main menu, statues page (three won, only in this run). Writes <out>_title/_menu/_statues.png.
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 40 --path . --fixed-fps 30 -s res://scripts/tools/menu_shot.gd -- <out>
extends SceneTree

var _t := 0
var _out := "previews/acts/menu"
var _s: Node

func _init() -> void:
	for a: String in OS.get_cmdline_user_args():
		_out = a

func _shot(name_: String) -> void:
	root.get_texture().get_image().save_png("%s_%s.png" % [_out, name_])

func _process(_dt: float) -> bool:
	_t += 1
	var m := current_scene
	match _t:
		1:
			root.get_node("Settings").statues = {"guanyin": "2026-12-26", "blacklung": "2026-12-26", "diplomat": "2026-12-27"}
			change_scene_to_file("res://scenes/menu.tscn")
		60: m.skip_boot = true; m.fade.color.a = 0.0; m._show("title")
		130: _shot("title"); m._show("menu")
		180: _shot("menu"); m._open_statues()
		250:
			_shot("statues")
			m.ui.get_child(-1)._spots[1].grab_focus()
		290: _shot("statues2"); m.ui.get_child(-1).closed.emit()
		330:
			print("menu_shot: back on page ", m.page)
			return true
	return false
