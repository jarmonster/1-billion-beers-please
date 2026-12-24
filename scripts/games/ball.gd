# Ping-pong ball on scripted ballistic arcs (no physics engine, any tick rate). Lives in the table's parent space.
#   ball.throw(from, to, bounce_at)  world points; bounce_at INF = straight arc. `landed(point)` fires at `to`.
#   ball.fall()                      after a miss: bounces on over the table / floor, then frees itself.
# table_game.gd sets top_y / floor_y / over_table before throwing.
extends Node3D

signal landed(point: Vector3)
signal bounced(point: Vector3)

const R := 0.02
const G := 9.81

var top_y := 0.76
var floor_y := 0.0
var over_table := Callable()   # (world point) -> bool

var _legs: Array = []   # [[from, v0, duration, to]...]
var _t := 0.0
var _vel := Vector3.ZERO
var _free := false
var _life := 2.5
var _spin := Vector3.ZERO   # axis * rad/s, turns the mesh only (the fire on the ball stays put)

func _init() -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = R
	s.height = R * 2.0
	s.radial_segments = 8
	s.rings = 4
	mi.mesh = s
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.95, 0.85)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func throw(from: Vector3, to: Vector3, bounce_at := Vector3.INF) -> void:
	global_position = from
	_legs = [_leg(from, to)] if bounce_at == Vector3.INF else [_leg(from, bounce_at), _leg(bounce_at, to)]
	_t = 0.0
	_free = false
	_spin = Vector3.ZERO

static func _leg(a: Vector3, b: Vector3) -> Array:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	var dur := clampf(0.3 + d * 0.22, 0.35, 1.0)
	return [a, (b - a) / dur + Vector3(0, 0.5 * G * dur, 0), dur, b, G]

# Trick shot: the same start and end as the throw just made, in `dur` s. `apex` = INF keeps real gravity (flat and
# fast), otherwise gravity is chosen so the arc tops out at that height.
func retarget(dur: float, apex := INF) -> void:
	if _legs.is_empty():
		return
	var a: Vector3 = _legs[0][0]
	var b: Vector3 = _legs[-1][3]
	var g := G
	if apex != INF:
		var top := maxf(apex, maxf(a.y, b.y) + 0.05)
		g = pow((sqrt(2.0 * (top - a.y)) + sqrt(2.0 * (top - b.y))) / dur, 2.0)
	_legs = [[a, (b - a) / dur + Vector3(0, 0.5 * g * dur, 0), dur, b, g]]
	_t = 0.0

# A red seam, turning against the flight.
func backspin() -> void:
	if _legs.is_empty():
		return
	var d: Vector3 = (_legs[-1][3] as Vector3) - (_legs[0][0] as Vector3)
	_spin = d.cross(Vector3.UP).normalized() * 22.0
	var seam := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = R * 0.8
	tm.outer_radius = R * 1.08
	tm.rings = 10
	tm.ring_segments = 3
	seam.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.15, 0.1)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	seam.material_override = m
	get_child(0).add_child(seam)

func fall() -> void:
	_free = true
	_vel = Vector3(_vel.x * 0.5, absf(_vel.y) * 0.5, _vel.z * 0.5)

func _physics_process(dt: float) -> void:
	if _free:
		_life -= dt
		_vel.y -= G * dt
		var p := global_position + _vel * dt
		var ground := (top_y if over_table.is_valid() and bool(over_table.call(p)) and global_position.y > top_y - 0.03 else floor_y) + R
		if p.y < ground and _vel.y < 0.0:
			p.y = ground
			_vel = Vector3(_vel.x * 0.8, -_vel.y * 0.6, _vel.z * 0.8)
		global_position = p
		if _life <= 0.0:
			queue_free()
		return
	if _legs.is_empty():
		return
	_t += dt
	if _spin != Vector3.ZERO:
		(get_child(0) as Node3D).rotate(_spin.normalized(), _spin.length() * dt)
	var l: Array = _legs[0]
	var g: float = l[4]
	var dur: float = l[2]
	var v0: Vector3 = l[1]
	var t := minf(_t, dur)
	global_position = (l[0] as Vector3) + v0 * t - Vector3(0, 0.5 * g * t * t, 0)
	_vel = v0 - Vector3(0, g * t, 0)
	if _t >= dur:
		var end: Vector3 = l[3]
		_legs.pop_front()
		_t = 0.0
		if _legs.is_empty():
			landed.emit(end)
		else:
			bounced.emit(end)
