# Crowd extras drawn with the real Character rig (scripts/character/character.gd), so they look exactly like the
# heroes. At startup LOOKS characters (Templates.random_guest) are built offscreen once:
#   * their rigid part meshes are merged into one mesh per look (UV2.x = part index; vertices stay in rest-pose
#     model space, which the character shader paints from);
#   * their walk / idle / dance animations are played with the rig's own _process and baked into a texture of
#     part transforms per frame (3 RGBAF texels = the 3 rows of a part's affine transform);
#   * the shader is psx_char.gdshader with an animated vertex stage that blends the two nearest frames.
# Every second look is baked holding a drink (character.make_item): its meshes are extra parts of the look, painted
# by vertex colour (part code ITEM_PART).
# One MultiMesh per look: LOOKS draw calls for all extras. Instance i uses look i % LOOKS.
# A look is only a cut of clothes and hair: each of its people has their own face, skin, hair and clothes colours, print
# (Templates.recolour) and size. The shader's "per person" uniforms (PERSON) become arrays, indexed by INSTANCE_CUSTOM.a.
# API (field.gd / crowd.gd): setup(n, rng, fixed), set_count(m), set_extra(i, pos, yaw, anim 0 idle / 1 walk / 2 dance, amount).
# Co-op: `fixed` with the night's seed gives the same looks on every computer; `code` is what goes to the clients.
extends Node3D

const Character = preload("res://scripts/character/character.gd")
const Templates = preload("res://scripts/character/templates.gd")
const CHAR_SHADER := "res://shaders/psx_char.gdshader"
const LOOKS := 12
const HELD := ["", "beer", "", "long_drink"]   # item by look (repeats)
const ITEM_PART := 20               # past the character.gd part ids
const V_BAKE := 1.1                 # walk clip speed (Character.WALK_SPEED, m/s)
const SLOW_T := TAU / Character.IDLE_W   # period of the rig's idle: the idle loop lasts exactly this long
const WALK_F := 16
const IDLE_F := 42
const DANCE_F := 176
const DANCE_T := 2.0 * Character.PHRASE / Character.BPS   # two moves of 8 beats, then it repeats
const DANCE_LEVELS := [3, 2, 4, 3, 5, 3, 4, 2, 3, 4, 2, 5]          # by look
const PEOPLE := 6                   # most people per look (size of the arrays)
const PERSON: Array[String] = ["skin", "hair", "hair2", "eyes", "top", "top2", "accent", "legs", "shoes", "hatc"]
const PERSON_F: Array[String] = ["face_id", "print_id"]

const UNIFORMS := """
uniform sampler2D anim : filter_nearest;   // part transforms: x = part * 3 + row, y = frame
uniform ivec3 frames = ivec3(1, 1, 1);     // walk, idle, dance frame counts (stacked in that order)
"""
const VERTEX := """void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	part = UV.x;
	ao = shade(VERTEX, NORMAL, int(UV.x + 0.5));
	who = INSTANCE_CUSTOM.a;
	int j = int(UV2.x + 0.5) * 3;
	int clip_id = int(INSTANCE_CUSTOM.g + 0.5);
	int f0 = clip_id == 1 ? 0 : (clip_id == 2 ? frames.x + frames.y : frames.x);
	int fn = clip_id == 1 ? frames.x : (clip_id == 2 ? frames.z : frames.y);
	float fp = fract(INSTANCE_CUSTOM.r) * float(fn);
	int fa = int(fp) % fn;
	int fb = (fa + 1) % fn;
	float t = fract(fp);
	vec4 r0 = mix(texelFetch(anim, ivec2(j, f0 + fa), 0), texelFetch(anim, ivec2(j, f0 + fb), 0), t);
	vec4 r1 = mix(texelFetch(anim, ivec2(j + 1, f0 + fa), 0), texelFetch(anim, ivec2(j + 1, f0 + fb), 0), t);
	vec4 r2 = mix(texelFetch(anim, ivec2(j + 2, f0 + fa), 0), texelFetch(anim, ivec2(j + 2, f0 + fb), 0), t);
	vec4 v4 = vec4(VERTEX, 1.0);
	VERTEX = vec3(dot(r0, v4), dot(r1, v4), dot(r2, v4));
	NORMAL = normalize(vec3(dot(r0.xyz, NORMAL), dot(r1.xyz, NORMAL), dot(r2.xyz, NORMAL)));
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (clip.w > 0.05 && PROJECTION_MATRIX[3][3] < 0.5) {
		clip.xy = round(clip.xy / clip.w * snap_res) / snap_res * clip.w;
	}
	POSITION = clip;
	lp_aff = vec4(lp * clip.w, clip.w);
}

"""

var _mms: Array[MultiMesh] = []
var _size: Array[Vector3] = []      # per extra: width, height, depth relative to the baked look
var _phase := PackedFloat32Array()
var _beat := PackedFloat32Array()   # dance clip offset: whole beats plus a hair, so nobody is off the music or in lockstep
var _time := 0.0
var _walk_t := 1.0                  # seconds per gait cycle at V_BAKE
var _dt := 1.0 / 60.0
var code := PackedByteArray()      # per extra: anim << 6 | amount (walk m/s * 30, dance level); HIDDEN = not at the party
const HIDDEN := 192

