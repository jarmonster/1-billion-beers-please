# Game over screens (party.gd module). show_ending(lame_word()) when the fun is gone (limit "fun"): the music
# stops, everyone walks out, the picture turns grey. show_ending("BUSTED") after the arrest, "WASTED" when the ambulance had to
# come twice (ambulance.gd; whoever ends the night otherwise sets party.lost_by first). Then the next morning: the
# group chat recaps the night (recap.gd) and offers "Play again" / "Menu".
# show_ending("SURVIVED"): the night is won (party.survived): the music and the people stay, the picture keeps its colours.
# A PRO night that was longer than the player's best is a new record (only nights that are recorded, night_log.gd: no tests).
# Co-op: the host decides and tells everybody (net_show), so all see the same screen, word and chat at the same moment; the
# card has the team's figures and each one's own drunkenness and nerves. Afterwards the host takes everybody back to the lobby
# or ends it; a client may leave for the menu. A friend leaving gets a line, the host leaving ends the night on the clients.
# A won act 2 of a night in three acts goes on to act 3 instead (the host takes everybody, once all have seen the end).
# Command line (tests): `-- --end=SURVIVED|WACK|...[@s]`, `--to-lobby` presses "Lobby" on the host a moment later.
extends Node

const Sfx = preload("res://scripts/sfx.gd")
const Chat = preload("res://scripts/intro/group_chat.gd")
const Recap = preload("res://scripts/party/recap.gd")
const Clock = preload("res://scripts/party/clock.gd")
const Together = preload("res://scripts/menu/together.gd")
const Splash = preload("res://scripts/party/splash/kit.gd")

const Rooms = preload("res://scripts/rooms.gd")
const MAIN := "res://scenes/loading.tscn"   # the group chat, then the game
const MENU := "res://scenes/menu.tscn"
const GREY_SH := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform float k = 0.0;
void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.3, 0.59, 0.11));
	COLOR = vec4(mix(c, vec3(l), k) * (1.0 - 0.35 * k), 1.0);
}"

# The party died of boredom, one of these words; every other kind has its own cause.
const WORDS := ["WACK", "LAME", "BOOOOORING"]
# The user's choice of the designs in party/splash/ (all 18: docs/designs/splash.html); they take turns.
const SPLASH := {"BUSTED": [1, 2, 3], "WASTED": [1, 2, 3], "SURVIVED": [1, 3], "LAME": [2, 3], "WACK": [1], "BOOOOORING": [2]}
static var _last_word := ""

var party: Node
var shown := ""   # "" until the game is over
var layer: CanvasLayer
var record := false
var _coming := {}         # kind -> variant chosen for tonight
var variant := 0          # of the splash screen
var picture: Texture2D    # what it shows of the night; the arrest film sets its own
var _test := -1.0
var _test_kind := ""

const NET := ["net_show", "net_lobby"]

func setup(p: Node) -> void:
	party = p
	party.limit.connect(func(m: String) -> void:
		if m == "fun":
			show_ending(lame_word()))
	if Net.running:
		Net.friend_left.connect(_friend_left)
		Net.host_lost.connect(_host_lost)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--end="):
			_test_kind = a.get_slice("=", 1).get_slice("@", 0)
			_test = float(a.get_slice("@", 1)) if "@" in a else 2.0
	set_process(_test > 0.0 and not Settings.act in [1, 3])

func _process(dt: float) -> void:
	if not Net.client() and (not Net.running or Net.going):
		_test -= dt
		if _test <= 0.0:
			set_process(false)
			party.survived = _test_kind == "SURVIVED"
			if party.survived:
				party.lost_by = "survived"
			show_ending(_test_kind)

func lame_word() -> String:
	var w := WORDS.duplicate()
	w.erase(_last_word)
	_last_word = w.pick_random()
	return _last_word

