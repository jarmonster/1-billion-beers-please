# solo regression: the same steps in this project and in the backup have to print the same (tasks/coop/solo.sh)
extends SceneTree
var t := 0.0
var step := 0
func _initialize(): change_scene_to_file("res://scenes/main.tscn")
func _process(dt):
	if current_scene == null: return false
	var c = current_scene.get_node("Crowd"); var j = current_scene.get_node("Jobs"); var p = current_scene.get_node("Party"); var pl = current_scene.get_node("Player")
	if not c.built: return false
	if step == 0:
		step = 1; t = 0; p.fun = 60.0; p.danger = 20.0; p.drunk = 40.0; p.stress = 10.0; p.aura = 30.0; p.stats["time"] = 0.0; j._clock = 0.0; p._most = 0
		for id in j.active.keys(): j.active.erase(id)
		say(p, "start")
	t += dt
	var acts = [[2.0, func(): p.event("beer_sip")], [3.0, func(): p.event("puff")], [4.0, func(): print("stage ", p.take_stage("talk"), p.take_stage("fight"), p.hands_free(), p.stage)],
		[5.0, func(): p.easy = true; print("easy ", p.hands_free())], [6.0, func(): p.leave_stage("talk"); print("left '", p.stage, "' ", p.easy)],
		[7.0, func(): j.start("tidy"); print("tidy ", j.active.keys())], [9.0, func(): j.complete("tidy", true)], [10.0, func(): var g = j.play("pour", {}); print("play ", g != null, j.busy, pl.frozen)],
		[12.0, func(): j.current.end(false); print("over ", j.busy, pl.frozen, j.current)], [13.0, func(): p.event("fight_lost")], [14.0, func(): print("rate ", p.fun_rate())], [15.0, func(): print("done")]]
	if step - 1 < acts.size() and t >= acts[step - 1][0]:
		acts[step - 1][1].call(); say(p, str(acts[step - 1][0])); step += 1
	return step > acts.size()
func say(p, w): print("probe %s fun=%.2f danger=%.2f drunk=%.2f stress=%.2f aura=%.2f time=%.2f" % [w, p.fun, p.danger, p.drunk, p.stress, p.aura, p.stats["time"]])