const Pace = preload("res://scripts/pace.gd")

func setup(n: int, rng: RandomNumberGenerator, fixed := false) -> void:
	_dt = 1.0 / float(Engine.physics_ticks_per_second)
	var shader := _shader()
	# the looks first, in one go: with `fixed` the guests' decks are set aside, so nothing drawn before changes them
	var deck: Dictionary = Templates._deck
	var turn: bool = Templates._turn
	var face: int = Templates._last_face
	if fixed:
		Templates.reset_decks()
		Templates._last_face = -1
	var looks: Array = []   # [template, uniforms, person colours]
	for k in LOOKS:
		var t: Dictionary = Templates.random_guest(rng)
		var base := t.duplicate()
		var pal := {}
		for key: String in PERSON:
			pal[key] = PackedVector3Array()
		for key: String in PERSON_F:
			pal[key] = PackedFloat32Array()
		for w in PEOPLE:
			if w > 0:
				Templates.recolour(t, rng)
			for key: String in PERSON:
				var pc: Color = (t[key] as Color).srgb_to_linear()
				pal[key].append(Vector3(pc.r, pc.g, pc.b))
			for key: String in PERSON_F:
				pal[key].append(t[key])
		looks.append([base, Character.uniforms(base), pal])
	if fixed:
		Templates._deck = deck
		Templates._turn = turn
		Templates._last_face = face
	for k in LOOKS:
		if Pace.due(): await Pace.rest(self)
		var t: Dictionary = looks[k][0]
		var b: Dictionary = await _bake(t, HELD[k % HELD.size()], DANCE_LEVELS[k % DANCE_LEVELS.size()], k)
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var un: Dictionary = looks[k][1]
		for key: String in un:
			if not key in PERSON and not key in PERSON_F:
				mat.set_shader_parameter(key, un[key])
		var pal: Dictionary = looks[k][2]
		for key: String in pal:
			mat.set_shader_parameter("p_" + key, pal[key])
		mat.set_shader_parameter("anim", b.tex)
		mat.set_shader_parameter("frames", Vector3i(WALK_F, IDLE_F, DANCE_F))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = b.mesh
		mm.instance_count = n / LOOKS + (1 if k < n % LOOKS else 0)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Look%d" % k
		mi.multimesh = mm
		mi.material_override = mat
		add_child(mi)
		_mms.append(mm)
	_phase.resize(n)
	_beat.resize(n)
	code.resize(n)
	for i in n:
		_phase[i] = rng.randf() * 64.0
		var tall := rng.randf_range(0.96, 1.04)
		_size.append(Vector3(tall * rng.randf_range(0.95, 1.08), tall, tall * rng.randf_range(0.96, 1.06)))
		_beat[i] = (float(i * 5 % 16) + rng.randf_range(-0.07, 0.07)) / Character.BPS
		set_extra(i, Vector3(0, -100, 0), 0.0, 0, 0.0)

func _physics_process(dt: float) -> void:
	_time += dt

# Only the first m extras exist (the field may place fewer than asked).
func set_count(m: int) -> void:
	for k in LOOKS:
		_mms[k].visible_instance_count = m / LOOKS + (1 if k < m % LOOKS else 0)

# yaw: the field's heading (0 = facing -z); the rig faces +z, hence + PI.
func set_extra(i: int, pos: Vector3, yaw: float, anim: int, amount: float) -> void:
	code[i] = (anim << 6) | clampi(roundi(amount * (1.0 if anim == 2 else 30.0)), 0, 63)
	var rate := 1.0 / SLOW_T
	if anim == 1:
		rate = amount / V_BAKE / _walk_t
	_phase[i] = fposmod(_phase[i] + rate * _dt, 1024.0)
	var clip := _phase[i] if anim != 2 else (_time + _beat[i]) / DANCE_T
	var mm := _mms[i % LOOKS]
	var s := i / LOOKS
	mm.set_instance_transform(s, Transform3D(Basis(Vector3.UP, yaw + PI).scaled_local(_size[i]), pos))
	mm.set_instance_custom_data(s, Color(fposmod(clip, 1.0), float(anim), amount, float(s % PEOPLE)))

# Not at the party: zero scale (set_extra brings it back).
func hide_extra(i: int) -> void:
	code[i] = HIDDEN
	_mms[i % LOOKS].set_instance_transform(i / LOOKS, Transform3D(Basis().scaled(Vector3.ZERO), Vector3(0, -100, 0)))

