// Early-2000s character material (late PS1 / early PS2 look). The mesh is low-poly; clothes and hair are "painted" per
// texel from the rest-pose position, so they look like a small nearest-filtered hand-painted texture; the face comes
// from the pixel atlas of scripts/character/faces.gd. Shadows (under the chin, arms, hem, between the legs) are baked
// per vertex by shade(). PS1 vertex snapping and a partial affine warp are kept. UV.x carries the part id.
// extras.gd reuses this file: it swaps the vertex stage and turns the uniforms marked "per person" into varyings.
shader_type spatial;
render_mode specular_disabled, diffuse_lambert_wrap;

uniform vec2 snap_res = vec2(320.0, 240.0);
uniform float affine_amount : hint_range(0.0, 1.0) = 0.2;
// per person
uniform vec3 skin : source_color = vec3(0.86, 0.66, 0.52);
uniform vec3 hair : source_color = vec3(0.28, 0.17, 0.09);
uniform vec3 hair2 : source_color = vec3(0.28, 0.17, 0.09);   // tips / highlights
uniform vec3 eyes : source_color = vec3(0.3, 0.4, 0.5);
uniform vec3 top : source_color = vec3(0.5);        // shirt / jacket
uniform vec3 top2 : source_color = vec3(0.9);       // print, shirt underneath, yoke, long sleeves
uniform vec3 accent : source_color = vec3(0.7, 0.1, 0.1);  // tie, bands, stripes
uniform vec3 legs : source_color = vec3(0.2);
uniform vec3 shoes : source_color = vec3(0.1);
uniform vec3 hatc : source_color = vec3(0.1);
uniform float face_id = 0.0;
uniform float print_id = 0.0;   // tee: 0 plain, 1 lettering, 2 star, 3 stripes, 4 number, 5 ringer, 6 flames, 7 smiley
// per look
uniform vec3 sole : source_color = vec3(0.05);
uniform vec3 socks : source_color = vec3(0.85);     // socks / tights
uniform int top_style = 0;   // see templates.gd
uniform int leg_style = 0;
uniform int hair_style = 0;
uniform int hat = 0;
uniform int acc = 0;         // bits: 1 neck chain, 2 wristband, 4 watch, 8 belt buckle, 16 wallet chain, 32 earrings, 64 choker, 128 police kit
uniform float ghost = 0.0;   // 0 solid .. 1 invisible (ordered dither)
uniform float hem = 0.93;    // lower edge of the top (y)
uniform float sleeve = 0.0;  // lower edge of the short sleeve (y), 0 = long sleeves
uniform bool female = false;
uniform sampler2D faces : filter_nearest, repeat_disable;

// part ids (must match the enum in scripts/character/character.gd)
const int HEAD = 0;
const int HAIR = 1;
const int NECK = 2;
const int TORSO = 3;
const int UPPER_ARM = 4;
const int FOREARM = 5;
const int HAND = 6;
const int THIGH = 7;
const int SHIN = 8;
const int SHOE = 9;
const int SKIN = 10;
const int HAT = 11;
const int SKIRT = 12;

const int DIGIT[10] = {31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695};   // 3x5 bitmaps

varying vec3 lp;
varying vec3 ln;
varying vec4 lp_aff;   // xyz = rest position * w, w = clip w (gives screen-affine interpolation)
varying flat float part;
varying float ao;

float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }

// Baked light: darker below and between things, like vertex colours painted by hand.
float shade(vec3 p, vec3 n, int pt) {
	float ax = abs(p.x);
	float inner = max(-n.x * sign(p.x), 0.0);
	float k = 0.93 + 0.13 * n.y;
	if (pt == TORSO) {
		k *= 1.0 - 0.34 * smoothstep(0.45, 0.9, abs(n.x)) * smoothstep(0.98, 1.12, p.y) * (1.0 - smoothstep(1.39, 1.43, p.y));   // under the arms
		k *= mix(0.86, 1.04, smoothstep(0.95, 1.36, p.y));
		if (p.y < hem) k *= mix(1.0, 0.62, smoothstep(hem - 0.09, hem, p.y));     // the top throws a shadow on the belt
		if (n.z < -0.3) k *= 0.94;
		if (female && n.z > 0.3) k *= 1.0 - 0.2 * smoothstep(1.19, 1.235, p.y) * (1.0 - smoothstep(1.25, 1.30, p.y));
	} else if (pt == UPPER_ARM || pt == FOREARM) {
		k *= 1.0 - 0.34 * inner;
		k *= mix(0.88, 1.03, smoothstep(0.86, 1.36, p.y));
	} else if (pt == THIGH || pt == SHIN) {
		k *= 1.0 - 0.42 * inner;
		k *= 1.0 - 0.28 * smoothstep(0.76, 0.9, p.y);                             // crotch, under the hem
		k *= mix(0.74, 1.0, smoothstep(0.03, 0.24, p.y));
		if (n.z < -0.4) k *= 0.9;
	} else if (pt == NECK) {
		k *= mix(1.0, 0.6, smoothstep(1.49, 1.56, p.y));                          // under the jaw
	} else if (pt == HEAD) {
		k *= mix(0.72, 1.0, smoothstep(1.585, 1.64, p.y - n.y * 0.02));
		k *= 1.0 - 0.14 * smoothstep(0.5, 1.0, abs(n.x));
	} else if (pt == HAIR) {
		k *= mix(0.66, 1.06, smoothstep(1.62, 1.83, p.y));
	} else if (pt == SKIRT) {
		k *= mix(0.8, 1.0, smoothstep(0.68, 0.85, p.y));
	} else if (pt == SHOE) {
		k *= mix(0.8, 1.05, smoothstep(0.0, 0.06, p.y));
	}
	return k;
}

