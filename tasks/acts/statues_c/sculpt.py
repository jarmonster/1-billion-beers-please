# Sculpting with distance fields: every colour is one field, parts melt together, the skin is cut out of all of them at once.
# So there is nothing inside a figure and nothing that sticks through. Millimetres, y up, front +z.
import ctypes, json, os, sys, time
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes

TMP = os.path.join(os.environ.get("TMPDIR", "/tmp"), "acts/statues_c")
LIB = ctypes.CDLL(os.path.join(TMP, "mesh.dylib"))
F = np.float32
A = lambda *v: np.array(v, dtype=float)
unit = lambda v: np.asarray(v, float) / (np.linalg.norm(v) + 1e-12)

def rot(x=0, y=0, z=0):
	x, y, z = np.radians([x, y, z])
	X = np.array([[1, 0, 0], [0, np.cos(x), -np.sin(x)], [0, np.sin(x), np.cos(x)]])
	Y = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]])
	Z = np.array([[np.cos(z), -np.sin(z), 0], [np.sin(z), np.cos(z), 0], [0, 0, 1]])
	return Y @ X @ Z

def frame(y, z):   # columns x, y, z: y along the first, z near the second
	y = unit(y); x = unit(np.cross(y, z)); return np.stack([x, y, np.cross(x, y)], 1)

def smin(a, b, k):
	if k <= 0: return np.minimum(a, b)
	h = np.maximum(k - np.abs(a - b), 0) / k
	return np.minimum(a, b) - h * h * k * 0.25
smax = lambda a, b, k: -smin(-a, -b, k)

# ---- shapes: (function of points, low corner, high corner)

def ell(c, r, R=None):
	c, r = A(*c), A(*np.broadcast_to(r, 3)); R = np.eye(3) if R is None else R
	def f(P):
		q = ((P - c) @ R); k0 = np.linalg.norm(q / r, axis=-1); k1 = np.linalg.norm(q / (r * r), axis=-1)
		return k0 * (k0 - 1) / np.maximum(k1, 1e-6)
	e = np.sqrt(((R * r) ** 2).sum(1)); return f, c - e, c + e

def tube(pts, rad, flat=None, n=6, spline=True):   # flat = (axis, factor): the section is squeezed along the axis
	pts = np.array(pts, float); rad = np.array(np.broadcast_to(rad, len(pts)), float)
	if spline and len(pts) > 2:
		t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]
		from scipy.interpolate import CubicSpline
		s = np.unique(np.concatenate([np.linspace(t[i], t[i + 1], n + 1) for i in range(len(t) - 1)]))
		rad = PchipInterpolator(t, rad)(s); pts = CubicSpline(t, pts)(s)
	ax, k = (unit(flat[0]), flat[1]) if flat else (None, 1.0)
	def f(P):
		out = None
		for a, b, ra, rb in zip(pts[:-1], pts[1:], rad[:-1], rad[1:]):
			ab = b - a; q = P - a; h = np.clip(q @ ab / max(ab @ ab, 1e-9), 0, 1); d = q - h[..., None] * ab
			if ax is not None: d = d + (d @ ax)[..., None] * ax * (1 / k - 1)
			v = np.linalg.norm(d, axis=-1) - (ra + (rb - ra) * h)
			if ax is not None: v = v * (0.5 + 0.5 * k)
			out = v if out is None else np.minimum(out, v)
		return out
	m = rad.max(); return f, pts.min(0) - m, pts.max(0) + m
cap = lambda a, b, ra, rb=None, flat=None: tube([a, b], [ra, ra if rb is None else rb], flat)

def box(c, half, R=None, r=1.0):
	c, half = A(*c), A(*half); R = np.eye(3) if R is None else R
	def f(P):
		q = np.abs((P - c) @ R) - (half - r); return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
	e = np.abs(R) @ half; return f, c - e, c + e

