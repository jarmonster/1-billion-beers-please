# Job "beer_pong" (rage_cage_job.gd extends this): runs a TableGame (NPCs playing) at every placed table; E on the table
# joins it. Winning completes the job.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
var random := false   # challenges come from guests (talk_job.gd) or by walking up
var jobs: Node
var job_id := "beer_pong"
var table_type := "beer_pong"
var game_script := "res://scripts/games/pong_game.gd"
var step := "Join the table and win"
var _games := {}   # table node -> TableGame
var _t := 0.0

func setup(j: Node) -> void:
	jobs = j
	jobs.register(job_id, self)

func _tables() -> Array:
	var out := []
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if is_instance_valid(n) and n.get_meta("type", "") == table_type:
			out.append(n)
	return out

func can_start(_id: String) -> bool:
	return not _tables().is_empty()

func start(id: String) -> void:
	var t: Node3D = _tables()[0]
	jobs.set_step(id, step, t.global_position)

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null or not crowd.ready_nav:   # the players may not end up in the navmesh bake
		return
	for n: Node3D in _tables():
		if not _games.has(n) or not is_instance_valid(_games[n]):
			var g: Node3D = load(game_script).new()
			g.name = "Game_" + job_id
			crowd.get_parent().add_child(g)
			g.setup(n)
			_games[n] = g
			var text: String = "Play " + jobs.title(job_id).trim_prefix("Play ")
			Hotspot.make(n, Vector3(2.4, 0.6, 1.2), Vector3(0, 0.75, 0), _use.bind(n), text)
			for c: Node3D in g.npcs:   # the players stand in the way of the table: clicking one joins too
				Hotspot.make(c, Vector3(0.66, 1.8, 0.66), Vector3(0, 0.9, 0), _use.bind(n), text)

func _use(table: Node3D) -> void:
	if not is_instance_valid(_games.get(table)):
		return
	var g: Node = jobs.play(job_id, {"game": _games[table]})
	if g == null:
		return
	var ok: bool = await g.finished
	if ok:
		if not jobs.active.has(job_id):
			jobs.start(job_id)
		jobs.complete(job_id, true)
