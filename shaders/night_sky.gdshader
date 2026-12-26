// Night sky: navy gradient, faint warm city glow at the horizon, stable hash stars, small moon.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.008, 0.012, 0.04);
uniform vec3 horizon_color : source_color = vec3(0.05, 0.075, 0.15);
uniform vec3 glow_color : source_color = vec3(0.28, 0.14, 0.07);
uniform vec3 ground_color : source_color = vec3(0.02, 0.03, 0.05);
uniform vec3 moon_dir = vec3(-0.369, 0.766, 0.527);   // towards the moon (= -forward of the moon light)
uniform float moon_size = 0.035;                        // angular radius, radians
uniform float star_scale = 46.0;                        // grid cells per unit direction (bigger = more, smaller stars)
uniform float star_density = 0.2;
uniform float night = 1.0;                              // 0 = day: no stars, no moon, green hills (scripts/acts/daylight.gd)

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	return vec3(hash13(p), hash13(p + 17.7), hash13(p + 41.3));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;
	vec3 col;
	if (up > 0.0) {
		col = mix(horizon_color, top_color, pow(clamp(up, 0.0, 1.0), 0.45));
		col += glow_color * pow(1.0 - up, 14.0) * 0.55;
	} else {
		col = mix(horizon_color, ground_color, clamp(-up * 6.0, 0.0, 1.0));
	}

	// stepped, dithered like a 15-bit sky (no smooth gradient)
	ivec2 bp = ivec2(FRAGCOORD.xy) & ivec2(3);
	float by = (float((bp.x ^ bp.y) * 4 + bp.y * 2 + bp.x) + 0.5) / 16.0;
	col = floor(sqrt(col) * 40.0 + fract(by)) / 40.0;
	col *= col;

	// stars: one candidate point per 3D grid cell; a star shows where the sky sphere passes
	// within a small radius of it, so the field is fixed in space (no shimmer).
	if (up > 0.03 && night > 0.0) {
		vec3 p = d * star_scale;
		vec3 cell = floor(p);
		float h = hash13(cell);
		if (h > 1.0 - star_density) {
			vec3 q = cell + 0.2 + 0.6 * hash33(cell + 3.1);
			float dist = length(p - q);
			float bright = fract(h * 91.7);
			float r = 0.12 + 0.12 * bright * bright;   // few bigger/brighter ones
			if (dist < r) {
				float b = 0.45 + 0.55 * bright;
				vec3 tint = mix(vec3(0.8, 0.88, 1.0), vec3(1.0, 0.92, 0.8), fract(h * 53.1));
				col = mix(col, tint * b, smoothstep(0.0, 0.15, up) * night);
			}
		}
	}

	// wooded hills round the town (photo bar_again), with a few lit houses
	float az = atan(d.x, d.z);
	float ridge = 0.085 + 0.03 * sin(az * 3.0 + 0.6) + 0.02 * sin(az * 7.0 + 2.0) + 0.006 * sin(az * 31.0);
	if (up < ridge) {
		col = mix(vec3(0.012, 0.02, 0.035), vec3(0.03, 0.035, 0.06), smoothstep(ridge - 0.1, ridge, up));
		if (night < 1.0) col = mix(mix(vec3(0.07, 0.11, 0.05), vec3(0.16, 0.22, 0.2), smoothstep(ridge - 0.1, ridge, up)), col, night);
		vec2 g = vec2(az * 60.0, up * 90.0);
		if (night > 0.3 && up > 0.01 && up < ridge - 0.015 && hash13(vec3(floor(g), 5.0)) > 0.94 && length(fract(g) - 0.5) < 0.24)
			col = vec3(0.75, 0.48, 0.2);
	}

	// moon
	float md = acos(clamp(dot(d, normalize(moon_dir)), -1.0, 1.0));
	if (night <= 0.0) {
	} else if (md < moon_size) {
		col = mix(col, vec3(0.92, 0.94, 1.0), night);
	} else {
		col += vec3(0.25, 0.3, 0.45) * exp(-(md - moon_size) * 18.0) * 0.35 * night;
	}
	COLOR = col;
}
