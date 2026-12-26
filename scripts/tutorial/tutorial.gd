# scenes/tutorial.tscn: sets Settings.practice, loads main.tscn behind a plain loading screen and hands the empty house to
# coach.gd (a child of main: it dies with it and resets practice on every way out).
extends Node

const Pace = preload("res://scripts/pace.gd")
const MAIN := "res://scenes/main.tscn"
const Coach = preload("res://scripts/tutorial/coach.gd")

var _handed := false

func _ready() -> void:
	Settings.practice = true
	Feedback.layer.visible = false
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = Vector2(320, 240)
	layer.add_child(black)
	var l := Label.new()
	l.text = "Nico is throwing everybody out..."
	l.size = Vector2(320, 240)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 10)
	layer.add_child(l)
	_run()

func _run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	while Pace.progress() < 1.0:
		await get_tree().process_frame
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	var player := main.get_node("Player")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await Pace.add_house(main, get_tree(), func(_k: float) -> void: pass)
	await get_tree().create_timer(0.5).timeout
	player.process_mode = Node.PROCESS_MODE_INHERIT
	Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.look_at_point(Vector3(9.0, 1.5, 9.0))   # down the hallway, not at the wall
	var coach := Coach.new()
	coach.name = "Coach"
	main.add_child(coach)
	_handed = true
	Feedback.layer.visible = true
	queue_free()

func _exit_tree() -> void:
	if not _handed:
		Settings.practice = false
		Feedback.layer.visible = true