// a painted crease: shadow with a lit edge next to it
float fold(float s) {
	s = fract(s);
	return s < 0.2 ? 0.8 : (s < 0.42 ? 1.1 : 1.0);
}

// Creases: the cloth hangs from the chest and shoulders and bunches up at the waist.
float folds(vec3 q, vec3 n) {
	float k = 1.0;
	float ax = abs(q.x);
	if (q.y > 1.14 && q.y < 1.34 && ax > 0.07) k *= fold((q.y - 1.28 + ax * 1.1 + 0.02 * sin(q.x * 31.0)) / 0.1);   // drag lines from the armpits
	if (q.y > hem + 0.02 && q.y < hem + 0.15) k *= fold((q.y + ax * 0.35 + 0.02 * sin(q.x * 23.0 + q.z * 17.0)) / 0.066);
	if (n.z < -0.4 && ax < 0.008 && q.y < 1.42) k *= 0.88;                       // spine
	return k;
}

// Creases of a sleeve or a trouser leg around a joint at height y0.
float bend_folds(vec3 q, float y0, float span) {
	if (abs(q.y - y0) > span) return 1.0;
	return fold((q.y + 0.014 * sin(q.z * 45.0 + q.x * 25.0)) / 0.043);
}

bool digit(int d, vec2 p) {   // p in cells, 3 x 5, origin bottom left
	if (p.x < 0.0 || p.y < 0.0 || p.x >= 3.0 || p.y >= 5.0) return false;
	int bit = int(p.y) * 3 + 2 - int(p.x);
	return ((DIGIT[d] >> bit) & 1) == 1;
}

bool number(vec2 p, float cell) {   // two digits centred on p = 0
	int v = 10 + int(face_id) * 7 % 89;
	vec2 c = p / cell + vec2(3.5, 2.5);
	return digit(v / 10, c) || digit(v % 10, c - vec2(4.0, 0.0));
}

bool star(vec2 p, float r) {
	float a = atan(p.x, p.y);
	float w = abs(fract(a / TAU * 5.0 + 0.5) - 0.5) * 2.0;
	return length(p) < r * mix(1.0, 0.42, w);
}

vec3 pants(vec3 q, vec3 n) {
	if ((acc & 256) != 0 && ((q.y > 0.19 && q.y < 0.225) || (q.y > 0.26 && q.y < 0.295))) return vec3(0.62, 0.66, 0.6);   // rescue kit: reflective bands
	vec3 c = legs;
	float side = n.x * sign(q.x);
	bool leg = q.y < 0.86;
	if (leg_style == 6) {                                   // skirt over tights
		if (q.y < 0.715) return socks * (q.y < 0.1 ? 0.9 : 1.0);
		return c * 0.9;
	}
	if (leg_style == 1 || leg_style == 4 || leg_style == 5) {   // denim: washed-out thighs, seams, stacked hem
		float wash = smoothstep(0.35, 0.9, abs(n.z)) * smoothstep(0.46, 0.6, q.y) * (1.0 - smoothstep(0.76, 0.86, q.y));
		wash = max(wash, 0.6 * smoothstep(0.6, 1.0, n.z) * smoothstep(0.24, 0.36, q.y) * (1.0 - smoothstep(0.38, 0.5, q.y)));
		c = mix(c, c * 1.5 + vec3(0.07, 0.08, 0.09), floor(wash * 4.0) / 5.0);
		c *= 0.93 + 0.12 * hash(floor(q * 130.0));
		if (side > 0.8 && abs(q.z) < 0.006) c *= 0.68;
		if (n.z < -0.3 && q.y > 0.80 && q.y < 0.90 && abs(abs(q.x) - 0.085) < 0.043) {   // back pockets
			c *= 0.9;
			if (q.y < 0.81 || q.y > 0.89 || abs(abs(q.x) - 0.085) > 0.035) c = mix(c * 0.8, vec3(0.45, 0.26, 0.08), 0.3);
		}
	} else if (leg_style == 2) {                            // track pants: stripes down the side
		if (side > 0.5) {
			float z = abs(q.z);
			if (z > 0.008 && z < 0.024) c = accent;
		}
	} else if (leg_style == 3 || leg_style == 7) {          // cargo: patch pocket with a flap on the outer thigh
		if (side > 0.45 && abs(q.z) < 0.055 && q.y > 0.54 && q.y < 0.70) {
			c *= 1.1;
			if (abs(q.z) > 0.045 || q.y < 0.55) c = legs * 0.62;
			if (abs(q.y - 0.66) < 0.006) c = legs * 0.5;
			if (abs(q.z) < 0.006 && abs(q.y - 0.645) < 0.006) c = vec3(0.5, 0.46, 0.36);
		}
		if (n.z > 0.5 && abs(q.y - 0.47) < 0.006) c *= 0.75;
	} else if (n.z > 0.9 && leg) {
		c *= 1.12;                                          // pressed crease
	}
	if (leg_style == 7 && q.y < 0.41) {                     // three-quarter length, socks
		return q.y < 0.17 ? socks * (fract(q.y / 0.03) < 0.3 ? 0.85 : 1.0) : skin;
	}
	c *= bend_folds(q, 0.49, 0.07);
	if (leg_style != 2 || q.y < 0.12) c *= bend_folds(q, 0.10, leg_style == 4 || leg_style == 3 ? 0.10 : 0.055);
	if (q.y < 0.05) c *= 0.75;                              // frayed hem
	if (leg && q.y > 0.76 && n.z > 0.2) c *= fold((q.y - abs(q.x) * 0.9) / 0.06);   // hip creases
	if ((acc & 16) != 0 && q.x < 0.0 && side > 0.1 && n.z > -0.4) {                    // wallet chain, a hanging arc
		float zz = q.z + 0.01;
		if (abs(q.y - (0.70 + zz * zz * 32.0)) < 0.009) c = fract((q.z + q.y) / 0.02) < 0.5 ? vec3(0.72) : vec3(0.3);
	}
	return c;
}

