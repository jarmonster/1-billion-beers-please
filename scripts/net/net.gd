# Co-op for 2-4 players (autoload "Net"). One computer hosts and runs the whole night, the others ("clients") show it
# (mirror.gd) and run only their own player, HUD and minigames. Playing alone nothing here is on: running = false, no packets.
#   roster      peer id -> {"name", "look": number for looks.gd, "loaded"}; 1 = the host. Same on every computer.
#   who()       the player the code is serving right now: whoever clicked / finished a game (as_player), else the local one.
#   state(p)    their player_state.gd. players(): all bodies on this computer, the local one first (all in group "player").
#   client()    true on a computer that only shows the night: no rules may run there.
# A client's input reaches the host as: movement, one-shot looks (player.acted), clicks on hotspots, party events, game results.
# The host reaches a client's player through friend.gd (their body here), which forwards player.gd's calls.
# Command line (tests): `-- --host=2` hosts and starts at two players, `-- --join=127.0.0.1` joins; both go straight into
# scenes/main.tscn. `--name=`, `--look=`, `--port=`. `--net-log[=30]`: a line of state every 2 s, to be compared between the computers (and quit after 30 s of play).
extends Node

const State = preload("res://scripts/net/player_state.gd")
const Looks = preload("res://scripts/net/looks.gd")
const Mirror = preload("res://scripts/net/mirror.gd")
const FRIEND := "res://scripts/net/friend.gd"
const MAIN := "res://scenes/main.tscn"
const LOADING := "res://scenes/loading.tscn"
const PORT := 24642              # UDP
const VERSION := "coop-4"        # everybody needs the same: change it with every change of the packets
const MAX := 4
const MOVE_EVERY := 0.05
const METERS_EVERY := 0.2
const LOAD_WAIT := Vector2i(40000, 90000)   # ms without an answer until somebody counts as gone: loading blocks for many seconds ...
const PLAY_WAIT := Vector2i(8000, 15000)    # ... in the night
const MATES := 7                 # flatmates of a solo night, one less per friend
# What a client may ask the host to book, and what the host may call on a client's player.
const DO := ["hold", "hold_two_handed", "take", "sit", "stand", "tug", "get_hit", "look_at_point", "hold_talk", "show_arms", "phone",
	"drink_shot", "drink_anim", "knock", "throw_anim", "lean_on", "teleport", "drop_cig", "net_set"]

signal roster_changed                    # lobby: somebody came, went or changed
signal failed(why: String)               # joining did not work / thrown out
signal night_starting                    # leave the lobby and load the night
signal begun                             # everybody has loaded
signal friend_left(id: int, name: String)
signal all_met(name: String)             # meet()
signal host_lost

var on := false          # connected (lobby or night)
var running := false     # a co-op night is loading or running
var going := false       # ... and everybody is in
var roster := {}
var night_seed := 0      # the same guests' looks everywhere
var missing: Array = []  # flatmates who are not there tonight
var mirror: Node
var acting: Node = null  # see who()
var states := {}         # peer id -> player_state.gd
var _quick_lobby := false   # `--quick`: the first "night" is local co-op's quick lobby (scripts/local/quick.gd)
var quick := false       # started from the command line: no lobby, no loading screen
var _local: Node = null
var _friends := {}       # peer id -> friend.gd
var _wait_for := 0
var _mine := {}
var _move_t := 0.0
var _meters_t := 0.0
var _body: Array = []
var _own_level := -1
var _jumps := 0          # client: teleports done, sent along with every position (friend.gd)
var _gaps := PackedInt32Array()   # client: own ticks minus the host's when its last meters came in
var _games := {}         # number -> remote_game.gd (host)
var _game_n := 0
var _acts_arg := false   # command line: `--acts=1` = all three acts, else just the party
var _met := {}           # host, meet(): name -> [peer ids that are there]
var _done_met := {}      # meet(): names everybody has reached
var _port := PORT

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mirror = Mirror.new()
	mirror.name = "Mirror"
	add_child(mirror)
	multiplayer.peer_connected.connect(func(_id: int) -> void: _patience(LOAD_WAIT))
	multiplayer.peer_disconnected.connect(_gone)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, _mine.name, _mine.look, VERSION))
	multiplayer.connection_failed.connect(func() -> void: _fail("Nobody answers there"))
	multiplayer.server_disconnected.connect(_host_gone)
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1) if "=" in a else ""
	_port = int(args.get("port", PORT))
	_acts_arg = str(args.get("acts", "0")) == "1"
	if args.has("pane"):   # one player's hidden copy in local co-op (scripts/local/)
		var pane: Node = load("res://scripts/local/pane.gd").new()
		pane.port = int(args.pane)
		pane.number = int(args.get("pane-n", 1))
		pane.name = "Pane"
		add_child(pane)
	_log = args.has("net-log")
	_log_for = float(args.get("net-log", "0"))
	var look := int(args.get("look", randi() % Looks.COUNT))
	if args.has("host"):
		quick = true
		_quick_lobby = args.has("quick")
		_wait_for = clampi(int(args.host), 2, MAX)
		host.call_deferred(str(args.get("name", "Host")), look)
	elif args.has("join"):
		quick = true
		join.call_deferred(str(args.join), str(args.get("name", "Friend")), look)
		if args.has("bot"):   # the test friend plays by itself (net/bot.gd)
			add_child(load("res://scripts/net/bot.gd").new())

