#!/usr/bin/env python3
"""Builds docs/designs/jokes.html: the five joke statues, three versions each, one page, everything embedded. usage: python3 tasks/acts/jokes_page.py <folder>
<folder>: close/NNN.png (statue_page_test.gd --film), page_secret.png (--shots=<folder>/page). Turn frames: previews/acts/turn/statue_<name>_<v>_NN.png."""
import html, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
F = os.path.abspath(sys.argv[1]); T = "previews/acts/turn/"
TEXT = {k.strip(): t.strip() for k, t in (l.split(":", 1) for l in open("tasks/acts/jokes_texts.txt") if ":" in l)}
JOKES = re.findall(r'"id": "(\w+)", "joke": true, .*?"title": "(.*?)", "text": "(.*?)", "caption": "(.*?)"\}', open("scripts/acts/statues.gd").read())
assert len(JOKES) == 5 and len(TEXT) == 15
tmp = os.path.join(F, "clips"); os.makedirs(tmp, exist_ok=True)
def ff(src, rate, vf, out):
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", str(rate), "-i", src, "-vf", vf + ",format=yuv420p", "-c:v", "libx264", "-crf", "20", "-movflags", "+faststart", out], check=True)
def turn(a):
    n, v = a; ff(f"{T}statue_{n}_{v}_%02d.png", 8, "crop=200:240,scale=400:480:flags=neighbor", f"{tmp}/{n}_{v}.mp4")
with ThreadPoolExecutor(4) as ex:
    list(ex.map(turn, [(j[0], v) for j in JOKES for v in (1, 2, 3)]))
ff(F + "/close/%03d.png", 15, "scale=640:480:flags=neighbor", tmp + "/close.mp4")
e = html.escape
h = """<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Joke statues</title><style>
:root{color-scheme:dark}body{margin:0 auto;max-width:1100px;padding:20px 20px 110px;background:#15151a;color:#eee;font:16px/1.45 system-ui,sans-serif}
h1{font-size:24px;margin:0 0 4px}h2{font-size:18px;margin:0}section{margin:32px 0}p{margin:2px 0 10px;color:#aab}em{color:#f2c14e}
.r{display:grid;grid-template-columns:repeat(3,1fr);gap:12px}.two{display:grid;grid-template-columns:1fr 1fr;gap:12px}@media(max-width:640px){.two{grid-template-columns:1fr}}
.c{position:relative;background:#20212a;border:2px solid #333546;border-radius:8px;padding:8px;cursor:pointer;display:block}.c input{position:absolute;opacity:0}
.c:has(input:checked){border-color:#f2c14e;background:#2b2a24}.c:focus-within{outline:2px solid #7cf;outline-offset:2px}
img,video{width:100%;display:block;border-radius:4px;image-rendering:pixelated;background:#000;margin-bottom:6px}b{margin:0 8px 0 2px;font-size:18px}.c span{color:#cfd0dc;font-size:14px}
footer{position:fixed;left:0;right:0;bottom:0;background:#0d0d11;border-top:1px solid #444;padding:12px 20px;display:flex;gap:14px;align-items:center;justify-content:center;flex-wrap:wrap}
button{font:inherit;padding:8px 14px;border-radius:6px;border:0;background:#f2c14e;color:#111;cursor:pointer}output{font-family:ui-monospace,monospace;font-size:13px;user-select:all}
</style></head><body><h1>Joke statues</h1><p>Click one version in each row, then copy your picks at the bottom and paste them into the chat.</p>"""
for n, title, text, cap in JOKES:
    cards = "".join(f'<label class="c"><video src="{tmp}/{n}_{v}.mp4" autoplay loop muted playsinline></video><input type="radio" name="{n}" value="{v}"><b>{v}</b><span>{e(TEXT[f"{n}_{v}"])}</span></label>' for v in (1, 2, 3))
    h += f'<section><h2>{e(title)}</h2><p>{e(text)}<br><em>{e(cap)}</em></p><div class="r">{cards}</div></section>'
h += f"""<section><h2>In the menu</h2><p>Version 1 of each stands on the shelf until you pick.</p><div class="two">
<div><video src="{tmp}/close.mp4" autoplay loop muted playsinline controls></video><p>Click a won statue, drag to spin it, click beside it to put it back.</p></div>
<div><img src="{F}/page_secret.png" alt="The shelf with its third row"><p>The third row. A joke you have not won yet only says ???.</p></div></div></section>"""
h += """<footer><output id="o">nothing picked yet</output><button id="b">Copy picks</button></footer><script>
var o=document.getElementById('o');function t(){return [...document.querySelectorAll('input:checked')].map(function(i){return i.name+' '+i.value}).join(', ')}
document.addEventListener('change',function(){o.textContent=t()});document.getElementById('b').onclick=function(){navigator.clipboard.writeText(t()).then(function(){document.getElementById('b').textContent='Copied'})}</script></body></html>"""
open("docs/designs/jokes.html", "w").write(h)
subprocess.run([sys.executable, "tasks/embed_page.py", "docs/designs/jokes.html"], check=True)
