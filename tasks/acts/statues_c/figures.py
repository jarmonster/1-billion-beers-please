# The nine statues of scripts/props/statues_c.gd. usage: python figures.py guanyin_4 ... (see README lines in bake.sh)
import sys
from sculpt import *

C = {"gold": (1.0, .74, .2), "gold_l": (1.0, .88, .45), "gold_d": (.72, .47, .1), "gold_dd": (.45, .28, .07), "white": (1.0, .98, .94), "marble_d": (.76, .8, .85),
	"blue": (.14, .3, .82), "blue_d": (.08, .17, .5), "red": (.82, .08, .06), "pink": (.95, .42, .58), "pink_l": (1.0, .74, .8), "wood": (.33, .17, .08), "black": (.06, .05, .06),
	"skin": (.95, .72, .55), "hair": (.42, .22, .1), "beer": (.95, .55, .04), "grey": (.55, .55, .58), "dress": (1.0, .32, .55), "dress_l": (1.0, .6, .74), "stone": (.13, .12, .14), "stone_l": (.22, .21, .24), "eye": (.2, .1, .06)}
C.update(arm_gold=(.86, .6, .15), arm_gold_d=(.7, .45, .1), arm_gold_l=C["gold_l"])

# ---- shared parts
def head(s, at, R, B=np.eye(3), skin="skin", hair="hair", style="short", brow="eye", lips="red", eyes="shut", neck=None, face_w=3.0):
	at = A(*at); L = lambda *p: at + B @ (A(*p) * R); e = lambda c, r, X=np.eye(3): ell(L(*c), A(*r) * R, B @ X)
	s.tag, old = "head", s.tag
	s.put(skin, e((0, .14, -.06), (.84, .9, .94)), 0)
	s.put(skin, e((0, -.42, .16), (.6, .58, .64)), .45 * R)                                        # jaw
	s.put(skin, e((0, -.84, .5), (.22, .16, .2)), .25 * R)                                         # chin
	s.put(skin, tube([L(0, .16, .8), L(0, -.05, .93), L(0, -.22, 1.03)], A(.09, .11, .15) * R), .14 * R)   # nose
	for x in (-1, 1):
		s.put(skin, e((x * .42, -.18, .58), (.26, .22, .24)), .25 * R)                              # cheek
		s.cut(skin, e((x * .33, .06, 1.04), (.24, .12, .2)), .2 * R)                                # socket
		s.put(skin, e((x * .84, -.08, -.02), (.12, .26, .17), rot(z=-x * 8)), .08 * R)              # ear
		if eyes == "shut":   # a lowered lid: a dark bow
			d = both(e((x * .34, .0, .85), (.23, .15, .4)), less(ALL, e((x * .34, .085, .85), (.27, .15, .5)), .3), .3)
		else: d = e((x * .33, .05, .85), (.13, .15, .4))
		s.paint(brow, d, [skin])
		s.paint(brow, both(e((x * .36, .22, .85), (.26, .14, .4), rot(z=-x * 6)), less(ALL, e((x * .36, .15, .85), (.3, .14, .5), rot(z=-x * 6)), .3), .3), [skin])
	s.put(skin, e((0, -.47, .74), (.2, .1, .14)), .12 * R)
	s.paint(lips, e((0, -.47, .85), (.21, .085, .3)), [skin])
	s.fine(e((0, -.1, .75), (.75, .8, .5)), face_w)
	for x in (-1, 1): s.fine(e((x * .34, .1, .85), (.34, .36, .4)), face_w * 8)
	s.fine(e((0, -.47, .85), (.26, .13, .3)), face_w * 8)
	s.tag = "hair"
	if hair:
		face = e((0, -.3, .85), (.7, .86, .8))
		if style == "short":
			s.put(hair, less(less(e((0, .22, -.12), (.94, .96, .98)), face, .12 * R), side(L(0, -.42, -.2), B @ unit((0, 1, .45))), .1 * R), 0)
		elif style == "bun":   # combed up under the crown
			s.put(hair, less(less(e((0, .2, -.13), (.93, .95, .98)), e((0, -.32, .85), (.72, .88, .8)), .12 * R), side(L(0, -.5, -.2), B @ unit((0, 1, .6))), .1 * R), 0)
			s.put(hair, e((0, 1.22, -.2), (.36, .36, .36)), .35 * R)
	s.tag = old
	if neck: s.put(skin, neck, .3 * R)

def praying(s, x_sh, sh, elbow, wrist, arm, hand, r=(10.5, 9.5, 8.6, 7.5, 5.2), tip=34, lean=0, k=5, size=1.0, cuff=None):
	for x in (-1, 1):
		m = lambda p: A(x * p[0], p[1], p[2]); s0, e, w = m(sh), m(elbow), m(wrist)
		s.put(arm, tube([s0, (s0 + e) / 2 + A(x * 2.5, 0, 0), e, (e + w) / 2, w], r), k)
		u = rot(x=lean) @ A(0, 1, 0); f = rot(x=lean) @ A(0, 0, 1); c = A(x * 2.6, 0, 0)
		s.tag = "hands"; b = A(0, wrist[1] + 1, wrist[2])
		s.put(hand, tube([w, b + c * 1.6 + u * 4], [4.8 * size, 4.4 * size], n=2), 3)
		s.put(hand, ell(b + c + u * 11 * size, (3.4 * size, 11 * size, 6.4 * size), rot(x=lean)), 2.5)                 # palm
		for i, (o, l) in enumerate([(-4.4, .82), (-1.5, .98), (1.5, 1.0), (4.4, .9)]):                                   # fingers
			s.put(hand, cap(b + c + u * 12 * size + f * o * size, b + c * .6 + u * tip * l * size + f * o * .7 * size, 2.5 * size, 1.9 * size), 1.6)
		s.put(hand, tube([b + c + u * 7 * size - f * 5 * size, b + c * .9 + u * 14 * size - f * 9.0 * size, b + c * .6 + u * 21 * size - f * 8.6 * size], A(2.6, 2.4, 1.9) * size), 1.6)
		s.tag = None

def mug(s, at, side_=1, B=np.eye(3), k=1.0, handle=True):   # at = middle of the glass
	at = A(*at); up = B @ A(0, 1, 0); x = B @ A(side_, 0, 0)
	s.put("beer", disc(at - up * 1, 8.6 * k, 11.5 * k, up, 1.2), 0)
	s.put("foam", disc(at - up * 12 * k, 9.4 * k, 2.2 * k, up, 1.0), 0)
	s.put("foam", disc(at + up * 11.5 * k, 10.0 * k, 3.4 * k, up, 2.4), 0)
	s.put("foam", ell(at + up * 14.5 * k, (7.5 * k, 4 * k, 7.5 * k), B), 3)
	if handle: s.put("foam", tube([at + x * 7 * k + up * 7 * k, at + x * 14.5 * k + up * 6.5 * k, at + x * 16 * k, at + x * 14 * k - up * 7 * k, at + x * 7 * k - up * 7.5 * k], 2.2 * k), 1.5)

# One arm of the fan, bent like a petal, with an open hand; hold: a mug in it
def fan_arm(s, mat, c, end, bend, r=5.0, hand=1.0, hold=None, hand_mat=None):
	c, end = A(*c), A(*end); d = unit(end - c); p = np.cross(d, A(0, 0, 1)) * bend; hm = hand_mat or mat; L = np.linalg.norm(end - c)
	mid = c + d * L * .55 + p; s.put(mat, tube([c, c + d * L * .28 + p * .7, mid, end], [r * 1.1, r * 1.05, r * .95, r * .68], n=3), 3.5)
	u = unit(end - mid); w = np.cross(u, A(0, 0, 1))
	if hold is None:
		B = np.stack([w, u, np.cross(w, u)], 1)
		s.put(hm, ell(end + u * 5 * hand, A(5.6, 7, 3.5) * hand, B), 2.5)
		s.put(hm, tube([end + u * 6 * hand, end + u * 11 * hand, end + u * 16 * hand], A(5.4, 4.9, 3.6) * hand, flat=(np.cross(w, u), .6), n=2), 2); s.fine(ell(end + u * 9 * hand, 15 * hand), 3)
		t = 1 if bend < 0 else -1
		s.put(hm, tube([end + u * 1 * hand, end + u * 4 * hand + w * t * 6 * hand, end + u * 9.5 * hand + w * t * 9.5 * hand], A(3, 2.9, 2.3) * hand, n=2), 1.5)
	else: grip(s, hm, end, hold)

def grip(s, hm, end, hold, B=np.eye(3)):   # palm behind the glass, thumb and fingers round it; hold = the side of the handle
	end = A(*end); L = lambda *p: end + B @ A(*p); mug(s, L(0, 6, 15.5), hold, B); s.put(hm, ell(L(0, 5, 2.5), (6.5, 7.5, 4.2), B), 3)
	for y in (1.5, 8): s.put(hm, tube([L(0, y, 3), L(-hold * 8.5, y, 7), L(-hold * 11.3, y - .3, 15), L(-hold * 7, y - .6, 24)], [3.4, 3.3, 3.2, 2.8]), 1.2)
	s.put(hm, tube([L(0, 2, 3), L(hold * 8.5, 2, 8), L(hold * 10.6, 4, 17)], [2.8, 2.6, 2.2]), 1.2)

