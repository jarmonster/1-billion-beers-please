# Local co-op: the phones' side of the shell. Serves the controller page (data/pad/) over plain HTTP and talks to the phones over
# WebSockets on the next port (the messages: tasks/agent_brief.md, "Local co-op contracts"). A phone that comes back with its token gets
# its place again. Who is on which place is decided here, everything else by the shell.
extends Node

signal told(place: int, d: Dictionary)      # a message of the phone on that place (1..places)
signal came(place: int)
signal went(place: int)

const HTTP := 8642
const WS := 8643
const TEST := 100
const DIR := "res://data/pad/"
const TYPES := {"html": "text/html; charset=utf-8", "js": "text/javascript", "css": "text/css", "svg": "image/svg+xml", "png": "image/png"}
const COLORS := ["#e8b23a", "#4fb3d9", "#d9604f", "#7fc36a"]
const REQUEST_MAX := 8192
const REQUEST_T := 5000                     # ms until a silent visitor is sent away
const SILENT := 7000                        # ms: the page pings every 2 s; after this long it is gone (no goodbye: Wi-Fi off)

var places := 4            # in the lobby; during a night the crew's
var locked := false        # a night runs: only who belongs to it gets back in
var start_page := "index.html"
var phones := {}                            # place -> {"ws", "token", "name", "look"}; "ws" null = not there right now
var _http := TCPServer.new()
var _ws := TCPServer.new()
var _asking: Array = []                     # [{"tcp", "text", "since"}]
var _sending: Array = []                    # [{"tcp", "left": bytes}]
var _new: Array = []                        # WebSockets that have not said hi yet
var _layouts := {}

func start() -> String:                     # "" or what went wrong
	# tests: other ports, a real phone with the page still open would take a place
	var add := TEST if Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--stats")) else 0
	if _http.listen(HTTP + add) != OK or _ws.listen(WS + add) != OK:
		stop()
		return "Port %d is taken" % HTTP
	return ""

func stop() -> void:
	_http.stop()
	_ws.stop()

# The addresses of this computer that a phone can open, the likeliest first: Wi-Fi / cable before VPNs and virtual machines, then
# home networks (192.168) before hotspots (172) before 10. IPv6 only if there is nothing else: in many iPhone hotspots a Mac gets no
# IPv4 address but 192.0.0.2, which exists only inside the Mac. `faces`: tests.
static func addresses(faces: Array = IP.get_local_interfaces()) -> Array[String]:
	var found: Array = []   # [rank, address]
	var six: Array[String] = []
	for face: Dictionary in faces:
		var card := str(face.get("friendly", face.get("name", ""))).to_lower()
		var real := card.begins_with("en") or card.begins_with("wl") or card.begins_with("wi-fi") or card.begins_with("eth")
		for a: String in face.get("addresses", []):
			var n := a.split(".")
			if real and a.contains(":") and not a.to_lower().begins_with("fe80") and a != "0:0:0:0:0:0:0:1":
				six.append("http://[%s]:%d" % [a, HTTP])   # 53 characters at most: just fits qr.gd
			if n.size() != 4:
				continue
			var kind := 0 if a.begins_with("192.168.") else (1 if n[0] == "172" and int(n[1]) >= 16 and int(n[1]) <= 31 else (2 if n[0] == "10" else -1))
			if kind >= 0:
				found.append([kind + (0 if real else 10), "http://%s:%d" % [a, HTTP]])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and str(a[1]) < str(b[1]))
	var out: Array[String] = []
	for f: Array in found:
		out.append(f[1])
	return out if not out.is_empty() else six

# The places with a phone right now, lowest first.
func here() -> Array:
	var out := []
	for i in range(1, places + 1):
		if phones.get(i, {}).get("ws") != null:
			out.append(i)
	return out

# Who picks and starts: the lowest place with a phone; 0 = nobody there.
func boss() -> int:
	var h := here()
	return 0 if h.is_empty() else int(h[0])

# The place a new phone gets (besides those `taken`): while others are there one nobody ever had, so that a phone that
# only went to sleep finds its own again; else the lowest one without a phone. 0 = full.
func next_free(taken: Array = []) -> int:
	for unused: bool in [not here().is_empty(), false]:
		for i in range(1, places + 1):
			if not taken.has(i) and (not phones.has(i) if unused else phones.get(i, {}).get("ws") == null):
				return i
	return 0

# The night begins: those who are there (here()) move together to places 1..n, everybody else is forgotten.
func seat(who: Array) -> void:
	var was := phones
	phones = {}
	places = who.size()
	locked = true
	_layouts.clear()
	for i in who.size():
		phones[i + 1] = was[who[i]]
		if int(who[i]) != i + 1:
			tell(i + 1, _you(i + 1))

func _you(place: int) -> Dictionary:
	return {"t": "you", "n": place, "color": COLORS[place - 1], "token": phones[place].token}

func tell(place: int, d: Dictionary) -> void:
	var p: Dictionary = phones.get(place, {})
	if p.get("ws") != null:
		(p.ws as WebSocketPeer).send_text(JSON.stringify(d))

func layout(place: int, id: String, n := -1, hold := false) -> void:   # n: talk, answers to tap (0 = OK goes on); -1 = none
	var now := [id, n, hold]   # hold: a resting finger drinks / smokes
	if _layouts.get(place, []) != now:
		_layouts[place] = now
		tell(place, _layout_of(place))

