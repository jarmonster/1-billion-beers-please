# The morning after: what the flatmates write about the night (ending.gd -> group_chat.gd recap mode). Every line comes
# from the record (party.tally, job_log, stats, lost_by, drunk), so nothing is claimed that did not happen.
# Texts: data/recap.json. In a text: {n} {m} {mate} {time} {what} are filled in, [one|many] follows n.
# Co-op (team()): one chat for everybody, built by the host: every player's deeds by name, "team" in the file.
extends RefCounted

const PATH := "res://data/recap.json"
const GAMES := ["beer_pong", "rage_cage"]
const PICK := 4   # mogs / losses at most

# open_jobs: ids still unfinished when it ended; key_at: who has the kitchen key then.
# Returns {"messages": [[who, text], ...], "card": [[label, value], ...], "card_title": String}.
static func build(party: Node, open_jobs: Array = [], key_at := "fridge") -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		push_warning("recap: cannot read " + PATH)
		data = {}
	var found := topics(party, open_jobs, key_at, data)
	var out: Array = []
	var last := _line(out, data, "open_" + (party.lost_by if party.lost_by != "" else "fun"), {}, "")
	for side: String in ["mogs", "losses"]:
		var list: Array = found[side]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.w > b.w)
		for t: Dictionary in list.slice(0, PICK):
			last = _line(out, data, t.id, t, last)
	if found.mogs.is_empty() and found.losses.is_empty():
		last = _line(out, data, "nothing", {}, last)
	_line(out, data, "close", {}, last)

	var s: Dictionary = party.stats
	var card := [["Time", _clock(s["time"])], ["Drinks", str(s["drinks"])], ["Jobs done", str(s["jobs"])],
		["Games won", str(s["games"])], ["Served", str(s["served"])], ["Fights W/L", "%d / %d" % [s["fights_won"], s["fights_lost"]]]]
	var mode: String = ["BABY", "NORMAL", "PRO"][clampi(Settings.difficulty, 0, 2)]
	return {"messages": out, "card": card, "card_title": "LAST NIGHT - " + mode + (", best " + _clock(Settings.best_time()) if Settings.difficulty == 2 and Settings.best_time() > 0.0 else "")}

# Co-op: {"messages", "card", "own": peer id -> [drunk, nerves]}. deeds: night_log.gd. The flatmates who stayed away write nothing.
static func team(party: Node, open_jobs: Array, deeds: Dictionary) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not data is Dictionary:
		push_warning("recap: cannot read " + PATH)
		data = {}
	var texts: Dictionary = data.get("team", {})
	data.topics = data.get("topics", {}).duplicate()
	data.topics.merge(texts.get("topics", {}), true)
	for id: String in data.topics:
		data.topics[id] = (data.topics[id] as Array).filter(func(x: Array) -> bool: return not x[0] in Net.missing)
	var out: Array = []
	var last := _line(out, data, "team_open_" + (party.lost_by if party.lost_by != "" else "fun"), {}, "")
	var who: Dictionary = deeds.duplicate()
	var own := {}
	for p: Node in Net.players():
		var id := Net.id_of(p)
		own[id] = [roundi(Net.state_of(id).drunk), roundi(Net.state_of(id).stress)]
		if not who.has(id):
			who[id] = {"name": Net.name_of(p), "n": {}}
	var phrases: Array = texts.get("deeds", [])
	for id: int in who:
		var n: Dictionary = who[id].n
		var did: Array[String] = []
		for d: Array in phrases:   # [events, phrase], the most telling first
			var times := 0
			for what: String in d[0]:
				times += int(n.get(what, 0))
			if times > 0 and did.size() < 4:
				did.append(fill(d[1], {"n": times}))
		var what: String = str(texts.get("nothing", "did nothing at all")) if did.is_empty() else ", ".join(did)
		var lines: Array = (texts.get("lines", []) as Array).filter(func(x: Array) -> bool: return not x[0] in Net.missing and x[0] != last)
		if lines.is_empty():
			continue
		var x: Array = lines.pick_random()
		out.append([x[0], fill(x[1], {"mate": who[id].name, "what": what})])
		last = x[0]
	var left: Array = []
	for id: String in data.get("open_jobs", {}):
		if id in open_jobs:
			left.append(data.open_jobs[id])
	if not left.is_empty():
		last = _line(out, data, "left_open", {"n": left.size(), "what": " and ".join(left.slice(0, 2))}, last)
	_line(out, data, "close", {}, last)
	var s: Dictionary = party.stats
	var card := [["Time", _clock(s["time"])], ["Drinks", str(s["drinks"])], ["Jobs done", str(s["jobs"])],
		["Games won", str(s["games"])], ["Served", str(s["served"])], ["Fights W/L", "%d / %d" % [s["fights_won"], s["fights_lost"]]]]
	return {"messages": out, "card": card, "own": own}