def disc(c, r, h, axis=(0, 1, 0), rnd=1.0, r2=None):   # cylinder or cone frustum, h = half height, r2 = top radius
	c, axis = A(*c), unit(axis); r2 = r if r2 is None else r2
	def f(P):
		q = P - c; y = q @ axis; s = np.linalg.norm(q - y[..., None] * axis, axis=-1)
		a = s - (r + (r2 - r) * (y / h * 0.5 + 0.5)) + rnd; b = np.abs(y) - h + rnd
		return np.hypot(np.maximum(a, 0), np.maximum(b, 0)) + np.minimum(np.maximum(a, b), 0) - rnd
	m = max(r, r2) + h; return f, c - m, c + m

def torus(c, R, r, axis=(0, 0, 1), flat=1.0, sx=1.0):   # flat: thickness along the axis; sx: stretched along local x
	c, B = A(*c), frame(axis, (0, 1, 0.01) if abs(unit(axis)[1]) < 0.9 else (0, 0, 1))
	def f(P):
		q = (P - c) @ B; return np.hypot(np.hypot(q[..., 0] / sx, q[..., 2]) - R, q[..., 1] / flat) - r
	m = (R + r) * max(1, sx) + 1; return f, c - m, c + m

# Body along local y: rows [y, centre x, centre z, half width, half depth]; fold(angle, y) scales the outline (angle 0 = +z, right = +x)
def loft(rows, fold=None, R=None, t=(0, 0, 0), rnd=2.0, grow=0.0, sq=2.0):
	rows = np.array(rows, float); y = rows[:, 0]; I = PchipInterpolator(y, rows[:, 1:]); R = np.eye(3) if R is None else R; t = A(*t)
	def f(P):
		q = (P - t) @ R; Y = q[..., 1]; v = I(np.clip(Y, y[0], y[-1])); X = q[..., 0] - v[..., 0]; Z = q[..., 2] - v[..., 1]
		a, b = v[..., 2] + grow, v[..., 3] + grow; s = np.hypot(X, Z) + 1e-6
		o = (np.abs(X / s / a) ** sq + np.abs(Z / s / b) ** sq) ** (-1 / sq)
		if fold: o = o * fold(np.arctan2(X, Z), Y)
		d = (s - o) * np.clip(np.minimum(a, b) / np.maximum(a, b) + 0.25, 0.4, 0.95)
		e = np.maximum(y[0] - grow - Y, Y - y[-1] - grow)
		return smax(d, e, rnd)
	m = rows[:, 3:].max() * 1.3 + grow; lo = A((rows[:, 1] - m).min(), y[0] - grow - 1, (rows[:, 2] - m).min()); hi = A((rows[:, 1] + m).max(), y[-1] + grow + 1, (rows[:, 2] + m).max())
	C = np.array([[x, yy, z] for x in (lo[0], hi[0]) for yy in (lo[1], hi[1]) for z in (lo[2], hi[2])]) @ R.T + t
	return f, C.min(0), C.max(0)

def shell(rows, thick, gap=None, fold=None, rnd=1.5, **k):   # a hollow loft: cloak. gap(y) = half opening angle in front
	g, lo, hi = loft(rows, fold, rnd=rnd, **k); rows = np.array(rows, float); I = PchipInterpolator(rows[:, 0], rows[:, 1:3])
	y0, y1 = rows[0, 0], rows[-1, 0]
	r_ = PchipInterpolator(rows[:, 0], rows[:, 3:].min(1))
	def f(P):
		Y = np.clip(P[..., 1], y0, y1); d = np.abs(g(P) + thick) - thick
		d = smax(d, np.maximum(y0 - P[..., 1], P[..., 1] - y1), rnd)
		if gap:
			c = I(Y); an = np.abs(np.arctan2(P[..., 0] - c[..., 0], P[..., 2] - c[..., 1])); s = np.hypot(P[..., 0] - c[..., 0], P[..., 2] - c[..., 1])
			d = smax(d, (gap(Y) - an) * np.minimum(s, r_(Y) * 1.4) , rnd)
		return d
	return f, lo, hi

