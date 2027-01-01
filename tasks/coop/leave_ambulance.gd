# The scene is changed while the paramedics are on their way (the menu buttons after the night): must not hang.
# <godot> --headless --path . -s tasks/coop/leave_ambulance.gd -- --ambulance --no-events
extends SceneTree
var t := 0.0
var left := false
var after := 0
func _initialize() -> void:
	change_scene_to_file("res://scenes/main.tscn")
func _physics_process(dt: float) -> bool:
	if left:
		after += 1
		if after > 60:
			print("ok  60 frames after the change, scene ", current_scene.name if current_scene != null else "-")
			return true
		return false
	if current_scene == null or current_scene.get_node_or_null("Party") == null: return false
	t += dt
	var a: Node = current_scene.get_node("Party").find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("ambulance.gd"))[0]
	var j: Node = current_scene.get_node("Jobs")
	if current_scene.get_node("Crowd").ready_nav and j.built and not j.active.has("fresh_air") and not a._on and t > 2.0: j.start("fresh_air")
	if a._on and a.medics.any(func(m: Node) -> bool: return m.anim_speed > 0.0):
		left = true
		print("probe leaving while they walk, after %.0f s" % t)
		change_scene_to_file("res://scenes/menu.tscn")   # before this frame's process_frame, like a click
	return false