vec3 waist(vec3 q, vec3 n) {                              // belt line
	if (q.y > 0.925 && q.y < 0.965) {
		if (n.z > 0.3 && abs(q.x) < ((acc & 8) != 0 ? 0.032 : 0.016)) return (acc & 8) != 0 ? vec3(0.75, 0.68, 0.45) : vec3(0.55);
		return leg_style == 2 ? legs * 0.8 : vec3(0.07, 0.05, 0.045);
	}
	if (n.z > 0.5 && abs(q.x) < 0.006) return pants(q, n) * 0.65;   // fly
	return pants(q, n);
}

vec3 face(vec3 q, vec3 n) {
	float ax = abs(q.x);
	if (hair_style != 1) {                                  // painted hairline (under the hair shell)
		float line = mix(1.645, 1.795, smoothstep(-0.07, 0.05, q.z));
		if (ax > 0.055 && q.z > -0.005 && q.z < 0.03) line = 1.705;   // sideburns
		if (q.y > line) return hair_style == 3 ? mix(skin, hair, 0.72) * (0.92 + 0.16 * hash(q)) : hair * 0.7;
	}
	if ((acc & 32) != 0 && q.y < 1.69 && q.y > 1.674 && ax > 0.066 && abs(q.z) < 0.02) return vec3(0.85, 0.7, 0.3);
	if (q.z < -0.01) return skin;
	int code = 0;
	int r = int((1.765 - q.y) / 0.005);
	if (r >= 0 && r < 36) {
		int c = clamp(int(floor(q.x / 0.005)), -16, 15);
		if (q.z < 0.035) c = q.x < 0.0 ? -16 : 15;
		code = int(texelFetch(faces, ivec2(int(face_id + 0.5) * 32 + 16 + c, r), 0).r * 255.0 + 0.5);
	}
	vec3 brow = mix(hair, vec3(0.05, 0.03, 0.02), 0.5);
	if (code == 1) return skin * vec3(0.82, 0.76, 0.74);
	if (code == 2) return skin * vec3(0.6, 0.5, 0.47);
	if (code == 3) return min(skin * 1.13, vec3(1.0));
	if (code == 4) return skin * vec3(1.05, 0.82, 0.8);
	if (code == 5) return brow;
	if (code == 6) return vec3(0.82, 0.80, 0.76);
	if (code == 7) return eyes;
	if (code == 8) return vec3(0.022, 0.014, 0.014);
	if (code == 9) return female ? mix(skin * vec3(0.72, 0.3, 0.3), vec3(0.42, 0.05, 0.08), 0.45) : skin * vec3(0.66, 0.44, 0.4);
	if (code == 10) return female ? mix(skin * vec3(0.95, 0.42, 0.42), vec3(0.6, 0.1, 0.14), 0.4) : skin * vec3(0.86, 0.62, 0.57);
	if (code == 11) return mix(skin, brow, 0.33);
	if (code == 12) return mix(hair * 0.75, skin, 0.12) * (0.85 + 0.3 * hash(q));
	if (code == 13) return vec3(0.03);
	if (code == 14) return mix(vec3(0.24, 0.1, 0.03), vec3(0.03, 0.02, 0.03), smoothstep(1.70, 1.725, q.y));
	if (code == 15) return mix(skin, accent, 0.3) * 0.8;
	if (code == 16) return vec3(0.84, 0.81, 0.74);
	if (code == 17) return skin * vec3(0.4, 0.33, 0.36);
	return skin;
}

bool chain(vec3 q, float y0, float curve) { return q.z > 0.0 && abs(q.y - (y0 + q.x * q.x * curve)) < 0.006; }

