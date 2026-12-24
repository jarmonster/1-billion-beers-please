# Interactive wall light switch. The player's interact() toggles every light/glow node in the group
# "lights_<level>_<room>" of the room the switch sits in (resolved from its world position).
# Nodes in the group: Light3D (visible toggled) or MeshInstance3D with metas "on_mat"/"off_mat"; meta "is_on" = state.
extends StaticBody3D

const L = preload("res://scripts/house_layout.gd")
const Bake = preload("res://scripts/interior/bake.gd")

var rocker: Node3D
var on := true
var group := ""

func _ready() -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(0.1, 0.12, 0.06)
	cs.shape = sh
	cs.position = Vector3(0, 0.04, 0.02)
	add_child(cs)
	call_deferred("_bind")

func _bind() -> void:
	var pos := global_position
	var lv := L.level_at(pos.y)
	for rn: String in L.LEVELS[lv].rooms:
		var r: Array = L.LEVELS[lv].rooms[rn]
		if pos.x >= r[0] - 0.1 and pos.x <= r[2] + 0.1 and pos.z >= r[1] - 0.1 and pos.z <= r[3] + 0.1:
			group = "lights_%d_%s" % [lv, rn]
			break
	var nodes := get_tree().get_nodes_in_group(group)
	on = nodes.is_empty() or bool(nodes[0].get_meta("is_on", true))
	_pose(false)

func _pose(animate: bool) -> void:
	if rocker == null:
		return
	var a := deg_to_rad(-14.0 if on else 14.0)
	if animate:
		create_tween().tween_property(rocker, "rotation:x", a, 0.08)
	else:
		rocker.rotation.x = a

func interact() -> void:
	on = not on
	for n in get_tree().get_nodes_in_group(group):
		n.set_meta("is_on", on)
		if n is Light3D:
			(n as Light3D).visible = on
		elif n is MeshInstance3D and n.has_meta("on_mat"):
			(n as MeshInstance3D).material_override = n.get_meta("on_mat" if on else "off_mat")
			for c in n.get_children():   # lamp halo (interior/trim.gd)
				(c as Node3D).visible = on
	var h := get_parent()
	while h != null and not "bake_tex" in h:
		h = h.get_parent()
	if h != null and group != "":
		Bake.switch_room(h, int(group.get_slice("_", 1)), group.get_slice("_", 2), on)
	_pose(true)
