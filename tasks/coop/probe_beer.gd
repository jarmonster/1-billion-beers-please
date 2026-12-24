# client: takes the nearest beer, sips, puts it down (tasks/coop/two.sh)
extends SceneTree
var t := 0.0
var step := 0
var goal: Area3D
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or net.local() == null: return false
	t += dt
	var p: Node3D = net.local()
	if step == 0 and t > 1.0:
		for id: int in net.mirror._nodes:
			var h: Variant = net.mirror._nodes[id]
			if h is Area3D and str(h.hint) == "Take a beer": goal = h
		if goal: p.global_position = Vector3(goal.global_position.x, floorf(goal.global_position.y / 3.0) * 3.0 + 0.05, goal.global_position.z + 0.8)
		step = 1
	elif step == 1 and t > 2.0:
		if goal: goal.interact()
		step = 2
	elif step == 2 and t > 3.5:
		print("probe held ", p.held, " mode ", p._mode)
		p._sip(); step = 3
	elif step == 3 and t > 5.5:
		print("probe drunk ", net.state().drunk); p._put_down(); step = 4
	elif step == 4 and t > 6.5:
		print("probe after put ", p.held, " ", net.mirror.census()); step = 5
	return false