def lotus(s, y, rx, rz, h, n=10, w=17.0, rows=(("pink", 1.0, 0.0, 0.0, 1.0), ("pink_l", .82, .5, .45, 1.1)), pod="gold_d", pod_r=.72):
	s.tag = "lotus"
	s.put(pod, loft([[y - 4, 0, 0, rx * .5, rz * .5], [y + h * .35, 0, 0, rx * .6, rz * .6], [y + h * .95, 0, 0, rx * pod_r, rz * pod_r]], rnd=3), 0)
	for mat, k, turn, lift, tall in rows:
		for i in range(n):
			a = 2 * np.pi * (i + turn) / n; o = A(np.sin(a), 0, np.cos(a)); q = A(rx, 0, rz)
			root = o * q * .5 * k + A(0, y - 3 + h * lift * .35, 0); tip = o * q * k + A(0, y + h * tall * (.72 + lift * .5), 0)
			out = unit(o * A(1, 0, 1) - A(0, .55, 0)); s.put(mat, petal(root, tip, out, w * (.6 + .4 * k), 7.5, 2.1), 1.0)
	s.tag = None

def crown(s, at, R, B=np.eye(3), mat="gold", jewel="red", n=5, spread=62, h=1.35, y=.62):   # band with leaves, the tallest in front
	at = A(*at); L = lambda *p: at + B @ (A(*p) * R); s.tag = "crown"
	s.put(mat, torus(L(0, y, -.1), .88 * R, .1 * R, B @ unit((0, 1, .18)), flat=1.7), 1)
	for i in range(n):
		q = i - (n - 1) / 2; a = np.radians(q * spread); o = A(np.sin(a), 0, np.cos(a)); hh = h * (1 - .17 * abs(q))
		root = L(*(o * .86 + A(0, y + .02 + .12 * (o[2] * -1), -.1))); tip = root + B @ (A(o[0] * .32, hh, o[2] * .22) * R)
		s.put(mat, petal(root, tip, B @ o, .3 * R, .1 * R, .1 * R, 0.0, .8), 1.5)
	s.put(jewel, ell(L(0, y + .28, .92), A(.16, .2, .12) * R, B), 0); s.tag = None

def plinth_box(y=52, base="wood", top="gold_d", plate="gold_l", w=100, d=80, step=(88, 68)):
	return [(base, flat_box((0, 19, 0), (w, 19, d), 3)), (top, flat_box((0, 38 + (y - 37) / 2 - .5, 0), (step[0], (y - 37) / 2 + .5, step[1]), 2.5)), (plate, flat_box((0, 19, d + 1), (50, 11, 2.5), 1.5))]

# ---- Guanyin
SEAT = [[92, 0, -2, 40, 31], [104, 0, -2, 39, 29], [118, 0, -1, 34, 25], [132, 0, 0, 30.5, 21.5], [148, 0, 1, 31, 21.5], [166, 0, 2, 35, 23.5], [182, 0, 1.5, 38, 22.5], [194, 0, 0, 36, 18.5], [201, 0, -1, 26, 14], [207, 0, -1, 13, 11]]

def cross_legs(s, mat, y=104, z=0):
	for x, up in ((-1, 0), (1, 5)):
		s.put(mat, tube([(x * 15, y + 2, z - 4), (x * 42, y + 3, z + 10), (x * 64, y, z + 24)], [21, 17.5, 14]), 8)
		s.put(mat, tube([(x * 64, y, z + 24), (x * 38, y - 1 + up, z + 43), (x * 6, y - 2 + up * 1.4, z + 49), (-x * 16, y - 2 + up * 1.6, z + 46)], [14, 11.5, 9.5, 7.5]), 4 if up else 8)
	s.put(mat, ell((0, y - 6, z + 14), (60, 12, 40)), 10)

def guanyin_4():
	s = Sculpt(); g, l = "gold", "gold_l"
	lotus(s, 54, 88, 76, 40)
	s.put(g, loft(SEAT), 0); torso = s.f[g].copy(); cross_legs(s, g, 106); body = s.f[g].copy()
	s.coat("red", torso, 2.6, both(box((0, 128, 0), (60, 20, 60)), slab((0, 129, 0), (0, 1, .1), 6)))                                 # sash, its end falls over the shins
	s.coat("red", body, 2.4, box((0, 108, 45), (10.5, 26, 40), r=2))
	s.coat(l, torso, 2.2, both(box((0, 160, 0), (60, 44, 40)), slab((0, 163, 0), (.72, .69, 0), 7)))                                  # shawl from the left shoulder
	s.coat("red", torso, 2.2, both(both(less(ell((0, 192, 10), (22, 30, 60)), ell((0, 196, 10), (16.5, 24.5, 70)), .5), side((0, 199, 0), (0, 1, 0))), side((0, 0, 0), (0, 0, -1))))
	praying(s, 0, (36, 188, 0), (51, 150, 16), (8, 160, 45), g, l)
	s.tag = "front"
	c = A(0, 206, -26); s.tag = "fan"
	s.put("arm_gold_d", ell((0, 196, -22), (27, 30, 13)), 0)
	for i in range(17):
		a = np.radians(-24 + 228 * i / 16); d = A(np.cos(a), np.sin(a), 0); e = A(d[0] * 96, d[1] * 134, 0); x = 1 if d[0] > .01 else -1
		s.put("arm_gold_d", ell(c, 1), 0) if i == 0 else None; fan_arm(s, "arm_gold_d", c + A(0, 0, -11) + e * .1, c + A(0, 0, -13) + e, 5 * x * (abs(d[0]) > .05), 5.0, 1.0, hand_mat="arm_gold_l")
	for i in range(12):
		a = np.radians(-14 + 208 * i / 11); d = A(np.cos(a), np.sin(a), 0); e = A(d[0] * 76, d[1] * 98, 0); x = 1 if d[0] > 0 else -1
		hold = x if i in (2, 9, 11) else None
		fan_arm(s, "arm_gold", c + e * .1, c + A(0, 0, -1) + e, 5 * x, 5.0, 1.0, hold)
	s.tag = None
	H, R = A(0, 239, 9), 25.0
	head(s, H, R, skin=l, hair="black", style="bun", face_w=5, neck=cap((0, 200, -1), (0, 221, 4), 10.5, 9.5))
	crown(s, H, R)
	s.fine(box((0, 75, 0), (120, 25, 100)), .4) if 0 else None
	s.gap("fan", "head"); s.gap("fan", "hands"); s.gap("fan", "lotus"); s.gap("fan", "crown"); s.gap("hands", "head")
	finish("statue_guanyin_4", s, {**C, "foam": C["white"]}, plinth_box(), 3900, 52.3)

def arm(s, mat, hand, sh, el, wr, r=(10.5, 9.5, 8.6, 7.5, 5.2), k=5):
	sh, el, wr = A(*sh), A(*el), A(*wr); x = np.sign(sh[0]); s.put(mat, tube([sh, (sh + el) / 2 + A(x * 2.5, 0, 0), el, (el + wr) / 2, wr], r), k)

def guanyin_5():   # sits at ease, one knee up, a beer in each hand; the fan runs up to a point, the throne has petals up and down
	s = Sculpt(); g, l = "gold", "gold_l"; s.tag = "lotus"
	s.put("gold_d", loft([[50, 0, 0, 60, 50], [66, 0, 0, 52, 44], [74, 0, 0, 55, 47], [92, 0, 0, 68, 58]], rnd=3), 0)
	for mat, ya, yb, r0, r1, turn, up in (("pink", 78, 55, .56, .98, 0, 1), ("pink_l", 72, 101, .52, .97, .5, -1)):
		for i in range(11):
			a = 2 * np.pi * (i + turn) / 11; o = A(np.sin(a), 0, np.cos(a)); q = A(92, 0, 80)
			s.put(mat, petal(o * q * r0 + A(0, ya, 0), o * q * r1 + A(0, yb, 0), unit(o + A(0, up * .8, 0)), 18, 7, 2.2), 1)
	s.tag = None; s.put(g, loft(SEAT), 0); torso = s.f[g].copy()
	s.put(g, tube([(15, 107, -4), (42, 107, 10), (64, 104, 22)], [21, 17.5, 14]), 8); s.put(g, tube([(64, 104, 22), (40, 101, 41), (12, 100, 48), (-6, 100, 48)], [14, 11.5, 9.5, 7.5]), 6)
	s.put(g, tube([(-15, 108, -2), (-34, 131, 12), (-47, 152, 22)], [21, 17, 13]), 8); s.put(g, tube([(-47, 152, 22), (-48, 128, 32), (-46, 104, 36)], [13, 11.5, 8]), 4)
	s.put(g, tube([(-46, 101, 34), (-46, 98, 46), (-45, 96, 58)], [8, 7, 5.5]), 3); s.put(g, ell((4, 99, 14), (56, 11, 38)), 9); body = s.f[g].copy()
	s.coat("red", torso, 2.6, both(box((0, 128, 0), (60, 20, 60)), slab((0, 129, 0), (0, 1, .1), 6)))
	s.coat("red", body, 2.4, box((6, 105, 45), (10.5, 24, 40), r=2))
	s.coat(l, torso, 2.2, both(box((0, 160, 0), (60, 44, 40)), slab((0, 163, 0), (-.72, .69, 0), 7)))
	s.coat("red", torso, 2.2, both(both(less(ell((0, 192, 10), (22, 26, 60)), ell((0, 196, 10), (16.5, 20.5, 70)), .5), side((0, 199, 0), (0, 1, 0))), side((0, 0, 0), (0, 0, -1))))
	arm(s, g, l, (-36, 188, 0), (-60, 170, 12), (-48, 170, 41)); s.tag = "hands"; grip(s, l, (-46, 172, 45), -1)
	s.tag = None; arm(s, g, l, (36, 188, 0), (55, 155, 14), (50, 188, 41)); s.tag = "hands"; grip(s, l, (49, 193, 44), 1); s.tag = None
	c = A(0, 204, -28); s.tag = "fan"; s.put("arm_gold_d", ell((0, 196, -23), (27, 30, 13)), 0)
	for i in range(15):
		a = np.radians(-24 + 228 * i / 14); d = A(np.cos(a), np.sin(a), 0); e = A(d[0] * 94, d[1] * (118 + 48 * max(0, d[1]) ** 5), 0); x = 1 if d[0] > .01 else -1
		fan_arm(s, "arm_gold_d", c + A(0, 0, -10) + e * .1, c + A(0, 0, -12) + e, -6 * x * (abs(d[0]) > .05), 5.4, 1.15, hand_mat="arm_gold_l")
	for i in range(12):
		a = np.radians(-10 + 200 * i / 11); d = A(np.cos(a), np.sin(a), 0); e = A(d[0] * 76, d[1] * (88 + 26 * max(0, d[1]) ** 5), 0); x = 1 if d[0] > 0 else -1
		fan_arm(s, "arm_gold", c + e * .1, c + A(0, 0, -1) + e, -5 * x, 5.4, 1.15, x if i in (3, 8) else None)
	s.tag = None; H, R, B = A(0, 239.4, 9.5), 25.0, rot(x=5, z=5)
	head(s, H, R, B, skin=l, hair="black", style="bun", face_w=5, neck=cap((0, 200, -1), (0, 221, 4), 10.5, 9.5)); crown(s, H, R, B, n=3, spread=52, h=1.5)
	for a, b in (("fan", "head"), ("fan", "hands"), ("fan", "lotus"), ("fan", "crown"), ("hands", "head"), ("hands", "lotus")): s.gap(a, b)
	P = [("wood", flat_prism(gon(8, 119, 98, 22.5), 0, 34, 3)), ("gold_d", flat_prism(gon(8, 106, 88, 22.5), 34, 52, 2.5)), ("gold_l", flat_box((0, 18, 91), (42, 10, 4), 1.5))]
	finish("statue_guanyin_5", s, {**C, "foam": C["white"]}, P, 3840, 52.3)

