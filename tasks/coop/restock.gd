# Act 1 with two players (tasks/coop/restock.sh): can each of them click the bar with a crate in their arms?
extends SceneTree
var host := false
var t := 0.0
var step := 0
var box: Node3D
func _initialize() -> void:
	host = Array(OS.get_cmdline_user_args()).any(func(a: String) -> bool: return a.begins_with("--host"))
func give(p: Node, type: String, kind: String) -> void:
	var c: Node3D = load("res://scripts/props/catalog.gd").make(type)
	c.set_meta("item", kind)
	p.hold_two_handed(c)
func _process(dt: float) -> bool:
	var net := root.get_node_or_null("Net")
	if net == null or not net.going or current_scene == null or get_first_node_in_group("acts") == null or current_scene.get_node_or_null("Jobs") == null: return false
	var me: Node = net.local()
	if me == null or me.frozen: return false
	t += dt
	var mine := "host" if host else "friend"
	if step == 0 and (t > 3.0 if host else me.held != null):
		step = 1
		if not host: t = 7.0
		if host: print("probe restock open ", current_scene.get_node("Jobs").active.has("restock_bar"))
		if host: give(me, "beer_crate", "crate_beer")
	elif step == 1 and t > (4.5 if host else 8.5):
		step = 2
		var all: Array = get_nodes_in_group("hotspots") if host else net.mirror._nodes.values().filter(func(h: Variant) -> bool: return is_instance_valid(h) and h is Area3D)
		var boxes: Array = all.filter(func(h: Node) -> bool: return str(h.get("hint")) in ["Restock the bar", "Start the bar shift"])
		var on: Array = boxes.filter(func(h: Node) -> bool: return h.collision_layer != 0)
		print("%s %s: %d of %d boxes can be clicked %s" % ["ok " if on.size() >= 2 else "BAD", mine, on.size(), boxes.size(), boxes.map(func(h: Node) -> String: return "%s:%d" % [h.hint, h.collision_layer])])
		if not on.is_empty():
			me.global_position = on[0].global_position + on[0].global_basis.z * 1.1 - Vector3(0, 1.0, 0)
			box = on[0]
			t = 0.0
	elif step == 2 and t > 1.5:   # (the host knows by then where the friend stands)
		step = 3
		t = 0.0
		if box != null:
			var d: Vector3 = box.global_position - me.cam.global_position
			me.rotation.y = atan2(-d.x, -d.z)
			me.cam.rotation = Vector3(atan2(d.y, Vector2(d.x, d.z).length()), 0, 0)
			me.force_update_transform()
			me.cam.force_update_transform()
			var a: Node = me.aimed()
			print("probe %s aims at %s" % [mine, a.hint if a != null else "-"])
			me._interact()
	elif step == 3 and t > 2.0:
		step = 4
		print("%s %s: crate gone from the arms %s" % ["ok " if me.held == null else "BAD", mine, me.held == null])
		if host: give(net.players().filter(func(p: Node) -> bool: return not net.is_local(p))[0], "bottle_box", "crate_long")
	elif host and step == 4 and t > 11.0:
		step = 5
		print("%s the bar is stocked" % ("BAD" if current_scene.get_node("Jobs").active.has("restock_bar") else "ok "))
	return false
