# Boot splash -> title -> main menu -> settings (sound, mouse, keys, player name) / difficulty -> scenes/loading.tscn.
# PLAY asks: alone (difficulty) or together (co-op): menu/together.gd, host or join -> lobby -> scenes/loading.tscn.
# Alone on BABY / NORMAL one more page: three acts or just the party (Settings.acts). STATUES opens acts/statue_page.gd.
# One set for every page: the drinks table at the party (menu/stage.gd). Choices are things standing on it, their names are
# written on masking tape (menu/tape.gd). This file: input, focus, sound and the flow. 320x240 viewport.
extends Node3D

const Sfx = preload("res://scripts/sfx.gd")
const Stage = preload("res://scripts/menu/stage.gd")
const Tape = preload("res://scripts/menu/tape.gd")
const Pace = preload("res://scripts/pace.gd")
const Together = preload("res://scripts/menu/together.gd")
const LOADING := "res://scenes/loading.tscn"
const TUTORIAL := "res://scenes/tutorial.tscn"
const EDITOR := "res://scenes/editor.tscn"
const Things = preload("res://scripts/menu/things.gd")
const STATUES := "res://scripts/acts/statue_page.gd"
const BURPS := ["burp_small", "burp_large", "burp_huge"]   # BABY, NORMAL, PRO
const LEVELS := ["BABY", "NORMAL", "PRO"]
# What Settings.difficulty does: BABY 2/3 of the jobs, NORMAL as tuned (won after 10 / 14 min), PRO never ends, gets harder and wants you drunk.
const LEVEL_LINES := ["A third fewer jobs. Sip your milk.", "The real thing. Fourteen minutes, no mercy.", "Endless. Stay drunk, last longest."]
const Clock = preload("res://scripts/party/clock.gd")
const MUSIC := "crowd_5"   # the user's recording, heard through the wall
const MUSIC_DB := -9.0
const BUS := "MenuMuffled"
const KEYS_NOTE := "Click or Enter to change a key. Esc goes back."
const PAPER := Color(0.94, 0.92, 0.84)
const INK := Color(0.1, 0.07, 0.09)
const RED := Color(0.75, 0.08, 0.05)
const LABEL_Y := 206.0
const STRIP_Y := 222.0

static var _greeted := false   # "One billion beers" once per launch

var font: Font
var marker: FontVariation
var stage: Stage
var ui := Control.new()
var page := "boot"
var panels := {}
var fade := ColorRect.new()
var fade_tw: Tween
var strip := ColorRect.new()   # bottom line: what the selected thing does
var hint := Label.new()
var press: Tape
var player := AudioStreamPlayer.new()   # blips
var music := AudioStreamPlayer.new()
var t := 0.0
var skip_boot := false
var busy := false              # a bottle is bursting, or the scene is changing
var hits := {}                 # page -> [Control] in the order of stage.things
var mug_tapes: Array[Tape] = []
var key_labels := {}           # action -> Label with its key, on the keys page
var key_note: Label
var waiting := ""              # the action whose new key is awaited
var name_tape: Tape            # "Player" on the settings page
var typing := false            # ... its name is being typed
var typed := ""
var typing_address := false    # ... it is the host's address, on the together page
var together: Together

func _ready() -> void:
	Settings.enter_act(0)
	Settings.night = {}
	(load("res://scripts/acts/acts.gd") as GDScript).prepare()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	font = f
	var fv := FontVariation.new()   # marker writing: a pixel between the letters
	fv.base_font = f
	fv.spacing_glyph = 1
	marker = fv
	stage = Stage.new(font)
	add_child(stage)
	var cl := CanvasLayer.new()
	add_child(cl)
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(ui)
	_build_ui()
	fade.color = Color.BLACK
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fl := CanvasLayer.new()
	fl.layer = 10
	add_child(fl)
	fl.add_child(fade)
	_build_sound()
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Together.note != "":   # thrown out of a co-op night: straight back with the reason
		fade.color.a = 0.0   # (only _boot() fades in)
		_show("together")
		together.say(Together.note)
		Together.note = ""
	else:
		_boot()

