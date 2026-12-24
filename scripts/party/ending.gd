# Game over screens (party.gd module). show_ending(lame_word()) when the fun is gone (limit "fun"): the music
# stops, everyone walks out, the picture turns grey. show_ending("BUSTED") after the arrest, "WASTED" when the ambulance had to
# come twice (ambulance.gd; whoever ends the night otherwise sets party.lost_by first). Then the next morning: the
# group chat recaps the night (recap.gd) and offers "Play again" / "Menu".
# show_ending("SURVIVED"): the night is won (party.survived): the music and the people stay, the picture keeps its colours.
# A PRO night that was longer than the player's best is a new record (only nights that are recorded, night_log.gd: no tests).
extends Node

const Sfx = preload("res://scripts/sfx.gd")
const Chat = preload("res://scripts/intro/group_chat.gd")
const Recap = preload("res://scripts/party/recap.gd")
const Clock = preload("res://scripts/party/clock.gd")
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

func setup(p: Node) -> void:
	party = p
	party.limit.connect(func(m: String) -> void:
		if m == "fun":
			show_ending(lame_word()))

func lame_word() -> String:
	var w := WORDS.duplicate()
	w.erase(_last_word)
	_last_word = w.pick_random()
	return _last_word

# Real seconds (unaffected by the slow motion).
func _sleep(secs: float) -> void:
	await get_tree().create_timer(secs, true, false, true).timeout

func show_ending(kind: String) -> void:
	if shown != "":
		return
	shown = kind
	var jobs := get_tree().get_first_node_in_group("jobs")
	while jobs != null and jobs.busy:
		await _sleep(0.2)
	if party.lost_by == "":
		party.lost_by = "fun" if WORDS.has(kind) else "police"
	party.stage = "ending"   # nothing else may take over any more
	var won := kind == "SURVIVED"
	if Settings.difficulty == 2 and not Settings.practice and str(party.get_node("night_log").path) != "":
		record = Settings.record(party.stats["time"])
	var open_jobs: Array = jobs.active.keys() if jobs != null else []   # for the recap
	var key_at: String = jobs.key_at if jobs != null else "fridge"
	var player := Net.who()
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
	if picture == null:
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

	variant = _pick(kind)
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
	_recap(Recap.build(party, open_jobs, key_at))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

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
	if not Settings.practice and str(party.get_node("night_log").path) != "":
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
		get_tree().change_scene_to_file(MAIN if action == "again" else MENU))
	chat.start_recap(recap)
	chat.position.y = 240.0
	var tw := create_tween().set_parallel()
	tw.tween_property(dim, "color:a", 0.65, 0.5)
	tw.tween_property(chat, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _reset() -> void:
	Engine.time_scale = 1.0
	get_tree().root.disable_3d = false
	Feedback.layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	if shown != "":
		_reset()
