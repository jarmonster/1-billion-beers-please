#!/usr/bin/env python3
"""Builds docs/designs/rooms.html: pick one design per flatmate room, one page, everything embedded. usage: python3 tasks/acts/rooms_page.py
Pictures previews/acts/rooms/<room>_<v>_a.png and _b.png; texts data/rooms/texts_a.txt (rooms 1-4) and texts_b.txt (rooms 6-8)."""
import html, os, subprocess, sys
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
P = "previews/acts/rooms/"
ROOMS = [1, 2, 3, 4, 6, 7, 8]
OWNERS = ["Sophia", "Johannes", "Katharina", "Pia", "Juan", "Sophie", "Caro"]
DEFAULT = {1: "Sophia", 2: "Johannes", 3: "Katharina", 4: "Pia", 6: "Juan", 7: "Sophie", 8: "Caro"}
TEXT = {}
for f in ("data/rooms/texts_a.txt", "data/rooms/texts_b.txt"):
    for l in open(f, encoding="utf-8"):
        if ":" in l:
            k, t = l.split(":", 1); TEXT[k.strip()] = t.strip()
missing = [P + f"{r}_{v}_{s}.png" for r in ROOMS for v in (1, 2, 3) for s in "ab" if not os.path.exists(P + f"{r}_{v}_{s}.png")]
missing += [f"text {r}_{v}" for r in ROOMS for v in (1, 2, 3) if f"{r}_{v}" not in TEXT]
print("missing:", missing or "nothing")
if missing:
    sys.exit(1)

def rel(f): return "../../" + f

def card(room, v):
    key = f"{room}_{v}"
    return (f'<label class="c"><div class="p"><img src="{rel(P)}{key}_a.png" alt="Room {room}, version {v}, picture a">'
            f'<img src="{rel(P)}{key}_b.png" alt="Room {room}, version {v}, picture b"></div>'
            f'<span class="t"><input type="radio" name="room{room}" value="{v}"><b>Version {v}</b></span>'
            f'<span class="d">{html.escape(TEXT[key])}</span></label>')

h = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Flatmate rooms</title><style>
:root{color-scheme:dark}body{margin:0 auto;max-width:1200px;padding:20px 20px 110px;background:#15151a;color:#eee;font:16px/1.45 system-ui,sans-serif}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:0}section{margin:28px 0}p{margin:2px 0 10px;color:#aab}
.head{display:flex;align-items:center;gap:14px;margin-bottom:10px}select{font:inherit;padding:4px 8px;border-radius:6px;background:#20212a;color:#eee;border:1px solid #444}
.r{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:12px}
.c{display:block;background:#20212a;border:2px solid #333546;border-radius:8px;padding:8px;cursor:pointer}
.c:has(input:checked){border-color:#f2c14e;background:#2b2a24}
img{width:100%;display:block;border-radius:4px;image-rendering:pixelated;background:#000;margin-bottom:4px}
.t{display:flex;align-items:center;gap:8px;padding:4px 0}b{font-size:16px}.d{display:block;color:#cfd0dc;font-size:14px}
footer{position:fixed;left:0;right:0;bottom:0;background:#0d0d11;border-top:1px solid #444;padding:12px 20px;display:flex;gap:14px;align-items:center;justify-content:center;flex-wrap:wrap}
button{font:inherit;padding:8px 14px;border-radius:6px;border:0;background:#f2c14e;color:#111;cursor:pointer}
textarea{font-family:ui-monospace,monospace;font-size:13px;width:min(560px,90vw);height:110px;background:#20212a;color:#eee;border:1px solid #444;border-radius:6px;padding:6px}
</style></head><body><h1>Flatmate rooms</h1><p>Pick one version per room. The owner can be changed, too. During the party these rooms are locked: they are seen in the set-up and the clean-up.</p>"""
for r in ROOMS:
    opts = "".join(f'<option{" selected" if o == DEFAULT[r] else ""}>{o}</option>' for o in OWNERS)
    h += (f'<section><div class="head"><h2>Room {r}</h2><select id="own{r}" aria-label="Owner of room {r}">{opts}</select></div>'
          f'<div class="r">{"".join(card(r, v) for v in (1, 2, 3))}</div></section>')
h += """<footer><button id="b">Copy picks</button><textarea id="o" readonly></textarea></footer><script>
var ROOMS=[1,2,3,4,6,7,8];
function t(){return ROOMS.map(function(r){var c=document.querySelector('input[name="room'+r+'"]:checked');var p=c?'version '+c.value:'no pick';return 'Room '+r+': '+p+', '+document.getElementById('own'+r).value}).join('\\n')}
function show(){document.getElementById('o').value=t()}
document.addEventListener('change',show);show();
document.getElementById('b').onclick=function(){var o=document.getElementById('o');o.select();
  navigator.clipboard.writeText(t()).then(function(){document.getElementById('b').textContent='Copied'},function(){document.execCommand('copy');document.getElementById('b').textContent='Copied'})}</script></body></html>"""
os.makedirs("docs/designs", exist_ok=True)
open("docs/designs/rooms.html", "w", encoding="utf-8").write(h)
subprocess.run([sys.executable, "tasks/embed_page.py", "docs/designs/rooms.html"], check=True)