def guanyin_6():   # veiled, both hands round one big beer in the lap; a wheel of arms holding a golden hoop; deep lotus bowl
	s = Sculpt(); g, l = "gold", "gold_l"
	lotus(s, 54, 88, 76, 46, 9, 19, (("pink", 1.0, 0, .1, .72), ("pink_l", .92, .5, .5, .98)))
	s.put(g, loft([[y + 4, *r] for y, *r in SEAT]), 0); torso = s.f[g].copy(); cross_legs(s, g, 110); body = s.f[g].copy()
	s.coat("red", torso, 2.6, both(box((0, 160, 0), (60, 48, 40)), slab((0, 172, 0), (.6, .8, 0), 8)))
	for x in (-1, 1): arm(s, g, l, (x * 36, 192, 0), (x * 53, 154, 12), (x * 24, 140, 42))
	s.tag = "hands"; mug(s, (0, 145, 50), 1, k=1.45, handle=False); s.put("gold", torus((0, 131, 50), 13.2, 2.2, (0, 1, 0)), 0)
	for x in (-1, 1):
		w = A(x * 24, 140, 42); s.put(l, tube([w, (x * 18, 141, 49), (x * 14.5, 142, 58)], [5.4, 5.6, 5]), 2)
		for y in (134.5, 139.2, 143.9): s.put(l, tube([(x * 17, y + 1, 52), (x * 13.8, y, 62), (x * 5.0, y - 1, 66.0)], [3, 2.9, 2.5]), 1)
		s.put(l, tube([(x * 18, 143, 48), (x * 16.2, 150, 53), (x * 14.6, 156, 56)], [3.4, 3, 2.5]), 1.2)
	s.tag = None; c = A(0, 232, -37); s.tag = "fan"; s.put("arm_gold_d", ell((0, 200, -26), (27, 30, 14)), 0); s.put("arm_gold_d", ell(c, (24, 24, 8)), 8)
	s.put("gold", torus(c + A(0, 0, -2), 88, 3.6), 0)
	for i in range(22):
		a = 2 * np.pi * (i + .5) / 22; d = A(np.sin(a), np.cos(a), 0); far = i % 2 == 0
		if d[1] < -.72: continue
		if far: fan_arm(s, "arm_gold", c + d * 12, c + d * 97 + A(0, 0, 4), 4, 5.2, 1.1, hand_mat="arm_gold_l")
		else:
			e = c + d * 82 + A(0, 0, -1); x = 1 if d[0] > 0 else -1
			if i in (5, 15): fan_arm(s, "arm_gold", c + d * 12, c + d * 76 + A(0, -6, 6), 4, 5.2, 1.0, x)
			else:
				s.put("arm_gold", tube([c + d * 12, c + d * 45 + np.cross(d, A(0, 0, 1)) * 3, e], [5.4, 4.9, 3.9]), 3); s.put("arm_gold", ell(c + d * 88 + A(0, 0, -2), (7.4, 7.4, 6.2)), 2)   # a fist round the hoop
	s.tag = None; H, R, B = A(0, 243, 10), 24.5, rot(x=8)
	head(s, H, R, B, skin=l, hair="black", style="bun", face_w=5, neck=cap((0, 204, -1), (0, 225, 4), 10.5, 9.5)); crown(s, H, R, B, n=3, spread=48, h=1.05)
	s.tag = "veil"; o = lambda k, dy=0: loft([[196, 0, 0, 45 - k, 24 - k], [206, 0, 0, 41 - k, 23 - k], [218, 0, 0, 33 - k, 25 - k], [236, 0, 2, 32 - k, 30.5 - k], [254, 0, 2, 31.5 - k, 30.5 - k], [272 + dy, 0, 1, 26 - k, 26 - k], [286 + dy, 0, -1, 12 - k, 12 - k]], rnd=6)
	s.put("gold_l", less(less(o(0), o(3.6, -3), 1), both(side((0, 0, 9), (0, 0, -1)), box((0, 232, 40), (23, 47, 60), r=14)), 2), 0); s.tag = None
	for a, b in (("fan", "head"), ("fan", "hands"), ("fan", "lotus"), ("fan", "veil"), ("hands", "lotus"), ("veil", "head")): s.gap(a, b)
	P = [("gold_d", flat_prism(gon(20, 116, 97), 0, 12, 3)), ("wood", flat_prism(gon(20, 106, 89), 12, 42, 2)), ("gold_d", flat_prism(gon(20, 99, 84), 42, 52, 2.5)), ("gold_l", flat_box((0, 26.5, 87), (40, 9, 4), 1.5))]
	finish("statue_guanyin_6", s, {**C, "foam": C["white"]}, P, 3900, 52.3)

# ---- Saint
def open_hand(s, mat, wrist, u, n, size=1.0, spread=14, thumb=1, bend=0.0, k=2.5):   # u = where the fingers point, n = out of the palm
	wrist, B = A(*wrist), frame(u, n); L = lambda *p: wrist + B @ (A(*p) * size)
	s.put(mat, ell(L(0, 7, 0), A(5.6, 8, 2.8) * size, B), k)
	for i, l in enumerate((12, 14, 13.5, 11)):
		q = i - 1.5; a = np.radians(q * spread); d = A(np.sin(a), np.cos(a), 0)
		s.put(mat, tube([L(q * 2.6, 10, 0), L(q * 2.6 + d[0] * l * .5, 10 + d[1] * l * .5, bend * .3), L(q * 2.6 + d[0] * l * .95, 10 + d[1] * l * .95, bend)], A(2.3, 2.1, 1.6) * size), 1.4 * size)
	s.put(mat, tube([L(thumb * 3, 4, .5), L(thumb * 8, 8, 1.5), L(thumb * 10.5, 13, 2)], A(2.7, 2.4, 1.8) * size), 1.8 * size)

