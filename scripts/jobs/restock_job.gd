# Job "restock_bar": the bar has run dry (crates and free drinks gone, kegs empty). Carry one beer crate and one bottle
# box from the garage shelves to the bar counter, in any order. Shelves, carrying, counter and stock look come from
# bar_shift_job.gd; no shift runs while the bar is dry (an open shift ticket waits, the counter restocks first).
# Quick lobby (Settings.quick): the shelves hand out crates at any time and the counter takes them without a shift.
extends Node

const Hotspot = preload("res://scripts/jobs/hotspot.gd")
const ID := "restock_bar"
const Catalog = preload("res://scripts/props/catalog.gd")
const KINDS := {   # kind -> [shelf type, carried item, name, the bar's take node]
	"beer": ["shelf_beer", "crate_beer", "a beer crate", "TakeBeer"],
	"long": ["shelf_bottles", "crate_long", "a long drink crate", "TakeLong"]}

var random := true
var jobs: Node
var _missing: Array[String] = []
var _spots := {}   # kind -> shelf hotspots
var _text := ""
var _t := 0.0
var _quick_spots := {}   # quick lobby: kind -> shelf hotspots of its own

func setup(j: Node) -> void:
	jobs = j
	j.register(ID, self)
	j.completed.connect(_done)

func _shift() -> Node:
	return jobs.modules.get("bar_shift")

func can_start(_id: String) -> bool:
	var s := _shift()
	# only when something is really missing (the tutorial asks for it with a full bar)
	return s != null and (Settings.practice or short_of(s._beer, s._long, s.STOCK, s.LOW)) \
		and s._find_bar() != null and not s._on and not (s._duo() != null and s._duo()._on) \
		and s._shelf_node("shelf_beer") != null and s._shelf_node("shelf_bottles") != null

# 4 or more drinks gone in total, or one kind nearly out.
static func short_of(beer: int, long: int, stock: int, low: int) -> bool:
	return stock * 2 - beer - long >= 4 or mini(beer, long) <= low

# The free drink of that kind at the bar is gone (pickups_job.gd).
func is_dry(kind: String) -> bool:
	return jobs.active.has(ID) and kind in _missing

func start(_id: String) -> void:
	var s := _shift()
	s._bar = s._find_bar()
	s._ensure_counter()
	_missing.assign(KINDS.keys())
	_offer_shelves()
	_text = ""
	_apply()
	_update()

func _offer_shelves() -> void:
	_drop_shelves()
	for kind: String in KINDS:
		_spots[kind] = _shift()._shelf_spots(KINDS[kind][0])

func _drop_shelf(kind: String) -> void:
	for n in _spots.get(kind, []):
		if is_instance_valid(n):
			n.queue_free()
	_spots.erase(kind)

func _drop_shelves() -> void:
	for kind: String in _spots.keys():
		_drop_shelf(kind)

# Show what is (still) missing on the bar.
func _apply() -> void:
	var s := _shift()
	if not is_instance_valid(s._bar):
		return
	s._look(0 if "beer" in _missing else s.STOCK, 0 if "long" in _missing else s.STOCK)
	for kind: String in KINDS:
		var take := s._bar.find_child(KINDS[kind][3], true, false) as Node3D
		if take == null:
			continue
		take.visible = not kind in _missing
		var spot := take.get_node_or_null("Hotspot")
		if spot != null:
			spot.set("hint", "The bar is empty" if kind in _missing else ("Take a beer" if kind == "beer" else "Take a long drink"))

