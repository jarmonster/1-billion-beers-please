#!/usr/bin/env python3
"""Puts every local picture, clip and sound of an HTML page into the page itself (the user's browser shows no neighbouring files).
usage: python3 tasks/embed_page.py page.html   (in place; paths relative to the page; run it last, then `open -g page.html`)
Clips over 1 MB are made smaller first (480 px wide, H.264, no sound). Fails if a file is missing."""
import base64, mimetypes, os, re, subprocess, sys, tempfile

page = sys.argv[1]
base = os.path.dirname(os.path.abspath(page))
html = open(page, encoding="utf-8").read()

def data(path):
    mime = mimetypes.guess_type(path)[0] or "application/octet-stream"
    if mime == "video/mp4" and os.path.getsize(path) > 1_000_000:
        with tempfile.TemporaryDirectory() as tmp:
            out = os.path.join(tmp, "c.mp4")
            subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-an", "-vf", "scale=480:-2:out_range=tv,format=yuv420p", "-c:v", "libx264",
                            "-profile:v", "main", "-crf", "25", "-movflags", "+faststart", out], check=True)
            raw = open(out, "rb").read()
    else:
        raw = open(path, "rb").read()
    return f"data:{mime};base64," + base64.b64encode(raw).decode()

def swap(m):
    return m.group(0) if re.match(r"(data:|https?:|#)", m.group(2)) else f'{m.group(1)}="{data(os.path.join(base, m.group(2)))}"'

html, n = re.subn(r'\b(src|poster)="([^"]+)"', swap, html)
open(page, "w", encoding="utf-8").write(html)
print(f"{n} files checked, page is {len(html) / 1e6:.1f} MB")