def petal(root, tip, out, w, bow, thick=1.8, cup=0.012, point=0.6):   # a leaf from root to tip, bulging towards `out`
	root, tip = A(*root), A(*tip); L = np.linalg.norm(tip - root); B = frame(tip - root, out)
	pk = 0.5 / (0.5 + point)
	def f(P):
		q = (P - root) @ B; v = np.clip(q[..., 1] / L, 0, 1); W = w * (v / pk + 1e-6) ** 0.5 * ((1 - v) / (1 - pk) + 1e-6) ** point
		W = np.where(v < pk, np.maximum(W, w * 0.55), W)
		s = q[..., 2] - bow * 4 * v * (1 - v) + cup * q[..., 0] ** 2
		d = smax(np.abs(q[..., 0]) - W, np.abs(s) - thick, thick)
		return smax(d, np.maximum(-q[..., 1], q[..., 1] - L), 1.0) * 0.8
	m = w + abs(bow) + 3; return f, np.minimum(root, tip) - m, np.maximum(root, tip) + m

def both(a, b, k=1.0): return (lambda P: smax(a[0](P), b[0](P), k)), np.maximum(a[1], b[1]), np.minimum(a[2], b[2])
def less(a, b, k=1.0): return (lambda P: smax(a[0](P), -b[0](P), k)), a[1], a[2]
def slab(p, n, half):   # everything within `half` of a plane
	p, n = A(*p), unit(n); return (lambda P: np.abs((P - p) @ n) - half), A(-999, -999, -999), A(999, 999, 999)
def side(p, n):   # everything on the side the arrow comes from
	p, n = A(*p), unit(n); return (lambda P: (P - p) @ n), A(-999, -999, -999), A(999, 999, 999)
ALL = ((lambda P: np.full(P.shape[:-1], -99.0)), A(-999, -999, -999), A(999, 999, 999))

