# What the DANGER head of organs.gd does when it fills up: from 50 % on it steams at ear height and shakes, both growing with
# the value. At 100 % (party.raided) it is at its worst: swelling, shaking, steaming, a blue flicker on it. When the police are
# there (party.cops_here) the top of the skull flies off with a few splinters and red liquid fountains out until they are gone,
# then the cap pops back on. explode() does the same without police (tests, pictures): open until the value drops below CALM.
# On top of all that it bounces to the beat of the boombox when the player is stressed. Everything is a little mesh in the organs
# viewport; step() moves it.
extends Node3D

const Boombox := preload("res://scripts/jobs/boombox.gd")

signal boomed

const CALM := 90.0
const BUILD := 0.42          # s of swelling before the blast
const CLOSE := 0.6           # s for the fountain to die and the cap to drop back
const RIM := 1.46            # model height of the broken edge
const EAR_Y := 0.2           # where the steam comes out, above the middle of the head; there are no ears
const STRESSED := 0.35       # stress from which it bounces
const RED := Color(0.92, 0.05, 0.03)
const LIT := Color(1.0, 0.42, 0.3)
const GREY := Color(0.36, 0.36, 0.42)

var state := "calm"          # calm, build, open, close
var t := 0.0                 # s in the state
var drained := false         # organs.gd: show the grey rim above the red

var _px: float
var _organs: Object
var _head: Node3D
var _home := Vector3.ZERO
var _yaw := 0.0
var _roll := 0.0             # to the left, everything together: sway and bounce
var _bounce := Vector2.ZERO  # px
var _squash := 1.0
var _shake := Vector2.ZERO   # px
var _swell := 0.0
var _whole: Array[Node3D] = []
var _broken := Node3D.new()  # the open head: jagged wall, liquid, column, drips; turns with the head
var _cap := Node3D.new()
var _column: Array[MeshInstance3D] = []
var _drips: Array[MeshInstance3D] = []
var _flash: MeshInstance3D
var _parts: Array[Dictionary] = []   # {node, vel, grav, age, life, size, spin}
var _rng := RandomNumberGenerator.new()
var _age := 0.0
var _steam_in := 0.0
var _drop_in := 0.0
var _side := 1.0
var _ball: SphereMesh
var _mats := {}
var _forced := false         # explode(): no police needed
var _blue: StandardMaterial3D

func setup(organs: Object, head: Node3D, whole: Array[Node3D], jag: ArrayMesh, cap: ArrayMesh, mats: Array[ShaderMaterial], skin: ShaderMaterial, px: float) -> void:
	_organs = organs
	_head = head
	_home = head.position
	_whole = whole
	_px = px
	_rng.seed = 7
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 7
	_ball.rings = 3

	head.add_child(_broken)
	var wall := MeshInstance3D.new()
	wall.mesh = jag
	wall.position.y = -1.0
	for m in mats:   # the same materials as the whole head, so the fill goes on working
		var w := wall.duplicate() as MeshInstance3D
		w.material_override = m
		_broken.add_child(w)
	wall.material_override = _flat(Color(0.16, 0.15, 0.18) if organs.style < 3 else Color(0.3, 0.32, 0.4))
	wall.material_override.cull_mode = BaseMaterial3D.CULL_FRONT   # the inside of the vessel
	_broken.add_child(wall)
	var pool := CylinderMesh.new()
	pool.top_radius = 0.52
	pool.bottom_radius = 0.52
	pool.height = 0.04
	pool.radial_segments = 12
	_mesh(_broken, pool, RED).position = Vector3(0, RIM - 1.06, -0.08)
	for i in 6:
		_column.append(_mesh(_broken, _ball, RED if i < 5 else LIT))
	for i in 4:
		_drips.append(_mesh(_broken, _ball, RED))
	_broken.visible = false

	head.add_child(_cap)
	var c := MeshInstance3D.new()
	c.mesh = cap
	c.position.y = -1.0
	c.material_override = skin
	_cap.add_child(c)
	_cap.visible = false

	var star := SurfaceTool.new()
	star.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var ra := 1.0 if i % 2 == 0 else 0.42
		var rb := 0.42 if i % 2 == 0 else 1.0
		star.add_vertex(Vector3.ZERO)
		star.add_vertex(Vector3(sin(a) * ra, cos(a) * ra, 0))
		star.add_vertex(Vector3(sin(b) * rb, cos(b) * rb, 0))
	_flash = _mesh(self, star.commit(), Color(1.0, 0.96, 0.6))
	_flash.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flash.visible = false
	_blue = _flat(Color(0.0, 0.25, 1.0, 0.88))
	_blue.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

