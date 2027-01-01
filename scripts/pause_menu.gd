# The Esc menu: Continue / Give up, then "Are you sure?". `PauseMenu.open(tree, on_give_up)` from a minigame
# (minigame.gd ask_give_up) or the world (player.gd). While it is up the tree is paused and time stands still
# (time_scale 0 also stops the SceneTreeTimers that ignore the pause), and it swallows all input. It closes only once
# the key or button that chose is let go again, so nothing leaks into the game.
extends CanvasLayer

const Tape = preload("res://scripts/menu/tape.gd")
const PauseSet = preload("res://scripts/menu/pause_set.gd")
const LINES := ["The night is young. You are not a bottle cap.", "Nico will hear about this.",
	"Somebody is filming, by the way.", "That was the whole effort?"]
const HELD_KEYS := ["jump", "bag"]   # actions that must be let go before it closes
const NAMES := [["CONTINUE", "GIVE UP"], ["Yes, I'm a quitter", "No"]]
# co-op, out of the night: [host, friend]
const COOP_NAMES := [[["CONTINUE", "END THE NIGHT"], ["Yes, end it for all", "No"]], [["CONTINUE", "LEAVE THE NIGHT"], ["Yes, I'm off", "No"]]]
const HINTS := [["Cold one. Back to the party.", "Drink some water and go to bed."], ["The night ends here.", "Stay. Obviously."]]
const LABEL_Y := 199.0
const STRIP_Y := 224.0
# the frozen game behind the table: out of focus, cold and dark
const BACKDROP := "shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_nearest, repeat_disable;
void fragment() {
	vec3 c = vec3(0.0);
	for (int x = -2; x <= 2; x++) for (int y = -2; y <= 2; y++)
		c += texture(screen, SCREEN_UV + vec2(float(x), float(y)) * 1.6 * SCREEN_PIXEL_SIZE).rgb;
	c /= 25.0;
	c = mix(c, vec3(dot(c, vec3(0.299, 0.587, 0.114))), 0.4) * vec3(0.42, 0.36, 0.62) + vec3(0.012, 0.004, 0.03);
	c *= 1.0 - 0.6 * dot(UV - 0.5, UV - 0.5) * 2.0;
	COLOR = vec4(c, 1.0);
}"
static var _backdrop: Shader

var _on_give_up: Callable
var _night := false    # co-op: "give up" is about the whole night, not a minigame
var _mouse := Input.MOUSE_MODE_CAPTURED
var _scale := 1.0
var _was_paused := false
var _born := 0
var _confirm := false
var _sel := 0
var _leaving := false   # decided: waiting for the release
var _give := false
var _key := 0           # the key that decided (0: the mouse)
var _root: Control
var _vp: SubViewport
var _table: Node3D         # pause_set.gd
var _items: Array = []   # [page][i] the labels (Tape)
var _line: Label         # the joke on the second page
var _hint: Label
var _last := 0           # µs: delta is 0 while it is up

# Opens it; null if it is open already.
static func open(tree: SceneTree, on_give_up: Callable) -> Node:
	if tree.get_first_node_in_group("pause_menu") != null:
		return null
	var m: CanvasLayer = load("res://scripts/pause_menu.gd").new()
	m._on_give_up = on_give_up
	m._night = Net.running and on_give_up.is_valid() and on_give_up.get_object() is Node and (on_give_up.get_object() as Node).is_in_group("player")
	tree.root.add_child(m)
	return m

func _ready() -> void:
	add_to_group("pause_menu")
	layer = 80   # over the HUD (20), minigames (50) and the ending (60), under the notes window (100)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_born = Engine.get_process_frames()
	_mouse = Settings.mouse_mode
	_scale = Engine.time_scale
	_was_paused = get_tree().paused
	Settings.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if Net.running:   # co-op: the night goes on, only this player stands still
		_froze = Net.local() != null and not Net.local().frozen
		if _froze:
			Net.local().frozen = true
		Net.host_lost.connect(_host_lost)
	else:
		Engine.time_scale = 0.0
		get_tree().paused = true
	_build()

var _froze := false   # co-op, see _ready()

# The night is gone under the menu: away with it, the main menu has the mouse.
func _host_lost() -> void:
	_mouse = Input.MOUSE_MODE_VISIBLE
	_scale = 1.0
	_was_paused = false
	_froze = false
	_leaving = false
	queue_free()

# Co-op: something else still holds the player (a game, a scene).
func _held() -> bool:
	var jobs := get_tree().get_first_node_in_group("jobs")
	var party := get_tree().get_first_node_in_group("party")
	return (jobs != null and jobs.busy) or (party != null and party.stage != "" and not party.easy)

func _exit_tree() -> void:
	if _froze and Net.local() != null and not _held():
		Net.local().frozen = false
	if not _leaving or is_inside_tree() and get_tree().paused != _was_paused:
		_restore()

