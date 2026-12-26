# Not a job: the player's pockets. The bag key (E) with something in a hand puts it away (right hand first, then the
# cigarette, then the kitchen key; two-handed things and bar shift drinks stay). With nothing to put away it opens a small
# panel (the game keeps running): forward / back, arrows or wheel choose, click or Enter takes the thing into the hand and
# closes it, bag key / Esc closes. Unopened beers and unlit cigarettes are counted (pickups_job.gd fills them, too); every
# other thing is kept as it is. The key in the pocket is player.key_away: it cannot get lost.
#   beers, cigs, open, close(), count("beer"/"cig"), use_up("beer"/"cig"), pack("beer"/"cig"), pocketed(item), action()
extends Node

const Catalog = preload("res://scripts/props/catalog.gd")
const Character = preload("res://scripts/character/character.gd")

const MAX := {"beer": 6, "cig": 10}
const MAX_THINGS := 8   # put-away things besides those two counts
const W := 128.0
const RIGHT := 314.0
const BOTTOM := 208.0
const ROW := 13.0
const TEAL := Color(0.10, 0.36, 0.40)
const Friend = preload("res://scripts/net/friend.gd")
# Co-op: everybody's pockets are on their own computer. The host keeps what each friend says is in theirs (_far), and tells
# them what one of its modules put in or used up.
const NET := ["net_pockets", "net_hold", "use_up", "pack", "close", "net_leave_bar"]
var _far := {}          # host: peer id -> {"beer": count, "cig": count, "items": [item]}
var _told: Array = []   # client: what the host was told last

var random := false
var jobs: Node
var beers := 0
var cigs := 0
var things: Array[Node3D] = []   # out of the tree: an opened beer, a long drink, a trash bag, a lit cigarette ...
var open := false
var _sel := 0
var _panel: Control

func setup(j: Node) -> void:
	jobs = j
	var layer := CanvasLayer.new()
	layer.layer = 21
	add_child(layer)
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.draw.connect(_draw)
	layer.add_child(_panel)

func can_start(_id: String) -> bool:
	return false

func start(_id: String) -> void:
	pass

func _player() -> Node:
	return Net.who()

# The one being served is on another computer.
func _away() -> bool:
	return Net.running and not Net.is_local(Net.who())

func _pockets_of() -> Dictionary:
	var id := Net.id_of(Net.who())
	if not _far.has(id):
		_far[id] = {"beer": 0, "cig": 0, "items": []}
	return _far[id]

func net_pockets(beer: int, cig: int, items: Array) -> void:
	if _away():
		_far[Net.id_of(Net.who())] = {"beer": beer, "cig": cig, "items": items}

# They took something out of their pockets into the right hand: the real thing is here.
func net_hold(what: Dictionary) -> void:
	if _away():
		Net.who().hold(Friend.unpack(what))

# ---------- contents ----------

# n is a `kind` nobody has started on (never a bar shift drink).
func _fresh(n: Variant, kind: String) -> bool:
	if not is_instance_valid(n):
		return false
	var p := _player()
	return str(n.get_meta("item", "")) == kind and not n.has_meta("shift") and int(n.get_meta("sips", p.SIPS)) >= int(p.SIPS)

func _in_hand(kind: String) -> bool:
	var p := _player()
	return p != null and _fresh(p.cig if kind == "cig" else p.held, kind)

# How many the player has: pockets plus an unopened one in the hand.
func count(kind: String) -> int:
	if _away():   # their count, the one in their hand included
		return int(_pockets_of()[kind])
	return (cigs if kind == "cig" else beers) + int(_in_hand(kind))

# Removes one, the one in the hand first.
func use_up(kind: String) -> bool:
	if _away():
		if count(kind) <= 0:
			return false
		_pockets_of()[kind] -= 1
		Net.tell(Net.who(), "inventory", "use_up", [kind])
		return true
	if _in_hand(kind):
		if kind == "cig":
			_player()._drop_cig()
		else:
			_player().take().queue_free()
			_gone()
	elif kind == "cig" and cigs > 0:
		cigs -= 1
	elif kind == "beer" and beers > 0:
		beers -= 1
	else:
		return false
	return true