# ---------- lobby ----------

func host(player_name: String, look: int) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(_port, MAX - 1)
	if err != OK:
		failed.emit("Port %d is taken" % _port)
		return err
	multiplayer.multiplayer_peer = peer
	on = true
	roster = {1: {"name": _clean(player_name), "look": look, "loaded": false}}
	roster_changed.emit()
	return OK

func join(address: String, player_name: String, look: int) -> Error:
	leave()
	_mine = {"name": _clean(player_name), "look": look}
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address.strip_edges(), _port)
	if err != OK:
		failed.emit("That is no address")
		return err
	multiplayer.multiplayer_peer = peer
	on = true
	return OK

# Host, in the lobby: a test friend joins (a hidden instance of this game, net/bot.gd). Node "Bots" ends them again.
func add_bot() -> bool:
	var keeper := get_node_or_null("Bots")
	if keeper == null:
		keeper = load("res://scripts/net/bot.gd").Keeper.new()
		keeper.name = "Bots"
		add_child(keeper)
	return keeper.add()

# Out of the lobby or the night, back to playing alone.
func leave() -> void:
	if multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if running and _own_level >= 0:
		Settings.difficulty = _own_level
	_own_level = -1
	on = false
	running = false
	going = false
	roster = {}
	missing = []
	acting = null
	_friends.clear()
	_games.clear()
	mirror.clear()

# The night is over, the connection stays: the same people meet in the lobby again (party/ending.gd).
var returning := false   # until the menu shows the lobby: it must not leave (menu/together.gd)
func to_lobby() -> void:
	if _own_level >= 0:
		Settings.difficulty = _own_level
	_own_level = -1
	running = false
	going = false
	missing = []
	acting = null
	states = {}
	_friends.clear()
	_games.clear()
	mirror.clear()
	_patience(LOAD_WAIT)
	if is_host():
		for r: Dictionary in roster.values():
			r.loaded = false
	returning = true

func change_look(look: int) -> void:
	if is_host():
		_set_look(1, look)
	else:
		_want_look.rpc_id(1, look)

@rpc("any_peer", "call_remote", "reliable")
func _want_look(look: int) -> void:
	if is_host():
		_set_look(multiplayer.get_remote_sender_id(), look)

func _set_look(id: int, look: int) -> void:
	if roster.has(id) and not running:
		roster[id].look = posmod(look, Looks.COUNT)
		_send_roster()