# ---------- sound ----------

func _build_sound() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050
	gen.buffer_length = 0.3
	player.stream = gen
	add_child(player)
	player.play()
	Sfx.warm_up()
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, BUS)
		var low := AudioEffectLowPassFilter.new()
		low.cutoff_hz = 650.0
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, low)
	var s := Sfx.stream(MUSIC)
	if s != null and not Settings.pane:   # (a copy of local co-op only passes through)
		s = s.duplicate()
		(s as AudioStreamOggVorbis).loop = true
		music.stream = s
		music.bus = BUS
		music.volume_db = -50.0
		add_child(music)
		music.play()
		create_tween().tween_property(music, "volume_db", MUSIC_DB, 2.5)

func _exit_tree() -> void:
	music.stop()
	var i := AudioServer.get_bus_index(BUS)
	if i > 0:
		AudioServer.remove_bus(i)

func _blip(freq: float, len := 0.06) -> void:
	var pb := player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb == null:
		return
	var n := mini(int(22050 * len), pb.get_frames_available())
	for i in n:
		var v := 0.15 * (1.0 if fmod(i * freq / 22050.0, 1.0) < 0.5 else -1.0) * (1.0 - float(i) / n)
		pb.push_frame(Vector2(v, v))

# ---------- UI ----------

func _panel(name: String) -> Control:
	var p := Control.new()
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	ui.add_child(p)
	panels[name] = p
	return p

func _tape(p: Control, text: String, at: Vector2, px := 14) -> Tape:
	var l := Tape.new(marker, text, at, px)
	p.add_child(l)
	return l

