// PS1-style material: vertex snapping (wobble), partial affine texture warp,
// nearest-filtered world-space (triplanar, dominant axis) texturing, dithered light steps, and the house's
// baked light (interior/bake.gd): a plan-view lightmap per floor that replaces the flat ambient indoors.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float density = 1.0;            // texture tiles per metre
uniform vec2 snap_res = vec2(320.0, 240.0);   // snap to the real 320x240 pixel grid
uniform float affine_amount : hint_range(0.0, 1.0) = 0.3;
uniform bool exact_depth = true;        // off for smooth-normal meshes (trees)
uniform vec2 decal = vec2(0.0);         // > 0: size (m) of a centred mesh that shows `tex` once over its local xy

// Baked light. Only materials handed out by house_builder.gd have `baked` = 1 (minigame sets and thumbnails do not).
uniform float baked = 0.0;
uniform float painted = 0.0;            // 1: walls take the room's paint colour
uniform float grime = 0.0;              // outside walls: dirt rising from the ground
uniform sampler2D bake : filter_linear, repeat_disable, hint_default_transparent;    // rgb = room light, a = indoors
uniform sampler2D paint : filter_linear, repeat_disable, hint_default_white;         // rgb = wall paint, a = 1 - dado
uniform vec4 bake_rect = vec4(0.0, 0.0, 1.0, 1.0);   // x, z origin and size (m) of one floor's tile
global uniform vec3 day_light;            // daylight in the rooms, 0 at night (scripts/acts/daylight.gd)
uniform vec3 floors = vec3(0.0, 3.0, 6.0);           // floor heights

varying vec2 uv_persp;
varying vec3 uv_affine;
varying vec3 wpos;
varying flat vec3 wnrm;

const float BAYER[16] = { 0.03125, 0.53125, 0.15625, 0.65625, 0.78125, 0.28125, 0.90625, 0.40625,
	0.21875, 0.71875, 0.09375, 0.59375, 0.96875, 0.46875, 0.84375, 0.34375 };

float bayer(vec2 p) {
	ivec2 i = ivec2(p) & ivec2(3);
	return BAYER[i.y * 4 + i.x];
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wd = normalize(mat3(MODEL_MATRIX) * NORMAL);
	vec3 wn = abs(wd);
	vec2 uv;
	if (wn.y >= wn.x && wn.y >= wn.z) uv = wp.xz;
	else if (wn.x >= wn.z) uv = vec2(wp.z, -wp.y);
	else uv = vec2(wp.x, -wp.y);
	uv *= density;
	if (decal.x > 0.0) uv = vec2(VERTEX.x, -VERTEX.y) / decal * 0.998 + 0.5;
	wpos = wp;
	wnrm = wd;

	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
	// snap only for the perspective camera, not the orthographic sun-shadow pass
	if (clip.w > 0.05 && PROJECTION_MATRIX[3][3] < 0.5) {
		vec2 at = round(clip.xy / clip.w * snap_res) / snap_res;
		clip.xy = at * clip.w;
		// Exact depth: snapping moves where a triangle is drawn, but each corner keeps the depth of the true (unsnapped) triangle plane
		// at the place it is moved to, so walls/floors that meet or overlap don't poke through each other. Depth is linear on the
		// screen, so all pixels between are right, too. Never write DEPTH in fragment() for this: it switches off the chip's
		// hidden surface removal, and every wall behind a wall is lit and painted (half of the whole frame time).
		if (exact_depth) {
			vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
			vec4 r = INV_PROJECTION_MATRIX * vec4(at, 1.0, 1.0);
			vec3 ray = r.xyz / r.w;
			float den = dot(n, ray);
			if (abs(den) > 0.02 * length(ray)) {
				float t = dot(n, (VIEW_MATRIX * vec4(wp, 1.0)).xyz) / den;
				if (t > 0.0) {
					vec4 c = PROJECTION_MATRIX * vec4(ray * t, 1.0);
					clip.z = c.z / c.w * clip.w;
				}
			}
		}
	}
	POSITION = clip;
	uv_persp = uv;
	uv_affine = vec3(uv * clip.w, clip.w);
}

void fragment() {
	vec2 aff = uv_affine.xy / uv_affine.z;
	vec2 uv = mix(uv_persp, aff, affine_amount);
	vec3 col = texture(tex, uv).rgb * tint;

	if (baked > 0.5) {
		float by = bayer(FRAGCOORD.xy);
		vec3 q = wpos + wnrm * vec3(0.26, 0.12, 0.26);   // step off the surface, into the room it faces
		float lvl = q.y < floors.y ? 0.0 : (q.y < floors.z ? 1.0 : 2.0);
		float hy = wpos.y - floors[int(lvl)];
		vec2 buv = clamp((q.xz - bake_rect.xy) / bake_rect.zw, 0.004, 0.996);
		buv.x = (buv.x + lvl) / 3.0;
		vec4 b = texture(bake, buv);
		float wall = 1.0 - abs(wnrm.y);
		if (painted > 0.5 && wall > 0.5) {
			vec4 p = texture(paint, buv);
			vec3 pc = p.rgb;
			if (p.a < 0.6 && hy < 1.12) pc *= hy > 1.06 ? vec3(0.3, 0.2, 0.14) : vec3(0.62, 0.45, 0.34);   // oil-paint dado + line
			col *= mix(vec3(1.0), pc, step(0.5, b.a));
		}
		if (grime > 0.0 && b.a < 0.5) {
			float g = clamp(1.0 - wpos.y * 0.9, 0.0, 1.0) * 0.5 + clamp(1.0 - abs(wpos.y - 5.8) * 1.2, 0.0, 1.0) * 0.22;
			col *= 1.0 - grime * floor(g * 6.0 + by) / 6.0;
		}
		// walls darken towards the floor and the ceiling, in dithered steps
		float v = 1.0 - wall * (0.42 * exp(-max(hy, 0.0) * 3.2) + (lvl < 1.5 ? 0.3 * exp(-max(2.8 - hy, 0.0) * 3.0) : 0.0));
		vec3 li = floor((b.rgb * b.rgb * 1.6 + day_light * b.a) * v * 28.0 + by) / 28.0;
		IRRADIANCE = vec4(li, b.a);
		EMISSION = col * li * (1.0 - b.a) * (wall > 0.5 ? 0.12 : 1.0);      // light spilling out of the windows
	}
	ALBEDO = col;
}

// Lambert in dithered steps: lamp pools fall off in visible bands instead of a smooth gradient.
void light() {
	float k = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	k = floor(k * 22.0 + bayer(FRAGCOORD.xy)) / 22.0;
	DIFFUSE_LIGHT += k * LIGHT_COLOR / PI;
}
