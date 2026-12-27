# Headless, a few seconds, without the house: furniture carried up and down the stairs along many lines (acts/pair_carry.gd guided()).
# Checks per walk: how far the piece gets into the railing and the walls, and its biggest step between two pictures.
# (so small that it needs no tasks/coop/slot.sh) usage: perl -e 'alarm 50; exec @ARGV' <godot> --headless --path . -s tasks/acts/stairs.gd [-- --more]
extends SceneTree

const L = preload("res://scripts/house_layout.gd")
const SIZES := {"table": Vector3(2.4, 0.76, 1.2), "sofa_a": Vector3(2.2, 0.85, 0.95), "sofa_b": Vector3(0.95, 0.85, 2.1), "tv": Vector3(1.5, 1.2, 0.45)}

class Lead extends Node3D:
	pass

var worst := {"rail": 0.0, "wall": 0.0, "end": 0.0, "step": 0.0, "turn": 0.0}
var bad := 0

func _process(_dt: float) -> bool:
	L.load_data()
	var PC: GDScript = load("res://scripts/acts/pair_carry.gd")
	var sw: Array = L.STAIRWELL
	var mz: float = (sw[1] + sw[3]) * 0.5
	var land: float = lerpf(sw[0], sw[2], 0.27)
	for kind: String in SIZES:
		for r: float in [0.32, 0.5, 0.75, 1.0, 1.4]:   # m from the railing
			for up: bool in [true, false]:
				for turn: bool in [false, true]:   # turning on to the next flight on the 1st floor
					var w := minf(land - 0.35, r)
					var way: Array = [Vector2(8.0, mz + 0.8), Vector2(sw[2] + 0.9, mz + r), Vector2(land, mz + r), Vector2(land - w * 0.7, mz + r * 0.7), Vector2(land - w, mz),
						Vector2(land - w * 0.7, mz - r * 0.7), Vector2(land, mz - r), Vector2(sw[2], mz - r)]
					var b: float = sw[2]
					way += [Vector2(b + r * 0.7, mz - r * 0.7), Vector2(b + r, mz), Vector2(b + r * 0.7, mz + r * 0.7), Vector2(b, mz + r)] + way.slice(2, 8) + [Vector2(b + 1.2, mz - r), Vector2(8.0, mz - 0.6)] if turn \
						else [Vector2(b + 1.2, mz - r), Vector2(8.0, mz - 0.6)]
					if turn and r < 1.2:   # in from the front door, round the end of the wall
						var c: float = sw[3]
						_walk(PC, kind, [Vector2(0.8, c + 1.2), Vector2(b - 0.2, c + 1.1), Vector2(b + r * 0.8, c + 0.5), Vector2(b + r, c), Vector2(b + r * 0.6, c - r * 0.6), Vector2(b, c - r)] + ([Vector2(land, c - r)] if up else [Vector2(b - 1.5, c - r), Vector2(land, c - r)]) + way.slice(3, 9), up, "%s %.2f m %s, front door" % [kind, r, "in" if up else "out"])
					_walk(PC, kind, way, up, "%s %.2f m %s%s" % [kind, r, "up" if up else "down", " and on" if turn else ""])
	print("stairs: %d wrong; worst: railing %.2f, walls %.2f, step %.2f m, turn %.0f deg" % [bad, worst.rail, worst.wall, worst.step, rad_to_deg(worst.turn)])
	return true

