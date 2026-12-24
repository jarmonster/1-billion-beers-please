# Job "rage_cage": same as beer pong, on rage_cage tables. Nobody wins: having played completes it.
extends "res://scripts/jobs/beer_pong_job.gd"

func _init() -> void:
	job_id = "rage_cage"
	table_type = "rage_cage"
	game_script = "res://scripts/games/cage_game.gd"
	step = "Join the table and play"
