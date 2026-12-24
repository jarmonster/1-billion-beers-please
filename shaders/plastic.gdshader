// Thin black bin-bag plastic in the player's hand (scripts/hold/plastic.gd): flat facets, sharp creases and stepped, dithered
// highlights; without them a black bag is only a hole in the picture. Snapping and depth as in psx_held.gdshader.
shader_type spatial;
render_mode specular_disabled, diffuse_lambert, cull_disabled;

uniform vec3 tint : source_color = vec3(0.075, 0.077, 0.095);
uniform vec3 shine : source_color = vec3(0.62, 0.66, 0.76);
uniform float gloss = 1.0;
uniform float crease = 5.0;      // folds per turn round the bag
uniform vec2 snap_res = vec2(320.0, 240.0);

varying vec3 rest;

void vertex() {
	rest = vec3(cos(UV.x * TAU), sin(UV.x * TAU), UV.y * 4.0);   // sticks to the plastic while it moves
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
}

float hash(vec3 p) {
	p = fract(p * 0.3183 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	vec3 v = normalize(-VERTEX);
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	n *= sign(dot(n, v));
	vec3 q = rest * crease * vec3(0.5, 0.5, 0.32);
	n = normalize(n + 0.7 * (vec3(noise(q), noise(q + 19.0), noise(q + 41.0)) - 0.5));
	float s = pow(max(dot(n, normalize(normalize(vec3(-0.45, 0.85, 0.45)) + v)), 0.0), 14.0)
		+ 0.35 * pow(max(dot(n, normalize(normalize(vec3(0.9, 0.15, 0.3)) + v)), 0.0), 20.0)
		+ 0.45 * pow(max(dot(n, normalize(normalize(vec3(-0.75, 0.2, 0.5)) + v)), 0.0), 26.0)
		+ 0.16 * (1.0 - max(dot(n, v), 0.0));
	ivec2 d = ivec2(FRAGCOORD.xy) % 2;
	float bayer = float(abs(d.x - d.y) * 2 + d.y) * 0.25 + 0.125;
	s = floor(s * 4.0 + bayer) * 0.25;
	vec3 c = tint + shine * s * 0.5 * gloss;
	ALBEDO = FRONT_FACING ? c : tint * 0.45 + c * 0.12;
	NORMAL = n;
}
