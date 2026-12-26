extends "/Users/deerman/.claude/jobs/9023fc81/tmp/house/base.gd"
# A: the real house falls together floor by floor, from evening to party night
const BUILD := 5.5
const LOOP := 4.0
const END := 1.25
const T := {"L0": [0.12, 0.62], "L1": [1.12, 1.58], "garage": [1.95, 2.35], "L2": [2.45, 2.9], "roof": [3.62, 4.12], "chimney": [4.55, 4.75]}
var F0 := Vector3(-14.5, 27.0, 33.0)
var LA := Vector3(6.3, 2.6, 8.0)
var hits := []
var top := []      # guests on the top floor
var out := []      # guests outside
var walkers := []
var early: Node3D
var panes := []
var omnis := []
var Dj: GDScript
var pulse := []    # coloured party lights
var wob := []
var door: Node
var white := ColorRect.new()

func build() -> void:
	dir = "A"
	make_house()
	Dj = load("res://scripts/props/dj.gd")
	for x: Node in house.find_children("*", "", true, false):
		if x.get_script() != null and x.get_script().resource_path.ends_with("party_room.gd"):
			x.set_process(false)
			(x as Node3D).reparent(house.groups["L2"])
	collect.call_deferred()
	more()

func collect() -> void:
	for l: Node in house.find_children("*", "OmniLight3D", true, false) + house.find_children("*", "SpotLight3D", true, false):
		if l.get_parent() == house: continue
		omnis.append([l, (l as Light3D).light_energy, (house.groups["L0"] as Node).is_ancestor_of(l), (house.groups["L1"] as Node).is_ancestor_of(l), (house.groups["L2"] as Node).is_ancestor_of(l)])

