# Autoload "Feedback": the crosshair of the world. Hidden in minigames (minigame.gd sets `minigame`) and wherever somebody
# hides `layer`. (It used to hold the F notes; the old ones are in feedback/notes.json.)
extends Node

var layer: CanvasLayer
var cross: ColorRect
var scene_seen: Node
var player: Node3D
var minigame: Node = null   # the running minigame

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	cross = ColorRect.new()
	cross.color = Color(1, 1, 1, 0.8)
	cross.size = Vector2(2, 2)
	cross.position = Vector2(159, 119)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cross.visible = false
	layer.add_child(cross)

func _process(_dt: float) -> void:
	var cs := get_tree().current_scene
	if cs != scene_seen:
		scene_seen = cs
		player = cs.get_node_or_null("Player") as Node3D if cs else null
	cross.visible = player != null and minigame == null
