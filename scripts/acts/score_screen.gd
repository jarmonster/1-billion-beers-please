# The end of a night in three acts (after.gd: `await load(...).new().show(acts, evicted)`): the five parts of the score one by one,
# the total counting up (score.gd), new statues, then the morning chat with card and buttons as ending.gd shows it.
# A Node, so `show` is free. Added to `acts` by itself if it is not in the tree. A key or click hurries / goes on.
# Returns once the chat is up; its buttons change the scene.
# Co-op: the host's figures on every computer (drunk, stress, aura = the players' average), its key goes on for all, then the
# team's chat as ending.gd has it. On a client the node "Finale" under Party (trophies.attach) hears from the host, also Marc.
extends Node

signal _on

const NET := ["net_marc", "net_marc_skip", "net_marc_cut", "net_score", "net_recap"]
const MARC := "res://scripts/acts/marc.gd"

const Score = preload("res://scripts/acts/score.gd")
const Statues = preload("res://scripts/acts/statues.gd")
const Chat = preload("res://scripts/intro/group_chat.gd")
const Recap = preload("res://scripts/party/recap.gd")
const TROPHIES := "res://scripts/acts/trophies.gd"
const LOADING := "res://scenes/loading.tscn"
const MENU := "res://scenes/menu.tscn"
# party meter, name, does it count for the player
const PARTS := [["fun", "FUN", true], ["drunk", "DRUNK", true], ["danger", "DANGER", false], ["stress", "STRESS", false], ["aura", "AURA", true]]
# from this score on -> what is said
const VERDICTS := [[85, "A night for the history books."], [65, "That was a proper party."], [45, "Not bad. People will come again."],
	[25, "Well. It happened."], [0, "Let us never speak of it."]]
const EVICTED := "Marc has thrown you out."
const STEP := 0.55      # s from one part to the next
const COUNT := 1.6      # s the total counts up
const YELLOW := Color(1.0, 0.8, 0.08)
const GOOD := Color(0.5, 1.0, 0.5)
const BAD := Color(1.0, 0.4, 0.32)

var values: Array = []   # the five, in the order of PARTS
var total := 0
var _evicted := false
var _new: Array = []     # titles of the statues won tonight
var _t := 0.0
var _held := 0.0         # s since everything is shown
var _page := Control.new()
var _font := SystemFont.new()
var _going := false
var _data := {}          # co-op: the team's chat
var _open := false       # the screen is up

func show(acts: Node, evicted: bool) -> void:
	if not is_inside_tree():
		acts.add_child(self)
	_evicted = evicted
	var party: Node = acts.main.get_node("Party")
	var m := {}
	for p: Array in PARTS:
		m[p[0]] = party.get(p[0])
	if Net.running:   # everybody's own figures: the average
		for k: String in ["drunk", "stress", "aura"]:
			m[k] = 0.0
			for p: Node in Net.players():
				m[k] += float(Net.state(p).get(k)) / Net.players().size()
	for p: Array in PARTS:
		var share: float = {"danger": Score.DANGER, "stress": Score.STRESS}.get(p[0], 1.0)   # as it counts
		values.append(roundi(minf(m[p[0]], 100.0) * share))
	total = 0 if evicted else Score.count(m.fun, m.drunk, m.danger, m.stress, m.aura)
	Net.tell(null, "Finale", "net_score", [values, total, evicted])
	await _screen(acts.main)

# ---------- co-op, a client ----------

func net_marc(told: Dictionary) -> void:
	load(MARC).inspect(get_tree().get_first_node_in_group("acts"), told.found, told)

func net_marc_skip() -> void:
	var marc := get_tree().get_first_node_in_group("acts").get_node_or_null("Marc")
	if marc != null:
		marc.skip()

func net_marc_cut() -> void:
	var marc := get_tree().get_first_node_in_group("acts").get_node_or_null("Marc")
	if marc != null:
		marc.cut()

func net_score(values_: Array, total_: int, evicted: bool) -> void:
	values = values_
	total = total_
	_evicted = evicted
	_screen(get_tree().get_first_node_in_group("acts").main)

func net_recap(data: Dictionary) -> void:
	_data = data
	_going = true
	_on.emit()

# ---------- the screen ----------

func _screen(main: Node) -> void:
	var party: Node = main.get_node("Party")
	if ResourceLoader.exists(TROPHIES):
		var won: Array = load(TROPHIES).new_ones()
		for s: Dictionary in Statues.LIST:
			if s.id in won:
				_new.append(s.title)
	print("score %d evicted %s parts %s new %s" % [total, _evicted, values, _new])
	_quiet(main)
	_font.font_names = PackedStringArray(["Impact", "Arial Black"])
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	_page.draw.connect(_paint)
	layer.add_child(_page)
	_open = true
	await _on
	_page.queue_free()
	if Net.running:
		_team_recap(layer, party)
	else:
		_recap(layer, party)

# The night is over: nobody walks, no HUD, no phone over the picture.
func _quiet(main: Node) -> void:
	Feedback.layer.visible = false
	var party := main.get_node("Party")
	party.stage = "ending"
	var player := Net.who()
	if player != null:
		if bool(player.get("_sitting")):
			player.stand()
		player.frozen = true
	var jobs := main.get_node("Jobs")
	jobs.events = false
	var phone: Node = jobs.get_node_or_null("phone")
	if phone != null:
		if bool(phone.get("open")) and phone.has_method("close"):
			phone.call("close")
		phone.process_mode = Node.PROCESS_MODE_DISABLED
		(phone.get("_layer") as CanvasLayer).visible = false
	var hud: Node = jobs.get_node_or_null("hud")
	if hud != null:
		hud.process_mode = Node.PROCESS_MODE_DISABLED
		hud.layer.visible = false