func _walk(PC: GDScript, kind: String, way: Array, up: bool, what: String) -> void:
	var sw: Array = L.STAIRWELL
	var mz: float = (sw[1] + sw[3]) * 0.5
	var pc: Node3D = PC.new()
	var lead := Lead.new()
	root.add_child(pc)
	root.add_child(lead)
	pc.piece = Node3D.new()
	root.add_child(pc.piece)
	pc.lead = lead
	var size: Vector3 = SIZES[kind]
	pc._size = size
	pc._turn = 0.0 if size.z >= size.x else PI * 0.5
	pc.long = maxf(size.x, size.z)
	var pts: Array[Vector3] = []
	var y := 0.0
	for i in range(1, way.size()):
		for k in ceili(way[i].distance_to(way[i - 1]) / 0.05):
			var q: Vector2 = way[i - 1].lerp(way[i], k * 0.05 / way[i].distance_to(way[i - 1]))
			y = _height(pc, q, y)
			pts.append(Vector3(q.x, y, q.y))
	if not up:
		pts.reverse()
	var e := (pts[1] - pts[0]).normalized() * -4.0
	pc._add(pts[0] + e)
	pc._add(pts[0])
	var was := Transform3D.IDENTITY
	var out := {"rail": 0.0, "wall": 0.0, "end": 0.0, "step": 0.0, "turn": 0.0}
	var at := {}
	for p: Vector3 in pts:
		lead.position = p
		pc._follow()
		var x: Transform3D = pc.guided()
		pc.piece.global_transform = x
		var got := _deep(x, size)
		if was != Transform3D.IDENTITY:
			got["step"] = (x * Vector3(0, size.y * 0.5, 0)).distance_to(was * Vector3(0, size.y * 0.5, 0))
			got["turn"] = (x.basis.get_rotation_quaternion()).angle_to(was.basis.get_rotation_quaternion())
		was = x
		for k: String in got:
			if got[k] > out[k]:
				out[k] = got[k]
				at[k] = "leader (%.2f %.2f %.2f) piece (%.2f %.2f %.2f)" % [p.x, p.y, p.z, x.origin.x, x.origin.y, x.origin.z]
	for k: String in out:
		worst[k] = maxf(worst[k], out[k])
	var wrong: bool = out.rail > 0.03 or out.end > 0.1 or out.wall > 0.2 or out.step > 0.35
	bad += int(wrong)
	if wrong or "--more" in OS.get_cmdline_user_args():
		print("%s %s: railing %.2f wall end %.2f walls %.2f step %.2f turn %.0f | %s" % ["BAD" if wrong else "ok ", what, out.rail, out.end, out.wall, out.step, rad_to_deg(out.turn), at.get("rail" if out.rail > 0.03 else "end" if out.end > 0.1 else ("wall" if out.wall > 0.2 else "step"), "")])
	pc.piece.free()
	pc.free()
	lead.free()

# Where the leader's feet are: always upwards, the storeys follow from where they were.
func _height(pc: Node3D, q: Vector2, y: float) -> float:
	return y if q.y > float(L.STAIRWELL[3]) else pc._floor(q.x, q.y, y + 0.05)

func _deep(x: Transform3D, s: Vector3) -> Dictionary:
	var sw: Array = L.STAIRWELL
	var mid: float = (sw[1] + sw[3]) * 0.5
	var pts := PackedVector2Array()
	for k in 8:
		var q := x * Vector3(s.x * (0.5 if k & 1 else -0.5), s.y * (1.0 if k & 2 else 0.0), s.z * (0.5 if k & 4 else -0.5))
		pts.append(Vector2(q.x, q.z))
	var hull := Geometry2D.convex_hull(pts)
	var out := {"rail": 0.0, "wall": 0.0}
	if x.origin.y < 1.5:   # the wall between the stairs and the entrance
		for cut: PackedVector2Array in Geometry2D.intersect_polygons(hull, PackedVector2Array([Vector2(-1, float(sw[3]) - 0.1), Vector2(sw[2], float(sw[3]) - 0.1), Vector2(sw[2], float(sw[3]) + 0.02), Vector2(-1, float(sw[3]) + 0.02)])):
			var lo := cut[0].y
			var hi := cut[0].y
			for q: Vector2 in cut:
				lo = minf(lo, q.y)
				hi = maxf(hi, q.y)
			out["end"] = maxf(out.get("end", 0.0), hi - lo)
	var x0: float = lerpf(sw[0], sw[2], 0.27)
	var rail := PackedVector2Array([Vector2(x0 - 0.045, mid - 0.085), Vector2(sw[2] + 0.045, mid - 0.085), Vector2(sw[2] + 0.045, mid + 0.085), Vector2(x0 - 0.045, mid + 0.085)])
	for cut: PackedVector2Array in Geometry2D.intersect_polygons(hull, rail):
		var lo := cut[0]
		var hi := cut[0]
		for q: Vector2 in cut:
			lo = lo.min(q)
			hi = hi.max(q)
		out.rail = maxf(out.rail, minf(hi.x - lo.x, hi.y - lo.y))
	for q: Vector2 in hull:
		if q.x < float(sw[2]) and x.origin.z < float(sw[3]) and x.origin.y > 1.0:
			out.wall = maxf(out.wall, maxf(maxf(float(sw[0]) + 0.125 - q.x, float(sw[1]) + 0.06 - q.y), q.y - float(sw[3]) + 0.06))
	return out
