# QUICK LOBBY: phone 1 answers the first list page after 24 s with OK (the "Start the night?" question of --openquick). Otherwise like:
# Two pretend phones for the shell (headless): say hi, get ready, then walk, look about and press things.
# <godot> --headless --path . -s res://tasks/local/phones.gd -- [number of phones]
extends SceneTree
var ws: Array[WebSocketPeer] = []
var lay := {}
var said := {}
var num := {}      # phone -> its place
var t := 0.0
var next := 0.0
var rng := RandomNumberGenerator.new()
func _initialize() -> void:
	Engine.max_fps = 60
	rng.seed = 7
	var a := OS.get_cmdline_user_args()
	for i in (int(a[0]) if a else 2):
		ws.append(WebSocketPeer.new())
		ws[i].connect_to_url("ws://127.0.0.1:8743")
func _say(i: int, d: Dictionary) -> void: ws[i].send_text(JSON.stringify(d))
func _process(dt: float) -> bool:
	t += dt
	var act := t > next
	if act: next = t + 0.6
	for i in ws.size():
		ws[i].poll()
		if ws[i].get_ready_state() == WebSocketPeer.STATE_CLOSED: return true
		if ws[i].get_ready_state() != WebSocketPeer.STATE_OPEN: continue
		if not said.has(i):
			said[i] = true
			_say(i, {"t": "hi", "token": "", "name": "Fake%d" % (i + 1), "look": i + 2})
			_say(i, {"t": "lobby", "ready": 1, "level": 3, "start": 0})
		while ws[i].get_available_packet_count() > 0:
			var d: Dictionary = JSON.parse_string(ws[i].get_packet().get_string_from_utf8())
			if d.t == "you": num[i] = int(d.n)
			if d.t == "layout" and lay.get(i) != d.id:
				lay[i] = d.id
				print("phone %d t=%.0f layout %s" % [i + 1, t, d.id])
		if lay.get(i, "") != "house":
			if act and lay.get(i, "") in ["watch", "list", "talk", "hold"]:
				for on in [1, 0]: _say(i, {"t": "b", "id": {"watch": "ok", "list": "ok" if num.get(i) == 1 else "away", "talk": "a1", "hold": "hold"}[lay[i]], "on": on})
			continue
		_say(i, {"t": "l", "x": 3.0 * sin(t * 0.7 + i), "y": 0.4 * cos(t)})
		if act:
			var a := rng.randf() * TAU
			_say(i, {"t": "s", "x": 0.5 * sin(a), "y": -1.0})
			if rng.randf() < 0.4:
				var id: String = ["use", "still", "use"][rng.randi() % 3]
				for on in [1, 0]: _say(i, {"t": "b", "id": id, "on": on})
	if act and lay.size() == ws.size() and lay.get(0) == "lobby":   # only the boss's START counts
		for i in ws.size(): _say(i, {"t": "lobby", "ready": 1, "level": 3, "start": 1})
	return false
