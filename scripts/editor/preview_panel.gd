# Modal furniture preview: rotating 3D view of Catalog.make(type, color, isize) plus isize/colour controls.
extends Control

signal confirmed(type: String, color: Variant, isize: Vector3)
signal cancelled

const Catalog = preload("res://scripts/props/catalog.gd")
const ET = preload("res://scripts/editor/editor_theme.gd")
const SPIN := 0.3

var type := ""
var color: Variant = null      # null = item default
var isize := Vector3.ONE
var def_size := Vector3.ONE
var def_color := Color.WHITE
var colorable := false

var pivot: Node3D
var item: Node3D
var cam: Camera3D
var floor_mi: MeshInstance3D
var title: Label
var spins: Array = []
var picker: ColorPickerButton
var def_btn: Button
var ok_btn: Button
var color_row: Control

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cc)
	var pc := PanelContainer.new()
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	pc.add_child(vb)
	title = Label.new()
	title.theme_type_variation = "TitleLabel"
	vb.add_child(title)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = Vector2(560, 340)
	vb.add_child(svc)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_4X
	svc.add_child(sv)
	_build_world(sv)
	# dimensions
	var grid := HBoxContainer.new()
	vb.add_child(grid)
	var names := ["Width", "Height", "Depth"]
	for i in 3:
		var l := Label.new()
		l.text = names[i]
		l.theme_type_variation = "DimLabel"
		grid.add_child(l)
		var sp := SpinBox.new()
		sp.min_value = 0.05
		sp.max_value = 12.0
		sp.step = 0.01
		sp.custom_arrow_step = 0.05
		sp.suffix = "m"
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.value_changed.connect(func(v: float): _on_size(i, v))
		grid.add_child(sp)
		spins.append(sp)
	var crow := HBoxContainer.new()
	color_row = crow
	vb.add_child(crow)
	var cl := Label.new()
	cl.text = "Colour"
	cl.theme_type_variation = "DimLabel"
	crow.add_child(cl)
	picker = ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(90, 30)
	picker.edit_alpha = false
	picker.color_changed.connect(func(c: Color): color = c; _rebuild())
	crow.add_child(picker)
	def_btn = Button.new()
	def_btn.text = "Default colour"
	def_btn.pressed.connect(func(): color = null; picker.color = def_color; _rebuild())
	crow.add_child(def_btn)
	vb.add_child(HSeparator.new())
	var br := HBoxContainer.new()
	vb.add_child(br)
	var reset := Button.new()
	reset.text = "Reset"
	reset.pressed.connect(_reset)
	br.add_child(reset)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	br.add_child(sp2)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(_cancel)
	br.add_child(cancel)
	ok_btn = Button.new()
	ok_btn.theme_type_variation = "AccentButton"
	ok_btn.pressed.connect(_ok)
	br.add_child(ok_btn)
	visibility_changed.connect(func(): set_process(visible))
	set_process(false)

func _build_world(sv: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.21, 0.25)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.87, 0.95)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	sv.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 35, 0)
	sun.light_energy = 0.9
	sv.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 40.0
	sv.add_child(cam)
	cam.current = true
	floor_mi = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 0.02
	floor_mi.mesh = cm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.3, 0.31, 0.36)
	floor_mi.material_override = fm
	sv.add_child(floor_mi)
	pivot = Node3D.new()
	sv.add_child(pivot)

# col: null / "#rrggbb" / Color; sz: null / [w, h, d] / Vector3
func open(t: String, col: Variant, sz: Variant, ok_text: String, heading: String) -> void:
	type = t
	var it: Dictionary = Catalog.items().get(t, {})
	def_size = it.get("size", Vector3.ONE)
	def_color = it.get("color", Color.WHITE)
	colorable = it.get("colorable", false)
	color = null
	if colorable and col != null:
		color = col if col is Color else Color(str(col))
	isize = def_size
	if sz is Vector3:
		isize = sz
	elif sz is Array and sz.size() == 3:
		isize = Vector3(sz[0], sz[1], sz[2])
	title.text = "%s  -  %s" % [heading, it.get("name", t)]
	ok_btn.text = ok_text
	color_row.visible = colorable
	_sync_controls()
	visible = true
	pivot.rotation.y = 0.6
	_rebuild()

func _sync_controls() -> void:
	for i in 3:
		(spins[i] as SpinBox).set_value_no_signal(isize[i])
	picker.color = color if color != null else def_color

func _reset() -> void:
	isize = def_size
	color = null
	_sync_controls()
	_rebuild()

func _on_size(i: int, v: float) -> void:
	isize[i] = v
	_rebuild()

func _ok() -> void:
	visible = false
	var s := Vector3(snappedf(isize.x, 0.001), snappedf(isize.y, 0.001), snappedf(isize.z, 0.001))
	confirmed.emit(type, color, s)

func _cancel() -> void:
	visible = false
	cancelled.emit()

func _unhandled_input(ev: InputEvent) -> void:
	if not visible or not ev is InputEventKey or not ev.pressed or ev.echo:
		return
	if ev.keycode == KEY_ESCAPE:
		_cancel()
	elif ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER:
		_ok()
	get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	pivot.rotation.y += SPIN * dt

func _meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_meshes(c, out)

func _rebuild() -> void:
	if item:
		pivot.remove_child(item)
		item.queue_free()
	item = Catalog.make(type, color, isize)
	pivot.add_child(item)
	var inv := item.global_transform.affine_inverse()
	var ms: Array = []
	_meshes(item, ms)
	var box := AABB()
	var first := true
	for m: MeshInstance3D in ms:
		var a: AABB = (inv * m.global_transform) * m.get_aabb()
		box = a if first else box.merge(a)
		first = false
	if first:
		box = AABB(Vector3(-0.3, 0, -0.3), Vector3(0.6, 0.6, 0.6))
	var c := box.get_center()
	item.position = Vector3(-c.x, -box.position.y, -c.z)
	var r := maxf(box.size.length() * 0.5, 0.2)
	var fr := maxf(maxf(box.size.x, box.size.z) * 0.5 * 1.7, 0.6)
	(floor_mi.mesh as CylinderMesh).top_radius = fr
	(floor_mi.mesh as CylinderMesh).bottom_radius = fr
	floor_mi.position = Vector3(0, -0.011, 0)
	var tgt := Vector3(0, box.size.y * 0.5, 0)
	var dist := r / sin(deg_to_rad(cam.fov * 0.5)) * 1.1
	cam.position = tgt + Vector3(0, sin(deg_to_rad(24)), cos(deg_to_rad(24))) * dist
	cam.look_at(tgt, Vector3.UP)
	cam.far = dist * 6.0 + 20.0
