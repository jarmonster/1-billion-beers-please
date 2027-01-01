# Host + client (tasks/coop/puke_sync.sh): puddle after puddle on the host; both print "same <seed> <place> <yaw>", the host how far the vomiting guest was.
extends SceneTree
var host := false
var t := 0.0
var n := 0
var told := {}
var on := false
func _initialize() -> void:
	host = Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--host"))
func say(seed_: int, q: Node3D) -> void:
	var at := q.global_position + Vector3.ONE * 0.0004
	print("same %d %.2f %.2f %.2f yaw %.2f scale %.2f" % [seed_, at.x, at.y, at.z, q.global_rotation.y, q.global_basis.get_scale().x])
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or current_scene == null or current_scene.get_node_or_null("Jobs") == null: return false
	t += dt
	if not host:
		var list := {}
		for id: int in net.mirror._nodes:
			var q: Variant = net.mirror._nodes[id]
			if is_instance_valid(q) and str(q.get_meta("net_maker", "")).ends_with("puke_job.gd"):
				list[id] = true
				if not told.has(id):
					told[id] = true
					var img: Image = q.mesh.material.albedo_texture.get_image()
					say(hash(img.get_data()), q)
		if list.size() > 1: print("BAD %d puddles at once" % list.size())
		return false
	var c: Node = current_scene.get_node("Crowd")
	var j: Node = current_scene.get_node("Jobs")
	if not c.ready_nav or t < 3.0 or n >= 12: return false
	var m: Node = j.modules.puke
	if not on:
		if j.start("puke"):
			on = true
			n += 1
			t = 3.0
			say(hash(m._puddle.mesh.material.albedo_texture.get_image().get_data()), m._puddle)
			var who: Array = c.guests.filter(func(g: Node) -> bool: return str(g.get("_action")) == "puke")
			var d := INF
			var ahead := 0.0
			for g: Node3D in who:
				if g.global_position.distance_to(m.place()) < d:
					d = g.global_position.distance_to(m.place())
					ahead = (m.place() - g.global_position).normalized().dot(g.global_basis.z)
			print("far %.2f ahead %.1f vomiting %d" % [d, ahead, who.size()])
	elif t > 6.3:   # (3 s of vomiting)
		t = 2.9
		on = false
		j.complete("puke", true)
	return false