vec3 neck(vec3 q, vec3 n) {
	if (top_style == 1 && q.y < 1.525) return top2;                     // shirt collar
	if (top_style == 2 && q.y < 1.55) return top * (fract(q.x * 50.0) < 0.5 ? 0.78 : 0.95);  // roll neck
	if ((top_style == 5 || top_style == 6 || top_style == 7) && q.y < 1.525) {   // open collar with a skin V
		if (n.z > 0.3 && abs(q.x) < (q.y - 1.43) * 0.5) return skin * 0.9;
		return (top_style == 7 ? accent : top) * (q.y > 1.512 ? 1.05 : 0.85);
	}
	if (top_style == 3 && q.y < 1.525) return abs(q.x) < 0.008 && n.z > 0.5 ? skin * 0.8 : (q.y > 1.505 ? accent : top);
	if (top_style == 11 && q.y < 1.525) return top * 0.8;
	if ((acc & 64) != 0 && q.y > 1.515 && q.y < 1.53) return n.z > 0.95 ? vec3(0.7) : vec3(0.03);   // choker
	return skin;
}

vec3 plaid(vec3 q, vec3 n) {                              // bold check
	float u = abs(n.x) > 0.6 ? q.z : q.x;
	bool bx = fract(u / 0.07 + 0.15) < 0.36;
	bool by = fract(q.y / 0.07) < 0.36;
	vec3 c = top;
	if (bx || by) c = mix(top, top2, 0.5);
	if (bx && by) c = top2;
	if (fract(u / 0.07 + 0.65) < 0.1 || fract(q.y / 0.07 + 0.5) < 0.1) c = mix(c, accent, 0.45);
	return c;
}

vec3 tee(vec3 q, vec3 n, vec3 base) {                     // t-shirt with a chest print
	vec3 c = base;
	float ax = abs(q.x);
	bool front = n.z > 0.3;
	int p = int(print_id + 0.5);
	vec2 m = vec2(q.x, q.y - 1.285);
	if (p == 1 && front && ax < 0.085) {                    // two lines of chunky lettering
		if (abs(m.y) < 0.022 && hash(vec3(floor((q.x + 0.1) / 0.01), floor(q.y / 0.015), 3.0 + face_id)) > 0.3
			&& fract((q.x + 0.085) / 0.034) > 0.24) c = top2;
		else if (abs(m.y + 0.045) < 0.008 && ax < 0.06 && fract(q.x / 0.017) > 0.3) c = accent;
	} else if (p == 2 && front) {
		if (star(m, 0.075)) c = accent;
		if (star(m, 0.05)) c = top2;
	} else if (p == 3) {
		if (abs(m.y) < 0.018) c = top2;
		else if (abs(m.y) < 0.042) c = accent;
	} else if (p == 4 && front) {
		if (number(m, 0.021)) c = top2;
	} else if (p == 6) {                                    // flames licking up from the hem
		float f = hem + 0.05 + 0.13 * abs(fract((q.x + q.z) / 0.075) * 2.0 - 1.0) * (0.6 + 0.4 * sin(q.x * 40.0));
		if (q.y < f - 0.045) c = accent;
		else if (q.y < f) c = top2;
	} else if (p == 7 && front) {
		float r = length(m);
		if (r < 0.06) c = accent;
		if (r > 0.052 && r < 0.06) c = accent * 0.3;
		if (abs(ax - 0.02) < 0.007 && m.y > 0.005 && m.y < 0.03) c = vec3(0.03);
		if (m.y < -0.008 && abs(r - 0.036) < 0.006) c = vec3(0.03);
	}
	if (front && q.y > 1.455 - 0.02 * step(ax, 0.04) && q.y > 1.40 + ax * 1.0 && ax < 0.075) c = p == 5 ? accent : c * 0.8;   // neck band
	if (q.y > 1.48 || (q.y > 1.465 && !front)) c = p == 5 ? accent : base * 0.8;
	if (q.y < hem + 0.012) c *= 0.75;
	return c;
}

vec3 hoodie(vec3 q, vec3 n) {
	float ax = abs(q.x);
	bool front = n.z > 0.3;
	vec3 c = top;
	if (front && abs(ax - 0.03) < 0.006 && q.y > 1.32 && q.y < 1.45) return accent * (q.y < 1.34 ? 0.6 : 1.0);  // drawstrings
	if (q.y > 1.44) {                                       // hood
		if (dot(n.xz, q.xz) < 0.0 || (n.y > 0.5 && q.y > 1.52)) return accent * 0.55;
		if (front && q.y > 1.46 && ax < 0.04) return top * 0.5;
		if (n.z < -0.3 && ax < 0.006) c = top * 0.6;
		return c;
	}
	if (q.y < hem + 0.045) return top * (fract(q.x * 45.0) < 0.5 ? 0.66 : 0.84);   // ribbed hem
	if (front && q.y < hem + 0.19) {                              // kangaroo pocket
		float w = 0.085 + (hem + 0.19 - q.y) * 0.25;
		if (ax < w) {
			c *= 1.06;
			if (ax > w - 0.012 || q.y > hem + 0.178) c = top * 0.58;
		}
	}
	int p = int(print_id + 0.5);
	if (p != 0 && front && ax < 0.10 && q.y > 1.24 && q.y < 1.31) {   // college lettering
		if (hash(vec3(floor((q.x + 0.1) / 0.013), floor(q.y / 0.018), face_id)) > 0.35 && fract((q.x + 0.1) / 0.039) > 0.26) c = accent;
	}
	return c;
}

