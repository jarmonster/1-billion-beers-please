#!/usr/bin/env python3
"""Party atmosphere audio builder for the trailer (pure stdlib + ffmpeg).

Builds three soundtrack mixes (synth drums/bass + real in-game party
recordings + SFX stings) and a pack of raw_*.mp3 audition clips.
Run from the repo root:  python3 scripts/tools/trailer/build_audio.py
"""
import array, math, os, random, subprocess, sys, wave

FF = "/opt/homebrew/bin/ffmpeg"
FP = "/opt/homebrew/bin/ffprobe"
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SND = os.path.join(ROOT, "sounds")
OUT = os.path.join(ROOT, "previews", "trailer", "audio")
TMP = os.path.join(OUT, "_tmp")
SR = 44100

# ---- beat start maps (single source of truth; assemble.py imports these) ----
BEATS_49 = dict(cold=0.0, act1=2.8, stairs=3.9, key=5.7, act2=9.5, pour=13.3, coop=18.3,
                toilet=23.3, amb=28.5, police=33.5, act3=39.5, guanyin=42.4,
                survived=46.2, end=49.0)
BEATS_35 = dict(cold=0.0, act1=2.0, stairs=2.8, key=4.0, act2=6.5, pour=9.3, coop=12.8,
                toilet=16.5, amb=20.3, police=24.0, act3=28.0, guanyin=30.2,
                survived=33.0, end=35.0)


def s(name):
    for ext in ("", ".ogg", ".wav"):
        for d in (SND, os.path.join(SND, "gen")):
            p = os.path.join(d, name + ext)
            if os.path.isfile(p):
                return p
    raise FileNotFoundError(name)


def load(path, dur=None):
    cmd = [FF, "-v", "error", "-i", path, "-f", "f32le", "-ac", "1", "-ar", str(SR), "-"]
    a = array.array("f")
    a.frombytes(subprocess.run(cmd, capture_output=True, check=True).stdout)
    return a


# ------------------------------------------------------------------ synth
def mk_kick(f0=160, f1=45, dec=0.28, length=0.4, click=0.3):
    n = int(SR * length)
    out = array.array("f", [0.0]) * n
    ph = 0.0
    for i in range(n):
        t = i / SR
        f = f1 + (f0 - f1) * math.exp(-t * 28)
        ph += 2 * math.pi * f / SR
        env = math.exp(-t / dec * 3.0)
        v = math.sin(ph) * env
        if t < 0.004:
            v += click * (random.random() * 2 - 1) * (1 - t / 0.004)
        out[i] = v * 1.1
    return out


def mk_hat(length=0.05, open_=False):
    n = int(SR * (0.22 if open_ else length))
    out = array.array("f", [0.0]) * n
    prev = 0.0
    for i in range(n):
        x = random.random() * 2 - 1
        hp = x - prev
        prev = x
        out[i] = hp * math.exp(-i / n * (5 if open_ else 7)) * 0.5
    return out


def mk_clap():
    n = int(SR * 0.22)
    out = array.array("f", [0.0]) * n
    prev = 0.0
    for i in range(n):
        t = i / SR
        x = random.random() * 2 - 1
        bp = x * 0.6 + prev * 0.4
        prev = x
        env = 0.0
        for k in (0.0, 0.011, 0.022):
            if t >= k:
                env += math.exp(-(t - k) * 90) * 0.5
        env += math.exp(-t * 18) * 0.35
        out[i] = bp * env
    return out


def mk_saw(freq, dur, cut=0.15, decay=14.0, amp=0.5, square=False):
    n = int(SR * dur)
    out = array.array("f", [0.0]) * n
    ph = 0.0
    lp = 0.0
    inc = freq / SR
    for i in range(n):
        ph += inc
        if ph >= 1.0:
            ph -= 1.0
        w = (1.0 if ph < 0.5 else -1.0) if square else 2 * ph - 1
        t = i / SR
        c = cut * (0.25 + 0.75 * math.exp(-t * decay))
        lp += c * (w - lp)
        env = min(1.0, t * 400) * min(1.0, (dur - t) * 60)
        out[i] = lp * env * amp
    return out


def mk_sub(freq, dur, amp=0.7):
    n = int(SR * dur)
    out = array.array("f", [0.0]) * n
    for i in range(n):
        t = i / SR
        out[i] = math.sin(2 * math.pi * freq * t) * min(1.0, t * 300) * min(1.0, (dur - t) * 40) * amp
    return out


