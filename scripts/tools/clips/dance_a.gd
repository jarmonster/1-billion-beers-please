extends "res://scripts/tools/clips/base.gd"
# A dance design (minigames/dance_<x>.gd, picked by the clip's name) on the real dance floor. Both bodies are real; the mate is
# the minigame's pretend one, "my" keys are pressed here. The clock runs on frames, not on real time.

const Looks = preload("res://scripts/net/looks.gd")

var game: Control
var me: CharacterBody3D
var mate: CharacterBody3D
var pressed := {}

func _init() -> void:
	first_person = false

func stage() -> void:
	me = guest(Vector3(10.9, 6.0, 10.0), 180.0, 12)
	mate = guest(Vector3(9.1, 6.0, 10.0), 180.0, 25)
	game = load("res://scripts/minigames/%s.gd" % clip_name).new()
	game.id = clip_name
	game.clock = func() -> float: return Engine.get_process_frames() * 1000.0 / FPS
	add_child(game)
	game.begin({"me": me, "mate": mate, "seed": 3, "mate_name": "Katharina"})
	game._pretend = true

func act() -> void:
	await wait(10.0)

func tick(_dt: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	var now: float = game.now()
	for i in game.cues.size():
		var c: Dictionary = game.cues[i]
		if not pressed.has(i) and now >= c.beat * 0.5 - 0.03:
			pressed[i] = true
			if i != 5:   # one miss, to see it
				game.press(c.dir)