# A thing with meta "item" `item` is in the pockets (the puke job's bags).
func pocketed(item: String) -> bool:
	if _away():
		return item in (_pockets_of().items as Array)
	return things.any(func(n: Node3D) -> bool: return str(n.get_meta("item", "")) == item)

func _exit_tree() -> void:
	for n in things:
		n.free()
	things.clear()

# ---------- putting away ----------

# Co-op client: the drink that left the hand is gone on the host too.
func _gone() -> void:
	if Net.client():
		Net.ask_put(Vector3.INF)

# What the bag key does now: "put away", "pockets" (the panel) or "" (nothing to do: full arms, a bar shift drink).
func action() -> String:
	var p := _player()
	if p == null:
		return ""
	var full: bool = p.held != null and is_instance_valid(p.held)
	if full and str(p._mode) == "two":
		return ""
	if (full and not p.held.has_meta("shift")) or p.cig != null or p._key_out():
		return "put away"
	return "" if full else "pockets"

# false: the hands are empty.
func _put_away() -> bool:
	var p := _player()
	var full: bool = p.held != null and is_instance_valid(p.held)
	if full and str(p._mode) == "two":
		_flash("Too big for your pocket")
	elif full and not p.held.has_meta("shift"):
		_stow_right()
	elif p.cig != null:
		_stow_cig()
	elif p._key_out():
		p.key_away = true
		_flash("Kitchen key put away")
	else:
		return full   # a drink of the bar shift: it stays
	return true

# Local co-op, swipe down: out of the bar (quick lobby), what is in a hand into the pocket or, without room there, down; empty hands: the panel.
func swipe_down() -> void:
	var p := _player()
	if p == null:
		return
	if Settings.quick and (p.pinned and jobs.locked or _behind_bar(p)):   # (the quick lobby's solo shift does not tie)
		if Net.client():
			Net.ask("inventory", "net_leave_bar")
		else:
			net_leave_bar()
		return
	if open or not _usable():
		return
	if p.held != null and is_instance_valid(p.held):
		if str(p.held.get_meta("item", "")).begins_with("crate_"):
			p._put_down()
		elif str(p._mode) == "two":
			_flash("Too big for your pocket")
		elif not p.held.has_meta("shift"):
			stow("right")
	elif p.cig != null:
		stow("cig")
	elif not _put_away():
		_show()

# In a shift of this computer's player (the meters are up) and standing behind the bar.
func _behind_bar(p: Node) -> bool:
	var hud := jobs.get_node_or_null("hud")
	if hud == null or (hud.get("_bar") as Dictionary).is_empty():
		return false
	var at_bar: GDScript = load("res://scripts/jobs/bar_shift_job.gd")
	return get_tree().get_nodes_in_group("furniture").any(func(n: Node) -> bool: return n.get_meta("type", "") == "bar_l" and at_bar.at_bar(n, p))

func net_leave_bar() -> void:
	var bar: Node = jobs.modules.get("bar_shift")
	if Settings.quick and bar != null and bar.has_method("leave_bar"):
		bar.leave_bar()

# Into the pocket; an empty bottle or no room: put down (a cigarette: gone). which: "right" or "cig".
func stow(which: String) -> void:
	var p := _player()
	if which == "cig":
		if p.cig != null and not _stow_cig():
			p._drop_cig()
		return
	var n: Node3D = p.held
	if str(n.get_meta("item", "")) not in ["beer", "long"] or int(n.get_meta("sips", 1)) > 0:
		_stow_right()
	if p.held == n:
		p._put_down()

func _stow_right() -> void:
	var p := _player()
	if _fresh(p.held, "beer"):
		if beers >= int(MAX.beer):
			_flash("Pockets full")
		else:
			p.take().queue_free()
			_gone()
			beers += 1
			_flash("Beer put away (%d/%d)" % [beers, MAX.beer])
	elif things.size() >= MAX_THINGS:
		_flash("Pockets full")
	else:
		var n: Node3D = p.take()
		_gone()
		things.append(n)
		_flash("%s put away" % _name(n))

