# F6 debug panel (module of jobs.gd): start / complete any job, play any minigame.
extends Node

const GAMES := ["unclog", "pour", "beer_pong", "rage_cage", "punchout"]
var jobs: Node
var layer: CanvasLayer
var panel: PanelContainer
var _mouse := Input.MOUSE_MODE_CAPTURED

func setup(j: Node) -> void:
	jobs = j
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	panel = PanelContainer.new()
	panel.position = Vector2(4, 4)
	panel.scale = Vector2(0.72, 0.72)   # 12 rows on a 240 px screen
	panel.visible = false
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	panel.add_child(v)
	var grid := GridContainer.new()
	grid.columns = 2
	v.add_child(grid)
	for id: String in jobs.JOBS:
		var h := HBoxContainer.new()
		grid.add_child(h)
		var l := Label.new()
		l.text = "%d %s" % [jobs.JOBS[id][0], jobs.JOBS[id][1]]
		l.custom_minimum_size.x = 82
		l.clip_text = true
		l.add_theme_font_size_override("font_size", 8)
		h.add_child(l)
		h.add_child(_btn("Start", func() -> void: jobs.start(id)))
		h.add_child(_btn("Done", func() -> void: jobs.complete(id, true)))
	var g := HBoxContainer.new()
	v.add_child(g)
	for gid: String in GAMES:
		g.add_child(_btn(gid, func() -> void: _play(gid)))
	var t := HBoxContainer.new()
	v.add_child(t)
	for k: String in ["acquaintance", "acquaintance_game", "friend", "drunk", "ramble", "aggressive"]:
		t.add_child(_btn(k.replace("acquaintance", "acq"), func() -> void: _talk(k)))
	for m: String in ["drunk", "fun", "danger", "stress"]:   # full = blackout, fun 0 lame party, danger 100 police
		var r := HBoxContainer.new()
		v.add_child(r)
		var ml := Label.new()
		ml.text = m
		ml.custom_minimum_size.x = 40
		ml.add_theme_font_size_override("font_size", 8)
		r.add_child(ml)
		for x: int in [0, 25, 50, 75, 110 if m == "drunk" else 100]:
			r.add_child(_btn(str(x), func() -> void: _meter(m, x)))

func _btn(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	b.pressed.connect(cb)
	return b

func _play(gid: String) -> void:
	_show(false)
	jobs.play(gid, {})

# Forces a conversation of that kind (talk_job.gd).
func _talk(kind: String) -> void:
	_show(false)
	var n := jobs.get_node_or_null("talk_job")
	if n != null:
		n.force(kind)

func _meter(m: String, v: float) -> void:
	_show(false)
	var p := get_tree().get_first_node_in_group("party")
	if p != null:
		p.set_meter(m, v)

func _show(on: bool) -> void:
	if on == panel.visible:
		return
	panel.visible = on
	if on:
		_mouse = Settings.mouse_mode
		Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif not jobs.busy:
		Settings.mouse_mode = _mouse

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F6 and OS.has_feature("editor"):
		_show(not panel.visible)
		get_viewport().set_input_as_handled()