def mk_stab(freqs, dur=0.18, amp=0.18, brass=False):
    n = int(SR * dur)
    out = array.array("f", [0.0]) * n
    for i in range(n):
        t = i / SR
        env = min(1.0, t * 200) * math.exp(-t * (9 if brass else 12))
        v = 0.0
        for f in freqs:
            if brass:
                for h, a in ((1, 1.0), (2, 0.5), (3, 0.33), (4, 0.2)):
                    v += math.sin(2 * math.pi * f * h * t) * a
            else:  # organ: drawbars + vibrato
                vib = 1 + 0.004 * math.sin(2 * math.pi * 6 * t)
                for h, a in ((1, 1.0), (2, 0.8), (3, 0.5), (4, 0.3)):
                    v += math.sin(2 * math.pi * f * h * vib * t) * a
        out[i] = v * env * amp / max(1, len(freqs))
    return out


def add(buf, snd, at, gain=1.0):
    i0 = int(at * SR)
    if i0 < 0 or i0 >= len(buf):
        return
    n = min(len(snd), len(buf) - i0)
    for i in range(n):
        buf[i0 + i] += snd[i] * gain


def hz(note):  # midi -> hz
    return 440.0 * 2 ** ((note - 69) / 12.0)


EB = 39  # Eb2 midi


