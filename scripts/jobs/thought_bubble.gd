# The order of a guest in the bar line as a PS1 thought cloud: faceted low-poly puffs (really 3D, in a small viewport)
# centred over the head, two dots from the crown, the drink bright and ink-rimmed inside. It only breathes.
# Impatience: white, grey, storm grey-blue; it starts to rain on the guest, then it thunders (bolt, flash, rumble,
# a little trembling). Served: the rain stops and it bursts into white puffs.
# STYLE picks another design from clouds/ (docs/designs/storm_clouds.html); this file then only does the timing and the place.
extends Node3D

const Catalog = preload("res://scripts/props/catalog.gd")
const Sfx = preload("res://scripts/sfx.gd")
const Templates = preload("res://scripts/character/templates.gd")
const Extras = preload("res://scripts/crowd/extras.gd")

const HAT := 0.04
const HEAD_GAP := 0.05        # tail tip above the top of the head (m)
const HEAD_Y := 1.95          # the same over a full-size head with a hat (warm_up.gd places by it)
const SHOWN := 3              # places in line with a sign (further back only the impatient)
const FACE_H := 0.32          # faces nobody may cover: top of head down, and half width (m)
const FACE_W := 0.13
const WALL_MASK := 1
const LAYER := 4              # under the fried filter (5) and the HUD (20)
const HUD_W := 76.0           # ticket left, HUD_H high, at 320x240
const HUD_R := 116.0          # meters right
const HUD_H := 47.0
const TOP_MID := 17.0

const CLOUDS := {"today": "", "cumulus": "res://scripts/jobs/clouds/cumulus.gd"}
static var STYLE := "cumulus"   # the user's pick (2026-12-24; the others: docs/designs/storm_clouds_unused), one of CLOUDS; read when a shift's pictures (studio) and a sign (setup) are made

const BODY_W := 0.27          # the players behind the bar: half width and how far down signs keep off them (m)
const BODY_H := 0.85
const BODY_K := 6.0

static var _heads := PackedVector3Array()   # heads of everybody near the camera, gathered for all signs together
static var _heads_at := -1000

var follow: Node3D
var want := "beer"
var rank := 0
var urgency := 0.0
var rect := Rect2()           # where the sign was put, screen px (empty while not shown)
var _layer := CanvasLayer.new()
var _pen := Node2D.new()
var _t := 0.0
var _popping := -1.0
var _ray_t := 0.0
var _seen := true
var _top := 1.9               # top of the head above the feet
var _slot := 0                # the place picked last (kept unless another is clearly better)
var _boxes: Array[Rect2] = []
var _weights := PackedFloat32Array()
var _style: RefCounted = null  # the design (clouds/style.gd), null = today's
var crown := Vector2.ZERO     # top of the head on screen
var corner := Vector2.ZERO    # upper left corner of a design's picture, whole px
var _foot := Vector2.ZERO     # ... where it is gliding to
var _place_t := 0.0           # s until a place is looked for again
var _shift := Vector2.INF     # from the head to the sign's foot; it glides to a new place

const CLOUD := Vector2(56, 38)     # px at 320x240
const DOTS := 12.0                 # room under the cloud for the thought dots
const DRINK := 34.0
const SMALL := 0.5
const POP_T := 0.4
const PLACE_EVERY := 0.1
const INK := Color(0.07, 0.06, 0.16)
const GREY := Color(0.76, 0.78, 0.83)
const STORM := Color(0.2, 0.23, 0.34)
const RAIN_AT := 0.35             # urgency
const THUNDER_AT := 0.6
const DROPS := 30
const DROP_X := [-21.0, 17.0, -15.0, 23.0, -24.0, 10.0, -6.0, 20.0, -18.0, 4.0, -23.0, 25.0, -11.0, 14.0, -2.0,
	-19.0, 21.0, -13.0, 7.0, -25.0, 24.0, -8.0, 16.0, -17.0, 12.0, -22.0, 1.0, 19.0, -4.0, 22.0]   # px from the cloud's middle
const RAIN := Color(0.78, 0.92, 1.0)
const RAIN_EDGE := Color(0.08, 0.14, 0.32, 0.55)   # beside each streak, so that it shows on light things, too
const SHOULDER := 0.42            # m under the top of the head: where the rain ends
const BOLT_T := 0.24
# x, y (up), radius in px: mirrored, so the cloud is exactly centred
const PUFFS := [[0.0, 0.0, 14.0], [13.0, -1.0, 11.0], [-13.0, -1.0, 11.0], [7.0, 7.0, 10.0], [-7.0, 7.0, 10.0],
	[8.0, -7.0, 10.0], [-8.0, -7.0, 10.0], [19.5, -2.5, 7.0], [-19.5, -2.5, 7.0]]
