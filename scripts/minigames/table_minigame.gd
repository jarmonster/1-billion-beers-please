# Player side of a table game (beer_pong.gd, rage_cage.gd extend this): joins the running TableGame at the real table
# (ctx.game), shows the aim UI and the HUD, leaves again on giving up or game over. In the test menu (no ctx.game) it builds
# a table in its own small set. Subclass: set prop_type, game_script, title, rules in _init; override status() and
# can_throw().
# Co-op: a client's ctx.game is the copy of the host's table game; take_seat() waits for the host, so begin() may take a moment.
# Automatic play (the test friend, tests; works headless): ctx["bot"] = skill 0..1, or get_tree().root.set_meta("bot_skill", k)
# on the computer that plays. About one throw a second whenever it may, `skill` = share that goes into a cup; no mouse input.
extends "res://scripts/minigames/minigame.gd"

const Aim = preload("res://scripts/minigames/aim.gd")
const CatalogT = preload("res://scripts/props/catalog.gd")
const Ball = preload("res://scripts/games/ball.gd")
const FireEdge = preload("res://scripts/games/fire_edge.gd")
# rage cage keeps no streak: its messages tell a sunk shot of the player from a break in the run
const SUNK_SAID := ["SUNK!", "FIRST TRY!", "CLOSE CALL!", "YOU STACKED THEM!"]
const RUN_OVER := ["MISS", "STACKED! DRINK"]
const HAND := Vector3(0.16, -0.12, -0.35)   # test menu only (no arms): where the ball waits, camera space
# the ball in the hand: unshaded, with the arms' depth squeeze, so the fingers go round it
const HELD_BALL := """shader_type spatial;
render_mode unshaded;
uniform vec3 tint : source_color = vec3(1.0, 0.95, 0.85);
void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	clip.z = (0.9 + 0.1 * (clip.z / clip.w)) * clip.w;
	POSITION = clip;
}
void fragment() {
	ALBEDO = tint * (0.85 + 0.15 * NORMAL.y);
}"""

var prop_type := ""
var game_script := ""
var title := ""
var rules := ""
var game: Node3D      # the TableGame
var aim: Control
var _status: Label
var _msg: Label
var _msg_t := 0.0
var _over := false
var _hand: Node3D     # the ball in the hand
var _holder: Node     # player.gd while it holds that ball
var _edge: ColorRect  # the screen edges on fire (fire_edge.gd)
var threw := false    # the player has thrown at all: leaving before that is no defeat (jobs.gd)
var _help: Label
var _seat := -1       # ours at the table, -1 = not (yet) sitting
var _bot := -1.0      # skill of the automatic player, < 0 = a person
var _bot_t := 0.0
var _run := 0         # sunk in a row, counted here for a game without `streak`

func _init() -> void:
	super()
	overlay = true
	capture_mouse = true

# HUD line under the title (score, whose turn).
func status() -> String:
	return ""

# May the player throw right now?
func can_throw() -> bool:
	return true

# Is there a ball to hold right now?
func has_ball() -> bool:
	return can_throw() and not game.throwing(game.mine)

func begin(c: Dictionary) -> void:
	super.begin(c)
	var player: Node = null
	var cam: Camera3D
	if c.get("game") != null:
		game = c.game
		player = Net.who()
		cam = player.cam
	else:
		cam = _test_set()
	_bot = float(c.get("bot", get_tree().root.get_meta("bot_skill", -1.0)))
	var seat: int = await game.take_seat(player, cam)
	if _done:   # given up while waiting for the host
		if seat >= 0:
			game.leave(seat)
		return
	if seat < 0:
		end.call_deferred(false)   # the table is full; deferred: whoever started us is not waiting yet
		return
	_seat = seat
	if player == null:
		var s: Array = game.seats[seat]
		cam.global_position = (s[0] as Vector3) + Vector3(0, 1.6, 0)
		cam.look_at((s[1] as Vector3) + Vector3(0, game.size.y, 0))
	_edge = FireEdge.new()   # first: the aim bar, texts and counters draw over the flames
	add_child(_edge)
	aim = Aim.new()
	add_child(aim)
	aim.setup(game, cam)
	aim.set_process_input(_bot < 0.0)
	aim.thrown.connect(func(at: Vector3) -> void:
		threw = true
		game.human_throw(at))
	_hand = Ball.new()
	var sh := Shader.new()
	sh.code = HELD_BALL
	var sm := ShaderMaterial.new()
	sm.shader = sh
	(_hand.get_child(0) as MeshInstance3D).material_override = sm
	if player != null:
		_holder = player
		player.hold_ball(_hand)
	else:
		cam.add_child(_hand)
		_hand.position = HAND
	game.game_over.connect(_game_over)
	game.message.connect(say)
	if game.get("streak") == null:
		game.message.connect(_count_run)
	make_label(title, Vector2(0, 3), 10).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status = make_label("", Vector2(0, 17), 8)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg = make_label("", Vector2(0, 40), 12)   # above the far cups
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	say(rules, 5.0)
	_help = make_label("", Vector2(0, 28), 6)
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func decided() -> bool:
	return _over

