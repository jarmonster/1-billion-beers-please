# Dance duet, look A "Lanes": the TV show shot from the front. My arrows run in from my side, the partner's from the other;
# at the two rings they have to be hit. What both hit fuses in the diamond in the middle, a single one drops out.
extends "res://scripts/minigames/dance.gd"

const Y := 40.0          # middle of the lanes
const RING := 42.0       # rings this far from the middle
const AHEAD := 4.0       # beats an arrow is on its way
const R := 12.0

var _lamp: OmniLight3D
var _zoom := 0.0

func _build() -> void:
	cam.fov = 48.0
	_lamp = OmniLight3D.new()
	_lamp.omni_range = 4.5
	_lamp.light_energy = 0.0
	_lamp.light_color = GOLD
	add_child(_lamp)
	_lamp.global_position = floor_at + Vector3(0, 1.6, -1.6)
	_look(0.0)

func _look(dt: float) -> void:
	_lamp.light_color = GOLD if flash(true) > 0.0 else Color(1.0, 0.86, 0.74)
	_lamp.light_energy = 0.7 + 2.2 * flash(true)
	_zoom = lerpf(_zoom, clampf(combo / 10.0, 0.0, 1.0), 1.0 - exp(-3.0 * dt))
	var a := 0.24 * sin(beat * PI / 16.0)      # slowly round the two, closer with the streak
	var r := lerpf(4.3, 3.7, _zoom)
	var at := floor_at + Vector3(0, 0, -0.3)
	cam.global_position = at + Vector3(sin(a) * r, 0.95 + 0.25 * _zoom, -cos(a) * r)
	cam.look_at(at + Vector3(0, 1.3, 0))
	cam.fov = 48.0 - 2.5 * flash(true, 0.3)
	cam.rotation.z += 0.03 * flash(false, 0.4) * sin(now() * 60.0)

func _hud() -> void:
	var view := Settings.picture(50)
	draw_rect(Rect2(view.position.x, Y - 16, view.size.x, 32), Color(0.02, 0.02, 0.05, 0.62))
	for y: float in [Y - 16, Y + 15]:
		draw_rect(Rect2(view.position.x, y, view.size.x, 1), Color(1, 1, 1, 0.35))
	var pulse := exp(-fposmod(beat, 1.0) * 3.0)
	_lane(0, pulse)
	_lane(1, pulse)
	_diamond(pulse)
	text(Vector2(6, 19), "YOU" if side == 0 else mate_name)
	text(Vector2(314, 19), mate_name if side == 0 else "YOU", 8, Color.WHITE, -1)
	clock_and_misses(Vector2(156, 17))
	for i in 2:
		var s := _sign(i)
		word(i, Vector2(160 + s * 98.0, Y + 28), 1)
	draw_verdict(Y + 31)
	announce(112.0, 184.0)

# -1: that dancer's lane is on the left. i: 0 me, 1 the partner
func _sign(i: int) -> float:
	return -1.0 if i == side else 1.0

func _lane(i: int, pulse: float) -> void:
	var s := _sign(i)
	var ring := Vector2(160 + s * RING, Y)
	draw_circle(ring, R + 2.5 + pulse, Color.BLACK)
	draw_arc(ring, R + 1.5 + pulse, 0, TAU, 20, Color(1, 1, 1, 0.55 + 0.45 * pulse), 2.0)
	for n in range(cues.size() - 1, -1, -1):
		var c: Dictionary = cues[n]
		var k: float = c.beat - beat
		if k > AHEAD + 0.4:
			continue
		var q: float = c.mine if i == 0 else c.mate
		var col: Color = COL[c.dir]
		if q < 0.0:
			_disc(Vector2(160 + s * (RING + maxf(k, -0.4) / AHEAD * (174 - RING)), Y), c.dir, col, 1.0)
			continue
		var age: float = now() - (c.mine_at if i == 0 else c.mate_at)
		var late: float = now() - c.done_at if c.done else -1.0
		if q > 0.0:
			if age < 0.25:
				draw_arc(ring, R + 2 + age * 50.0, 0, TAU, 20, Color(col, 1.0 - age * 4.0), 3.0)
			if late < 0.0 or (c.both and late < 0.1):   # on the way into the diamond
				_disc(ring.lerp(Vector2(160 + s * 7.0, Y), smoothstep(0.0, 0.16, age)), c.dir, col, 0.8)
			elif not c.both and late < 0.6:             # alone: thrown back, falls out
				_disc(Vector2(160 + s * (7.0 + late * 60.0), Y + 260.0 * late * late - 30.0 * late), c.dir, DIM, 0.85, 1.0 - late / 0.6)
		elif age < 0.5:
			var p := ring + Vector2(0, 200.0 * age * age)
			_disc(p, c.dir, Color(0.35, 0.1, 0.1), 1.0, 1.0 - age * 2.0)
			for d: float in [-1.0, 1.0]:
				draw_line(p + Vector2(-7, -7 * d), p + Vector2(7, 7 * d), Color(RED, 1.0 - age * 2.0), 3.0)

func _disc(at: Vector2, dir: String, col: Color, k: float, a := 1.0) -> void:
	draw_circle(at, (R + 1.0) * k, Color(0, 0, 0, a))
	draw_circle(at, R * k - 0.5, Color(col.darkened(0.25), a))
	arrow(at, dir, k, Color(1, 1, 1, a))

func _diamond(pulse: float) -> void:
	var m := Vector2(160, Y)
	var g := flash(true, 0.5)
	var bad := flash(false, 0.5)
	var r := 15.0 + pulse + 6.0 * g
	var col := GOLD if combo > 0 else Color(0.4, 0.4, 0.46)
	_rhomb(m, r + 2.0, Color.BLACK)
	_rhomb(m, r, col.lerp(Color.WHITE, g).lerp(RED, bad))
	_rhomb(m, r - 2.5, Color(0.1, 0.07, 0.02).lerp(GOLD, g))
	if g > 0.0:
		for j in 8:   # the spark of the two
			var d := Vector2.from_angle(j * PI / 4.0 + 0.4)
			draw_line(m + d * (14.0 + 22.0 * (1.0 - g)), m + d * (18.0 + 30.0 * (1.0 - g)), Color(GOLD, g), 2.0)
	if combo > 0:
		text(m + Vector2(0, 4), str(combo), 12 if combo < 10 else 10, Color.WHITE, 1)

func _rhomb(m: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([m + Vector2(0, -r), m + Vector2(r, 0), m + Vector2(0, r), m + Vector2(-r, 0)]), col)