const FACETS := """
shader_type spatial;
render_mode unshaded;
uniform vec3 lit : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.6);
void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (n.z < 0.0) n = -n;
	float l = dot(n, normalize(vec3(-0.35, 0.75, 0.55)));
	ALBEDO = mix(shade, lit, clamp(floor(l * 5.0) / 4.0 + 0.1, 0.0, 1.0));
}
"""
# a rim of `ink` round whatever is opaque, and outside it a second one of `halo`
const RIM := """
shader_type canvas_item;
uniform vec4 ink : source_color;
uniform vec4 halo : source_color = vec4(0.0);
uniform float texels = 1.0;
varying vec4 tint;
void vertex() { tint = COLOR; }
#define AT(o) (texture(TEXTURE, UV + (o)).a > 0.5)
#define NEAR(d) (AT(vec2((d).x, 0.0)) || AT(vec2(-(d).x, 0.0)) || AT(vec2(0.0, (d).y)) || AT(vec2(0.0, -(d).y)))
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (c.a > 0.2) COLOR = vec4(c.rgb, 1.0) * tint;
	else if (NEAR(TEXTURE_PIXEL_SIZE * texels)) COLOR = ink * tint;
	else if (halo.a > 0.0 && NEAR(TEXTURE_PIXEL_SIZE * texels * 2.0)) COLOR = halo * tint;
	else discard;
}
"""

static var _facets: Shader
static var _rim: Shader
static var _tex := {}

var _views := {}
var _cloud := Node2D.new()
var _drink := Node2D.new()
var _bolt := Node2D.new()
var _rain := Node2D.new()
var _fall := 0.0                  # px the rain has fallen
var _bolt_in := 0.15              # s to the next bolt
var _bolt_t := BOLT_T             # s since the last one
var _bolt_side := 1.0
var _bolts := 0
var _ground := 0.0                # screen y of the shoulders
var _head_hw := 16.0              # half a head, screen px
var _born := 0.0
var _shown_rank := -1

# Old design: "beer" / "long": the drinks. "cloud": the puffs, one picture for every sign.
static func studio(host: Node) -> Dictionary:
	_shaders()
	_bake()
	var out := {}
	if CLOUDS[STYLE] != "":
		var design: RefCounted = load(CLOUDS[STYLE]).new()
		if "dress" in design:
			design.dress = func(drink: Node3D, meshes: Array[Node], beer: bool) -> void:
				if beer:
					_dress_bottle(drink, meshes)
				else:
					_dress_glass(meshes)
		out = design.studio(host, _stage)
	if CLOUDS[STYLE] != "":   # a design paints its drinks itself: the views below would be rendered and never read
		return out
	var cloud := _stage(host, "cloud", Vector2i(CLOUD) + Vector2i(4, 4), CLOUD.y + 4.0)
	var puffs: Array[MeshInstance3D] = []
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 11
	ball.rings = 6
	var white := _facet(Color(1.0, 1.0, 1.0), Color(0.56, 0.62, 0.86))
	for i in PUFFS.size():
		var p: Array = PUFFS[i]
		var m := MeshInstance3D.new()
		m.mesh = ball
		m.material_override = white
		m.position = Vector3(p[0], p[1], -absf(p[0]) * 0.3 - absf(p[1]) * 0.2)
		m.rotation.y = 0.3 * signf(p[0])
		m.scale = Vector3.ONE * (p[2] as float)
		cloud.add_child(m)
		puffs.append(m)
	cloud.set_meta("puffs", puffs)
	var dummy := Node3D.new()   # warm_up.gd builds the live bubble script on these views: it wants a "drink"
	cloud.add_child(dummy)
	cloud.set_meta("drink", dummy)
	out["cloud"] = cloud
	for kind: String in ["beer", "long"]:
		var vp := _stage(host, kind, Vector2i(int(DRINK), int(DRINK)), 0.262 if kind == "beer" else 0.238)
		var drink: Node3D = Catalog.make("beer_bottle" if kind == "beer" else "long_drink")
		var meshes := drink.find_children("*", "MeshInstance3D", true, false)
		if kind == "beer":
			_dress_bottle(drink, meshes)
		else:
			_dress_glass(meshes)
		drink.position.y = -0.123 if kind == "beer" else -0.108
		var turn := Node3D.new()
		turn.add_child(drink)
		turn.scale = Vector3(1.6, 1.0, 1.6) if kind == "beer" else Vector3(1.8, 1.0, 1.8)
		turn.rotation.z = -0.2 if kind == "beer" else 0.0
		vp.add_child(turn)
		vp.set_meta("drink", turn)
		out[kind] = vp
	return out

