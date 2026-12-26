# README: films the meters of organs.gd on their own, at rising values. Writes PNG frames (15/s) into <out>/<set>/;
# make_meters.sh turns them into GIFs.
# usage: tasks/quiet/godot.sh 200 --path . --fixed-fps 30 -s res://scripts/tools/readme/meters.gd -- <out_dir> <set> ...
# sets: fun, danger, drunk, sweep. Not headless.
extends SceneTree

const BACK := Color(0.09, 0.075, 0.12)
const NAME := Color(1.0, 0.85, 0.2)
const TOP := 6
const ROW := 90          # organs.gd VIEW.y
const PAD := 110         # empty strip on the left, cut off in _grab: a meter that starts outside the picture is not drawn
# strip of the organs picture (from, width), then the tiles: value, name, what one sees
const SETS := {
	"fun": {"cut": [0, 54], "tiles": [
		[3.0, "BURNING", "0 to 10"], [24.0, "DYING", "around 25"], [50.0, "SO-SO", "around 50"],
		[76.0, "GOOD", "around 75"], [98.0, "ON FIRE", "82 and up"]]},
	"danger": {"cut": [104, 56], "tiles": [
		[8.0, "CALM", "below 50"], [35.0, "FILLING", "below 50"], [62.0, "STEAMING", "50 and up"],
		[96.0, "SHAKING", "nearly there"], [100.0, "BOOM", "police"]]},
	"drunk": {"cut": [54, 50], "tiles": [
		[4.0, "SOBER", "empty"], [45.0, "TIPSY", "half full"], [76.0, "QUEASY", "70% and up"],
		[97.0, "FOAMING", "92% and up"], [20.0, "PRO LINE", "too sober"]]},
}

var _out := ""
var _todo: Array = []
var _on := false

func _process(_dt: float) -> bool:
	if not _on:
		_on = true
		for a: String in OS.get_cmdline_user_args():
			if _out == "":
				_out = a
			else:
				_todo.append(a)
		_run()
	return false

func _run() -> void:
	for s: String in _todo:
		DirAccess.make_dir_recursive_absolute(_out.path_join(s))
		if s == "sweep":
			await _sweep()
		else:
			await _tiles(s)
	quit()

func _stage(w: int, h: int) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i(w + PAD, h)
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var c := ColorRect.new()
	c.color = BACK
	c.size = Vector2(w + PAD, h)
	vp.add_child(c)
	return vp

func _organs(on: Node, at: Vector2) -> Control:
	var o: Control = load("res://scripts/jobs/organs.gd").new()
	on.add_child(o)
	o.position = at + Vector2(0, 90 - 46)   # its picture overhangs upwards
	return o

func _label(on: Node, mid: float, y: float, text: String, px: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 80.0
	l.size = Vector2(80, 14)
	l.position = Vector2(PAD + mid - 40, y)
	on.add_child(l)
	l.size.x = 80.0
	return l

func _step(o: Control, dt: float) -> void:
	o.spin += dt
	o.advance(dt)

func _grab(vp: SubViewport, dir: String, i: int) -> void:
	await RenderingServer.frame_post_draw
	var im := vp.get_texture().get_image()
	im.get_region(Rect2i(PAD, 0, im.get_width() - PAD, im.get_height())).save_png("%s/%s/f_%03d.png" % [_out, dir, i])

func _tiles(s: String) -> void:
	var cut: Array = SETS[s].cut
	var tiles: Array = SETS[s].tiles
	var w := 64
	var vp := _stage(w * tiles.size(), TOP + ROW + 28)
	var all: Array[Control] = []
	for i in tiles.size():
		var box := Control.new()
		box.clip_contents = true
		box.position = Vector2(PAD + w * i + (w - int(cut[1])) / 2, TOP)
		box.size = Vector2(cut[1], ROW)
		vp.add_child(box)
		var o := _organs(box, Vector2(-int(cut[0]), 0))
		o.fun = 60.0
		o.set(s, float(tiles[i][0]))
		if tiles[i][1] == "PRO LINE":
			o.need = 35.0 / 110.0 * 100.0
			o.sober = true
		all.append(o)
		_label(vp, w * (i + 0.5), TOP + ROW + 1, tiles[i][1], 10, NAME)
		_label(vp, w * (i + 0.5), TOP + ROW + 13, tiles[i][2], 8, Color.WHITE)
	var boom: Control = all[4] if s == "danger" else null
	if boom != null:
		boom.raided = true
	for f in 60 + 156:
		await process_frame
		if boom != null and f == 60 + 30:
			boom.cops = true
		for o in all:
			_step(o, 1.0 / 30.0)
		if f >= 60 and f % 2 == 0:
			await _grab(vp, s, (f - 60) / 2)
	vp.queue_free()

# All three from a good night to a catastrophe.
func _sweep() -> void:
	var vp := _stage(200, TOP + ROW + 26)
	var o := _organs(vp, Vector2(PAD + 22, TOP))
	var says: Array[Label] = []
	for m: Array in [["FUN", 27.0], ["DRUNK", 78.0], ["DANGER", 126.0]]:
		_label(vp, 22 + m[1], TOP + ROW, m[0], 9, NAME)
		says.append(_label(vp, 22 + m[1], TOP + ROW + 11, "", 9, Color.WHITE))
	var n := 330
	for f in 60 + n:
		await process_frame
		var u := clampf((f - 60 - 30) / 210.0, 0.0, 1.0)
		o.fun = lerpf(98.0, 3.0, u)
		o.drunk = lerpf(2.0, 100.0, u)
		o.danger = lerpf(4.0, 100.0, u)
		o.raided = u >= 1.0
		o.cops = f >= 60 + 252
		says[0].text = "%d" % roundi(o.fun)
		says[1].text = "%d%%" % roundi(o.drunk)
		says[2].text = "%d" % roundi(o.danger)
		_step(o, 1.0 / 30.0)
		if f >= 60 and f % 2 == 0:
			await _grab(vp, "sweep", (f - 60) / 2)
	vp.queue_free()
