#!/usr/bin/env python3
"""Trailer assembler: builds 4 variants into previews/trailer/variants/.
Pure stdlib + Pillow + ffmpeg.  Run from repo root:
    python3 scripts/tools/trailer/assemble.py [v1 v2 v3 v4]
All game footage is scaled with flags=neighbor (crisp pixels).
"""
import hashlib, os, shutil, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(__file__))
from build_audio import BEATS_49, BEATS_35  # noqa: E402,F401

FF = "/opt/homebrew/bin/ffmpeg"
FP = "/opt/homebrew/bin/ffprobe"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PV = os.path.join(ROOT, "previews")
CLIPS = os.path.join(PV, "trailer", "clips")
AUDIO = os.path.join(PV, "trailer", "audio")
VAR = os.path.join(PV, "trailer", "variants")
CACHE = os.path.join(VAR, "_cache")
README = os.path.join(ROOT, "docs", "readme")
W, H = 1280, 960
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
BG = "0x17131f"


def font(sz):
    return ImageFont.truetype(FONT, sz)


# ------------------------------------------------------------ overlay art
def _outlined(d, xy, text, f, fill, outline, ow, anchor="mm"):
    x, y = xy
    for dx in range(-ow, ow + 1):
        for dy in range(-ow, ow + 1):
            if dx * dx + dy * dy <= ow * ow + 1:
                d.text((x + dx, y + dy), text, font=f, fill=outline, anchor=anchor)
    d.text(xy, text, font=f, fill=fill, anchor=anchor)


