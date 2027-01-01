# Party module: how long the party has been going, bottom right in the HUD. BABY / NORMAL: time / party.night();
# PRO: the time and the player's best, golden once it is beaten. Hidden with the HUD, not in the tutorial.
# Co-op: a team's best is kept apart from the solo ones, one per team size (the size the night began with).
extends Node

const GOLD := Color(1.0, 0.85, 0.3)

var party: Node
var _label: Label
var _shown := ""
var team := 1   # players tonight

func setup(p: Node) -> void:
	party = p
	team = Net.count()
	set_process(not Settings.practice)

# The key in Settings.best of a team of `n` ("#": no player's name starts like that), "" = alone.
static func team_key(n: int) -> String:
	return "#team%d" % n if n > 1 else ""

static func best(n: int) -> float:
	return float(Settings.best.get(team_key(n), 0.0)) if n > 1 else Settings.best_time()

# A PRO night is over: true (and saved) when it is the longest of its kind.
static func record(secs: float, n: int) -> bool:
	if n <= 1:
		return Settings.record(secs)
	if secs <= best(n):
		return false
	Settings.best[team_key(n)] = secs
	Settings.save()
	return true

static func text(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]

func _process(_dt: float) -> void:
	if _label == null and not _make():
		return
	_label.position = Vector2(Settings.picture(20).end.x - 124.0, 196.0 + Settings.drop(20, 22))   # the bottom right corner of any picture
	var t: float = party.stats["time"]
	var most := best(team)
	var s := text(t)
	if Settings.difficulty != 2:
		s += " / " + text(party.night())
	elif most > 0.0:
		s += "  best " + text(most)
	if s == _shown:
		return
	_shown = s
	_label.text = s
	var good: bool = t > most and most > 0.0 if Settings.difficulty == 2 else t >= party.night() - party.LAST_CALL
	_label.add_theme_color_override("font_color", GOLD if good else Color.WHITE)

func _make() -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	if hud == null or hud.get("layer") == null:
		return false
	_label = Label.new()
	_label.position = Vector2(196, 196)
	_label.size = Vector2(120, 12)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 8)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 3)
	hud.layer.add_child(_label)
	return true
