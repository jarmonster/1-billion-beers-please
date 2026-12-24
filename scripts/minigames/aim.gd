# Aim ring + timing meter for the table games. The mouse moves a landing ring over the table (it snaps to a cup centre
# within SNAP); hold LMB: the marker sweeps, release:
# green = sinks, yellow = a coin toss, red = misses for sure. Stress (party.gd focus / lag): both zones shrink and the
# marker runs on for a moment after the release (purple). On a long hot streak there is no green left (fire.gd HEAT).
# Drunk (group "party", above 20): the ring sways and a release in the green can still miss (45 % at 100).
# `heat` = the hot streak (beer pong): faster meter, smaller green, swaying ring with flames (games/fire.gd HEAT).
# table_minigame.gd owns it: setup(game, cam), `enabled`, signal thrown(world point).
extends Control

signal thrown(point: Vector3)

const Fire = preload("res://scripts/games/fire.gd")

const SNAP := 0.06
const YELLOW := 0.5          # half-width of the yellow zone, at most halved by stress
const COIN := 0.5            # chance of a throw in the yellow
const PERFECT := 0.16        # half-width of the green zone (of the half meter), times party.focus()
const MAX_OFF := 0.25        # offset (m) at the worst timing
const SWEEP := 0.85          # sweeps per second
const BAR := Rect2(-55, -3.5, 110, 7)   # drawn upright at BAR_AT: the screen bottom belongs to the near cups
const BAR_AT := Vector2(308, 135)

var enabled := false:
	set(v):
		enabled = v
		if not v:
			_held = false
			_late = -1.0
		elif _down:   # pressed before the hand was ready and still down: the meter starts now
			_held = true
			_t = 0.0
		if _ring != null:
			_ring.visible = v
var heat := 0:
	set(v):
		heat = v
		if _flames != null:
			_flames.size = float(Fire.heat(v)[3]) * 1.5
var _flames: Node3D
var _game: Node3D
var _cam: Camera3D
var _ring: MeshInstance3D
var _at := Vector2.ZERO      # table-local x, z
var _held := false
var _down := false           # LMB went down while this was up, and still is
var _late := -1.0            # >= 0: released, the hand lets go in this many s
var _t := 0.0
var _sway_t := 0.0

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func setup(game: Node3D, cam: Camera3D) -> void:
	_game = game
	_cam = cam
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.04
	tm.outer_radius = 0.052
	tm.rings = 16
	tm.ring_segments = 4
	_ring.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.no_depth_test = true
	m.albedo_color = Color(1, 1, 1)
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(_ring)
	_ring.visible = enabled
	_flames = Fire.new()
	_flames.radius = 0.052
	_ring.add_child(_flames)

func _exit_tree() -> void:
	if _ring != null and is_instance_valid(_ring):
		_ring.queue_free()

# Optional: put the ring over a world point (kept within the table).
func start_at(p: Vector3) -> void:
	var l: Vector3 = _game.table.to_local(p)
	_at = Vector2(clampf(l.x, -_game.size.x / 2, _game.size.x / 2), clampf(l.z, -_game.size.z / 2, _game.size.z / 2))

func _snapped() -> Node3D:
	var p: Vector3 = _game.table.to_global(_aim_local(0.0))
	var best: Node3D = null
	var bd := SNAP
	for c: Node3D in _game.targets(_game.HUMAN_SEAT):
		var d := Vector2(c.global_position.x - p.x, c.global_position.z - p.z).length()
		if d < bd:
			bd = d
			best = c
	return best

func point() -> Vector3:
	var c := _snapped()
	var sway: Vector3 = _game.table.global_basis * (Vector3(sin(_sway_t * 4.1), 0, cos(_sway_t * 3.0)) * float(Fire.heat(heat)[2]))
	if c != null:
		return c.global_position + sway
	return _game.table.to_global(_aim_local(_game.size.y)) + sway

# The mouse position plus the drunk sway, table-local.
func _aim_local(y: float) -> Vector3:
	var s := Vector2(sin(_sway_t * 2.3), sin(_sway_t * 1.7 + 1.0)) * 0.03 * _drunk_k()
	return Vector3(_at.x + s.x, y, _at.y + s.y)