func _layout_of(place: int) -> Dictionary:
	var l: Array = _layouts.get(place, ["lobby", -1])
	var d := {"t": "layout", "id": l[0]}
	if l[1] >= 0:
		d["n"] = l[1]
	if l.size() > 2 and l[2]:
		d["hold"] = 1
	return d

func _process(_dt: float) -> void:
	_serve()
	while _ws.is_connection_available():
		var peer := WebSocketPeer.new()
		var tcp := _ws.take_connection()
		tcp.set_no_delay(true)
		if peer.accept_stream(tcp) == OK:
			_new.append(peer)
	for peer: WebSocketPeer in _new.duplicate():
		peer.poll()
		if peer.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			_new.erase(peer)
		elif peer.get_ready_state() == WebSocketPeer.STATE_OPEN and peer.get_available_packet_count() > 0:
			_new.erase(peer)
			_hello(peer, _read(peer))
	for place: int in phones:
		var p: Dictionary = phones[place]
		if p.ws == null:
			continue
		var peer: WebSocketPeer = p.ws
		peer.poll()
		while p.ws == peer and peer.get_available_packet_count() > 0:
			var d := _read(peer)
			p["heard"] = Time.get_ticks_msec()
			if d.get("t") == "ping":
				p["pings"] = true
				tell(place, {"t": "pong", "n": d.get("n", 0)})
			elif not d.is_empty():
				told.emit(place, d)
		var silent: bool = p.get("pings", false) and Time.get_ticks_msec() - int(p.heard) > SILENT
		if silent:
			peer.close(1000, "silent")
		if p.ws == peer and (silent or peer.get_ready_state() == WebSocketPeer.STATE_CLOSED):
			p.ws = null
			went.emit(place)

func _read(peer: WebSocketPeer) -> Dictionary:
	var d: Variant = JSON.parse_string(peer.get_packet().get_string_from_utf8())
	return d if d is Dictionary else {}

func _hello(peer: WebSocketPeer, d: Dictionary) -> void:
	var token := str(d.get("token", ""))
	var place := 0
	for i: int in phones:
		if token != "" and phones[i].token == token:
			place = i
	# a new browser: the place of the same name that is missing, else a free one (not during a night)
	var name_ := Settings.clean_name(str(d.get("name", "")))
	for i: int in phones:
		if place == 0 and name_ != "" and phones[i].ws == null and phones[i].name == name_:
			place = i
	if place == 0 and not locked:
		place = next_free()
	if d.get("t") != "hi" or place == 0:
		peer.send_text(JSON.stringify({"t": "full"}))
		peer.close(1000, "full")
		return
	if phones.has(place) and phones[place].ws != null:   # the same phone again: the old page is dead
		(phones[place].ws as WebSocketPeer).close()
	# somebody else on a place that was left gets a token of their own
	if phones.has(place) and (token == phones[place].token or name_ != "" and name_ == phones[place].name):
		token = phones[place].token
	else:
		token = Crypto.new().generate_random_bytes(12).hex_encode()
	phones[place] = {"ws": peer, "token": token, "name": name_, "look": int(d.get("look", 0)), "heard": Time.get_ticks_msec()}
	tell(place, _you(place))
	tell(place, _layout_of(place))
	came.emit(place)

# ---------- the web page ----------

func _serve() -> void:
	while _http.is_connection_available():
		_asking.append({"tcp": _http.take_connection(), "text": "", "since": Time.get_ticks_msec()})
	for v: Dictionary in _asking.duplicate():
		var tcp: StreamPeerTCP = v.tcp
		tcp.poll()
		var n := tcp.get_available_bytes() if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
		if n > 0:
			v.text += (tcp.get_data(mini(n, REQUEST_MAX))[1] as PackedByteArray).get_string_from_ascii()
		if "\r\n\r\n" in v.text:
			_asking.erase(v)
			_sending.append({"tcp": tcp, "left": _answer(v.text), "since": Time.get_ticks_msec()})
		elif tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED or v.text.length() > REQUEST_MAX or Time.get_ticks_msec() - v.since > REQUEST_T:
			_asking.erase(v)
			tcp.disconnect_from_host()
	for s: Dictionary in _sending.duplicate():
		var tcp: StreamPeerTCP = s.tcp
		tcp.poll()
		var gone := tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED
		if not gone and not (s.left as PackedByteArray).is_empty():
			var r: Array = tcp.put_partial_data(s.left)
			gone = r[0] != OK
			s.left = (s.left as PackedByteArray).slice(r[1])
		if gone or (s.left as PackedByteArray).is_empty() and Time.get_ticks_msec() - s.since > 500 or Time.get_ticks_msec() - s.since > 15000:
			_sending.erase(s)
			tcp.disconnect_from_host()

func _answer(request: String) -> PackedByteArray:
	var name_ := request.get_slice(" ", 1).get_slice("?", 0).trim_prefix("/")
	if name_ == "":
		name_ = start_page
	# only files that lie directly in data/pad
	var ok := request.begins_with("GET ") and name_ == name_.get_file() and TYPES.has(name_.get_extension()) and FileAccess.file_exists(DIR + name_)
	var body := FileAccess.get_file_as_bytes(DIR + name_) if ok else "Not here".to_utf8_buffer()
	var head := "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [
		"200 OK" if ok else "404 Not Found", TYPES.get(name_.get_extension(), "text/plain") if ok else "text/plain", body.size()]
	return head.to_utf8_buffer() + body