# psx_char.gdshader with the animated vertex stage (its painting code is reused as is).
func _shader() -> Shader:
	var code: String = (load(CHAR_SHADER) as Shader).code
	var a := code.find("void vertex() {")
	var b := code.find("void fragment()")
	var decl := ""
	for key: String in PERSON + PERSON_F:
		var ty := "vec3" if key in PERSON else "float"
		var at := code.find("uniform %s %s " % [ty, key])
		var end := code.find(";", at)
		code = code.substr(0, at) + "uniform %s p_%s[%d]" % [ty, key, PEOPLE] + code.substr(end)
		decl += "#define %s p_%s[int(who + 0.5)]\n" % [key, key]
	a = code.find("void vertex() {")
	b = code.find("void fragment()")
	code = code.substr(0, a) + VERTEX + code.substr(b)
	code = code.replace("const int HEAD = 0;", "varying flat float who;\n" + decl + "const int HEAD = 0;")
	var rm := code.find("render_mode")
	var eol := code.find("\n", rm)
	code = code.substr(0, eol + 1) + UNIFORMS + code.substr(eol + 1)
	var shoe := "else if (pt == SHOE) c = shoe(q, n);"
	code = code.replace(shoe, shoe + "\n\telse if (pt == %d) c = COLOR.rgb;" % ITEM_PART)
	var sh := Shader.new()
	sh.code = code
	return sh

# Builds one look offscreen, merges its parts and records its clips. -> {"mesh": ArrayMesh, "tex": ImageTexture}
func _bake(t: Dictionary, item_kind: String, level: int, style: int) -> Dictionary:
	var c: CharacterBody3D = Character.new()
	c.setup(t)
	c._style = style
	c._boff = 0.0
	c.phrases = 2
	c.process_mode = Node.PROCESS_MODE_DISABLED   # stepped by hand below
	add_child(c)
	c.global_position = Vector3(0, -300, 0)
	var parts: Array = c.model.find_children("*", "MeshInstance3D", true, false)
	var rig_n := parts.size()
	var item: Node3D = null
	if item_kind != "":   # the rig holds it (HOLD pose) while the clips are recorded
		item = Character.make_item(item_kind)
		add_child(item)
		c.held = item
		parts.append_array(item.find_children("*", "MeshInstance3D", true, false))
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()
	for j in parts.size():
		var mi: MeshInstance3D = parts[j]
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var pu: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var colour := Color.WHITE
			if j >= rig_n:
				var m := mi.get_active_material(s) as BaseMaterial3D
				if m != null:
					if m.albedo_color.a < 0.4:
						continue   # the clear glass would hide the drink in the opaque merged mesh
					colour = m.albedo_color
					if colour.a < 1.0:   # clear drink: icy grey-blue, as opaque white it would be milk
						colour = colour.lerp(Color(0.42, 0.52, 0.60), 0.7)
					colour = colour.srgb_to_linear()
			var index := PackedInt32Array()   # primitive meshes are indexed, the rig's are not
			if arr[Mesh.ARRAY_INDEX] != null:
				index = arr[Mesh.ARRAY_INDEX]
			for k in (index.size() if not index.is_empty() else pv.size()):
				var q: int = index[k] if not index.is_empty() else k
				v.append(pv[q])
				nrm.append(pn[q])
				uv.append(pu[q] if j < rig_n else Vector2(ITEM_PART, 0))
				uv2.append(Vector2(j, 0))
				col.append(colour)
	if Pace.due(): await Pace.rest(self)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nrm
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = col
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var img := Image.create(parts.size() * 3, WALK_F + IDLE_F + DANCE_F, false, Image.FORMAT_RGBAF)
	var row := 0
	# walk: one gait cycle at V_BAKE (treadmill)
	c.anim_speed = V_BAKE
	c.dance_level = 0
	_run(c, 2.0)
	_walk_t = float(c._gait(V_BAKE)[1])
	for f in WALK_F:
		_record(c, parts, img, row)
		row += 1
		c._process(_walk_t / WALK_F)
	if Pace.due(): await Pace.rest(self)
	# idle: SLOW_T long; dance: DANCE_T long. Both loop seamlessly
	c.anim_speed = 0.0
	_run(c, 1.5)
	for f in IDLE_F:
		_record(c, parts, img, row)
		row += 1
		c._process(SLOW_T / IDLE_F)
	if Pace.due(): await Pace.rest(self)
	c.dance_level = level
	_run(c, 3.0)
	if Pace.due(): await Pace.rest(self)
	c._t = 0.0   # the clip starts on beat 0
	for f in DANCE_F:
		_record(c, parts, img, row)
		row += 1
		c._process(DANCE_T / DANCE_F)
	c.queue_free()
	if item != null:
		item.queue_free()
	return {"mesh": mesh, "tex": ImageTexture.create_from_image(img)}

static func _run(c: Node, secs: float) -> void:
	for _k in int(secs * 30.0):
		c._process(1.0 / 30.0)

static func _record(c: Node3D, parts: Array, img: Image, row: int) -> void:
	var inv := c.global_transform.affine_inverse()
	for j in parts.size():
		var m: Transform3D = inv * (parts[j] as Node3D).global_transform
		var b := m.basis
		img.set_pixel(j * 3, row, Color(b.x.x, b.y.x, b.z.x, m.origin.x))
		img.set_pixel(j * 3 + 1, row, Color(b.x.y, b.y.y, b.z.y, m.origin.y))
		img.set_pixel(j * 3 + 2, row, Color(b.x.z, b.y.z, b.z.z, m.origin.z))
