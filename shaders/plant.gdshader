// psx.gdshader for the plants (scripts/props/plants.gd), without what only walls need: the colours sit in the vertices
// (a quarter of them: bytes end at 1.0), and COLOR.a * 40 m is where grass folds into the ground (1.0: never).
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float density = 1.0;            // texture tiles per metre
uniform vec2 snap_res = vec2(320.0, 240.0);
uniform float affine_amount : hint_range(0.0, 1.0) = 0.3;

// the house's baked light (house_builder.gd light_up)
uniform float baked = 0.0;
uniform sampler2D bake : filter_linear, repeat_disable, hint_default_transparent;    // rgb = room light, a = indoors
uniform vec4 bake_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 floors = vec3(0.0, 3.0, 6.0);

varying vec2 uv_persp;
varying vec3 uv_affine;
varying vec4 room;                      // baked light at the corner, a = indoors
varying flat float spill;               // how much of it a face outside takes

const float BAYER[16] = { 0.03125, 0.53125, 0.15625, 0.65625, 0.78125, 0.28125, 0.90625, 0.40625,
	0.21875, 0.71875, 0.09375, 0.59375, 0.96875, 0.46875, 0.84375, 0.34375 };

float bayer(vec2 p) {
	ivec2 i = ivec2(p) & ivec2(3);
	return BAYER[i.y * 4 + i.x];
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (COLOR.a < 0.95) {
		float far = COLOR.a * 40.0;
		wp.y = mix(wp.y, MODEL_MATRIX[3].y - 0.05, smoothstep(far * 0.7, far, distance(wp.xz, CAMERA_POSITION_WORLD.xz)));
	}
	vec3 wd = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 wn = abs(wd);
	vec2 uv;
	if (wn.y >= wn.x && wn.y >= wn.z) uv = wp.xz;
	else if (wn.x >= wn.z) uv = vec2(wp.z, -wp.y);
	else uv = vec2(wp.x, -wp.y);
	uv *= density;
	if (baked > 0.5) {   // as in psx.gdshader, but per corner: plants have many
		vec3 q = wp + wd * vec3(0.26, 0.12, 0.26);
		float lvl = q.y < floors.y ? 0.0 : (q.y < floors.z ? 1.0 : 2.0);
		float hy = wp.y - floors[int(lvl)];
		vec2 buv = clamp((q.xz - bake_rect.xy) / bake_rect.zw, 0.004, 0.996);
		buv.x = (buv.x + lvl) / 3.0;
		vec4 b = textureLod(bake, buv, 0.0);
		float wall = 1.0 - wn.y;
		float v = 1.0 - wall * (0.42 * exp(-max(hy, 0.0) * 3.2) + (lvl < 1.5 ? 0.3 * exp(-max(2.8 - hy, 0.0) * 3.0) : 0.0));
		room = vec4(b.rgb * b.rgb * 1.6 * v, b.a);
		spill = wall > 0.5 ? 0.12 : 1.0;      // light spilling out of the windows
	}
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	// snap only for the perspective camera, not the orthographic sun-shadow pass
	if (clip.w > 0.05 && PROJECTION_MATRIX[3][3] < 0.5) clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	POSITION = clip;
	uv_persp = uv;
	uv_affine = vec3(uv * clip.w, clip.w);
}

void fragment() {
	vec2 uv = mix(uv_persp, uv_affine.xy / uv_affine.z, affine_amount);
	vec3 col = texture(tex, uv).rgb * COLOR.rgb * 4.0;
	if (baked > 0.5) {
		vec3 li = floor(room.rgb * 28.0 + bayer(FRAGCOORD.xy)) / 28.0;
		IRRADIANCE = vec4(li, room.a);
		EMISSION = col * li * (1.0 - room.a) * spill;
	}
	ALBEDO = col;
}

// Lambert in dithered steps, as in psx.gdshader
void light() {
	float k = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	k = floor(k * 22.0 + bayer(FRAGCOORD.xy)) / 22.0;
	DIFFUSE_LIGHT += k * LIGHT_COLOR / PI;
}