static func _stage(host: Node, kind: String, size: Vector2i, cam_size: float) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = "Bubble_" + kind
	vp.size = size
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = cam_size
	cam.position.z = 100.0 if kind.begins_with("cloud") else 1.0
	vp.add_child(cam)
	host.add_child(vp)
	return vp

static func _shaders() -> void:
	if _facets == null:
		_facets = Shader.new()
		_facets.code = FACETS
		_rim = Shader.new()
		_rim.code = RIM

static func _facet(lit: Color, shade: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _facets
	m.set_shader_parameter("lit", lit)
	m.set_shader_parameter("shade", shade)
	return m

# Bright amber glass, a cream label with a red band, a gold cap.
static func _dress_bottle(drink: Node3D, meshes: Array[Node]) -> void:
	for i in meshes.size():
		(meshes[i] as MeshInstance3D).material_override = _facet(Color(1.0, 0.66, 0.05), Color(0.62, 0.25, 0.0)) if i < 2 \
				else _facet(Color(1.0, 0.95, 0.5), Color(0.8, 0.6, 0.1))
	for band: Array in [[0.04, 0.065, 0.0362, Color(1.0, 0.97, 0.85)], [0.062, 0.022, 0.0368, Color(0.92, 0.1, 0.08)]]:
		var c := CylinderMesh.new()
		c.top_radius = band[2]
		c.bottom_radius = band[2]
		c.height = band[1]
		c.radial_segments = 6
		c.rings = 1
		var m := MeshInstance3D.new()
		m.mesh = c
		m.position.y = band[0] + (band[1] as float) * 0.5
		m.material_override = _facet(band[3], (band[3] as Color).darkened(0.25))
		drink.add_child(m)

# A blue-rimmed glass, dark cola up to two thirds, pale ice on top, a thick red straw leaning out.
static func _dress_glass(meshes: Array[Node]) -> void:
	if meshes.size() < 3:
		return
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_color = Color(0.55, 0.82, 1.0)
	glass.cull_mode = BaseMaterial3D.CULL_FRONT   # only its far side: the cola stays dark, the rim and top show as glass
	(meshes[0] as MeshInstance3D).material_override = glass
	(meshes[1] as MeshInstance3D).material_override = _facet(Color(0.56, 0.2, 0.03), Color(0.24, 0.06, 0.0))
	var straw := meshes[2] as MeshInstance3D
	straw.material_override = _facet(Color(1.0, 0.16, 0.2), Color(0.65, 0.02, 0.08))
	straw.rotation.z = -0.3
	straw.position += Vector3(0.008, 0.01, 0.03)
	straw.scale = Vector3(1.7, 1.0, 1.7)
	for i in range(3, meshes.size()):
		var ice := meshes[i] as MeshInstance3D
		ice.material_override = _facet(Color(0.95, 1.0, 1.0), Color(0.55, 0.75, 0.9))
		ice.position += Vector3(0, 0.012, 0.028)

func setup(kind: String, views: Dictionary, target: Node3D) -> void:
	_shaders()
	_bake()
	want = kind
	follow = target
	_views = views
	_layer.layer = LAYER
	if CLOUDS[STYLE] != "":
		_style = load(CLOUDS[STYLE]).new()
		_pen.draw.connect(func() -> void: _style.paint(self, _pen))
	else:
		_pen.draw.connect(_paint_dots)
	_layer.add_child(_pen)
	for n: Node2D in [_rain, _cloud, _drink, _bolt]:
		n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_layer.add_child(n)
	for n: Node2D in [_cloud, _drink]:
		var m := ShaderMaterial.new()
		m.shader = _rim
		m.set_shader_parameter("ink", INK)
		n.material = m
	if _style != null:
		_rain.draw.connect(func() -> void: _style.paint_rain(self, _rain))
		_style.build(self)
	else:
		_cloud.draw.connect(_paint_cloud)
		_drink.draw.connect(_paint_drink)
		_bolt.draw.connect(_paint_bolt)
		_rain.draw.connect(_paint_rain)
	_pen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_layer.visible = false
	add_child(_layer)
	add_to_group("thought_bubbles")
	_top = _head_top(target.global_position)
	position = target.position + Vector3(0, _top + HEAD_GAP, 0)

func set_rank(k: int) -> void:
	rank = k

func pop() -> void:
	if _popping < 0.0:
		_popping = 0.0

func _process(dt: float) -> void:
	_t += dt
	if _popping >= 0.0:
		_popping += dt
		if _popping >= (_style.pop_t if _style != null else POP_T):
			queue_free()
			return
	elif not is_instance_valid(follow):
		queue_free()
		return
	else:
		global_position = follow.global_position + Vector3(0, _top + HEAD_GAP, 0)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_gather_heads(cam)
	var shown := _head_on_screen(cam, dt)
	if shown and _popping < 0.0:   # while popping it stays where it was
		crown = _un(cam, global_position)
		var k := 1.0 if rank == 0 else SMALL
		var size: Vector2 = _style.box(self) if _style != null else (CLOUD + Vector2(0, DOTS)) * k
		# looking for a place is dear (ten signs, each against every head) and the sign glides there anyway: not in every frame
		_place_t -= dt
		if _style == null or _shift == Vector2.INF or _place_t <= 0.0:
			_place_t = PLACE_EVERY * (0.75 + 0.5 * float(get_instance_id() % 7) / 6.0)   # not all in the same frame
			shown = _place(cam, crown, size, 0.0)
			_foot = rect.position + Vector2(size.x * 0.5, size.y) - crown
		else:
			rect = Rect2((crown + _foot - Vector2(size.x * 0.5, size.y)).round(), size)
		if shown and _style != null:
			_shift = _foot if _shift == Vector2.INF else _shift.lerp(_foot, 1.0 - exp(-9.0 * dt))
			corner = (crown + _shift - Vector2(size.x * 0.5, size.y)).round()
		elif not shown:
			_shift = Vector2.INF
		_pen.set_meta("head", crown)
	_layer.visible = shown and _pen.has_meta("head")
	if not _layer.visible:
		if _popping < 0.0:
			rect = Rect2()
		return
	if _shown_rank != rank:
		_shown_rank = rank
		_born = _t
	if rank == 0 and _style == null:   # slow breathing of the puffs, mirrored pairs together
		var puffs: Array[MeshInstance3D] = (_views["cloud"] as SubViewport).get_meta("puffs")
		for i in puffs.size():
			puffs[i].scale = Vector3.ONE * (PUFFS[i][2] as float) * (1.0 + 0.045 * sin(_t * 2.0 + ((i + 1) / 2) * 1.6))
	var head_top := global_position - Vector3(0, HEAD_GAP, 0)
	var top_px := _un(cam, head_top)
	_head_hw = top_px.distance_to(_un(cam, head_top + cam.global_basis.x * FACE_W))
	_ground = _un(cam, head_top + Vector3.DOWN * SHOULDER).y
	_weather(dt)
	var order := 80 - 8 * rank
	_rain.z_index = 1                 # under every sign
	_pen.z_index = order
	_cloud.z_index = order + 1
	_drink.z_index = order + 2
	_bolt.z_index = order + 3
	if _style == null:
		_colour()
	for n: Node2D in [_pen, _rain] if _style != null else [_pen, _rain, _cloud, _drink, _bolt]:
		n.queue_redraw()

# The rain's way down, and the bolts of the first in line: at odd moments, more often towards the end.
func _weather(dt: float) -> void:
	var wet := clampf((urgency - RAIN_AT) / (1.0 - RAIN_AT), 0.0, 1.0)
	_fall += dt * lerpf(55.0, 120.0, wet)
	_bolt_t += dt
	if rank > 0 or _popping >= 0.0 or urgency < THUNDER_AT:
		_bolt_in = 0.15
		return
	_bolt_in -= dt
	if _bolt_in <= 0.0:
		var late := clampf((urgency - THUNDER_AT) / (1.0 - THUNDER_AT), 0.0, 1.0)
		_bolt_in = lerpf(2.5, 0.9, late) * randf_range(0.75, 1.25)
		_bolt_t = 0.0
		_bolt_side = 1.0 if randf() < 0.5 else -1.0
		_bolts += 1
		Sfx.thunder(self)

func flash() -> bool:
	return _flash()

# The bolt is on: two flickers.
func _flash() -> bool:
	return rank == 0 and _popping < 0.0 and _bolt_t < BOLT_T and (_bolt_t < 0.1 or _bolt_t > 0.15)

func _colour() -> void:
	var c := Color.WHITE.lerp(GREY, smoothstep(0.1, 0.35, urgency)).lerp(STORM, smoothstep(0.35, 0.72, urgency))
	if _flash():
		c = Color(1.2, 1.18, 1.02)
	if _popping >= 0.0:
		c = Color.WHITE
	_cloud.self_modulate = c
	var dark := smoothstep(0.2, 0.5, urgency)
	(_drink.material as ShaderMaterial).set_shader_parameter("halo", Color(1.0, 1.0, 0.92, dark))

# The cloud's middle and how big it is right now (pop in with one overshoot, the burst when served).
func _centre() -> Vector2:
	var k := 1.0 if rank == 0 else SMALL
	var c := (rect.position + Vector2(CLOUD.x * 0.5, CLOUD.y * 0.5) * k).round()
	if rank == 0 and urgency > 0.82 and _popping < 0.0:   # the last stretch: it trembles
		c.x += 1.0 if int(_t * 18.0) % 2 == 0 else -1.0
	return c

func _grow() -> float:
	var age := _t - _born - 0.08   # the dots come first
	if age >= 0.24:
		return 1.0
	var k := maxf(age, 0.0) / 0.24 - 1.0
	return maxf(1.0 + k * k * (2.7 * k + 1.7), 0.05)

func _paint_dots() -> void:
	if _popping >= 0.0:
		return
	var head: Vector2 = _pen.get_meta("head")
	var k := 1.0 if rank == 0 else SMALL
	var to := _centre() + Vector2(0, CLOUD.y * 0.5 * k)
	var from := head
	# beside the face: the dots run from the crown to the cloud's near flank
	if to.y > head.y + 2.0:
		to = _centre() + Vector2(CLOUD.x * 0.45 * k * signf(head.x - _centre().x), 0)
	var age := _t - _born
	for i in 2:
		if age < 0.04 * i:
			continue
		var tex: Texture2D = _tex["dot%d" % (i if rank == 0 else 1)]
		var at := from.lerp(to, 0.14 if i == 0 else 0.68) if rank == 0 else from.lerp(to, 0.2 + 0.55 * i)
		if i == 0:
			tex = _tex["dot1"]
		elif rank == 0:
			tex = _tex["dot0"]
		_pen.draw_texture(tex, (at - tex.get_size() * 0.5).round(), _cloud.self_modulate)

func _paint_cloud() -> void:
	var tex := (_views["cloud"] as SubViewport).get_texture()
	var k := 1.0 if rank == 0 else SMALL
	var size := tex.get_size() * k
	var c := _centre()
	(_cloud.material as ShaderMaterial).set_shader_parameter("texels", 1.0 / k)
	if _popping < 0.0:
		var s := _grow()
		_cloud.draw_texture_rect(tex, Rect2((c - size * s * 0.5).round(), (size * s).round()), false)
		return
	var p := _popping / POP_T    # bursts into eight little clouds
	var fly := 1.0 - (1.0 - p) * (1.0 - p)
	for i in 8:
		var dir := Vector2.from_angle(TAU * i / 8.0 + 0.4)
		var small := size * (0.36 if i % 2 == 0 else 0.26) * (1.0 - p * p)
		var at := c + dir * Vector2(size.x * 0.75, size.y * 0.8) * (0.25 + 0.75 * fly)
		_cloud.draw_texture_rect(tex, Rect2(at - small * 0.5, small), false)

func _paint_drink() -> void:
	var tex := (_views[want] as SubViewport).get_texture()
	var k := 1.0 if rank == 0 else 0.6
	var s := _grow()
	var c := _centre()
	var alpha := 1.0
	if _popping >= 0.0:   # jumps out of the cloud and fades
		var p := _popping / POP_T
		s = 1.0 + 0.5 * sin(p * PI * 0.5)
		c.y -= 14.0 * sin(p * PI * 0.5) * k
		alpha = 1.0 - smoothstep(0.55, 1.0, p)
	(_drink.material as ShaderMaterial).set_shader_parameter("texels", 1.0 / k)
	var size := tex.get_size() * k * s
	_drink.draw_texture_rect(tex, Rect2((c - size * 0.5).round(), size.round()), false, Color(1, 1, 1, alpha))

# A few thin streaks from the underside. Each ends on the first head under it (never over a face), else at shoulder
# height, with a splash. Drops come from `_fall` alone.
func _paint_rain() -> void:
	if _popping >= 0.0 or urgency < RAIN_AT:
		return
	var wet := clampf((urgency - RAIN_AT) / (1.0 - RAIN_AT), 0.0, 1.0)
	var k := 1.0 if rank == 0 else SMALL
	var c := _centre()
	var streak := lerpf(6.0, 10.0, wet) if rank == 0 else 3.0
	for i in (10 + int(wet * 20.0) if rank == 0 else 4):
		var dx: float = DROP_X[i % DROPS]
		var x := roundf(c.x + dx * k)
		var from := under_hud(x, c.y + (CLOUD.y * 0.5 - 4.0 - absf(dx) * 0.25) * k)
		var to := rain_end(x, from, i)
		var room := to - from
		if room < streak + 2.0:
			continue
		var p := fposmod(_fall / maxf(room, 24.0) + i * 0.618, 1.0)
		var y := roundf(from + p * (room - streak))
		if rank == 0:
			_rain.draw_rect(Rect2(x + 1.0, y, 1, roundf(streak)), RAIN_EDGE)
		_rain.draw_rect(Rect2(x, y, 1, roundf(streak)), RAIN)
		if p > 0.84:
			var up := 1.0 if p < 0.92 else 2.0
			_rain.draw_rect(Rect2(x - 1.0 - up, to - up - 1.0, 1, 1), RAIN)
			_rain.draw_rect(Rect2(x + 1.0 + up, to - up - 1.0, 1, 1), RAIN)

# Is this point on somebody's face? The thought dots of the ones behind leave it out.
func on_face(p: Vector2) -> bool:
	for i in _boxes.size():
		if _weights[i] <= 10.0 and _weights[i] != BODY_K and _boxes[i].has_point(p):
			return true
	return false

# unproject_position() in the sign's own pixels (a tall pane draws with a wider camera, local/tall.gd).
func _un(cam: Camera3D, at: Vector3) -> Vector2:
	var p := cam.unproject_position(at)
	return Settings.on_frame(p, LAYER) if get_viewport() == get_tree().root else p

# Size of the HUD in this picture: 1 on the screen itself (also in a wide pane), more in a larger picture of its own.
func _hud_k(view: Rect2) -> float:
	return 1.0 if get_viewport() == get_tree().root else view.size.x / 320.0

# What the sign may use: the screen, in a tall pane more than the 320x240 frame.
func _view() -> Rect2:
	if get_viewport() == get_tree().root and Settings.tall != null and Settings.tall.high != 240:
		return Settings.picture(LAYER)
	return Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)

