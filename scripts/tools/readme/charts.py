#!/usr/bin/env python3
"""The README's charts (docs/readme/*.svg) and derived numbers, from the constants in the game's code.
usage: python3 scripts/tools/readme/charts.py"""
import math, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "docs/readme"
src = lambda p: (ROOT / "scripts" / p).read_text()
party, jobs, punch = src("party/party.gd"), src("jobs/jobs.gd"), src("minigames/punchout.gd")

def const(text, name):
    v = re.search(r"^const %s\s*(?::=|=)\s*([^#\n]+)" % name, text, re.M).group(1).strip()
    nums = [float(x) for x in re.findall(r"-?\d+\.?\d*", v.replace("Vector2", ""))]
    return nums if len(nums) > 1 else nums[0]

INK, SOFT, GRID, SURF = "#191919", "#666666", "#e4e4e4", "#ffffff"
COL = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17"]

def svg(name, w, h, title, sub, body):
    OUT.joinpath(name).write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}" font-family="system-ui,sans-serif" font-size="12">'
        f'<rect width="{w}" height="{h}" rx="8" fill="{SURF}" stroke="{GRID}"/>'
        + text(16, 24, title, INK, 15, weight=600) + text(16, 41, sub, SOFT) + body + "</svg>\n")

def text(x, y, s, fill=SOFT, size=12, anchor="start", weight=400):
    return f'<text x="{x:.1f}" y="{y:.1f}" fill="{fill}" font-size="{size}" text-anchor="{anchor}" font-weight="{weight}">{s}</text>'

def lines(name, title, sub, xr, yr, series, xt, yt, xlabel, yfmt):
    w, h, l, r, t, b = 640, 320, 52, 24, 78, 44
    X = lambda x: l + (x - xr[0]) / (xr[1] - xr[0]) * (w - l - r)
    Y = lambda y: h - b - (y - yr[0]) / (yr[1] - yr[0]) * (h - b - t)
    s = ""
    for v in yt:
        s += f'<path d="M{l} {Y(v):.1f}H{w - r}" stroke="{GRID}"/>' + text(l - 8, Y(v) + 4, yfmt(v), anchor="end")
    for v in xt:
        s += text(X(v), h - b + 18, f"{v:g}", anchor="middle")
    s += text((l + w - r) / 2, h - 8, xlabel, anchor="middle")
    lx = 16
    for i, (label, f) in enumerate(series):
        pts = " ".join(f"{X(x):.1f},{Y(f(x)):.1f}" for x in [xr[0] + (xr[1] - xr[0]) * k / 200 for k in range(201)])
        s += f'<polyline points="{pts}" fill="none" stroke="{COL[i]}" stroke-width="2.5" stroke-linejoin="round"/>'
        s += f'<rect x="{lx}" y="52" width="14" height="4" rx="2" fill="{COL[i]}"/>' + text(lx + 20, 58, label, INK)
        lx += 36 + 6.6 * len(label)
    svg(name, w, h, title, sub, s)

def bars(name, title, sub, rows):
    w, rh, top = 640, 24, 56
    h = top + rh * len(rows) + 14
    mx = max(v for _, v in rows)
    s = ""
    for i, (label, v) in enumerate(rows):
        y, bw = top + i * rh, v / mx * 360
        s += text(190, y + 13, label, INK, anchor="end")
        s += f'<path d="M200 {y + 2}h{bw - 4:.1f}a4 4 0 0 1 4 4v7a4 4 0 0 1 -4 4H200z" fill="{COL[0]}"/>'
        s += text(208 + bw, y + 14, f"{v:.1f}%")
    svg(name, w, h, title, sub, s)

# ---------- aura ----------
lo, hi, curve = const(party, "AURA_LOW"), const(party, "AURA_HIGH"), const(party, "AURA_CURVE")
def factor(a):
    return 1 + ((hi if a >= 0 else lo) - 1) * (abs(a) / 100) ** curve
lines("chart_aura.svg", "Radiant or stinky bends your fun", "Multiplier on fun: stinky on the left, radiant on the right", (-100, 100), (0, 2.2),
      [("fun you gain", factor), ("fun you lose", lambda a: 1 / factor(a))], [-100, -50, 0, 50, 100], [0, 0.5, 1, 1.5, 2], "aura",
      lambda v: f"×{v:g}")

# ---------- fights ----------
frm, low_talk = const(party, "FIGHT_FROM"), const(party, "LOW_TALK")
mood = lambda d: min(max((d - frm) / (100 - frm), 0), 1)
lines("chart_fight.svg", "Will it come to a fight?", "Chance per roll, not stinky, no cool-guy protection, peace after the last fight over",
      (0, 100), (0, 100), [(f"{n} (×{e:g})", lambda d, e=e: 100 * min(mood(d) * e, 1)) for n, e in
      [("walk-up", 1.0), ("unserved guest", 1.5), ("very aggressive, turned away", 2.0)]],
      [0, 25, 50, 75, 100], [0, 25, 50, 75, 100], "danger", lambda v: f"{v:g}%")

