# Pretend phones that play what real thumbs did (hello, lobby and layouts as in phones_thumb.gd): the stick and look messages of places
# 1 and 2 of a recorded shell.csv, with their timing, from the first stick message on, over and over. Places 3 and 4 play 1 and 2 again.
# REPLAY=<shell.csv> (absolute when run from another copy), P=<this script> tasks/local/two.sh 20
extends SceneTree
var ws: Array[WebSocketPeer] = []
var lay := {}
var said := {}
var next := 0.0
var rec := {}      # place -> [[s since its first stick message, type, x, y]]
var began := {}    # phone -> us
var sent := {}     # phone -> [round, index]
func _initialize() -> void:
	Engine.max_fps = 500
	var at := OS.get_environment("REPLAY")
	if at == "":
		at = "res://tasks/local/walk/round_1359/shell.csv"
	var t0 := {}
	for l: String in FileAccess.get_file_as_string(at).split("\n", false):
		var f := l.split(",")
		if f.size() < 6 or f[1] != "t" or not f[3] in ["s", "l"]:
			continue
		var place := int(f[2])
		if not t0.has(place):
			if f[3] != "s":
				continue
			t0[place] = int(f[0])
			rec[place] = []
		rec[place].append([(int(f[0]) - t0[place]) / 1e6, f[3], float(f[4]), float(f[5])])
	if not rec.has(1) or not rec.has(2):
		print("replay: nothing to play in ", at)
		quit(1)
		return
	for place: int in rec:
		print("replay: place %d, %d messages, %.1f s" % [place, rec[place].size(), rec[place][-1][0]])
	var a := OS.get_cmdline_user_args()
	for i in (int(a[0]) if a else 2):
		ws.append(WebSocketPeer.new())
		ws[i].connect_to_url("ws://127.0.0.1:8743")
func _say(i: int, d: Dictionary) -> void: ws[i].send_text(JSON.stringify(d))
func _process(_dt: float) -> bool:
	var t := Time.get_ticks_usec() / 1e6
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
		var house: bool = lay.get(i, "") == "house"
		if house and not began.has(i):
			began[i] = Time.get_ticks_usec()
			sent[i] = [0, 0]
		if not house and act and lay.get(i, "") in ["watch", "list", "talk", "hold"]:
			for on in [1, 0]: _say(i, {"t": "b", "id": {"watch": "ok", "list": "back", "talk": "a1", "hold": "hold"}[lay[i]], "on": on})
		if not began.has(i):
			continue
		var r: Array = rec[i % 2 + 1]
		var now: float = (Time.get_ticks_usec() - began[i]) / 1e6
		var every: float = r[-1][0] + 0.5
		while sent[i][0] * every + r[sent[i][1]][0] <= now:   # the clock runs on while the phone shows something else
			var m: Array = r[sent[i][1]]
			if house:
				var d := {"t": m[1], "x": m[2], "y": m[3]}
				if m[1] == "l":
					d["ts"] = Time.get_ticks_msec()
				_say(i, d)
			sent[i][1] += 1
			if sent[i][1] == r.size():
				sent[i] = [sent[i][0] + 1, 0]
	if act and lay.size() == ws.size() and lay.get(0) == "lobby":   # only the boss's START counts
		for i in ws.size(): _say(i, {"t": "lobby", "ready": 1, "level": 0, "start": 1})
	return false
