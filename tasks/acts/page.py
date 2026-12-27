#!/usr/bin/env python3
"""Builds docs/designs/acts2.html: second round of designs, one page, everything embedded. usage: python3 tasks/acts/page.py [--check]
Turn frames previews/acts/turn/<name>_NN.png become clips. --check only lists what is missing."""
import glob, os, subprocess, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
P = "previews/acts/"
FILMS = [("c", "On the sofa, you get up"), ("d", "Standing in the living room"), ("e", "Downstairs in the hallway")]
STATUES = [("guanyin", "Guanyin, 100 hands", 1), ("saint", "Saint", 1), ("blacklung", "Black lung", 1), ("combostar", "Combo star", 2),
           ("pacifist", "Pacifist, now a Roman leaf crown", 0), ("dirtydancing", "Dirty dancing", 1), ("ironliver", "Iron liver", 2), ("diplomat", "Diplomat", 3)]
TEXT = {}   # name_version -> description
if os.path.exists("tasks/acts/page_texts.txt"):
    for l in open("tasks/acts/page_texts.txt"):
        if ":" in l:
            k, t = l.split(":", 1); TEXT[k.strip()] = t.strip()
need = [P + f"open_{v}.mp4" for v, _ in FILMS] + [P + f"living_{v}_{s}.png" for v in (1, 2, 3) for s in "abc"]
need += [P + f"{k}_{v}.png" for k in ("pong", "cage") for v in (1, 2, 3)] + [P + f"statue_{n}_{v}.png" for n, _, _ in STATUES for v in (4, 5, 6)]
turns = [f"statue_{n}_{v}" for n, _, _ in STATUES for v in (4, 5, 6)]
missing = [f for f in need if not os.path.exists(f)] + [t + " turn" for t in turns if len(glob.glob(P + f"turn/{t}_[0-9][0-9].png")) < 24]
print("missing:", missing or "nothing")
if "--check" in sys.argv or missing:
    sys.exit(bool(missing))
def rel(f): return "../../" + f
def card(row, val, media, text):
    return f'<div class="c">{media}<label><input type="radio" name="{row}" value="{val}"><b>{val}</b><span>{text}</span></label></div>'
def clip(f, poster=""): return f'<video src="{rel(f)}" autoplay loop muted playsinline controls></video>'
h = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Three acts: second round</title><style>
:root{color-scheme:dark}body{margin:0 auto;max-width:1200px;padding:20px 20px 110px;background:#15151a;color:#eee;font:16px/1.45 system-ui,sans-serif}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:0}section{margin:28px 0}p{margin:2px 0 10px;color:#aab}
.r{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}.r.old{grid-template-columns:.6fr 1fr 1fr 1fr;align-items:start}
.c,.o{background:#20212a;border:2px solid #333546;border-radius:8px;padding:8px}.o{opacity:.75;font-size:14px;color:#cfd0dc}
.c:has(input:checked){border-color:#f2c14e;background:#2b2a24}.c:focus-within{outline:2px solid #7cf;outline-offset:2px}
.c label{display:block;cursor:pointer;padding:6px 0}.c{position:relative}.c input{position:absolute;opacity:0}
img,video{width:100%;display:block;border-radius:4px;image-rendering:pixelated;background:#000;margin-bottom:4px}
.two{display:grid;grid-template-columns:1fr 1fr;gap:4px}b{margin:0 8px 0 2px;font-size:18px}.c span{color:#cfd0dc;font-size:14px}
footer{position:fixed;left:0;right:0;bottom:0;background:#0d0d11;border-top:1px solid #444;padding:12px 20px;display:flex;gap:14px;align-items:center;justify-content:center;flex-wrap:wrap}
button{font:inherit;padding:8px 14px;border-radius:6px;border:0;background:#f2c14e;color:#111;cursor:pointer}output{font-family:ui-monospace,monospace;font-size:13px;user-select:all}
</style></head><body><h1>Three acts: second round</h1><p>Click the line under one version in each row, then copy your picks at the bottom and paste them into the chat.</p>"""
def row(title, sub, cards, old=""):
    global h
    h += f'<section><h2>{title}</h2><p>{sub}</p><div class="r{" old" if old else ""}">{old}{"".join(cards)}</div></section>'
row("Opening scene", "The text comes in, the phone goes into your pocket, and you are in the scene.", [card("opening", v.upper(), clip(P + f"open_{v}.mp4"), TEXT.get("open_" + v, d)) for v, d in FILMS])
row("Living room", "Your sofa in the corner of beams and chimney, TV 2 on stand 1.", [card("living", v, f'<img src="{rel(P)}living_{v}_a.png" alt="Living room {v}, from the stairs"><div class="two"><img src="{rel(P)}living_{v}_b.png" alt="towards the TV"><img src="{rel(P)}living_{v}_c.png" alt="sofa corner"></div>', TEXT.get(f"living_{v}", "")) for v in (1, 2, 3)])
row("Living room table", "This is the beer pong table during the party.", [card("table", v, f'<img src="{rel(P)}pong_{v}.png" alt="table {v}">', TEXT.get(f"pong_{v}", "")) for v in (1, 2, 3)])
row("Garage table", "This is the rage cage table during the party.", [card("garage", v, f'<img src="{rel(P)}cage_{v}.png" alt="garage table {v}">', TEXT.get(f"cage_{v}", "")) for v in (1, 2, 3)])
tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), "acts", "turn"); os.makedirs(tmp, exist_ok=True)
for n, title, was in STATUES:
    cs = []
    for v in (4, 5, 6):
        out = f"{tmp}/{n}_{v}.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", "8", "-i", P + f"turn/statue_{n}_{v}_%02d.png", "-vf", "crop=200:240,scale=400:480:flags=neighbor,format=yuv420p", "-c:v", "libx264", "-crf", "20", "-movflags", "+faststart", out], check=True)
        cs.append(card(n, v - 3, f'<video src="{out}" autoplay loop muted playsinline></video>', TEXT.get(f"statue_{n}_{v}", "")))
    old = f'<div class="o"><img src="{rel(P)}statue_{n}_{was}.png" alt="the one picked before">Your pick from the first round</div>' if was else '<div class="o">New idea, so there is no earlier version.</div>'
    row(title, "", cs, old)
h += """<footer><output id="o">nothing picked yet</output><button id="b">Copy picks</button></footer><script>
var o=document.getElementById('o');function t(){return [...document.querySelectorAll('input:checked')].map(function(i){return i.name+' '+i.value}).join(', ')}
document.addEventListener('change',function(){o.textContent=t()});document.getElementById('b').onclick=function(){navigator.clipboard.writeText(t()).then(function(){document.getElementById('b').textContent='Copied'})}</script></body></html>"""
open("docs/designs/acts2.html", "w").write(h)
subprocess.run([sys.executable, "tasks/embed_page.py", "docs/designs/acts2.html"], check=True)