func _build_ui() -> void:
	var boot := _panel("boot")
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boot.add_child(black)
	boot.add_child(preload("res://scripts/menu/splash.gd").new(marker))

	strip.color = Color(0.03, 0.015, 0.04, 0.82)
	strip.position = Vector2(0, STRIP_Y)
	strip.size = Vector2(320, 240 - STRIP_Y)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(strip)
	hint.position = Vector2(60, STRIP_Y)
	hint.size = Vector2(254, 16)
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(hint)

	var tp := _panel("title")
	press = _tape(tp, "PRESS START", Vector2(160, 212), 16)
	press.hot = true

	var mp := _panel("menu")
	_tape(mp, "MAIN MENU", Vector2(160, 14), 14)
	var editor := ResourceLoader.exists(EDITOR)   # the download comes without it (export_presets.cfg)
	var at := _spread("menu", ["PLAY", "TUTORIAL", "SETTINGS", "EDITOR", "QUIT"] if editor else ["PLAY", "TUTORIAL", "SETTINGS", "QUIT"], 10)
	_thing(mp, "menu", 0, "PLAY", "Open one. The party starts.", func() -> void: _show("play"), 10, at[0])
	_thing(mp, "menu", 1, "TUTORIAL", "Empty house. Nico explains.", func() -> void: _leave(TUTORIAL), 10, at[1])
	_thing(mp, "menu", 2, "SETTINGS", "Sound, mouse and keys.", func() -> void: _show("settings"), 10, at[2])
	if editor:
		_thing(mp, "menu", 3, "EDITOR", "Rearrange the house.", func() -> void: _leave(EDITOR), 10, at[3])
	_thing(mp, "menu", at.size() - 1, "QUIT", "Drink some water and go to bed.", _quit, 10, at[-1])
	var statues: Button = null
	if ResourceLoader.exists(STATUES):
		statues = _strip_button(mp, "menu", "STATUES", 34.0, "What you have won for good.", _open_statues)
	_row_focus("menu", statues)

	var pp := _panel("play")
	_tape(pp, "WHO IS IN?", Vector2(160, 14), 14)
	_thing(pp, "play", 0, "ALONE", "You and seven flatmates.", func() -> void: _smash("play", 0, func() -> void: _show("difficulty")))
	_thing(pp, "play", 1, "TOGETHER", "Two to four players, one night.", func() -> void: _show("together"))
	_row_focus("play", _back(pp, "play"))

	var dp := _panel("difficulty")
	_tape(dp, "CHOOSE YOUR POISON", Vector2(160, 14), 14)
	for i in 3:
		_thing(dp, "difficulty", i, LEVELS[i],
			LEVEL_LINES[i] if i != 2 or Settings.best_time() <= 0.0 else "Endless. Stay drunk. Your best: " + Clock.text(Settings.best_time()), _choose.bind(i))
	_row_focus("difficulty", _back(dp, "difficulty", "Alone or together?"))

	# Its two things stand where the bottles of the difficulty page stood (the camera stays there).
	var ap := _panel("acts")
	_tape(ap, "HOW MUCH NIGHT?", Vector2(160, 14), 14)
	stage.things["acts"] = [stage._place(Things.house(), 1.22), stage._place(Things.stereo(), 1.78)]
	for d: Dictionary in stage.things["acts"]:
		(d["node"] as Node3D).visible = false
	_thing(ap, "acts", 0, "THREE ACTS", "Set up, party, clean up before Marc.", _pick_acts.bind(0), 12)
	_thing(ap, "acts", 1, "JUST THE PARTY", "Straight to the party, nothing else.", _pick_acts.bind(1), 12)
	_row_focus("acts", _back(ap, "acts", "Another poison?"))

	var sp := _panel("settings")
	_tape(sp, "SETTINGS", Vector2(160, 14), 14)
	var st := _spread("settings", ["SOUND 100%", "SENSITIVITY x3.0", "KEYS"], 12)
	for i in 2:
		_setting(sp, i, st[i])
	_thing(sp, "settings", 2, "KEYS", "A stack of paper: change the keys.", func() -> void: _show("keys"), 12, st[2])
	var nb := _name_field(sp)
	hits["settings"].append(nb)   # left / right reach it after the papers, up from the papers too
	_row_focus("settings", _back(sp, "settings"))
	var papers: Control = hits["settings"][2]
	papers.focus_neighbor_top = papers.get_path_to(nb)
	nb.focus_neighbor_bottom = nb.get_path_to(papers)
	_refresh_settings()
	_build_keys(_panel("keys"))
	together = Together.new(self)
	add_child(together)
	together.build()

# Label centres below their things, pushed apart until none touches its neighbour (a chosen one grows by 3 px a side).
func _spread(pg: String, names: Array, px: int) -> Array[float]:
	var at: Array[float] = []
	var half: Array[float] = []
	for i in names.size():
		at.append(stage.screen_rect(pg, i).get_center().x)
		half.append(marker.get_string_size(names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5 + 7.0)
	for _pass in 60:
		for i in names.size() - 1:
			var over := half[i] + half[i + 1] + 6.0 - (at[i + 1] - at[i])
			if over > 0.0:
				at[i] -= over * 0.5
				at[i + 1] += over * 0.5
		for i in names.size():
			at[i] = clampf(at[i], half[i], 320.0 - half[i])
	return at

# Invisible button over a thing on the table and its tape below.
func _thing(p: Control, pg: String, i: int, text: String, line: String, cb: Callable, px := 14, x := -1.0) -> void:
	var r := _rect(pg, i)
	var tape := _tape(p, text, Vector2(r.get_center().x if x < 0.0 else x, LABEL_Y), px)
	var b := Button.new()
	_clear_style(b)
	var hit := r.merge(tape.rect()).grow(3)
	b.position = hit.position
	b.size = hit.size
	b.pressed.connect(func() -> void:
		if not busy:
			_blip(990, 0.1)
			cb.call())
	p.add_child(b)
	_hook(b, pg, i, tape, line)

# stage.screen_rect(); the "acts" page has no camera of its own, it is seen from the difficulty page's.
func _rect(pg: String, i: int) -> Rect2:
	if pg != "acts":
		return stage.screen_rect(pg, i)
	var keep: Array = stage.things["difficulty"]
	stage.things["difficulty"] = stage.things["acts"]
	var r := stage.screen_rect("difficulty", i)
	stage.things["difficulty"] = keep
	return r

func _hook(c: Control, pg: String, i: int, tape: Tape, line: String) -> void:
	c.set_meta("tape", tape)
	c.focus_entered.connect(func() -> void:
		tape.hot = true
		hint.text = line
		stage.focus(pg, i)
		_blip(660))
	c.focus_exited.connect(func() -> void: tape.hot = false)
	c.mouse_entered.connect(func() -> void:
		if not busy and not c.has_focus():
			c.grab_focus())
	if i >= 0:
		if not hits.has(pg):
			hits[pg] = []
		hits[pg].append(c)

func _clear_style(b: Button) -> void:
	for s: String in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())