vec3 torso(vec3 q, vec3 n) {
	float ax = abs(q.x);
	bool front = n.z > 0.3;
	vec3 c = top;
	if ((acc & 256) != 0 && q.y > 1.13 && q.y < 1.18) return vec3(0.62, 0.66, 0.6);
	if ((acc & 128) != 0) {                                 // police: duty belt, badge, name tag, epaulettes
		if (q.y > 0.945 && q.y < 1.0) {
			if (front && ax < 0.024 && q.y > 0.955 && q.y < 0.99) return vec3(0.55, 0.57, 0.6);
			return ax > 0.075 && fract(q.x / 0.07) < 0.55 && q.y < 0.99 ? vec3(0.05) : vec3(0.012);
		}
		if (front && star(vec2(q.x - 0.085, q.y - 1.325), 0.038)) return vec3(0.85, 0.72, 0.3);
		if (front && q.x > -0.12 && q.x < -0.05 && abs(q.y - 1.325) < 0.011) return vec3(0.6);
		if (q.y > 1.415 && ax > 0.095) return abs(ax - 0.135) < 0.008 ? vec3(0.6) : vec3(0.015);
	}
	if (top_style == 1) {                                   // suit jacket over shirt and tie
		float v = (q.y - 1.17) * 0.24;                      // half-width of the V opening
		if (front && q.y > 1.17 && ax < v) {
			if (ax < (q.y > 1.43 ? 0.02 : 0.013)) return accent * (q.y > 1.43 ? 0.8 : 1.0);
			return top2;
		}
		if (front && q.y > 1.17 && ax < v + 0.022) c *= 0.78;                         // lapels
		else if (front && q.y < 0.96 && ax < (0.96 - q.y) * 0.4) return pants(q, n);  // opening
		else if (front && ax < 0.005) c *= 0.6;
		if (front && ax < 0.012 && (abs(q.y - 1.1) < 0.008 || abs(q.y - 1.02) < 0.008)) c = vec3(0.06);
		if (front && ax > 0.075 && ax < 0.145 && q.y > 0.985 && q.y < 0.998) c *= 0.7;  // pockets
	} else if (top_style == 10 && q.y < hem) {              // bare midriff between the crop top and low-rise trousers
		if (q.y < 0.965) return waist(q, n);
		c = skin;
		if (front && ax < 0.006 && abs(q.y - 1.015) < 0.009) c *= 0.55;
		if (front && ax < 0.006 && q.y > 1.03) c *= 0.88;
		if (q.y > hem - 0.02) c *= 0.7;
		return c;
	} else if (q.y < hem) {
		return waist(q, n);
	} else if (top_style == 0 || top_style == 12) {
		c = tee(q, n, top);
	} else if (top_style == 2) {                            // turtleneck: zigzag chest band
		if (q.y < hem + 0.04) c *= fract(q.x * 45.0) < 0.5 ? 0.7 : 0.88;
		if (q.y > 1.24 && q.y < 1.37) {
			c = accent;
			float zz = 1.305 + 0.028 * (abs(fract(q.x * 15.0 + q.z * 15.0) * 2.0 - 1.0) * 2.0 - 1.0);
			if (abs(q.y - zz) < 0.014) c = top2;
		}
	} else if (top_style == 4) {
		c = hoodie(q, n);
	} else if (top_style == 5) {                            // flannel, buttoned
		if (front && q.y > 1.42 && ax < (q.y - 1.42) * 0.5) return skin * 0.9;
		c = plaid(q, n);
		if (front && ax < 0.014) c = top * 0.85;
		if (front && ax < 0.006 && abs(fract(q.y / 0.08) - 0.5) < 0.09) c = vec3(0.8);
		if (q.y < hem + 0.012) c *= 0.7;
	} else if (top_style == 6) {                            // open short-sleeved shirt over a tee
		float open = 0.045 + 0.02 * smoothstep(1.3, 1.0, q.y) + max(q.y - 1.40, 0.0) * 0.2;
		if (front && ax < open) {
			c = q.y > 1.47 - 0.6 * max(0.045 - ax, 0.0) ? skin * 0.9 : accent;
			if (ax > open - 0.012) c *= 0.55;
			return c * folds(q, n);
		}
		if (print_id > 3.5) c = plaid(q, n);                // checked, or a bright two-tone pattern
		else if (print_id > 1.5) { if (hash(floor(vec3(q.x + q.z, q.y, 0.0) / 0.034)) > 0.62) c = top2; }
		else if (fract((q.x + q.z) / 0.05) < 0.2) c = top2;
		if (front && ax < open + 0.014) c = top * 0.85;
		if (q.y < hem + 0.012) c *= 0.7;
	} else if (top_style == 7) {                            // polo: contrast collar, block stripes
		if (front && q.y > 1.43 && ax < (q.y - 1.42) * 0.5) return skin * 0.9;
		if (print_id > 3.5) { if (fract(q.y / 0.085) < 0.42) c = top2; }
		else if (print_id > 1.5) { if (q.y > 1.20 && q.y < 1.30) c = q.y > 1.215 && q.y < 1.285 ? top2 : accent; }
		if (front && ax < 0.012 && q.y > 1.33) c = top * 0.8;
		if (front && ax < 0.005 && abs(fract(q.y / 0.04) - 0.5) < 0.14 && q.y > 1.33) c = vec3(0.85);
		if (q.y < hem + 0.012) c *= 0.75;
	} else if (top_style == 8) {                            // football shirt: panels, chest stripe, number front and back
		if (abs(n.x) > 0.75) c = top2;
		if (print_id > 3.5 && fract(q.x / 0.08 + 0.25) < 0.5 && abs(n.x) < 0.75) c = top2;
		else if (print_id > 1.5 && print_id < 3.5 && front && abs(q.y - 1.2 - q.x * 0.6) < 0.035) c = top2;      // sash
		if (n.z < -0.3 && number(vec2(-q.x, q.y - 1.24), 0.027)) c = accent;
		if (front && number(vec2(q.x - 0.06, q.y - 1.35), 0.009)) c = accent;
		if (front && q.y > 1.44 && ax < (q.y - 1.43) * 0.9) return skin * 0.9;
		if (front && q.y > 1.42 && ax < (q.y - 1.41) * 0.9) c = accent;
		if (q.y < hem + 0.014) c = accent * 0.8;
	} else if (top_style == 9) {                            // tank top: straps, scooped neck
		float neckline = 1.375 + smoothstep(0.02, 0.085, ax) * 0.10;
		if (!front) neckline = 1.40 + smoothstep(0.02, 0.085, ax) * 0.08;
		bool strap = ax > 0.075 && ax < 0.112;
		if ((q.y > neckline && !strap) || ax > (q.y > 1.37 ? 0.112 : 0.4)) {
			if (front && q.y > 1.43 && abs(q.y - 1.445 - ax * 0.12) < 0.005 && ax > 0.02) return skin * 0.8;   // collar bones
			c = skin;
			if ((acc & 1) != 0 && chain(q, 1.42, 9.0)) c = vec3(0.85, 0.7, 0.32);
			return c;
		}
		if (q.y > neckline - 0.013) c = accent;
		else if (print_id > 3.5 && front && star(vec2(q.x, q.y - 1.26), 0.05)) c = top2;
		else if (print_id > 1.5 && print_id < 3.5 && fract(q.y / 0.045) < 0.35) c = top2;
		if (q.y < hem + 0.012) c *= 0.75;
	} else if (top_style == 10) {                           // crop top
		if (front && q.y > 1.42 + ax * 0.45) {
			c = skin;
			if ((acc & 1) != 0 && chain(q, 1.44, 9.0)) c = vec3(0.85, 0.7, 0.32);
			return c;
		}
		if (front && q.y > 1.408 + ax * 0.45) c = accent;
		if (print_id > 3.5 && front && number(vec2(q.x, q.y - 1.28), 0.017)) c = top2;
		else if (print_id > 1.5 && print_id < 3.5 && front && star(vec2(q.x, q.y - 1.28), 0.055)) c = top2;
		if (q.y < hem + 0.016) c = accent;
	} else if (top_style == 11) {                           // quilted body warmer
		float s = fract((q.y - 0.02) / 0.075);
		c = top * (s < 0.13 ? 0.5 : mix(1.12, 0.84, s));
		if (front && ax < 0.008) c = vec3(0.6);
		if (q.y > 1.40 && front && ax < (q.y - 1.40) * 0.6) c = top2;
		if (abs(q.y - 1.325) < 0.03) c = mix(c, accent, 0.9);
		return c;
	} else {                                                // 3, track jacket: yoke, zip, hem band
		if (q.y > 1.335) c = top2;
		if (abs(q.y - 1.335) < 0.009) c = accent;
		if (front && abs(q.x - 0.075) < 0.012 && abs(q.y - 1.29) < 0.012) c = accent;
		if (front && ax < 0.006) c = vec3(0.75);
		if (q.y < hem + 0.035) c = top * (fract(q.x * 45.0) < 0.5 ? 0.6 : 0.78);
		if (front && ax > 0.09 && ax < 0.10 + (1.10 - q.y) * 0.3 && ax > 0.09 + (1.10 - q.y) * 0.3 && q.y > 1.0 && q.y < 1.10) c *= 0.5;   // pocket
	}
	if ((acc & 1) != 0 && chain(q, 1.37, 11.0) && ax < 0.085) c = fract(q.x / 0.02) < 0.5 ? vec3(0.9, 0.76, 0.36) : vec3(0.5, 0.38, 0.12);
	return c * folds(q, n);
}

