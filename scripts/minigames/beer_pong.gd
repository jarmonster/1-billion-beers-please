# Player side of beer_pong; everything shared is in table_minigame.gd. Adds the two-ball counter and the hot streak
# (flames on the ball in the hand, "x3").
extends "res://scripts/minigames/table_minigame.gd"

const Fire = preload("res://scripts/games/fire.gd")

var _balls: Control
var _count: Label
var _word: Label
var _cam: Camera3D
var _flames: Node3D
var _streak := 0
var _clock := 0.0

func _init() -> void:
	super()
	prop_type = "beer_pong"
	game_script = "res://scripts/games/pong_game.gd"
	title = "BEER PONG"
	rules = "Clear their 10 cups first. Two balls a turn:\nsink both and you get the balls back."

func begin(c: Dictionary) -> void:
	await super.begin(c)
	if _done or aim == null:
		return
	# start the ring over the middle of the opponent's rack
	var cups: Array = game.targets(game.mine)
	var mid := Vector3.ZERO
	for cup: Node3D in cups:
		mid += cup.global_position / cups.size()
	aim.start_at(mid)
	_balls = Control.new()
	_balls.mouse_filter = MOUSE_FILTER_IGNORE
	_balls.position = Vector2(8, 150)
	_balls.draw.connect(_draw_balls)
	add_child(_balls)
	_count = make_label("", Vector2(4, 86), 16, 80.0)
	_word = make_label("", Vector2(4, 108), 8, 80.0)
	_cam = aim._cam
	_flames = Fire.new()
	_flames.radius = 0.019
	_flames.on_top = true
	_hand.add_child(_flames)

# The second ball is picked up while the first is still in the air.
func has_ball() -> bool:
	return game.turn == game.mine and game.balls_left > (1 if game.throwing(game.mine) else 0)

func _process(dt: float) -> void:
	super(dt)
	if _done or _flames == null or not is_instance_valid(game):
		return
	_clock += dt
	var s: int = 0 if _over else game.streak[game.mine]
	if s != _streak:
		if s == 0 and _streak >= 2:   # a miss puts it out
			Fire.smoke(_cam, _hand.global_position, true)
		_streak = s
		aim.heat = s
		_flames.size = float(Fire.heat(s)[3]) * 0.85
		_count.add_theme_font_size_override("font_size", 14 + 2 * clampi(s - 2, 0, 4))
		_count.text = "x%d" % s if s >= 2 else ""
		_word.text = "ON FIRE" if s >= 3 else ("HEATING UP" if s == 2 else "")
	if s >= 2:
		var c: Color = Fire.COLORS[int(_clock * 8.0) % (3 if s >= 3 else 2)]
		_count.add_theme_color_override("font_color", c)
		_word.add_theme_color_override("font_color", c)
	_balls.queue_redraw()

# Two balls of the side that throws: spent ones empty.
func _draw_balls() -> void:
	if game == null or not is_instance_valid(game) or _over:
		return
	var mine: bool = game.turn == game.mine
	var col := Color(1.0, 0.95, 0.85) if mine else Color(0.95, 0.35, 0.3)
	for i in 2:
		var at := Vector2(5 + 13 * i, 5)
		_balls.draw_circle(at, 6.0, Color.BLACK)
		if i < game.balls_left:
			_balls.draw_circle(at, 4.5, col)
		else:
			_balls.draw_arc(at, 4.0, 0.0, TAU, 10, col, 1.0)

# cups left on each side
func status() -> String:
	var whose := "your turn" if game.turn == game.mine else "their turn"
	return "YOU %d - %d THEM   %s" % [game.targets(1 - game.mine).size(), game.targets(game.mine).size(), whose]

func can_throw() -> bool:
	return game.turn == game.mine and game.ready_to_throw