func _flat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _mesh(on: Node3D, mesh: Mesh, col: Color) -> MeshInstance3D:
	if not _mats.has(col):
		_mats[col] = _flat(col)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mats[col]
	on.add_child(mi)
	return mi

# tests and pictures; in the game step() blows it up when the police are there
func explode() -> void:
	_forced = true
	if state == "calm":
		state = "build"
		t = 0.0

func reset() -> void:
	state = "calm"
	drained = false
	_forced = false
	_flicker(false)
	for p in _parts:
		p.node.queue_free()
	_parts.clear()
	_show(false)
	_cap.visible = false
	_flash.visible = false
	_shake = Vector2.ZERO
	_swell = 0.0
	_place()

# yaw and roll of the calm sway; stress 0..1; time: the clock of the boombox
func stand(yaw: float, roll: float, stress: float, time: float) -> void:
	var k := clampf((stress - STRESSED) / (1.0 - STRESSED), 0.0, 1.0)
	var beat := time * Boombox.BEAT
	var side := sin(PI * beat)
	var kick := pow(1.0 - fposmod(beat, 1.0), 3.0)
	_yaw = yaw
	_roll = roll * (1.0 - k) + k * (0.17 * side - 0.05)
	_bounce = Vector2(-side * 2.0 + 4.0, absf(side) * 6.0) * k   # further right: room for the swing, the liver is close
	_squash = 1.0 - 0.17 * kick * k
	_place()

# it stands on its neck: leaning and squashing start there, swelling in the middle
func _place() -> void:
	var foot := Vector3(0, -1.0, 0)
	var wide := (1.0 + (1.0 - _squash) * 0.45) * (1.0 + _swell)
	var b := Basis(Vector3.BACK, _roll) * Basis.from_scale(Vector3(wide, _squash * (1.0 + _swell * 0.4), wide)) * Basis(Vector3.UP, _yaw)
	var at := (_bounce + _shake) * _px + Vector2(_swell * 0.78, -_swell * 0.4)   # swelling pushes to the right, away from the liver
	_head.transform = Transform3D(b, _home + foot + Vector3(at.x, at.y, 0) - b * foot)

# from the middle of the head to a point on or above it, leaning with it
func _lean(v: Vector3) -> Vector3:
	return _head.position + v.rotated(Vector3.BACK, _roll)

func _show(open: bool) -> void:
	_broken.visible = open
	for n in _whole:
		n.visible = not open

func _flicker(on: bool) -> void:
	for n in _whole:
		(n as GeometryInstance3D).material_overlay = null
	if on:
		(_whole[-1] as GeometryInstance3D).material_overlay = _blue

func step(dt: float, danger: float, raided := false, cops := false) -> void:
	t += dt
	_age += dt
	if cops and state in ["calm", "close"]:
		_blast()
	var worst := state == "calm" and (raided or danger >= 99.5)
	_flicker(worst and fposmod(_age, 0.6) < 0.3 and int(_age * 14.0) % 2 == 0)
	match state:
		"build":
			if t >= BUILD:
				_blast()
		"open":
			if not cops and (not _forced or danger < CALM):
				_forced = false
				state = "close"
				t = 0.0
		"close":
			if t >= CLOSE:
				state = "calm"
				t = 0.0
				drained = false
				_show(false)
				_cap.visible = false

	# swelling and shaking; the shake is in whole pixels, anything less is invisible at 320x240
	var heat := _heat(danger)
	var amp := 0
	var swell := 0.0
	if state == "build":
		amp = 3
		swell = 0.2 * pow(t / BUILD, 2.0)
	elif state == "open":
		amp = 3 if t < 0.5 else 1
		swell = 0.12 * maxf(1.0 - t * 5.0, 0.0)
	elif worst:
		amp = 3
		swell = 0.09 + 0.07 * sin(_age * 9.0)
	elif state == "calm":
		if danger >= 50.0 and fposmod(_age, 0.9) < lerpf(0.3, 0.9, minf(heat * 2.5, 1.0)):   # at first only now and then
			amp = 1 + roundi(heat * 2.0)
		if t < 0.3 and _cap_landed:
			swell = 0.14 * sin(t / 0.3 * PI)
	var beat := int(_age * lerpf(12.0, 20.0, heat))
	var jx := maxi(amp if beat % 2 == 0 else -amp, -2)   # further left is the liver
	var jy: int = [0, 1, 0, -1][beat % 4] if amp > 1 else 0
	_shake = Vector2(jx, jy)
	_swell = swell
	_place()

	_steam(dt, danger, worst)
	_fountain(dt)
	_move(dt)

