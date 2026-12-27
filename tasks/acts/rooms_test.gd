# Headless: are the flatmates' rooms furnished as picked (data/flatmate_rooms.json) in acts 1 and 3, empty in act 2, untouched without acts?
# usage: tasks/coop/slot.sh perl -e 'alarm 55; exec @ARGV' <godot> --headless --path . -s tasks/acts/rooms_test.gd -- [--act=1|2|3]
extends SceneTree

var asked := false

func _process(_dt: float) -> bool:
	if not asked:
		asked = true
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null or not current_scene.get_node("Crowd").built:
		return false
	var act: int = root.get_node("Settings").act
	var R: GDScript = load("res://scripts/rooms.gd")
	var have: Dictionary = current_scene.get_node("House").furniture
	var picks: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/flatmate_rooms.json"))
	var bad := 0
	for room: String in picks:
		var n := 0
		for id: int in have:
			if is_instance_valid(have[id]) and R.room_at((have[id] as Node3D).global_position + Vector3(0, 0.1, 0)).ends_with("Room " + room):
				n += 1
		var missing := []
		for e: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/rooms/%s_%d.json" % [room, int(picks[room].version)])):
			var f: Node3D = have.get(int(e.id))
			if f == null or f.get_meta("type") != e.type or Vector2(f.global_position.x - e.pos[0], f.global_position.z - e.pos[2]).length() > 0.02:
				missing.append(int(e.id))
		var ok := missing.is_empty() if act in [1, 3] else (n == 0 if act == 2 else true)
		bad += int(not ok)
		print("%s act %d room %s: %d pieces, not as picked %s" % ["ok " if ok else "BAD", act, room, n, missing.size()])
	print("rooms_test act %d: %d wrong, %d pieces in the house" % [act, bad, have.size()])
	quit()
	return false