func _build() -> void:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Impact", "Arial Black"])
	f.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	f.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	var marker := FontVariation.new()
	marker.base_font = f
	marker.spacing_glyph = 1
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_root)
	_copy()
	if _backdrop == null:
		_backdrop = Shader.new()
		_backdrop.code = BACKDROP
	var back := ShaderMaterial.new()
	back.shader = _backdrop
	var view := Settings.picture(layer)   # a tall pane: the backdrop and the strip reach its edges
	_rect(view, Color.WHITE).material = back
	_vp = SubViewport.new()
	_vp.size = Vector2i(int(view.size.x), 240)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_root.add_child(_vp)
	_table = PauseSet.new(f)
	_vp.add_child(_table)
	var pic := TextureRect.new()
	pic.texture = _vp.get_texture()
	pic.position.x = view.position.x
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pre := CanvasItemMaterial.new()
	pre.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	pic.material = pre
	_root.add_child(pic)
	_rect(Rect2(view.position.x, STRIP_Y, view.size.x, view.end.y - STRIP_Y), Color(0.03, 0.015, 0.04, 0.82))
	_hint = _text(Rect2(60, STRIP_Y, 254, 16), 10, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Rect2(6, STRIP_Y, 60, 16), 10, HORIZONTAL_ALIGNMENT_LEFT).text = Settings.pad("ESC  back", "BACK")
	_line = _text(Rect2(0, 56, 320, 16), 10, HORIZONTAL_ALIGNMENT_CENTER)
	_line.add_theme_color_override("font_outline_color", Tape.INK)
	_line.add_theme_constant_override("outline_size", 4)
	_items = []
	for page in 2:
		var row: Array = []
		for i in 2:
			var names: Array = COOP_NAMES[int(Net.client())] if _night else NAMES
			var t := Tape.new(marker, names[page][i], Vector2(160, LABEL_Y), 14)
			_root.add_child(t)
			row.append(t)
		_items.append(row)
	_copy()
	_root.add_child(Fried.filter())
	_last = Time.get_ticks_usec()
	_page(false, 0)

# the screen as it is so far, for the shader above it
func _copy() -> void:
	var b := BackBufferCopy.new()
	b.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_root.add_child(b)

func _rect(r: Rect2, c: Color) -> ColorRect:
	var n := ColorRect.new()
	n.position = r.position
	n.size = r.size
	n.color = c
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(n)
	return n

func _text(r: Rect2, px: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.position = r.position
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.clip_text = true
	_root.add_child(l)
	l.size = r.size
	return l

func _page(confirm: bool, sel: int) -> void:
	_confirm = confirm
	_table.go(int(confirm))
	_line.text = LINES[randi() % LINES.size()] if confirm else ""
	if confirm and _night:
		var warn := not Net.client()   # the host takes everybody with them
		_line.text = "THIS ENDS THE NIGHT FOR ALL %d OF YOU!" % Net.count() if warn else "The others party on without you."
		_line.add_theme_color_override("font_color", Color(1.0, 0.3, 0.2) if warn else Color(1.0, 0.95, 0.85))
	_select(sel)
	_place()

func _select(i: int) -> void:
	_sel = i
	_table.select(i)
	_hint.text = HINTS[int(_confirm)][i]
	if _night and (i == 1 if not _confirm else i == 0):
		_hint.text = ("Leave. The night goes on." if Net.client() else "Ends the night for everybody.")
	for p in 2:
		for j in 2:
			var t: Control = _items[p][j]
			var on := p == int(_confirm) and j == i
			t.hot = on
			t.pop = 1.0 if on else 0.0

# the labels ride along under their things
func _place() -> void:
	for p in 2:
		for i in 2:
			var t: Control = _items[p][i]
			var x := roundf(_table.screen_x(p, i))
			t.visible = x > -80.0 and x < 400.0
			if x != t.centre.x:
				t.centre.x = x
				t.queue_redraw()

func _input(e: InputEvent) -> void:
	get_viewport().set_input_as_handled()
	if _leaving or Engine.get_process_frames() == _born:
		return
	if e is InputEventMouseMotion:
		var i := _at(e.position)
		if i >= 0 and i != _sel:
			_select(i)
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		var i := _at(e.position)
		if i >= 0:
			_select(i)
			_choose(0)
	elif e is InputEventKey and e.pressed and not e.echo:
		var k: int = e.keycode
		if k in [KEY_UP, KEY_LEFT] or k == Settings.code("forward") or k == Settings.code("left"):
			_select(0)
		elif k in [KEY_DOWN, KEY_RIGHT] or k == Settings.code("back") or k == Settings.code("right"):
			_select(1)
		elif k == KEY_ENTER or k == KEY_KP_ENTER or k == Settings.code("jump"):
			_choose(k)
		elif k == KEY_ESCAPE:
			if _confirm:
				_page(false, 0)
			else:
				_leave(false, KEY_ESCAPE)

# the thing or its label under the mouse
func _at(p: Vector2) -> int:
	if _table.sliding():   # a moving target: no accidental "Yes"
		return -1
	for i in 2:
		var t: Control = _items[int(_confirm)][i]
		if _table.screen_rect(int(_confirm), i).grow(4).has_point(p) or t.rect().grow(3).has_point(p):
			return i
	return -1

func _choose(key: int) -> void:
	if not _confirm:
		if _sel == 0:
			_leave(false, key)
		else:
			_page(true, 1)   # "No" first: a double press does not quit
	elif _sel == 0:
		_leave(true, key)
	else:
		_page(false, 0)

func _leave(give: bool, key: int) -> void:
	_leaving = true
	_give = give
	_key = key
	_root.visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _process(_dt: float) -> void:
	if Net.running and not _leaving and Net.local() != null and not Net.local().frozen:   # something let go of them meanwhile
		Net.local().frozen = true
		_froze = true
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last) / 1e6, 0.1)
	_last = now
	if not _leaving:
		_table.step(dt)
		_place()
		for t: Control in _items[int(_confirm)]:
			if t.pop > 0.0:
				t.pop = maxf(0.0, t.pop - dt * 5.0)
				t.queue_redraw()
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) \
			or (_key != 0 and Input.is_key_pressed(_key)):
		return
	for a: String in HELD_KEYS:
		if Settings.down(a):
			return
	remove_from_group("pause_menu")
	_restore()
	queue_free()
	if _give and _on_give_up.is_valid():
		_on_give_up.call()

func _restore() -> void:
	Engine.time_scale = _scale
	Settings.mouse_mode = _mouse
	get_tree().paused = _was_paused
