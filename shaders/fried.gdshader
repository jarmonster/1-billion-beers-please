// "Deep fried" picture (scripts/fried.gd), kept mild: halo sharpening, crushed contrast, hot colours, and colours that smear
// in blocks like a JPEG saved too often. Works on the 320x240 pixel grid.
// jobs/phone.gd _build_hand rewrites this text for the hand: keep the `screen` sampler and the COLOR line in step with it. k: 0 (off) .. 1 (as designed) .. 2 (burnt).
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float k = 1.0;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

vec3 at(vec2 cell, vec2 px) {
	return texture(screen, (cell + 0.5) * px).rgb;
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 c = floor(SCREEN_UV / px);
	vec3 col = at(c, px);
	// halo sharpening on the brightness only
	float l = dot(col, LUMA);
	float around = 0.25 * (dot(at(c + vec2(1, 0), px), LUMA) + dot(at(c - vec2(1, 0), px), LUMA)
			+ dot(at(c + vec2(0, 1), px), LUMA) + dot(at(c - vec2(0, 1), px), LUMA));
	float sharp = l + clamp((l - around) * 0.75, -0.13, 0.13) * k;
	// colour from 4x4 blocks: bleeds over edges
	vec2 b = floor(c / 4.0) * 4.0;
	vec3 block = 0.25 * (at(b + vec2(0, 0), px) + at(b + vec2(3, 0), px) + at(b + vec2(0, 3), px) + at(b + vec2(3, 3), px));
	vec3 chroma = mix(col - l, block - dot(block, LUMA), 0.3 * min(k, 1.0));
	// contrast curve, a little lift so that dark rooms stay playable
	float y = clamp(sharp, 0.0, 1.0);
	y = mix(y, smoothstep(-0.07, 0.9, y), 0.4 * k);
	vec3 o = y + chroma * (1.0 + 0.45 * k);
	o *= mix(vec3(1.0), vec3(1.05, 1.0, 0.93), k);     // fried = a bit golden
	// coarse quantisation with a fixed grain
	float g = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
	o = mix(o, floor(o * 20.0 + 0.5 + g * 0.8) / 20.0, 0.6 * min(k, 1.0));
	COLOR = vec4(clamp(o, 0.0, 1.0), 1.0);
}