# false: no room, it stays in the hand.
func _stow_cig() -> bool:
	var p := _player()
	if _fresh(p.cig, "cig") and cigs < int(MAX.cig):
		p._drop_cig()
		cigs += 1
		_flash("Cigarette put away (%d/%d)" % [cigs, MAX.cig])
	elif not _fresh(p.cig, "cig") and things.size() < MAX_THINGS:
		things.append(p._drop_cig(true))
		_flash("Cigarette put away")
	else:
		_flash("Pockets full")
		return false
	return true

func _name(n: Node3D) -> String:
	var left := int(n.get_meta("sips", _player().SIPS))
	match str(n.get_meta("item", "")):
		"beer":
			return "Opened beer" if left > 0 else "Empty bottle"
		"long":
			return "Long drink" if left > 0 else "Empty glass"
		"cig":
			return "Lit cigarette"
		"shot":
			return "Shot"
		"trash_bag":
			return "Trash bag"
		"trash_bag_full":
			return "Full trash bag"
	return "Thing"

# A new one into the pocket; false when it is full.
func pack(kind: String) -> bool:
	if _away():
		if count(kind) >= int(MAX[kind]):
			Net.flash(Net.who(), "Pockets full", 1.5)
			return false
		_pockets_of()[kind] += 1
		Net.tell(Net.who(), "inventory", "pack", [kind])
		return true
	var n := cigs if kind == "cig" else beers
	if n >= int(MAX[kind]):
		_flash("Pockets full")
		return false
	n += 1
	if kind == "cig":
		cigs = n
	else:
		beers = n
	_flash("%s packed (%d/%d)" % ["Cigarette" if kind == "cig" else "Beer", n, MAX[kind]])
	return true

func _flash(text: String) -> void:
	var hud := jobs.get_node_or_null("hud")
	if hud != null:
		hud.flash(text, 1.5)

# ---------- panel ----------

# "beer", "cig", then every put-away thing (the node itself) and "key".
func _rows() -> Array:
	var rows: Array = ["beer", "cig"]
	rows.append_array(things)
	if _player() != null and _player().key_away:
		rows.append("key")
	return rows

func _label(row: Variant) -> String:
	if row is Node3D:
		var sips := int(row.get_meta("sips", 0))
		var part := str(row.get_meta("item", "")) in ["beer", "long", "cig"] and sips > 0
		return _name(row) + (" (%d/%d)" % [sips, _player().SIPS] if part else "")
	match str(row):
		"beer":
			return "Beer x%d" % beers
		"cig":
			return "Cigarettes x%d" % cigs
	return "Kitchen key"

# The chosen row into the hand: key and cigarette into the left one (they swap places), everything else into the right.
func _take_out() -> void:
	var rows := _rows()
	var p := _player()
	var row: Variant = rows[mini(_sel, rows.size() - 1)]
	var thing: Node3D = row if row is Node3D else null
	var id: String = str(thing.get_meta("item", "")) if thing != null else str(row)
	if (id == "beer" and thing == null and beers <= 0) or (id == "cig" and thing == null and cigs <= 0):
		_flash("No %s in your pockets" % ("beer" if id == "beer" else "cigarettes"))
		return
	if id in ["cig", "key"]:
		if str(p._mode) == "two":
			_flash("Your hands are full")
			return
		if p.cig != null and not _stow_cig():
			return
		if id == "key":
			p.key_away = false
			close()
			return
		if p._key_out():
			p.key_away = true
		elif not p.can_smoke():
			_flash(p.no_smoke_why())
			return
	elif p.held != null:
		_flash("Your right hand is full")
		return
	var n := thing
	if n != null:
		things.erase(n)
	elif id == "beer":
		n = Catalog.make("beer_bottle")
		beers -= 1
	else:
		n = Character.make_item("cigarette")
		cigs -= 1
	n.set_meta("item", id)
	p.hold(n)
	if Net.client() and id != "cig":
		Net.ask("inventory", "net_hold", [Friend._what(n)])
	close()

