#!/usr/bin/env python3
"""Makes every sound and both tunes in sounds/ from noise, sine waves and plucked strings. Run: python3 tools/bake_sounds.py"""
import math, os, random, struct, sys, wave
from concurrent.futures import ProcessPoolExecutor
SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "sounds")

def tone(d, f0, f1, vol=1.0, decay=5.0, attack=0.004, wob=0.0, wobf=20, harm=(1.0,), at=0.0):
    return ("tone", d, f0, f1, vol, decay, attack, wob, wobf, harm, at)
def noise(d, lo0, lo1, vol=1.0, decay=5.0, attack=0.004, high=0.0, at=0.0, swell=False):
    return ("noise", d, lo0, lo1, vol, decay, attack, high, at, swell)
def grains(d, n, f, vol=1.0, at=0.0, size=0.02):
    return ("grains", d, n, f, vol, at, size)

def render(layers, rnd):
    total = max((l[10] if l[0] == "tone" else l[8] if l[0] == "noise" else l[5]) + l[1] for l in layers) + 0.02
    out = [0.0] * int(total * SR)
    for l in layers:
        kind, d = l[0], l[1]
        n = int(d * SR)
        if kind == "tone":
            _, _, f0, f1, vol, decay, attack, wob, wobf, harm, at = l
            ph, o = 0.0, int(at * SR)
            for i in range(n):
                k = i / n; t = i / SR
                ph += f0 * (f1 / f0) ** k * (1 + wob * math.sin(math.tau * wobf * t)) / SR
                env = min(1, t / attack) * math.exp(-decay * k) * min(1, (1 - k) * 12)
                out[o + i] += vol * env * sum(a * math.sin(math.tau * ph * (h + 1)) for h, a in enumerate(harm))
        elif kind == "noise":
            _, _, lo0, lo1, vol, decay, attack, high, at, swell = l
            a = b = h = 0.0; o = int(at * SR)
            for i in range(n):
                k = i / n; t = i / SR
                c = 1 - math.exp(-math.tau * lo0 * (lo1 / lo0) ** k / SR)
                a += c * (rnd.uniform(-1, 1) - a); b += c * (a - b)
                h += (1 - math.exp(-math.tau * high / SR)) * (b - h) if high else 0
                env = math.sin(math.pi * k) ** 2 if swell else min(1, t / attack) * math.exp(-decay * k) * min(1, (1 - k) * 12)
                out[o + i] += vol * env * (b - h) * min(6, 0.6 / math.sqrt(c))
        else:
            _, _, count, f, vol, at, size = l
            for _ in range(count):
                o = int((at + rnd.random() ** 1.5 * (d - size)) * SR); g = f * rnd.uniform(0.6, 1.6); v = vol * rnd.uniform(0.3, 1)
                m = int(size * SR)
                for i in range(m):
                    out[o + i] += v * math.exp(-6 * i / m) * math.sin(math.tau * g * i / SR) * rnd.uniform(0.6, 1)
    return out

