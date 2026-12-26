# README and checks: the shot shift's profile cards (minigames/door_check.gd) side by side.
# usage: tasks/quiet/godot.sh 60 --path . -s res://scripts/tools/readme/cards.gd -- <out.png> <name>,<name>,... [page] . Not headless.
extends SceneTree

func _process(_dt: float) -> bool:
	if not has_meta("on"):
		set_meta("on", true)
		_run()
	return false

func _run() -> void:
	var a := OS.get_cmdline_user_args()
	var Check: GDScript = load("res://scripts/minigames/door_check.gd")
	var names := a[1].split(",")
	var sheet: Image = null
	for i in names.size():
		var p: Dictionary = Check.load_profiles().filter(func(q: Dictionary) -> bool: return q.name == names[i])[0]
		var rng := RandomNumberGenerator.new()
		rng.seed = names[i].hash()
		var Templates: GDScript = load("res://scripts/character/templates.gd")
		var g: Control = Check.new()
		root.add_child(g)
		g.begin({"profile": p, "template": Templates.kid(rng) if p.get("kid", false) else Templates.guest(rng, bool(p.female)), "index": 2, "count": 6, "drunk": 0.0})
		g._hint = 9.0
		if a.size() > 2:
			g.other_page()
		for k in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		im.convert(Image.FORMAT_RGB8)
		if sheet == null:
			sheet = Image.create(204 * names.size(), 232, false, Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(114, 4, 204, 232), Vector2i(204 * i, 0))
		g.queue_free()
		await process_frame
	sheet.save_png(a[0])
	quit()
