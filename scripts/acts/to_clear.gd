# Act 1: what the player has to get out of the living room glows (the look of the crosshair's highlight), slowly
# pulsing, until it is where it belongs (added by before.gd, on every computer). Off while somebody has it.
extends Node

const Highlight = preload("res://scripts/highlight.gd")
const ROOM := "2:Living room"
const K := Vector2(0.3, 1.6)    # the pulse; the crosshair's highlight (1.0) comes on top
const PERIOD := 2.0             # s
const AWAY_Y := -50.0           # haul.away() puts a piece far below the house

var haul: Node
var _mat := ShaderMaterial.new()   # one for all
var _lit := {}                     # piece id -> its copies, [] = none just now
var _t := 0.0

func setup(acts: Node) -> void:
	haul = acts.haul
	_mat.shader = Highlight.shaders()[0]
	for id: int in haul.pieces:
		if haul.pieces[id].room == ROOM:
			_lit[id] = []
			_light(id)
	haul.grabbed.connect(_dark)   # in the same frame as it goes into the hands
	haul.put_down.connect(_light)

func _light(id: int) -> void:
	if not _lit.has(id):
		return
	_dark(id)
	if not haul.pieces[id].done and not haul.in_hands(id):
		_lit[id] = Highlight.copies(_solid(haul.pieces[id].node), _mat)

# Its meshes but no panes. Hidden ones too: a copy hides with its mesh, and a chair just put down is hidden for a moment
# (player.take's ghost).
func _solid(n: Node) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false).filter(func(mi: MeshInstance3D) -> bool:
		var m := mi.material_override as StandardMaterial3D
		return mi.mesh != null and (m == null or m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED))

func _dark(id: int) -> void:
	for g: Variant in _lit.get(id, []):
		if is_instance_valid(g):
			(g as Node).get_parent().remove_child(g)
			(g as Node).queue_free()
	if _lit.has(id):
		_lit[id] = []

func _process(dt: float) -> void:
	_t = fmod(_t + dt, PERIOD)
	_mat.set_shader_parameter("k", lerpf(K.x, K.y, 0.5 + 0.5 * sin(TAU * _t / PERIOD)))
	# A flatmate has it away: hidden in the MultiMesh, which the piece in their arms (a duplicate, crew.gd) shares.
	for id: int in _lit:
		var shown := -1 if (haul.pieces[id].node as Node3D).global_position.y > AWAY_Y else 0
		for g: Variant in _lit[id]:
			if is_instance_valid(g):
				(g as MultiMeshInstance3D).multimesh.visible_instance_count = shown

func finish() -> void:
	for id: int in _lit:
		_dark(id)
	_lit.clear()

func _exit_tree() -> void:   # the scene goes: no remove_child now
	for list: Array in _lit.values():
		for g: Variant in list:
			if is_instance_valid(g):
				(g as Node).queue_free()
