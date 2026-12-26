# Base of every minigame: scripts/minigames/<id>.gd extends this file (by path).
# A full-screen Control at the native 320x240. The host adds it to the tree, sets `id`, calls begin(ctx) and awaits
# `finished`:
#   - in game: scripts/jobs/jobs.gd play(id, ctx);
#   - for testing: scenes/minigames.tscn (menu; `-- --minigame=<id>` opens one directly).
# overlay = false: "rip-out" minigame. The world is disabled behind it, so build your own 3D set with make_world().
# overlay = true: drawn over the running game (e.g. pour at the bar); the player is frozen meanwhile.
# Esc opens the pause menu (ask_give_up(); "Give up" = give_up()); once decided() it ends the game right away. Keep process_mode PAUSABLE.
extends Control

signal finished(success: bool)

const PauseMenu = preload("res://scripts/pause_menu.gd")

var id := ""
var overlay := false
var ctx := {}
var result := {}          # extra outcome for the caller, e.g. {"amount": 0.82}
var capture_mouse := false   # true: mouse captured (relative aim); false: visible cursor
var _done := false
var _won := false   # set as soon as the game is won: Esc during the result message keeps the win

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	process_mode = PROCESS_MODE_PAUSABLE

func _ready() -> void:
	Feedback.minigame = self
	Settings.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture_mouse else Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	if Feedback.minigame == self:
		Feedback.minigame = null

# Override: build the UI / 3D set and start. Call super.begin(c) first.
func begin(c: Dictionary) -> void:
	ctx = c

# Call once when won (true) or lost / aborted (false). Frees the minigame.
func end(success: bool) -> void:
	if _done:
		return
	_done = true
	if Feedback.minigame == self:
		Feedback.minigame = null
	finished.emit(success)
	queue_free()

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		ask_give_up()

# Is the result already showing? Then Esc just ends it. Override where a lost game shows a message too.
func decided() -> bool:
	return _won or str(get("_phase")) == "over"

# Esc: "Continue" / "Give up" (pause_menu.gd). A game that handles Esc itself calls this.
func ask_give_up() -> void:
	if _done:
		return
	if decided():
		end(_won)
	else:
		PauseMenu.open(get_tree(), give_up)

# "Give up" was confirmed.
func give_up() -> void:
	end(false)

# ---------- stress (party.gd) ----------

# Size of the green zone, 1 calm .. 0.3
func focus() -> float:
	var party := get_tree().get_first_node_in_group("party") if is_inside_tree() else null
	return float(party.focus()) if party != null else 1.0

# Seconds the hand comes late, 0 calm .. 0.18
func lag() -> float:
	var party := get_tree().get_first_node_in_group("party") if is_inside_tree() else null
	return float(party.lag()) if party != null else 0.0

# ---------- helpers ----------

# A 3D set of its own behind the HUD: SubViewport (320x240, own World3D) with a dim environment.
# Add a Camera3D, lights and props (Catalog.make) to the returned viewport.
func make_world(bg := Color(0.05, 0.05, 0.07), ambient := 0.6) -> SubViewport:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.set_anchors_preset(PRESET_FULL_RECT)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	move_child(box, 0)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	box.add_child(vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.9)
	env.ambient_light_energy = ambient
	we.environment = env
	vp.add_child(we)
	return vp

# HUD text in the game's style (8 px, black outline).
func make_label(text: String, pos: Vector2, size := 8, w := 320.0) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(w, size + 4)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 3)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(l)
	return l
