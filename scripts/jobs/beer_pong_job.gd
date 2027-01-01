# Job "beer_pong" (rage_cage_job.gd extends this): runs a TableGame (NPCs playing) at every placed table; E on the table
# joins it. Winning completes the job.
# Co-op: the games run on the host and are shared with the clients (table_game.gd share()); a friend's copy talks to the
# net_* calls here, for both kinds of table.
extends Node

const Hotspot := preload("res://scripts/jobs/hotspot.gd")
const NET := ["net_join", "net_leave", "net_throw", "net_wind"]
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
	return not Settings.act in [1, 3] and not _tables().is_empty()

func start(id: String) -> void:
	var t: Node3D = _tables()[0]
	jobs.set_step(id, step, t.global_position)

func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 1.0
	if Settings.act in [1, 3]:   # before and after the party nobody plays: the tables are only carried
		return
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
	if Net.running and Net.going:
		var i := 0
		for g: Variant in _games.values():
			if is_instance_valid(g) and g.key == "":
				g.share("%s%d" % [job_id, i])
			i += 1

func _use(table: Node3D) -> void:
	if not is_instance_valid(_games.get(table)):
		return
	if _games[table].free_seat() < 0:
		Net.flash(Net.who(), "The table is full", 2.0)
		return
	var g: Node = jobs.play(job_id, {"game": _games[table]})
	if g == null:
		return
	var ok: bool = await g.finished
	if ok:
		if not jobs.active.has(job_id):
			jobs.start(job_id)
		jobs.complete(job_id, true)

# ---------- a friend's copy of a game (Net.who() = the friend) ----------

func _game_at(at: Vector3) -> Node:
	for id: String in ["beer_pong_job", "rage_cage_job"]:
		var m: Node = jobs.get_node_or_null(id)
		if m != null:
			for g: Variant in m._games.values():
				if is_instance_valid(g) and g.table.global_position.distance_to(at) < 0.3:
					return g
	return null

func net_join(at: Vector3) -> void:
	var g := _game_at(at)
	var who := Net.who()
	var game: Variant = Net.state(who).current
	if g == null or game == null or g.seat_of(who) >= 0:
		return
	var seat: int = g.free_seat()
	if seat < 0:
		game.end(false)
		return
	game.set("threw", false)   # only looked in: no defeat (jobs.gd _lost)
	g.join(who, null, seat)

func net_leave(at: Vector3) -> void:
	var g := _game_at(at)
	if g != null:
		var seat: int = g.seat_of(Net.who())
		if seat >= 0:
			g.leave(seat)

func net_throw(at: Vector3, from: Vector3, point: Vector3, trick: String, claim: int) -> void:
	var g := _game_at(at)
	if g != null:
		g.net_throw(Net.who(), from, point, trick, claim)

func net_wind(at: Vector3) -> void:
	var g := _game_at(at)
	if g != null:
		g.net_wind(Net.who())