vec3 arm(vec3 q, vec3 n, bool upper) {
	vec3 c = top;
	float out_side = n.x * sign(q.x);
	if ((acc & 128) != 0 && upper && out_side > 0.5 && abs(q.y - 1.29) < 0.04 && abs(q.z + 0.008) < 0.032) {   // shoulder patch
		return abs(q.y - 1.29) < 0.022 && abs(q.z + 0.008) < 0.015 ? vec3(0.6) : vec3(0.8, 0.66, 0.2);
	}
	if ((acc & 256) != 0 && !upper && q.y > 0.93 && q.y < 0.965) return vec3(0.62, 0.66, 0.6);
	if (sleeve > 0.0 && (!upper || q.y < sleeve)) {         // below a short sleeve
		if (top_style != 12) {
			c = skin;
			if (upper && q.y > sleeve - 0.02) c *= 0.72;
			if (!upper && q.y < 0.915 && q.y > 0.878 && ((acc & 2) != 0) && q.x > 0.0) return mod(floor(q.y / 0.012), 3.0) < 1.0 ? vec3(0.9) : accent;
			if (!upper && q.y < 0.90 && q.y > 0.882 && ((acc & 4) != 0) && q.x < 0.0) return out_side > 0.6 ? vec3(0.7) : vec3(0.05);
			if (!upper && abs(q.y - 1.10) < 0.01 && n.z < -0.4) c *= 0.85;   // elbow
			return c;
		}
		c = top2;
		if (upper && q.y > sleeve - 0.02) c *= 0.65;
		if (!upper && q.y < 0.885) c *= 0.75;
		return c * bend_folds(q, 1.115, 0.09);
	}
	if (top_style == 1) {
		if (q.y < 0.9) c = top2;                            // shirt cuff
	} else if (top_style == 2 || top_style == 4) {
		if (q.y < 0.92) c *= fract(q.z * 45.0) < 0.5 ? 0.66 : 0.84;
	} else if (top_style == 3) {
		if (upper && q.y > 1.335) c = top2;
		if (out_side > 0.45) {
			float z = abs(q.z + 0.008);
			if (z > 0.008 && z < 0.022) c = accent;
		}
		if (q.y < 0.905) c = top * 0.65;
	} else if (top_style == 5) {
		c = plaid(q, n);
		if (q.y < 0.92) c = top * (q.y < 0.905 ? 0.7 : 0.85);
	} else if (top_style == 6) {
		if (print_id > 3.5) c = plaid(q, n);
		else if (print_id > 1.5) { if (hash(floor(vec3(q.x + q.z, q.y, 0.0) / 0.034)) > 0.62) c = top2; }
		else if (fract((q.x + q.z) / 0.05) < 0.2) c = top2;
	} else if (top_style == 8) {
		if (out_side > 0.5 && abs(q.z + 0.006) < 0.018) c = top2;
	} else if (top_style == 11) {
		c = q.y < 0.90 ? top2 * 0.7 : top2;
	} else if (top_style == 7 && print_id > 3.5 && fract(q.y / 0.085) < 0.42) {
		c = top2;
	} else if (top_style == 0 && print_id > 2.5 && print_id < 3.5) {
		if (abs(q.y - 1.285) < 0.018) c = top2;
	}
	if (sleeve > 0.0) {
		if (q.y < sleeve + 0.016) {
			bool trim = top_style == 7 || top_style == 8 || top_style == 10 || ((top_style == 0 || top_style == 12) && print_id > 4.5 && print_id < 5.5);
			c = trim ? accent : c * 0.75;
		}
		c *= bend_folds(q, sleeve + 0.05, 0.03);
	} else {
		c *= bend_folds(q, 1.115, 0.10) * bend_folds(q, 0.93, 0.035);
	}
	return c;
}

