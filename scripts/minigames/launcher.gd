# Minigame test menu (scenes/minigames.tscn): one button per minigame; `-- --minigame=<id>` opens one directly.
# After a game ends, the result shows and the menu returns.
extends Control

const IDS := ["unclog", "pour", "beer_pong", "rage_cage", "talk", "punchout", "door_check", "dance_a", "dance_b", "dance_c"]
const TITLES := {"unclog": "1  Unclog the toilet", "pour": "7  Pour a long drink", "beer_pong": "4  Beer pong",
	"rage_cage": "5  Rage cage", "talk": "Conversation", "punchout": "Garden fight", "door_check": "Door shift",
	"dance_a": "Dance duet A: lanes", "dance_b": "Dance duet B: floor", "dance_c": "Dance duet C: wall"}

var _menu: VBoxContainer
var _msg: Label
var _layer: CanvasLayer
var _bg: ColorRect

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	_bg = ColorRect.new()
	_bg.color = Color(0.06, 0.06, 0.09)
	_bg.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_bg)
	_menu = VBoxContainer.new()
	_menu.position = Vector2(90, 8)
	_menu.size = Vector2(140, 160)
	add_child(_menu)
	var t := Label.new()
	t.text = "MINIGAME TEST"
	t.add_theme_font_size_override("font_size", 12)
	_menu.add_child(t)
	for id: String in IDS:
		var b := Button.new()
		b.text = TITLES[id]
		b.add_theme_font_size_override("font_size", 8)
		b.disabled = not ResourceLoader.exists(_path(id))
		b.pressed.connect(_play.bind(id))
		_menu.add_child(b)
	_msg = Label.new()
	_msg.position = Vector2(0, 210)
	_msg.size = Vector2(320, 14)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg.add_theme_font_size_override("font_size", 8)
	_msg.text = "F in a game: leave a note   Esc: back"
	add_child(_msg)
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--minigame="):
			_play.call_deferred(a.get_slice("=", 1))

static func _path(id: String) -> String:
	return "res://scripts/minigames/%s.gd" % id

func _play(id: String) -> void:
	if not ResourceLoader.exists(_path(id)):
		_msg.text = "no minigame " + id
		return
	_menu.visible = false
	_bg.visible = not id.begins_with("dance_")   # those build their room behind the canvas
	var g: Control = load(_path(id)).new()
	g.id = id
	_layer.add_child(g)
	g.begin({"test": true})
	var ok: bool = await g.finished
	_msg.text = "%s: %s" % [id, "WON" if ok else "lost / quit"]
	_menu.visible = true
	_bg.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
