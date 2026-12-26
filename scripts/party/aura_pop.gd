# Party module: hyperbole about the aura. Every aura_up / aura_down pops up as "+500 AURA" or "-10000 AURA": absurd round
# numbers that only grow with the size of the change, never the true value.
extends Node

const LIFE := 1.3
const MAX := 3
const BUNDLE_T := 0.8       # s: small changes this close together become one text
const SMALL := 6.0          # below: small; from BIG on: huge
const BIG := 12.0
const VALUES := [[100, 100, 200, 300], [500, 500, 1000], [5000, 10000, 10000]]   # per tier
const SIZES := [12, 15, 19]
const GAIN := Color(1.0, 0.80, 0.14)    # gold, like the glow
const FLASH := Color(0.82, 1.0, 0.9)
const LOSS := Color(0.68, 0.44, 0.43)
const WIDEST := 98.0
# Where: x = middle of the texts, y = lowest text, z = nothing above this.
const WALK := Vector3(264, 166, 108)        # under the HUD's message line, above the pockets
const PHONE := Vector3(50, 74, 40)          # left of the phone, above the stacked meters and their notes
const TALK := Vector3(54, 116, 68)          # left of the face, between what they say and the question
const TABLE := Vector3(254, 134, 58)        # table games: left of the aim bar, under the message

var party: Node
var items: Array[Dictionary] = []   # oldest first
var _rng := RandomNumberGenerator.new()
var _layer: CanvasLayer
var _art: Control
var _font: SystemFont
var _at := WALK

func setup(p: Node) -> void:
	party = p
	process_mode = Node.PROCESS_MODE_ALWAYS   # a talk disables the world; the pause is checked in _process
	_rng.randomize()
	_font = SystemFont.new()   # the menu's chunky face
	_font.font_names = PackedStringArray(["Impact", "Arial Black"])
	_font.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	_layer = CanvasLayer.new()
	_layer.layer = 55   # over the minigames (50), under the blackout (60) and the pause menu (80)
	add_child(_layer)
	_art = Control.new()
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.draw.connect(_draw)
	_layer.add_child(_art)
	party.aura_up.connect(_add.bind(true))
	party.aura_down.connect(_add.bind(false))

func _muted() -> bool:
	return party.stage in ["intro", "ending", "blackout"]

func _add(amount: float, up: bool) -> void:
	if amount <= 0.0 or _muted():
		return
	var last: Dictionary = items.back() if not items.is_empty() else {}
	if not last.is_empty() and last.up == up and amount < SMALL and float(last.age) < BUNDLE_T:
		last.sum += amount
		_roll(last)
		last.age = 0.0
		return
	var it := {"up": up, "sum": amount, "age": 0.0, "value": 0, "tier": 0}
	_roll(it)
	items.append(it)
	if items.size() > MAX:
		items.pop_front()

# A bundle never shows less than it did before.
func _roll(it: Dictionary) -> void:
	var tier := 0 if it.sum < SMALL else (1 if it.sum < BIG else 2)
	var pool: Array = VALUES[tier]
	var v: int = pool[_rng.randi() % pool.size()]
	it.tier = tier
	it.value = maxi(v, int(it.value))

func text_of(it: Dictionary) -> String:
	return "%s%d AURA" % ["+" if it.up else "-", it.value]

func _process(dt: float) -> void:
	if _muted():
		items.clear()
		_art.queue_redraw()
		return
	if get_tree().paused or items.is_empty():
		return
	for it in items:
		it.age += dt
	items = items.filter(func(i: Dictionary) -> bool: return i.age < LIFE)
	_at = _spot()
	_art.queue_redraw()

func _spot() -> Vector3:
	var jobs := get_tree().get_first_node_in_group("jobs")
	if jobs == null:
		return WALK
	if jobs.busy and jobs.current != null:
		return TALK if jobs.current.id == "talk" else TABLE
	var phone := jobs.get_node_or_null("phone")
	if phone == null or not phone.open:
		return WALK
	var low := Settings.drop(55, 22)   # the meters are at the bottom of a tall picture
	return PHONE + Vector3(0, low, low)

# Newest at the bottom; it shoves the older ones up as it grows, so they never overlap.
func _draw() -> void:
	var floor_y := INF
	for i in range(items.size() - 1, -1, -1):
		var it := items[i]
		var age: float = it.age
		var t := age / LIFE
		var size: int = SIZES[it.tier]
		var text := text_of(it)
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if w > WIDEST:
			size = int(size * WIDEST / w)
			w = _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var k := clampf(age / 0.2, 0.0, 1.0) - 1.0
		var pop := 1.0 + 2.7 * k * k * k + 1.7 * k * k   # 0 .. a little over .. 1
		var x := _at.x
		var y := _at.y
		var col := GAIN
		var tilt := 0.0
		if it.up:
			y -= 14.0 * smoothstep(0.15, 1.0, t)
			col = FLASH.lerp(GAIN, clampf((age - 0.1) / 0.25, 0.0, 1.0))
		else:
			y -= 9.0 * (1.0 - t * t)
			x += sin(age * 45.0) * 3.0 * maxf(1.0 - age / 0.45, 0.0)
			tilt = 0.09 * smoothstep(0.3, 1.0, t)
			col = LOSS
		y = minf(y, floor_y)
		floor_y = y - (size + 2.0) * clampf(pop, 0.0, 1.0)
		if y - size * 0.5 < _at.z - 14.0:
			continue   # no room left above
		col.a = 1.0 - smoothstep(0.65, 1.0, t)
		_art.draw_set_transform(Vector2(roundf(x), roundf(y)), tilt, Vector2.ONE * maxf(pop, 0.05))
		var from := Vector2(-roundf(w * 0.5), roundf(size * 0.38))
		_art.draw_string_outline(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, col.a))
		_art.draw_string(_font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
