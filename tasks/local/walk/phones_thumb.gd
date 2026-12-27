# Pretend phones for the shell (headless): say hi, get ready, then walk, look about and press things.
# <godot> --headless --path . -s res://tasks/local/phones.gd -- [number of phones]
extends SceneTree
var ws: Array[WebSocketPeer] = []
var lay := {}
var said := {}
var t := 0.0
var next := 0.0
var _due := {}
var _look_wait := {}
var _px := {}
var _late := {}
var rng := RandomNumberGenerator.new()
func _initialize() -> void:
	Engine.max_fps = 120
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
			_say(i, {"t": "lobby", "ready": 1, "level": 0, "start": 0})
		while ws[i].get_available_packet_count() > 0:
			var d: Dictionary = JSON.parse_string(ws[i].get_packet().get_string_from_utf8())
			if d.t == "layout" and lay.get(i) != d.id:
				lay[i] = d.id
				print("phone %d t=%.0f layout %s" % [i + 1, t, d.id])
		if lay.get(i, "") != "house":
			if act and lay.get(i, "") in ["watch", "list", "talk", "hold"]:
				for on in [1, 0]: _say(i, {"t": "b", "id": {"watch": "ok", "list": "back", "talk": "a1", "hold": "hold"}[lay[i]], "on": on})
			continue
		# a thumb: sent every 34 ms, never quite still, near the rim; the Wi-Fi hands over in lumps now and then
		_due[i] = _due.get(i, 0.0) - dt
		if _due[i] <= 0.0:
			_due[i] = 0.034 if rng.randf() < 0.9 else 0.09
			var len := clampf(0.95 + 0.05 * sin(t * 5.0 + i) + rng.randfn(0.0, 0.015), 0.0, 1.0)
			var an := 0.12 * sin(t * 1.7) + rng.randfn(0.0, 0.02)
			_say(i, {"t": "s", "x": len * sin(an), "y": -len * cos(an)})
		_look_wait[i] = _look_wait.get(i, 0.0) + dt   # an even finger, sent as the page does (LUMPS=old: every 24 ms), sometimes late
		if fposmod(t + i * 0.7, 2.6) < 1.3:
			_px[i] = _px.get(i, 0.0) + 150.0 * dt
			if _look_wait[i] >= (0.024 if OS.get_environment("LUMPS") == "old" else 0.0) + _late.get(i, 0.0):
				_say(i, {"t": "l", "x": _px[i], "y": 0.0})
				_px[i] = 0.0; _look_wait[i] = 0.0; _late[i] = 0.04 if rng.randf() < 0.05 else 0.0
	if act and lay.size() == ws.size() and lay.get(0) == "lobby":   # only the boss's START counts
		for i in ws.size(): _say(i, {"t": "lobby", "ready": 1, "level": 0, "start": 1})
	return false