class Sculpt:
	def __init__(s, lo=(-122, 48, -100), hi=(122, 402, 100), h=1.25):
		s.lo, s.h = A(*lo), h; s.n = np.ceil((A(*hi) - s.lo) / h).astype(int) + 1; s.f = {}; s.paints = []; s.tags = {}; s.tag = None; s.weights = []; s.X = None
	def move(s, sh):   # everything put while s.X = (turn, shift) is set is turned and shifted
		if s.X is None: return sh
		f, lo, hi = sh; R, t = s.X
		if lo.min() < -900: return (lambda P: f((P - t) @ R)), lo, hi
		C = np.array([[x, y, z] for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]) @ R.T + t
		return (lambda P: f((P - t) @ R)), C.min(0), C.max(0)
	def _sub(s, lo, hi, pad):
		a = np.clip(np.floor((lo - pad - s.lo) / s.h).astype(int), 0, s.n); b = np.clip(np.ceil((hi + pad - s.lo) / s.h).astype(int) + 1, 0, s.n)
		return tuple(slice(i, j) for i, j in zip(a, b))
	def _pts(s, sl): return np.stack(np.meshgrid(*[s.lo[i] + s.h * np.arange(sl[i].start, sl[i].stop) for i in range(3)], indexing="ij"), -1)
	def field(s, m):
		if m not in s.f: s.f[m] = np.full(s.n, 60, F)
		return s.f[m]
	def put(s, mat, shape, k=4.0):
		f, lo, hi = s.move(shape); sl = s._sub(lo, hi, 10)
		d = f(s._pts(sl)).astype(F); a = s.field(mat); a[sl] = smin(a[sl], d, k)
		s._mark(sl, d)
	def cut(s, mat, shape, k=1.5):
		f, lo, hi = s.move(shape); sl = s._sub(lo, hi, 4); a = s.field(mat); a[sl] = smax(a[sl], -f(s._pts(sl)).astype(F), k)
	def coat(s, mat, base, thick, region, k=1.0, rnd=1.0):   # a layer that lies on another colour's skin
		f, lo, hi = s.move(region); sl = s._sub(np.maximum(lo, -900), np.minimum(hi, 900), 10); P = s._pts(sl)
		b = s.field(base)[sl] if isinstance(base, str) else base[sl]
		d = smax(b - thick, f(P).astype(F), rnd); a = s.field(mat); a[sl] = smin(a[sl], d, k); s._mark(sl, d)
	def _mark(s, sl, d):   # for gap()
		if s.tag:
			if s.tag not in s.tags: s.tags[s.tag] = np.full(s.n, 60, F)
			t = s.tags[s.tag]; t[sl] = np.minimum(t[sl], d)
	def paint(s, name, shape, on): s.paints.append((name, s.move(shape), on))   # colour only
	def fine(s, shape, w): s.weights.append((s.move(shape), w))                # more triangles in there
	def gap(s, a, b):
		m = np.maximum(s.tags[a], s.tags[b]).min() * 2; print("  gap %s / %s: %.1f mm%s" % (a, b, m, "  <<<<" if m < 0.6 else "")); return m
	def at(s, a, V): return map_coordinates(a, ((V - s.lo) / s.h).T, order=1, mode="nearest")
	# -> vertices, faces, label per face, names
	def skin(s, target, floor=None, cutoff=0.0):
		mats = list(s.f); al = np.minimum.reduce([s.f[m] for m in mats])
		e = min(al[0].min(), al[-1].min(), al[:, -1].min(), al[:, :, 0].min(), al[:, :, -1].min())
		if e < 0: print('  <<<< cut off at the edge of the space')
		if floor is not None:   # flat underside, hidden in the plinth
			y = s.lo[1] + s.h * np.arange(s.n[1]); al = np.maximum(al, (floor - y)[None, :, None].astype(F))
		s.al = al
		V, T, _, _ = marching_cubes(al, 0.0, spacing=(s.h,) * 3); V = V + s.lo; T = T[:, ::-1].astype(np.int32) if False else T.astype(np.int32)
		V, T = weld(V, T); V, T = big_parts(V, T)
		lab = np.zeros(len(T), np.int32); names = [mats[0]]
		for i, m in enumerate(mats[1:]):
			before = np.minimum.reduce([s.f[x] for x in mats[:i + 1]]); names.append(m)
			V, T, lab = split(V, T, lab, s.at(s.f[m], V) - s.at(before, V), len(names) - 1, None)
		for nm, sh, on in s.paints:
			if nm not in names: names.append(nm)
			f = np.minimum(sh[0](V), 8.0); V, T, lab = split(V, T, lab, f, names.index(nm), [names.index(x) for x in on])
		V, T, lab = clean(V, T, lab)
		w = np.ones(len(V))
		for sh, k in sorted(s.weights, key=lambda q: -q[1]): w = np.where(sh[0](V) < 0, w * k if k < 1 else np.maximum(w, k), w)
		V = np.ascontiguousarray(V, float); T = np.ascontiguousarray(T, np.int32); lab = np.ascontiguousarray(lab, np.int32)
		n = LIB.decimate(V.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), len(V), T.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), lab.ctypes.data_as(ctypes.POINTER(ctypes.c_int)), len(T), w.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), int(target), ctypes.c_double(0.6))
		T, lab = T[:n], lab[:n]
		out = np.zeros((9, 3)); c = LIB.crossings(V.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), np.ascontiguousarray(T).ctypes.data_as(ctypes.POINTER(ctypes.c_int)), n, out.ctypes.data_as(ctypes.POINTER(ctypes.c_double)), 9)
		print("  %d triangles, %d go through each other" % (n, c), [tuple(np.round(o).astype(int)) for o in out[:min(c, 9)]])
		if floor is not None: k = ~(V[T][:, :, 1] < floor + 0.05).all(1); T, lab = T[k], lab[k]
		return V, T, lab, names

def weld(V, T):
	u, inv = np.unique(np.round(V, 4), axis=0, return_inverse=True); T = inv.reshape(-1)[T]
	return u, T[(T[:, 0] != T[:, 1]) & (T[:, 1] != T[:, 2]) & (T[:, 0] != T[:, 2])].astype(np.int32)

def big_parts(V, T):   # crumbs of the grid go; says how many separate pieces there are
	from scipy.sparse import coo_matrix
	from scipy.sparse.csgraph import connected_components
	n = len(V); g = coo_matrix((np.ones(len(T) * 2), (np.r_[T[:, 0], T[:, 1]], np.r_[T[:, 1], T[:, 2]])), shape=(n, n)); _, c = connected_components(g, False)
	k = np.bincount(c[T[:, 0]]); big = k > 250; print("  pieces:", sorted(k[big].tolist(), reverse=True), "crumbs:", int((k[k > 0] <= 250).sum()))
	return V, T[big[c[T[:, 0]]]]

