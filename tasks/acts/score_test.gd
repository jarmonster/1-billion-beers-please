# Headless: the score formula on made-up nights, and what the menu sets for BABY, NORMAL and PRO. The settings file is put back.
# usage: tasks/acts/score_test.sh
extends SceneTree

const CFG := "user://settings.cfg"
var bad := 0
var started := false

func _check(what: String, ok: bool) -> void:
	if not ok:
		bad += 1
	print("%s %s" % ["ok " if ok else "BAD", what])

func _process(_dt: float) -> bool:
	if not started:
		started = true
		_run()
	return false

func _run() -> void:
	var Score: GDScript = load("res://scripts/acts/score.gd")
	# fun, drunk, danger, stress, aura -> score
	for n: Array in [[68, 50, 4, 0, 10, 60], [100, 140, 0, 0, 20, 100], [100, 100, 0, 0, 100, 100], [10, 0, 90, 80, -30, 0], [60, 40, 30, 20, -10, 38]]:
		var got: int = Score.count(n[0], n[1], n[2], n[3], n[4])
		_check("night %s -> %d" % [str(n.slice(0, 5)), got], got == n[5])
	var had := FileAccess.file_exists(CFG)
	var cfg := FileAccess.get_file_as_bytes(CFG)
	var S: Node = root.get_node("Settings")
	# level, choice on the acts page (-1 = no such page) -> acts, act
	for c: Array in [[0, 0, true, 1], [0, 1, false, 0], [1, 0, true, 1], [1, 1, false, 0], [2, -1, true, 0]]:
		S.acts = true
		var menu: Node = load("res://scenes/menu.tscn").instantiate()
		root.add_child(menu)
		await create_timer(0.2).timeout
		menu.skip_boot = true
		menu._show("difficulty")
		S.act = -1
		menu._choose(c[0])
		var t := 0.0
		while menu.page != "acts" and S.act == -1 and t < 5.0:
			await create_timer(0.05).timeout
			t += 0.05
		_check("level %d: acts page %s" % [c[0], menu.page == "acts"], (menu.page == "acts") == (c[1] >= 0))
		if menu.page == "acts":
			menu._go_back()
			_check("back from it -> %s" % menu.page, menu.page == "difficulty")
			menu._show("acts")
			await process_frame
			menu._pick_acts(c[1])
			t = 0.0
			while S.act == -1 and t < 5.0:
				await create_timer(0.05).timeout
				t += 0.05
		_check("level %d choice %d: acts %s act %d" % [c[0], c[1], S.acts, S.act], S.act == c[3] and (c[1] < 0 or S.acts == c[2]))
		menu.free()   # before it changes the scene
	if had:
		FileAccess.open(CFG, FileAccess.WRITE).store_buffer(cfg)
	else:
		DirAccess.remove_absolute(CFG)
	print("score_test: %d wrong" % bad)
	quit(1 if bad else 0)
