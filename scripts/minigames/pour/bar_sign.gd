# The place of a guest waiting at the bar (bar_shift_job.gd, duo_bar_job.gd) and, on a co-op client, their order's thought
# cloud: reported with Net.mirror.add / update, so the host's own cloud and this copy look the same.
extends Node3D

const PATH := "res://scripts/minigames/pour/bar_sign.gd"
const Bubble = preload("res://scripts/jobs/thought_bubble.gd")

static var _views := {}

var data := {}              # {"want", "rank", "urgency"}
var _bubble: Node3D

static func net_make(d: Dictionary) -> Node3D:
	var n: Node3D = load(PATH).new()
	n.data = d
	return n

static func net_update(n: Node3D, d: Dictionary) -> void:
	n.data = d
	n._apply()

func _ready() -> void:
	if Net.client():
		_show.call_deferred()   # placed by then

func _show() -> void:
	if _views.is_empty() or not is_instance_valid(_views.beer):
		_views = Bubble.studio(get_tree().current_scene)
		for vp: SubViewport in _views.values():
			vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_bubble = Bubble.new()
	_bubble.rank = int(data.rank)
	get_parent().add_child(_bubble)
	_bubble.setup(str(data.want), _views, self)
	_apply()

func _apply() -> void:
	if is_instance_valid(_bubble):
		_bubble.set_rank(int(data.rank))
		_bubble.urgency = float(data.urgency)

func _exit_tree() -> void:
	if is_instance_valid(_bubble):
		_bubble.pop()