# Rain at column `x` starts below the HUD ...
func under_hud(x: float, y: float) -> float:
	var screen := _view()
	var w := _hud_k(screen)
	return maxf(y, screen.position.y + HUD_H * w) if x < HUD_W * w or x > screen.size.x - HUD_R * w else y

# ... and ends on the first head under it, else at shoulder height.
func rain_end(x: float, from: float, i: int) -> float:
	var to := _ground + float(absi(i) % 3)
	for b in _boxes.size():
		var face := _boxes[b]
		if _weights[b] <= 10.0 and _weights[b] != BODY_K and x >= face.position.x and x < face.end.x and face.end.y > from:
			# the crown is round: lower towards the sides
			var side := (x - face.get_center().x) / (face.size.x * 0.5)
			to = minf(to, face.position.y + side * side * face.size.y * 0.2 + 1.0)
	return to

func _paint_bolt() -> void:
	var k := 1.0 if rank == 0 else SMALL
	var c := _centre()
	var tex: Texture2D = _tex["bolt"]
	if _t < 0.1:   # once, unseen: whatever draws a bolt is ready before the first one (warm_up.gd)
		_bolt.draw_texture(tex, c, Color(1, 1, 1, 0.01))
	if _flash():
		# from the underside, past the side of the head
		var at := c + Vector2(_bolt_side * clampf(_head_hw + 4.0, 16.0, 24.0) - tex.get_width() * 0.5, CLOUD.y * 0.5 - 11.0)
		_bolt.draw_set_transform(at.round() + Vector2(tex.get_width() if _bolts % 2 == 0 else 0, 0), 0.0,
				Vector2(-1 if _bolts % 2 == 0 else 1, 1))
		_bolt.draw_texture(tex, Vector2.ZERO)
		_bolt.draw_set_transform(Vector2.ZERO)
	if _popping >= 0.0 and _popping < 0.25:   # served: a few sparks
		for i in 6:
			var dir := Vector2.from_angle(TAU * i / 6.0 + 0.9)
			var at := c + dir * (16.0 + 90.0 * _popping) * k
			_bolt.draw_rect(Rect2(at.round() - Vector2(1, 2), Vector2(2, 4)), Color(1.0, 0.9, 0.3))
			_bolt.draw_rect(Rect2(at.round() - Vector2(2, 1), Vector2(4, 2)), Color(1.0, 0.9, 0.3))

