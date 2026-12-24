# Party module: the picture turns slightly red near somebody smoking inside (crowd.smoke_near()): one even, still
# tint over everything, unlike the pulsing dark edges of stress_fx.gd.
extends Node

const MAX_A := 0.18   # alpha right next to the smoker

var party: Node
var level := 0.0      # 0..1, follows crowd.smoke_near() smoothly
var _layer: CanvasLayer
var _rect: ColorRect

func setup(p: Node) -> void:
	party = p
	process_mode = Node.PROCESS_MODE_ALWAYS   # it has to see the pause to go away
	_layer = CanvasLayer.new()
	_layer.layer = 12   # over the drunk effect (10), under the HUD (20)
	_layer.visible = false
	add_child(_layer)
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.color = Color(0.8, 0.06, 0.03, 0.0)
	_layer.add_child(_rect)

func _process(dt: float) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var game: Control = jobs.current if jobs != null and jobs.busy else null
	var crowd := get_tree().get_first_node_in_group("crowd")
	var player := Net.who()
	if get_tree().paused or Settings.practice or party.stage in ["intro", "ending", "blackout", "police"] \
			or (game != null and not game.overlay) or crowd == null or player == null:
		level = 0.0
		_layer.visible = false
		return
	level = lerpf(level, float(crowd.smoke_near(player.global_position)), 1.0 - exp(-4.0 * dt))
	_rect.color.a = MAX_A * level
	_layer.visible = level > 0.01