# 0 sober .. 1 at 100 drunk; 0 in the test menu.
func _drunk_k() -> float:
	var party := get_tree().get_first_node_in_group("party") if is_inside_tree() else null
	return clampf((float(party.drunk) - 20.0) / 80.0, 0.0, 1.0) if party != null else 0.0

func _party(what: String, calm: float) -> float:
	var party := get_tree().get_first_node_in_group("party") if is_inside_tree() else null
	return float(party.call(what)) if party != null else calm

# Half-width of the green zone now, 0 = none.
func _green() -> float:
	var k: float = Fire.heat(heat)[1]
	return maxf(PERFECT * _party("focus", 1.0) * k, Fire.GREEN_FLOOR) if k > 0.0 else 0.0

func _yellow() -> float:
	return YELLOW * lerpf(0.5, 1.0, _party("focus", 1.0))

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_down = e.pressed
	if not enabled or _game == null:
		return
	if e is InputEventMouseMotion:
		var right := _cam.global_basis.x * Vector3(1, 0, 1)
		var fwd := right.normalized().cross(Vector3.UP) * -1.0
		var w: Vector3 = (right.normalized() * e.relative.x - fwd * e.relative.y) * 0.0025 * Settings.sensitivity
		var l: Vector3 = _game.table.global_basis.inverse() * w
		_at.x = clampf(_at.x + l.x, -_game.size.x / 2, _game.size.x / 2)
		_at.y = clampf(_at.y + l.z, -_game.size.z / 2, _game.size.z / 2)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if _late < 0.0:
				_held = true
				_t = 0.0
		elif _held and _late < 0.0:
			_late = _party("lag", 0.0)
			if _late <= 0.0:
				_let_go()

# A throw is being wound up.
func charging() -> bool:
	return _held or _late >= 0.0

func _marker() -> float:   # -1..1, 0 = perfect
	return pingpong(_t * SWEEP * float(Fire.heat(heat)[0]) * 2.0, 2.0) - 1.0

func _let_go() -> void:
	_held = false
	_late = -1.0
	_release()

func _release() -> void:
	var err := absf(_marker())
	var p := point()
	var green := _green()
	var yellow := _yellow()
	if err > yellow:
		p = _miss(p, remap(err, yellow, 1.0, 0.1, MAX_OFF))
	elif err > green:
		if randf() >= COIN:
			p = _miss(p, randf_range(0.06, 0.11))
	elif randf() < 0.45 * _drunk_k():   # drunk: green is no guarantee
		p = _miss(p, randf_range(0.06, 0.13))
	thrown.emit(p)

# `off` metres beside p, and not in the cup next to it.
func _miss(p: Vector3, off: float) -> Vector3:
	var q := p
	for i in 40:
		q = p + Vector3(off + 0.004 * i, 0, 0).rotated(Vector3.UP, randf() * TAU)
		if _game.cup_at(_game.HUMAN_SEAT, q) == null:
			break
	return q

func _process(dt: float) -> void:
	_sway_t += dt
	if _held:
		_t += dt if _late < 0.0 else minf(dt, _late)
		if _late >= 0.0:
			_late -= dt
			if _late <= 0.0:
				_let_go()
	if _game != null and enabled:
		var c := _snapped()
		_ring.global_position = point() + Vector3(0, 0.105 if c != null else 0.01, 0)
		(_ring.material_override as StandardMaterial3D).albedo_color = Color(0.3, 1.0, 0.4) if c != null else Color(1, 1, 1)
	queue_redraw()

func _draw() -> void:
	if not enabled:
		return
	draw_set_transform(BAR_AT, -PI / 2)
	draw_rect(BAR.grow(1), Color(0, 0, 0, 0.7))
	draw_rect(BAR, Color(0.75, 0.2, 0.15))
	var c := BAR.get_center().x
	var half := BAR.size.x / 2
	var yellow := _yellow()
	draw_rect(Rect2(c - half * yellow, BAR.position.y, half * yellow * 2, BAR.size.y), Color(0.9, 0.7, 0.2))
	var green := _green()
	if green > 0.0:
		draw_rect(Rect2(c - half * green, BAR.position.y, half * green * 2, BAR.size.y), Color(0.25, 0.9, 0.35))
	if _held:
		draw_rect(Rect2(c + _marker() * half - 1, BAR.position.y - 3, 2, BAR.size.y + 6), Color.WHITE if _late < 0.0 else Color(0.8, 0.5, 1.0))