# s until the total starts, and until all of it is there.
func _from() -> float:
	return 0.4 if _evicted else 0.6 + STEP * PARTS.size()

func _all() -> float:
	return _from() + (0.0 if _evicted else COUNT)

func _process(dt: float) -> void:
	if not _open or not is_instance_valid(_page):
		return
	_t += minf(dt, 0.1)
	if _t >= _all():
		_held += dt
	_page.queue_redraw()

func _input(e: InputEvent) -> void:
	if _going or not _open or not is_instance_valid(_page):
		return
	var press: bool = (e is InputEventKey and e.pressed and not e.echo) or (e is InputEventJoypadButton and e.pressed) \
		or (e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT])
	if not press:
		return
	get_viewport().set_input_as_handled()
	if _t < _all():
		_t = _all()
	elif _held > 0.5 and not Net.client():
		_going = true
		_on.emit()

func _say(y: float, text: String, px: int, col := Color.WHITE, x := 0.0, width := 320.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	_page.draw_string_outline(_font, Vector2(x, y), text, align, width, px, 4 if px > 20 else 3, Color.BLACK)
	_page.draw_string(_font, Vector2(x, y), text, align, width, px, col)

func _paint() -> void:
	_page.draw_rect(Settings.picture(60), Color(0.04, 0.015, 0.07, 0.9))
	_say(22, "EVICTED" if _evicted else "THE NIGHT IN FIGURES", 20 if _evicted else 15, BAD if _evicted else YELLOW)
	if not _evicted:
		for i in PARTS.size():
			if _t < 0.4 + STEP * i:
				break
			var good: bool = PARTS[i][2] and int(values[i]) >= 0
			var y := 44.0 + 17.0 * i
			_page.draw_rect(Rect2(84, y + 3, 152, 1), Color(1, 1, 1, 0.12))
			_say(y, str(PARTS[i][1]), 12, Color.WHITE, 84, 100, HORIZONTAL_ALIGNMENT_LEFT)
			_say(y, "%s %d" % ["+" if good else "-", absi(values[i])], 12, GOOD if good else BAD, 156, 80, HORIZONTAL_ALIGNMENT_RIGHT)
	if _t < _from():
		return
	var shown := total if _evicted else roundi(total * smoothstep(0.0, 1.0, (_t - _from()) / COUNT))
	_say(166, str(shown), 40, BAD if _evicted else YELLOW)
	_say(179, "out of 100", 10, Color(0.7, 0.7, 0.75))
	if _t < _all():
		return
	var verdict := EVICTED
	if not _evicted:
		for v: Array in VERDICTS:
			if total >= int(v[0]):
				verdict = v[1]
				break
	_say(194, verdict, 11)
	if not _new.is_empty():
		var names := ", ".join(_new)
		_say(209, "NEW STATUE%s" % ("S" if _new.size() > 1 else ""), 10, YELLOW)
		_page.draw_multiline_string_outline(_font, Vector2(10, 219), names, HORIZONTAL_ALIGNMENT_CENTER, 300, 9, 2, 3, Color.BLACK)
		_page.draw_multiline_string(_font, Vector2(10, 219), names, HORIZONTAL_ALIGNMENT_CENTER, 300, 9, 2, Color.WHITE)
	if _held > 0.5 and fmod(_held, 1.0) < 0.7:
		_say(238, "the host goes on" if Net.client() else "press any key", 9, Color(0.75, 0.75, 0.8))

# The party's figures are in Settings.night.party.
func _as_the_party_was(party: Node) -> Dictionary:
	var was: Dictionary = Settings.night.get("party", {})
	for k: String in ["tally", "stats", "job_log", "drunk"]:
		if was.has(k):
			party.set(k, was[k])
	party.lost_by = "survived"   # only a survived party gets a morning after
	return was

# Co-op: the host puts the team's chat together (what everybody did in act 2); ending.gd shows it, its buttons included.
func _team_recap(layer: CanvasLayer, party: Node) -> void:
	if not Net.client():
		var was := _as_the_party_was(party)
		_data = Recap.team(party, Settings.night.get("open", []), was.get("deeds", {}))
		var night: Dictionary = Settings.night.get("own", {})
		for id: int in _data.own:   # drunk and nerves as the party left them
			if night.has(id):
				_data.own[id] = [roundi(night[id].drunk), roundi(night[id].stress)]
		_data.merge({"level": Settings.difficulty, "team": party.get_node("clock").team})
		Net.tell(null, "Finale", "net_recap", [_data])
	party.lost_by = "survived"
	var ending: Node = party.get_node("ending")
	ending.shown = "SURVIVED"
	ending.layer = layer
	ending._recap(ending._own(_data))
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE

# The morning chat, as ending.gd has it.
func _recap(layer: CanvasLayer, party: Node) -> void:
	_as_the_party_was(party)
	var recap := Recap.build(party, Settings.night.get("open", []))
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
		Feedback.layer.visible = true
		Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if action == "again":
			Settings.begin_night()
		get_tree().change_scene_to_file(LOADING if action == "again" else MENU))
	chat.start_recap(recap)
	chat.position.y = 240.0
	var tw := create_tween().set_parallel()
	tw.tween_property(dim, "color:a", 0.65, 0.5)
	tw.tween_property(chat, "position:y", 0.0, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _exit_tree() -> void:
	Feedback.layer.visible = true
