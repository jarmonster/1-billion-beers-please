# usage: python3 log_eye.py <COPY of the game>, never the game itself; then WALK=<folder> P=.../phones_thumb.gd X="--open=house" <copy>/tasks/local/two.sh 15; python3 even.py <folder>/p*.csv
import sys
g=sys.argv[1]; p=g+'/scripts/local/pane.gd'; s=open(p).read()
a='	RenderingServer.force_draw(false, _draw_t)\n'; assert s.count(a)==1
s=s.replace(a,a+'	_walk_log()\n')
s+='''
var _wl: FileAccess
func _walk_log() -> void:   # test: every picture: us, steps so far, eye, body, stick, guests within 1 m, on a wall
	var p := Net.local()
	if p == null or not Net.going or shared():
		return
	if _wl == null:
		_wl = FileAccess.open(OS.get_environment("WALK") + "/p%d.csv" % number, FileAccess.WRITE)
	var near := 0
	for c: Node3D in get_tree().get_nodes_in_group("characters"):
		if c.global_position.distance_to(p.global_position) < 1.0:
			near += 1
	var e: Vector3 = p.cam.global_position
	var b: Vector3 = p.global_position
	_wl.store_line("%d,%d,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.2f,%d,%d,%.4f" % [Time.get_ticks_usec(), Engine.get_physics_frames(), e.x, e.y, e.z, b.x, b.y, b.z, Settings.stick.length(), near, int(p.is_on_wall()), p.global_rotation.y])
	_wl.flush()
'''
open(p,'w').write(s)