S = {
 # name: (loudness, layers)
 "hop": (.8, [tone(.32, 110, 380, 1, 3, .005, .06, 17, (1, .4, .2)), noise(.14, 1800, 600, .7, 5)]),
 "hop2": (.8, [tone(.3, 190, 620, 1, 3, .005, .06, 19, (1, .4, .2)), noise(.2, 900, 3500, .6, 4)]),
 "leap": (.95, [tone(.6, 70, 420, 1.2, 2, .005, .08, 13, (1, .5, .3)), noise(.5, 500, 3500, 1, 3)]),
 "bounce": (.9, [tone(.5, 90, 330, 1.2, 3, .005, .15, 11, (1, .3)), noise(.1, 900, 400, .5, 6)]),
 "land": (.9, [tone(.35, 95, 34, 1.4, 5), noise(.35, 900, 180, 1, 5), grains(.35, 22, 320, .3)]),
 "bump": (.8, [tone(.18, 170, 70, 1, 6, harm=(1, .5, .3)), noise(.12, 2500, 600, .8, 6)]),
 "crash": (1., [tone(.35, 130, 40, 1.4, 5), noise(.4, 5000, 500, 1.1, 5), grains(.6, 50, 1700, .4)]),
 "boom": (1., [tone(.9, 85, 24, 1.8, 4), noise(1.0, 2200, 120, 1.4, 5), grains(1.0, 60, 260, .4, size=.05)]),
 "rocket": (.9, [noise(.9, 500, 3200, 1.3, 2.2, .01, high=150), tone(.5, 260, 90, .5, 3)]),
 "whoosh": (.7, [noise(.4, 350, 1900, 1.1, high=120, swell=True)]),
 "burn": (.95, [noise(1.2, 700, 2400, 1.4, 1.8, .02, high=80), tone(1.0, 70, 120, .8, 2, .02, harm=(1, .7, .5))]),
 "wings": (.6, [noise(.09, 700, 1800, .9, high=250, at=i * .1, swell=True) for i in range(5)]),
 "shield": (.6, [tone(.5, 420, 880, .6, 3, .01, .02, 9, (1, .5, .3)), tone(.5, 630, 1320, .4, 3, .01, at=.05)]),
 "hook": (.7, [noise(.25, 800, 4500, .8, high=500, swell=True), tone(.3, 900, 500, .5, 5, harm=(1, .6, .4), at=.18)]),
 "mud": (.7, [noise(.3, 1100, 300, 1, 5), tone(.25, 240, 80, .7, 4, .01, .3, 26)]),
 "splash": (1., [noise(1.2, 3200, 500, 1.2, 3.5, .01, high=180), tone(.3, 300, 90, .5, 4, .01, .2, 24), grains(1.0, 50, 1500, .12, at=.15)]),
 "sizzle": (1., [noise(1.6, 9000, 3500, .9, 2.4, .01, high=1800), noise(.7, 700, 120, 1.3, 4), grains(1.3, 80, 2600, .16)]),
 "geyser": (.9, [noise(1.4, 900, 3200, 1.3, 1.5, .04, high=200), tone(1.0, 55, 80, .7, 2, .05)]),
 "crate": (.7, [grains(.25, 24, 900, .6), noise(.12, 2500, 800, .7, 6), tone(.3, 520, 1040, .4, 4, at=.05)]),
 "ring": (.55, [tone(.45, f, f, .5, 5, .004, harm=(1, .3, .15), at=i * .06) for i, f in enumerate((784, 988, 1319))]),
 "points": (.5, [tone(.3, f, f, .5, 5, .004, harm=(1, .4, .2), at=i * .055) for i, f in enumerate((523, 659))]),
 "count": (.6, [tone(.22, 330, 330, .8, 5, harm=(1, .5, .3, .2))]),
 "go": (.8, [tone(.8, 660, 660, .7, 3, harm=(1, .5, .3, .2)), tone(.8, 990, 990, .3, 3), noise(.2, 3000, 800, .4, 6)]),
 "win": (.8, [tone(.9, f, f, .5, 3.5, .01, harm=(1, .5, .3, .15), at=i * .12) for i, f in enumerate((392, 494, 587, 784, 988))]),
 "buy": (.6, [grains(.3, 20, 2200, .4), tone(.3, 880, 880, .5, 5, harm=(1, .5, .3)), tone(.5, 1175, 1175, .5, 5, harm=(1, .5, .3), at=.09)]),
 "click": (.45, [tone(.06, 340, 260, .8, 5, harm=(1, .5)), grains(.03, 3, 1500, .5, size=.02)]),
}

def looped(x, fade):
    """Lets the end run into the beginning, so the sound can go on for ever."""
    n = int(fade * SR); body = x[:-n]
    for i in range(n): body[i] = x[i] * (i / n) ** .5 + x[len(body) + i] * (1 - i / n) ** .5
    return body

