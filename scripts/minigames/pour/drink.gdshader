// Drinks, glass, drops and marks of the pour views (kit.gd): unshaded vertex colours, snapped like everything in the hands
// (psx_held.gdshader). kit.gd makes the culled / see-through variants by replacing the words CULL and //ALPHA.
shader_type spatial;
render_mode unshaded, CULL;

uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 snap_res = vec2(320.0, 240.0);

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
}

void fragment() {
	vec4 c = vec4(pow(COLOR.rgb, vec3(2.2)), COLOR.a) * tint;   // the colours come in as they should look
	ALBEDO = c.rgb;
	//ALPHA
}