func more() -> void:
	for x: Node in house.find_children("*", "", true, false):
		if x.get("leaf") != null and x.get("centre") != null and (x.get("centre") as Vector3).distance_to(Vector3(0, 1, 10.875)) < 0.8: door = x
	print("door ", door)
	var R := RandomNumberGenerator.new()
	R.seed = 11
	var tm: GDScript = load("res://scripts/character/templates.gd")
	# the top floor is dancing before there is a roof
	for i in 11:
		var p: Vector3 = [Vector3(2.4, 6.02, 11.0), Vector3(3.1, 6.02, 12.4), Vector3(2.3, 6.02, 13.6), Vector3(6.0, 6.02, 12.8), Vector3(9.0, 6.02, 12.3), Vector3(11.0, 6.02, 12.8), Vector3(7.4, 6.02, 12.0), Vector3(13.2, 6.02, 12.4), Vector3(5.0, 6.02, 3.0), Vector3(3.0, 6.02, 2.0), Vector3(8.0, 6.02, 9.0)][i]
		var c := person(tm.random_guest(R), p, R.randf() * TAU, house.groups["L2"])
		c.set_dance(3 + i % 3)
		top.append(c)
	# bathroom + roomful downstairs
	for q: Array in [["L1", Vector3(9.5, 3.0, 12.0)], ["L1", Vector3(5.5, 3.0, 2.0)], ["L0", Vector3(10.0, 0.0, 12.0)], ["L0", Vector3(8.0, 0.0, 7.6)], ["L1", Vector3(15.5, 3.0, 9.0)]]:
		person(tm.random_guest(R), q[1], R.randf() * TAU, house.groups[q[0]]).set_dance(3)
	early = person(mates("Juan"), Vector3(-3.4, 0, 14.6), 2.2)
	give(early)
	var spots := [Vector3(-4.9, 0, 12.4), Vector3(-1.6, 0, 16.6), Vector3(-4.8, 0, 9.4), Vector3(-2.6, 0, 17.4), Vector3(3.2, 0, 17.2), Vector3(4.2, 0, 17.9), Vector3(-5.0, 0, 15.9)]
	for i in spots.size():
		var c := person(tm.random_guest(R), spots[i], R.randf() * TAU)
		if i % 2 == 0: give(c)
		out.append(c)
	for x: float in [-4.2, -2.2]:   # on the garage roof
		var c := person(tm.random_guest(R), Vector3(x, 3.1 if false else 2.85, 3.6 + x * 0.3), 0.4)
		out.append(c)
	var w: Dictionary = tm.random_guest(R)
	for i in 3:
		var c := person(w, Vector3.ZERO, 0)
		give(c)
		walkers.append(c)
	# windows that flash with the music
	for q: Array in [[Vector3(10.2, 1.65, 14.80), Vector2(1.7, 1.2), 0], [Vector3(15.6, 1.65, 14.80), Vector2(1.7, 1.2), 1], [Vector3(10.2, 4.65, 14.80), Vector2(1.7, 1.2), 1],
			[Vector3(15.6, 4.65, 14.80), Vector2(1.7, 1.2), 0], [Vector3(10.2, 7.65, 14.95), Vector2(1.75, 1.25), 2], [Vector3(0.0, 4.85, 11.4), Vector2(1.15, 0.65), 1], [Vector3(0.0, 1.85, 13.5), Vector2(0.85, 0.65), 0]]:
		var m := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = q[1]
		m.mesh = qm
		var mt := StandardMaterial3D.new()
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mt.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = mt
		m.position = q[0]
		if (q[0] as Vector3).x < 1.0: m.rotation.y = -PI / 2
		house.add_child(m)
		var l := OmniLight3D.new()   # the glow in front of the window
		l.omni_range = 6.5 if q[2] == 2 else 4.0
		l.position = (q[0] as Vector3) + (Vector3(-0.9, 0, 0) if (q[0] as Vector3).x < 1.0 else Vector3(0, 0, 1.4))
		house.add_child(l)
		panes.append([m, mt, l, q[2]])
	# dust of every landing
	ring(Vector3(-0.3, 0.1, -1.9), Vector3(18.3, 0.1, 15.2), T.L0[1], 40, 1.3, 3.8, 1)
	ring(Vector3(-0.2, 3.0, -1.8), Vector3(18.2, 3.0, 15.0), T.L1[1], 34, 1.0, 3.0, 2)
	ring(Vector3(-5.8, 0.1, -4.5), Vector3(0.0, 0.1, 6.6), T.garage[1], 14, 0.8, 2.4, 3)
	ring(Vector3(-0.2, 6.0, -1.8), Vector3(18.2, 6.0, 15.0), T.L2[1], 34, 1.0, 3.0, 4)
	ring(Vector3(-1.0, 6.0, -2.2), Vector3(19.0, 6.0, 15.4), T.roof[1], 44, 1.45, 4.6, 5)
	ring(Vector3(-0.3, 0.1, -1.9), Vector3(18.3, 0.1, 15.2), T.roof[1] + 0.06, 26, 0.8, 3.0, 6)
	for i in 6: puff(Vector3(7.9, 13.6, 4.2), Vector3(cos(i * 1.05), 0.6, sin(i * 1.05)) * 1.6, 0.4, T.chimney[0] + 0.02, 0.5, Color(0.45, 0.25, 0.2))
	hits = [[T.L0[1], 0.5], [T.L1[1], 0.4], [T.garage[1], 0.2], [T.L2[1], 0.4], [T.roof[1], 0.85]]
	var cl := CanvasLayer.new()
	cl.layer = 9
	white.set_anchors_preset(Control.PRESET_FULL_RECT)
	white.color = Color(1.0, 0.86, 0.6, 0)
	cl.add_child(white)
	vp.add_child(cl)
	DirAccess.make_dir_recursive_absolute(OUT + "A")
	at(0.0)

func mixc(a: Color, b: Color, k: float) -> Color: return a.lerp(b, clampf(k, 0, 1))

