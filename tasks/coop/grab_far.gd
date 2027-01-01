# A friend on a phone with a beer in hand helps a passed-out guest up (tasks/coop/grab_far.sh): the beer has to go into their pocket.
extends SceneTree
var host := false
var t := 0.0
var step := 0
func _initialize() -> void:
	host = Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--host"))
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or current_scene == null or current_scene.get_node_or_null("Jobs") == null: return false
	var j: Node = current_scene.get_node("Jobs")
	t += dt
	if host:
		if not current_scene.get_node("Crowd").ready_nav or not j.built: return false
		var air: Node = j.modules.fresh_air
		if step == 0 and t > 3.0:
			step = 1
			j.start("fresh_air")
			var f: Node = net.players().filter(func(p: Node) -> bool: return not net.is_local(p))[0]
			f.teleport(air.guest.global_position + Vector3(1.2, 0.02, 0))
			var b: Node3D = load("res://scripts/props/catalog.gd").make("beer_bottle")
			b.set_meta("item", "beer"); b.set_meta("sips", 2)
			f.hold(b)
		elif step == 1 and air.state == "player":
			step = 2; t = 100.0
			print("ok  the friend has them, held on the host: ", air._who.held)
		elif step == 2 and t > 103.0:
			step = 3
			print("%s still dragging after 3 s (%s, %s)" % ["ok " if air.state == "player" else "BAD", air.state, air._ph])
		elif step == 1 and t > 20.0:
			step = 3
			print("BAD never grabbed")
		return false
	var me: Node = net.local()
	if step == 0 and me.held != null:
		step = 1; t = 0.0
	elif step == 1 and t > 1.5:
		step = 2
		for id: int in net.mirror._nodes:
			var h: Variant = net.mirror._nodes[id]
			if is_instance_valid(h) and h is Area3D and h.hint == "Help them up":
				var d: Vector3 = h.global_position - me.cam.global_position
				me.rotation.y = atan2(-d.x, -d.z); me.cam.rotation = Vector3(atan2(d.y, Vector2(d.x, d.z).length()), 0, 0)
		root.get_node("Settings").pane = true
		print("probe aims ", me.aimed().hint if me.aimed() != null else "-", ", tap drinks ", me.tap_consumes())
		if not me.tap_consumes(): me._interact()
		root.get_node("Settings").pane = false
		print("probe held after the tap: ", me.held, ", pockets ", j.get_node("inventory").things.size())
	return false
