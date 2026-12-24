# client: opens the volume knob (a minigame), leaves it again; the host has to notice both (tasks/coop/two.sh)
extends SceneTree
var t := 0.0
var step := 0
var goal: Area3D
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or net.local() == null: return false
	t += dt
	var p: Node3D = net.local()
	var jobs: Node = get_first_node_in_group("jobs")
	if step == 0 and t > 1.0:
		for id: int in net.mirror._nodes:
			var h: Variant = net.mirror._nodes[id]
			if h is Area3D and str(h.hint) == "Change the volume": goal = h
		if goal: p.global_position = goal.global_position + Vector3(0.6, -0.9, 0.6)
		step = 1
	elif step == 1 and t > 2.0:
		if goal: goal.interact()
		step = 2
	elif step == 2 and t > 3.5:
		print("probe game ", jobs.current, " busy ", jobs.busy, " frozen ", p.frozen)
		if jobs.current: jobs.current.end(true)
		step = 3
	elif step == 3 and t > 4.5:
		print("probe after ", jobs.current, " busy ", jobs.busy, " frozen ", p.frozen)
		if goal: goal.interact()
		step = 4
	elif step == 4 and t > 6.0:
		print("probe second time ", jobs.current)
		step = 5
	return false