def split(V, T, lab, f, new, on):
	f = np.where(np.abs(f) < 0.06, 0.06, f); neg = f < 0; ok = np.ones(len(T), bool) if on is None else np.isin(lab, on)
	n = neg[T].sum(1); mix = (n > 0) & (n < 3); lab = lab.copy(); keep = T[~mix]; kl = np.where((n == 3) & ok, new, lab)[~mix]
	M, ml, mo = T[mix], lab[mix], ok[mix]
	if len(M) == 0: return V, keep, kl
	s = neg[M]; alone = np.where(s.sum(1) == 1, s.argmax(1), (~s).argmax(1)); r = np.arange(len(M)); a, b, c = M[r, alone], M[r, (alone + 1) % 3], M[r, (alone + 2) % 3]
	E = np.sort(np.concatenate([np.stack([a, b], 1), np.stack([a, c], 1)]), 1); u, inv = np.unique(E, axis=0, return_inverse=True); inv = inv.reshape(-1)
	t = f[u[:, 0]] / (f[u[:, 0]] - f[u[:, 1]]); W = V[u[:, 0]] * (1 - t[:, None]) + V[u[:, 1]] * t[:, None]; ab, ac = inv[:len(M)] + len(V), inv[len(M):] + len(V)
	inner = neg[a]; la = np.where(inner & mo, new, ml); lb = np.where(~inner & mo, new, ml)
	return np.concatenate([V, W]), np.concatenate([keep, np.stack([a, ab, ac], 1), np.stack([ab, b, c], 1), np.stack([ab, c, ac], 1)]).astype(np.int32), np.concatenate([kl, la, lb, lb]).astype(np.int32)

def clean(V, T, lab):
	u = np.unique(T); m = np.full(len(V), -1); m[u] = np.arange(len(u)); return V[u], m[T].astype(np.int32), lab

# Corner normals come from the field itself (round even where the mesh is coarse), taken a little inside each face, so that real edges stay sharp
def normals(V, T, s, al):
	P = V[T]; n = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]); u = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
	Q = P + (P.mean(1, keepdims=True) - P) * 0.25; g = np.zeros_like(Q); e = 1.0
	for k in range(3):
		o = np.zeros(3); o[k] = e; g[..., k] = (s.at(al, (Q + o).reshape(-1, 3)) - s.at(al, (Q - o).reshape(-1, 3))).reshape(Q.shape[:2])
	g /= np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9); bad = (g * u[:, None]).sum(-1) < 0.35; g[bad] = np.repeat(u[:, None], 3, 1)[bad]
	at = {}
	for i, t in enumerate(T):
		for k in range(3): at.setdefault(int(t[k]), []).append((i, k))
	N = np.zeros_like(g)
	for l in at.values():
		i, k = np.array(l).T; m = g[i, k]; c = m @ m.T > 0.78; r = c.astype(float) @ m; N[i, k] = r / np.maximum(np.linalg.norm(r, axis=1, keepdims=True), 1e-9)
	return P, N

# ---- plain hard-edged parts (plinths): lists of flat triangles
def flat_box(c, half, bevel=0.0):
	c, h = A(*c), A(*half); lo = [(-h[0], -h[2]), (h[0], -h[2]), (h[0], h[2]), (-h[0], h[2])]
	return flat_prism([(x + c[0], z + c[2]) for x, z in lo], c[1] - h[1], c[1] + h[1], bevel)
