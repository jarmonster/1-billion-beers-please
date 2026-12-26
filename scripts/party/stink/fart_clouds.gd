# The bad aura: round, billowing puffs burst out of hands and sleeves, swell, roll upwards and fall apart.
# Each puff is a heap of seven soft balls. At the end some of them grow eyes and teeth before they are gone.
extends "res://scripts/party/stink/cloud_base.gd"

const MOST := 34
const PUFF := HEAD + "
varying vec2 px;
varying flat vec4 a;   // radius, seed, age 0..1, strength
varying flat vec2 b;   // skull, roll
varying flat vec2 mid;
void vertex() {
	a = vec4(MODEL_MATRIX[0].xyz, MODEL_MATRIX[1].x);
	b = MODEL_MATRIX[1].yz;
	mid = MODEL_MATRIX[3].xy;
	px = VERTEX.xy * a.x * 1.25;
	vec2 clip = (mid + px) / (VIEWPORT_SIZE * 0.5) - 1.0;
	VERTEX = in_view(clip, PROJECTION_MATRIX);
	NORMAL = vec3(0.0, 0.0, 1.0);
	POSITION = vec4(clip, MODEL_MATRIX[3].z, 1.0);
}
void fragment() {
	vec2 at = floor(SCREEN_UV * VIEWPORT_SIZE) + 0.5;
	vec2 q = (at - mid) / a.x;
	float d = bayer(at);
	q += (vec2(noise(q * 3.0 + a.y * 37.0 + t * 0.5), noise(q * 3.0 + a.y * 91.0 - t * 0.5)) - 0.5) * 0.22;
	vec3 n = vec3(0.0, 0.0, 0.05);
	float gap = 1.0;
	for (int i = 0; i < 7; i++) {
		float h = hash(vec2(float(i), floor(a.y * 97.0)));
		float ang = float(i) * 1.047 + b.y + h * 0.9;
		vec3 ball = i == 6 ? vec3(0.0, 0.0, 0.70) : vec3(cos(ang) * 0.48, sin(ang) * 0.44, 0.34 + 0.22 * h);
		vec2 o = (q - ball.xy) / ball.z;
		float in_it = max(1.0 - dot(o, o), 0.0);
		gap *= 1.0 - in_it * 0.85;
		n += vec3(o.x, -o.y, sqrt(in_it) * 0.8) * in_it * in_it * (i == 6 ? 0.5 : 1.0);   // the balls melt into each other
	}
	n = normalize(n);
	float thick = 1.0 - gap;
	if (thick <= 0.0) {
		discard;
	}
	float torn = noise(q * 2.6 + a.y * 13.0) * 0.75 + noise(q * 6.0 - a.y * 7.0) * 0.25;   // falls apart from its thin places
	float dens = smoothstep(0.05, 0.85, thick) - smoothstep(0.35, 1.0, a.z) * (torn * 1.5 + 0.1);
	float lit = dot(n, normalize(vec3(-0.35, 0.8, 0.45))) * 0.62 + 0.20 + (torn - 0.5) * 0.12;
	if (b.x > 0.0) {
		vec2 s = skull(q * 1.42 + vec2(0.0, 0.32));
		lit = mix(lit, max(lit, 0.62), s.x * b.x) - s.y * b.x * 0.8;
		dens = max(dens, max(s.x * 0.5, s.y) * b.x * 0.8);
	}
	float alpha = steps(clamp(dens, 0.0, 1.0) * a.w * free_view(at, VIEWPORT_SIZE.y), d);
	if (alpha <= 0.0) {
		discard;
	}
	vec3 col = tone(lit, d);
	NORMAL = n;
	ALBEDO = col;
	EMISSION = col * 0.14;
	ALPHA = alpha;
}"

var puffs: MultiMesh
var air: Array[Dictionary] = []   # {p, v, z, r, age, life, seed, roll, skull, k}
var _next := 0.4       # s to the next burst
var _left := 0         # puffs of this burst still to come
var _from := {}        # where it comes out
var _gap := 0.0
var _skull_in := 1.0