def engine(f, rough):
    """One second and a bit of a small, angry engine: every beat rings through a pipe."""
    r = random.Random(rough); n = SR; out = [0.0] * n
    for h, a in ((1, 1), (2, .8), (3, .55), (4, .5), (5, .28), (6, .3), (8, .2), (10, .12), (12, .08)):
        p = r.random()
        for half, b in ((h * f, a), ((h - .5) * f, a * .45)):
            w = round(half)              # whole waves only, so it loops
            for i in range(n): out[i] += b * math.sin(math.tau * (w * i / SR + p))
    out = [math.tanh(v * 1.1) for v in out]
    a = 0.0
    for i in range(n):
        a += .4 * (r.uniform(-1, 1) - a)
        out[i] += a * .22 * (1 + math.sin(math.tau * round(f) * i / SR))
    return out

def rush(d, lo, high, wob):
    r = random.Random(lo); a = b = h = 0.0; out = []
    for i in range(int((d + .5) * SR)):
        c = 1 - math.exp(-math.tau * lo * (1 + wob * math.sin(math.tau * i / SR * .7)) / SR)
        a += c * (r.uniform(-1, 1) - a); b += c * (a - b); h += (1 - math.exp(-math.tau * high / SR)) * (b - h)
        out.append(b - h)
    return looped(out, .5)