# ---------- next random task ----------
titles = {m.group(1): m.group(2) for m in re.finditer(r'"(\w+)": \[\d+, "([^"]+)"\]', jobs)}
titles["room5_overheat"] = "Room 5 set overheated"
weight = {k: float(v) for k, v in re.findall(r'"(\w+)": ([\d.]+)', re.search(r"^const WEIGHT := \{(.*?)\}", jobs, re.M).group(1))}
pool = ["puke", "bar_shift", "couple", "unclog", "restock_bar", "tidy", "fridge", "door_shift", "dj_overheat", "room5_overheat"]
total = sum(weight.get(k, 1.0) for k in pool)
rows = [(titles[k], 100 * weight.get(k, 1.0) / total) for k in pool]
bars("chart_tasks.svg", "Which task comes next?", "If all ten are possible and have waited equally long", rows)

# ---------- opponents ----------
mix = [(float(m), {k: float(v) for k, v in re.findall(r'"(\w+)": ([\d.]+)', body)})
       for m, body in re.findall(r"^\t\[([\d.]+), \{(.*?)\}\],", punch, re.M)]
kinds = ["light", "wild", "jab", "tank", "trick", "champ"]
names = ["Lightweight", "Drunk", "Jabber", "Tank", "Trickster", "Champion"]
def at(m):
    i = 0
    while i < len(mix) - 2 and m > mix[i + 1][0]:
        i += 1
    k = min(max((m - mix[i][0]) / (mix[i + 1][0] - mix[i][0]), 0), 1)
    v = {s: mix[i][1][s] + (mix[i + 1][1][s] - mix[i][1][s]) * k for s in kinds}
    if m < 0.6 - 1e-9:
        v["champ"] = 0
    t = sum(v.values())
    return {s: 100 * v[s] / t for s in kinds}
dangers = [30, 45, 60, 70, 85, 100]
s = ""
for i, n in enumerate(names):
    x = 16 + i * 102
    s += f'<rect x="{x}" y="52" width="10" height="10" rx="2" fill="{COL[i]}"/>' + text(x + 15, 61, n, INK)
for r, d in enumerate(dangers):
    y, x = 76 + r * 30, 96.0
    s += text(86, y + 15, f"danger {d}", INK, anchor="end")
    for i, k in enumerate(kinds):
        bw = at(mood(d))[k] * 5.28
        if bw <= 0:
            continue
        s += f'<rect x="{x:.1f}" y="{y}" width="{max(bw - 2, 1):.1f}" height="21" rx="2" fill="{COL[i]}"/>'
        if bw > 34:
            s += text(x + bw / 2 - 1, y + 15, f"{at(mood(d))[k]:.0f}%", INK, anchor="middle")
        x += bw
svg("chart_foes.svg", 640, 264, "Who swings at you?", "Opponent mix for an ordinary guest (personality can shift it)", s)

# ---------- numbers for the text ----------
if __name__ == "__main__":
    print("tasks", [(n, round(v, 1)) for n, v in rows])
    for d in dangers:
        print("foes", d, round(mood(d), 3), {k: round(v) for k, v in at(mood(d)).items() if v})
    print("aura", [(a, round(factor(a), 2), round(1 / factor(a), 2)) for a in (-100, -40, 0, 40, 100)])
    MID, RISE, SCALE, QUIET, LOUD = (const(party, n) for n in ("MUSIC_MID", "RISE", "SCALE", "MUSIC_QUIET", "MUSIC_LOUD"))
    def power(v):
        if v < 1:
            return QUIET * max(v, 0)
        x = math.log10(min(v, 10)); a = 4 * (MID - QUIET) - (LOUD - QUIET)
        return QUIET + a * x + (LOUD - QUIET - a) * x * x
    print("power", [(v, round(power(v), 2)) for v in (0.5, 1, 3.2, 5, 10)], "minute", round(MID * RISE * SCALE * 60, 2))
    for label, d in (("calm", power(3.2) - (1.4 * 1.0 + 0.7 * 0.5)), ("dead", 0 - (1.4 * 1.0 + 0.7 * 0.5))):
        print(label, round(d, 2), "fun/min", round(SCALE * (RISE * d if d > 0 else d) * 60, 2))
    g = const(src("party/sound.gd"), "GROW")
    print("volume 3.2 after", math.log(3.2) / math.log(g), "10 after", math.log(10) / math.log(g))
