# The menu's two co-op pages: "together" (one screen with phones: scripts/local/shell.gd / host a night / join one at an address) and "lobby" (up to four places, the
# players' real rigs stand in the set, stage.set_lobby()). Talks to Net; menu.gd owns the flow, input and the pages.
extends Node

const Looks = preload("res://scripts/net/looks.gd")
const Tape = preload("res://scripts/menu/tape.gd")
const CFG := "user://lobby.cfg"     # the last address and my look
const LOCAL := "res://scenes/local.tscn"
const LEVELS := ["BABY", "NORMAL", "PRO"]
const PLACES := 4
const ANSWER := 8.0                 # s to wait for a host
const NAME_Y := 181.0
const ROW_Y := 198.0
const ACTS_Y := 214.0               # the row under the level: three acts or just the party

static var address := ""
static var look := -1
static var note := ""               # what the next menu has to say on the Together page (the host left while loading)

var menu: Node                      # menu.gd
var level := 1
var waiting := 0.0                  # > 0: s left until a join is given up
var said: Tape                      # an error, on the together page
var address_tape: Tape
var head_tape: Tape                 # lobby: the host's address, or whose night it is
var names: Array[Tape] = []
var marks: Array[Tape] = []         # "HOST", "YOU"
var level_tape: Tape
var acts_tape: Tape                 # host: the switch; a friend: the host's level and acts
var b_acts: Button
var start_tape: Tape
var friend_tape: Tape
var unfriend_tape: Tape
var b_unfriend: Button
var wait_tape: Tape
var b_address: Button
var b_look: Button
var b_level: Button
var b_start: Button
var b_friend: Button
var b_back: Button
var arrows: Array[Button] = []

func _init(m: Node) -> void:
	menu = m
	if look < 0:
		var cfg := ConfigFile.new()
		cfg.load(CFG)
		address = str(cfg.get_value("lobby", "address", ""))
		look = posmod(int(cfg.get_value("lobby", "look", randi())), Looks.COUNT)

func _keep() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("lobby", "address", address)
	cfg.set_value("lobby", "look", look)
	cfg.save(CFG)

func build() -> void:
	if Net.on and not Net.quick and not Net.returning:   # back from a night: nobody is in a lobby yet
		Net.leave()
	_build_together(menu._panel("together"))
	_build_lobby(menu._panel("lobby"))
	Net.roster_changed.connect(_roster)
	Net.failed.connect(_failed)
	Net.night_starting.connect(_night)
	Net.host_lost.connect(_host_lost)

# ---------- together: host or join ----------

func _build_together(p: Control) -> void:
	menu._tape(p, "TOGETHER", Vector2(160, 14), 14)
	menu._thing(p, "together", 0, "ONE SCREEN", "2 to 4 players here, phones are controllers.", func() -> void: menu._leave(LOCAL), 12)
	menu._thing(p, "together", 1, "HOST A NIGHT", "Your house. Up to three friends.", host, 12)
	menu._thing(p, "together", 2, "JOIN", "Ring the bell at that address.", join, 12)
	address_tape = menu._tape(p, "", Vector2(160, 36), 12)
	b_address = _button(p, Rect2(60, 27, 200, 19), func() -> void: menu._start_typing(true))
	menu._hook(b_address, "together", -1, address_tape, "The host's IP or name. Enter to type.")
	said = menu._tape(p, "", Vector2(160, 60), 10)
	menu.hits["together"].append(b_address)
	var back: Button = menu._back(p, "together", "Alone or together?")
	menu._row_focus("together", back)
	for i in 3:
		var c: Control = menu.hits["together"][i]
		c.focus_neighbor_top = c.get_path_to(b_address)
	b_address.focus_neighbor_bottom = b_address.get_path_to(menu.hits["together"][2])
	show_address()
	say("")

func show_address() -> void:
	if menu.typing and menu.typing_address:
		address_tape.text = "Address: %s_" % menu.typed
	else:
		address_tape.text = "Address: " + (address if address != "" else "...")

func keep_address(text: String) -> void:
	address = text.strip_edges()
	_keep()

func say(text: String) -> void:
	said.text = text
	said.visible = text != ""

func host() -> void:
	waiting = 0.0
	say("")
	if Net.host(Settings.player_name, look) == OK:
		level = Settings.difficulty
		_enter()

func join() -> void:
	if address == "":
		b_address.grab_focus()
		menu._start_typing(true)
		say("Type the host's address first")
		return
	say("Ringing the bell...")
	if Net.join(address, Settings.player_name, look) == OK:
		waiting = ANSWER

func _failed(why: String) -> void:
	waiting = 0.0
	if menu.page == "lobby":
		menu._show("together")
	say(why)