func _back(p: Control, pg: String, line := "Back to the main menu.") -> Button:
	return _strip_button(p, pg, "BACK", 30.0, line, _go_back)

# A strip of tape at the left end of the bottom line.
func _strip_button(p: Control, pg: String, text: String, x: float, line: String, cb: Callable) -> Button:
	var tape := _tape(p, text, Vector2(x, STRIP_Y + 9), 12)
	var b := Button.new()
	_clear_style(b)
	b.position = tape.rect().position - Vector2(4, 3)
	b.size = tape.rect().size + Vector2(8, 6)
	b.pressed.connect(func() -> void:
		if not busy:
			cb.call())
	p.add_child(b)
	_hook(b, pg, -1, tape, line)
	return b

# Left / right walk along the table (and on to BACK); on the difficulty page down also reaches BACK.
func _row_focus(pg: String, back: Button) -> void:
	var row: Array = hits[pg].duplicate()
	if back != null:
		row.push_front(back)
	for i in row.size():
		var c: Control = row[i]
		var l: Control = row[posmod(i - 1, row.size())]
		var r: Control = row[(i + 1) % row.size()]
		c.focus_neighbor_left = c.get_path_to(l)
		c.focus_neighbor_right = c.get_path_to(r)
		c.focus_previous = c.get_path_to(l)
		c.focus_next = c.get_path_to(r)
		c.focus_neighbor_top = NodePath(".")
		c.focus_neighbor_bottom = c.get_path_to(back) if back != null else NodePath(".")
	if back != null:
		back.focus_neighbor_top = back.get_path_to(row[2])
		back.focus_neighbor_bottom = NodePath(".")

# ---------- settings: two mugs to fill, a stack of paper with the keys ----------

func _setting(p: Control, i: int, x: float) -> void:
	var r := stage.screen_rect("settings", i)
	var tape := _tape(p, "", Vector2(x, LABEL_Y), 12)
	mug_tapes.append(tape)
	var c := Control.new()
	c.focus_mode = Control.FOCUS_ALL
	c.position = Vector2(r.get_center().x - 36, r.position.y - 6)
	c.size = Vector2(72, LABEL_Y + 11 - c.position.y)
	c.gui_input.connect(_setting_input.bind(c, i, r))
	p.add_child(c)
	_hook(c, "settings", i, tape, ["Up / down or drag: louder, quieter.", "Up / down or drag: faster, slower."][i])

func _setting_input(e: InputEvent, c: Control, i: int, r: Rect2) -> void:
	var step := 0
	if e.is_action_pressed("ui_up", true) or e.is_action_pressed("ui_accept"):
		step = 1
	elif e.is_action_pressed("ui_down", true):
		step = -1
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			step = 1
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step = -1
	if step != 0:
		c.accept_event()
		var k := _level_of(i) + step * 0.05
		_pour(i, 0.0 if k > 1.001 and e.is_action("ui_accept") else k)
	elif e is InputEventMouseButton or e is InputEventMouseMotion:
		var held := (e as InputEventMouse).button_mask & MOUSE_BUTTON_MASK_LEFT
		var y: float = c.position.y + (e as InputEventMouse).position.y
		if held and (y < r.end.y + 4 or e is InputEventMouseMotion):
			var full := r.size.y * 0.86   # the brim is a little above a full mug
			_pour(i, snappedf((r.end.y - r.size.y * 0.06 - y) / full, 0.05))