ROBE = [[46, 0, 4, 50, 40], [56, 0, 4, 47, 37], [90, 0, 3, 40, 31], [130, 0, 1, 33, 25], [158, 0, 0, 29, 21], [178, 0, 1, 31, 22.5], [205, 0, 2, 37, 24], [226, 0, 0, 40, 21], [240, 0, -1, 32, 16.5], [248, 0, -1, 17, 12.5], [254, 0, 0, 12.5, 11.5]]
def pleats(n, amp, y0, y1, turn=0.0, twist=0.0):   # folds, deeper towards y0
	def f(a, y):
		k = np.clip((y1 - y) / (y1 - y0), 0, 1); w = np.cos(n * (a + twist * k) + turn); return 1 + amp * k ** .8 * (w + .35 * np.cos((n // 2 + 1) * a + 1.3 + turn))
	return f

def rays(s, c, r0, n, long, short, mat, w=5.0, z=0.0, wavy=0.0, every=2, skip=None):
	for i in range(n):
		a = 2 * np.pi * i / n; d = A(np.sin(a), np.cos(a), 0); p = A(np.cos(a), -np.sin(a), 0); l = long if i % every == 0 else short
		if skip and skip(d): continue
		c = A(*c); b = c + d * r0 + A(0, 0, z)
		if wavy and i % every: s.put(mat, tube([b, b + d * l * .35 + p * wavy, b + d * l * .7 - p * wavy, b + d * l], [w, w * .85, w * .6, w * .25], flat=((0, 0, 1), .6)), 1.5)
		else: s.put(mat, cap(b, b + d * l, w, w * .16, flat=((0, 0, 1), .6)), 1.5)

def saint_4():
	s = Sculpt(); W = "white"
	s.put(W, loft(ROBE, pleats(12, .055, 50, 165)), 0); robe = s.f[W].copy()
	s.coat("gold", robe, 3.0, slab((0, 160, 0), (0, 1, 0), 5.5))
	for x, y in ((6, 96), (14, 108)): s.coat("gold", robe, 3.0, box((x, (y + 160) / 2, 40), (3.0, (160 - y) / 2, 30), r=1.5))
	praying(s, 0, (35, 226, 0), (44, 190, 17), (10, 203, 44), W, "skin", r=(12.5, 12, 11.5, 11, 9.5), tip=37, lean=8, size=1.12)
	M = [[52, 0, -6, 76, 50], [90, 0, -5, 73, 45], [140, 0, -3, 71, 40], [185, 0, 0, 71, 37], [212, 0, 0, 64, 33], [232, 0, -1, 49, 25], [245, 0, -2, 31, 20], [255, 0, -3, 21, 17.5]]
	gap = PchipInterpolator([50, 140, 200, 232, 256], [1.22, 1.12, 1.0, .78, .5]); fo = pleats(11, .06, 50, 225, .6)
	s.tag = "mantle"; s.put("blue", shell(M, 2.2, gap, fo), 0); s.tag = None
	s.paint("blue_d", less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), ["blue"]); s.fine(less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), .25)
	H, R, B = A(0, 286, 5), 26.0, rot(x=7)
	head(s, H, R, B, neck=cap((0, 246, -1), (0, 268, 1), 11.5, 10.5))
	s.fine(slab((0, 0, -40), (0, 0, 1), 11.5), 2.5); s.tag = "halo"; c = A(0, 304, -33)
	s.put("gold", torus(c, 48, 4.6), 0); s.put("gold", tube([c + A(0, -47, 0), (0, 248, -30), (0, 232, -25)], [4.4, 4.4, 5]), 3)
	rays(s, c, 50, 16, 30, 17, "gold_l", 5.2, skip=lambda d: d[1] < -.9); s.tag = None
	for a, b in (("halo", "head"), ("halo", "hair"), ("hands", "head"), ("hands", "mantle")): s.gap(a, b)
	finish("statue_saint_4", s, C, plinth_box(50, "grey", "marble_d", "gold", 100, 80), 3700, 50.3)

def hood(s, mat, H, R, B, thick=2.0, k=9, front=.62):   # a veil round the head, open round the face
	L = lambda *p: H + B @ (A(*p) * R)
	o = less(ell(L(0, .14, -.16), A(1.22, 1.24, 1.26) * R, B), ell(L(0, .1, -.12), A(1.22, 1.24, 1.26) * R - thick * 2, B), 1)
	s.put(mat, less(less(o, ell(L(0, -.16, 1.15), (.86 * R, 1.12 * R, 1.0 * R), B), 2), side(L(0, -1.0, 0), B @ A(0, 1, 0)), 2), k)

def saint_5():   # the mantle drawn over a bowed head, one side of it swept across the robe; halo a dish with flames
	s = Sculpt(); W = "white"
	s.put(W, loft(ROBE, pleats(9, .07, 50, 175, .4, .5)), 0); robe = s.f[W].copy()
	praying(s, 0, (35, 226, 0), (44, 192, 18), (10, 212, 45), W, "skin", r=(12.5, 12.5, 13, 13, 11), tip=36, lean=4, size=1.1)
	M = [[52, 0, -8, 72, 50], [90, 0, -6, 71, 45], [140, 0, -3, 71, 40], [185, 0, 0, 72, 38], [212, 0, 0, 66, 34], [232, 0, -1, 51, 28], [246, 0, -2, 35, 25], [258, 0, -4, 29, 25]]
	gap = PchipInterpolator([50, 110, 160, 200, 232, 258], [1.5, 1.25, 1.1, 1.0, .85, .75]); fo = pleats(9, .07, 50, 225, 2.2, .35)
	s.tag = "mantle"; s.put("blue", shell(M, 2.3, gap, fo), 0)
	H, R, B = A(0, 284, 7), 25.0, rot(x=13)
	hood(s, "blue", H, R, B, 2.0); s.tag = None
	s.paint("blue_d", less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), ["blue"]); s.fine(less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), .25)
	s.coat("blue", robe, 4.2, both(both(box((8, 125, 40), (62, 60, 60), r=3), slab((0, 128, 0), (.62, .78, 0), 17)), slab((0, 0, 40), (0, 0, 1), 44)), rnd=3)   # the swept part
	s.coat("gold", robe, 5.4, both(box((8, 125, 45), (50, 62, 50), r=3), slab((-10.5, 114.8, 0), (.62, .78, 0), 3.4))); s.fine(both(box((8, 125, 45), (60, 75, 60)), slab((-10.5, 114.8, 0), (.62, .78, 0), 6)), 4)
	head(s, H, R, B, hair=None, neck=cap((0, 246, -1), (0, 264, 3), 11.5, 10.5))
	s.put("hair", less(ell(H + B @ (A(0, .16, -.1) * R), A(.95, .97, .97) * R, B), ell(H + B @ (A(0, -.3, .85) * R), A(.72, .84, .8) * R, B), 2), 0)
	s.fine(slab((0, 0, -40), (0, 0, 1), 11.5), 2.5); s.tag = "halo"; c = A(0, 306, -43)
	s.put("gold", disc(c, 44, 2.6, (0, 0, 1)), 0); s.put("gold_l", torus(c, 44, 4.4), 0); s.put("gold", tube([c + A(0, -40, 0), (0, 250, -38), (0, 226, -30)], [5, 4.6, 5]), 3)
	rays(s, c, 46, 16, 32, 26, "gold_l", 5.6, wavy=3.4, skip=lambda d: d[1] < -.9); s.tag = None
	for a, b in (("halo", "head"), ("halo", "mantle"), ("hands", "head"), ("hands", "mantle")): s.gap(a, b)
	P = [("marble_d", flat_prism(gon(20, 100, 84), 0, 34, 3)), ("blue", flat_prism(gon(20, 90, 75), 33, 40)), ("white", flat_prism(gon(20, 94, 79), 40, 50, 2.5)), ("gold", flat_box((0, 17, 82), (40, 10, 4), 1.5))]
	finish("statue_saint_5", s, C, P, 3700, 50.3)

def saint_6():   # long hair and a beard, looking up; the mantle clasped in front and spread; halo a double ring with a star of long rays
	s = Sculpt(); W = "white"
	s.put(W, loft(ROBE, pleats(16, .045, 50, 150)), 0); robe = s.f[W].copy()
	s.coat("gold", robe, 3.4, slab((0, 158, 0), (0, 1, 0), 7)); s.coat("gold", robe, 2.8, both(box((0, 105, 40), (9, 62, 40), r=1.5), side((0, 158, 0), (0, 1, 0)))); s.fine(box((0, 105, 40), (13, 62, 40)), 4)
	praying(s, 0, (35, 226, 0), (44, 192, 14), (11, 200, 42), W, "skin", r=(12.5, 12, 11.5, 11, 9.5), tip=36, lean=-6, size=1.12)
	M = [[52, 0, -10, 84, 50], [90, 0, -8, 77, 44], [140, 0, -5, 74, 41], [185, 0, -1, 72, 37], [212, 0, 0, 65, 33], [232, 0, -1, 49, 25], [245, 0, -2, 31, 20], [256, 0, -3, 23, 18.5]]
	gap = PchipInterpolator([50, 140, 200, 226, 240, 256], [1.3, 1.2, 1.0, .75, .16, .5]); fo = pleats(13, .06, 50, 225, 0, 0)
	s.tag = "mantle"; s.put("blue", shell(M, 2.2, gap, fo), 0); s.tag = None
	s.paint("blue_d", less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), ["blue"]); s.fine(less(loft(M, fo, grow=-2.7), loft(ROBE, grow=8)), .25); s.coat("gold", "blue", 1.8, less(slab((0, 57.5, 0), (0, 1, 0), 3.8), loft(M, fo, grow=-1.5), .5)); s.fine(slab((0, 57.5, 0), (0, 1, 0), 9), 3)
	s.put("gold_l", ell((0, 239, 19.5), (7.5, 7.5, 4)), 0)
	H, R, B = A(0, 288, 4), 25.0, rot(x=-12); L = lambda *p: H + B @ (A(*p) * R)
	head(s, H, R, B, eyes="open", neck=cap((0, 246, -1), (0, 268, 1), 11.5, 10.5)); s.tag = "hair"
	s.put("hair", less(tube([L(0, .3, -.5), L(0, -.5, -.62), L(0, -1.25, -.5)], A(.62, .8, .62) * R, flat=((0, 0, 1), .6)), ell(L(0, -.3, .75), A(.72, 1.1, .8) * R, B), 2), 5)
	for x in (-1, 1): s.put("hair", tube([L(x * .72, .35, .05), L(x * .92, -.3, -.02), L(x * .86, -.95, .05), L(x * .68, -1.4, .3)], A(.24, .28, .3, .16) * R), 4)
	s.put("hair", less(ell(L(0, -.78, .42), A(.6, .62, .6) * R, B), ell(L(0, -.2, .95), A(.52, .5, .7) * R, B), 2), 2); s.tag = None
	s.fine(slab((0, 0, -40), (0, 0, 1), 11.5), 2.5); s.tag = "halo"; c = A(0, 306, -36)
	s.put("gold", torus(c, 40, 3.8), 0); s.put("gold", torus(c, 53, 3.4), 0); s.put("gold", tube([c + A(0, -54, 0), (0, 240, -31), (0, 226, -27)], [4.4, 4.4, 5]), 3)
	rays(s, c, 40, 24, 48, 13, "gold_l", 5.0, every=3, skip=lambda d: d[1] < -.8); s.tag = None
	for a, b in (("halo", "head"), ("halo", "hair"), ("hands", "head"), ("hands", "mantle"), ("hands", "hair")): s.gap(a, b)
	P = [("blue_d", flat_prism(gon(8, 116, 96, 22.5), 0, 16, 3)), ("marble_d", flat_prism(gon(8, 104, 86, 22.5), 16, 40, 3)), ("white", flat_prism(gon(8, 95, 78, 22.5), 40, 50, 2.5)), ("gold", flat_box((0, 27, 79), (36, 8, 4), 1.5))]
	finish("statue_saint_6", s, C, P, 3700, 50.3)

# ---- The big lift
C.update(shirt=C["gold"], trousers=(.62, .4, .09), man_skin=C["gold_l"], her_skin=C["gold_l"], man_hair=C["gold_dd"], her_hair=(.6, .36, .08), shoe=(.3, .18, .05))

