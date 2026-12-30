# Headless test of the act 1 glow (scripts/acts/to_clear.gd).
# usage: tasks/coop/slot.sh perl -e 'alarm 60; exec @ARGV' <godot> --headless --fixed-fps 30 --path . -s tasks/acts/to_clear_test.gd -- --act=1
# Picture: the same through tasks/quiet/godot.sh instead of --headless, with --out=<file.png>
extends SceneTree

const SKIN := "highlight_skin"
var acts: Node
var main: Node
var asked := false
var t := 0.0
var bad := 0
var out := ""

func check(ok: bool, what: String) -> void:
	if not ok: bad += 1
	print("%s %s" % ["ok " if ok else "BAD", what])

func _skins(n: Node) -> Array:
	return n.find_children("*", "MultiMeshInstance3D", true, false).filter(func(g: Node) -> bool: return g.has_meta(SKIN))

# Pieces that glow just now.
func _lit() -> Array:
	return acts.haul.pieces.keys().filter(func(id: int) -> bool:
		return _skins(acts.haul.pieces[id].node).any(func(g: MultiMeshInstance3D) -> bool: return g.multimesh.visible_instance_count != 0))

func _process(dt: float) -> bool:
	if not asked:
		asked = true
		for a: String in OS.get_cmdline_user_args():
			if a.begins_with("--out="):
				out = a.get_slice("=", 1)
		load("res://scripts/acts/acts.gd").prepare()
		change_scene_to_file("res://scenes/main.tscn")
	if current_scene == null:
		return false
	if acts == null:
		main = current_scene
		if not main.get_node("Crowd").built:
			return false
		acts = load("res://scripts/acts/acts.gd").new()
		main.add_child(acts)
		acts.begin(main)
		acts.left = 1e9
		return false
	t += dt
	if t < 1.0:
		return false
	return _pic() if out != "" else _run()

var cam: Camera3D
func _pic() -> bool:
	if cam == null:
		cam = Camera3D.new()
		cam.fov = 80.0
		main.add_child(cam)
		cam.look_at_from_position(Vector3(6.2, 8.1, 6.2), Vector3(11.2, 6.5, 12.0))
	cam.current = true
	if t < 2.5:   # (the pulse near its top)
		return false
	root.get_texture().get_image().save_png(out)
	return true

var step := 0
var chair := 0
var home := Transform3D.IDENTITY
var copy: Node3D

func _run() -> bool:
	var h: Node = acts.haul
	var pl: Node3D = root.get_node("Net").who()
	step += 1
	if step == 1:
		var lit := _lit()
		check(lit.size() == 8, "%d lit: %s" % [lit.size(), lit.map(func(id: int) -> String: return "%d %s" % [id, h.pieces[id].type])])
		for id: int in lit:
			if not h.pieces[id].heavy:
				chair = id
		home = h.pieces[chair].node.global_transform
		h._grab(chair)
		check(h.in_hands(chair) and _skins(h.pieces[chair].node).is_empty() and _skins(pl).is_empty(), "carried: dark, no copy in the hands")
	elif step == 5:
		h.net_down(root.get_node("Net").id_of(pl), home)
		check(not h.pieces[chair].done and chair in _lit(), "put down in the living room: lit again")
	elif step == 7:
		copy = h.pieces[chair].node.duplicate(Node.DUPLICATE_SCRIPTS)   # as crew.gd does
		h.away(chair)
	elif step == 9:
		check(not chair in _lit() and _skins(copy).all(func(g: MultiMeshInstance3D) -> bool: return g.multimesh.visible_instance_count == 0),
			"away with a flatmate: dark, the piece in their arms too")
		copy.free()
		h.place(chair, home)
		check(chair in _lit(), "back: lit")
	elif step == 11:
		for key: String in h.lockable():
			if h.is_store(key):
				h.place(chair, Transform3D(Basis.IDENTITY, load("res://scripts/rooms.gd").centre(key)))
				break
	elif step == 13:
		check(h.pieces[chair].done and _skins(h.pieces[chair].node).is_empty() and _lit().size() == 7, "done: dark, %d still lit" % _lit().size())
		acts.part.to_clear.finish()
		check(h.pieces.values().all(func(p: Dictionary) -> bool: return _skins(p.node).is_empty()), "act over: no copies left")
		print("to_clear: %d wrong" % bad)
		return true
	return false