func _level_of(i: int) -> float:
	return Settings.volume if i == 0 else inverse_lerp(0.2, 3.0, Settings.sensitivity)

func _pour(i: int, k: float) -> void:
	k = clampf(k, 0.0, 1.0)
	if is_equal_approx(k, _level_of(i)):
		return
	if i == 0:
		Settings.volume = k
	else:
		Settings.sensitivity = lerpf(0.2, 3.0, k)
	_changed(500.0 + k * 200.0)

func _changed(freq: float) -> void:
	Settings.save()
	_refresh_settings()
	_blip(freq, 0.03)

func _refresh_settings() -> void:
	stage.set_glass(0, _level_of(0))
	stage.set_glass(1, _level_of(1))
	mug_tapes[0].text = "SOUND %d%%" % roundi(Settings.volume * 100.0)
	mug_tapes[1].text = "SENSITIVITY x%.1f" % Settings.sensitivity
	_show_name()

# ---------- settings: the player's name, on a strip of tape under the title ----------

func _name_field(p: Control) -> Button:
	name_tape = _tape(p, "Player", Vector2(160, 36), 12)
	var b := Button.new()
	_clear_style(b)
	b.position = Vector2(90, 27)
	b.size = Vector2(140, 19)
	b.pressed.connect(_start_typing)
	p.add_child(b)
	b.set_meta("tape", name_tape)
	b.focus_entered.connect(func() -> void:
		name_tape.hot = true
		hint.text = "Who is playing? Click or Enter to type."
		stage.focus("settings", -1)
		_blip(660))
	b.focus_exited.connect(func() -> void: name_tape.hot = false)
	b.mouse_entered.connect(func() -> void:
		if not busy and not b.has_focus():
			b.grab_focus())
	return b

func _start_typing(address := false) -> void:
	typing = true
	typing_address = address
	typed = Together.address if address else Settings.player_name
	hint.text = "Enter keeps it, Esc forgets it."
	_blip(990, 0.1)
	_show_typed()

func _show_typed() -> void:
	if typing_address:
		together.show_address()
	else:
		_show_name()

# What may be typed: a name, or an IP / host name.
func _typable(text: String) -> String:
	if not typing_address:
		return Settings.clean_name(text)
	return RegEx.create_from_string("[^A-Za-z0-9.:_-]").sub(text, "", true).left(40)

func _show_name() -> void:
	if typing:
		name_tape.text = "Player: %s_" % typed
	else:
		name_tape.text = "Player" if Settings.player_name == "" else "Player: " + Settings.player_name

func _stop_typing(keep: bool) -> void:
	typing = false
	if typing_address:
		if keep:
			together.keep_address(typed)
		together.say("")
		hint.text = "The host's IP or name. Enter to type."
	else:
		if keep:
			Settings.player_name = typed.strip_edges()
			Settings.save()
		hint.text = "Who is playing? Click or Enter to type."
	_blip(880 if keep else 440, 0.08)
	_show_typed()