# ---------- pixels, made once ----------

static func _bake() -> void:
	if not _tex.is_empty():
		return
	for i in 2:
		var d := 9 if i == 0 else 7
		var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
		var mid := (d - 1) * 0.5
		for y in d:
			for x in d:
				if Vector2(x - mid, y - mid).length() <= mid - 0.6:
					img.set_pixel(x, y, Color.WHITE if (x - mid) * 0.4 + (y - mid) < mid * 0.35 else Color(0.6, 0.66, 0.88))
		_outline(img, INK)
		_tex["dot%d" % i] = ImageTexture.create_from_image(img)
	var rows := ["......wwww.", ".....wwwy..", "....wwwy...", "...wwwy....", "..wwwy.....", ".wwwwwwwy..",
		"....yywwy..", ".....wwy...", "....wwy....", "...wwy.....", "...wy......", "..wy.......", "..y........",
		".y........."]
	var bolt := Image.create(13, 22, false, Image.FORMAT_RGBA8)
	for y in 20:   # drawn 14 rows high, blown up to 20
		var row: String = rows[y * rows.size() / 20]
		for x in row.length():
			if row[x] != ".":
				bolt.set_pixel(x + 1, y + 1, Color(1.0, 1.0, 0.86) if row[x] == "w" else Color(1.0, 0.86, 0.1))
	_outline(bolt, INK)
	_tex["bolt"] = ImageTexture.create_from_image(bolt)

