// Drunk view (scripts/party/drunk_fx.gd): wobble, double vision, colour bleed and a soft vignette over the 320x240
// frame, sampled on the pixel grid so it stays PS1-blocky. k: 0 (sober) .. 1.
shader_type canvas_item;

uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
uniform float k = 0.0;

vec3 frame(vec2 uv, vec2 px) {
	return texture(screen, (floor(uv / px) + 0.5) * px).rgb;
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 uv = SCREEN_UV;
	uv.x += sin(uv.y * 17.0 + TIME * 2.3) * 0.008 * k;
	uv.y += sin(uv.x * 13.0 + TIME * 1.7) * 0.006 * k;
	vec2 bleed = vec2(0.007 * k, 0.0);
	vec3 col = vec3(frame(uv + bleed, px).r, frame(uv, px).g, frame(uv - bleed, px).b);
	vec2 twin = vec2(0.028 * sin(TIME * 0.9), 0.008 * cos(TIME * 1.3)) * k;
	col = mix(col, frame(uv + twin, px), 0.45 * smoothstep(0.0, 0.7, k));
	vec2 d = SCREEN_UV - 0.5;
	col *= 1.0 - k * 0.8 * smoothstep(0.12, 0.5, dot(d, d));
	COLOR = vec4(col, 1.0);
}
