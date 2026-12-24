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

func _ready() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) == OK:
		volume = c.get_value("settings", "volume", volume)
		sensitivity = c.get_value("settings", "sensitivity", sensitivity)
		difficulty = c.get_value("settings", "difficulty", difficulty)
		player_name = str(c.get_value("settings", "player", ""))
		var b: Variant = c.get_value("records", "pro", {})
		best = b if b is Dictionary else {}
		b = c.get_value("records", "splash", {})
		splash = b if b is Dictionary else {}
		for a: String in KEYS:
			var k: int = int(c.get_value("keys", a, KEYS[a][0]))
			if k != int(KEYS[a][0]) and not k in FIXED:
				keys[a] = k
	for a: String in OS.get_cmdline_user_args():   # tests: `-- --difficulty=2`
		if a.begins_with("--difficulty="):
			difficulty = int(a.get_slice("=", 1))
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