func _host_lost() -> void:
	if menu.page in ["lobby", "together"]:
		waiting = 0.0
		menu._show("together")
		say("The host has left")

# Out of the lobby, or a join given up.
func leave() -> void:
	waiting = 0.0
	Net.leave()
	say("")

func _process(dt: float) -> void:
	if waiting > 0.0:
		waiting -= dt
		if waiting <= 0.0:
			leave()
			say("Nobody answers there")

# ---------- the lobby ----------

func _build_lobby(p: Control) -> void:
	head_tape = menu._tape(p, "", Vector2(160, 12), 12)
	for i in PLACES:
		var x: float = menu.stage.lobby_screen(i)
		marks.append(menu._tape(p, "HOST", Vector2(x, 32), 10))
		names.append(menu._tape(p, "free", Vector2(x, NAME_Y), 10))
	for d: int in [-1, 1]:
		var a := _button(p, Rect2(0, NAME_Y - 36, 16, 20), _flip.bind(d))
		a.focus_mode = Control.FOCUS_NONE
		a.text = "<" if d < 0 else ">"
		a.add_theme_font_override("font", menu.marker)
		a.add_theme_font_size_override("font_size", 16)
		for s: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			a.add_theme_color_override(s, Tape.YELLOW)
		a.add_theme_color_override("font_outline_color", Tape.INK)
		a.add_theme_constant_override("outline_size", 4)
		arrows.append(a)
	# my look: the focus sits on my own name
	b_look = _button(p, Rect2(0, NAME_Y - 10, 70, 20), Callable())
	menu._hook(b_look, "lobby", -1, names[0], "Left / right: how you look tonight.")
	menu.hits["lobby"] = [b_look]
	level_tape = menu._tape(p, "", Vector2(160, ROW_Y), 10)
	b_level = _button(p, Rect2(110, ROW_Y - 8, 100, 16), func() -> void: _set_level(1))
	menu._hook(b_level, "lobby", -1, level_tape, "Left / right: how hard the night is.")
	acts_tape = menu._tape(p, "", Vector2(160, ACTS_Y), 10)
	b_acts = _button(p, Rect2(100, ACTS_Y - 8, 120, 16), func() -> void: _set_acts(1))
	menu._hook(b_acts, "lobby", -1, acts_tape, "Left / right: all three acts, or just the party.")
	start_tape = menu._tape(p, "START", Vector2(277, ROW_Y), 14)
	b_start = _button(p, Rect2(246, ROW_Y - 10, 62, 20), _start)
	menu._hook(b_start, "lobby", -1, start_tape, "Everybody in: the night begins.")
	friend_tape = menu._tape(p, "+ TEST FRIEND", Vector2(44, ROW_Y), 10)
	b_friend = _button(p, Rect2(4, ROW_Y - 9, 80, 18), func() -> void: Net.call("add_bot"))
	menu._hook(b_friend, "lobby", -1, friend_tape, "A pretend friend, for trying out.")
	unfriend_tape = menu._tape(p, "-", Vector2(96, ROW_Y), 12)
	b_unfriend = _button(p, Rect2(87, ROW_Y - 9, 18, 18), func() -> void: Net.get_node("Bots").remove_last())
	menu._hook(b_unfriend, "lobby", -1, unfriend_tape, "Send a test friend home.")
	wait_tape = menu._tape(p, "Waiting for the host", Vector2(160, ROW_Y), 12)
	b_back = menu._back(p, "lobby", "Leave this night.")
	for c: Button in [b_look, b_start, b_friend, b_unfriend, b_back]:
		c.gui_input.connect(_side.bind(c, _flip))
	b_level.gui_input.connect(_side.bind(b_level, _set_level))
	b_acts.gui_input.connect(_side.bind(b_acts, _set_acts))

