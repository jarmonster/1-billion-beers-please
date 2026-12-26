# host: the opening with everybody (tasks/coop/four.sh with S=tasks/coop/open.gd); prints who works where
extends SceneTree
var t := 0.0
var p := 0.0
var opened := false
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or current_scene == null or current_scene.get_node_or_null("Jobs") == null: return false
	var j: Node = current_scene.get_node("Jobs")
	if not current_scene.get_node("Crowd").ready_nav: return false
	t += dt
	var d: Node = j.get_node("door_shift_job")
	if not opened and t > 1.0:
		opened = true
		print("probe prepared ", d.prepare_opening())
		d.open_night()
	p -= dt
	if opened and p <= 0.0:
		p = 6.0
		var b: Node = j.get_node("duo_bar_job")
		var where := []
		for f: Node3D in net.players(): where.append("%s %s" % [net.name_of(f), f.global_position.snapped(Vector3.ONE * 0.1)])
		print("probe t=%d lines %d/%d lanes %d tickets %s duo on=%s crew=%d orders=%d served=%s time_k=%s | %s" % [t, d._line.size(), d._line_b.size(), d._lanes.size(),
			j.active.keys(), b._on, b._crew.size(), b._orders.size(), b._served, current_scene.get_tree().get_first_node_in_group("party").time_k, where])
	return false