# Step text, marker and counter hint follow what the player carries.
func _update() -> void:
	var s := _shift()
	if not is_instance_valid(s._bar):
		return
	var item: String = s._held_item()
	for p: Node in Net.players():   # co-op: whoever carries one
		if p.held != null and is_instance_valid(p.held) and str(p.held.get_meta("item", "")).begins_with("crate_"):
			item = p.held.get_meta("item")
	for c: Area3D in s._counter_spots:
		if is_instance_valid(c):
			c.set("hint", "Restock the bar" if item.begins_with("crate_") else "The bar is empty")
	var text := ""
	var where: Vector3 = s._bar.global_position
	var open: Array[String] = []   # not carried by a flatmate
	for kind: String in _missing:
		if not jobs.claimed.has("restock_" + kind):
			open.append(kind)
	if open.is_empty():
		text = "%s is on it" % jobs.claimed.get(ID, "Someone")
	elif open.any(func(k: String) -> bool: return KINDS[k][1] == item):
		text = "Put it on the bar counter"
	else:
		var names := open.map(func(k: String) -> String: return KINDS[k][2])
		text = "Get %s from the garage" % " and ".join(PackedStringArray(names))
		var shelf: Node3D = s._shelf_node(KINDS[open[0]][0])
		if shelf != null:
			where = shelf.global_position
	if text != _text:
		_text = text
		jobs.set_step(ID, text, where)

# The counter was used (bar_shift_job.gd forwards it).
func counter() -> void:
	var item: String = _shift()._held_item()
	var hud := jobs.get_node_or_null("hud")
	for kind: String in _missing:
		if KINDS[kind][1] == item and not jobs.claimed.has("restock_" + kind):
			Net.who().take().queue_free()
			_deliver(kind)
			return
	if hud != null:
		hud.flash("%s is on it" % jobs.claimed[ID] if jobs.claimed.has(ID) else "The bar is empty", 1.5)

func _deliver(kind: String) -> void:
	_missing.erase(kind)
	_apply()
	if _missing.is_empty():
		jobs.complete(ID, true)
	else:
		_update()

# Also reached by the F6 panel: put the bar back as it was.
func _done(id: String, _ok: bool) -> void:
	if id != ID:
		return
	_missing.clear()
	_drop_shelves()
	jobs.claimed.erase(ID)
	var s := _shift()
	if _ok:
		s._beer = s.STOCK
		s._long = s.STOCK
	_apply()
	for c: Area3D in s._counter_spots:
		if is_instance_valid(c):
			c.set("hint", "Start the bar shift")

func _process(dt: float) -> void:
	if Settings.quick and Net.going:
		_quick()
	if not jobs.active.has(ID):
		return
	_t -= dt
	if _t <= 0.0:   # the take spots appear up to 1 s after the bar
		_t = 0.5
		_apply()
	_update()

# ---------- quick lobby ----------

# One click box per shelf: whoever else put one there (a shift, a job) serves the one who clicked, too, and ours steps back.
func _quick() -> void:
	var s := _shift()
	if s == null:
		return
	var duo: Node = s._duo()
	var fridge: Node = jobs.modules.get("fridge")
	for kind: String in KINDS:
		var type: String = KINDS[kind][0]
		if (_quick_spots.get(kind, []) as Array).is_empty():
			_quick_spots[kind] = s._shelf_spots(type)
			for n: Area3D in _quick_spots[kind]:
				n.on_interact = _quick_shelf.bind(kind)
		var others: Array = []
		others.append_array(s._shelves.get(type, []))
		others.append_array(_spots.get(kind, []))
		if kind == "beer" and fridge != null:
			others.append_array(fridge._shelves)
		var taken := false
		for n: Variant in others:
			if is_instance_valid(n) and not n.is_queued_for_deletion():
				n.on_interact = _quick_shelf.bind(kind)   # (the shift's would hand the crate to the bartender)
				taken = true
		if duo != null and duo._shelves.any(func(n: Variant) -> bool: return is_instance_valid(n) and not n.is_queued_for_deletion()):
			taken = true
		for n: Area3D in _quick_spots[kind]:
			n.collision_layer = 0 if taken else Hotspot.LAYER
	var carried: bool = Net.players().any(func(p: Node) -> bool: return _crate_of(p) != "")
	for c: Variant in s._counter_spots:
		if not is_instance_valid(c):
			continue
		c.on_interact = _quick_counter
		if not s._on and not jobs.active.has(ID):
			if carried:
				c.hint = "Restock the bar"
			elif c.hint == "Restock the bar":
				c.hint = "Start the bar shift"

