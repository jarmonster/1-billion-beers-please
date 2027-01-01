# Global settings (autoload "Settings"), saved to user://settings.cfg.
# Keys: every action of KEYS can be rebound. Never compare with KEY_W & co. elsewhere: use down("forward") for held keys,
# hit(event, "bag") for a fresh press and key_name("phone") / fill("Press {phone}") for texts.
extends Node

signal keys_changed

const PATH := "user://settings.cfg"
# action -> [default key, what it does]; the order is the one of the list in the menu
const KEYS := {
	"forward": [KEY_W, "Walk forward"], "back": [KEY_S, "Walk back / block"], "left": [KEY_A, "Walk left / dodge"],
	"right": [KEY_D, "Walk right / dodge"], "run": [KEY_SHIFT, "Run"], "jump": [KEY_SPACE, "Jump / action"],
	"phone": [KEY_TAB, "Phone"], "bag": [KEY_E, "Pockets"], "sip": [KEY_C, "Drink"], "smoke": [KEY_V, "Smoke"],
	"drop": [KEY_P, "Put down"],
}
const NAME_MAX := 12
const FIXED := [KEY_NONE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_F3, KEY_F6, KEY_F7]

var volume := 0.8        # master volume 0..1
var sensitivity := 1.0   # mouse sensitivity multiplier (0.2..3)
var difficulty := 1      # 0 baby, 1 normal, 2 pro
var keys := {}             # action -> keycode, only the changed ones
var player_name := "":     # who plays, so the nights of different people can be told apart
	set(v): player_name = clean_name(v)
var best := {}            # PRO: player name -> longest night, s
var splash := {}          # ending -> splash variant shown last (party/ending.gd)
var practice := false    # the tutorial: empty house, nothing happens by itself, nothing can be lost (never saved)
var quick := false       # local co-op's quick lobby (scripts/local/quick.gd): the tutorial's empty house (practice is on, too) without Nico and
                         # without missions; everything can be used freely (never saved)

# The night in three acts (scripts/acts/acts.gd): act 0 = just the party, 1 = before, 2 = the party, 3 = after. Every act loads the house
# fresh; `night` is what one act leaves for the next. Acts 1 and 3 are `practice` nights: an empty house in which nothing happens by itself.
var acts := true         # BABY / NORMAL alone: play all three (saved)
var act := 0
var night := {}
var films := {}          # act -> films seen before it: they take turns (saved)
var statues := {}        # won for good: name -> date (acts/trophies.gd; saved)

func begin_night() -> void:   # alone, from the menu or "Play again"
	enter_act(1 if acts and difficulty < 2 and not Net.running else 0)
	night = {}

func enter_act(n: int) -> void:
	act = n
	practice = n == 1 or n == 3

# Local co-op (scripts/local/pane.gd): a hidden copy of the game, played with a phone. It must never touch the Mac's mouse, so there
# the mode is only remembered. Everybody uses this one, never Input.mouse_mode.
var pane := false
var stick := Vector2.ZERO  # walking with the phone's stick, length 0..1 (x right, y back)
var pane_n := 0            # which player's copy, 1..; only number 1 plays the sounds everybody hears (own_sound_only())
# what the buttons are called on the phone (data/pad/index.html)
const PAD_NAMES := {"forward": "Swipe up", "back": "Swipe down", "left": "Swipe left", "right": "Swipe right", "run": "Stick", "jump": "Tap",
	"phone": "Swipe up", "bag": "Swipe down", "sip": "Tap", "smoke": "Tap", "drop": "Swipe down"}
var _mouse_mode := Input.MOUSE_MODE_VISIBLE
var mouse_mode: Input.MouseMode:
	get: return _mouse_mode if pane else Input.mouse_mode
	set(v):
		if pane:
			_mouse_mode = v
		else:
			Input.mouse_mode = v

# For texts that name the mouse or a fixed key: what they say here, what they say when a phone is the controller.
var tall: Node = null      # local co-op: the picture is taller than 240 or wider than 320 (scripts/local/tall.gd)

# Where a point of Camera3D.unproject_position() is, for something drawn on CanvasLayer number `layer` (320x240). Everywhere else: p itself.
func on_frame(p: Vector2, layer: int) -> Vector2:
	if tall == null:
		return p
	var mid := Vector2(tall.wide, tall.high) * 0.5
	return mid + (p - mid) * 240.0 / tall.high - Vector2(tall.left_of(layer), tall.top_of(layer))

