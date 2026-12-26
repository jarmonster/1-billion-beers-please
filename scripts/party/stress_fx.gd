# Party module: the signs of the hidden stress (party.strain()), nothing named, no meter: a heartbeat under the music and
# the screen edges darkening red in its rhythm. Nothing below FROM, then a smooth rise. (The hands tremble in player.gd.)
extends Node

const Sfx = preload("res://scripts/sfx.gd")

const FROM := 0.35                  # strain where it starts
const BPM := Vector2(70.0, 130.0)
const DB := Vector2(-30.0, -9.0)    # heartbeat, faintest .. loudest
const DUB := 0.17                   # s after the "lub"
const CODE := "shader_type canvas_item;
uniform float k = 0.0;
void fragment() {
	vec2 size = round(1.0 / SCREEN_PIXEL_SIZE);
	vec2 px = floor(UV * size);
	vec2 q = (px + 0.5) / (size * 0.5) - 1.0;
	float d = pow(pow(abs(q.x), 4.0) + pow(abs(q.y), 4.0), 0.25);   // rounded box: the middle stays clear
	float a = smoothstep(0.72, 1.18, d) * k;
	vec2 c = mod(px, 2.0);
	float dither = (c.x * 2.0 + c.y * 3.0 - c.x * c.y * 4.0 + 0.5) / 4.0;
	a = floor(a * 16.0 + dither) / 16.0;                            // banded and dithered like the game
	COLOR = vec4(0.17, 0.0, 0.01, a);
}"

var party: Node
var level := 0.0           # 0..1, follows the stress smoothly
var _gate := 0.0           # fades back in after a pause, a scene ...
var _phase := 1.0          # of the beat, 1 = the next one is due
var _since := 10.0         # s since the last "lub"
var _layer: CanvasLayer
var _mat: ShaderMaterial
var _heart: AudioStreamPlayer   # one only: beats cannot stack

func setup(p: Node) -> void:
	party = p
	process_mode = Node.PROCESS_MODE_ALWAYS   # it has to see the pause and the disabled world to fall silent
	_layer = CanvasLayer.new()
	_layer.layer = 15   # over the drunk effect (10), under the HUD (20): text stays readable
	_layer.visible = false
	add_child(_layer)
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = CODE
	r.material = _mat
	_layer.add_child(r)
	_heart = AudioStreamPlayer.new()
	_heart.stream = Sfx.heartbeat_stream()
	add_child(_heart)

# No heartbeat at all: paused, a big scene, the tutorial, a full-screen minigame.
func _off(game: Control) -> bool:
	return get_tree().paused or Settings.practice or party.stage in ["intro", "ending", "blackout", "police"] \
		or (game != null and not game.overlay)

func _process(dt: float) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var game: Control = jobs.current if jobs != null and jobs.busy else null
	if _off(game):
		_gate = 0.0
		_phase = 1.0
		_layer.visible = false
		_heart.stop()   # the mixer fades a stopped voice out: no click
		return
	var target := clampf((float(party.strain()) - FROM) / (1.0 - FROM), 0.0, 1.0)
	level = lerpf(level, target, 1.0 - exp(-2.0 * dt))
	_gate = move_toward(_gate, 1.0, dt)
	var k := level * _gate
	if k < 0.01:
		_phase = 1.0
		_layer.visible = false
		_heart.stop()
		return
	_since += dt
	_phase += dt * lerpf(BPM.x, BPM.y, level) / 60.0
	if _phase >= 1.0:
		_phase = fmod(_phase, 1.0)
		_since = 0.0
		_heart.play()
	_heart.volume_db = lerpf(DB.x, DB.y, k)
	_layer.visible = not (game != null and game.id == "talk")   # a talk is read in peace
	var pulse := _bump(0.05) + 0.6 * _bump(DUB + 0.05)
	_mat.set_shader_parameter("k", pow(k, 1.3) * (0.4 + 0.35 * pulse))

func _bump(at: float) -> float:
	return exp(-pow((_since - at) / 0.07, 2.0))