# Nothing else has the player's attention.
func _usable() -> bool:
	var p := _player()
	var party := get_tree().get_first_node_in_group("party")
	var phone: Node = jobs.get_node_or_null("phone")
	return p != null and not p.frozen and not jobs.busy and not jobs.locked \
		and (phone == null or phone.get("open") != true) and (party == null or party.hands_free())

func close() -> void:
	if _away():   # a module of the host shuts theirs
		Net.tell(Net.who(), "inventory", "close")
		return
	open = false
	_panel.visible = false

func _show() -> void:
	open = true
	_sel = 0
	_panel.visible = true
	_panel.queue_redraw()

func _move(d: int) -> void:
	_sel = posmod(_sel + d, _rows().size())

func _input(e: InputEvent) -> void:
	var used := false
	if e is InputEventKey and e.pressed:
		if e.keycode == Settings.code("bag"):
			used = open or _usable()
			if used and not e.echo:
				if open:
					close()
				elif not _put_away():
					_show()
		elif open:
			used = true
			var k: int = e.keycode
			if k == KEY_UP or k == Settings.code("forward"):
				_move(-1)
			elif k == KEY_DOWN or k == Settings.code("back"):
				_move(1)
			elif k == KEY_ENTER or k == KEY_KP_ENTER:
				if not e.echo:
					_take_out()
			elif k == KEY_ESCAPE:
				close()
			else:
				used = false
	elif open and e is InputEventMouseButton:
		used = true   # clicks never reach the world while the pockets are open
		if e.pressed:
			match e.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					_move(-1)
				MOUSE_BUTTON_WHEEL_DOWN:
					_move(1)
				MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
					_take_out()
	if used:
		get_viewport().set_input_as_handled()

func _process(_dt: float) -> void:
	if Net.client() and Net.going:
		var now := [count("beer"), count("cig"), things.map(func(n: Node3D) -> String: return str(n.get_meta("item", "")))]
		if now != _told:
			_told = now
			Net.ask("inventory", "net_pockets", now)
	if not open:
		return
	if not _usable():
		close()
		return
	_sel = mini(_sel, _rows().size() - 1)
	_panel.queue_redraw()

func _text(at: Vector2, text: String, col: Color) -> void:
	_panel.draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, col)

func _draw() -> void:
	var rows := _rows()
	var h := 15.0 + rows.size() * ROW + 12.0
	var o := Vector2(RIGHT - W, BOTTOM - h)
	_panel.draw_rect(Rect2(o, Vector2(W, h)).grow(3), Color(0.08, 0.08, 0.1))
	_panel.draw_rect(Rect2(o, Vector2(W, h)), Color.WHITE)
	_panel.draw_rect(Rect2(o, Vector2(W, 15)), TEAL)
	_text(o + Vector2(5, 11), "Pockets", Color.WHITE)
	for i in rows.size():
		var y := o.y + 15.0 + i * ROW
		if i == _sel:
			_panel.draw_rect(Rect2(o.x, y, W, ROW), Color(0.78, 0.90, 0.88))
		var none: bool = (rows[i] is String and rows[i] == "beer" and beers == 0) or (rows[i] is String and rows[i] == "cig" and cigs == 0)
		_text(Vector2(o.x + 6, y + 10), _label(rows[i]), Color(0.55, 0.57, 0.6) if none else Color(0.07, 0.08, 0.09))
	var hint := Settings.pad("Click take    %s close" % Settings.key_name("bag"), "Tap: take    Swipe down: close")
	if ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x > W - 8:
		hint = Settings.pad("%s close" % Settings.key_name("bag"), "Tap: take")
	_text(Vector2(o.x + 5, o.y + h - 3), hint, Color(0.45, 0.47, 0.5))