vec3 hand(vec3 q, vec3 n) {
	vec3 c = (acc & 256) != 0 ? vec3(0.02, 0.09, 0.2) : skin;   // gloves
	if (q.y < 0.785 && abs(n.x) > 0.4 && fract((q.z - 0.012) * 45.0) < 0.3) c *= 0.72;  // finger gaps
	return c;
}

vec3 shoe(vec3 q, vec3 n) {
	if (q.y < 0.024) return q.y < 0.009 ? sole * 0.6 : sole;
	vec3 c = shoes;
	if (abs(n.x) > 0.5 && q.z > -0.02 && q.z < 0.09 && abs(q.y - 0.045 + (q.z - 0.03) * 0.35) < 0.008) c = accent;  // side flash
	if (n.y > 0.5 && q.z > 0.03 && q.z < 0.12) c = fract(q.z * 50.0) < 0.45 ? min(sole * 1.1, vec3(1.0)) : c * 0.7;       // laces
	if (q.z > 0.15) c *= 0.85;                                                                // toe cap
	if (q.z < -0.045) c = mix(c, accent, 0.6);                                                // heel tab
	return c;
}

vec3 hair_shell(vec3 q, vec3 n) {
	vec3 d = q - vec3(0.0, 1.72, -0.01);
	float around = floor(atan(d.x, d.z) * 9.0);            // strands run down from the crown
	float lock = hash(vec3(around, floor(q.y / 0.045 + hash(vec3(around, 1.0, 0.0)) * 3.0), 0.0));
	vec3 c = hair * (0.78 + 0.32 * lock);
	if (hair_style == 5 || hair_style == 11) {              // gelled: dyed tips
		if (q.y > 1.808 + 0.012 * lock) c = hair2 * (0.8 + 0.3 * lock);
	} else if (hair_style == 8) {                           // curls
		c = hair * (0.6 + 0.65 * hash(floor(q / 0.016)));
	} else {
		if (lock > 0.72) c = mix(c, hair2, 0.5);            // highlights
		float ring = q.y - 1.80 - 0.012 * sin(around * 2.4);
		if (abs(ring) < 0.011) c = c * 1.35 + 0.03;         // shine
	}
	if (hair_style == 2 || hair_style == 6 || hair_style == 9) {   // parting
		float px = hair_style == 9 ? 0.03 : 0.0;
		if (abs(q.x - px) < 0.005 && n.y > 0.3 && q.z > -0.05) c = mix(hair, skin, 0.4) * 0.7;
	}
	if ((hair_style == 4 || hair_style == 10) && abs(q.x) < 0.03 && q.z < -0.09 && abs(q.y - 1.775) < 0.009) return accent;  // hair tie
	if (dot(n, d) < -0.02 && q.y < 1.72) c *= 0.4;         // inside of the shell
	return c;
}

