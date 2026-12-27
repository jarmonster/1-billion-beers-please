# Pictures of catalogue items and people on a plain set, for the page with the versions (docs/designs/acts.html).
# usage: tasks/coop/slot.sh tasks/quiet/godot.sh 60 --path . --fixed-fps 30 -s res://scripts/tools/acts_sheet.gd -- <what> [<what> ...] [--turn] [--out=previews/acts]
#   <what>: a catalogue type, several standing together "sofa_a1+sofa_b1@1.4,0,0.6,90" (type@x,y,z,yaw), or a person
#   "look:res://scripts/acts/marc_looks.gd:0" (const LOOKS, index). File name: --name=<x> for the next one, else the type / look_<i>.
# --turn: 24 pictures all round as well (<name>_00.png ...), for a GIF. 320x240, not headless.
extends SceneTree

const YAW := 28.0
const PITCH := -16.0
var _jobs: Array = []
var _out := "previews/acts"
var _turn := false
var _vp: SubViewport
var _cam := Camera3D.new()
var _node: Node3D
var _f := 0
var _i := -1
var _view := 0
var _box := AABB()

func _init() -> void:
	var name_ := ""
	for a: String in OS.get_cmdline_user_args():
		if a == "--turn":
			_turn = true
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--name="):
			name_ = a.trim_prefix("--name=")
		else:
			_jobs.append([a, name_])
			name_ = ""
	DirAccess.make_dir_recursive_absolute(_out)

func _build_set() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(320, 240)
	_vp.own_world_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.17, 0.2)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.8, 0.9)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	for l: Array in [[Vector3(-38, 35, 0), Color(1.0, 0.92, 0.78), 1.1], [Vector3(-20, -120, 0), Color(0.6, 0.75, 1.0), 0.4]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_color = l[1]
		d.light_energy = l[2]
		_vp.add_child(d)
	_cam.fov = 35
	_vp.add_child(_cam)
	_cam.current = true

func _make(what: String) -> Node3D:
	var r := Node3D.new()
	_vp.add_child(r)
	if what.begins_with("look:"):
		var i := what.rfind(":")
		var c: Node3D = load("res://scripts/character/character.gd").new()
		c.setup((load(what.substr(5, i - 5)) as Script).get_script_constant_map()["LOOKS"][int(what.substr(i + 1))])
		r.add_child(c)
		c.set_physics_process(false)
		return r
	for part: String in what.split("+"):
		var n: Node3D = load("res://scripts/props/catalog.gd").make(part.get_slice("@", 0))
		if "@" in part:
			var v := part.get_slice("@", 1).split_floats(",")
			n.position = Vector3(v[0], v[1], v[2])
			n.rotation_degrees.y = v[3]
		r.add_child(n)
	return r

func _bounds(n: Node3D) -> AABB:
	var b := AABB()
	var first := true
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var x: AABB = (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		b = x if first else b.merge(x)
		first = false
	return b

func _aim(yaw: float) -> void:
	var c := _box.get_center()
	var q := Basis.from_euler(Vector3(deg_to_rad(PITCH), deg_to_rad(yaw), 0))
	_cam.position = c + q.z * maxf(_box.size.length() * 0.5 / tan(deg_to_rad(16.0)), 0.3)
	_cam.basis = q

func _process(_dt: float) -> bool:
	if _vp == null:
		_build_set()
	_f += 1
	if _node == null:
		_i += 1
		if _i >= _jobs.size():
			return true
		_node = _make(_jobs[_i][0])
		_f = 0
		_view = -1
	elif _f == 12:
		_box = _bounds(_node)
		if (_jobs[_i][0] as String).begins_with("look:"):   # the rig's box is generous
			_box = AABB(Vector3(-0.35, 0, -0.35), Vector3(0.7, 1.9, 0.7))
		_aim(YAW)
	elif _f >= 15 and (_f - 15) % 3 == 0:
		var w: String = _jobs[_i][0]
		var name_: String = _jobs[_i][1] if _jobs[_i][1] != "" else ("look_" + w.get_slice(":", w.count(":")) if w.begins_with("look:") else w.get_slice("@", 0).get_slice("+", 0))
		_vp.get_texture().get_image().save_png("%s/%s%s.png" % [_out, name_, "" if _view < 0 else "_%02d" % _view])
		_view += 1
		if _view >= (24 if _turn else 0):
			var tris := 0
			for m: Node in _node.find_children("*", "MeshInstance3D", true, false):
				if (m as MeshInstance3D).mesh != null:
					tris += (m as MeshInstance3D).mesh.get_faces().size() / 3
			print("%s: size %s, %d triangles" % [name_, _box.size.snappedf(0.01), tris])
			_node.queue_free()
			_node = null
		else:
			_aim(YAW + _view * 15.0)
	return false