def caption_png(text, sub, style, big=False):
    key = hashlib.md5(f"cap|{text}|{sub}|{style}|{big}".encode()).hexdigest()[:12]
    p = os.path.join(CACHE, f"cap_{key}.png")
    if os.path.exists(p):
        return p
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    gold = (255, 200, 51, 255)
    outline = (22, 10, 30, 255) if style == "native" else (120, 20, 90, 255)
    sz = 112 if big else 84
    f = font(sz)
    while d.textlength(text, font=f) > W - 80 and sz > 30:
        sz -= 4
        f = font(sz)
    y = H - 150 if sub else H - 110
    if big:
        y = H // 2 + 250
    _outlined(d, (W // 2, y), text, f, gold, outline, 7)
    if sub:
        _outlined(d, (W // 2, y + sz // 2 + 38), sub, font(40), (255, 255, 255, 255), outline, 4)
    im.save(p)
    return p


def tape_png(text, style, y, size, angle, align="left"):
    key = hashlib.md5(f"tape|{text}|{style}|{y}|{size}|{angle}|{align}".encode()).hexdigest()[:12]
    p = os.path.join(CACHE, f"tape_{key}.png")
    if os.path.exists(p):
        return p
    f = font(size)
    tmp = Image.new("RGBA", (10, 10))
    tw = int(ImageDraw.Draw(tmp).textlength(text, font=f))
    pw, ph = tw + 90, size + 50
    col = (244, 226, 133, 255) if style == "native" else (255, 196, 40, 255)
    tape = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    td = ImageDraw.Draw(tape)
    # ragged tape ends
    td.rectangle((10, 0, pw - 10, ph), fill=col)
    for i in range(0, ph, 10):
        o = 6 if (i // 10) % 2 else 0
        td.rectangle((o, i, 12, i + 10), fill=col)
        td.rectangle((pw - 12, i, pw - o, i + 10), fill=col)
    for i in range(0, ph, 8):  # faint fibre lines
        td.line((10, i, pw - 10, i), fill=(255, 255, 255, 28))
    ink = (40, 24, 20, 255) if style == "native" else (90, 10, 70, 255)
    td.text((pw // 2, ph // 2 + 2), text, font=f, fill=ink, anchor="mm")
    shadow = Image.new("RGBA", (pw, ph), (0, 0, 0, 150))
    shadow.putalpha(tape.getchannel("A").point(lambda a: 120 if a else 0))
    tape = tape.rotate(angle, expand=True, resample=Image.BICUBIC)
    shadow = shadow.rotate(angle, expand=True, resample=Image.BICUBIC)
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    x = 30 if align == "left" else (W - tape.width) // 2
    im.alpha_composite(shadow, (x + 6, y + 6))
    im.alpha_composite(tape, (x, y))
    im.save(p)
    return p


def endcard_png(style):
    p = os.path.join(CACHE, f"end_{style}.png")
    if os.path.exists(p):
        return p
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    veil = Image.new("RGBA", (W, H), (12, 8, 20, 150))
    im.alpha_composite(veil)
    d = ImageDraw.Draw(im)
    gold = (255, 200, 51, 255)
    ol = (22, 10, 30, 255) if style == "native" else (120, 20, 90, 255)
    _outlined(d, (W // 2, 360), "1 BILLION", font(130), gold, ol, 8)
    _outlined(d, (W // 2, 500), "BEERS PLEASE", font(130), gold, ol, 8)
    _outlined(d, (W // 2, 660), "KEEP THE PARTY ALIVE.", font(60), (255, 255, 255, 255), ol, 5)
    _outlined(d, (W // 2, 760), "3 ACTS  •  8 STATUES  •  SOLO & CO-OP  •  PS1 320×240",
              font(32), (244, 226, 133, 255), ol, 4)
    im.save(p)
    return p


def title_png(style):
    p = os.path.join(CACHE, f"title_{style}.png")
    if os.path.exists(p):
        return p
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    ol = (22, 10, 30, 255) if style == "native" else (120, 20, 90, 255)
    _outlined(d, (W // 2, 90), "1 BILLION BEERS PLEASE", font(76), (255, 200, 51, 255), ol, 7)
    im.save(p)
    return p


def pillar_frame_png():
    p = os.path.join(CACHE, "pillars.png")
    if os.path.exists(p):
        return p
    im = Image.new("RGBA", (1920, 1080), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for x0 in (0, 1680):
        d.rectangle((x0, 0, x0 + 239, 1080), fill=(18, 14, 26, 120))
    for x in (236, 1680):
        d.rectangle((x, 0, x + 3, 1080), fill=(255, 200, 51, 255))
    for y in range(20, 1080, 54):  # marquee bulbs
        for x in (214, 1704):
            d.ellipse((x - 9, y - 9, x + 9, y + 9), fill=(255, 200, 51, 255) if (y // 54) % 2 else (255, 240, 170, 255))
    for y in range(0, 1080, 4):
        d.line((0, y, 1920, y), fill=(0, 0, 0, 26))
    im.save(p)
    return p


# ------------------------------------------------------------ shot lists
def S(kind, src, dur, ss=0.0, crop=None, speed=1.0, zoom=None, cap=None, top=None, banner=None,
      big=False, end=False, title=False, gifcrop=None, fit=False):
    return dict(kind=kind, src=src, dur=dur, ss=ss, crop=crop, speed=speed, zoom=zoom, cap=cap,
                top=top, banner=banner, big=big, end=end, title=title, gifcrop=gifcrop, fit=fit)


def clip(n, dur, ss=0.0, **k):
    return S("clip", os.path.join(CLIPS, n + ".mp4"), dur, ss, **k)


def prev(n, dur, ss=0.0, crop=None, **k):
    return S("clip", os.path.join(PV, n + ".mp4"), dur, ss, crop=crop, **k)


def still(n, dur, **k):
    return S("still", os.path.join(README, n + ".png"), dur, **k)


def gif(n, dur, **k):
    return S("gif", os.path.join(README, n + ".gif"), dur, **k)


L = "960:720:0:0"       # 3rd-person half of 1926x720 side-by-side
R = "960:720:966:0"     # first-person half


def shots_49():
    return [
        # COLD OPEN 2.8
        clip("open_a", 1.4, 0.5),
        clip("open_a", 0.7, 3.6),
        still("title", 0.7, title=True, big=True, cap=("1 BILLION BEERS PLEASE", None)),
        # ACT 1 6.7
        clip("open_a", 1.1, 12.6, banner="ACT 1: SET UP"),
        still("acts_stairs", 0.8, zoom=1.25, top="HIDE THE SOFAS."),
        prev("carry_crate", 1.0, 0.0, crop=L, speed=1.25, top="STOCK THE BAR."),
        clip("key_grab", 3.8, 0.2),
        # ACT 2A 3.8
        still("shot_table", 0.4, banner="ACT 2: THE PARTY", top="CHECK IDS."),
        still("kid_card", 0.4, top="CHECK IDS."),
        prev("shot", 0.8, 0.6, crop=R),
        prev("hand_clink", 0.7, 3.5),
        still("hud", 0.5, top="NO NUMBERS. JUST VIBES."),
        gif("meters_sweep", 0.6, speed=10.0, fit=True),
        gif("meter_aura", 0.4, speed=2.0, fit=True),
        # 2B 5.0
        prev("duo_bar", 1.4, 0.5, crop=L, top="POUR FAST. DON'T SPILL."),
        clip("pour_perfect", 3.6),
        # 2C 5.0
        prev("smoking", 0.9, 2.6, crop=R, cap=("SOLO • ONLINE", "OR 2 PLAYERS WITH PHONES")),
        still("beer_pong", 0.4),
        still("rage_cage", 0.4),
        prev("dance_a", 0.75, 3.0, cap=("DANCE.", None)),
        prev("dance_c", 0.75, 3.0),
        still("split_screen", 0.4),
        prev("brawl", 0.5, 3.4, cap=("BRAWL.", None)),
        still("fight", 0.5),
        still("hud_bad", 0.4, cap=("DON'T BLACK OUT.", None)),
        # 2D 5.2
        clip("unclog", 5.2, 0.5, top="KEEP IT RUNNING.", cap=("(DO NOT ASK.)", None)),
        # 2E 5.0
        prev("drag", 0.9, 1.5, crop=L, top="WAIT TOO LONG..."),
        clip("ambulance_ext", 1.3),
        clip("ambulance_lift", 1.7),
        clip("wasted_1", 1.1, 1.45),
        # 2F 6.0
        gif("meter_danger", 0.8, speed=1.5, gifcrop="192:300:768:0", fit=True, top="DANGER 100."),
        clip("police_arrest", 4.0, top="SAY THE RIGHT THING."),
        clip("busted_1", 1.2, 0.65),
        # ACT 3 9.5
        clip("morning_a", 0.7, 10.8, banner="ACT 3: CLEAN UP"),
        clip("morning_a", 0.8, 13.8),
        still("acts_cleanup", 0.45, top="MOP. HIDE. PRAY."),
        still("acts_marc", 0.55, top="DON'T GET EVICTED."),
        still("acts_score", 0.4),
        clip("guanyin_receive", 3.2, 0.35, top="SERVE 30 GUESTS. ASCEND."),
        still("statues", 0.6, zoom=1.2),
        gif("survived", 1.2, speed=2.0, fit=True),
        still("title", 1.6, end=True),
    ]


def shots_35():
    return [
        clip("open_a", 0.8, 0.7),
        clip("open_a", 0.5, 3.6),
        still("title", 0.7, title=True, big=True, cap=("1 BILLION BEERS PLEASE", None)),
        clip("open_a", 0.8, 12.6, banner="ACT 1: SET UP"),
        still("acts_stairs", 0.5, zoom=1.25, top="HIDE THE SOFAS."),
        prev("carry_crate", 0.7, 0.0, crop=L, speed=1.4, top="STOCK THE BAR."),
        clip("key_grab", 2.5, 0.9),
        still("shot_table", 0.3, banner="ACT 2: THE PARTY", top="CHECK IDS."),
        still("kid_card", 0.3),
        prev("shot", 0.6, 0.6, crop=R),
        prev("hand_clink", 0.5, 3.5),
        still("hud", 0.3, top="JUST VIBES."),
        gif("meters_sweep", 0.5, speed=10.0, fit=True),
        gif("meter_aura", 0.3, speed=2.0, fit=True),
        prev("duo_bar", 1.0, 0.5, crop=L, top="POUR FAST. DON'T SPILL."),
        clip("pour_perfect", 2.5, 0.9),
        prev("smoking", 0.6, 2.6, crop=R, cap=("SOLO • ONLINE • CO-OP", None)),
        still("beer_pong", 0.3),
        still("rage_cage", 0.3),
        prev("dance_a", 0.5, 3.0, cap=("DANCE.", None)),
        prev("dance_c", 0.5, 3.0),
        still("split_screen", 0.3),
        prev("brawl", 0.4, 3.4, cap=("BRAWL.", None)),
        still("fight", 0.4),
        still("hud_bad", 0.4, cap=("DON'T BLACK OUT.", None)),
        clip("unclog", 3.8, 1.9, top="KEEP IT RUNNING.", cap=("(DO NOT ASK.)", None)),
        prev("drag", 0.6, 1.5, crop=L, top="WAIT TOO LONG..."),
        clip("ambulance_ext", 1.0, 0.15),
        clip("ambulance_lift", 1.2, 0.4),
        clip("wasted_1", 0.9, 1.5),
        gif("meter_danger", 0.6, speed=1.5, gifcrop="192:300:768:0", fit=True, top="DANGER 100."),
        clip("police_arrest", 2.4, 1.0, top="SAY THE RIGHT THING."),
        clip("busted_1", 1.0, 0.7),
        clip("morning_a", 0.6, 10.9, banner="ACT 3: CLEAN UP"),
        clip("morning_a", 0.6, 13.9),
        still("acts_cleanup", 0.3, top="MOP. HIDE. PRAY."),
        still("acts_marc", 0.4),
        still("acts_score", 0.3),
        clip("guanyin_receive", 2.8, 0.55, top="SERVE 30 GUESTS. ASCEND."),
        gif("survived", 0.8, speed=2.0, fit=True),
        still("title", 1.2, end=True),
    ]


# ------------------------------------------------------------ rendering
def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        print(" ".join(cmd))
        print(r.stderr[-1500:])
        raise SystemExit(1)


def render_shot(sh, idx, style, outdir):
    out = os.path.join(outdir, f"s{idx:03d}.mp4")
    dur = sh["dur"]
    sp = sh["speed"]
    srcdur = dur * sp
    inputs, vf = [], ""
    if sh["kind"] == "clip":
        inputs = ["-ss", f"{sh['ss']:.3f}", "-i", sh["src"]]
        pre = f"crop={sh['crop']}," if sh["crop"] else ""
        vf = (f"{pre}setpts=PTS/{sp},fps=30,tpad=stop_mode=clone:stop_duration=6,"
              f"scale={W}:{H}:flags=neighbor")
    elif sh["kind"] == "still":
        inputs = ["-loop", "1", "-framerate", "30", "-i", sh["src"]]
        z = sh["zoom"]
        pre = f"crop=iw/{z}:ih/{z}," if z else ""
        vf = f"{pre}scale={W}:{H}:flags=neighbor,fps=30"
    else:  # gif
        inputs = ["-stream_loop", "-1", "-i", sh["src"]]
        pre = f"crop={sh['gifcrop']}," if sh["gifcrop"] else ""
        vf = (f"{pre}setpts=PTS/{sp},fps=30,"
              f"scale={W}:{H}:flags=neighbor:force_original_aspect_ratio=decrease,"
              f"pad={W}:{H}:(ow-iw)/2:(oh-ih)/2:color={BG}")
    ov = []
    if sh["title"]:
        ov.append((title_png(style), None))
    if sh["end"]:
        ov.append((endcard_png(style), None))
    ty = 40
    if sh["banner"]:
        ov.append((tape_png(sh["banner"], style, ty, 72, -3), "lt(t,1.3)"))
        ty = 190
    if sh["top"]:
        ov.append((tape_png(sh["top"], style, ty, 52, 2), None))
    if sh["cap"] and not sh["title"]:
        ov.append((caption_png(sh["cap"][0], sh["cap"][1], style, sh["big"]), None))
    if sh["cap"] and sh["title"]:
        ov.append((caption_png(sh["cap"][0], sh["cap"][1], style, True), None))
    fc = f"[0:v]{vf},format=yuv420p[b0]"
    ins = list(inputs)
    last = "b0"
    for i, (png, en) in enumerate(ov, start=1):
        ins += ["-i", png]
        e = f":enable='{en}'" if en else ""
        fc += f";[{last}][{i}:v]overlay=0:0{e}[b{i}]"
        last = f"b{i}"
    fc += f";[{last}]{'eq=saturation=1.12:gamma_r=1.04,' if style == 'disco' else ''}setsar=1[v]"
    run([FF, "-y", "-v", "error"] + ins + ["-filter_complex", fc, "-map", "[v]", "-t", f"{dur:.3f}",
        "-r", "30", "-c:v", "libx264", "-crf", "12", "-preset", "veryfast", "-pix_fmt", "yuv420p", out])
    return out


def build(name, shots, style, audio, total):
    outdir = os.path.join(CACHE, name)
    shutil.rmtree(outdir, ignore_errors=True)
    os.makedirs(outdir)
    t = sum(s_["dur"] for s_ in shots)
    assert abs(t - total) < 1e-6, (name, t)
    lst = []
    for i, sh in enumerate(shots):
        lst.append(render_shot(sh, i, style, outdir))
    lf = os.path.join(outdir, "list.txt")
    with open(lf, "w") as f:
        f.write("".join(f"file '{p}'\n" for p in lst))
    os.makedirs(VAR, exist_ok=True)
    out = os.path.join(VAR, name + ".mp4")
    run([FF, "-y", "-v", "error", "-f", "concat", "-safe", "0", "-i", lf, "-i", os.path.join(AUDIO, audio),
         "-map", "0:v", "-map", "1:a", "-t", f"{total}", "-c:v", "libx264", "-crf", "17", "-preset", "medium",
         "-pix_fmt", "yuv420p", "-r", "30", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out])
    print("built", out)
    return out


def build_wide(src, name):
    out = os.path.join(VAR, name + ".mp4")
    fc = ("[0:v]split[a][b];[a]scale=1920:1080:force_original_aspect_ratio=increase,crop=1920:1080,"
          "boxblur=40:4,eq=brightness=-0.22:saturation=1.3[bg];[b]scale=1440:1080:flags=neighbor[fg];"
          "[bg][fg]overlay=240:0[m];[m][1:v]overlay=0:0,format=yuv420p[v]")
    run([FF, "-y", "-v", "error", "-i", src, "-i", pillar_frame_png(), "-filter_complex", fc, "-map", "[v]",
         "-map", "0:a", "-c:v", "libx264", "-crf", "17", "-preset", "medium", "-pix_fmt", "yuv420p", "-r", "30",
         "-c:a", "copy", "-movflags", "+faststart", out])
    print("built", out)


def main():
    which = sys.argv[1:] or ["v1", "v2", "v3", "v4"]
    os.makedirs(CACHE, exist_ok=True)
    v1 = os.path.join(VAR, "trailer_v1_native_rave.mp4")
    if "v1" in which:
        v1 = build("trailer_v1_native_rave", shots_49(), "native", "mix_v1_native_rave.mp3", 49.0)
    if "v2" in which:
        build("trailer_v2_turbo_35s", shots_35(), "native", "mix_v2_turbo_techno.mp3", 35.0)
    if "v3" in which:
        build("trailer_v3_disco_house", shots_49(), "disco", "mix_v3_disco_house.mp3", 49.0)
    if "v4" in which:
        build_wide(v1, "trailer_v4_widescreen_1080p")
    if "--keep" not in which:
        shutil.rmtree(CACHE, ignore_errors=True)


if __name__ == "__main__":
    main()