# The crate p carries, "" = none.
func _crate_of(p: Node) -> String:
	if p.held == null or not is_instance_valid(p.held):
		return ""
	var item := str(p.held.get_meta("item", ""))
	return item if item.begins_with("crate_") else ""

func _quick_shelf(kind: String) -> void:
	var p := Net.who()
	var had := _crate_of(p)
	if had != "":   # put back; from the other kind of shelf: swap
		p.take().queue_free()
		if had == KINDS[kind][1]:
			return
	elif p.held != null and is_instance_valid(p.held):
		return
	give(kind)

func _quick_counter() -> void:
	var s := _shift()
	var p := Net.who()
	var crate := _crate_of(p)
	var duo: Node = s._duo()
	if crate == "" or s._on or jobs.active.has(ID) or (duo != null and duo._on):
		s._counter()
		return
	p.take().queue_free()
	if crate == "crate_beer":
		s._beer = s.STOCK
	else:
		s._long = s.STOCK
	s._bar = s._find_bar()
	s._look(s._beer, s._long)

# ---------- flatmates ----------

func helper_tasks() -> Array:
	var s := _shift()
	var out := []
	if not jobs.active.has(ID) or not is_instance_valid(s._bar):
		return out
	for kind: String in _missing:
		var type: String = KINDS[kind][0]
		if s._held_item() == KINDS[kind][1] or s._shelf_node(type) == null:
			continue
		out.append({"id": "restock_" + kind, "label": s.HELP["restock_" + kind][2], "stops": [
			{"at": s._shelf_front(type), "secs": 3.0, "carry": s.SHELF_ITEMS[type][0]},
			{"at": s._bar.to_global(s.FRONT), "secs": 3.0, "carry": ""}]})
	return out

func helper_begin(id: String) -> void:
	if jobs.active.has(ID):
		jobs.claimed[ID] = jobs.claimed[id]   # party.gd: someone is on it
		_drop_shelf(id.trim_prefix("restock_"))
		_update()

# A crate of that kind straight into the player's (free) hands, like one from the shelf.
func give(kind: String) -> Node3D:
	var n: Node3D = Catalog.make(_shift().SHELF_ITEMS[KINDS[kind][0]][0])
	n.set_meta("item", KINDS[kind][1])
	n.set_meta("shift", true)
	Net.who().hold_two_handed(n)
	return n

# The player takes the crate off the flatmate: the delivery is theirs.
func helper_takeover(id: String) -> void:
	_unclaim()
	var kind := id.trim_prefix("restock_")
	give(kind)
	if jobs.active.has(ID) and kind in _missing:
		_drop_shelf(kind)
		_spots[kind] = _shift()._shelf_spots(KINDS[kind][0])
		_text = ""
		_update()

# Nothing delivered or in the player's arms yet.
func untouched(_id: String) -> bool:
	return _missing.size() == KINDS.size() and not str(_shift()._held_item()).begins_with("crate_")

# The job may be over (or never have run) by now: then there is nothing left to deliver.
func helper_finish(id: String) -> void:
	_unclaim()
	var kind := id.trim_prefix("restock_")
	if jobs.active.has(ID) and kind in _missing:
		_deliver(kind)

func helper_fail(id: String) -> void:
	_unclaim()
	var kind := id.trim_prefix("restock_")
	if jobs.active.has(ID) and kind in _missing:
		_spots[kind] = _shift()._shelf_spots(KINDS[kind][0])
		_update()

func _unclaim() -> void:
	if not jobs.claimed.has("restock_beer") and not jobs.claimed.has("restock_long"):
		jobs.claimed.erase(ID)
