# Local co-op's quick lobby (child of main, group "quick", in every copy): the empty house to try things out. Settings.quick and
# Settings.practice are on. No missions by themselves, nothing ends. The host's copy runs the rules (Net.client() = only shows).
#   the list on player 1's phone (FLATTASTIC): quick_list.gd
#   the real night: the shot table (door_shift_job.gd) -> ask(): player 1 picks the level, then (not PRO) three acts or just the party -> Net.leave_quick()
extends Node

const List = preload("res://scripts/local/quick_list.gd")
const ROWS := ["Baby", "Normal", "Pro", "Stay here"]
const ACTS := ["Three acts", "Just the party"]
const W := 150.0
const ROW := 16.0
const HEAD := 18.0
const TEAL := Color(0.10, 0.36, 0.40)

var list: Node
var open := false        # the question is up (pane.gd: the phone has its list page)
var _sel := 1
var _level := -1         # >= 0: the level is picked, now the second question
var _panel := Control.new()

func _ready() -> void:
	add_to_group("quick")
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Net.client():
		return
	list = List.new()
	list.name = "List"
	list.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(list)
	var layer := CanvasLayer.new()
	layer.layer = 23
	add_child(layer)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.draw.connect(_draw_question)
	layer.add_child(_panel)
	if OS.get_cmdline_user_args().has("--openquick"):   # tests: the question comes by itself
		get_tree().create_timer(6.0).timeout.connect(ask)

func ask() -> void:
	open = true
	_sel = 1
	_level = -1
	_show()

func _show() -> void:
	_panel.visible = open
	_panel.queue_redraw()

func _input(e: InputEvent) -> void:
	if not open or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	if not e.is_pressed():
		return
	if e is InputEventMouseButton:
		return
	var rows: Array = ROWS if _level < 0 else ACTS
	match (e as InputEventKey).keycode:
		KEY_UP:
			_sel = posmod(_sel - 1, rows.size())
		KEY_DOWN:
			_sel = posmod(_sel + 1, rows.size())
		KEY_ESCAPE:
			if _level < 0:
				open = false
			else:   # back to the level
				_sel = _level
				_level = -1
		KEY_ENTER, KEY_KP_ENTER:
			if _level >= 0:
				open = false
				Net.leave_quick.call_deferred(_level, _sel == 0)
			elif _sel < 2:
				_level = _sel
				_sel = 0 if OS.get_cmdline_user_args().has("--acts=1") else 1   # what the shell had
			else:
				open = false
				if _sel == 2:
					Net.leave_quick.call_deferred(_sel)
	_show()

func _draw_question() -> void:
	var f := ThemeDB.fallback_font
	var rows: Array = ROWS if _level < 0 else ACTS
	var h := HEAD + rows.size() * ROW
	var o := Vector2(160 - W * 0.5, 120 - h * 0.5)
	_panel.draw_rect(Rect2(o, Vector2(W, h)).grow(3), Color(0.08, 0.08, 0.1))
	_panel.draw_rect(Rect2(o, Vector2(W, h)), Color.WHITE)
	_panel.draw_rect(Rect2(o, Vector2(W, HEAD)), TEAL)
	_panel.draw_string(f, o + Vector2(0, 13), "Start the night?", HORIZONTAL_ALIGNMENT_CENTER, W, 10, Color.WHITE)
	for i in rows.size():
		var y := o.y + HEAD + i * ROW
		if i == _sel:
			_panel.draw_rect(Rect2(o.x, y, W, ROW), Color(0.78, 0.90, 0.88))
		_panel.draw_string(f, Vector2(o.x, y + 12), rows[i], HORIZONTAL_ALIGNMENT_CENTER, W, 10, Color(0.07, 0.08, 0.09))
