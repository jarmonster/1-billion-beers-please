// Viewmodel variant of psx.gdshader: same snapping + lighting, no DEPTH write,
// depth compressed so it always draws in front of the world (reversed Z, near = 1).
shader_type spatial;
// Both sides drawn: snapping folds thin edges over, and a culled fold is a hole that shows the inside of a finger.
render_mode specular_disabled, diffuse_lambert, cull_disabled;

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec2 snap_res = vec2(160.0, 120.0);

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
}

void fragment() {
	ALBEDO = texture(tex, UV).rgb * tint;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;   // lit like the skin around it, not like an inside
	}
}
