# Party module: F7 switches a small live readout of the fun formula (party.fun_rate()) on and off, for playtests.
# Off at every start, never saved. Left edge: above the meters' notes; in the table games, which hide the meters, at the
# bottom (beer pong has its balls and streak higher up). Over the minigames (50), under the pause menu (80).
extends Node

const KEY := KEY_F7
const EVERY := 0.2           # s between two readings
const TOP := 100.0          # y in the world and in other games; 320x240
const BOTTOM := 212.0        # its lower edge in a table game
const LINE := 8.0
const GOOD := Color(0.5, 1.0, 0.5)
const BAD := Color(1.0, 0.45, 0.35)
const ROOMS := {"2:Living room": "living", "1:Room 5": "room 5"}

var party: Node
var on := false
var _layer: CanvasLayer
var _box: Control
var _lines: Array = []   # [text, colour]
var _t := 0.0

func setup(p: Node) -> void:
	party = p
	process_mode = Node.PROCESS_MODE_ALWAYS   # full-screen games switch the scene off (jobs.gd)
	set_process(false)

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).keycode == KEY and OS.has_feature("editor"):
		toggle()

func toggle() -> void:
	on = not on
	if _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 58
		add_child(_layer)
		_box = Control.new()
		_box.position.x = 2.0
		_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_box.draw.connect(_draw_box)
		_layer.add_child(_box)
	_layer.visible = on
	_t = 0.0
	set_process(on)

func _process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = EVERY
		_read()

func _read() -> void:
	var r: Dictionary = party.fun_rate()
	var jobs: Node = party._jobs()
	var busy: bool = jobs != null and jobs.busy
	# what really moves: the formula, the leaks (only while somebody can walk around), the rage cage on top
	var leak: float = float(party.leak) * 60.0 if not busy and party.hands_free() else 0.0
	var still: bool = Settings.practice or party.stage == "ending" or (party.stage in party.STILL and not party.easy)
	var now: float = 0.0 if still else float(r.rate) * 60.0
	if busy and jobs.current != null and str(jobs.current.id) == "rage_cage":
		now += party.in_fun(party.CAGE_FUN) * party.game_share()
	now -= leak
	_lines = [["fun %+.1f/min%s" % [now, "  (stands still)" if still else ""], BAD if now < -0.05 else GOOD if now > 0.05 else Color.WHITE]]
	var dead: float = r.dead
	var music := "music cancels %.1f tasks" % float(r.music)
	_lines.append([music + (", %.1f dead" % dead if dead < 0.0 else ""), BAD if dead < 0.0 else Color.WHITE])
	var n := 0
	if jobs != null:
		for id: String in jobs.active:
			if party.load_of(id) > 0.0:
				n += 1
	_lines.append(["%.1f from %d task%s" % [float(r.tasks), n, "" if n == 1 else "s"], Color.WHITE])
	var snd: Node = party.get_node_or_null("sound")
	if snd != null:
		var vols: PackedStringArray = []
		for key: String in snd.SETS:
			var v := "dead" if float(snd.music(key)) < 0.0 else "%.1f" % float(snd.volume[key])
			vols.append("%s %s" % [ROOMS.get(key, key), v])
		_lines.append(["vol " + ", ".join(vols), Color.WHITE])
	_lines.append(["aura x%.2f%s" % [float(r.aura), "   half speed" if r.slow else ""], Color(1.0, 0.85, 0.2) if r.slow else Color.WHITE])
	if float(r.full) < 0.995:
		_lines.append(["gains x%.2f, %d%% of the guests left" % [float(r.full), roundi(party.guests_left() * 100.0)], BAD])
	if leak > 0.0:
		_lines.append(["leaks -%.1f/min" % leak, BAD])
	var table: bool = busy and jobs.current != null and str(jobs.current.id) in party.GAMES
	_box.position.y = BOTTOM - _lines.size() * LINE - 3.0 if table else TOP
	_box.queue_redraw()

func _draw_box() -> void:
	var f := ThemeDB.fallback_font
	var w := 0.0
	for l: Array in _lines:
		w = maxf(w, f.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	_box.draw_rect(Rect2(0, 0, w + 6, _lines.size() * LINE + 3), Color(0, 0, 0, 0.55))
	for i in _lines.size():
		_box.draw_string(f, Vector2(3, 8 + i * LINE), _lines[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, _lines[i][1])
