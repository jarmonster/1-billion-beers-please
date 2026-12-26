# What a frame costs on the host (or alone): tasks/coop/four.sh with S=tasks/coop/perf.gd, or -s alone. Prints ms per frame: script time in
# _process / _physics_process of the whole game, and of the network nodes by themselves.
extends SceneTree
var t := 0.0
var n := 0
var a := {}
var worst := {}
var next := 8.0
var off := false
func _add(k: String, v: float) -> void:
	a[k] = a.get(k, 0.0) + v
	worst[k] = maxf(worst.get(k, 0.0), v)
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or current_scene == null or current_scene.get_node_or_null("Crowd") == null or not current_scene.get_node("Crowd").ready_nav: return false
	if net.running and not net.going: return false
	t += dt
	if t < 8.0: return false
	n += 1
	_add("process", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_add("physics", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	if net.running:
		if not off:
			off = true
			net.mirror.set_process(false); net.mirror.set_physics_process(false); net.set_process(false); net.set_physics_process(false)
		for m: Node in [net.mirror, net]:
			for f: String in ["_process", "_physics_process"]:
				if m.has_method(f):
					var u := Time.get_ticks_usec()
					m.call(f, dt)
					_add(("mirror" if m != net else "net") + f, (Time.get_ticks_usec() - u) / 1000.0)
		for f: Node in net.players().slice(1):
			var u := Time.get_ticks_usec()
			if f.has_method("_physics_process"): f._physics_process(0.0)
			_add("friends_physics", (Time.get_ticks_usec() - u) / 1000.0)
	if t > next:
		next += 10.0
		var out := []
		for k: String in a: out.append("%s %.2f (max %.1f)" % [k, a[k] / n, worst[k]])
		print("probe perf t=%d frames %d fps %d | %s" % [t, n, Performance.get_monitor(Performance.TIME_FPS), " | ".join(out)])
		a.clear(); worst.clear(); n = 0
	return false
