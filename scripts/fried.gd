# Autoload "Fried": the slightly deep-fried picture (shaders/fried.gdshader) over every 3D scene, under the HUD (layer 20),
# the drunk effect (10) and the minigames (50). STRENGTH is the one knob: 0 off, 1 as designed, 2 burnt.
extends CanvasLayer

const SHADER = preload("res://shaders/fried.gdshader")
const STRENGTH := 1.0

func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(filter())

# A full-screen filter for a layer of its own (full-screen minigames, jobs.gd).
func filter() -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("k", STRENGTH)
	r.material = m
	return r