def render_music(style, total, bpm, sections):
    """sections: list of (t0, t1, set(elements), level)"""
    random.seed(7)
    buf = array.array("f", [0.0]) * int(SR * (total + 1.0))
    beat = 60.0 / bpm
    step = beat / 4
    clap = load(s("dance_clap"))
    tick = load(s("dance_tick"))
    kick = mk_kick() if style != "techno" else mk_kick(f0=190, f1=42, dec=0.34, length=0.45, click=0.5)
    hat, ohat, sclap = mk_hat(), mk_hat(open_=True), mk_clap()
    cache = {}

    def note(kind, midi, dur):
        k = (kind, midi, round(dur, 3))
        if k not in cache:
            if kind == "acid":
                cache[k] = mk_saw(hz(midi), dur, cut=0.28, decay=10, amp=0.55)
            elif kind == "sub":
                cache[k] = mk_sub(hz(midi), dur)
            elif kind == "funk":
                cache[k] = mk_saw(hz(midi), dur, cut=0.12, decay=9, amp=0.7, square=True)
        return cache[k]

    # funk chord progression (Ebmaj7, Cm7, Abmaj7, Bb7): 2 beats... one chord per bar
    chords = [[EB + 24, EB + 28, EB + 31, EB + 35], [EB + 21, EB + 24, EB + 28, EB + 31],
              [EB + 29, EB + 33, EB + 36, EB + 40], [EB + 31, EB + 35, EB + 38, EB + 41]]
    roots = [EB, EB - 3, EB + 5, EB + 7]
    acid = [0, 0, 12, 0, 0, 7, 0, 10, 0, 0, 12, 0, 3, 0, 7, 5]
    funk = [0, None, 12, 0, None, 7, None, 10, 0, None, 12, 7, None, 5, 7, None]

    nsteps = int(total / step) + 1
    for n in range(nsteps):
        t = n * step
        sec = None
        for a, b, els, lvl in sections:
            if a <= t < b:
                sec = (els, lvl)
                break
        if not sec:
            continue
        els, lvl = sec
        st = n % 16
        bar = (n // 16) % 4
        if "kick" in els:
            if style == "disco":
                if st in (0, 4, 8, 12):
                    add(buf, kick, t, 0.8 * lvl)
            elif st % 4 == 0:
                add(buf, kick, t, 1.0 * lvl)
        if "clap" in els:
            if st in (4, 12):
                add(buf, clap, t, 0.5 * lvl)
                add(buf, sclap, t, 0.5 * lvl)
            if style == "rave" and st % 2 == 0 and st not in (4, 12):
                add(buf, tick, t, 0.25 * lvl)
        if "hat" in els:
            if style == "techno":
                if st % 2 == 1:
                    add(buf, ohat if st % 4 == 2 else hat, t, 0.55 * lvl)
                add(buf, hat, t, 0.25 * lvl)
            elif style == "disco":
                add(buf, ohat if st % 4 == 2 else hat, t, 0.5 * lvl if st % 2 == 0 else 0.22 * lvl)
            else:
                add(buf, ohat if st % 4 == 2 else hat, t, 0.45 * lvl if st % 2 == 0 else 0.2 * lvl)
        if "bass" in els:
            if style == "rave":
                add(buf, note("acid", EB + 12 + acid[st] + (5 if bar == 3 and st >= 8 else 0), step * 0.9), t, 0.8 * lvl)
            elif style == "techno":
                if st % 4 == 2:
                    add(buf, note("sub", EB + 9, step * 1.8), t, 1.0 * lvl)
                if st % 8 == 7:
                    add(buf, note("acid", EB + 21, step * 0.9), t, 0.5 * lvl)
            else:
                f = funk[st]
                if f is not None:
                    add(buf, note("funk", roots[bar] + 12 + f - (0 if f < 12 else 0), step * 0.8), t, 0.7 * lvl)
        if "stab" in els and style == "disco":
            if st in (2, 6, 10, 11, 14):
                add(buf, mk_stab_cached(cache, chords[bar], False), t, 0.9 * lvl)
            if st == 0 and bar in (1, 3):
                add(buf, mk_stab_cached(cache, [c + 12 for c in chords[bar]], True), t, 0.7 * lvl)
        if "stab" in els and style == "rave":
            if st in (3, 11):
                add(buf, mk_stab_cached(cache, [EB + 24, EB + 28, EB + 31], True), t, 0.5 * lvl)
    return buf


def mk_stab_cached(cache, notes, brass):
    k = ("stab", tuple(notes), brass)
    if k not in cache:
        cache[k] = mk_stab([hz(n) for n in notes], brass=brass, dur=0.22 if brass else 0.16)
    return cache[k]


def write_wav(buf, path, peak=0.9):
    m = max(0.001, max(abs(x) for x in (buf[::7] if len(buf) > 10 else buf)) * 1.1)
    k = peak / m
    pcm = array.array("h", [max(-32767, min(32767, int(x * k * 32767))) for x in buf])
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ----------------------------------------------------------------- mixing
def mix(name, total, music_wav, cues, music_gain=0.55):
    """cues: (sound, src_start, dur, at, gain[, fade_out])"""
    inputs = ["-i", music_wav]
    chains = [f"[0:a]volume={music_gain},aresample={SR},aformat=sample_fmts=fltp:channel_layouts=stereo[m]"]
    labels = ["[m]"]
    for i, c in enumerate(cues, start=1):
        snd, ss, dur, at, g = c[:5]
        fo = c[5] if len(c) > 5 else 0.08
        inputs += ["-i", s(snd)]
        d = max(0.05, dur)
        chains.append(
            f"[{i}:a]aformat=channel_layouts=stereo,aresample={SR},atrim={ss}:{ss + d},asetpts=PTS-STARTPTS,"
            f"afade=t=in:d=0.02,afade=t=out:st={max(0.0, d - fo):.3f}:d={fo},volume={g},"
            f"adelay={int(at * 1000)}|{int(at * 1000)}[c{i}]")
        labels.append(f"[c{i}]")
    chains.append("".join(labels) + f"amix=inputs={len(labels)}:normalize=0:duration=longest,"
                  f"apad,atrim=0:{total},loudnorm=I=-14:TP=-1.0:LRA=11,aresample={SR},"
                  f"atrim=0:{total},afade=t=out:st={total - 0.15}:d=0.15[out]")
    out = os.path.join(OUT, name)
    cmd = [FF, "-y", "-v", "error"] + inputs + ["-filter_complex", ";".join(chains),
                                                "-map", "[out]", "-ar", str(SR), "-ac", "2", "-c:a", "libmp3lame", "-b:a", "192k", out]
    subprocess.run(cmd, check=True)
    print("built", out)


def build_v1():
    B = BEATS_49
    secs = [
        (B["act1"], B["key"], {"kick", "hat"}, 0.55),
        (B["key"] + 0.0, B["act2"], set(), 0),
        (B["act2"], B["toilet"] - 0.5, {"kick", "bass", "hat", "clap", "stab"}, 1.0),
        (B["toilet"] - 0.5, B["toilet"] + 0.8, {"bass"}, 0.8),
        (B["toilet"] + 0.8, B["amb"], {"kick", "bass", "hat"}, 0.8),
        (B["amb"], B["act3"], {"kick", "bass", "hat", "clap", "stab"}, 1.0),
        (B["act3"], B["guanyin"], {"kick", "hat", "clap"}, 0.8),
        (B["survived"], 47.9, {"kick", "bass", "hat", "clap", "stab"}, 1.0),
    ]
    wav = os.path.join(TMP, "v1_music.wav")
    write_wav(render_music("rave", 49, 136, secs), wav)
    g = B
    cues = [
        ("one_billion_beers", 0, 2.1, g["cold"] + 2.1, 0.9),
        ("smash", 0, 1.05, g["cold"] + 2.1, 1.0),
        ("crowd_7", 0, 6.8, g["act1"] - 0.3, 0.7, 0.4),
        ("thud_soft", 0, 0.16, g["stairs"], 1.0),
        ("crowd_4", 0, 1.8, g["stairs"] + 0.8, 0.5, 0.3),
        ("fanfare_full", 0, 3.1, g["key"] + 0.55, 1.0, 0.3),
        ("crowd_1", 0, 3.6, g["act2"], 0.9, 0.25),
        ("crowd_2", 0, 3.8, g["act2"], 0.6, 0.25),
        ("kid_reject_1", 0, 1.0, g["act2"] + 0.4, 1.0),
        ("yes_1", 0, 0.83, g["act2"] + 1.6, 0.9),
        ("balcony", 1, 4, g["pour"] + 0.3, 0.9, 0.3),
        ("balcony", 9, 4, g["pour"] + 1.0, 0.9, 0.3),
        ("combo_1", 0, 1.7, g["pour"] + 3.2, 0.9),
        ("crowd_8", 13, 5.4, g["coop"], 1.0, 0.3),
        ("crowd_6", 0, 3, g["coop"] + 1.5, 0.5),
        ("huss_1", 0, 1.0, g["coop"] + 3.4, 0.7),
        ("combo_2", 0, 1.0, g["coop"] + 2.0, 0.6),
        ("thud", 0, 0.16, g["coop"] + 4.0, 0.9),
        ("crowd_5", 15.5, 1.7, g["toilet"] - 0.5, 1.2, 0.1),
        ("grr_1", 0, 1.1, g["toilet"] + 0.7, 0.9),
        ("fart_1", 0, 0.6, g["toilet"] + 1.3, 1.0),
        ("fart_2", 0, 0.45, g["toilet"] + 2.2, 1.0),
        ("fart_3", 0, 0.75, g["toilet"] + 3.4, 1.0),
        ("yes_7", 0, 2.1, g["toilet"] + 4.0, 0.9),
        ("heart", 0, 0.36, g["amb"] + 0.0, 1.0),
        ("heart", 0, 0.36, g["amb"] + 0.45, 1.0),
        ("heart", 0, 0.36, g["amb"] + 0.9, 1.0),
        ("zzzz", 0, 1.0, g["amb"] + 0.3, 0.5),
        ("siren_ambulance", 0, 2.0, g["amb"] + 1.3, 0.9, 0.3),
        ("thud_soft", 0, 0.16, g["amb"] + 2.6, 1.0),
        ("siren", 0, 1.6, g["police"] + 0.8, 0.8, 0.3),
        ("thud", 0, 0.16, g["police"] + 2.3, 1.0),
        ("thud_soft", 0, 0.16, g["police"] + 4.2, 1.0),
        ("thud_soft", 0, 0.16, g["police"] + 4.8, 1.0),
        ("hurt_1", 0, 0.6, g["police"] + 4.2, 0.8),
        ("thud_soft", 0, 0.16, g["act3"] + 0.2, 1.0),
        ("thud_soft", 0, 0.16, g["act3"] + 1.0, 1.0),
        ("fanfare_full", 0, 3.1, g["guanyin"] + 0.3, 1.0, 0.3),
        ("combo_2", 0, 1.9, g["guanyin"] + 3.3, 0.7),
        ("crowd_3", 0, 3.4, g["survived"], 0.95, 0.15),
        ("yes_6", 0, 2.5, g["survived"] + 0.2, 0.8),
        ("one_billion_beers", 0, 2.1, 46.85, 1.1, 0.2),
    ]
    mix("mix_v1_native_rave.mp3", 49.0, wav, cues)


def build_v2():
    B = BEATS_35
    secs = [
        (B["act1"], B["key"] + 0.2, {"kick", "hat"}, 0.6),
        (B["act2"] - 0.0, B["toilet"] - 0.4, {"kick", "bass", "hat", "clap"}, 1.0),
        (B["toilet"] - 0.4, B["toilet"] + 0.6, {"bass"}, 0.9),
        (B["toilet"] + 0.6, B["act3"], {"kick", "bass", "hat", "clap"}, 1.0),
        (B["act3"], B["guanyin"], {"kick", "bass", "hat"}, 0.9),
        (B["survived"], 33.4, {"kick", "bass", "hat"}, 1.0),
    ]
    wav = os.path.join(TMP, "v2_music.wav")
    write_wav(render_music("techno", 35, 144, secs), wav)
    g = B
    cues = [
        ("one_billion_beers", 0, 2.1, 1.3, 0.9),
        ("smash", 0, 1.05, 1.3, 1.0),
        ("crowd_7", 0, 4.5, g["act1"] - 0.2, 0.6, 0.3),
        ("fanfare_full", 0, 2.6, g["key"] + 0.3, 1.0, 0.25),
        ("crowd_2", 0, 3.0, g["act2"], 0.9, 0.2),
        ("crowd_1", 0, 2.6, g["act2"], 0.6, 0.2),
        ("kid_reject_1", 0, 1.0, g["act2"] + 0.4, 1.0),
        ("balcony", 9, 2.4, g["pour"] + 0.6, 0.9, 0.2),
        ("combo_1", 0, 1.0, g["pour"] + 2.6, 0.8),
        ("crowd_8", 13, 4.0, g["coop"], 1.0, 0.2),
        ("crowd_6", 0, 3.0, g["coop"] + 0.5, 0.6),
        ("crowd_5", 15.5, 1.7, g["toilet"] - 0.4, 1.2, 0.1),
        ("fart_1", 0, 0.6, g["toilet"] + 0.8, 1.0),
        ("fart_3", 0, 0.75, g["toilet"] + 1.9, 1.0),
        ("yes_7", 0, 1.5, g["toilet"] + 2.6, 0.9),
        ("heart", 0, 0.36, g["amb"], 1.0),
        ("heart", 0, 0.36, g["amb"] + 0.4, 1.0),
        ("siren_ambulance", 0, 2.0, g["amb"] + 0.7, 0.9, 0.3),
        ("siren", 0, 1.6, g["police"] + 0.6, 0.8, 0.3),
        ("thud", 0, 0.16, g["police"] + 1.4, 1.0),
        ("thud_soft", 0, 0.16, g["police"] + 3.0, 1.0),
        ("fanfare_full", 0, 2.8, g["guanyin"] + 0.2, 1.0, 0.25),
        ("crowd_3", 0, 1.6, g["survived"], 0.9, 0.15),
        ("burp_huge", 0, 3.0, 33.0, 1.1, 0.4),
    ]
    mix("mix_v2_turbo_techno.mp3", 35.0, wav, cues)


def build_v3():
    B = BEATS_49
    secs = [
        (B["act1"], B["key"], {"kick", "hat", "bass"}, 0.6),
        (B["act2"], B["toilet"] - 0.5, {"kick", "bass", "hat", "clap", "stab"}, 1.0),
        (B["toilet"] - 0.5, B["toilet"] + 0.8, {"bass"}, 0.8),
        (B["toilet"] + 0.8, B["act3"], {"kick", "bass", "hat", "clap", "stab"}, 1.0),
        (B["act3"], B["guanyin"], {"kick", "hat", "clap", "stab"}, 0.8),
        (B["survived"], 47.9, {"kick", "bass", "hat", "clap", "stab"}, 1.0),
    ]
    wav = os.path.join(TMP, "v3_music.wav")
    write_wav(render_music("disco", 49, 128, secs), wav)
    g = B
    cues = [
        ("one_billion_beers", 0, 2.1, 2.1, 0.9),
        ("smash", 0, 1.05, 2.1, 1.0),
        ("crowd_4", 0, 5.0, g["act1"], 0.6, 0.4),
        ("crowd_7", 0, 3.0, g["act1"] + 0.5, 0.5, 0.4),
        ("fanfare_full", 0, 3.1, g["key"] + 0.55, 1.0, 0.3),
        ("crowd_3", 0, 5.0, g["act2"], 0.85, 0.3),
        ("kid_reject_1", 0, 1.0, g["act2"] + 0.4, 1.0),
        ("yes_1", 0, 0.83, g["act2"] + 1.6, 0.9),
        ("balcony", 1, 4, g["pour"] + 0.3, 0.9, 0.3),
        ("balcony", 9, 4, g["pour"] + 1.0, 1.0, 0.3),
        ("combo_1", 0, 1.7, g["pour"] + 3.2, 0.9),
        ("crowd_6", 0, 5.0, g["coop"], 0.9, 0.3),
        ("crowd_3", 4, 5.0, g["coop"] + 0.2, 0.7, 0.3),
        ("combo_2", 0, 1.0, g["coop"] + 2.0, 0.6),
        ("crowd_5", 15.5, 1.7, g["toilet"] - 0.5, 1.2, 0.1),
        ("fart_1", 0, 0.6, g["toilet"] + 1.3, 1.0),
        ("fart_2", 0, 0.45, g["toilet"] + 2.2, 1.0),
        ("fart_3", 0, 0.75, g["toilet"] + 3.4, 1.0),
        ("yes_7", 0, 2.1, g["toilet"] + 4.0, 0.9),
        ("heart", 0, 0.36, g["amb"], 1.0),
        ("heart", 0, 0.36, g["amb"] + 0.45, 1.0),
        ("siren_ambulance", 0, 2.0, g["amb"] + 1.3, 0.9, 0.3),
        ("siren", 0, 1.6, g["police"] + 0.8, 0.8, 0.3),
        ("thud", 0, 0.16, g["police"] + 2.3, 1.0),
        ("balcony", 20, 3.0, g["police"] + 3.0, 0.6, 0.3),
        ("thud_soft", 0, 0.16, g["act3"] + 0.2, 1.0),
        ("fanfare_full", 0, 3.1, g["guanyin"] + 0.3, 1.0, 0.3),
        ("combo_2", 0, 1.9, g["guanyin"] + 3.3, 0.7),
        ("crowd_3", 6, 3.4, g["survived"], 1.0, 0.15),
        ("yes_6", 0, 2.5, g["survived"] + 0.2, 0.8),
        ("one_billion_beers", 0, 2.1, 46.85, 1.1, 0.2),
    ]
    mix("mix_v3_disco_house.mp3", 49.0, wav, cues)


RAW = [
    ("crowd_1", 0, 7.4), ("crowd_2", 0, 8.0), ("crowd_3", 0, 18.4), ("crowd_4", 0, 8.5),
    ("crowd_5", 0, 30), ("crowd_6", 0, 10.3), ("crowd_7", 0, 8.7), ("crowd_8", 0, 21.7),
    ("balcony", 0, 20), ("one_billion_beers", 0, 2.2), ("fanfare_full", 0, 3.2),
    ("siren", 0, 1.7), ("siren_ambulance", 0, 2.1),
]
EXTRA_RAW = [("crowd_5_toilette", "crowd_5", 15.3, 2.2), ("crowd_8_hey", "crowd_8", 13, 6.2),
             ("balcony_yes_sir", "balcony", 9, 4.5)]


def build_raw():
    for n, ss, d in RAW:
        subprocess.run([FF, "-y", "-v", "error", "-ss", str(ss), "-t", str(d), "-i", s(n), "-ac", "2",
                        "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "128k",
                        os.path.join(OUT, f"raw_{n}.mp3")], check=True)
    for out, n, ss, d in EXTRA_RAW:
        subprocess.run([FF, "-y", "-v", "error", "-ss", str(ss), "-t", str(d), "-i", s(n), "-ac", "2",
                        "-ar", "44100", "-c:a", "libmp3lame", "-b:a", "128k",
                        os.path.join(OUT, f"raw_{out}.mp3")], check=True)
    print("raw clips done")


if __name__ == "__main__":
    os.makedirs(TMP, exist_ok=True)
    which = sys.argv[1:] or ["raw", "v1", "v2", "v3"]
    if "raw" in which:
        build_raw()
    if "v1" in which:
        build_v1()
    if "v2" in which:
        build_v2()
    if "v3" in which:
        build_v3()
    import shutil
    shutil.rmtree(TMP, ignore_errors=True)