# Esc leaves the table at once, nobody asks.
func ask_give_up() -> void:
	end(_won if decided() else false)

func _input(e: InputEvent) -> void:
	if Settings.hit(e, "smoke"):
		get_viewport().set_input_as_handled()
		if _holder != null and not aim.charging():
			_holder._puff()
			_holder.hold_smoke()
		return
	super(e)

# A drag takes both the time and the attention: no throw meanwhile.
func _puffing() -> bool:
	return _holder != null and _holder._act == "puff"

# Back from a pause: a half-charged throw is dropped (the button was let go inside the menu).
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED and aim != null:
		aim._held = false
		aim._down = false

func _count_run(text: String) -> void:
	if text in SUNK_SAID:
		_run += 1
	elif text in RUN_OVER:
		_run = 0

func say(text: String, secs := 1.5) -> void:
	_msg.text = text
	_msg_t = secs

func _process(dt: float) -> void:
	if _done or _help == null or not is_instance_valid(game):
		return
	_msg_t -= dt
	if _msg_t <= 0.0 and not _over:
		_msg.text = ""
	_status.text = status()
	_help.text = Settings.pad("Mouse: aim   hold LMB, release in the green   Esc: leave", "Drag: aim   hold THROW, let go in the green   Pause: leave") + (Settings.fill("   {smoke}: smoke") if _holder != null and _holder.cig != null else "")
	if not _over:
		var streaks: Variant = game.get("streak")
		_edge.set_streak(_run if streaks == null else int(streaks[game.mine]))
	var on: bool = not _over and can_throw() and not game.throwing(game.mine) and not _puffing()
	if aim.enabled != on:
		aim.enabled = on
	if _bot >= 0.0 and on:
		_play_by_itself(dt)
	var ball: bool = not _over and has_ball()
	if _holder != null:
		_holder.ball_wanted = ball
	else:
		_hand.visible = ball

func _play_by_itself(dt: float) -> void:
	_bot_t += dt
	if _bot_t < 1.0:
		return
	_bot_t = randf_range(-0.6, 0.2)
	var cups: Array = game.targets(game.mine)
	if cups.is_empty():
		return
	var p: Vector3 = (cups.pick_random() as Node3D).global_position
	if randf() >= _bot:
		p = aim._miss(p, randf_range(0.07, 0.2))
	aim.thrown.emit(p)

func _exit_tree() -> void:
	super()
	if _holder != null and is_instance_valid(_holder):
		_holder.hold_ball(null)
	elif _hand != null and is_instance_valid(_hand):
		_hand.queue_free()

func over_text(won: bool) -> String:
	return "YOU WIN!" if won else "YOU LOSE"

func _game_over(won: bool) -> void:
	if _over:
		return
	_over = true
	_won = won
	_edge.off()
	say(over_text(won), 99.0)
	await get_tree().create_timer(2.5).timeout
	end(won)

func end(success: bool) -> void:
	if not _done and game != null and is_instance_valid(game):
		if game.game_over.is_connected(_game_over):
			game.game_over.disconnect(_game_over)
			game.message.disconnect(say)
		if game.message.is_connected(_count_run):
			game.message.disconnect(_count_run)
		if _edge != null:
			_edge.off()
		if _seat >= 0:
			game.leave(_seat)
	super.end(success)

func _test_set() -> Camera3D:
	var vp := make_world(Color(0.12, 0.1, 0.14), 0.7)
	var ground := StaticBody3D.new()
	var gc := CollisionShape3D.new()
	var gs := BoxShape3D.new()
	gs.size = Vector3(12, 0.2, 12)
	gc.shape = gs
	gc.position.y = -0.1
	ground.add_child(gc)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12, 12)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(0.3, 0.22, 0.18)
	pm.material = sm
	fm.mesh = pm
	ground.add_child(fm)
	vp.add_child(ground)
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0, 2.4, 0)
	lamp.omni_range = 7.0
	vp.add_child(lamp)
	var t := CatalogT.make(prop_type)
	vp.add_child(t)
	var cam := Camera3D.new()
	cam.fov = 70
	vp.add_child(cam)
	cam.current = true
	game = load(game_script).new()
	vp.add_child(game)
	game.setup(t)
	return cam
