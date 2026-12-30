# The app icon: the beer of the main menu (menu/things.gd) on a dark plate, 64 big pixels wide. Writes icon.png (1024x1024).
# usage: tasks/quiet/godot.sh 30 --path . --fixed-fps 30 -s res://scripts/tools/icon_shot.gd
extends SceneTree

const N := 64
const EDGE := 5       # empty rim, as Mac icons have it
const ROUND := 12.0
const TOP := Color(0.24, 0.1, 0.2)
const LOW := Color(0.07, 0.03, 0.09)

var _t := 0
var _vp := SubViewport.new()

func _process(_dt: float) -> bool:
	_t += 1
	if _t == 1:
		_vp.size = Vector2i(N, N)
		_vp.transparent_bg = true
		_vp.own_world_3d = true
		_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(_vp)
		var beer: Node3D = load("res://scripts/menu/things.gd").beer()["node"]
		beer.rotation_degrees.z = -14.0
		_vp.add_child(beer)
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 0.47
		cam.position = Vector3(0.044, 0.178, 1.0)
		_vp.add_child(cam)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-30, -35, 0)
		sun.light_color = Color(1.0, 0.86, 0.68)
		sun.light_energy = 1.6
		_vp.add_child(sun)
	if _t < 20:
		return false
	var pic := _vp.get_texture().get_image()
	pic.convert(Image.FORMAT_RGBA8)
	var out := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var half := N * 0.5 - EDGE
	for y in N:
		for x in N:
			var q := (Vector2(x + 0.5, y + 0.5) - Vector2(N, N) * 0.5).abs() - Vector2.ONE * (half - ROUND)
			if q.max(Vector2.ZERO).length() > ROUND:
				continue
			var c := pic.get_pixel(x, y)
			out.set_pixel(x, y, Color(c, 1.0) if c.a > 0.5 else TOP.lerp(LOW, float(y) / N))
	out.resize(1024, 1024, Image.INTERPOLATE_NEAREST)
	print("icon: ", error_string(out.save_png("res://icon.png")))
	return true