var _cap_landed := false

# 0 at 50 % danger, 1 from 95 % on
func _heat(danger: float) -> float:
	return clampf((danger - 50.0) / 45.0, 0.0, 1.0)

func _top() -> Vector3:
	return _lean(Vector3(0, RIM - 1.04, -0.05))

func _blast() -> void:
	state = "open"
	t = 0.0
	drained = true
	_cap_landed = false
	_show(true)
	# the top in one piece, tumbling, and a few splinters
	var top := Node3D.new()
	add_child(top)
	var cap := _cap.get_child(0).duplicate() as Node3D
	cap.position.y = -RIM - 0.25
	cap.rotation.y = _yaw
	top.add_child(cap)
	_part(top, _top() + Vector3(0, 0.25, 0.9), Vector3(21, 128, 0) * _px, 230.0, 1.4, 1.0, -4.2)
	var shard := SphereMesh.new()
	shard.radius = 1.0
	shard.height = 1.3
	shard.radial_segments = 4
	shard.rings = 1
	var cols := [GREY, GREY.darkened(0.3)] if _organs.style < 3 else [Color(0.8, 0.84, 0.95), Color(0.45, 0.5, 0.62)]
	var vel := [Vector2(-8, 96), Vector2(38, 84), Vector2(-3, 66), Vector2(46, 58)]
	for i in vel.size():
		var v: Vector2 = vel[i]
		var mi := _mesh(self, shard, cols[i % 2])
		_part(mi, _top() + Vector3((i - 1.5) * 3.0 * _px, 0.2, 0.6), Vector3(v.x, v.y, 0) * _px, 230.0, 1.3,
			_rng.randf_range(3.0, 4.2) * _px, _rng.randf_range(-14.0, 14.0))
	boomed.emit()

func _part(node: Node3D, at: Vector3, vel: Vector3, grav: float, life: float, size: float, turn := 0.0) -> void:
	node.position = at
	node.scale = Vector3.ONE * size
	_parts.append({"node": node, "vel": vel, "grav": grav * _px, "age": 0.0, "life": life, "size": size, "turn": turn,
		"steam": grav < 0.0})

func _steam(dt: float, danger: float, worst: bool) -> void:
	var heat := _heat(danger)
	var hard := worst or state == "open" or state == "build"
	if hard:
		heat = 1.0
	_steam_in -= dt
	if _steam_in > 0.0 or (danger < 50.0 and not hard):
		return
	_steam_in = 0.7 * pow(0.1, heat) * (1.6 if state == "open" else 1.0)
	_side = -_side
	# from the edge of the silhouette, whichever way the head is turned: a white blob on the glass would read as an eye
	var r := (3.2 if hard else lerpf(2.2, 4.6, heat)) * _px
	var half: float = _organs.head_radius(EAR_Y + 1.0, _side * PI / 2 - _yaw)
	var ear := _lean(Vector3(_side * (half + r * 0.5), EAR_Y, 0.8))
	var vel := Vector3(_side * (30.0 if hard else lerpf(10.0, 18.0, heat)), lerpf(10.0, 18.0, heat), 0) * _px
	var mi := _mesh(self, _ball, Color(0.93, 0.93, 0.95) if _rng.randf() < 0.65 else Color(0.72, 0.72, 0.77))
	_part(mi, ear, vel, -6.0, 1.2, r)