@rpc("any_peer", "call_remote", "reliable")
func _hello(player_name: String, look: int, version: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not is_host() or roster.has(id):
		return
	var why := ""
	if version != VERSION:
		why = "The host has another version of the game"
	elif running:
		why = "The night has already begun"
	elif roster.size() >= MAX:
		why = "The house is full"
	if why != "":
		_refuse.rpc_id(id, why)
		await get_tree().create_timer(0.5).timeout
		if id in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	var n := _clean(player_name)
	var taken: Array = roster.values().map(func(r: Dictionary) -> String: return r.name)
	var i := 2
	while n in taken:
		n = "%s %d" % [_clean(player_name).left(10), i]
		i += 1
	roster[id] = {"name": n, "look": posmod(look, Looks.COUNT), "loaded": false}
	_send_roster()
	if _wait_for > 0 and roster.size() >= _wait_for:
		start_night(Settings.difficulty, _quick_lobby, _acts_arg)

@rpc("authority", "call_remote", "reliable")
func _refuse(why: String) -> void:
	_fail(why)

func _fail(why: String) -> void:
	leave()
	failed.emit(why)
	if quick:
		push_warning("net: " + why)
		get_tree().quit(1)

func _send_roster() -> void:
	_roster.rpc(roster)
	roster_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

func _clean(n: String) -> String:
	n = Settings.clean_name(n).strip_edges()
	return n if n != "" else "Player"

# ---------- the night ----------

# Host, in the lobby: what the friends see of it: roster[1].plan = [level, three acts?].
func show_plan(level: int, acts: bool) -> void:
	if is_host() and on and not running and roster.has(1) and roster[1].get("plan", []) != [level, acts]:
		roster[1]["plan"] = [level, acts]
		_send_roster()

func start_night(difficulty: int, quick_lobby := false, acts := Settings.acts) -> void:
	if not is_host() or not on or running:
		return
	var names: Array = (load("res://scripts/crowd/flatmates.gd") as Script).get_script_constant_map()["MATES"].keys()
	names.shuffle()
	var info := {"seed": randi(), "level": difficulty, "missing": names.slice(0, roster.size() - 1), "quick": quick_lobby,
		"acts": acts and difficulty < 2 and not quick_lobby}
	_go.rpc(info)
	_go(info)

@rpc("authority", "call_remote", "reliable")
func _go(info: Dictionary) -> void:
	night_seed = info.seed
	missing = info.missing
	_own_level = Settings.difficulty
	Settings.difficulty = info.level
	Settings.night = {}
	Settings.enter_act(1 if info.get("acts", false) else 0)
	Settings.quick = info.get("quick", false)
	if Settings.quick:
		Settings.practice = true
	running = true
	_not_in()
	night_starting.emit()
	if quick:
		get_tree().change_scene_to_file.call_deferred(LOADING if _loading() else MAIN)

# Local co-op and the three acts have the group chat and the intro also when started from the command line.
func _loading() -> bool:
	return Settings.pane or Settings.act != 0

func _not_in() -> void:
	going = false
	for id: int in roster:
		roster[id].loaded = false
	_met.clear()
	_done_met.clear()
	mirror.clear()

# Host: everybody goes on to act n of the night. Clients get only what builds the house (acts.gd).
func next_act(n: int) -> void:
	if not is_host() or not running:
		return
	var build := {}
	for k: String in ["places", "late", "done"]:
		if Settings.night.has(k):
			build[k] = Settings.night[k]
	_next_act.rpc(n, build)
	_next_act(n, Settings.night)

@rpc("authority", "call_remote", "reliable")
func _next_act(n: int, night: Dictionary) -> void:
	Settings.night = night
	Settings.enter_act(n)
	acting = null
	_friends.clear()
	_games.clear()
	_patience(LOAD_WAIT)
	_not_in()
	get_tree().change_scene_to_file.call_deferred(LOADING)

# `await Net.meet("film")` on every computer: goes on once everybody has got there (alone: at once). One name counts once per act.
func meet(name_: String) -> void:
	if not running:
		return
	if is_host():
		_there_now(1, name_)
	else:
		_am_there.rpc_id(1, name_)
	while running and not _done_met.has(name_):
		await all_met

@rpc("any_peer", "call_remote", "reliable")
func _am_there(name_: String) -> void:
	if is_host():
		_there_now(multiplayer.get_remote_sender_id(), name_)

func _there_now(id: int, name_: String) -> void:
	_met[name_] = _met.get(name_, []) + [id]
	_check_met()

func _check_met() -> void:
	for n: String in _met.keys():
		if not _done_met.has(n) and roster.keys().all(func(id: int) -> bool: return id in _met[n]):
			_all_there.rpc(n)
			_all_there(n)

@rpc("authority", "call_remote", "reliable")
func _all_there(name_: String) -> void:
	_done_met[name_] = true
	all_met.emit(name_)

# Host, from the quick lobby: the real night, for the same people.
func leave_quick(difficulty: int, acts := false) -> void:
	if not is_host() or not running or not Settings.quick:
		return
	_from_quick.rpc()
	_from_quick()
	start_night(difficulty, false, acts)

@rpc("authority", "call_remote", "reliable")
func _from_quick() -> void:
	to_lobby()

# This computer has the house and (host) the guests ready. main.tscn without the loading screen calls it by itself.
func loaded() -> void:
	if not running:
		return
	if is_host():
		_is_loaded(1)
	else:
		_have_loaded.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _have_loaded() -> void:
	if is_host():
		_is_loaded(multiplayer.get_remote_sender_id())

func _is_loaded(id: int) -> void:
	if roster.has(id):
		roster[id].loaded = true
		_send_roster()   # "Waiting for ..." names those who still load
	_all_in()

func _all_in() -> void:
	if not running or going or not is_host():
		return
	for r: Dictionary in roster.values():
		if not r.loaded:
			return
	_begin.rpc()
	_begin()

@rpc("authority", "call_remote", "reliable")
func _begin() -> void:
	going = true
	_patience(PLAY_WAIT)
	begun.emit()

func _patience(ms: Vector2i) -> void:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null:
		return
	for id: int in (multiplayer.get_peers() if is_host() else PackedInt32Array([1])):
		var p := peer.get_peer(id)
		if p != null:
			p.set_timeout(64, ms.x, ms.y)

func _gone(id: int) -> void:
	if not is_host() or not roster.has(id):
		return
	var n: String = roster[id].name
	roster.erase(id)
	_send_roster()
	_left.rpc(id, n)
	_left(id, n)
	_all_in()   # nobody waits for them
	_check_met()

@rpc("authority", "call_remote", "reliable")
func _left(id: int, n: String) -> void:
	for g: Node in _games.values():
		if g.peer == id:
			g.over(false, {})
	var f: Node = _friends.get(id)
	friend_left.emit(id, n)   # modules let go of them first
	_friends.erase(id)
	states.erase(id)
	if f != null and is_instance_valid(f):
		f.queue_free()

func _host_gone() -> void:
	var was := running
	leave()
	host_lost.emit()
	if quick:
		get_tree().quit()
	elif was:
		Engine.time_scale = 1.0
		get_tree().paused = false
		Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file.call_deferred("res://scenes/menu.tscn")

# ---------- players ----------

func me() -> int:
	return multiplayer.get_unique_id() if on else 1

func is_host() -> bool:
	return not on or me() == 1

func client() -> bool:
	return running and not is_host()

# How many play tonight.
func count() -> int:
	return maxi(roster.size(), 1) if running else 1

func local() -> Node:
	return _local if is_instance_valid(_local) else null

func players() -> Array:
	var out := []
	if local() != null:
		out.append(_local)
	for f: Node in _friends.values():
		if is_instance_valid(f):
			out.append(f)
	return out

func player(id: int) -> Node:
	return local() if id == me() else _friends.get(id)

func id_of(p: Node) -> int:
	return int(p.get_meta("net_id", me())) if p != null and is_instance_valid(p) else me()

func name_of(p: Node) -> String:
	return str(roster.get(id_of(p), {}).get("name", "YOU"))

func who() -> Node:
	return acting if acting != null and is_instance_valid(acting) else local()

func is_local(p: Node) -> bool:
	return p == null or id_of(p) == me()

func state(p: Node = null) -> State:
	return state_of(id_of(p if p != null else who()))

func state_of(id: int) -> State:
	if not states.has(id):
		var s := State.new()
		s.id = id
		states[id] = s
	return states[id]

# Runs f while who() is p. The context ends with f: after an await a module has to know its player itself.
func as_player(p: Node, f: Callable) -> Variant:
	var was := acting
	acting = p
	var out: Variant = f.call()
	acting = was
	return out

# party.gd, at the start of every night.
func fresh_states() -> void:
	states = {}
	acting = null

# player.gd, first thing in _ready().
func register(p: Node) -> void:
	_local = p
	p.set_meta("net_id", me())
	_jumps = 0
	_gaps.clear()
	if running:
		_friends.clear()
		(load("res://scripts/character/templates.gd") as Script).set_avatar(Looks.look(int(roster[me()].look)))
		p.acted.connect(func(kind: String) -> void: _acted.rpc(kind))
		_make_friends.call_deferred()

func _make_friends() -> void:
	var main := _local.get_parent()
	var i := 0
	for id: int in roster:
		if id == me() or _friends.has(id):
			continue
		i += 1
		var f: Node3D = load(FRIEND).new()
		f.name = "Friend%d" % id
		f.set_meta("net_id", id)
		f.setup(str(roster[id].name), Looks.look(int(roster[id].look)))
		main.add_child(f)
		f.global_position = (_local as Node3D).global_position + Vector3(0.7 * i, 0.0, 0.0)
		_friends[id] = f
	if quick and not _loading():   # (the loading screen says so itself)
		var crowd := main.get_node_or_null("Crowd")
		while crowd != null and not crowd.built:
			await get_tree().process_frame
		loaded()

# ---------- every tick ----------

var _log := false
var _log_t := 0.0
var _log_for := 0.0

func _log_line() -> void:
	var party := _node("party")
	var jobs := _node("jobs")
	if party == null or jobs == null:
		return
	var where := []
	for id: int in roster:
		var p: Node3D = player(id)
		where.append("%d:%s" % [id % 1000, p.global_position.snapped(Vector3.ONE * 0.1) if p != null else "-"])
	var s := state_of(me())
	print("net %s t=%.1f clock=%.1f fun=%.1f danger=%.1f own=%.1f/%.1f/%.1f stage=%s/%s tickets=%s key=%s %s | players %s" % ["HOST" if is_host() else "CLIENT",
		party.stats["time"], jobs._clock, party.fun, party.danger, s.drunk, s.stress, s.aura, party.everybody, s.stage, jobs.active.keys(), jobs.key_at, mirror.census(), where])

func _physics_process(dt: float) -> void:
	if _log and running:
		_log_t -= dt
		if going and _log_for > 0.0:
			_log_for -= dt
			if _log_for <= 0.0:
				get_tree().quit()
		if _log_t <= 0.0:
			_log_t = 2.0
			_log_line()
	if not running or local() == null or not _local.is_inside_tree():
		return
	_move_t -= dt
	if _move_t <= 0.0:
		_move_t = MOVE_EVERY
		_moved.rpc(_local.global_position, _local.rotation.y, _local.cam.rotation.x, _jumps)
		var b: Array = load(FRIEND).describe(_local)
		if b != _body:
			_body = b
			_looks_like.rpc(b)
	if is_host() and going:
		mirror.tick(dt)
		_meters_t -= dt
		if _meters_t <= 0.0:
			_meters_t = METERS_EVERY
			_send_meters()

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _moved(pos: Vector3, yaw: float, pitch: float, jumps: int) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	if f != null and pos.is_finite() and is_finite(yaw) and is_finite(pitch):
		f.net_moved(pos, yaw, pitch, jumps)

@rpc("any_peer", "call_remote", "reliable")
func _looks_like(b: Array) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	if f != null:
		f.net_body(b)

@rpc("any_peer", "call_remote", "reliable")
func _acted(kind: String) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	if f != null:
		f.net_act(kind)

# ---------- meters, tickets (host -> clients) ----------

func _node(group: String) -> Node:
	return get_tree().get_first_node_in_group(group)

func _send_meters() -> void:
	var party := _node("party")
	var jobs := _node("jobs")
	if party == null or jobs == null:
		return
	var shared: Array = party.net_pack()
	var ms := Time.get_ticks_msec()
	for id: int in _there():
		var s := state_of(id)
		_meters.rpc_id(id, shared, [s.drunk, s.stress, s.aura, s.meltdown], jobs._clock, ms)
		var now := [s.stage, s.easy, s.locked]
		if now != s.seen:
			s.seen = now
			_held_by.rpc_id(id, now)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _meters(shared: Array, own: Array, clock: float, host_ms: int) -> void:
	_gaps.append(Time.get_ticks_msec() - host_ms)
	if _gaps.size() > 50:
		_gaps.remove_at(0)
	var party := _node("party")
	var jobs := _node("jobs")
	if party == null or jobs == null:
		return
	party.net_apply(shared)
	jobs._clock = clock
	var s := state_of(me())
	s.drunk = own[0]
	s.stress = own[1]
	s.aura = own[2]
	s.meltdown = own[3]

@rpc("authority", "call_remote", "reliable")
func _held_by(now: Array) -> void:
	var s := state_of(me())
	s.stage = now[0]
	s.easy = now[1]
	s.locked = now[2]

# Friends who are still connected (host).
func _there() -> Array:
	return _friends.keys().filter(func(id: int) -> bool: return roster.has(id))

# party.gd: a signal that concerns one player (or everybody: p = null) also fires on their computer. True: here, too.
func pass_on(sig: String, args: Array, p: Node) -> bool:
	if not running or not is_host():
		return true
	for id: int in _there():
		if p == null or id_of(p) == id:
			_party_signal.rpc_id(id, sig, args)
	return p == null or is_local(p)

@rpc("authority", "call_remote", "reliable")
func _party_signal(sig: String, args: Array) -> void:
	var party := _node("party")
	if party != null and sig in ["changed", "aura_up", "aura_down", "broke_down"]:
		party.callv("emit_signal", [sig] + args)

func send_tickets(a: Dictionary) -> void:
	if going and running and is_host():
		_tickets.rpc(a)

@rpc("authority", "call_remote", "reliable")
func _tickets(a: Dictionary) -> void:
	var jobs := _node("jobs")
	if jobs != null:
		jobs.net_apply(a)

# A line of the HUD for player p (null = everybody).
func flash(p: Node, text: String, secs := 2.0) -> void:
	for id: int in _there():
		if running and is_host() and (p == null or id_of(p) == id):
			_flash.rpc_id(id, text, secs)
	if p == null or is_local(p):
		_flash(text, secs)

@rpc("authority", "call_remote", "reliable")
func _flash(text: String, secs: float) -> void:
	var jobs := _node("jobs")
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	if hud != null:
		hud.flash(text, secs)

# ---------- what a client does ----------

# Something happened to this client's player (sip, puff, lost game ...): the host books it.
func ask_event(what: String) -> void:
	_event.rpc_id(1, what)

@rpc("any_peer", "call_remote", "reliable")
func _event(what: String) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	var party := _node("party")
	if is_host() and f != null and party != null and party.EVENTS.has(what):
		as_player(f, func() -> void: party.event(what))

# A stage the client's own computer takes (item_get, cry).
func ask_stage(name_: String, take: bool) -> void:
	_stage.rpc_id(1, name_, take)

@rpc("any_peer", "call_remote", "reliable")
func _stage(name_: String, take: bool) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	var party := _node("party")
	if is_host() and f != null and party != null:
		as_player(f, func() -> void:
			if take:
				party.take_stage(name_)
			else:
				party.leave_stage(name_))
		state(f).seen = []   # tell them how it really is

# The client's player put down what they carried: at = where it stands now, INF = it is gone.
func ask_put(at: Vector3) -> void:
	_put.rpc_id(1, at)

@rpc("any_peer", "call_remote", "reliable")
func _put(at: Vector3) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	if not is_host() or f == null:
		return
	var n: Node3D = f.gave_up()
	if n == null:
		return
	if at == Vector3.INF or not at.is_finite() or at.distance_to(f.global_position) > 6.0:
		n.queue_free()
		return
	f.get_parent().add_child(n)
	n.global_position = at
	if str(n.get_meta("item", "")).begins_with("trash_bag"):
		n.global_position = local().bag_at(n.get_world_3d().direct_space_state, at, f.global_position)
		local().make_pickup(n)
	else:
		n.add_to_group("empties")

# A free call into a jobs / party module of the host: `method` must be listed in that module's NET (Array of names).
func ask(module: String, method: String, args := []) -> void:
	if client():
		_ask.rpc_id(1, module, method, mirror.enc(args))
	else:
		_run(module, method, args)

@rpc("any_peer", "call_remote", "reliable")
func _ask(module: String, method: String, args: Array) -> void:
	var f: Node = _friends.get(multiplayer.get_remote_sender_id())
	if is_host() and f != null:
		as_player(f, func() -> void: _run(module, method, mirror.dec(args)))

# ... and the other way: into a module on the computer of player p (null = everybody's but the host's).
func tell(p: Node, module: String, method: String, args := []) -> void:
	if running and is_host():
		for id: int in _there():
			if p == null or id_of(p) == id:
				_told.rpc_id(id, module, method, mirror.enc(args))

@rpc("authority", "call_remote", "reliable")
func _told(module: String, method: String, args: Array) -> void:
	_run(module, method, mirror.dec(args))

func _run(module: String, method: String, args: Array) -> void:
	for group: String in ["jobs", "party", "acts"]:   # acts/: "Acts" itself and everything under it
		var root := _node(group)
		var m: Node = root.get_node_or_null(module) if root != null and module.is_valid_filename() else null
		if m == null and root != null and group == "acts" and module.is_valid_filename():
			m = root if module == "Acts" else root.find_child(module, true, false)
		if m != null and method in ((m.get_script() as Script).get_script_constant_map().get("NET", []) as Array):
			m.callv(method, args)
			return
	push_warning("net: no %s.%s" % [module, method])

# ---------- the client's own player, called by the host (friend.gd) ----------

func do(p: Node, method: String, args := []) -> void:
	if running and is_host() and roster.has(id_of(p)):
		_do.rpc_id(id_of(p), method, mirror.enc(args))

@rpc("authority", "call_remote", "reliable")
func _do(method: String, args: Array) -> void:
	if local() != null and method in DO:
		if method == "teleport":
			_jumps += 1
		_local.callv("net_do", [method, mirror.dec(args)])

# ---------- minigames on a client's computer ----------

# A moment of the host's Time.get_ticks_msec() on this computer's: the usual one of the last meters took half a round trip.
func _here(host_ms: int) -> int:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if _gaps.is_empty() or peer == null:
		return host_ms
	var gaps := _gaps.duplicate()
	gaps.sort()
	var link := peer.get_peer(1)   # (the mean still carries the loading screen's stall for a while)
	var rtt := minf(link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME), link.get_statistic(ENetPacketPeer.PEER_LAST_ROUND_TRIP_TIME))
	return host_ms + gaps[gaps.size() / 2] - int(rtt * 0.5)