# Real seconds (unaffected by the slow motion).
func _sleep(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout

func show_ending(kind: String) -> void:
	if shown != "" or Net.client():   # (co-op: the host says so, net_show)
		return
	shown = kind
	var jobs := get_tree().get_first_node_in_group("jobs")
	if Net.running:
		party.seize("ending")   # closes everybody's games
		var t := 0.0
		while jobs != null and t < 8.0 and Net.players().any(func(p: Node) -> bool: return Net.as_player(p, func() -> bool: return jobs.busy)):
			t += 0.2
			await _sleep(0.2)
	while jobs != null and jobs.busy:
		await _sleep(0.2)
	if party.lost_by == "":
		party.lost_by = "fun" if WORDS.has(kind) else "police"
	party.stage = "ending"   # nothing else may take over any more
	var open_jobs: Array = jobs.active.keys() if jobs != null else []   # for the recap
	var key_at: String = jobs.key_at if jobs != null else "fridge"
	var data := {}
	if Net.running:
		data = Recap.team(party, open_jobs, party.get_node("night_log").deeds)
		data.merge({"lost_by": party.lost_by, "time": party.stats["time"], "variant": _pick(kind), "level": Settings.difficulty, "team": party.get_node("clock").team})
		Net.tell(null, "ending", "net_show", [kind, data])
	await _show(kind, data, open_jobs, key_at)

# Client: the host's ending.
func net_show(kind: String, data: Dictionary) -> void:
	if shown != "":
		return
	shown = kind
	var jobs := get_tree().get_first_node_in_group("jobs")
	while jobs != null and jobs.busy:
		await _sleep(0.2)
	party.lost_by = data.lost_by
	party.stats["time"] = data.time
	party.everybody = "ending"
	await _show(kind, data, [], "fridge")

# The screen itself, on every computer. data = {} alone, else what the host put together.
func _show(kind: String, data: Dictionary, open_jobs: Array, key_at: String) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var won := kind == "SURVIVED"
	var team: int = data.get("team", 1)
	if Settings.difficulty == 2 and party.get_node("night_log").real:
		record = Clock.record(party.stats["time"], team)
	if Net.running:
		party.get_node("drunk_fx").clear()
		get_tree().call_group("pause_menu", "queue_free")
	var player := Net.local() if Net.running else Net.who()
	if player != null:
		if bool(player.get("_sitting")):
			player.stand()
		player.frozen = true
	if jobs != null:
		jobs.events = false
		var phone: Node = jobs.get_node_or_null("phone")
		if phone != null and bool(phone.get("open")) and phone.has_method("close"):
			phone.call("close")
		var hud: Node = jobs.get_node_or_null("hud")
		if hud != null:
			hud.process_mode = Node.PROCESS_MODE_DISABLED
			hud.layer.visible = false
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null and not won:
		for key: String in Rooms.PARTY:
			crowd.set_party(key, false)

	Feedback.layer.visible = false   # its crosshair lies above everything
	if picture == null and DisplayServer.get_name() != "headless":   # (nothing is drawn there)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img != null and not img.is_empty():
			picture = ImageTexture.create_from_image(img)
	layer = CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var grey := ColorRect.new()
	grey.size = Vector2(320, 240)
	grey.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = GREY_SH
	grey.material = m
	layer.add_child(grey)

	variant = data.variant if data.has("variant") else _pick(kind)
	var splash := _make_splash(kind)
	var secs := 0.0 if kind == "BUSTED" else (1.5 if won else 2.6)   # (the arrest film has had its time)
	if WORDS.has(kind):
		secs = 7.0
		if crowd != null and crowd.has_method("leave_all"):
			crowd.leave_all()
		Engine.time_scale = 0.65
	if secs > 0.0:
		var tw := create_tween().set_ignore_time_scale(true)
		tw.tween_method(func(v: float) -> void: m.set_shader_parameter("k", v), 0.0, 0.0 if won else 1.0, secs * 0.7)
		await _sleep(secs)
	Engine.time_scale = 1.0
	splash.waiting = false
	while not splash.visible:
		await get_tree().process_frame
	if record:
		_new_record()
	await _sleep(float(splash.HOLD))
	await load("res://scripts/acts/trophies.gd").night_over(party, layer)
	if won and Settings.act == 2:   # the clean-up comes first, the morning chat after it
		await Net.meet("ending")   # co-op: everybody has seen the end (alone: at once)
		if Net.client():   # the host takes them along
			return
		var acts: GDScript = load("res://scripts/acts/acts.gd")
		acts.collect(party.get_parent())
		if Net.running:   # for the team's chat after act 3 (score_screen.gd)
			Settings.night.party["deeds"] = party.get_node("night_log").deeds.duplicate(true)
		_reset()
		acts.next(get_tree(), 3)
		return
	_recap(_own(data) if not data.is_empty() else Recap.build(party, open_jobs, key_at))
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE

# Which design comes next: never the one of the last time (Settings.splash; only recorded nights save it).
func _next(kind: String) -> int:
	if not _coming.has(kind):
		var all: Array = SPLASH.get(kind, SPLASH["WACK"])
		var others := all.filter(func(n: int) -> bool: return n != int(Settings.splash.get(kind, 0)))
		_coming[kind] = (others if not others.is_empty() else all).pick_random()
	return _coming[kind]

func _pick(kind: String) -> int:
	var n := _next(kind)
	_coming.erase(kind)
	Settings.splash[kind] = n
	if party.get_node("night_log").real:
		Settings.save()
	return n

# On the loading screen: tonight's designs are drawn once out of sight, else the first showing of one can freeze for seconds.
func warm() -> void:
	layer = CanvasLayer.new()
	add_child(layer)
	for kind: String in SPLASH:
		variant = _next(kind)
		var s := _make_splash(kind)
		for i in 10:   # built bit by bit, then on for a moment
			await get_tree().process_frame
		s.queue_free()
	layer.queue_free()
	layer = null

# The screen, hidden until `go` is set; built while the picture turns grey.
func _make_splash(kind: String) -> Control:
	var word: String = kind.to_lower() if SPLASH.has(kind) else "wack"
	var s: Control = load("res://scripts/party/splash/%s_%d.gd" % [word, variant]).new()
	s.name = "Splash"
	s.waiting = true
	layer.add_child(s)
	s.cue.connect(func(n: String) -> void: Splash.play_cue(s, n))
	s.play(picture)
	return s

func _new_record() -> void:
	var r := Label.new()
	r.text = "NEW RECORD  " + Clock.text(party.stats["time"])
	r.size = Vector2(320, 14)
	r.position = Vector2(0, 222)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r.add_theme_font_size_override("font_size", 12)
	r.add_theme_color_override("font_color", Clock.GOLD)
	r.add_theme_color_override("font_outline_color", Color.BLACK)
	r.add_theme_constant_override("outline_size", 4)
	layer.add_child(r)

# The phone slides up over the splash screen.
func _recap(recap: Dictionary) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.0, 0.05, 0.0)
	dim.size = Vector2(320, 240)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(dim)
	var chat: Control = Chat.new()
	chat.name = "Chat"
	layer.add_child(chat)
	chat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat.picked.connect(func(action: String) -> void:
		_reset()
		if Settings.pane:   # local co-op: the shell has the lobby (scripts/local/shell.gd)
			get_tree().quit()
			return
		if Net.running and action == "again":   # the host: everybody back to the lobby
			Net.tell(null, "ending", "net_lobby")
			net_lobby()
			return
		if Net.running:
			Net.leave()
		if action == "again":
			Settings.begin_night()
		get_tree().change_scene_to_file(MAIN if action == "again" else MENU))
	chat.start_recap(recap)
	if Net.running and Net.quick:   # (tests)
		print("probe recap ", "HOST" if Net.is_host() else "CLIENT", " ", party.lost_by, " card=", recap.card.slice(recap.card.size() - 2), " ", recap.messages.map(func(m: Array) -> String: return m[1]))
		if Net.is_host() and "--to-lobby" in OS.get_cmdline_user_args():
			get_tree().create_timer(2.0).timeout.connect(func() -> void: chat.picked.emit("again"))
	chat.position.y = 240.0
	var tw := create_tween().set_parallel()
	tw.tween_property(dim, "color:a", 0.65, 0.5)
	tw.tween_property(chat, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# This computer's recap: the team's card plus one's own two figures.
func _own(data: Dictionary) -> Dictionary:
	var card: Array = (data.card as Array).duplicate()
	var mine: Array = data.own.get(Net.me(), [0, 0])
	if Settings.pane:   # everybody looks at this one
		for id: int in data.own:
			card.append(["%s: drunk / nerves" % str(Net.roster.get(id, {}).get("name", "?")), "%s / %s" % [data.own[id][0], data.own[id][1]]])
	else:
		card.append_array([["Your drunk", str(mine[0])], ["Your nerves", str(mine[1])]])
	var most := Clock.best(int(data.team))
	var mode: String = ["BABY", "NORMAL", "PRO"][clampi(int(data.level), 0, 2)]
	return {"messages": data.messages, "card": card,
		"card_title": "LAST NIGHT - " + mode + (", best " + Clock.text(most) if int(data.level) == 2 and most > 0.0 else ""),
		"buttons": [["Back to the lobby", "again"]] if Settings.pane else [["Lobby", "again"], ["Menu", "menu"]] if Net.is_host() else [["Menu (the host picks the next night)", "menu"]]}

# The same people, another night: the connection stays, the night is over.
func net_lobby() -> void:
	_reset()
	Net.to_lobby()
	Net.add_child(Back.new())
	get_tree().change_scene_to_file(MENU)

# Waits for the menu and opens its lobby page.
class Back extends Node:
	func _process(_dt: float) -> void:
		var menu := get_tree().current_scene
		if menu == null or menu.get("together") == null:
			return
		Net.returning = false
		if Net.on:
			menu.skip_boot = true
			if menu.fade_tw != null:
				menu.fade_tw.kill()
			menu.fade.color.a = 0.0
			menu.together.level = Settings.difficulty
			menu.together._enter()
			if Net.is_host():
				Net._send_roster()
			print("probe lobby %s %s" % ["HOST" if Net.is_host() else "CLIENT", menu.page])
		queue_free()

func _friend_left(_id: int, friend: String) -> void:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var hud: Node = jobs.get_node_or_null("hud") if jobs != null else null
	if hud != null and shown == "":
		hud.flash("%s has left the night" % friend, 4.0)

# Net goes to the menu by itself; this says why there, and clears what would stay on top of it.
func _host_lost() -> void:
	Together.note = "The host has left"
	party.stage = "ending"   # no rules may run here in the frame before the menu comes
	get_tree().current_scene.process_mode = Node.PROCESS_MODE_DISABLED
	if Net.quick:
		print("probe host gone: the menu says so")
	_reset()
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs != null and jobs.current != null:
		jobs.current.get_parent().queue_free()
		jobs.call("_music_through_the_wall", false)
	get_tree().call_group("pause_menu", "queue_free")
	Feedback.minigame = null

func _reset() -> void:
	Engine.time_scale = 1.0
	get_tree().root.disable_3d = false
	Feedback.layer.visible = true
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	if shown != "":
		_reset()