# ---------- where it goes ----------

func _head_top(at: Vector3) -> float:
	var best := 0.3
	var s := 1.0
	for c: Node in get_tree().get_nodes_in_group("characters"):
		var n := c as Node3D
		var d := n.global_position.distance_to(at)
		if d < best and n.is_visible_in_tree() and n.get("model") != null:
			best = d
			s = (n.get("model") as Node3D).scale.y
	var crowd := get_tree().get_first_node_in_group("crowd")
	var field: Variant = crowd.get("field") if crowd != null else null
	if field != null and field.extras != null:
		for i: int in field.pos.size():
			var d: float = (field.pos[i] as Vector3).distance_to(at)
			if d < best:
				best = d
				s = _look_scale(field.extras, i % Extras.LOOKS) * (field.extras._size[i] as Vector3).y
	return (Templates.CROWN + HAT) * s

static func _look_scale(extras: Node, look: int) -> float:
	if not extras.has_meta("look_scale_%d" % look):
		var mat := (extras.get_node("Look%d" % look) as MultiMeshInstance3D).material_override as ShaderMaterial
		var img := (mat.get_shader_parameter("anim") as Texture2D).get_image()
		var y := Vector3.ZERO
		for k in 3:
			y[k] = img.get_pixel(k, Extras.WALK_F).g
		extras.set_meta("look_scale_%d" % look, y.length())
	return extras.get_meta("look_scale_%d" % look)