def flat_prism(poly, y0, y1, bevel=0.0):   # upright prism, the top edge bevelled
	p = np.array(poly, float); m = p.mean(0); q = m + (p - m) * (1 - bevel / np.abs(p - m).max(0)); rings = [(p, y0), (p, y1 - bevel), (q, y1)] if bevel else [(p, y0), (p, y1)]
	out = []; n = len(p); P3 = lambda a, y: np.array([a[0], y, a[1]])
	for (a, ya), (b, yb) in zip(rings, rings[1:]):
		for i in range(n):
			j = (i + 1) % n; out += [[P3(a[i], ya), P3(b[j], yb), P3(a[j], ya)], [P3(a[i], ya), P3(b[i], yb), P3(b[j], yb)]]
	top, y = rings[-1]
	for i in range(1, n - 1): out.append([P3(top[0], y), P3(top[i + 1], y), P3(top[i], y)])
	T = np.array(out); mid = np.array([m[0], (y0 + y1) / 2, m[1]]); nn = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); w = ((T.mean(1) - mid) * nn).sum(1) < 0; T[w] = T[w][:, ::-1]; return T
def gon(n, rx, rz, turn=0.0): a = np.radians(turn) + np.arange(n) * 2 * np.pi / n; return [(np.sin(t) * rx, np.cos(t) * rz) for t in a]

def flats(T, crease=0):
	n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0]); n /= np.linalg.norm(n, axis=1, keepdims=True); return T, np.repeat(n[:, None], 3, 1)

# hard: [(colour name, triangles)]; colours: name -> (r, g, b)
def finish(name, s, colours, hard, target=3600, floor=None, view=True):
	t0 = time.time(); target = min(target, 3980 - sum(len(t) for _, t in hard)); V, T, lab, names = s.skin(target, floor); P, N = normals(V, T, s, s.al); parts = {}
	for i, nm in enumerate(names):
		if (lab == i).any(): parts.setdefault(nm, []).append((P[lab == i], N[lab == i]))
	for nm, tr in hard: parts.setdefault(nm, []).append(flats(tr))
	out = []; allP, allN, allC = [], [], []
	for nm, l in parts.items():
		p = np.concatenate([a for a, _ in l]); n = np.concatenate([b for _, b in l]); allP.append(p); allN.append(n); allC.append(np.tile(np.array(colours[nm], np.float32), (len(p), 1)))
		key = np.round(np.concatenate([p.reshape(-1, 3), n.reshape(-1, 3) * 100], 1), 2); u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
		idx = inv.reshape(-1, 3)[:, ::-1]   # Godot: clockwise is the front
		out.append({"name": nm, "color": list(colours[nm]), "v": np.round(p.reshape(-1, 3)[first] / 1000, 5).reshape(-1).tolist(), "n": np.round(n.reshape(-1, 3)[first], 3).reshape(-1).tolist(), "i": idx.reshape(-1).tolist()})
	json.dump(out, open(os.path.join(TMP, name + ".json"), "w")); P, N, C = map(np.concatenate, (allP, allN, allC))
	print("  %s: %d triangles, %s .. %s, %.0f s" % (name, len(P), P.min((0, 1)).round(), P.max((0, 1)).round(), time.time() - t0), {n: len(l[0][0]) for n, l in parts.items()})
	if view: picture(name, P, N, C)

def picture(name, P, N, C, views=((25, -12), (0, -4), (-65, -12), (180, -10)), W=460, H=640, zoom=None):
	from PIL import Image
	ims = []; P = np.ascontiguousarray(P, float); N = np.ascontiguousarray(N, float); C = np.ascontiguousarray(C, np.float32); D = ctypes.POINTER(ctypes.c_double)
	mid, sc = (np.array([0, 200.0, 0]), 1.52) if zoom is None else (np.array(zoom[:3], float), zoom[3])
	for yaw, pitch in views:
		B = np.ascontiguousarray(rot(pitch, yaw).T); im = np.full((H, W, 3), (42, 44, 52), np.uint8)
		LIB.render(P.ctypes.data_as(D), N.ctypes.data_as(D), C.ctypes.data_as(ctypes.POINTER(ctypes.c_float)), len(P), B.ctypes.data_as(D), np.ascontiguousarray(mid).ctypes.data_as(D), ctypes.c_double(sc), im.ctypes.data_as(ctypes.POINTER(ctypes.c_ubyte)), W, H); ims.append(im)
	Image.fromarray(np.concatenate(ims, 1)).save(os.path.join(TMP, name + ".png"))
	return ims
