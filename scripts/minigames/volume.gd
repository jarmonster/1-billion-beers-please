# The volume knob of a party room (party/sound.gd): mouse wheel, A / D, arrows or dragging sideways turn it, a click, E or Esc leaves.
# ctx: "key" (room), "sound" (the sound module). Louder = more fun, but it carries to the neighbours (danger).
extends "res://scripts/minigames/minigame.gd"

const C := Vector2(160, 122)
const R := 34.0
var _v := 6.0        # 0-10; follows sound.volume, which creeps up meanwhile
var _sound: Node = null
var _sent := -1.0     # co-op: what the host was told last

func _init() -> void:
	super()
	overlay = true
	capture_mouse = true

func begin(c: Dictionary) -> void:
	super.begin(c)
	_sound = c.get("sound")
	if _sound == null and Net.running:   # a friend's computer: their own copy of the module, the host is told
		var party := get_tree().get_first_node_in_group("party")
		_sound = party.get_node_or_null("sound") if party != null else null
	_read()
	var room := "ATTIC" if str(c.get("key", "")).begins_with("2") else "ROOM 5"
	make_label("VOLUME  " + room, Vector2(0, 48), 12).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	make_label(Settings.pad("Mouse or %s / %s: turn    Click or %s: done" % [Settings.key_name("left"), Settings.key_name("right"), Settings.key_name("bag")], "Slide to turn it    DONE when happy"), Vector2(0, 188), 8).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint := make_label("Louder: more fun.  5+: the neighbours hear it.  10: they come.", Vector2(0, 200), 8)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.size.x = 320.0   # make_label sizes it with the big default font first: too wide to centre

func _read() -> void:
	if _sound != null:
		_v = _sound.volume[ctx.key]

func _turn(d: float) -> void:
	_read()
	_v = clampf(_v + d, 0.0, 10.0)
	if _sound != null:
		_sound.set_volume(ctx.key, _v)
	if Net.running and absf(_v - _sent) >= 0.1:
		_sent = _v
		Net.ask("calm_job", "knob", [ctx.key, _v])
	queue_redraw()

# The phone's slider (local/pane.gd): 0..1 is the knob itself.
func place(k: float) -> void:
	_read()
	_turn(clampf(k, 0.0, 1.0) * 10.0 - _v)

func knob() -> float:
	return _v / 10.0

func _process(dt: float) -> void:
	_read()
	queue_redraw()
	var d := float(Settings.down("right") or Input.is_key_pressed(KEY_RIGHT)) - float(Settings.down("left") or Input.is_key_pressed(KEY_LEFT))
	if d != 0.0:
		_turn(d * 4.5 * dt)

func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		_turn(e.relative.x * 0.012)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_turn(0.4)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_turn(-0.4)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_leave()
			return
	elif Settings.hit(e, "bag"):
		_leave()
		return
	super(e)

func _leave() -> void:
	get_viewport().set_input_as_handled()
	_won = true
	if Net.running:
		Net.ask("calm_job", "knob", [ctx.key, _v])
	end(true)

func _ang(v: float) -> float:
	return deg_to_rad(lerpf(135.0, 405.0, v / 10.0))

# Green up to 5, yellow above (danger rises), red at 10 (they come).
func _colour(v: float) -> Color:
	if v >= 9.95:
		return Color(1.0, 0.25, 0.2)
	return Color(1.0, 0.8, 0.25) if v > 5.05 else Color(0.35, 0.9, 0.4)

func _draw() -> void:
	draw_rect(Rect2(88, 46, 144, 136), Color(0.07, 0.07, 0.09, 0.88))
	for i in 21:
		var t := i * 0.5
		var dir := Vector2.from_angle(_ang(t))
		var col := _colour(t) if t <= _v + 0.05 else Color(0.25, 0.25, 0.28)
		draw_line(C + dir * (R + 6), C + dir * (R + 13), col, 3.0)
	for m: float in [5.0, 10.0]:   # the two marks: from here they hear it, here they come
		var dir := Vector2.from_angle(_ang(m))
		var col := Color(1.0, 0.8, 0.25) if m < 10.0 else Color(1.0, 0.25, 0.2)
		draw_line(C + dir * (R + 1), C + dir * (R + 16), col, 2.0)
		draw_string(ThemeDB.fallback_font, C + dir * (R + 20) + Vector2(-10, 3), "%d" % int(m), HORIZONTAL_ALIGNMENT_CENTER, 20, 8, col)
	draw_circle(C, R, Color(0.16, 0.16, 0.18))
	draw_circle(C, R - 5, Color(0.28, 0.28, 0.31))
	draw_line(C + Vector2.from_angle(_ang(_v)) * 10, C + Vector2.from_angle(_ang(_v)) * (R - 6), Color.WHITE, 3.0)
	draw_string(ThemeDB.fallback_font, C + Vector2(-20, 52), "%.1f" % _v, HORIZONTAL_ALIGNMENT_CENTER, 40, 12, _colour(_v))