# feet / knees / hips: left (x > 0) and right; hands: where the palms press upwards
def man(s, hip=(0, 146, 0), chest=(0, 0), feet=((25, 0), (-25, 0)), knees=((20, 100, 5), (-20, 100, 5)), toes=(25, -25), palms=((26, 319, 2), (-26, 319, 2)), elbows=((41, 268, 10), (-41, 268, 10)), y0=50, face=rot(x=-14), vest=False, palm_n=None, head_at=None):
	hx, hy, hz = hip; cx, cz = chest
	T = [[hy - 8, hx, hz, 22, 16.5], [hy + 8, hx, hz, 21, 15.5], [hy + 30, hx + cx * .35, hz + cz * .35, 19.5, 14], [hy + 50, hx + cx * .7, hz + cz * .7 + 1, 24.5, 16], [hy + 68, hx + cx, hz + cz + 1, 29, 16.5], [hy + 82, hx + cx, hz + cz, 28, 14], [hy + 92, hx + cx, hz + cz - 1, 17, 11], [hy + 98, hx + cx, hz + cz - 1, 9.5, 9]]
	s.put("shirt", loft(T), 0); N = A(hx + cx, hy + 94, hz + cz)
	for x, p, e in zip((1, -1), palms, elbows):
		p, e = A(*p), A(*e); sh = A(hx + cx + x * 24, hy + 76, hz + cz - 1); up = palm_n[(1 - x) // 2] if palm_n else A(0, 1, 0)
		s.put("shirt", tube([sh, sh * .45 + e * .55 + A(x * 2, 0, -1), e], [11.5, 9.8, 8.6]), 7)
		w = p - A(*up) * 4 - A(0, 5, 0) if palm_n else p - A(0, 6, 0)
		s.put("shirt", tube([e, e * .55 + w * .45 + A(x * 1, 0, 1), e * .3 + w * .7], [8.6, 8.2, 7.0]), 4)
		s.put("man_skin", tube([e * .3 + w * .7 + A(x * .3, 0, .4), w], [5.6, 4.9], n=2), 1)
	base = s.f["shirt"].copy()
	for x, f, k, t in zip((1, -1), feet, knees, toes):
		a = A(f[0], y0 + 13, f[1]); k = A(*k); h = A(hx + x * 10.5, hy + 2, hz)
		s.put("trousers", tube([h, h * .5 + k * .5 + A(x * 1.5, 0, 2), k, k * .5 + a * .5 - A(0, 0, 1), a - A(0, 5, 0)], [15.5, 13.6, 10.8, 9.6, 9.8]), 5)
		B = rot(y=t); s.put("shoe", tube([a + A(0, -6, 0) - B[:, 2] * 5, a + A(0, -8, 0) + B[:, 2] * 7, a + A(0, -9.5, 0) + B[:, 2] * 24], [7.8, 7.4, 5.6]), 2)
	s.put("trousers", loft([[hy - 14, hx, hz, 19, 14], [hy, hx, hz, 23.5, 17.5], [hy + 9, hx, hz, 23, 17]]), 5)
	s.coat("shoe", base, 3.4, slab((0, hy + 10, 0), (0, 1, 0), 3.4))
	V = lambda k: both(side(N + A(0, -34, 0), (k, -1, 0)), side(N + A(0, -34, 0), (-k, -1, 0)), .3)
	s.paint("man_skin", both(V(2.4), side(N, (0, 0, -1))), ["shirt"])                              # open collar
	if vest: s.coat("trousers", base, 2.4, both(less(box(N + A(0, -44, 0), (60, 42, 60)), both(V(1.5), side(N, (0, 0, -1)))), box(N + A(0, -44, 0), (24.5, 60, 60), r=8)))
	H = A(*(head_at or N + A(0, 23, 5))); s.tag = "his head"
	head(s, H, 17.5, face, skin="man_skin", hair="man_hair", eyes="open", lips="gold_d", neck=cap(N + A(0, -4, 0), H - A(0, 10, 3), 8.5, 8)); s.tag = None
	return N

FLY = np.stack([A(0, 0, -1), A(1, 0, 0), A(0, -1, 0)], 1)   # body along +x, belly down
# line: rows of her body [x, height, half width, half thickness]; legs / arms: points; skirt: rows of the same kind
def woman(s, line, arms, legs, head_at, face, skirt, fold, hair, y=340, end=None, cover=None):
	cover = cover or skirt[0][0]
	rows = [[x, 0, -(h - y), w, t] for x, h, w, t in line]; s.tag = "her"
	s.put("her_skin", loft(rows, R=FLY, t=(0, y, 0)), 0); body = s.f["her_skin"].copy(); xs = [r[0] for r in line]; I = PchipInterpolator(xs, [r[1] for r in line])
	for z in (-1, 1): s.put("her_skin", ell((xs[-3] - 3, I(xs[-3]) - 8, z * 7.5), (9, 8, 8)), 6)
	bust = s.f["her_skin"].copy()
	for z, a in zip((1, -1), arms): s.put("her_skin", tube([A(*p) for p in a], [7.2, 6.2, 5.4, 4.8, 3.8][:len(a)]), 6)
	for l in legs: s.put("her_skin", tube([A(*p) for p in l], [13.5, 11.5, 8.8, 7.6, 5.2, 4.8, 2.6][:len(l)]), 5)
	bust_legs = s.f["her_skin"].copy()
	head(s, head_at, 16.5, face, skin="her_skin", hair="her_hair", neck=cap((xs[-1] - 3, I(xs[-1]), 0), A(*head_at) - face @ A(0, 9, 5), 6.8, 6.4)); s.tag = "her hair"
	for h, r in hair: s.put("her_hair", tube(h, r), 5)
	s.tag = "dress"
	s.coat("dress", bust, 2.0, both(box((xs[-3] - 40, y, 0), (47, 70, 40), r=2), slab((0, 0, 0), (0, 0, 1), 60)))
	sk = [[x, 0, -(h - y), w, t] for x, h, w, t in skirt]; s.put("dress", loft(sk, fold, R=FLY, t=(0, y, 0), rnd=3), 6)
	if end: s.cut("dress", end, 3)
	s.coat("dress", bust_legs, 2.4, box((cover / 2 + 3, y, 0), (-cover / 2 + 5, 70, 40), r=2), 6)
	s.coat("dress_l", "dress", 1.4, slab((xs[2] + 13, I(xs[2] + 13), 0), (1, .12, 0), 4.5)); s.tag = None
	s.paint("dress_l", both(loft(sk, fold, R=FLY, t=(0, y, 0), grow=-3.5, rnd=.5), side((skirt[0][0] + 14, 0, 0), (1, 0, 0))), ["dress"]) if end else None

def palms(s, l, spread=16):   # flat hands under her, fingers outwards; or along her sides
	for i, (w, u, n, t) in enumerate(l): s.tag = "his hand %d" % i; open_hand(s, "man_skin", w, u, n, .92, spread, t, k=2)
	s.tag = None

LINE = [(-22, 336, 17, 12), (-10, 338, 20.5, 15), (4, 339, 20, 14), (20, 341, 15.5, 11.5), (38, 347, 18, 13), (50, 353, 18.5, 12), (60, 359, 14, 9), (67, 364, 7.5, 7)]
def wings(x, y, lift, back, z=(17, 38, 58, 78, 90)): return [[(x - back * k, y + lift * k ** 1.3, q * a) for k, a in zip((0, .25, .5, .78, 1), z)] for q in (1, -1)]

DOWN = lambda d: (np.eye(3), A(0, -d, 0))
def dance_4():
	s = Sculpt()
	man(s, hip=(9, 146, 0), palms=((36, 324, 0), (-13, 315, 0)), elbows=((52, 268, 8), (-34, 268, 8)), feet=((36, -2), (-17, 6)), knees=((30, 100, 4), (-11, 101, 9)))
	s.X = DOWN(7)
	legs = [[(-8, 338, z * 9), (-32, 338, z * 9.5), (-60, 339 + z, z * 9), (-78, 342 + z * 3, z * 8), (-98, 347 + z * 5, z * 7), (-106, 349 + z * 5, z * 7), (-116, 351 + z * 5, z * 6.5)] for z in (1, -1)]
	sk = [(-74, 326, 34, 27), (-60, 328, 32, 24), (-40, 333, 27, 19.5), (-22, 337, 23, 16.5), (-6, 338.5, 22, 16.5), (8, 339, 20.5, 14.5)]
	woman(s, LINE, wings(55, 357, 13, 27), legs, (86, 382, 0), rot(y=90) @ rot(x=-12), sk, pleats(9, .13, -74, -4, .3),
		[([(78, 393, 0), (62, 390, 0), (44, 383, 3), (26, 380, 5)], [9, 11, 8, 3.5])], end=ell((-90, 330, 0), (26, 20, 28)))
	s.X = None; palms(s, [((36, 321.5, -3), (.25, .2, 1), (-.33, 1, -.12), 1), ((-13, 311.8, -3), (-.25, .06, 1), (0, 1, -.06), -1)])
	for a, b in (("dress", "his head"), ("her", "his head"), ("his hand 0", "his head"), ("his hand 0", "dress"), ("his hand 1", "dress")): s.gap(a, b)
	finish("statue_dirtydancing_4", s, C, plinth_box(50, "stone", "stone_l", "gold", 112, 80, (94, 68)), 3700, 50.3)

def dance_5():   # as in the film: he stands under her hips and holds her waist from both sides; long flowing dress; the pair stands at an angle
	s = Sculpt(); G = rot(y=-38); O = A(4, 0, -4); s.X = (G @ rot(y=90), O)
	man(s, hip=(0, 146, -2), palms=((25, 322, 0), (-25, 322, 0)), elbows=((43, 268, 9), (-43, 268, 9)), feet=((17, 14), (-19, -16)), knees=((15, 101, 13), (-15, 99, -2)), toes=(12, -22), palm_n=((0, 1, 0), (0, 1, 0)), face=rot(x=-24))
	s.X = (G, O + A(0, -8, 0))
	line = [(-22, 338, 17, 12), (-10, 338, 20.5, 15), (4, 338, 20, 14), (20, 341, 15.5, 11.5), (36, 350, 18, 13), (46, 359, 18.5, 12), (54, 368, 14, 9), (59, 375, 7.5, 7)]
	legs = [[(-8, 338, z * 9), (-32, 340, z * 9), (-58, 344, z * 8), (-78, 349, z * 7), (-98, 355, z * 6), (-106, 357, z * 6), (-116, 359, z * 5.5)] for z in (1, -1)]
	sk = [(-92, 326, 36, 30), (-76, 326, 34, 30), (-54, 330, 30, 25), (-32, 335, 25, 19), (-10, 338, 22.5, 16.5), (6, 338, 20.5, 14.5)]
	arms = [[(48, 367, z * 17), (48, 376, z * 36), (42, 384, z * 52), (32, 391, z * 68), (26, 396, z * 78)] for z in (1, -1)]
	woman(s, line, arms, legs, (74, 387.5, 0), rot(y=90) @ rot(x=-6), sk, pleats(8, .15, -92, -10, .3, .4),
		[([(68, 394, 0), (52, 394.5, 0), (38, 388, 0), (24, 377, 0)], [9, 11, 8.5, 3.5])], end=ell((-108, 330, 0), (28, 23, 29)))
	s.X = (G @ rot(y=90), O); palms(s, [((x * 25.5, 318, 0), (-x * .1, 1, .12), (-x, 0, 0), -x) for x in (1, -1)], 11)
	s.X = None
	for a, b in (("dress", "his head"), ("her", "his head"), ("his hand 0", "his head"), ("his hand 0", "dress"), ("his hand 1", "dress")): s.gap(a, b)
	P = [("stone", flat_prism(gon(20, 110, 95), 0, 34, 3)), ("gold", flat_prism(gon(20, 98, 85), 34, 39)), ("stone_l", flat_prism(gon(20, 101, 87), 39, 50, 2.5)), ("gold", flat_box((0, 17, 93), (42, 10, 4), 1.5))]
	finish("statue_dirtydancing_5", s, C, P, 3700, 50.3)

def dance_6():   # he lunges in a waistcoat, she flies arms first with one knee bent, short skirt fanned out
	s = Sculpt()
	man(s, hip=(4, 129, 0), chest=(4, 0), palms=((37, 310, 0), (-10, 298, 0)), elbows=((54, 250, 9), (-32, 250, 9)), feet=((60, 2), (-58, -6)), knees=((50, 98, 14), (-29, 93, 1)), toes=(48, -38), vest=True)
	s.X = DOWN(24)
	line = [(-22, 340, 17, 12), (-10, 338, 20.5, 15), (4, 338, 20, 14), (20, 341, 15.5, 11.5), (36, 348, 18, 13), (47, 356, 18.5, 12), (56, 363, 14, 9), (62, 369, 7.5, 7)]
	legs = [[(-8, 338, 9), (-32, 341, 9.5), (-60, 346, 9), (-79, 350, 8), (-99, 356, 7), (-107, 358, 7), (-117, 360, 6.5)], [(-8, 338, -9), (-34, 341, -11), (-68, 348, -13), (-80, 363, -13), (-79, 386, -12), (-77, 393, -12), (-72, 404, -12)]]
	sk = [(-60, 338, 47, 36), (-50, 339, 43, 32), (-36, 340, 34, 25), (-20, 339, 26, 19), (-6, 338.5, 22.5, 16.5), (8, 338.5, 20.5, 14.5)]
	arms = [[(49, 363, z * 16), (68, 362, z * 25), (85, 365, z * 26), (102, 371, z * 22), (111, 375, z * 19)] for z in (1, -1)]
	woman(s, line, arms, legs, (76, 389, 0), rot(y=90) @ rot(x=-14), sk, pleats(11, .16, -60, -4, .3),
		[([(66, 402, 0), (52, 404, 0), (38, 397, 0), (26, 386, 0)], [9, 10.5, 8, 3.5])], end=ell((-74, 339, 0), (26, 31, 42)), cover=-46)
	s.X = None; palms(s, [((37, 307.6, -3), (.25, .2, 1), (-.42, 1, -.1), 1), ((-10, 294.8, -3), (-.25, .05, 1), (0, 1, -.05), -1)])
	for a, b in (("dress", "his head"), ("her", "his head"), ("his hand 0", "his head"), ("his hand 0", "dress"), ("his hand 1", "dress")): s.gap(a, b)
	finish("statue_dirtydancing_6", s, C, plinth_box(50, "trousers", "stone", "gold", 116, 80, (104, 70)), 3700, 50.3)

# ---- Joke trophies: the lazy bum and the death of the party. Small hard things (bricks, beers, the scythe) are closed solids of their own
J = {**C, "plaster": (.74, .67, .52), "brick": (.7, .25, .14), "brick_d": (.5, .17, .1), "tee": (.2, .6, .34), "jeans": (.2, .32, .62), "jhair": (.3, .15, .06), "sneaker": (.9, .9, .86),
	"alu": (.78, .8, .84), "can_r": (.85, .1, .08), "can_b": (.12, .36, .8), "can_g": (.9, .68, .12), "bottle": (.46, .22, .04), "glass": (.12, .46, .2), "label": (.96, .9, .7),
	"cup": (.9, .08, .1), "froth": (1.0, .97, .88), "core": (.28, .15, .05), "robe": (.23, .17, .3), "bone": (.96, .91, .76), "steel": (.72, .8, .86), "steel_d": (.42, .48, .56), "shaft": (.52, .3, .12), "rope": (.86, .66, .24)}

def solid(T):   # triangles of a closed part, turned so that they face outwards
	T = np.array(T, float); v = (T[:, 0] * np.cross(T[:, 1], T[:, 2])).sum(); return T if v > 0 else T[:, ::-1]

def lathe(prof, n, at, axis=(0, 1, 0), cols=None):   # prof = [(radius, height)] round the axis; cols = one colour per band
	at, B = A(*at), frame(axis, (0, 0, 1) if abs(unit(axis)[2]) < .9 else (0, 1, 0))
	R = [[at + B @ A(r * np.sin(a), h, r * np.cos(a)) for a in np.arange(n) * 2 * np.pi / n] for r, h in prof]; out = []
	for k in range(len(prof) - 1):
		T = []
		for i in range(n):
			j = (i + 1) % n
			if prof[k][0] > 0: T.append([R[k][i], R[k][j], R[k + 1][j]])
			if prof[k + 1][0] > 0: T.append([R[k][i], R[k + 1][j], R[k + 1][i]])
		out.append((cols[k], np.array(T)))
	return out

def can(at, axis, col, k=1.0, n=6):
	return lathe([(0, -17 * k), (11.5 * k, -15 * k), (11.5 * k, 14 * k), (0, 17 * k)], n, at, axis, ["alu", col, "alu"])
def bottle(at, axis, col="bottle", k=1.0, n=5, open_=False):   # at = middle of the body
	return lathe([(0, -18 * k), (10 * k, -18 * k), (10 * k, -8 * k), (10 * k, 6 * k), (4.6 * k, 19 * k), (4.6 * k, 34 * k), (0, 34 * k)], n, at, axis, [col, col, "label", col, col, "black" if open_ else "alu"])
def cup(at, axis, k=1.0, n=6, top="froth"):   # at = its bottom
	return lathe([(0, 0), (9 * k, 0), (14 * k, 31 * k), (0, 31 * k)], n, at, axis, ["cup", "cup", top])

# a heap of beers round a dark core: everything sits in the core, so nothing floats
def heap(c, rx, rz, top, zmin, seed=1):
	rng = np.random.default_rng(seed); cx, cz = c; y0 = 50.0; H = top - y0; out = []
	ring = lambda y: max(0.0, 1 - (y - y0) / H) ** 1.05
	out += lathe([(0, y0 - 2), (rx * .84, y0 - 2), (rx * .55, y0 + H * .3), (rx * .28, y0 + H * .58), (8, top - 28), (0, top - 18)], 9, (cx, 0, cz), cols=["core"] * 5) if rx == rz else [(n, (T - A(cx, 0, cz)) * A(1, 1, rz / rx) + A(cx, 0, cz)) for n, T in lathe([(0, y0 - 2), (rx * .84, y0 - 2), (rx * .55, y0 + H * .3), (rx * .28, y0 + H * .58), (8, top - 28), (0, top - 18)], 9, (cx, 0, cz), cols=["core"] * 5)]
	levels = int((H - 30) / 32) + 1; count = 0
	for l in range(levels):
		y = y0 + 11 + l * (H - 42) / max(1, levels - 1); q = ring(y - 10); n = max(2, int(round(2 * np.pi * q * (rx + rz) / 2 / 31)))
		for i in range(n):
			a = 2 * np.pi * (i + .5 * (l % 2) + rng.uniform(-.15, .15)) / n; o = A(np.sin(a), 0, np.cos(a)); p = A(cx, y + rng.uniform(-2, 3), cz) + o * A(rx, 0, rz) * q * .93
			if p[2] < zmin: continue
			t = A(np.cos(a), 0, -np.sin(a)); kind = (count * 5 + l) % 8; count += 1; col = ("can_r", "can_b", "can_g")[(count + l) % 3]; k = 1.12
			p[0] = np.clip(p[0], -103, 103); p[2] = min(p[2], 82)
			if kind in (0, 3):   # lying on its side
				ax = unit(t + o * rng.uniform(-.4, .8) + A(0, rng.uniform(-.3, .3), 0)); out += can(p, ax, col, k) if kind == 0 else bottle(p - ax * 6, ax, ("bottle", "glass")[count % 2], k)
			elif kind in (1, 4, 6): out += can(p + A(0, 4, 0), unit(o * rng.uniform(.1, .6) + t * rng.uniform(-.4, .4) + A(0, 1, 0)), col, k)
			elif kind in (2, 7): out += bottle(p + A(0, 7, 0), unit(o * rng.uniform(.1, .7) + t * rng.uniform(-.5, .5) + A(0, 1, 0)), ("bottle", "glass")[(count // 2) % 2], k)
			else: out += cup(p - A(0, 12, 0), unit(o * .5 + A(0, 1, 0)), k)
	out += bottle((cx, top - 22, cz), (.12, 1, .1), "glass", 1.05)
	return out

def wall(x0, x1, z0, z1, steps, bricks=()):   # a broken piece of wall facing +z: steps = heights of its columns; bricks = (x, y) where the plaster is off
	out = []; w = (x1 - x0) / len(steps)
	for i, h in enumerate(steps):
		out.append(("plaster", flat_box((x0 + w * (i + .5), (49 + h) / 2, (z0 + z1) / 2), (w / 2, (h - 49) / 2, (z1 - z0) / 2))))
		out.append(("brick_d" if i % 2 else "brick", flat_box((x0 + w * (i + .5) + (2 if i % 2 else -2), h + 5, (z0 + z1) / 2), (w * .4, 6, (z1 - z0) / 2 - 1.5), 1.5)))
	for i, (x, y) in enumerate(bricks): out.append(("brick_d" if i % 3 == 1 else "brick", flat_box((x, y, z1 + .2), (14, 6, 2.2), 1)))
	return out

def side_wall(x0, x1, z0, z1, steps, bricks=()):   # the same, facing +x
	turn = lambda T: solid(np.stack([T[..., 2], T[..., 1], T[..., 0]], -1))
	return [(n, turn(T)) for n, T in wall(z0, z1, x0, x1, steps, [(z, y) for z, y in bricks])]

def hand(s, at, u, n=(0, 0, 1), k=1.0, mat="skin"):
	at, B = A(*at), frame(u, n); L = lambda *p: at + B @ (A(*p) * k)
	s.put(mat, ell(L(0, 7, 0), A(7, 10, 4.6) * k, B), 3); s.put(mat, cap(L(5, 2, 1), L(10, 10, 2), 3.4 * k, 2.8 * k), 2)

# arms: (shoulder, elbow, wrist); legs: (knee, ankle, toe); the trunk goes from hip along `up`, its front to `front`
def dude(s, hip, up, front, arms, legs, head_at, B):
	hip, up = A(*hip), unit(up); M = frame(up, front); s.tag = "body"
	T = [[-10, 0, 0, 20, 15], [4, 0, 0, 23, 18], [24, 0, 4, 22, 20], [46, 0, 2, 23, 18], [66, 0, 0, 29, 18], [80, 0, 0, 25, 14], [90, 0, 0, 11, 10]]
	s.put("tee", loft(T, R=M, t=hip), 0); base = s.f["tee"].copy(); L = lambda *p: hip + M @ A(*p)
	for sh, el, wr in arms:
		sh, el, wr = A(*sh), A(*el), A(*wr)
		s.put("tee", tube([L(np.sign((M.T @ (sh - hip))[0]) * 14, 70, 0), sh, sh * .45 + el * .55], [13, 11, 9.6]), 5); s.put("skin", tube([sh * .5 + el * .5, el, wr], [8.4, 7.4, 5.6]), 2)
	s.coat("skin", base, 1.2, both(slab(L(0, 15, 0), up, 6.5), side(L(0, 0, 3), M[:, 2]))); s.coat("jeans", base, 2.8, slab(L(0, -2, 0), up, 11))
	for i, (kn, an, toe) in enumerate(legs):
		kn, an, toe = A(*kn), A(*an), A(*toe); h = L(11 if i == 0 else -11, 0, 0)
		s.put("jeans", tube([h, h * .5 + kn * .5, kn, kn * .5 + an * .5, an], [16, 13.6, 11.4, 10, 8.6]), 5)
		d = unit(toe - an); s.put("sneaker", tube([an - d * 2, an + d * 11, an + d * 23], [9.6, 9.8, 7.4]), 2)
	s.put("jeans", ell(L(0, -2, 0), (23, 16, 17), M), 5); s.tag = None
	H = A(*head_at); head(s, H, 27, B, hair="jhair", eyes="shut", lips="brick", neck=cap(L(0, 82, 0), H - B @ A(0, 8, 4), 11, 10), face_w=2.2)

def bum_1():   # sits slumped against the wall, head on one shoulder, a bottle in his lap hand; the mountain beside him is taller than he is
	s = Sculpt(lo=(-122, 42, -100)); B = rot(y=8, z=24) @ rot(x=14)
	dude(s, (-44, 66, -24), (-.04, 1, -.34), (0, .3, 1), [((-70, 131, -46), (-88, 88, -26), (-84, 60, 8)), ((-16, 132, -44), (-2, 94, -14), (-32, 90, 10))],
		[((-82, 98, 28), (-86, 62, 52), (-100, 78, 74)), ((-26, 66, 30), (-18, 61, 72), (-8, 82, 82))], (-52, 180, -36), B)
	hand(s, (-84, 60, 8), (.1, -.1, 1), (0, 1, 0)); hand(s, (-34, 88, 11), (-1, .2, .3))
	hard = wall(-106, 106, -90, -66, [196, 226, 236, 214, 246, 268, 240], [(-92, 178), (-66, 166), (-80, 118), (10, 206), (-8, 192), (-96, 76)])
	hard += bottle((-40, 104, 16), (-.2, 1, -.1), "glass", 1.0) + can((-66, 58, 40), (1, 0, .6), "can_r", .9) + heap((55, -6), 58, 64, 244, -64, 3)
	finish("statue_bum_1", s, J, plinth_box(50, "wood", "gold_d", "gold_l", 116, 96, (108, 92)) + hard, 3900, 50.3)

def bum_2():   # stretched out along the front with his head against an end wall, hands behind it, one leg over the other; the mountain behind him
	s = Sculpt(lo=(-122, 42, -100)); B = rot(y=22, z=28) @ rot(x=-6)
	dude(s, (6, 74, 46), (-.86, .5, -.02), (.4, .8, .45), [((-66, 118, 68), (-76, 156, 66), (-82, 160, 38)), ((-64, 124, 24), (-72, 166, 14), (-83, 164, 34))],
		[((48, 120, 52), (76, 66, 56), (94, 66, 72)), ((40, 102, 74), (64, 136, 66), (80, 152, 72))], (-66, 152, 42), B)
	hard = side_wall(-108, -90, -30, 82, [168, 196, 214, 186], [(62, 118), (40, 106), (8, 160), (64, 80)])
	hard += heap((30, -26), 80, 58, 260, -88, 5) + can((-28, 106, 66), (.1, 1, .2), "can_b", .95) + bottle((-82, 58, 74), (1, 0, -.25), "bottle") + cup((14, 50, 78), (.1, 1, 0), .9)
	finish("statue_bum_2", s, J, plinth_box(50, "stone_l", "marble_d", "gold", 116, 96, (110, 92)) + hard, 3900, 50.3)

def bum_3():   # flat on the floor with his legs up the wall, arms spread, a can on his belly; the mountain beside him
	s = Sculpt(lo=(-122, 42, -100)); B = rot(y=6, z=16) @ rot(x=-30)
	dude(s, (-22, 74, -34), (-.6, .02, .8), (0, 1, 0), [((-48, 72, 34), (-22, 60, 52), (6, 58, 62)), ((-80, 72, 8), (-90, 60, -20), (-82, 58, -46))],
		[((-36, 136, -52), (-44, 192, -55), (-40, 216, -50)), ((-66, 128, -38), (-46, 156, -46), (-26, 162, -34))], (-71, 82, 34), B)
	hand(s, (6, 57, 62), (1, 0, .3), (0, 1, 0)); hand(s, (-82, 57, -46), (.1, 0, -1), (0, 1, 0))
	hard = wall(-106, 106, -92, -66, [210, 244, 252, 232, 206, 230, 196], [(-82, 190), (-56, 178), (-90, 130), (-68, 110), (14, 214), (-2, 226)])
	hard += can((-34, 96, -13), (.15, 1, .1), "can_r") + bottle((18, 60, 66), (1, 0, .35), "glass") + heap((64, -4), 50, 64, 238, -64, 8)
	finish("statue_bum_3", s, J, plinth_box(50, "grey", "marble_d", "gold", 116, 96, (108, 92)) + hard, 3900, 50.3)

def blade(root, along, down, length, width, drop, th=7.0):   # a scythe blade: the back curves towards `down`, the edge below it
	root, a, d = A(*root), unit(along), unit(down); n = unit(np.cross(a, d)) * th / 2; t = np.linspace(0, 1, 9)
	back = [root + a * length * u + d * drop * u * u for u in t]; edge = [p + d * (width * (1 - u) ** .7 + 1.5) for p, u in zip(back, t)]; mid = [p * .55 + q * .45 for p, q in zip(back, edge)]; out = []
	quad = lambda p, q, r, z: [[p, q, r], [p, r, z]]
	for col, up, lo, thin in (("steel_d", back, mid, (1.0, 1.0)), ("steel", mid, edge, (1.0, .25))):
		T = []
		for i in range(len(t) - 1):
			P = [up[i] + n * thin[0], up[i + 1] + n * thin[0], lo[i + 1] + n * thin[1], lo[i] + n * thin[1]]; Q = [up[i] - n * thin[0], up[i + 1] - n * thin[0], lo[i + 1] - n * thin[1], lo[i] - n * thin[1]]
			T += quad(*P) + quad(*Q[::-1]) + quad(P[1], P[0], Q[0], Q[1]) + quad(P[3], P[2], Q[2], Q[3])
			if i == 0: T += quad(P[0], P[3], Q[3], Q[0])
			if i == len(t) - 2: T += quad(P[2], P[1], Q[1], Q[2])
		out.append((col, solid(T)))
	return out

def scythe(foot, head_, along, down, length=130, width=38, drop=34):
	foot, head_ = A(*foot), A(*head_); d = unit(head_ - foot); L = np.linalg.norm(head_ - foot)
	return (lathe([(0, 0), (6.2, 0), (6.2, L + 8), (0, L + 10)], 7, foot, d, ["shaft"] * 3) + lathe([(0, -9), (9, -9), (9, 9), (0, 9)], 7, head_ - d * 2, d, ["steel_d"] * 3)
		+ blade(head_ + unit(down) * -6, along, down, length, width, drop))

def skull(s, at, R, B):
	at = A(*at); L = lambda *p: at + B @ (A(*p) * R); e = lambda c, r, X=np.eye(3): ell(L(*c), A(*r) * R, B @ X); s.tag = "skull"
	s.put("bone", e((0, .2, -.08), (.86, .86, .9)), 0); s.put("bone", e((0, -.32, .34), (.6, .42, .5)), .2 * R)
	for x in (-1, 1): s.put("bone", e((x * .42, -.24, .52), (.26, .18, .26)), .15 * R)
	s.put("bone", e((0, -.76, .4), (.44, .24, .38)), .12 * R)
	for x in (-1, 1):
		s.cut("bone", e((x * .34, .04, .86), (.27, .25, .34)), .06 * R); s.paint("black", e((x * .34, .04, .8), (.31, .29, .45), rot(z=x * 14)), ["bone"])
	s.paint("black", e((0, -.31, .9), (.11, .16, .3)), ["bone"]); s.paint("black", e((0, -.66, .8), (.4, .055, .4)), ["bone"])
	for x in (-.22, 0, .22): s.paint("black", e((x, -.66, .8), (.035, .17, .4)), ["bone"])
	s.fine(e((0, -.2, .75), (.75, .8, .55)), 6); s.tag = None

def death_head(s, at, R=27.0, B=np.eye(3)):
	at = A(*at); s.tag = "hood"; hood(s, "robe", at, R * 1.04, B, 2.4, 8)
	s.put("robe", tube([at + B @ (A(0, .9, -.7) * R), at + B @ (A(0, .95, -1.35) * R), at + B @ (A(0, .35, -1.75) * R)], [R * .6, R * .34, 3]), 8); s.tag = None
	s.paint("black", ell(at + B @ (A(0, .12, -.1) * R), A(1.2, 1.22, 1.2) * R * 1.04 - 3.0, B), ["robe"])
	skull(s, at + B @ (A(0, -.04, .04) * R), R * .86, B)

def sleeve(s, sh, el, wr):
	sh, el, wr = A(*sh), A(*el), A(*wr); s.put("robe", tube([sh, el, el * .4 + wr * .6, wr - unit(wr - el) * 4], [15, 13, 14, 15.5]), 7)
	s.cut("robe", ell(wr - unit(wr - el) * 2, 10.5), 2); s.put("bone", tube([el * .3 + wr * .7, wr + unit(wr - el) * 3], [5, 4.4], n=2), 1)

def fist(s, p, d, k=1.0):   # bony fingers round a shaft or a neck
	p, d = A(*p), unit(d)
	for i in (-1, 0, 1): s.put("bone", torus(p + d * i * 5.6 * k, 7.4 * k, 2.9 * k, d), 1.2)

def death_1():   # tall and upright, the scythe at his side with the blade over his head; holds out an empty cup, upside down
	s = Sculpt(lo=(-122, 42, -100))
	R_ = [[46, 0, -4, 66, 50], [70, 0, -4, 52, 40], [120, 0, -4, 38, 30], [170, 0, -3, 32, 25], [215, 0, -2, 43, 27], [244, 0, -2, 38, 22], [262, 0, -3, 18, 15]]
	s.put("robe", loft(R_, pleats(9, .11, 50, 200, .4)), 0); base = s.f["robe"].copy()
	s.coat("rope", base, 3.4, slab((0, 172, 0), (.1, 1, 0), 5)); s.put("rope", tube([(8, 172, 24), (13, 146, 31), (12, 122, 34)], [4.4, 4, 5]), 2)
	death_head(s, (0, 286, 2), 29, rot(x=7, y=-4))
	sleeve(s, (32, 240, -2), (60, 196, 8), (67, 200, 36)); sleeve(s, (-32, 240, -2), (-60, 200, 10), (-56, 196, 54))
	c = A(-55, 196, 68); hand(s, (-56, 196, 54), (0, .1, 1), (0, 1, 0), 1.0, "bone"); s.put("bone", torus(c + A(0, 4, 0), 11.6, 3.0, (0, 1, 0)), 1.2)
	foot, top = A(70, 50, 44), A(70, 366, 40); fist(s, foot + (top - foot) * .478, top - foot)
	hard = cup(c + A(0, 22, 0), (0, -1, 0), 1.15, 8, "black") + scythe(foot, top, (-1, .02, -.05), (0, -1, 0), 150, 40, 30)
	finish("statue_death_1", s, J, plinth_box(50, "stone", "stone_l", "gold", 112, 94, (100, 86)) + hard, 3800, 50.3)

def death_2():   # head thrown back, shaking the last drop out of an empty bottle; the scythe planted beside him
	s = Sculpt(lo=(-122, 42, -100))
	R_ = [[46, -6, -6, 62, 52], [72, -6, -5, 48, 41], [125, -4, -2, 36, 30], [175, -2, -2, 31, 25], [215, 0, -6, 41, 28], [242, 0, -10, 36, 22], [260, 2, -12, 17, 15]]
	s.put("robe", loft(R_, pleats(8, .13, 50, 210, 1.6, .5)), 0); base = s.f["robe"].copy(); s.coat("rope", base, 3.4, slab((0, 170, 0), (-.1, 1, 0), 5))
	H, B = A(6, 282, -12), rot(y=68) @ rot(x=-30); death_head(s, H, 29, B)
	M = H + B @ A(0, -17, 27); ax = unit(A(-.82, -.57, -.05)); neck = M + A(12, 9, 1); mid = neck - ax * 30
	sleeve(s, (28, 236, -8), (80, 238, 0), tuple(mid + A(9, -12, 0))); fist(s, mid - ax * 4, ax, 1.4); s.put("bone", cap(mid + A(9, -12, 0), mid + A(6, -3, 0), 5, 5), 2)
	foot, top = A(-66, 50, 32), A(-80, 362, 2); sleeve(s, (-30, 236, -8), (-70, 196, -4), tuple(foot + (top - foot) * .52 + A(12, -2, -4))); fist(s, foot + (top - foot) * .52, top - foot)
	hard = bottle(tuple(mid), tuple(ax), "glass", 1.3, 8, True) + scythe(foot, top, (1, .0, -.1), (0, -1, 0), 100, 42, 36)
	finish("statue_death_2", s, J, [("grey", flat_prism(gon(8, 112, 95, 22.5), 0, 16, 3)), ("marble_d", flat_prism(gon(8, 102, 87, 22.5), 16, 40, 3)), ("grey", flat_prism(gon(8, 108, 92, 22.5), 40, 50, 2.5)), ("gold", flat_box((0, 27, 81), (38, 9, 4), 1.5))] + hard, 3800, 50.3)

def death_3():   # sits on the floor with his knees up, sulking into an empty cup; the scythe leans on his shoulder
	s = Sculpt(lo=(-122, 42, -100))
	s.put("robe", loft([[46, 0, 0, 70, 60], [64, 0, -2, 56, 48], [90, 0, -10, 40, 34], [130, 0, -14, 34, 28], [165, 0, -10, 43, 29], [190, 0, -10, 37, 23], [206, 0, -9, 18, 15]], pleats(10, .1, 50, 130, .2)), 0)
	for x in (-1, 1):
		s.put("robe", tube([(x * 20, 74, -8), (x * 38, 128, 38), (x * 42, 66, 58)], [24, 18, 16]), 9)
		s.put("bone", tube([(x * 42, 64, 60), (x * 45, 57, 74)], [7, 7]), 2); s.put("bone", ell((x * 46, 56, 78), (10, 6.5, 13)), 2)
		for i in (-1, 0, 1): s.put("bone", cap((x * 46 + i * 5, 55, 82), (x * 46 + i * 7.5, 54, 92), 3.2, 2.6), 1)
	death_head(s, (-2, 232, 4), 31, rot(x=22, z=-9))
	c = A(-4, 140, 62)
	for x in (-1, 1):
		sleeve(s, (x * 32, 180, -8), (x * 48, 136, 24), (x * 19, 138, 54)); s.put("bone", torus(c + A(x * 2, 2, 0), 12.4, 3.2, (0, 1, .25)), 1.2); s.put("bone", ell(c + A(x * 13, -2, -3), (6, 9, 7)), 2)
	foot, top = A(84, 50, 26), A(40, 340, -44)
	hard = cup(tuple(c - A(0, 17, 4)), (0, 1, .25), 1.15, 8, "black") + scythe(foot, top, (-1, .03, .18), (0, -1, 0), 140, 44, 38)
	finish("statue_death_3", s, J, plinth_box(50, "stone", "stone_l", "gold", 112, 96, (104, 90)) + hard, 3800, 50.3)

FIG = {k: v for k, v in globals().items() if k.split("_")[0] in ("guanyin", "saint", "dance", "bum", "death") and callable(v)}
if __name__ == "__main__":
	for a in sys.argv[1:] or list(FIG):
		t = time.time(); print(a); FIG[a](); print("  %.0f s" % (time.time() - t))