# the column standing in the hole, the drops thrown off it and the streaks down the outside
func _fountain(dt: float) -> void:
	if not _broken.visible:
		_flash.visible = false
		return
	var burst := maxf(1.0 - t / 0.9, 0.0) if state == "open" else 0.0
	var pulse := sin(_age * 8.0) * 0.6 + sin(_age * 13.0) * 0.4
	var h := (17.0 + pulse * 6.0 + burst * 19.0) * _px
	if state == "close":
		h *= maxf(1.0 - t / (CLOSE * 0.55), 0.0)
	for i in _column.size():
		var k := (i + 1.0) / _column.size()
		var b := _column[i]
		var r := (5.4 - k * 2.4 + (2.6 if i == 5 else 0.0) + sin(_age * 17.0 + i * 2.1) * 0.9) * _px
		b.visible = h > 2.0 * _px
		b.position = Vector3(sin(_age * 9.0 + i * 1.3) * k * 1.6 * _px, RIM - 1.04 + h * k, -0.08)
		b.scale = Vector3(r, maxf(h / 9.0, r * 0.7), r)
	for i in _drips.size():
		var age := fposmod(_age * 0.85 + i * 0.29, 1.0)
		var a := TAU * i / _drips.size() + 0.5
		var y := RIM + 0.08 - age * age * 1.0
		var half: float = _organs.head_radius(y, a)
		var d := _drips[i]
		d.visible = t > 0.25 and state == "open"
		d.position = Vector3(sin(a) * half, y - 1.0, cos(a) * half)
		d.scale = Vector3(1.7, 2.6 + age * 1.8, 1.7) * _px * (1.0 - smoothstep(0.85, 1.0, age))

	_flash.visible = state == "open" and t < 0.1
	_flash.position = _top() + Vector3(0, 1.0 * _px, 1.6)
	_flash.scale = Vector3.ONE * (11.0 - t * 60.0) * _px

	if state == "open":
		_drop_in -= dt
		while _drop_in <= 0.0:
			_drop_in += 0.012 if burst > 0.45 else 0.05 - pulse * 0.02
			var up := _rng.randf_range(100.0, 138.0) if burst > 0.45 else _rng.randf_range(30.0, 70.0)
			var vx := _rng.randf_range(-14.0, 30.0)
			var mi := _mesh(self, _ball, RED if _rng.randf() < 0.75 else LIT)
			_part(mi, _top() + Vector3(_rng.randf_range(-3, 3) * _px, h * (0.2 if burst > 0.45 else 0.9), _rng.randf_range(-0.4, 0.7)),
				Vector3(vx, up, 0) * _px, 230.0, 1.2, _rng.randf_range(1.3, 2.9) * _px)

	_cap.visible = state == "close" and t > CLOSE * 0.35
	if _cap.visible:
		var k := clampf((t - CLOSE * 0.35) / (CLOSE * 0.65), 0.0, 1.0)
		_cap.position = Vector3(0, (1.0 - k * k) * 24.0 * _px, 0)
		_cap.rotation.z = (1.0 - k) * 0.5
		_cap_landed = true

func _move(dt: float) -> void:
	var floor_y := -1.0
	for i in range(_parts.size() - 1, -1, -1):
		var p := _parts[i]
		var n: Node3D = p.node
		p.age += dt
		p.vel.y -= p.grav * dt
		if p.steam:
			p.vel.x *= 1.0 - 1.6 * dt
		n.position += p.vel * dt
		var r: float = p.size
		if p.steam:
			var k: float = p.age / p.life
			r *= (0.75 + k * 0.6) * (1.0 - smoothstep(0.7, 1.0, k))
		n.position.x = maxf(n.position.x, _home.x - 17.0 * _px + r)   # nothing crosses onto the liver and its froth
		if p.steam:
			n.position.x = minf(n.position.x, _home.x + 35.0 * _px - r)   # nor out of the picture
		n.scale = Vector3.ONE * r
		if p.turn != 0.0:
			n.rotation = Vector3(p.turn * 0.4, 0, p.turn) * p.age
		if p.age >= p.life or (p.vel.y < 0.0 and n.position.y < floor_y):
			n.queue_free()
			_parts.remove_at(i)