# Everything is caught while the name is typed: no menu shortcut fires. A left click keeps it, a right click does not.
func _catch_name(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_stop_typing(mb.button_index == MOUSE_BUTTON_LEFT)
		return
	if not (e is InputEventKey and e.pressed):
		if e is InputEventJoypadButton and e.pressed:
			_stop_typing(e.is_action_pressed("ui_accept"))
		return
	var k := e as InputEventKey
	if k.keycode == KEY_ESCAPE:
		_stop_typing(false)
	elif k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		if not k.echo:
			_stop_typing(true)
	elif k.keycode == KEY_BACKSPACE:
		typed = typed.left(-1)
		_show_typed()
	elif typing_address and k.keycode == KEY_V and (k.meta_pressed or k.ctrl_pressed):
		typed = _typable(typed + DisplayServer.clipboard_get().strip_edges())
		_show_typed()
	elif k.unicode >= 32:
		typed = _typable(typed + String.chr(k.unicode))
		_show_typed()

# ---------- keys: a sheet of paper, one row per action ----------

func _build_keys(p: Control) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(dim)
	for e: Array in [[Vector2(43, 6), Color(0, 0, 0, 0.5)], [Vector2(40, 3), PAPER]]:
		var sheet := ColorRect.new()
		sheet.position = e[0]
		sheet.size = Vector2(240, 234)
		sheet.color = e[1]
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(sheet)
	_paper_text(p, "KEYS", Rect2(40, 5, 240, 18), 14, HORIZONTAL_ALIGNMENT_CENTER).add_theme_font_override("font", marker)
	var rows: Array[Button] = []
	for a: String in Settings.KEYS:
		var y := 24.0 + rows.size() * 14.0
		var line := ColorRect.new()   # ruled paper
		line.position = Vector2(52, y + 13)
		line.size = Vector2(216, 1)
		line.color = Color(0.3, 0.45, 0.75, 0.35)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(line)
		var b := _paper_button(p, Settings.KEYS[a][1], Rect2(52, y, 216, 14))
		b.pressed.connect(_wait_for.bind(a))
		key_labels[a] = _paper_text(b, "", Rect2(0, 0, 212, 14), 10, HORIZONTAL_ALIGNMENT_RIGHT)
		rows.append(b)
	var reset := _paper_button(p, "RESET", Rect2(84, 196, 60, 15))
	reset.alignment = HORIZONTAL_ALIGNMENT_CENTER
	reset.pressed.connect(func() -> void:
		Settings.reset_keys()
		_blip(500, 0.1)
		_refresh_keys("All keys are back to normal."))
	var back := _paper_button(p, "BACK", Rect2(176, 196, 60, 15))
	back.alignment = HORIZONTAL_ALIGNMENT_CENTER
	back.pressed.connect(_go_back)
	key_note = _paper_text(p, "", Rect2(46, 214, 228, 20), 10, HORIZONTAL_ALIGNMENT_CENTER)
	key_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	key_note.size = Vector2(228, 20)
	for i in rows.size():
		var c := rows[i]
		var up: Control = rows[i - 1] if i > 0 else reset
		var down: Control = rows[i + 1] if i + 1 < rows.size() else reset
		c.focus_neighbor_top = c.get_path_to(up)
		c.focus_neighbor_bottom = c.get_path_to(down)
		c.focus_neighbor_left = NodePath(".")
		c.focus_neighbor_right = NodePath(".")
	for c: Button in [reset, back]:
		var other: Button = back if c == reset else reset
		c.focus_neighbor_left = c.get_path_to(other)
		c.focus_neighbor_right = c.get_path_to(other)
		c.focus_neighbor_top = c.get_path_to(rows[-1])
		c.focus_neighbor_bottom = c.get_path_to(rows[0])
	var all: Array = rows.duplicate()
	all.append(reset)
	all.append(back)
	for i in all.size():
		var c: Control = all[i]
		c.focus_next = c.get_path_to(all[(i + 1) % all.size()])
		c.focus_previous = c.get_path_to(all[i - 1])
	hits["keys"] = all

func _paper_text(p: Control, text: String, r: Rect2, px: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.text = text
	l.position = r.position
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", INK)
	l.add_theme_constant_override("line_spacing", -2)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	l.size = r.size
	return l

# A line on the paper; the chosen one is marked with a highlighter (drawn over the text, so see-through).
func _paper_button(p: Control, text: String, r: Rect2) -> Button:
	var b := Button.new()
	_clear_style(b)
	var mark := StyleBoxFlat.new()
	mark.bg_color = Color(1.0, 0.75, 0.0, 0.4)
	b.add_theme_stylebox_override("focus", mark)
	for s: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(s, INK)
	b.add_theme_font_size_override("font_size", 10)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = text
	p.add_child(b)
	b.position = r.position
	b.size = r.size
	b.focus_entered.connect(func() -> void: _blip(660))
	b.mouse_entered.connect(func() -> void:
		if not b.has_focus():
			b.grab_focus())
	return b

func _refresh_keys(note := KEYS_NOTE, changed: Array = []) -> void:
	for a: String in key_labels:
		var l: Label = key_labels[a]
		l.text = "press a key..." if a == waiting else Settings.key_name(a)
		l.add_theme_color_override("font_color", RED if a == waiting or a in changed else INK)
	key_note.text = note

func _wait_for(action: String) -> void:
	waiting = action
	_blip(990, 0.1)
	_refresh_keys("Press a key for \"%s\". Esc cancels." % Settings.KEYS[action][1])

# Everything is caught while a row waits for its key.
func _catch_key(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	var a := waiting
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			waiting = ""
			_refresh_keys()
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var k: int = (e as InputEventKey).keycode
	if k == KEY_ESCAPE:
		waiting = ""
		_blip(440, 0.08)
		_refresh_keys()
		return
	var other := Settings.action_of(k)
	if not Settings.rebind(a, k):
		_blip(220, 0.12)
		key_note.text = "%s is taken by the game. Try another." % (OS.get_keycode_string(k as Key) if k != KEY_NONE else "That one")
		return
	waiting = ""
	_blip(880, 0.1)
	if other != "" and other != a:
		_refresh_keys("Swapped: \"%s\" is now %s." % [Settings.KEYS[other][1], Settings.key_name(other)], [a, other])
	else:
		_refresh_keys("Done.", [a])

# ---------- flow ----------

func _show(name: String) -> void:
	page = name
	busy = false
	var instant: bool = name == "title"
	stage.go(name, instant)
	stage.focus("menu", -1)
	for k: String in panels:
		panels[k].visible = k == name
	strip.visible = name in ["menu", "play", "difficulty", "acts", "settings", "together", "lobby"]
	hint.visible = strip.visible
	if name == "title":
		if not _greeted:
			_greeted = true
			Sfx.play(self, "one_billion_beers")
		stage.cheer()
	if name in ["menu", "play", "difficulty", "acts"]:
		stage.restore()
	if name == "acts":
		for d: Dictionary in stage.things["difficulty"]:
			(d["node"] as Node3D).visible = false
	for d: Dictionary in stage.things["acts"]:
		(d["node"] as Node3D).visible = name == "acts"
	if name == "keys":
		_refresh_keys()
	if hits.has(name):
		var first: int = Settings.difficulty if name == "difficulty" else (0 if Settings.acts or name != "acts" else 1)
		(hits[name][first] as Control).grab_focus()

func _smash(pg: String, i: int, then: Callable) -> void:
	busy = true
	Sfx.smash(self)
	stage.smash(pg, i)
	await get_tree().create_timer(0.6).timeout
	then.call()

func _choose(level: int) -> void:
	Settings.difficulty = level
	Settings.save()
	_refresh_settings()
	get_tree().create_timer(0.35).timeout.connect(func() -> void:
		Sfx.play(self, BURPS[level])
		stage.cheer(true))
	_smash("difficulty", level, _play if level == 2 or Net.running or Settings.quick else _ask_acts)

func _ask_acts() -> void:
	await get_tree().create_timer(0.8).timeout   # the burp and the laugh
	_show("acts")

func _pick_acts(i: int) -> void:
	Settings.acts = i == 0
	Settings.save()
	busy = true   # nothing to smash here
	stage.cheer(true)
	_play()

# The camera flies to the trophy shelf; while it is there, keys and clicks are acts/statue_page.gd's.
func _open_statues() -> void:
	var s: Control = load(STATUES).new()
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.set("stage", stage)
	page = "statues"
	stage.focus("menu", -1)
	stage.go("statues")
	for k: String in panels:
		panels[k].visible = false
	strip.visible = false
	hint.visible = false
	s.connect("closed", func() -> void:
		s.queue_free()
		_show("menu")
		(hits["menu"][0] as Control).grab_focus())
	ui.add_child(s)

func _play() -> void:
	await get_tree().create_timer(0.5).timeout   # the burp and the laugh
	Settings.begin_night()
	_leave(LOADING)

func _leave(scene: String) -> void:
	busy = true
	create_tween().tween_property(music, "volume_db", -50.0, 0.5)
	await _fade(1.0, 0.45)
	get_tree().change_scene_to_file(scene)

func _quit() -> void:
	busy = true
	await _fade(1.0, 0.3)
	get_tree().quit()

func _go_back() -> void:
	_blip(440, 0.08)
	if page == "keys":
		_show("settings")
		(hits["settings"][2] as Control).grab_focus()
	elif page == "lobby":
		together.leave()
		_show("together")
	else:
		if page == "together":
			together.leave()
		_show("difficulty" if page == "acts" else "play" if page in ["together", "difficulty"] else "menu")

# Timer signal (not tween.finished), so a killed tween never strands a waiting coroutine.
func _fade(to: float, d := 0.5) -> Signal:
	if fade_tw:
		fade_tw.kill()
	fade_tw = create_tween()
	fade_tw.tween_property(fade, "color:a", to, d)
	return get_tree().create_timer(d).timeout

func _boot() -> void:
	_show("boot")
	fade.color.a = 1.0
	await _fade(0.0, 0.6)
	if skip_boot: return
	await get_tree().create_timer(1.4).timeout
	if skip_boot: return
	await _fade(1.0, 0.5)
	if skip_boot: return
	_show("title")
	await _fade(0.0, 0.5)

# Any fresh key / mouse button / joypad button press (no echo, no release).
func _is_any_press(e: InputEvent) -> bool:
	if e is InputEventKey: return (e as InputEventKey).pressed and not (e as InputEventKey).echo
	if e is InputEventMouseButton: return (e as InputEventMouseButton).pressed
	if e is InputEventJoypadButton: return (e as InputEventJoypadButton).pressed
	return false

# _input (not _unhandled_input) so GUI controls can't swallow these.
func _input(e: InputEvent) -> void:
	if page == "statues":
		return
	if busy:
		if _is_any_press(e):
			get_viewport().set_input_as_handled()
		return
	if waiting != "":
		_catch_key(e)
		return
	if typing:
		_catch_name(e)
		return
	if page == "keys" and e is InputEventMouseButton and e.pressed \
			and (e as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		get_viewport().set_input_as_handled()
		var f := get_viewport().gui_get_focus_owner()
		if f != null:
			var next := f.find_prev_valid_focus() if (e as InputEventMouseButton).button_index == MOUSE_BUTTON_WHEEL_UP else f.find_next_valid_focus()
			next.grab_focus()
		return
	if page in ["boot", "title"]:
		if not _is_any_press(e):
			return
		get_viewport().set_input_as_handled()   # don't also activate the newly focused item
		_blip(880, 0.12)
		if page == "boot":
			skip_boot = true
			if fade_tw:
				fade_tw.kill()
			fade.color.a = 0.0
			_show("title")
		else:
			_show("menu")
	elif page in ["play", "settings", "difficulty", "acts", "keys", "together", "lobby"] and e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()

func _process(dt: float) -> void:
	Pace.progress()   # the night is read while you are still in the menu
	t += dt
	press.visible = fmod(t, 1.0) < 0.7
	# keyboard focus can be lost by clicking next to everything: the next arrow key brings it back
	if hits.has(page) and not busy and get_viewport().gui_get_focus_owner() == null:
		(hits[page][0] as Control).grab_focus()
