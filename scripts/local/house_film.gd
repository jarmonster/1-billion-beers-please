# "The house is being built...": covers the shell's window until player 1's copy shows the group chat. Three films take turns (Settings.splash
# "house" remembers the last): a = the real house, c = tape and marker, d = bouncy castle. Each has a build, a loop that waits as long as it must,
# and a finish; with the game ready the build runs faster. Prerendered (data/local/house_*.film: u32 length, JSON, WebP pictures; a frame
# holds only what changed since the one before, a key frame everything), so it costs next to nothing while the copies load.
extends Control

const Look = preload("res://scripts/local/shell_look.gd")
const Tape = preload("res://scripts/menu/tape.gd")
const PATH := "res://data/local/house_%s.film"
const FILMS := ["a", "c", "d"]
const JOKES := {"a": "The first guest is three hours early.", "c": "Please do not lean on it.", "d": "Johannes is the boss."}
const HURRY := 2.4       # build speed once the game is ready
const JOKE_AT := 1.6     # s
const FLASH := 0.3       # s the light at the end takes to go
const LIGHT := Color(1.0, 0.86, 0.6)

var ready_now := false   # the game behind it can be seen
var _id := ""
var _head := {}
var _at: Array[int] = []   # where each frame begins in _data
var _data: PackedByteArray
var _img: Image
var _tex: ImageTexture
var _part := 0           # 0 build, 1 loop, 2 finish, 3 light
var _t := 0.0            # s in this part
var _all := 0.0
var _shown := -1
var _worst := 0.0        # longest step, for tests
var _font: Font
var _title: Tape

static func next() -> String:
	var n := (int(Settings.splash.get("house", -1)) + 1) % FILMS.size()
	Settings.splash["house"] = n
	Settings.save()
	return FILMS[n]

func _init(font: Font, id := "") -> void:
	_font = font
	_id = id if id in FILMS else next()
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_anchors_preset(PRESET_FULL_RECT)

func _ready() -> void:
	var f := FileAccess.open(PATH % _id, FileAccess.READ)
	if f == null:
		queue_free()
		return
	_head = JSON.parse_string(f.get_buffer(f.get_32()).get_string_from_utf8())
	_data = f.get_buffer(f.get_length() - f.get_position())
	var at := 0
	for r: Array in _head.frames:
		_at.append(at)
		at += int(r[0])
	_img = Image.create_empty(int(_head.w), int(_head.h), false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	if _id != "c":   # there it is part of the picture
		_title = Look.tape(self, _font, 13, Vector2.ZERO, "The house is being built...")
	_show(0)

func _process(dt: float) -> void:
	_worst = maxf(_worst, dt)
	dt = minf(dt, 0.25)
	_all += dt
	var n: Array = _head.n
	var fps: Array = _head.fps
	match _part:
		0:
			_t += dt * (HURRY if ready_now else 1.0)
			if _t * float(fps[0]) >= float(n[0]):
				_go(2 if ready_now else 1)
		1:
			var beat := floori(_t / float(_head.beat))
			_t += dt
			if ready_now and floori(_t / float(_head.beat)) > beat:
				_go(2)
		2:
			_t += dt
			if _t * float(fps[2]) >= float(n[2]):
				_go(3)
		3:
			_t += dt
			if _t >= FLASH:
				if OS.is_debug_build():
					print("film %s: %.1f s, longest step %d ms" % [_id, _all, _worst * 1000.0])
				queue_free()
				return
	if _part < 3:
		var k := int(_t * float(fps[_part]))
		var first := 0
		for p in _part:
			first += int(n[p])
		_show(first + (k % int(n[1]) if _part == 1 else mini(k, int(n[_part]) - 1)))
	queue_redraw()

func _go(part: int) -> void:
	_part = part
	_t = 0.0

# Brings the picture to frame `to`: from the last key frame, or from the one shown if that is nearer.
func _show(to: int) -> void:
	if to == _shown:
		return
	var from := to
	while int(_head.frames[from][3]) == 0 and from != _shown + 1:
		from -= 1
	for i in range(from, to + 1):
		var r: Array = _head.frames[i]
		var p := Image.new()
		if p.load_webp_from_buffer(_data.slice(_at[i], _at[i] + int(r[0]))) != OK:
			continue
		if p.get_format() != Image.FORMAT_RGBA8:
			p.convert(Image.FORMAT_RGBA8)
		_img.blend_rect(p, Rect2i(Vector2i.ZERO, p.get_size()), Vector2i(int(r[1]), int(r[2])))
	_shown = to
	_tex.update(_img)

func _draw() -> void:
	var all := Rect2(Vector2.ZERO, size)
	if _part == 3:
		if _title != null:
			_title.visible = false
		draw_rect(all, Color(LIGHT, 1.0 - _t / FLASH))
		return
	var k := maxf(size.x / float(_head.w), size.y / float(_head.h))   # fills the window, cut where the shape differs
	var s := Vector2(float(_head.w), float(_head.h)) * k
	draw_texture_rect(_tex, Rect2((size - s) * 0.5, s), false)
	var a := 1.0 if _part < 2 else maxf(0.0, 1.0 - _t / 0.4)
	if _title != null:
		var u := size.y / 240.0
		_title.scale = Vector2(u, u)
		_title.modulate.a = a
		Look.move(_title, Vector2(_title.rect().size.x * 0.5 + 7.0, 16.0))
	if _all > JOKE_AT and a > 0.0:
		var px := int(size.y * 0.03)
		var x := size.x * 0.5 if _title == null else size.y / 240.0 * (_title.rect().size.x * 0.5 + 7.0)
		Look.say(self, _font, Vector2(x, size.y * (0.957 if _title == null else 0.145)), JOKES[_id], px, Color(1.0, 0.95, 0.85, a))
