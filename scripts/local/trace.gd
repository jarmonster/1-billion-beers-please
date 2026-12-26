# Test: `-- --trace` on the shell writes what really happened in split screen to user://trace/ (tasks/local/walk/trace.py reads it).
# shell.csv: r = screen refresh (us, per copy: 0 = nothing new, 1 = the next picture, 2 = one left out), t = touch that came in (us, place, type, x, y, the phone's own ms: looks only),
# a = how long a copy's pictures lay there (us, copy, ms, ms off: shell.gd _aim()). p<n>.csv: every picture of copy n
# (us, step, eye x y z, yaw, pitch, stick, layout, fov, on a wall, brake at a guest 0..1).
extends RefCounted

var _f: FileAccess

# "" = no; the copies have a user:// of their own, so the shell tells them its folder
static func folder() -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--trace"):
			return a.get_slice("=", 1) if "=" in a else OS.get_user_data_dir().path_join("trace")
	return ""

func _init(name_: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder())
	_f = FileAccess.open(folder().path_join(name_ + ".csv"), FileAccess.WRITE)

func line(a: Array) -> void:
	_f.store_line("%d,%s" % [Time.get_ticks_usec(), ",".join(a.map(func(x: Variant) -> String: return "%.4f" % x if x is float else str(x)))])
	if Engine.get_process_frames() % 60 == 0:   # the copies are killed, not closed
		_f.flush()