func _gather_heads(cam: Camera3D) -> void:
	var now := Time.get_ticks_msec()
	if now - _heads_at < 250:
		return
	_heads_at = now
	_heads.clear()
	var eye := cam.global_position
	for c: Node in get_tree().get_nodes_in_group("characters"):
		var n := c as Node3D
		if n.is_visible_in_tree() and n.get("model") != null and n.global_position.distance_to(eye) < 6.0:
			_heads.append(n.global_position + Vector3.UP * Templates.CROWN * (n.get("model") as Node3D).scale.y)
	var crowd := get_tree().get_first_node_in_group("crowd")
	var field: Variant = crowd.get("field") if crowd != null else null
	if field != null and field.extras != null:
		for i: int in field.pos.size():
			var at: Vector3 = field.pos[i]
			if at.distance_to(eye) < 6.0:
				_heads.append(at + Vector3.UP * Templates.CROWN * _look_scale(field.extras, i % Extras.LOOKS)
						* (field.extras._size[i] as Vector3).y)

func _face(cam: Camera3D, top: Vector3, weight: float) -> void:
	if cam.is_position_behind(top) or cam.global_position.distance_to(top) < 0.7:
		return
	var p := _un(cam, top)
	var hw := p.distance_to(_un(cam, top + cam.global_basis.x * FACE_W))
	var chin := _un(cam, top + Vector3.DOWN * FACE_H)
	_boxes.append(Rect2(p.x - hw, p.y, hw * 2.0, maxf(chin.y - p.y, 1.0)))
	_weights.append(weight)

func _body(cam: Camera3D, feet: Vector3) -> void:
	var top := feet + Vector3.UP * (Templates.CROWN + HAT)
	if cam.is_position_behind(top) or Vector2(feet.x - cam.global_position.x, feet.z - cam.global_position.z).length() < 0.6:
		return   # one's own
	var p := _un(cam, top)
	var hw := p.distance_to(_un(cam, top + cam.global_basis.x * BODY_W))
	var low := _un(cam, top + Vector3.DOWN * BODY_H)
	_boxes.append(Rect2(p.x - hw, p.y, hw * 2.0, maxf(low.y - p.y, 1.0)))
	_weights.append(BODY_K)

