# What a bar shift shows on the other computers (reported with Net.mirror.add / update by bar_shift_job.gd and
# duo_bar_job.gd): the shift's meters for those behind the bar, the stock on the bar, and the pouring / handing over of the
# other players' bodies.  data = {"ids": [peer ids], "bar": hud.set_bar(), "look": [beer, long], "act": [n, kind, id, at]}
extends Node3D

const Duo = preload("res://scripts/character/duo.gd")

const PATH := "res://scripts/minigames/pour/bar_board.gd"
const POUR_SECS := 3.0

var data := {}
var _seen := 0              # the last act played
var _had := false           # this computer shows the meters

static func net_make(d: Dictionary) -> Node3D:
	var n: Node3D = load(PATH).new()
	n.data = d
	return n

static func net_update(n: Node3D, d: Dictionary) -> void:
	n.data = d
	n._apply()

# The body of player `id` pours a drink / hands one over towards `at`. This computer's own player sees the drink go over.
static func act(tree: SceneTree, kind: String, id: int, at: Vector3) -> void:
	var p := Net.player(id)
	if kind == "give" and p != null and Net.is_local(p):
		var held: Variant = p.get("held")
		if is_instance_valid(held):
			Duo.pass_over(tree.current_scene, held.duplicate(), held.global_transform, at + Vector3(0, 1.1, 0))
		return
	var body: Variant = p.get("body") if p != null else null
	if not body is Node3D:
		return
	if kind == "pour":
		body.pour(POUR_SECS)
		return
	var to := Node3D.new()
	tree.current_scene.add_child(to)
	to.global_position = Vector3(at.x, (body as Node3D).global_position.y, at.z)
	body.give_to(to)
	tree.create_timer(1.5).timeout.connect(to.queue_free)

func _ready() -> void:
	if Net.client():
		_apply.call_deferred()

func _hud() -> Node:
	var jobs := get_tree().get_first_node_in_group("jobs")
	return jobs.get_node_or_null("hud") if jobs != null else null

func _apply() -> void:
	if not is_inside_tree():
		return
	var mine: bool = Net.me() in (data.get("ids", []) as Array)
	var hud := _hud()
	if hud != null and (mine or _had):
		hud.set_bar(data.bar if mine else {})
		_had = mine
	for n: Node in get_tree().get_nodes_in_group("furniture"):
		if n.get_meta("type", "") != "bar_l" or not data.has("look"):
			continue
		for k: Node in n.find_children("Keg*", "Node3D", false, false):
			k.set_level(float(data.look[1]))
		for c: Node3D in n.find_children("BeerCrate*", "Node3D", false, false):
			c.visible = float(data.look[0]) * 8.0 > int(str(c.name).trim_prefix("BeerCrate")) * 3
	var a: Array = data.get("act", [])
	if a.size() == 4 and int(a[0]) != _seen:
		_seen = int(a[0])
		act(get_tree(), str(a[1]), int(a[2]), a[3])

func _exit_tree() -> void:
	var hud := _hud() if _had else null
	if hud != null:
		hud.set_bar({})