# {"mogs": [...], "losses": [...]}, each {"id", "w": weight, and the values for the text}.
static func topics(party: Node, open_jobs: Array, key_at: String, data: Dictionary) -> Dictionary:
	var mogs: Array = []
	var losses: Array = []
	var add := func(list: Array, id: String, weight: float, values: Dictionary = {}) -> void:
		values.id = id
		values.w = weight + randf() * 8.0
		list.append(values)
	var tally: Dictionary = party.tally
	var count := func(what: String) -> int: return int(tally.get(what, 0))

	var mine := 0
	var mates := {}
	var won := {}
	var failed := {}
	for j: Dictionary in party.job_log:
		if not j.ok:
			failed[j.id] = int(failed.get(j.id, 0)) + 1
		elif j.id in GAMES:
			won[j.id] = int(won.get(j.id, 0)) + 1
		elif str(j.who) == "":
			mine += 1
		else:
			mates[j.who] = int(mates.get(j.who, 0)) + 1
	var theirs := 0
	var best := ""
	for who: String in mates:
		theirs += mates[who]
		if best == "" or mates[who] > mates[best]:
			best = who

	# --- mogs ---
	if count.call("fight_won") > 0:
		add.call(mogs, "fight_won", 100.0, {"n": count.call("fight_won")})
	if count.call("police_left") > 0:
		add.call(mogs, "police_left", 95.0, {"n": count.call("police_left")})
	for game: String in GAMES:
		if won.has(game):
			add.call(mogs, game, 34.0 if game == "rage_cage" else 80.0, {"n": won[game]})   # rage cage: only played
	if count.call("calmed") > 0:
		add.call(mogs, "calmed", 62.0, {"n": count.call("calmed")})
	var right: int = count.call("door_good_in") + count.call("door_bad_out")
	var wrong: int = count.call("door_bad_in") + count.call("door_good_out")
	if right >= 2 and right > wrong:
		add.call(mogs, "door_good", 55.0 + right, {"n": right})
	if mine >= 2 and mine > theirs:
		add.call(mogs, "me_carried", 60.0 + mine * 3.0, {"n": mine, "m": theirs})
	elif mine >= 1 and mine >= theirs:
		add.call(mogs, "me_jobs", 30.0 + mine * 3.0, {"n": mine})
	if best != "":
		add.call(mogs, "mate_jobs", 40.0 + mates[best] * 8.0, {"n": mates[best], "mate": best})
	if count.call("served") >= 3:
		add.call(mogs, "served", 42.0 + count.call("served"), {"n": count.call("served")})
	var chats: int = count.call("talk_good") + count.call("gift")
	if chats >= 2:
		add.call(mogs, "charmer", 36.0, {"n": chats})
	if count.call("scold") > 0:
		add.call(mogs, "scold", 32.0, {"n": count.call("scold")})
	if party.stats["time"] >= 480.0 and party.lost_by != "survived":
		add.call(mogs, "long_night", 45.0, {"time": _clock(party.stats["time"])})
	if int(party.stats["drinks"]) >= 5:
		add.call(mogs, "drinks", 28.0, {"n": int(party.stats["drinks"])})

	# --- losses ---
	if count.call("lost_beer_pong") > 0:
		add.call(losses, "lost_beer_pong", 80.0, {"n": count.call("lost_beer_pong")})
	if count.call("fight_lost") > 0:
		add.call(losses, "fight_lost", 100.0, {"n": count.call("fight_lost")})
	if count.call("blackout") > 0:
		add.call(losses, "blackout", 92.0, {"n": count.call("blackout")})
	if count.call("ambulance") > 0 and party.lost_by != "ambulance":   # (else it is the first line already)
		add.call(losses, "ambulance", 90.0, {"n": count.call("ambulance")})
	if count.call("door_bad_in") > 0:
		add.call(losses, "bad_in", 70.0 + count.call("door_bad_in") * 4.0, {"n": count.call("door_bad_in")})
	if failed.has("calm"):
		add.call(losses, "calm_failed", 66.0, {"n": failed.calm})
	if failed.has("bar_shift"):
		add.call(losses, "bar_failed", 60.0, {"n": failed.bar_shift})
	if failed.has("door_shift"):
		add.call(losses, "door_failed", 48.0, {"n": failed.door_shift})
	if count.call("door_good_out") > 0:
		add.call(losses, "good_out", 55.0 + count.call("door_good_out") * 4.0, {"n": count.call("door_good_out")})
	if count.call("unserved") > 0:
		add.call(losses, "unserved", 46.0 + count.call("unserved") * 2.0, {"n": count.call("unserved")})
	if count.call("key_missing") > 0 or key_at == "player":
		add.call(losses, "key_pocket" if key_at == "player" else "key_missing", 52.0, {"n": maxi(count.call("key_missing"), 1)})
	var left: Array = []
	for id: String in data.get("open_jobs", {}):   # in the order of the file: the worst first
		if id in open_jobs:
			left.append(data.open_jobs[id])
	if not left.is_empty():
		add.call(losses, "left_open", 44.0 + left.size() * 5.0, {"n": left.size(), "what": " and ".join(left.slice(0, 2))})
	if theirs >= 2 and theirs > mine:
		add.call(losses, "lazy", 50.0, {"n": theirs, "m": mine})
	elif mine == 0 and theirs == 0 and party.stats["time"] >= 120.0:
		add.call(losses, "no_jobs", 40.0)
	var cross: int = count.call("talk_angry")
	if cross > 0:
		add.call(losses, "angry", 36.0, {"n": cross})
	var nope: int = count.call("refuse") + count.call("too_late")
	if nope > 0:
		add.call(losses, "refused", 30.0, {"n": nope})
	return {"mogs": mogs, "losses": losses}

