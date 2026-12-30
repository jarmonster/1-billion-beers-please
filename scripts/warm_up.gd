# Child of bar_shift_job.gd, so it runs whenever the house loads (night, tutorial, main scene alone): reads, computes and
# compiles ahead what would make the picture hang for a moment later (measured: up to 0.3 s for the kitchen key).
#   sounds       all of them into memory, on another thread (sfx.gd load_ahead)
#   texts        data/talk.json, data/bar_talk.json, read once
#   key scene    the avatar with its proud face, rays, text box (item_get.gd prepare)
#   bar          the bubbles' cloud and drinks
#   pouring      the glass with everything that can land in it (minigames/pour)
#   effects      what you look at lighting up, the aura, the trash bags' plastic, the burning edges
#   materials    Godot throws the shader of a StandardMaterial3D away with the last material of its kind and compiles it
#                again for the next one: every shot glass, puff or ball stuttered. One of each kind stays in _kept.
# A viewport nobody sees draws it all for a few frames; that is when the shaders get compiled.
extends Node

const Sfx = preload("res://scripts/sfx.gd")
const Talk = preload("res://scripts/minigames/talk.gd")
const ItemGet = preload("res://scripts/jobs/item_get.gd")
const Bubble = preload("res://scripts/jobs/thought_bubble.gd")
const Character = preload("res://scripts/character/character.gd")
const Highlight = preload("res://scripts/highlight.gd")
const AuraFx = preload("res://scripts/party/aura_fx.gd")
const Plastic = preload("res://scripts/hold/plastic.gd")
const Pour = preload("res://scripts/minigames/pour.gd")
const FireEdge = preload("res://scripts/games/fire_edge.gd")
const FRAMES := 6
const HELD := ["beer", "long_drink", "cup", "shot", "cigarette"]
const U := BaseMaterial3D.SHADING_MODE_UNSHADED
const P := BaseMaterial3D.SHADING_MODE_PER_PIXEL
const ALPHA := BaseMaterial3D.TRANSPARENCY_ALPHA
const FACING := BaseMaterial3D.BILLBOARD_ENABLED
const BOTH := BaseMaterial3D.CULL_DISABLED
# shading, transparency, billboard, keeps its scale, cull: everything that comes and goes during a night
const KINDS := [[P, 0, 0, false, 0], [P, ALPHA, 0, false, 0], [U, 0, 0, false, 0], [U, ALPHA, 0, false, 0],
	[U, ALPHA, FACING, false, 0], [U, ALPHA, FACING, true, BOTH], [U, 0, FACING, true, BOTH],
	[P, 0, 0, false, BOTH], [P, ALPHA, 0, false, BOTH], [U, 0, 0, false, BOTH], [U, ALPHA, 0, false, BOTH]]

static var _kept: Array[StandardMaterial3D] = []

var views := {}   # the bubbles' viewports (Bubble.studio)

func _ready() -> void:
	Sfx.load_ahead(get_tree())
	Talk.data()
	_run()

func _run() -> void:
	await get_tree().process_frame   # the player picks this round's avatar first
	await get_tree().process_frame
	var vp := SubViewport.new()
	vp.size = Vector2i(320, 240)
	vp.own_world_3d = true
	vp.world_3d = World3D.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam := Camera3D.new()
	cam.position.z = 2.0
	vp.add_child(cam)
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	vp.add_child(sun)
	_materials(vp)
	var feet := Node3D.new()
	feet.position.y = -Bubble.HEAD_Y
	vp.add_child(feet)
	for kind: String in ["cloud", "beer", "long"]:   # a sign of each (views is empty when the design paints its own drinks)
		var bubble := Bubble.new()
		vp.add_child(bubble)
		bubble.setup(kind, views, feet)
	_effects(vp)
	ItemGet.prepare(self, vp)
	var pen := Control.new()
	pen.draw.connect(_draw_all.bind(pen))
	vp.add_child(pen)
	var pour := Pour.View.new()
	pour.warming = true
	vp.add_child(pour)
	pour.setup(Color(0.3, 0.13, 0.05), 0.7)
	pour.finish("perfect")
	for i in FRAMES:
		await get_tree().process_frame
		pour.update(0.7, true, 0.7, 0.035, 0.021, 0.05)   # stream, drops, lemon and umbrella are all there
	vp.queue_free()

func _effects(vp: Node) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	for sh: Shader in Highlight.shaders() + [AuraFx.shader(AuraFx.RIM_CODE), AuraFx.shader(AuraFx.MIST_CODE), Plastic.SHADER]:
		var m := ShaderMaterial.new()
		m.shader = sh
		var mm := MultiMesh.new()   # the highlight's copies are drawn like this
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = quad
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var copy := MultiMeshInstance3D.new()
		copy.multimesh = mm
		var one := MeshInstance3D.new()
		one.mesh = quad
		for g: GeometryInstance3D in [copy, one]:
			g.material_override = m
			g.extra_cull_margin = 100.0
			vp.add_child(g)
	for sh: Shader in [AuraFx.shader(AuraFx.CORNERS)] + FireEdge.shaders():
		var r := ColorRect.new()
		r.size = Vector2(320, 240)
		var m := ShaderMaterial.new()
		m.shader = sh
		r.material = m
		vp.add_child(r)

func _materials(vp: Node) -> void:
	if _kept.is_empty():
		for k: Array in KINDS:
			var m := StandardMaterial3D.new()
			m.shading_mode = k[0]
			m.transparency = k[1]
			m.billboard_mode = k[2]
			m.billboard_keep_scale = k[3]
			m.cull_mode = k[4]
			_kept.append(m)
	var ball := SphereMesh.new()
	ball.radius = 0.1
	ball.height = 0.2
	for m: StandardMaterial3D in _kept:
		for see_through: float in [0.0, 0.5]:   # people far off fade, and their glass with them
			var mi := MeshInstance3D.new()
			mi.mesh = ball
			mi.material_override = m
			mi.transparency = see_through
			vp.add_child(mi)
	for kind: String in HELD:
		vp.add_child(Character.make_item(kind))

# Each way of drawing in 2D is a shader of its own as well.
func _draw_all(c: Control) -> void:
	var tri := PackedVector2Array([Vector2(10, 10), Vector2(30, 10), Vector2(20, 30)])
	c.draw_colored_polygon(tri, Color.WHITE)
	c.draw_polyline(tri, Color.WHITE, 1.0)
	c.draw_polyline(tri, Color.WHITE)
	c.draw_line(tri[0], tri[2], Color.WHITE, 2.0)
	c.draw_line(tri[0], tri[2], Color.WHITE)
	c.draw_circle(tri[2], 5.0, Color.WHITE)
	c.draw_arc(tri[2], 5.0, 0.0, 3.0, 8, Color.WHITE)
	c.draw_rect(Rect2(40, 10, 20, 20), Color.WHITE)
	c.draw_rect(Rect2(40, 10, 20, 20), Color.WHITE, false, 2.0)
	c.draw_string_outline(ThemeDB.fallback_font, Vector2(10, 60), "Abc", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, 3, Color.BLACK)
	c.draw_string(ThemeDB.fallback_font, Vector2(10, 60), "Abc", HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
