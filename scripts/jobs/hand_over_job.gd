# Co-op, player to player (module of jobs.gd, on every computer). Look at a friend and click:
#   both hold a drink        -> clink (both bodies raise their glass; a little fun, at most once per CLINK_GAP)
#   something in your hands  -> it is theirs: what the right hand holds, else your cigarette, else the kitchen key
# A blacked-out friend is left alone here (dragging them belongs to somebody else). Each computer puts its own click spot
# on the friends' bodies; the host checks and does it (NET).
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const Character = preload("res://scripts/character/character.gd")
const NET := ["net_click", "net_play"]
const DRINKS := ["beer", "long", "shot"]
const BODY_DRINKS := ["beer", "long_drink", "shot"]   # what a friend's body holds then
const NAMES := {"beer": "the beer", "long": "the long drink", "shot": "the shot", "trash_bag": "the trash bag",
	"trash_bag_full": "the full bag", "crate_beer": "the crate", "crate_long": "the crate"}
const REACH := 3.2           # m, host: what a click may span
const CLINK_GAP := 60.0      # s of the night between two clinks that count
const CLINK_FUN := 0.1       # minutes of medium music (party.give_fun)

var random := false
var jobs: Node
var _spots := {}             # friend node -> its click spot
var _clink_at := 0.0         # host: party time from which a clink counts again

func setup(j: Node) -> void:
	jobs = j
	set_process(Net.running)

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _process(_dt: float) -> void:
	var me := Net.local()
	if me == null or not Net.going:
		return
	for p: Node in Net.players():
		if p == me:
			continue
		if not _spots.has(p) or not is_instance_valid(_spots[p]):
			var spot := Hotspot.copy(Vector3(0.66, 0.9, 0.66), "", _click.bind(Net.id_of(p)))   # wider than their capsule
			spot.set_meta("net_local", true)
			spot.set_meta("glow", [])
			spot.position.y = 1.15
			p.add_child(spot)
			_spots[p] = spot
		var hint := _offer(me, p)
		var s: Area3D = _spots[p]
		s.set("hint", hint)
		s.collision_layer = Hotspot.LAYER if hint != "" else 0
	for p: Variant in _spots.keys():
		if not is_instance_valid(p):
			_spots.erase(p)

func _item(p: Node) -> String:
	return str(p.held.get_meta("item", "")) if p.held != null and is_instance_valid(p.held) else ""

# Lying in a blackout: not ours.
func _down(body: Node) -> bool:
	return bool(body.get("_ko")) or bool(body.get("_down")) or str(body.get("_action")) == "lie_down"

# What a click on friend p would do now ("" = nothing), from what this computer sees.
func _offer(me: Node, p: Node) -> String:
	var body: Node3D = p.body
	if me.frozen or jobs.locked or _down(body):   # (locked: the shot shift's glasses are not to give away)
		return ""
	var theirs := str(body.held.name) if body.held != null and is_instance_valid(body.held) else ""
	var free := theirs == "" and str(body.get_meta("carries", "")) == ""
	var item := _item(me)
	var n := Net.name_of(p)
	if me.held != null and is_instance_valid(me.held):
		if item in DRINKS and theirs in BODY_DRINKS:
			return "Clink with %s" % n
		if item in DRINKS and me.held.has_meta("shift"):
			return ""
		return "Give %s %s" % [n, NAMES.get(item, "that")] if free else ""
	if me.cig != null:
		return "Give %s your cigarette" % n if body.held_l == null else ""
	return "Give %s the kitchen key" % n if me.keys.has("kitchen") else ""

func _click(peer: int) -> void:
	var me := Net.local()
	var sips := -1
	if me.held != null and is_instance_valid(me.held):
		sips = int(me.held.get_meta("sips", -1))
	elif me.cig != null:
		sips = int(me.cig.get_meta("sips", -1))
	Net.ask("hand_over_job", "net_click", [peer, sips, _giving(me)])   # a client drinks by itself: it knows what is left

# What a click gives away: said along, so that a second click on the way does not give the next thing.
func _giving(p: Node) -> String:
	if p.held != null and is_instance_valid(p.held):
		return _item(p)
	return "cig" if p.cig != null else "key"

