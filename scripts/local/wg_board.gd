# Local co-op: the WG board in the hallway explains the phone's gestures (child of main in every pane, intro/loader.gd). Tapped, it fills
# that player's own picture; the other one plays on. Design: docs/designs/wg_board_c.html (wg_board_art.gd). The phone has its page
# "board" meanwhile (pane.gd: turn(), close()). Drawn twice as large into a viewport of its own and scaled down (soft edges as in the
# design); nothing is drawn or processed while it is shut.
extends Node

const Art = preload("res://scripts/local/wg_board_art.gd")
const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const LAYER := 70          # over HUD, meters, tickets and games, under the pause menu (80)
const SHUT_T := 0.35       # s, sliding down / up
const TURN_T := 0.32
const SQUEEZE := [3.0, 4.0, 2.0]   # free rows that go first in a low picture: over the title, under the game picture, under the word

var open := false
var hold_t := -1.0         # tests: the pages stand still at this time of theirs

var _art: Art
var _view: SubViewport
var _paint := Node2D.new()
var _layer: CanvasLayer
var _screen := Control.new()
var _cur := 0
var _born := 0.0
var _turn := {}            # from, ft, d, t0
var _shut := {}            # t0, open (true: sliding up again)

func _ready() -> void:
	add_to_group("wg_board")
	set_process(false)
	set_process_input(false)
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if str(n.get_meta("type", "")) == "hall_wg_board":
			# as wide as the board and more, from the hips to over the head: easy to hit in front of it
			var spot := Hotspot.make(n as Node3D, Vector3(1.4, 1.4, 0.16), Vector3(0, 0.35, 0.09), show_board, "WG board")
			spot.set_meta("net_local", true)
			spot.set_meta("glow", n)
			spot.collision_layer = Hotspot.LAYER

func _exit_tree() -> void:
	if _art != null:
		_art.release()

static func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0

func _build() -> void:
	_view = SubViewport.new()
	_view.disable_3d = true
	_view.transparent_bg = true
	_view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_view.add_child(_paint)
	_art = Art.new()
	_art.root = _paint.get_canvas_item()
	_layer = CanvasLayer.new()
	_layer.layer = LAYER
	_layer.visible = false
	add_child(_layer)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_screen.draw.connect(func() -> void: _screen.draw_texture_rect(_view.get_texture(), Rect2(Vector2.ZERO, _screen.size), false))
	_layer.add_child(_screen)

# Something else needs the player.
func _blocked() -> bool:
	var p := Net.local()
	if p == null or p.frozen or is_instance_valid(Feedback.minigame):
		return true
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null:
		if jobs.busy or jobs.locked:
			return true
		for m: String in ["phone", "inventory"]:
			var n: Node = jobs.get_node_or_null(m)
			if n != null and n.get("open") == true:
				return true
	var party := get_tree().get_first_node_in_group("party")
	if party != null:
		if party.stage != "":
			return true
		var police: Node = party.get_node_or_null("police")
		if police != null and is_instance_valid(police.get("_film")):
			return true
	return false

func show_board() -> void:
	if open or _blocked():
		return
	if _view == null:
		_build()
	var now := _now()
	# it slides up, from wherever a closing one is just now
	var down := 1.0 if not _layer.visible else _down(now)
	_shut = {"t0": now - SHUT_T * (1.0 - down), "open": true}
	_turn = {}
	_born = now
	open = true
	Feedback.cross.self_modulate.a = 0.0
	_layer.visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_process(true)
	set_process_input(true)
	_redraw()

func turn(d: int) -> void:
	if not open or not _turn.is_empty() or (not _shut.is_empty() and _now() - _shut.t0 < SHUT_T):
		return
	var now := _now()
	_turn = {"from": _cur, "ft": now - _born, "d": d, "t0": now}
	_cur = posmod(_cur + d, _art.PAGES.size())
	_born = now

func close() -> void:
	if not open:
		return
	var now := _now()
	_shut = {"t0": now - SHUT_T * (1.0 - _down(now)) if not _shut.is_empty() else now, "open": false}
	open = false
	set_process_input(false)

# At once.
func _gone() -> void:
	open = false
	_shut = {}
	_turn = {}
	_layer.visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	Feedback.cross.self_modulate.a = 1.0
	set_process(false)
	set_process_input(false)

# How far it has slid down, 0..1.
func _down(now: float) -> float:
	if _shut.is_empty():
		return 0.0
	var k := Art.ramp(now, _shut.t0, _shut.t0 + SHUT_T)
	return 1.0 - k if _shut.open else k

func _process(_dt: float) -> void:
	if _blocked() or (not open and _down(_now()) >= 1.0):
		_gone()
		return
	_redraw()

func _redraw() -> void:
	var now := _now()
	var pic := Settings.picture(LAYER)
	_screen.position = pic.position
	_screen.size = pic.size
	var size := Vector2i(pic.size) * 2
	if _view.size != size:
		_view.size = size
	# centred; a low picture: the free rows go first, then everything gets smaller
	var gone := clampf(400.0 - pic.size.y, 0.0, 9.0)
	var tall_ := 400.0 - gone
	var k := minf(1.0, pic.size.y / tall_)
	_paint.scale = Vector2(2, 2) * k
	var all := pic.size / k
	var at := Vector2(floorf((all.x - 320.0) * 0.5), floorf((all.y - tall_) * 0.5))
	var a := minf(gone, SQUEEZE[0])
	var b := minf(gone - a, SQUEEZE[1])
	_art.dg = -a
	_art.dw = -a - b
	_art.ds = -gone

	var down := _down(now)
	if not _shut.is_empty() and _shut.open and down <= 0.0:
		_shut = {}
	_art.begin()
	_art.translate(0, Art.rnd(down * all.y))
	_art.frame_bg(Rect2(Vector2.ZERO, all))
	_art.translate(at.x, at.y)
	_art.save()
	_art.clip(5, 37 + _art.dg, 310, 377 + _art.ds - (37 + _art.dg))
	var t := hold_t if hold_t >= 0.0 else now - _born
	if not _turn.is_empty():
		var kk: float = (now - _turn.t0) / TURN_T
		if kk >= 1.0:
			_turn = {}
			_born = now
			_art.page(_cur, maxf(hold_t, 0.0))
		else:
			var off: float = Art.rnd(Art.ease_(kk) * 310.0) * _turn.d
			_art.save()
			_art.translate(-off, 0)
			_art.page(_turn.from, _turn.ft)
			_art.restore()
			_art.save()
			_art.translate(310.0 * _turn.d - off, 0)
			_art.page(_cur, 0.0)
			_art.restore()
	else:
		_art.page(_cur, t)
	_art.restore()
	_art.save()
	_art.translate(0, _art.dg)
	_art.title()
	_art.restore()
	_art.footer(_cur)
	_screen.queue_redraw()

# While it is up nothing else gets the keys and the mouse (releases pass: nothing stays held). The pause menu has its own.
func _input(e: InputEvent) -> void:
	if not (e is InputEventKey or e is InputEventMouse) or get_tree().get_first_node_in_group("pause_menu") != null:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_LEFT:
				turn(-1)
			KEY_RIGHT:
				turn(1)
			KEY_ESCAPE:
				close()
	if e is InputEventMouseMotion or e.is_pressed():
		get_viewport().set_input_as_handled()