func _build() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	puffs = _many(quad, MOST, _mat(PUFF, 100))

func _clear() -> void:
	air.clear()

func _step(dt: float) -> void:
	_next -= dt
	_gap -= dt
	_skull_in -= dt * worst
	if _next <= 0.0:
		_next = lerpf(lerpf(1.25, 0.40, bad), 0.19, worst) * randf_range(0.75, 1.25)
		_left = 2 + int(bad * 1.5) + int(worst)
		var side := randi() % 2
		if not _arm_there(side):
			side = 1 - side
		_from = {"side": side, "at": Vector3(0.0, 0.012, [-0.09, -0.02, 0.05, 0.12].pick_random()), "to": randf_range(-0.9, 0.35)}
	if _left > 0 and _gap <= 0.0 and air.size() < MOST:
		_gap = 0.07
		_left -= 1
		if _arm_there(_from.side):
			_puff(_from.side, _from.at, _from.to)
	for i in range(air.size() - 1, -1, -1):
		var a := air[i]
		a.age += dt / a.life
		if a.age >= 1.0:
			air.remove_at(i)
			continue
		a.v = a.v.lerp(Vector2(sin(_t * 1.3 + a.seed * 20.0) * 7.0 + drag.x * 0.5, -a.up), 1.0 - exp(-3.6 * dt))
		a.p += a.v * dt + _carried(a.p, dt)
		a.roll += a.spin * dt
	for i in air.size():
		var a := air[i]
		var grown := 1.0 - pow(1.0 - a.age, 3.0)
		var k: float = a.k * minf(a.age / 0.12, 1.0)
		var face: float = 0.75 * a.skull * smoothstep(0.16, 0.36, a.age) * (1.0 - smoothstep(0.62, 0.86, a.age))
		puffs.set_instance_transform(i, Transform3D(Vector3(a.r * (0.34 + 0.66 * grown), a.seed, a.age), Vector3(k, face, a.roll * (1.0 - a.skull)),
			Vector3.ZERO, Vector3(a.p.x, a.p.y, a.z)))
	puffs.visible_instance_count = air.size()

func _puff(side: int, at: Vector3, to: float) -> void:
	var s := _spot(side, at)
	var out := -1.0 if side == 0 else 1.0
	var way := Vector2(out * to * -1.0 + randf_range(-0.3, 0.3), -1.0).normalized()
	var face := 0.0
	if worst > 0.3 and _skull_in <= 0.0:
		_skull_in = randf_range(1.1, 1.8)
		face = 1.0
	var a := {"p": Vector2(s.x, minf(s.y, H + 4.0)), "v": way * randf_range(60.0, 120.0), "up": randf_range(17.0, 30.0), "z": 0.899 if randf() < 0.6 else 0.985,
		"r": randf_range(0.75, 1.2) * (19.0 + 5.0 * bad + 8.0 * worst) * (1.0 + 0.12 * face), "age": 0.0, "life": randf_range(1.7, 2.5) + 0.5 * bad, "seed": randf(),
		"roll": randf() * TAU, "spin": randf_range(-0.9, 0.9), "skull": face, "k": 0.78 + 0.08 * bad + 0.08 * worst}
	var first := 0   # drawn in this order: the faces over the others
	while face == 0.0 and first < air.size() and air[first].skull == 0.0:
		first += 1
	air.insert(first if face == 0.0 else air.size(), a)

# After the clouds.
func _lure(i: int, side: int) -> Vector2:
	if randf() < 0.6 and not air.is_empty():
		var p: Vector2 = air.pick_random().p
		if (p.x < W * 0.5) == (side == 0) and absf(p.x - 160.0) > 45.0 and p.y > 70.0:
			return p + Vector2(randf_range(-16, 16), randf_range(-16, 16))
	return super(i, side)