# host
func net_click(peer: int, sips: int, what_clicked: String) -> void:
	if Net.client():
		return
	var giver := Net.who()
	var other := Net.player(peer)
	if giver == null or other == null or other == giver or giver.global_position.distance_to(other.global_position) > REACH or _down_stage(other):
		return
	if jobs.busy or jobs.locked or _giving(giver) != what_clicked:
		return
	var item := _item(giver)
	if item in DRINKS and _item(other) in DRINKS:
		_clink(giver, other)
		return
	if bool(Net.as_player(other, func() -> bool: return jobs.busy or jobs.locked)):
		Net.flash(giver, "%s is busy" % Net.name_of(other), 1.5)
		return
	var what: String
	if giver.held != null and is_instance_valid(giver.held):
		if item in DRINKS and giver.held.has_meta("shift"):
			Net.flash(giver, "That one is for a guest", 1.5)
			return
		if other.held != null and is_instance_valid(other.held):
			Net.flash(giver, "Their hands are full", 1.5)
			return
		what = NAMES.get(item, "that")
		var two := str(giver._mode) == "two"
		var slow := bool(giver.get_meta("no_sprint", false))
		if sips >= 0 and item in DRINKS:
			giver.held.set_meta("sips", sips)
		var n: Node3D = giver.take()
		if n == null:
			return
		if Net.is_local(giver):
			giver._ghost_end()   # no picture of it sinking away: it is in their hands now
		if two:
			other.hold_two_handed(n, slow)
		else:
			other.hold(n)
	elif giver.cig != null:
		if not other.can_smoke():
			Net.flash(giver, "Their hand is full", 1.5)
			return
		what = "a cigarette"
		giver._drop_cig()
		var cig := Character.make_item("cigarette")
		cig.set_meta("item", "cig")
		if sips >= 0:
			cig.set_meta("sips", sips)
		other.hold(cig)
	elif giver.keys.has("kitchen"):
		what = "the kitchen key"
		Net.as_player(other, jobs.move_key.bind("player"))
	else:
		return
	Net.flash(giver, "You gave %s %s" % [Net.name_of(other), what], 2.0)
	Net.flash(other, "%s gave you %s" % [Net.name_of(giver), what], 2.0)
	_everywhere("give", giver, other)

func _down_stage(p: Node) -> bool:
	return Net.state(p).stage == "blackout"

func _clink(a: Node, b: Node) -> void:
	var party := get_tree().get_first_node_in_group("party")
	if party == null:
		return
	var now := float(party.stats["time"])
	if now >= _clink_at:
		_clink_at = now + CLINK_GAP
		party.give_fun(CLINK_FUN, "clink")
		Net.flash(a, "Cheers!", 1.5)
		Net.flash(b, "Cheers!", 1.5)
	var sound: Node = party.get_node_or_null("sound")
	if sound != null:
		sound.sfx("clink", (a.global_position + b.global_position) * 0.5 + Vector3(0, 1.3, 0))
	_everywhere("clink", a, b)

func _everywhere(kind: String, a: Node, b: Node) -> void:
	Net.tell(null, "hand_over_job", "net_play", [kind, Net.id_of(a), Net.id_of(b)])
	net_play(kind, Net.id_of(a), Net.id_of(b))

# The moves on this computer: the friends' bodies; one's own hand just nods.
func net_play(kind: String, from: int, to: int) -> void:
	var a := Net.player(from)
	var b := Net.player(to)
	if a == null or b == null:
		return
	for pair: Array in [[a, b], [b, a]]:
		var p: Node = pair[0]
		if Net.is_local(p):
			p.press_t = 0.0
			continue
		var mate: Node3D = pair[1] if Net.is_local(pair[1]) else pair[1].body
		if kind == "clink":
			p.body.cheers(mate)
		elif p == a:
			p.body.give_to(mate)
		elif Net.is_local(pair[1]):   # one's own hand has no body that reaches out to them
			p.body._reach_for(mate, p.global_position.lerp(mate.global_position, 0.5) + Vector3(0, 1.06, 0))
