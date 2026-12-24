// psx.gdshader for things in the player's hands: same snapping + affine warp, but OBJECT-space triplanar
// texturing (nothing swims while carried) and the viewmodel's compressed depth (draws over the world,
// still sorts against the arms). player.gd derives a transparent variant by replacing the ALPHA marker.
shader_type spatial;
render_mode specular_disabled, diffuse_lambert;

uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float density = 1.0;            // texture tiles per metre
uniform vec2 snap_res = vec2(320.0, 240.0);
uniform float affine_amount : hint_range(0.0, 1.0) = 0.3;
uniform float glow : hint_range(0.0, 1.0) = 0.0;   // 1 = unshaded (LEDs, ember)
uniform float alpha = 1.0;              // transparent variant only

varying vec2 uv_persp;
varying vec3 uv_affine;

void vertex() {
	vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 p = VERTEX * sc;
	vec3 n = abs(normalize(NORMAL / max(sc, vec3(0.0001))));
	vec2 uv;
	if (n.y >= n.x && n.y >= n.z) uv = p.xz;
	else if (n.x >= n.z) uv = vec2(p.z, -p.y);
	else uv = vec2(p.x, -p.y);
	uv *= density;

	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
	uv_persp = uv;
	uv_affine = vec3(uv * clip.w, clip.w);
}

void fragment() {
	vec2 aff = uv_affine.xy / uv_affine.z;
	vec3 c = texture(tex, mix(uv_persp, aff, affine_amount)).rgb * tint;
	ALBEDO = c * (1.0 - glow);
	EMISSION = c * glow;
	//ALPHA
}
