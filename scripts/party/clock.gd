# Party module: how long the party has been going, bottom right in the HUD. BABY / NORMAL: time / party.night();
# PRO: the time and the player's best, golden once it is beaten. Hidden with the HUD, not in the tutorial.
extends Node

const GOLD := Color(1.0, 0.85, 0.3)

var party: Node
var _label: Label
var _shown := ""

func setup(p: Node) -> void:
	party = p
	set_process(not Settings.practice)

static func text(secs: float) -> String:
	return "%d:%02d" % [int(secs) / 60, int(secs) % 60]

func _process(_dt: float) -> void:
	if _label == null and not _make():
		return
	var t: float = party.stats["time"]
	var best := Settings.best_time()
	var s := text(t)
	if Settings.difficulty != 2:
		s += " / " + text(party.night())
	elif best > 0.0:
		s += "  best " + text(best)
	if s == _shown:
		return
	_shown = s
	_label.text = s
	var good: bool = t > best and best > 0.0 if Settings.difficulty == 2 else t >= party.night() - party.LAST_CALL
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