def song(kind):
    """A mountain rally band: plucked strings, a stomping kick, bass, and a fiddle on top."""
    r = random.Random(kind); bpm = 156 if kind == "race" else 100
    beat = 60 / bpm; bars = 16; total = int(bars * 4 * beat * SR); out = [0.0] * total
    def put(at, x, v):
        o = int(at * SR)
        for i, s in enumerate(x): out[(o + i) % total] += s * v
    cache = {}
    def pluck(m, d, bright):
        k = (m, d, bright)
        if k not in cache:
            f = 440 * 2 ** ((m - 69) / 12); n = max(2, int(SR / f)); buf = [r.uniform(-1, 1) for _ in range(n)]; x = []; p = 0.0
            for i in range(int(d * SR)):
                j = i % n; v = buf[j]; x.append(v); buf[j] = (bright * v + (1 - bright) * p) * .996; p = v
            e = int(.02 * SR)
            for i in range(e): x[-1 - i] *= i / e
            cache[k] = x
        return cache[k]
    def bass(m, d):
        k = ("b", m, d)
        if k not in cache:
            f = 440 * 2 ** ((m - 69) / 12)
            cache[k] = [math.tanh(1.6 * (math.sin(math.tau * f * i / SR) + .5 * math.sin(math.tau * 2 * f * i / SR) + .25 * math.sin(math.tau * 3 * f * i / SR))) * math.exp(-2.2 * i / SR / d) * min(1, i / 90) * min(1, (d * SR - i) / 300) for i in range(int(d * SR))]
        return cache[k]
    def fiddle(m, d):
        f = 440 * 2 ** ((m - 69) / 12); ph = 0.0; x = []
        for i in range(int(d * SR)):
            t = i / SR; ph += f * (1 + .006 * math.sin(math.tau * 5.6 * t) * min(1, t * 4)) / SR
            x.append((sum(math.sin(math.tau * ph * h) / h for h in range(1, 7))) * min(1, t * 14) * min(1, (d - t) * 12) * .5)
        return x
    kick = [math.sin(math.tau * (48 * i / SR + 9 * (1 - math.exp(-i / SR * 34)))) * math.exp(-i / SR * 13) for i in range(int(.3 * SR))]
    snare = [r.uniform(-1, 1) * math.exp(-i / SR * 24) + .6 * math.sin(math.tau * 190 * i / SR) * math.exp(-i / SR * 28) for i in range(int(.2 * SR))]
    hat = []; p = 0.0
    for i in range(int(.06 * SR)):
        v = r.uniform(-1, 1); hat.append((v - p) * math.exp(-i / SR * 90)); p = v
    # D minor, with a lift to F and C
    chords = [(50, (62, 65, 69)), (50, (62, 65, 69)), (53, (60, 65, 69)), (48, (60, 64, 67)), (50, (62, 65, 69)), (46, (58, 62, 65)), (48, (60, 64, 67)), (50, (62, 65, 69))]
    if kind == "menu": chords = [(53, (65, 69, 72)), (50, (62, 65, 69)), (46, (58, 65, 70)), (48, (60, 64, 67)), (53, (65, 69, 72)), (46, (62, 65, 70)), (48, (60, 64, 70)), (53, (60, 65, 69))]
    tunes = {"race": [(74, 1), (72, .5), (69, .5), (72, 1), (69, 1), (67, .5), (69, .5), (72, 1), (69, 2), (77, 1), (76, .5), (74, .5), (72, 1), (69, 1), (70, 1), (72, 1), (74, 2)],
             "menu": [(77, 1.5), (76, .5), (72, 2), (69, 1.5), (72, .5), (74, 2), (74, 1), (72, 1), (70, 2), (67, 1), (70, 1), (72, 2)]}[kind]
    for b in range(bars):
        root, notes = chords[b % 8]; t0 = b * 4 * beat; busy = kind == "race"
        roll = [notes[0], notes[2], notes[1] + 12, notes[2], notes[0] + 12, notes[2], notes[1], notes[2]]
        for e in range(16 if busy else 8):
            step = beat / 4 if busy else beat / 2
            if busy and b % 8 == 7 and e > 11: continue
            put(t0 + e * step, pluck(roll[e % 8] + (12 if b >= 8 and e % 4 == 0 else 0), .5 if busy else .9, .62 if busy else .5), .3 if e % 4 == 0 else .2)
        for q in range(4):
            if busy or q % 2 == 0: put(t0 + q * beat, kick, .85 if busy else .5)
            if q % 2: put(t0 + q * beat, snare, .3 if busy else .1)
            put(t0 + (q + .5) * beat, hat, .22 if busy else .12)
            if busy: put(t0 + (q + .25) * beat, hat, .08); put(t0 + (q + .75) * beat, hat, .1)
            if busy:
                put(t0 + q * beat, bass(root - 12, beat * .5), .42); put(t0 + (q + .5) * beat, bass(root - 12 + (7 if q == 3 else 0), beat * .45), .34)
            elif q % 2 == 0: put(t0 + q * beat, bass(root - 12, beat * 1.7), .38)
    at = (8 if kind == "race" else 4) * 4 * beat; end = total / SR
    while at < end - .01:
        for m, d in tunes:
            if at >= end - .01: break
            put(at, fiddle(m, d * beat * .95), .13 if kind == "race" else .1); at += d * beat
    return out

LONG = {"engine": (.75, lambda: engine(74, 3)), "engine_big": (.85, lambda: engine(44, 5)), "jet": (.8, lambda: rush(1.5, 1500, 120, .15)), "wind": (.7, lambda: rush(3, 600, 90, .4)),
        "race": (.8, lambda: song("race")), "menu": (.7, lambda: song("menu"))}

def bake(name):
    if name in LONG: loud, x = LONG[name][0], LONG[name][1]()
    else:
        loud, layers = S[name]
        x = render(layers, random.Random(name))
    peak = max(map(abs, x)) or 1
    x = [math.tanh(1.6 * v / peak) / math.tanh(1.6) * loud * .92 for v in x]
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in x))
    rms = math.sqrt(sum(v * v for v in x) / len(x))
    return f"{name} {len(x)/SR:.2f}s rms {rms:.2f}"

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(4) as p:
        print("  ".join(p.map(bake, [n for n in list(LONG) + list(S) if len(sys.argv) < 2 or n in sys.argv[1:]])))
