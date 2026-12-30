# Pour a drink (overlay at the bar): hold Space / LMB / E to pour (the flow speeds up while held); release inside the
# narrow green band; in the thin yellow rim beside it the drink is just okay: it can be served, but gives much less
# (bar_shift_job.gd OKAY). Overflow = spill = fail. result = {"amount": fill 0..1, "okay": in the yellow}.
# Only the rules live here. What it looks like: pour/fizz.gd (interface: pour/view.gd).
extends "res://scripts/minigames/minigame.gd"

const Sfx = preload("res://scripts/sfx.gd")

const View = preload("res://scripts/minigames/pour/fizz.gd")

const RIM := 0.6         # the yellow on each side, of the green's half ...
const RIM_MAX := 0.021   # ... at most (the tutorial's green is wide)

var _col := Color(0.3, 0.13, 0.05)
var _fill := 0.0
var _held_t := 0.0
var _was := false
var _tapped := false     # LMB went down since the last frame (a tap can be over before _process looks)
var _armed := false      # needs a fresh press (ignore the key that opened the game)
var _band := 0.7
var _half := 0.035
var _over := false
var _late := 0.0          # s it still runs after letting go (stress)
var _msg: Label
var _hint: Label
var _view: Control

func _init() -> void:
	super._init()
	overlay = true

func begin(c: Dictionary) -> void:
	super.begin(c)
	var col: Variant = c.get("colour", c.get("color", _col))
	if col is Color:
		_col = col
	elif col is String:
		_col = Color(col)
	_band = randf_range(0.55, 0.85)
	_half *= lerpf(0.3, 1.0, focus())   # at worst half: poured dozens of times a shift
	_view = View.new()
	add_child(_view)
	_view.setup(_col, _band)
	_msg = make_label("", Vector2(0, _view.msg_y), _view.msg_size)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := Settings.pad("HOLD %s / CLICK / %s to pour, release in the band" % [Settings.key_name("jump").to_upper(), Settings.key_name("bag").to_upper()], "HOLD the button to pour, let go in the band")
	_hint = make_label(hint, Vector2(0, _view.hint_y), 8 if hint.length() <= 58 else 6)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.size.x = 320.0   # again: it grew for the default font
	result = {"amount": 0.0}

func _rim() -> float:
	return minf(_half * RIM, RIM_MAX)

func decided() -> bool:
	return _over

# Back from a pause: a new press is needed, letting go during the menu does not end the pour.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_armed = false
		_was = false

func _holding() -> bool:
	return _tapped or Settings.down("jump") or Settings.down("bag") \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

func _input(e: InputEvent) -> void:
	super(e)
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_tapped = true

func _process(dt: float) -> void:
	var h := _holding()
	_tapped = false
	if h:
		_late = lag()
	elif _late > 0.0:   # the hand is late
		_late -= dt
		h = _was
	if _over:
		_view.update(_fill, false, _band, _half, _rim(), dt)
		return
	if not _armed:
		_armed = not h
		_was = h
		_view.update(_fill, false, _band, _half, _rim(), dt)
		return
	if h:
		_held_t += dt
		_fill += (0.14 + 0.42 * _held_t) * dt
		if _fill >= 1.0:
			_fill = 1.0
			_finish(false, "SPILLED!")
	elif _was and _fill > 0.02:
		var off := absf(_fill - _band)
		var ok := off <= _half + _rim()
		_finish(ok, "PERFECT!" if off <= _half else "JUST OKAY" if ok else ("TOO LITTLE" if _fill < _band else "TOO MUCH"))
	elif _was:   # only a tap: pour on with the next press
		_held_t = 0.0
	_was = h
	_view.update(_fill, _was and not _over, _band, _half, _rim(), dt)

# Every way out comes past here or takes the view out of the tree: it puts the player's arms back in both cases.
func end(success: bool) -> void:
	if not _done:
		_view.leave(success)
	super(success)

func _finish(ok: bool, text: String) -> void:
	_over = true
	_won = ok
	if not ok:
		Sfx.growl(self)
	_view.finish({"PERFECT!": "perfect", "JUST OKAY": "okay", "TOO LITTLE": "little", "TOO MUCH": "much"}.get(text, "spill"))
	result = {"amount": _fill, "okay": text == "JUST OKAY"}
	_msg.text = text
	_hint.visible = _msg.position.y + 12.0 < _hint.position.y
	_msg.add_theme_color_override("font_color", Color(1, 0.85, 0.2) if result.okay else Color(0.4, 1, 0.4) if ok else Color(1, 0.3, 0.3))
	await get_tree().create_timer(0.9).timeout
	end(ok)