vec3 hat_paint(vec3 q, vec3 n) {
	vec3 c = hatc;
	float a = atan(q.x, q.z + 0.01);
	if (hat == 1 || hat == 2) {                             // cap: panels, button, badge
		if (abs(fract(a / TAU * 6.0) - 0.5) > 0.47) c *= 0.7;
		if (q.y > 1.892) c *= 0.7;
		float f = hat == 1 ? 1.0 : -1.0;
		if (q.z * f > 0.12) c = accent * (n.y < 0.0 ? 0.45 : 1.0);           // peak
		else if (hat == 1 && abs(q.x) < 0.024 && q.z > 0.0 && abs(q.y - 1.835) < 0.017) c = accent;
		if (hat == 2 && q.z > 0.03 && q.y > 1.79 && length(vec2(q.x, (q.y - 1.79) * 1.1)) < 0.043) return hair * 0.8;   // opening above the strap
		if (hat == 1 && q.z < -0.04 && q.y > 1.762 && length(vec2(q.x, (q.y - 1.762) * 1.1)) < 0.038) return hair * 0.8;
		if (hat == 2 && q.z > 0.05 && q.y < 1.785) c *= 0.7;
	} else if (hat == 3) {                                  // bucket: stitched brim, band
		if (q.y < 1.80 && fract(q.y / 0.014) < 0.35) c *= 0.8;
		if (abs(q.y - 1.812) < 0.009) c = accent;
		if (n.y < -0.1) c *= 0.55;
	} else if (hat == 4) {                                  // beanie: ribs, turn-up with a stripe
		c *= fract(a * 5.0) < 0.35 ? 0.76 : 1.0;
		if (q.y < 1.80) c = hatc * (fract(a * 5.0) < 0.35 ? 0.62 : 0.85);
		else if (abs(q.y - 1.835) < 0.011) c = accent;
	} else if (hat == 6) {                                  // police peaked cap: black band and peak, silver badge
		if (q.z > 0.11 && q.y < 1.806) return vec3(0.015) + (n.y > 0.5 ? 0.02 : 0.0);
		if (abs(q.y - 1.826) < 0.013) c = vec3(0.012);
		if (q.z > 0.08 && abs(q.x) < 0.022 && abs(q.y - 1.85) < 0.02) c = vec3(0.7, 0.72, 0.76);
	} else {                                                // bandana: paisley dots
		vec2 g = vec2(a * 0.09, q.y) / 0.024;
		if (length(fract(g) - 0.5) < 0.27) c = accent;
		if (q.y < 1.795 && fract(a * 7.0) < 0.2) c *= 0.7;
	}
	return c;
}

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	part = UV.x;
	ao = shade(VERTEX, NORMAL, int(UV.x + 0.5));
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// snap only for the perspective camera, not the orthographic sun-shadow pass
	if (clip.w > 0.05 && PROJECTION_MATRIX[3][3] < 0.5) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	POSITION = clip;
	lp_aff = vec4(VERTEX * clip.w, clip.w);
}

void fragment() {
#ifdef GHOST   // character.gd ghost_shader(): a discard, even one never reached, makes the chip paint people who stand behind others
	if (ghost > 0.0) {
		const float BAYER[16] = {0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0};
		ivec2 g = ivec2(FRAGCOORD.xy) & ivec2(3);
		if ((BAYER[g.y * 4 + g.x] + 0.5) / 16.0 < ghost) discard;
	}
#endif
	vec3 p = mix(lp, lp_aff.xyz / lp_aff.w, affine_amount);
	int pt = int(part + 0.5);
	float tx = pt == HEAD ? 0.005 : 0.009;        // texel size in metres: finer on the face
	vec3 q = (floor(p / tx) + 0.5) * tx;
	if (pt == SHOE) q.y = p.y;
	vec3 n = normalize(ln);
	vec3 c = skin;
	if (pt == HEAD) c = face(q, n);
	else if (pt == HAIR) c = hair_shell(q, n);
	else if (pt == NECK) c = neck(q, n);
	else if (pt == TORSO) c = torso(q, n);
	else if (pt == UPPER_ARM) c = arm(q, n, true);
	else if (pt == FOREARM) c = arm(q, n, false);
	else if (pt == HAND) c = hand(q, n);
	else if (pt == THIGH || pt == SHIN) c = pants(q, n);
	else if (pt == HAT) c = hat_paint(q, n);
	else if (pt == SKIRT) c = legs * (q.y < 0.70 ? 0.7 : (fract((q.x + q.z) / 0.075) < 0.16 ? 0.82 : 1.0));
	else if (pt == SHOE) c = shoe(q, n);
	ALBEDO = c * ao * (0.97 + 0.06 * hash(floor(p / tx)));   // painted-texture grain
}
