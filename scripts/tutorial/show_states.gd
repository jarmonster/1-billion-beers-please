# The tutorial's showing of the meters and the aura (coach.gd, data "shows"): one set at a time, one state after the other,
# with a caption. Only the looks are faked (organs.gd `fake`, aura_fx.gd show_value): the party's values never change.
# The phone goes away for it and comes back after. A click or Enter: the next state.
extends Node

const Sfx = preload("res://scripts/sfx.gd")
const StressFx = preload("res://scripts/party/stress_fx.gd")

const EASE := 4.0      # how fast a shown value moves to its state
const AT := {"drunk": Vector2(80, 128), "danger": Vector2(124, 128), "fun": Vector2(29, 128), "stress": Vector2(124, 128),
	"aura": Vector2(160, 158)}   # middle and baseline of the name: above its meter, between the hands

var data := {}
var jobs: Node
var party: Node
var phone: Node
var key := ""          # "drunk" / "danger" / "fun" / "stress" / "aura"
var now := 0.0         # the value as shown
var _queue: Array = [] # sets still to come
var _states: Array = []
var _i := 0
var _t := 0.0
var _phone_was := false
var _blown := false
var _beat := 1.0
var _text: Control
var _edges: ColorRect
var _heart: AudioStreamPlayer

func _ready() -> void:
	process_priority = 2   # after player.gd has placed the arms: the tremble goes on top
	var back := CanvasLayer.new()
	back.layer = 15
	add_child(back)
	_edges = ColorRect.new()
	_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edges.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = StressFx.CODE
	_edges.material = m
	_edges.visible = false
	back.add_child(_edges)
	var front := CanvasLayer.new()
	front.layer = 23
	add_child(front)
	_text = Control.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.draw.connect(_draw)
	front.add_child(_text)
	_heart = AudioStreamPlayer.new()
	_heart.stream = Sfx.heartbeat_stream()
	add_child(_heart)

func running() -> bool:
	return not _states.is_empty()

func state() -> Dictionary:
	return _states[_i] if running() else {}

func start(sets: Array) -> void:
	stop()
	_queue = sets.duplicate()
	_phone_was = phone.open
	phone.close()
	_load()

# Leaving in the middle: everything shows the truth again.
func stop() -> void:
	_queue.clear()
	_restore()

func _load() -> void:
	var id: String = _queue.pop_front()
	key = data[id].key
	_states = data[id].states
	now = _true()
	_enter(0)

func _enter(i: int) -> void:
	_unblow()
	_i = i
	_t = 0.0
	if str(state().get("do", "")) == "explode" and _meters() != null:
		_blown = true
		_meters().explode()
	_text.queue_redraw()

func _next() -> void:
	if _i + 1 < _states.size():
		_enter(_i + 1)
		return
	_restore()
	if not _queue.is_empty():
		_load()
	elif _phone_was:
		phone._set_open(true)

func _true() -> float:
	match key:
		"drunk":
			return float(party.drunk) / party.DRUNK_MAX * 100.0
		"stress":
			return party.strain()
	return float(party.get(key))

func _meters() -> Control:
	var hud := jobs.get_node_or_null("hud")
	return hud.meters() if hud != null else null

func _unblow() -> void:
	if _blown and _meters() != null:
		_meters().reset_head()
	_blown = false

func _restore() -> void:
	_unblow()
	_states = []
	if _meters() != null:
		_meters().fake = {}
	var fx := party.get_node_or_null("aura_fx")
	if fx != null:
		fx.show_value(null)
	_edges.visible = false
	_heart.stop()
	_beat = 1.0
	_text.queue_redraw()

func _input(e: InputEvent) -> void:
	if not running() or not (e is InputEventKey or e is InputEventMouseButton) or not e.is_pressed():
		return
	var next := false
	if e is InputEventMouseButton:
		if not e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			return
		next = true
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		next = not e.echo
	elif e.keycode != Settings.code("phone") and Settings.action_of(e.keycode) != "bag":   # those two wait
		return
	get_viewport().set_input_as_handled()
	if next:
		_next()

func _process(dt: float) -> void:
	if not running():
		return
	_t += dt
	if _t >= float(state().secs):
		_next()
		if not running():
			return
	now = lerpf(now, float(state().value), 1.0 - exp(-EASE * dt))
	if key == "aura":
		var fx := party.get_node_or_null("aura_fx")
		if fx != null:
			fx.show_value(float(state().value))   # it eases by itself
	elif _meters() != null:
		_meters().fake = {key: now}
		jobs.get_node("hud").unpoint()
	if key == "stress":
		_nerves(dt)
	_text.queue_redraw()

# What stress feels like: stress_fx.gd stays quiet in the tutorial and player.gd reads the true stress, so both are
# played here, with their numbers.
func _nerves(dt: float) -> void:
	var k := clampf((now - StressFx.FROM) / (1.0 - StressFx.FROM), 0.0, 1.0)
	_edges.visible = k > 0.01
	if not _edges.visible:
		_beat = 1.0
		return
	_beat += dt * lerpf(StressFx.BPM.x, StressFx.BPM.y, k) / 60.0
	if _beat >= 1.0:
		_beat = fmod(_beat, 1.0)
		_heart.play()
	_heart.volume_db = lerpf(StressFx.DB.x, StressFx.DB.y, k)
	(_edges.material as ShaderMaterial).set_shader_parameter("k", pow(k, 1.3) * (0.4 + 0.35 * exp(-_beat * 8.0)))
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.arms != null:
		var t := Time.get_ticks_msec() / 1000.0
		player.arms.position += Vector3(sin(t * 47.0), sin(t * 61.0 + 1.0), 0) * 0.006 * pow(k, 1.2)

func _draw() -> void:
	if not running():
		return
	var at: Vector2 = AT[key]
	var f := ThemeDB.fallback_font
	var w := 8.0 + maxf(f.get_string_size(str(state().name), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, f.get_string_size(str(state().text), HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	_text.draw_rect(Rect2(roundf(clampf(at.x - w * 0.5, 0.0, 320.0 - w)), at.y - 14, w, 30), Color(0.05, 0.04, 0.06, 0.62))
	_line(at, str(state().name), 14, Color(1.0, 0.85, 0.2))
	_line(at + Vector2(0, 12), str(state().text), 8, Color.WHITE)

func _line(at: Vector2, text: String, px: int, col: Color) -> void:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var p := Vector2(roundf(clampf(at.x - w * 0.5, 4.0, 316.0 - w)), at.y)
	_text.draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color.BLACK)
	_text.draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
