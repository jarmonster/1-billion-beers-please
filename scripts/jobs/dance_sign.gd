# The dance duet's places (dance_job.gd): two glowing spots on the dance floor, an arrow bobbing over each, a sign above.
# Nobody there: both blink. One waits: that spot is green, only the free one blinks and the sign names who is waiting.
# Built on every computer (net/mirror.gd: net_make / net_update).
extends Node3D

const PATH := "res://scripts/jobs/dance_sign.gd"
const PLACES := [Vector3(0.9, 0.0, -0.3), Vector3(-0.9, 0.0, -0.3)]   # where the dancers stand (dance.gd _stands())
const PINK := Color(1.0, 0.3, 0.62)
const BLUE := Color(0.2, 0.75, 1.0)
const DONE := Color(0.35, 1.0, 0.4)
const GOLD := Color(1.0, 0.85, 0.3)

var _discs: Array[StandardMaterial3D] = []
var _arrows: Array[Node3D] = []
var _title := Label3D.new()
var _line := Label3D.new()
var _waiting := false
var _t := 0.0

static func net_make(_data: Dictionary) -> Node3D:
	var n: Node3D = (load(PATH) as GDScript).new()
	return n

static func net_update(node: Node3D, data: Dictionary) -> void:
	node.call("tell", data)

func _init() -> void:
	for i in 2:
		var col := PINK if i == 0 else BLUE
		var m := _paint(col)
		_discs.append(m)
		for r: Array in [[0.34, 0.0], [0.5, 0.42]]:   # a dot in a ring
			var mesh: Mesh
			if r[1] == 0.0:
				var c := CylinderMesh.new()
				c.top_radius = r[0]
				c.bottom_radius = r[0]
				c.height = 0.01
				c.radial_segments = 14
				c.rings = 0
				mesh = c
			else:
				var t := TorusMesh.new()
				t.outer_radius = r[0]
				t.inner_radius = r[1]
				t.rings = 14
				t.ring_segments = 4
				mesh = t
			_mesh(self, mesh, m, (PLACES[i] as Vector3) + Vector3(0, 0.04, 0))
		var arrow := Node3D.new()
		add_child(arrow)
		var tip := CylinderMesh.new()
		tip.top_radius = 0.16
		tip.bottom_radius = 0.0
		tip.height = 0.24
		tip.radial_segments = 4
		_mesh(arrow, tip, m, Vector3.ZERO)
		var shaft := BoxMesh.new()
		shaft.size = Vector3(0.1, 0.2, 0.1)
		_mesh(arrow, shaft, m, Vector3(0, 0.22, 0))
		_arrows.append(arrow)
	for l: Label3D in [_title, _line]:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.pixel_size = 0.006
		l.outline_size = 8
		l.modulate = GOLD
		add_child(l)
	_title.font_size = 40
	_title.position.y = 2.88
	_line.font_size = 26
	_line.position.y = 2.5
	tell({})

func _paint(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	return m

func _mesh(at: Node3D, mesh: Mesh, m: Material, pos: Vector3) -> void:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = m
	i.position = pos
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(i)

# {"phase": "" free, "wait" one is here, else hidden, "id", "name": who waits}
func tell(data: Dictionary) -> void:
	var phase := str(data.get("phase", ""))
	visible = phase in ["", "wait"]
	_waiting = phase == "wait"
	_title.text = "DANCE DUET"
	_line.text = "%s\na glowing spot" % Settings.pad("Two players: click", "Two players: tap")
	if _waiting:
		var me: bool = int(data.get("id", -1)) == Net.me()
		_title.text = "YOU ARE IN" if me else "YOUR TURN"
		_line.text = "waiting for partner\n(walk away to stop)" if me else "%s waits.\n%s here" % [data.get("name", ""), Settings.pad("Click", "Tap")]

func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	for i in 2:
		var taken := _waiting and i == 0
		var col := DONE if taken else (PINK if i == 0 else BLUE)
		_discs[i].albedo_color = col if taken else col * (0.6 + 0.4 * absf(sin(_t * 3.0 + i * 0.6)))
		_arrows[i].visible = not taken
		_arrows[i].position = (PLACES[i] as Vector3) + Vector3(0, 1.95 + 0.1 * absf(sin(_t * 3.0 + i * 0.6)), 0)
		_arrows[i].rotation.y = _t * 1.5