# The whole picture in the coordinates of layer `layer`'s 320x240 frame (in a split screen pane it reaches over and under the frame, or out at its sides).
func picture(layer: int) -> Rect2:
	if tall == null:
		return Rect2(0, 0, 320, 240)
	return Rect2(-tall.left_of(layer), -tall.top_of(layer), tall.wide, tall.high)

# What to add to a y of layer `to`'s frame to get the same place on layer `from`. 0 at 320x240.
func drop(from: int, to: int) -> float:
	return picture(from).position.y - picture(to).position.y

func pad(normal: String, on_phone: String) -> String:
	return on_phone if pane else normal

# All copies stand in one room, on one loudspeaker: music, crowd and other sounds of the house come from player 1's copy only.
func own_sound_only() -> bool:
	return pane and pane_n > 1

func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		volume = c.get_value("settings", "volume", volume)
		sensitivity = c.get_value("settings", "sensitivity", sensitivity)
		difficulty = c.get_value("settings", "difficulty", difficulty)
		acts = c.get_value("settings", "acts", acts)
		player_name = str(c.get_value("settings", "player", ""))
		var b: Variant = c.get_value("records", "pro", {})
		best = b if b is Dictionary else {}
		b = c.get_value("records", "statues", {})
		statues = b if b is Dictionary else {}
		b = c.get_value("records", "films", {})
		films = b if b is Dictionary else {}
		b = c.get_value("records", "splash", {})
		splash = b if b is Dictionary else {}
		for a: String in KEYS:
			var k: int = int(c.get_value("keys", a, KEYS[a][0]))
			if k != int(KEYS[a][0]) and not k in FIXED:
				keys[a] = k
	for a: String in OS.get_cmdline_user_args():   # tests: `-- --difficulty=2`
		if a.begins_with("--difficulty="):
			difficulty = int(a.get_slice("=", 1))
		elif a.begins_with("--act="):   # `res://scenes/loading.tscn -- --act=3`: straight into that act (acts.gd fills in a night)
			enter_act(int(a.get_slice("=", 1)))
		elif a == "--practice":
			practice = true
	apply()

func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

func save() -> void:
	var c := ConfigFile.new()
	c.set_value("settings", "volume", volume)
	c.set_value("settings", "sensitivity", sensitivity)
	c.set_value("settings", "difficulty", difficulty)
	c.set_value("settings", "player", player_name)
	c.set_value("records", "pro", best)
	c.set_value("records", "splash", splash)
	c.set_value("records", "statues", statues)
	c.set_value("records", "films", films)
	c.set_value("settings", "acts", acts)
	for a: String in keys:
		c.set_value("keys", a, keys[a])
	c.save(PATH)
	apply()

# PRO: the player's longest night in s, 0 = none yet.
func best_time() -> float:
	return float(best.get(player_name, 0.0))

# A PRO night is over: true (and saved) when it is the player's longest.
func record(secs: float) -> bool:
	if secs <= best_time():
		return false
	best[player_name] = secs
	save()
	return true

# Letters, digits, space, - and _, at most NAME_MAX of them.
func clean_name(text: String) -> String:
	var r := RegEx.create_from_string("[^\\p{L}\\p{N} _-]")
	return r.sub(text, "", true).left(NAME_MAX)

# ---------- keys ----------

func code(action: String) -> int:
	return int(keys.get(action, KEYS[action][0]))

func down(action: String) -> bool:
	return Input.is_key_pressed(code(action) as Key)

# A fresh press (no echo) of that action's key?
func hit(e: InputEvent, action: String) -> bool:
	return e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == code(action)

func key_name(action: String) -> String:
	if pane:
		return PAD_NAMES[action]
	return OS.get_keycode_string(code(action) as Key)

# "Press {phone}" -> "Press Tab"
func fill(text: String) -> String:
	for a: String in KEYS:
		text = text.replace("{%s}" % a, key_name(a))
	return text

# The action using this key, "" = none.
func action_of(k: int) -> String:
	for a: String in KEYS:
		if code(a) == k:
			return a
	return ""

# False: this key cannot be used. If another action has it, the two swap.
func rebind(action: String, k: int) -> bool:
	if k in FIXED:
		return false
	var other := action_of(k)
	var old := code(action)
	keys[action] = k
	if other != "" and other != action:
		keys[other] = old
	save()
	keys_changed.emit()
	return true

func reset_keys() -> void:
	keys.clear()
	save()
	keys_changed.emit()