func at(t: float) -> void:
	var h := maxf(0.0, t - BUILD)          # in the party
	var e := maxf(0.0, t - BUILD - LOOP)   # the finish
	var beat := h * 2.0
	var kick := exp(-fposmod(beat, 1.0) * 3.2) if h > 0.0 and e < 0.3 else 0.0
	# evening -> night
	var night := smoothstep(0.6, 4.6, t)
	var blue := smoothstep(0.0, 0.55, night) * (1.0 - smoothstep(0.55, 1.0, night))
	sky.set_shader_parameter("top_color", mixc(Color(0.20, 0.32, 0.60), Color(0.008, 0.012, 0.04), night))
	sky.set_shader_parameter("horizon_color", mixc(Color(1.0, 0.72, 0.45), Color(0.05, 0.075, 0.15), night))
	sky.set_shader_parameter("glow_color", mixc(Color(1.0, 0.36, 0.10), Color(0.28, 0.14, 0.07), night))
	sky.set_shader_parameter("star_density", 0.2 * smoothstep(0.6, 1.0, night))
	sun.light_color = mixc(mixc(Color(1.0, 0.88, 0.70), Color(1.0, 0.58, 0.40), night * 2.0), Color(0.62, 0.74, 1.0), smoothstep(0.45, 0.75, night))
	sun.light_energy = lerpf(1.25, 0.42, smoothstep(0.1, 0.62, night))
	sun.rotation_degrees = Vector3(lerpf(-46, -18, minf(night * 1.8, 1.0)) if night < 0.6 else -48.0, lerpf(-62, -38, night), 0)
	env.ambient_light_color = mixc(Color(0.55, 0.58, 0.72), Color(0.36, 0.42, 0.62), night)
	env.ambient_light_energy = lerpf(1.0, 0.85, night)
	env.fog_light_color = mixc(Color(0.72, 0.56, 0.48), Color(0.06, 0.08, 0.14), night)
	# the pieces
	for g: String in T:
		var d := drop(t, T[g][0], T[g][1], 26.0 if g != "roof" else 24.0, {"roof": 0.55, "chimney": 0.0, "garage": 0.0}.get(g, 0.32))
		var sq: float = d[1]
		var p := Vector3(0, d[0], 0)
		if g == "garage":   # slides in from the back garden and bumps into the wall
			var u := clampf((t - T[g][0]) / (T[g][1] - T[g][0]), 0, 1)
			p = Vector3(-14.0 * (1.0 - u * u) , 0, 0) if u < 1.0 else Vector3(-0.35 * sin(minf((t - T[g][1]) / 0.2, 1.0) * PI), 0, 0)
			sq = 1.0
		elif g == "chimney":   # pops out of the roof
			var u: float = (t - T[g][0]) / 0.45
			var k := 0.0 if u <= 0.0 else 1.0 - exp(-u * 5.0) * cos(u * 13.0)
			p = Vector3(0, -3.4 * (1.0 - k), 0)
			sq = 1.0
		house.groups[g].visible = t > T[g][0]
		# what is below is pressed down when something lands on it
		var press := 0.0
		for o: String in T:
			if o in ["L1", "L2", "roof"] and T[o][1] > T[g][1] and g != "chimney" and g != "garage":
				var s: float = t - T[o][1]
				if s >= 0.0: press += (0.07 if o == "roof" else 0.05) * exp(-s * 7.0) * cos(s * 22.0)
		if t > T[g][1]: sq -= press
		if g != "garage" and h > 0.0: sq *= 1.0 - 0.042 * kick * (1.0 if e <= 0.0 else 0.0)
		wob.append(0)
		var low := 0.0      # a squashed floor takes the ones above down with it
		if g != "garage" and g != "L0" and t > T[g][1]:
			var under: float = {"L1": 3.0, "L2": 6.0, "roof": 6.0, "chimney": 13.0}[g]
			low = under * (press + (0.042 * kick if h > 0.0 and e <= 0.0 else 0.0)) * 0.9
		shift(g, p - Vector3(0, low, 0), sq)
	# lamps: floor after floor
	var on := Vector3(flick(t, 4.35), flick(t, 4.55), 1.0)
	if t < 2.0: on.x = 0.0
	lamps(Vector3(maxf(on.x, 0.0), on.y, lerpf(0.5, 1.0, night) if t < T.roof[1] else 0.0))
	for l: Array in omnis:
		var k: float = on.x if l[2] else (on.y if l[3] else lerpf(0.6, 1.0, night) * (1.0 if t < T.roof[1] else 0.0))
		(l[0] as Light3D).light_energy = float(l[1]) * k
	var A := Color(1.0, 0.12, 0.5)
	var B := Color(0.05, 0.6, 1.0)
	# the window lights reach the picture one step late (as in the film of 2026-12-25)
	var tl := t - 1.0 / 48.0
	var hl := maxf(0.0, tl - BUILD)
	beat = hl * 2.0
	kick = exp(-fposmod(beat, 1.0) * 3.2) if hl > 0.0 and maxf(0.0, tl - BUILD - LOOP) < 0.3 else 0.0
	for p: Array in panes:
		var party := flick(tl, 5.0)
		var c := A if (int(beat) + int(p[3])) % 2 == 0 else B
		if int(beat) % 8 >= 4: c = [Color(1.0, 0.55, 0.05), Color(0.55, 0.2, 1.0)][(int(beat) + int(p[3])) % 2]
		var a := (0.25 + 0.6 * kick) * (1.0 if p[3] == 2 else 0.75) * party
		(p[1] as StandardMaterial3D).albedo_color = Color(c, a)
		(p[2] as OmniLight3D).light_color = c
		(p[2] as OmniLight3D).light_energy = (0.9 + 3.6 * kick) * party * (1.6 if p[3] == 2 else 0.8)
	var lb := t * 2.0
	Dj.club_sync(Vector3(0.9, 0.02, 0.25), Vector3(0.0, 0.35, 0.9), fposmod(lb, 64.0), exp(-fposmod(lb, 1.0) * 2.6), 1.0, int(lb / 4.0) % 4)
	# people
	var hop := 0.0
	for q: Array in hits:
		var s: float = t - q[0] - 0.03
		if s > 0.0 and s < 0.42: hop = maxf(hop, 4.0 * s / 0.42 * (1.0 - s / 0.42) * (q[1] as float) * 1.1)
	early.position = Vector3(-3.4, hop, 14.6)
	early.rotation.y = lerp_angle(2.35, 0.2, smoothstep(4.6, 5.2, t))
	if t > 5.0 and early.dance_level == 0: early.set_dance(5)
	for i in out.size():
		var c: Node3D = out[i]
		var from := 4.75 + 0.09 * i
		c.visible = t > from
		if c.visible and c.dance_level == 0: c.set_dance(3 + i % 3)
		var s := clampf((t - from) / 0.3, 0.0, 1.0)
		c.scale = Vector3.ONE * (0.01 + 0.99 * (1.0 - pow(1.0 - s, 3.0)) * (1.0 + 0.25 * sin(s * PI)))
	for i in walkers.size():   # from the street to the door; every 4 s the next one is where this one was
		var c: Node3D = walkers[i]
		var s := h - LOOP * (i - 1) if h > 0.0 else -99.0
		s = h + LOOP * (1 - i)
		c.visible = h > 0.0 and s >= 0.0 and s < 7.6
		var a := Vector3(-1.9, 0, 21.0)
		var b := Vector3(-1.7, 0, 11.2)
		var u := s / 7.0
		c.position = a.lerp(b, minf(u, 1.0)) if u < 1.0 else b.lerp(Vector3(-0.2, 0, 10.9), (s - 7.0) / 0.6)
		c.rotation.y = PI if u < 1.0 else PI / 2
		c.anim_speed = 1.4
	if door != null:
		var op := 0.0
		if h > 0.0: op = smoothstep(2.0, 2.4, h) * (1.0 - smoothstep(3.6, 3.95, h))
		if e > 0.0: op = smoothstep(0.05, 0.4, e)
		door_to(op)
	dust_tone = mixc(Color(1.0, 0.92, 0.84), Color(0.42, 0.46, 0.62), night)
	puffs(t)
	# camera: a little push in while it is built, a dive to the door at the end
	var slow := smoothstep(1.5, 4.8, t)
	var from_ := F0.lerp(Vector3(-17.0, 16.5, 34.5), slow)
	var look_ := LA.lerp(Vector3(6.2, 4.6, 7.0), slow)
	var fov := 38.0
	from_ += shake(t, hits) * 0.45
	white.color.a = 0.0
	if e > 0.0:
		var u := clampf(e / END, 0, 1)
		var k := u * u * (1.6 - 0.6 * u)
		var p0 := from_
		var p1 := Vector3(-9.5, 5.5, 17.0)
		var p2 := Vector3(-1.2, 1.5, 10.95)
		from_ = p0.lerp(p1, k).lerp(p1.lerp(p2, k), k)
		look_ = look_.lerp(Vector3(1.5, 1.3, 10.9), smoothstep(0.0, 0.55, u))
		fov = lerpf(38.0, 62.0, k)
		white.color.a = smoothstep(0.72, 0.98, u)
	look(from_, look_, fov)

var _door_t := -1.0
func door_to(k: float) -> void:
	if absf(k - _door_t) < 0.001: return
	_door_t = k
	(door.leaf as Node3D).rotation.y = k * 1.5 * float(door.sign_)

func flick(t: float, a: float) -> float:   # a lamp that comes on with a stutter
	var s := t - a
	if s < 0.0: return 0.0
	if s < 0.06: return 1.0
	if s < 0.13: return 0.15
	return 1.0

func step() -> bool:
	var total := BUILD + LOOP + END
	var t := (f - 1) / 48.0 - 0.5
	at(maxf(t, 0.0))
	if t < 0.0: return false
	if t >= total: return true
	if (f - 1) % SUB == 0:
		var k := (f - 1 - 24) / SUB
		var ev := int(args.get("every", "1"))
		if k % ev == 0: save("%sA/%03d.png" % [OUT, k])
	return false
