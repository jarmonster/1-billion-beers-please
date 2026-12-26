# Exhaled smoke: one CPUParticles3D per puff (one draw call), its little clouds painted once (four of them, 16 x 16, dithered edges).
# puff() blows one and forgets it; dress() gives the same clouds to anybody's own particles.
extends RefCounted

const N := 16
const KINDS := 4
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

static var _quad: QuadMesh
static var _fade: Gradient
static var _grow: Curve

static func puff(world: Node, at: Vector3, dir: Vector3, amount := 9) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = 2.2
	p.explosiveness = 0.68
	p.randomness = 0.3
	p.local_coords = false
	p.direction = dir
	p.spread = 14.0
	p.initial_velocity_min = 0.22
	p.initial_velocity_max = 0.58
	p.damping_min = 0.30
	p.damping_max = 0.45
	p.gravity = Vector3(0.03, 0.09, 0.02)
	dress(p)
	p.emitting = true
	world.add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	return p

# Everything about the look: the clouds, how they grow, turn and thin out.
static func dress(p: CPUParticles3D, size := 1.0) -> void:
	p.mesh = mesh()
	p.color_ramp = _fade
	p.scale_amount_min = 0.75 * size
	p.scale_amount_max = 1.25 * size
	p.scale_amount_curve = _grow
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	p.anim_offset_min = 0.0
	p.anim_offset_max = 1.0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func mesh() -> QuadMesh:
	if _quad != null:
		return _quad
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var img := Image.create(N * KINDS, N, false, Image.FORMAT_RGBA8)
	for k in KINDS:
		var blobs := []
		for i in 6:
			var a := TAU * i / 6.0 + rng.randf_range(-0.4, 0.4)
			var d := rng.randf_range(1.5, 3.4)
			blobs.append(Vector3(cos(a) * d, sin(a) * d, rng.randf_range(2.6, 4.2)))
		for y in N:
			for x in N:
				var p := Vector2(x + 0.5 - N * 0.5, y + 0.5 - N * 0.5)
				var thick := 0.0
				for b: Vector3 in blobs:
					thick += pow(clampf(1.0 - p.distance_to(Vector2(b.x, b.y)) / (b.z + 1.2), 0.0, 1.0), 1.2) * 0.55
				thick = clampf(thick, 0.0, 1.0)
				var level := floorf(thick * 3.0 + (float(BAYER[(y % 4) * 4 + x % 4]) + 0.5) / 16.0) / 3.0   # three steps, dithered between them
				var g := 0.80 + 0.20 * thick
				img.set_pixel(k * N + x, y, Color(g, g, g, minf(level, 1.0)))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true   # (else they neither grow nor hide before their time)
	m.particles_anim_h_frames = KINDS
	m.particles_anim_v_frames = 1
	m.particles_anim_loop = false
	m.vertex_color_use_as_albedo = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.74, 0.74, 0.78, 0.40)
	_quad = QuadMesh.new()
	_quad.size = Vector2(0.15, 0.15)
	_quad.material = m
	_fade = Gradient.new()
	_fade.offsets = PackedFloat32Array([0.0, 0.25, 0.6, 1.0])
	_fade.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.42), Color(1, 1, 1, 0.0)])
	_grow = Curve.new()
	_grow.max_value = 2.0
	_grow.add_point(Vector2(0.0, 0.28))
	_grow.add_point(Vector2(0.35, 0.85))
	_grow.add_point(Vector2(1.0, 1.7))
	return _quad
