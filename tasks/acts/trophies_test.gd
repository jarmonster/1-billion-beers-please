# Statue counting (scripts/acts/trophies.gd): made-up nights just below and at every threshold, winning in the house, save
# and load. Run by trophies_test.sh only: it sends user:// to a scratch folder.
extends SceneTree

var T: GDScript
var S: Node
var wrong := 0
var frames := 0
var stage := 0

func _initialize() -> void:
	if not ProjectSettings.globalize_path("user://").contains("trophies_test"):
		print("user:// is not the scratch one: ", ProjectSettings.globalize_path("user://"))
		quit(1)
		return
	T = load("res://scripts/acts/trophies.gd")
	T.forced = true
	change_scene_to_file("res://scenes/main.tscn")

func check(ok: bool, what: String) -> void:
	if not ok:
		wrong += 1
		print("WRONG: ", what)

# A night in which nothing was done, except `more`; survived -> the ids won.
func night(more: Dictionary, survived := true) -> Array:
	var n: Dictionary = T.fresh()
	n.drinks = 1   # else every survived night is a saint's
	n.merge(more, true)
	return T.earned(n, survived)

func rules() -> void:
	for r: Array in [["guanyin", "served", T.SERVED, {}], ["blacklung", "puffs", T.CIGARETTES * T.DRAGS, {}], ["combostar", "row", T.ROW, {}],
			["combostar", "stacks", T.STACKS, {}], ["pacifist", "brawls", T.BRAWLS, {}], ["pacifist", "calmed", T.CALMED, {}],
			["dirtydancing", "dance", T.DANCE, {}], ["ironliver", "drunk_secs", T.DRUNK_SECS, {}], ["diplomat", "talks", T.TALKS, {}],
			["fecal", "clog", T.CLOG, {}], ["bum", "fails", T.FAILED, {}], ["alcoholic", "blackouts", T.BLACKOUTS, {}],
			["loser", "lost_pong", T.LOST_PONG, {}], ["loser", "stacked", T.STACKED, {}]]:
		check(not r[0] in night({r[1]: r[2] - 1}), "%s below %s" % [r[0], r[1]])
		check(night({r[1]: r[2]}) == [r[0]], "%s at %s: %s" % [r[0], r[1], night({r[1]: r[2]})])
	check(not "death" in night({"dry": T.DRY}) and night({"dry": T.DRY + 0.1}) == ["death"], "death")
	var most := 99   # the longest streak every dance allows
	for d: String in ["a", "c"]:
		var g: Control = load("res://scripts/minigames/dance_%s.gd" % d).new()
		most = mini(most, g._steps().size())
		g.free()
	check(T.DANCE == most, "dirtydancing wants %d in a row, the dances allow %d" % [T.DANCE, most])
	check(night({"drinks": 0}) == ["saint"], "saint")
	for bad: Dictionary in [{"drinks": 1}, {"drinks": 0, "puffs": 1}, {"drinks": 0, "sinned": true}]:
		check(not "saint" in night(bad), "no saint with %s" % bad)
	check(not "saint" in night({"drinks": 0}, false), "saint needs survived")
	check(not "ironliver" in night({"drunk_secs": 400.0, "blackout": true}), "blackout")
	check(not "ironliver" in night({"drunk_secs": 400.0}, false), "ironliver needs survived")
	for bad: Dictionary in [{"talks": 9, "bad": 1}, {"talks": 9, "fights": 1}]:
		check(not "diplomat" in night(bad), "no diplomat with %s" % bad)
	check(not "diplomat" in night({"talks": 9}, false), "diplomat needs survived")

# Failed jobs and events as the game sends them; nothing here reaches a threshold but the toilet.
func jokes(party: Node, me: Node) -> void:
	var jobs: Node = party._jobs()
	for r: Array in [["door_shift", false, 1], ["door_shift", true, 1], ["tidy", false, 1], ["brawl", false, 2]]:
		jobs.completed.emit(r[0], r[1])
		check(me.c.fails == r[2], "fails after %s %s: %d" % [r[0], r[1], me.c.fails])
	jobs.by_helper = true
	jobs.completed.emit("door_shift", false)
	jobs.by_helper = false
	check(me.c.fails == 2, "a flatmate's failure is not mine")
	party.event("lost_beer_pong")
	check(me.c.fails == 3 and me.c.lost_pong == 1, "a lost beer pong")
	party.event("stacked")
	check(me.c.stacked == 1, "stacked")
	T.note("clog", null, 3)
	T.note("clog", null, 1)
	check(not S.statues.has("fecal"), "3 + 1 misses")
	T.note("clog", null, 4)
	check(S.statues.has("fecal"), "4 misses in one go")
	me.c.dry = T.DRY

func _process(_dt: float) -> bool:
	if current_scene == null or T == null:
		return false
	var party := current_scene.get_node("Party")
	if not party.built or not current_scene.get_node("Crowd").built:
		return false
	var me: Node = party.get_node("trophies")
	S = root.get_node("Settings")
	frames += 1
	if stage == 0 and frames > 5:
		stage = 1
		rules()
		var shelf: Node = current_scene.get_node("House").furniture.get(9990)
		check(shelf != null and shelf.get_node("Places").has_node("Missing_guanyin"), "empty shelf in the house")
		check(S.statues.is_empty(), "scratch settings start empty")
		check(T.shown().is_empty(), "a test shows only what is won")
		T.dev = true
		check(T.shown().size() == 13 and S.statues.is_empty(), "the developer sees all, nothing is saved")
		T.dev = false
		for i in T.SERVED - 1:
			party.event("served")
		check(not S.statues.has("guanyin"), "29 served")
		party.event("served")
		check(S.statues.has("guanyin") and T.new_ones() == ["guanyin"], "30 served")
		check(shelf != null and shelf.get_node("Places").has_node("Won_guanyin"), "on the shelf")
		party.event("door_shot")
		check(me.c.drinks == 0, "door_shot is no drink")
		T.note("row", null, T.ROW - 1)
		for i in T.STACKS - 1:
			T.note("stack", null, 1)
			T.note("stack", null, 2)
		check(not S.statues.has("combostar"), "below row and stacks")
		T.note("stack", null, 2)
		check(S.statues.has("combostar"), "6 stacks in one round")
		jokes(party, me)
		frames = 0
	elif stage == 1 and current_scene.get_children().any(func(n: Node) -> bool: return n.get_script() == load("res://scripts/jobs/item_get.gd")):
		stage = 2
		check(true, "")
		print("held up after %d frames" % frames)
		frames = 0
	elif stage == 1 and frames > 400:
		check(false, "the statue is never held up")
		stage = 2
	elif stage == 2 and party.stage == "" and (me.pending.is_empty() and frames > 30 or frames > 900):
		stage = 3
		party.lost_by = "survived"
		party.stage = "ending"
		var cover := CanvasLayer.new()
		current_scene.add_child(cover)
		end(party, cover)
	return false

func end(party: Node, cover: CanvasLayer) -> void:
	await T.night_over(party, cover)
	check(S.statues.has("saint") and cover.visible, "saint decided and shown at the end")
	var again: Node = load("res://scripts/settings.gd").new()
	again._ready()
	var ids: Array = again.statues.keys()
	ids.sort()
	check(ids == ["combostar", "fecal", "guanyin", "saint"], "saved and loaded: %s" % str(ids))
	again.free()
	print("trophies: %d wrong" % wrong)
	quit(1 if wrong else 0)
