# What pouring a drink looks like: base of the view (kit.gd, fizz.gd). The rules are in minigames/pour.gd, which calls
#   setup(col, band)                         once: build everything (col = the drink)
#   update(fill, pouring, band, half, rim, dt)    every frame, also after the end (fill 0..1 of the glass, band +- half = target,
#                                            rim = the yellow on each side of it)
#   finish(kind)                             "perfect" / "okay" / "little" / "much" / "spill"; 0.9 s later it is over
#   leave(won)                               right before the caller goes on: give the arms back
# A view owns nothing outside its own node; the tree takes it down with the minigame.
extends Control

var hint_y := 196.0
var msg_y := 192.0     # "PERFECT!": in place of the hint
var msg_size := 16

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func setup(_col: Color, _band: float) -> void:
	pass

func update(_fill: float, _pouring: bool, _band: float, _half: float, _rim: float, _dt: float) -> void:
	pass

func finish(_kind: String) -> void:
	pass

func leave(_won: bool) -> void:
	pass
