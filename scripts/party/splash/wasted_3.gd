# WASTED 3 "Lights out": the last picture through the host's own eyes: everything doubles, the lids sink, the letters
# swim apart and find each other again.
extends "res://scripts/party/splash/kit.gd"

const HOLD := 2.9
const EYES := "shader_type canvas_item;
uniform float amt = 0.0;
uniform float now = 0.0;
void fragment() {
	vec2 uv = UV;
	uv += vec2(sin(uv.y * 9.0 + now * 2.3), cos(uv.x * 7.0 + now * 1.9)) * 0.012 * amt;
	vec2 off = vec2(cos(now * 1.7), sin(now * 2.6) * 0.45) * 0.075 * amt;
	vec3 a = texture(TEXTURE, clamp(uv + off, 0.0, 1.0)).rgb;
	vec3 b = texture(TEXTURE, clamp(uv - off, 0.0, 1.0)).rgb;
	vec3 c = mix(a, b, 0.5);
	vec2 d = UV - 0.5;
	for (int i = 1; i < 5; i++) c += texture(TEXTURE, clamp(uv - d * 0.025 * float(i) * amt, 0.0, 1.0)).rgb;
	c /= 4.0;
	c *= mix(vec3(1.0), vec3(1.05, 0.8, 1.15), amt);
	COLOR = vec4(c * 0.62 * (1.0 - dot(d, d) * 1.6), 1.0);
}"

var letters: Array
var eyes: ShaderMaterial

func _build() -> void:
	letters = word("WASTED", false, 0.1)
	var p := photo(0.0, 0.0)
	eyes = shader_mat(EYES)
	p.material = eyes
	canvas(_word)
	canvas(_lids)
	canvas(_top)

func _jelly(polys: Array, i: int, strength: float) -> Array:
	var out := []
	for p: PackedVector2Array in polys:
		var q := PackedVector2Array()
		for k in p.size():
			var a := p[k]
			var b := p[(k + 1) % p.size()]
			for n in 3:
				var v := a.lerp(b, n / 3.0)
				q.append(v + Vector2(sin(v.y * 7.0 + t * 3.1 + i) * 0.07, sin(v.x * 8.0 + t * 2.4 + i * 2) * 0.05) * strength)
		out.append(q)
	return out

# how far apart the two pictures of each eye are: 1 at first, then they swim in and out
func _split() -> float:
	return 0.18 + 0.82 * pow(cos(t * 2.1), 2.0) * (1.0 - 0.45 * k01(t, 1.5, 1.5))

func _draw_all(ci: Control, col: Color, edge: Color, off: Vector2, lag: float) -> void:
	var h := 57.0
	var into := back(k01(t, 0.05, 0.55))
	for i in letters.size():
		var l: Dictionary = letters[i]
		var drift := Vector2(sin(t * 2.0 + i * 1.3 + lag) * 4.0, cos(t * 2.6 + i * 0.9 + lag) * 7.0)
		var pos := Vector2(160 + float(l.x) * h * lerpf(2.4, 1.0, into), 118) + drift + off
		var rot := sin(t * 1.9 + i * 1.7 + lag) * 0.13
		var s := h * lerpf(2.2, 1.0, into)
		blocks(ci, _jelly(l.polys, i, 0.65), Transform2D(rot, Vector2(s, s), 0.0, pos), col, edge, 4.0 if edge.a > 0.0 else 0.0)

func _word(ci: Control) -> void:
	var a := _split()
	var off := Vector2(26.0 * a, 14.0 * a * sin(t * 1.3))
	_draw_all(ci, Color(0.2, 0.9, 1.0, 0.45), Color.TRANSPARENT, -off, 0.5)
	_draw_all(ci, Color(1.0, 0.15, 0.6, 0.45), Color.TRANSPARENT, off, -0.5)

# 0 open .. 1 shut
func _shut() -> float:
	var s := 0.0
	s += 0.95 * sin(PI * k01(t, 0.95, 0.7))     # a long blink
	s += 0.75 * sin(PI * k01(t, 1.95, 0.5))
	s = maxf(s, 0.52 * out3(k01(t, 2.5, 0.9)) + 0.05 * sin(t * 3.0) * k01(t, 2.8, 0.5))
	return s

func _lids(ci: Control) -> void:
	var s := _shut()
	for lid: float in [-1.0, 1.0]:
		for soft in 4:
			var reach := 128.0 * s - soft * 7.0 + 14.0
			var pts := PackedVector2Array()
			pts.append(Vector2(-10, 120 + lid * 150))
			for i in 17:
				var x := -10.0 + i * 21.25
				var arch := pow((x - 160.0) / 170.0, 2.0)
				pts.append(Vector2(x, 120 + lid * (128.0 - reach + arch * 38.0 * (1.0 - s))))
			pts.append(Vector2(330, 120 + lid * 150))
			_fill(ci, pts, Color(0.04, 0.0, 0.03, 0.4 if soft > 0 else 0.55))

# the word stays in the dark, faint ghosts and all
func _top(ci: Control) -> void:
	_draw_all(ci, Color(1.0, 0.93, 0.8), Color(0.3, 0.02, 0.12), Vector2.ZERO, 0.0)
	if t > 2.3:
		text(ci, "(the floor is very comfortable)", Vector2(160, 176 + sin(t * 2.0) * 2.0), 11, Color(1, 1, 1, k01(t, 2.3, 0.5) * 0.8))

func _tick(_t: float, _dt: float) -> void:
	eyes.set_shader_parameter("amt", clampf(_split() + 0.2, 0.0, 1.0))
	eyes.set_shader_parameter("now", t)
	cue_at(0.1, "heart")
	cue_at(1.3, "heart")
	cue_at(2.2, "moan_1")
	cue_at(2.9, "zzzz")