static func _clock(secs: float) -> String:
	var t := int(secs)
	return "%d:%02d" % [t / 60, t % 60]

# The flatmate's own success is bragged about by them ("{mate}" variants), everybody else's topics by anyone but them.
static func variants(data: Dictionary, id: String, v: Dictionary) -> Array:
	var all: Array = data.get("topics", {}).get(id, [])
	if not v.has("mate"):
		return all
	return all.filter(func(x: Array) -> bool: return x[0] == v.mate)

static func _line(out: Array, data: Dictionary, id: String, v: Dictionary, last: String) -> String:
	var all := variants(data, id, v)
	var fresh := all.filter(func(x: Array) -> bool: return x[0] != last)
	if not fresh.is_empty():
		all = fresh
	if all.is_empty():
		return last
	var x: Array = all.pick_random()
	out.append([x[0], fill(x[1], v)])
	return x[0]

static func fill(text: String, v: Dictionary) -> String:
	var one := int(v.get("n", 0)) == 1
	while text.contains("["):
		var a := text.find("[")
		var b := text.find("]", a)
		if b < 0:
			break
		var forms := text.substr(a + 1, b - a - 1).split("|")
		text = text.left(a) + forms[0 if one else forms.size() - 1] + text.substr(b + 1)
	for k: String in ["n", "m", "mate", "time", "what"]:
		if v.has(k):
			text = text.replace("{%s}" % k, str(v[k]))
	return text