# Candidate places for a sign of `size` whose tail tip wants to be at `head`: straight above first, then higher,
# shifted sideways, or beside the face. The cheapest one wins (covered faces, HUD, signs in front; distance).
# Sets `rect`; false = no decent place (only the ones waiting behind give up).
func _place(cam: Camera3D, head: Vector2, size: Vector2, gap: float) -> bool:
	var view := _view()
	var screen := view.end
	var w := _hud_k(view)
	_boxes.clear()
	_weights.clear()
	for b: Node in get_tree().get_nodes_in_group("thought_bubbles"):
		if b.get_viewport() != get_viewport() or not is_instance_valid(b.follow):
			continue
		_face(cam, b.follow.global_position + Vector3.UP * b._top, 10.0)
		if b != self and b.rect.size.x > 0.0 and (b.rank < rank or (b.rank == rank and b.get_instance_id() < get_instance_id())):
			_boxes.append(b.rect.grow(2.0))
			_weights.append(14.0)
	for p: Vector3 in _heads:
		_face(cam, p, 2.5)
	for p: Node3D in Net.players():   # whoever tends the bar stays in view, not only the face
		_body(cam, p.global_position)
	_boxes.append(Rect2(0, view.position.y, HUD_W * w, HUD_H * w))
	_weights.append(20.0)
	_boxes.append(Rect2(screen.x - HUD_R * w, view.position.y, HUD_R * w, HUD_H * w))
	_weights.append(20.0)
	var near := cam.project_position(cam.unproject_position(global_position), 1.0)
	var hw := head.distance_to(_un(cam, near + cam.global_basis.x * FACE_W))
	var above := Vector2(head.x - size.x * 0.5, head.y - gap - size.y)
	var best := INF
	var best_cover := 0.0
	var pick := 0
	var found := Rect2()
	for k in 14:
		var at := above
		var far := 0.0
		if k >= 1 and k <= 8:       # sideways, nearer first
			var step := (0.35 + 0.3 * ((k - 1) / 2)) * size.x
			at.x += step if k % 2 == 1 else -step
			far = step
		elif k == 9:                # higher up
			at.y -= size.y * 0.7
			far = size.y * 0.7
		elif k == 10 or k == 11:    # beside the face
			# kept out from under the HUD columns: at the upper edge there is only the middle
			at = Vector2(minf(head.x + hw + 3.0, screen.x - HUD_R * w - size.x) if k == 10
					else maxf(head.x - hw - 3.0 - size.x, HUD_W * w), head.y - 2.0)
			far = hw + 6.0
		elif k >= 12:               # beside, far out
			at = Vector2(head.x + (hw + size.x * 0.8 if k == 12 else -hw - size.x * 1.8), head.y - size.y * 0.5)
			far = hw + size.x
		var top := view.position.y + TOP_MID * w
		if at.x < HUD_W * w or at.x + size.x > screen.x - HUD_R * w:
			top = view.position.y + HUD_H * w
		far += maxf(top - at.y, 0.0) * 0.5
		at.y = clampf(at.y, top, screen.y - size.y - 2.0)
		at.x = clampf(at.x, 2.0, screen.x - size.x - 2.0)
		var r := Rect2(at.round(), size)
		var cover := 0.0
		for i in _boxes.size():
			cover += r.intersection(_boxes[i]).get_area() * _weights[i]
		var cost := cover + far * 14.0
		if k == _slot:
			cost -= 150.0
		if cost < best:
			best = cost
			best_cover = cover
			pick = k
			found = r
	_slot = pick
	if rank > 0 and urgency <= 0.5 and best_cover > size.x * size.y * 1.2:
		rect = Rect2()
		return false
	rect = found
	return true

# The head on screen, or false when the sign must not show (gone behind a wall, the camera or the screen's side).
func _head_on_screen(cam: Camera3D, dt: float) -> bool:
	var at := global_position
	_ray_t -= dt
	if _ray_t <= 0.0:
		_ray_t = 0.12
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, WALL_MASK)
		_seen = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if not _seen or cam.is_position_behind(at) or (rank >= SHOWN and urgency <= 0.5 and _popping < 0.0):
		return false
	var p := _un(cam, at)
	var screen := _view().end
	return p.x > -8.0 and p.x < screen.x + 8.0 and p.y < screen.y

static func _outline(img: Image, col: Color) -> void:
	var src := img.duplicate() as Image
	for y in img.get_height():
		for x in img.get_width():
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p := Vector2i(x, y) + d
				if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height() and src.get_pixelv(p).a > 0.5:
					img.set_pixel(x, y, col)
					break
