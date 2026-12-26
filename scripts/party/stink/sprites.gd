# Pixel sprites for the flies of the stink (cloud_base.gd), all in a single draw call (a MultiMesh in the 3D picture, so the party's picture
# filter goes over them too). Positions are pixels of the picture (320x240, tall pane: higher) plus the squashed depth of the arms (psx_viewmodel.gdshader).
extends MultiMeshInstance3D

const CODE := "shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled, blend_mix;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
varying flat vec4 cell;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;   // pixels; z = depth
	cell = INSTANCE_CUSTOM;
	POSITION = vec4(p.xy / (VIEWPORT_SIZE * 0.5) - 1.0, p.z, 1.0);
}
void fragment() {
	vec2 at = cell.xy + clamp(vec2(UV.x, UV.y) * cell.zw, vec2(0.01), cell.zw - 0.01);
	vec4 c = texelFetch(atlas, ivec2(floor(at)), 0);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	ALPHA = 1.0;
}"
const STRIDE := 16

var cells := {}   # name -> Rect2i in the atlas
var _buf := PackedFloat32Array()
var _n := 0
var _max := 0

# pics: name -> Image (RGBA8); room for `most` sprites at once.
func build(pics: Dictionary, most: int, priority: int) -> void:
	_max = most
	var x := 0
	var y := 0
	var row := 0
	var atlas := Image.create_empty(256, 128, false, Image.FORMAT_RGBA8)
	for n: String in pics:
		var im: Image = pics[n]
		if x + im.get_width() > 256:
			x = 0
			y += row
			row = 0
		cells[n] = Rect2i(x, y, im.get_width(), im.get_height())
		atlas.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x, y))
		x += im.get_width()
		row = maxi(row, im.get_height())
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = CODE
	m.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))
	m.render_priority = priority
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = most
	material_override = m
	custom_aabb = AABB(Vector3.ONE * -9999.0, Vector3.ONE * 19998.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_buf.resize(most * STRIDE)

func begin() -> void:
	_n = 0

# at = middle, turn in rad.
func put(cell: String, at: Vector2, depth: float, grow := Vector2.ONE, turn := 0.0) -> void:
	if _n >= _max:
		return
	var r: Rect2i = cells[cell]
	var w := r.size.x * grow.x
	var h := r.size.y * grow.y
	if turn == 0.0:   # whole pixels stay whole
		at = (at - Vector2(w, h) * 0.5).round() + Vector2(w, h) * 0.5
	var c := cos(turn)
	var s := sin(turn)
	var i := _n * STRIDE
	_n += 1
	_buf[i] = c * w           # the quad's y points up, the picture's down
	_buf[i + 1] = s * h
	_buf[i + 2] = 0.0
	_buf[i + 3] = at.x
	_buf[i + 4] = s * w
	_buf[i + 5] = -c * h
	_buf[i + 6] = 0.0
	_buf[i + 7] = at.y
	_buf[i + 8] = 0.0
	_buf[i + 9] = 0.0
	_buf[i + 10] = 1.0
	_buf[i + 11] = depth
	_buf[i + 12] = r.position.x
	_buf[i + 13] = r.position.y
	_buf[i + 14] = r.size.x
	_buf[i + 15] = r.size.y

func end() -> void:
	multimesh.buffer = _buf
	multimesh.visible_instance_count = _n

# Picture from text: one letter per pixel, `pal` letter -> Color, anything else is see-through.
static func art(rows: PackedStringArray, pal: Dictionary) -> Image:
	var im := Image.create_empty(rows[0].length(), rows.size(), false, Image.FORMAT_RGBA8)
	for y in rows.size():
		for x in rows[y].length():
			if pal.has(rows[y][x]):
				im.set_pixel(x, y, pal[rows[y][x]])
	return im