# jobs.gd play() for a friend: a stand-in with id, result and `finished`; the real game runs on their side.
func play(p: Node, jobs: Node, game_id: String, ctx: Dictionary) -> Node:
	_game_n += 1
	var g: Node = load("res://scripts/net/remote_game.gd").new()
	g.id = game_id
	g.ctx = ctx
	g.peer = id_of(p)
	g.number = _game_n
	_games[_game_n] = g
	jobs.add_child(g)
	_play.rpc_id(g.peer, _game_n, game_id, mirror.enc(ctx))
	return g

@rpc("authority", "call_remote", "reliable")
func _play(number: int, game_id: String, ctx: Dictionary) -> void:
	var jobs := _node("jobs")
	var mine: Dictionary = mirror.dec(ctx)
	if mine.has("start_at"):   # the same moment everywhere, however long this message took
		mine["start_ms"] = _here(int(mine.start_at))
	var g: Node = jobs.play(game_id, mine) if jobs != null and game_id.is_valid_filename() else null
	if g == null:
		_over.rpc_id(1, number, false, {})
		return
	g.set_meta("net_number", number)
	var ok: bool = await g.finished
	if not on:   # the connection went meanwhile
		return
	_over.rpc_id(1, number, ok, mirror.enc(g.result) if is_instance_valid(g) else {})

@rpc("any_peer", "call_remote", "reliable")
func _over(number: int, ok: bool, result: Dictionary) -> void:
	var g: Node = _games.get(number)
	if is_host() and g != null and g.peer == multiplayer.get_remote_sender_id():
		g.over(ok, mirror.dec(result))

func game_closed(number: int) -> void:
	_games.erase(number)

# The host ends a client's game ("end" with ok, "give_up").
func close_game(g: Node, ok: bool) -> void:
	_close_game.rpc_id(g.peer, g.number, ok)

@rpc("authority", "call_remote", "reliable")
func _close_game(number: int, ok: bool) -> void:
	var jobs := _node("jobs")
	if jobs != null and jobs.current != null and is_instance_valid(jobs.current) and int(jobs.current.get_meta("net_number", -1)) == number:
		jobs.current.end(ok)
