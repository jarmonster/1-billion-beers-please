# Omni light of a led_strip: same colour/pulse as the strip shader (props/dj.gd STRIP_SH), phase from its world position.
extends OmniLight3D

var _ph := 0.0
var _base := 0.8

func _ready() -> void:
	_base = light_energy
	var pos := global_position
	_ph = pos.x * 0.5 + pos.z * 0.7

func _process(_dt: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var hue := 0.5 + 0.45 * (0.5 + 0.5 * sin(t * 0.25 + _ph))
	var v := 0.6 + 0.4 * sin(t * 0.8 + _ph * 1.7)
	light_color = Color.from_hsv(hue, 1.0, 1.0)
	light_energy = _base * v