func _button(p: Control, r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	menu._clear_style(b)
	b.position = r.position
	b.size = r.size
	if cb.is_valid():
		b.pressed.connect(func() -> void:
			if not menu.busy:
				menu._blip(990, 0.1)
				cb.call())
	p.add_child(b)
	return b

func _side(e: InputEvent, c: Control, turn: Callable) -> void:
	var d := 0
	if e.is_action_pressed("ui_left", true):
		d = -1
	elif e.is_action_pressed("ui_right", true):
		d = 1
	if d != 0:
		c.accept_event()
		if not menu.busy:
			turn.call(d)

func _flip(d: int) -> void:
	look = posmod(look + d, Looks.COUNT)
	_keep()
	menu._blip(770, 0.05)
	Net.change_look(look)

func _set_level(d: int) -> void:
	level = posmod(level + d, LEVELS.size())
	menu._blip(500.0 + level * 120.0, 0.05)
	Net.show_plan(level, Settings.acts)
	_refresh()   # PRO has no acts

func _set_acts(_d: int) -> void:
	Settings.acts = not Settings.acts
	Settings.save()
	menu._blip(620, 0.05)
	Net.show_plan(level, Settings.acts)
	_refresh()

func _enter() -> void:
	menu._show("lobby")
	Net.show_plan(level, Settings.acts)   # (does nothing for a friend)
	_refresh()
	(b_start if Net.is_host() else b_look).grab_focus()

func _roster() -> void:
	if menu.page == "together" and Net.on and not Net.is_host() and Net.roster.has(Net.me()):
		waiting = 0.0
		say("")
		_enter()
	elif menu.page == "lobby":
		_refresh()

func _refresh() -> void:
	var ids: Array = Net.roster.keys()
	ids.sort()
	var looks: Array = [-1, -1, -1, -1]
	var mine := 0
	for i in PLACES:
		var id: int = ids[i] if i < ids.size() else 0
		var r: Dictionary = Net.roster.get(id, {})
		names[i].text = str(r.get("name", "free"))
		marks[i].text = "HOST" if id == 1 else "YOU"
		marks[i].visible = id == 1 or (id != 0 and id == Net.me())
		if not r.is_empty():
			looks[i] = int(r.look)
			if id == Net.me():
				mine = i
	menu.stage.set_lobby(looks)
	var x: float = menu.stage.lobby_screen(mine)
	b_look.position.x = x - b_look.size.x * 0.5
	arrows[0].position.x = x - 36
	arrows[1].position.x = x + 20
	(b_look.get_meta("tape") as Tape).hot = false
	b_look.set_meta("tape", names[mine])
	names[mine].hot = b_look.has_focus()
	var hosting: bool = Net.is_host()
	head_tape.text = "Friends join at " + _addresses() if hosting else "%s's night" % str(Net.roster.get(1, {}).get("name", "The host"))
	level_tape.text = "< %s >" % LEVELS[level]
	level_tape.visible = hosting
	b_level.visible = hosting
	start_tape.visible = hosting
	start_tape.modulate.a = 1.0 if ids.size() >= 2 else 0.55
	b_start.visible = hosting
	var bot: bool = hosting and Net.has_method("add_bot") and ids.size() < PLACES
	friend_tape.visible = bot
	if not bot and b_friend.has_focus():
		b_start.grab_focus()
	b_friend.visible = bot
	var bots: bool = hosting and Net.has_node("Bots") and not Net.get_node("Bots").bots.is_empty()
	unfriend_tape.visible = bots
	if not bots and b_unfriend.has_focus():
		b_start.grab_focus()
	b_unfriend.visible = bots
	wait_tape.visible = not hosting
	var plan: Array = Net.roster.get(1, {}).get("plan", [])
	var switch: bool = hosting and level < 2
	if hosting:
		acts_tape.text = "< %s >" % _acts_name(Settings.acts)
		acts_tape.visible = switch
	else:
		acts_tape.visible = plan.size() == 2
		if acts_tape.visible:
			acts_tape.text = LEVELS[int(plan[0])] + (", " + _acts_name(plan[1]) if int(plan[0]) < 2 else "")
	if not switch and b_acts.has_focus():
		b_level.grab_focus()
	b_acts.visible = switch
	# up / down walk through what is there
	var row: Array = [b_look]
	for c: Button in [b_level, b_acts, b_start, b_friend, b_unfriend, b_back]:
		if c == b_back or (hosting and (c != b_acts or switch) and (c != b_friend or bot) and (c != b_unfriend or bots)):
			row.append(c)
	for i in row.size():
		var c: Control = row[i]
		var down: NodePath = c.get_path_to(row[(i + 1) % row.size()])
		var up: NodePath = c.get_path_to(row[i - 1])
		c.focus_neighbor_bottom = down
		c.focus_next = down
		c.focus_neighbor_top = up
		c.focus_previous = up

func _acts_name(on: bool) -> String:
	return "THREE ACTS" if on else "JUST THE PARTY"

# The addresses of this computer in the home network.
func _addresses() -> String:
	var out: Array[String] = []
	for a: String in IP.get_local_addresses():
		var n := a.split(".")
		if n.size() == 4 and (n[0] == "10" or a.begins_with("192.168.") or (n[0] == "172" and int(n[1]) >= 16 and int(n[1]) <= 31)):
			out.append(a)
	out.sort_custom(func(a: String, b: String) -> bool: return a.begins_with("192.168.") and not b.begins_with("192.168."))
	return " or ".join(out.slice(0, 2)) if not out.is_empty() else "... (no network)"

func _start() -> void:
	if Net.roster.size() < 2:
		menu.hint.text = "Start needs at least two players."
		return
	Net.start_night(level)

func _night() -> void:
	menu.stage.cheer(true)
	menu._leave(menu.LOADING)
