#!/usr/bin/env python3
"""Synthesises every sound in the game (original work, no samples).
Run from the project root:  python3 tools/generate_audio.py"""
import math, random, struct, wave, os
from multiprocessing import Pool

SR = 22050
OUT = "assets/audio"
random.seed(7)


def save(name, s, peak=0.85):
    m = max(1e-6, max(abs(x) for x in s))
    with wave.open(f"{OUT}/{name}.wav", "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(x / m * peak * 32767)) for x in s))


def buf(sec): return [0.0] * int(SR * sec)


def noise(sec, decay, low=1.0, attack=0.002):
    """Decaying noise through a one-pole low-pass (low=1 is unfiltered)."""
    out, y = buf(sec), 0.0
    for i in range(len(out)):
        t = i / SR
        y += (random.uniform(-1, 1) - y) * low
        out[i] = y * math.exp(-t * decay) * min(1, t / attack)
    return out


def tone(sec, f0, f1, decay, kind="sine", attack=0.004):
    out, ph = buf(sec), 0.0
    for i in range(len(out)):
        t = i / SR
        ph += (f0 + (f1 - f0) * t / sec) / SR
        x = math.sin(2 * math.pi * ph)
        if kind == "tri": x = 2 / math.pi * math.asin(x)
        if kind == "brass": x = sum(math.sin(2 * math.pi * ph * k) / k ** 1.3 for k in range(1, 7))
        out[i] = x * math.exp(-t * decay) * min(1, t / attack)
    return out


def mix(*parts):
    n = max(int(o * SR) + len(s) for s, g, o in parts)
    out = [0.0] * n
    for s, g, o in parts:
        k = int(o * SR)
        for i, x in enumerate(s): out[k + i] += x * g
    return out


def effects():
    save("melee", mix((noise(.16, 45, .9), .6, 0), (tone(.2, 2300, 1900, 26), .35, 0), (tone(.2, 3470, 3100, 34), .2, 0)), .6)
    save("impact", mix((noise(.12, 40, .25), 1, 0), (tone(.14, 190, 90, 26), .8, 0)), .6)
    sw = noise(.2, 14, .5, .03)
    save("arrow", mix((sw, 1, 0), (tone(.09, 620, 260, 40, "tri"), .5, 0)), .45)
    gallop = [(noise(.09, 50, .12), 1.0, k * .085 + (.02 if k % 3 == 0 else 0)) for k in range(7)]
    save("charge", mix(*gallop, (tone(.6, 95, 60, 5), .35, 0)), .8)
    save("death", mix((tone(.22, 330, 90, 13, "tri"), .8, 0), (noise(.15, 28, .2), .5, 0)), .5)
    save("click", mix((tone(.05, 900, 700, 70, "tri"), 1, 0)), .4)
    save("place", mix((tone(.08, 420, 560, 40, "tri"), 1, 0), (noise(.03, 90, .4), .3, 0)), .4)
    save("deny", mix((tone(.1, 200, 180, 18, "tri"), 1, 0), (tone(.12, 160, 140, 18, "tri"), 1, .09)), .5)
    save("horn", mix((tone(.5, 220, 220, 2.5, "brass", .05), 1, 0), (tone(1.0, 330, 330, 2.5, "brass", .05), 1, .38)), .6)
    save("blast", mix((noise(.5, 9, .12), 1, 0), (tone(.45, 90, 34, 8), .9, 0), (noise(.12, 40, .7), .3, 0)), .8)
    save("heal", mix((tone(.35, 660, 670, 9), .6, 0), (tone(.4, 990, 1000, 9), .5, .07)), .4)
    save("coin", mix((tone(.12, 1320, 1320, 22, "tri"), .7, 0), (tone(.3, 1980, 1980, 14, "tri"), .6, .06)), .4)
    save("buy", mix((tone(.12, 440, 460, 18, "tri"), .8, 0), (tone(.25, 660, 680, 12, "tri"), .8, .08), (tone(.35, 990, 990, 10), .4, .16)), .45)
    save("whoosh", noise(.32, 9, .25, .1), .35)
    # War begins: a drum roll that speeds up, then two horn calls.
    roll, at, gap = [], 0.0, .2
    while at < 1.15:
        roll.append((taiko(.5, .7), .35 + at * .5, at)); at += gap; gap = max(.055, gap * .82)
    save("war_start", mix(*roll, (taiko(1.4, 1), 1.3, 1.25), (tone(.45, 220, 220, 2.2, "brass", .04), .5, .35),
                          (tone(.35, 294, 294, 2.2, "brass", .04), .5, .82), (tone(1.7, 440, 440, 1.6, "brass", .04), .55, 1.25),
                          (tone(1.7, 330, 330, 1.6, "brass", .04), .45, 1.25)), .85)
    v = [(262, 0), (330, .16), (392, .32), (523, .5), (659, .5), (784, .5)]
    save("victory", mix(*[(tone(1.5 if o == .5 else .4, f, f, 2.2, "brass", .02), .5, o) for f, o in v]), .7)
    d = [(294, 0), (277, .35), (220, .7), (147, .7)]
    save("defeat", mix(*[(tone(1.6 if o == .7 else .6, f, f * .98, 2, "brass", .04), .6, o) for f, o in d]), .6)


def hz(midi): return 440 * 2 ** ((midi - 69) / 12)


def taiko(sec, hard):
    return mix((tone(sec, 98, 46, 9), 1, 0), (tone(sec * .6, 180, 70, 22), .4 * hard, 0), (noise(.05, 70, .35), .4 * hard, 0))


def string(sec, midi, decay=.3, attack=.25):
    """Three slightly detuned voices."""
    f = hz(midi)
    return mix(*[(tone(sec, f * d, f * d, decay, "tri", attack), .36, 0) for d in (.9965, 1, 1.0038)])


class Loop:
    """A buffer whose note tails wrap round to the start, so it repeats without a seam."""
    def __init__(self, bpm, bars, beats=4):
        self.beat = 60 / bpm
        self.out = [0.0] * int(bars * beats * self.beat * SR)
        self.cache = {}

    def add(self, key, make, gain, at):
        if key not in self.cache: self.cache[key] = make()
        k, n, out = int(at * self.beat * SR), len(self.out), self.out
        for i, x in enumerate(self.cache[key]): out[(k + i) % n] += x * gain

    def tune(self, notes, gain, kind="brass", decay=1.6):
        for start, length, m in notes:
            sec = length * self.beat + .35
            self.add(("t", m, length, kind), lambda: tone(sec, hz(m), hz(m), decay, kind, .035), gain, start)


AM, F, C, G, DM, E = (57, 60, 64), (53, 57, 60), (48, 55, 64), (55, 59, 62), (50, 57, 65), (52, 56, 59)
BB, GM, FM = (58, 62, 65), (55, 58, 62), (53, 56, 60)


def pads(L, chords, gain, low=.4):
    for b, ch in enumerate(chords):
        sec = 4.5 * L.beat
        L.add(("b", ch[0]), lambda: tone(sec, hz(ch[0] - 12), hz(ch[0] - 12), .5, "tri", .05), low, b * 4)
        for m in ch: L.add(("p", m), lambda: string(sec, m), gain, b * 4)


def plucks(L, chords, gain, steps, decay=8):
    for b, ch in enumerate(chords):
        for k, s in enumerate(steps):
            if s is None: continue
            m = ch[s % 3] + 12 * (1 + s // 3)
            L.add(("k", m, decay), lambda: tone(.5, hz(m), hz(m), decay, "tri"), gain, b * 4 + k * 4 / len(steps))


def track_menu():
    ch = [AM, F, C, G, AM, F, DM, E]
    L = Loop(76, 8); pads(L, ch, .15); plucks(L, ch, .13, [0, 2, 1, 3, 2, 4, 3, 1])
    L.tune([(0, 2, 69), (2, 1, 72), (3, 1, 71), (4, 3, 69), (8, 2, 67), (10, 2, 64), (12, 3, 62), (16, 2, 69), (18, 2, 76),
            (20, 3, 72), (24, 2, 74), (26, 1, 72), (27, 1, 71), (28, 3, 68)], .12)
    save("music_menu", L.out, .5)


def track_deploy():
    """Calm and thoughtful: planning the battle."""
    ch = [DM, BB, F, C, DM, GM, BB, C, DM, BB]
    L = Loop(88, 10); pads(L, ch, .17, .3); plucks(L, ch, .16, [0, None, 2, 4, None, 3, 2, None], 5)
    for b in range(10):
        L.add("tk", lambda: taiko(.5, .2), .28, b * 4)
        L.add("tk", lambda: taiko(.5, .2), .16, b * 4 + 2.5)
        for q in range(8): L.add("sh", lambda: noise(.05, 80, .8), .05 if q % 2 else .025, b * 4 + q / 2)
    L.tune([(4, 1, 74), (5, 1, 77), (6, 2, 74), (12, 3, 72), (20, 1, 74), (21, 1, 79), (22, 2, 77), (28, 3, 76), (36, 2, 74), (38, 2, 69)], .13, "sine", .9)
    save("music_deploy", L.out, .5)


def track_battle():
    """Fast war drums, a galloping bass and a horn theme."""
    ch = [AM, AM, F, G, AM, AM, DM, E, F, G, C, AM, DM, F, E, E]
    L = Loop(138, 16); pads(L, ch, .1, .2)
    for b, c in enumerate(ch):
        for q in range(4):
            for k, g in ((0, 1), (.5, .6), (.75, .75)):
                m = c[0] - 12
                L.add(("bs", m), lambda: tone(.2, hz(m), hz(m), 10, "brass"), .2 * g, b * 4 + q + k)
        for q, g in ((0, 1), (.75, .5), (1.5, .75), (2, .95), (2.75, .5), (3, .6), (3.5, .75)):
            L.add("tk", lambda: taiko(.45, 1), .62 * g, b * 4 + q)
        for q in (1, 3): L.add("sn", lambda: noise(.14, 26, .6), .2, b * 4 + q)
        for q in range(8): L.add("hh", lambda: noise(.03, 120, 1), .05, b * 4 + q / 2)
        if b % 4 == 3:
            for q in range(6): L.add("tk", lambda: taiko(.45, 1), .3 + q * .07, b * 4 + 2.5 + q / 4)
    plucks(L, ch, .07, [0, 2, 4, 2, 3, 2, 4, 1], 11)
    L.tune([(0, 1.5, 69), (1.5, .5, 69), (2, 1, 72), (3, 1, 74), (4, 3, 76), (8, 1.5, 77), (9.5, .5, 76), (10, 2, 72), (12, 3, 74),
            (16, 1.5, 69), (17.5, .5, 72), (18, 2, 76), (20, 3, 81), (24, 2, 77), (26, 2, 74), (28, 3, 76), (32, 1, 77), (33, 1, 77),
            (34, 2, 81), (36, 3, 79), (40, 2, 76), (42, 2, 79), (44, 3, 76), (48, 2, 74), (50, 2, 77), (52, 3, 72), (56, 4, 71), (60, 3.5, 68)], .15)
    save("music_battle", L.out, .6)


def track_victory():
    """A bright march for the results screen."""
    ch = [C, G, AM, F, C, F, G, C]
    L = Loop(104, 8); pads(L, ch, .15, .35); plucks(L, ch, .12, [0, 1, 2, 3, 4, 3, 2, 1])
    for b in range(8):
        for q, g in ((0, .8), (2, .7), (3, .35), (3.5, .35)): L.add("tk", lambda: taiko(.45, .5), .5 * g, b * 4 + q)
        for q in (1, 3, 3.25, 3.5): L.add("sn", lambda: noise(.1, 34, .6), .1, b * 4 + q)
    L.tune([(0, 1.5, 67), (1.5, .5, 67), (2, 2, 72), (4, 3, 74), (8, 1.5, 76), (9.5, .5, 74), (10, 2, 72), (12, 3, 69), (16, 1.5, 67), (17.5, .5, 72),
            (18, 2, 76), (20, 2, 77), (22, 2, 76), (24, 2, 74), (26, 1, 71), (27, 1, 74), (28, 3.5, 72)], .16)
    save("music_victory", L.out, .5)


def track_defeat():
    """Slow and low, with a lonely melody."""
    ch = [DM, GM, DM, FM, BB, (57, 61, 64)]
    L = Loop(58, 6); pads(L, ch, .22, .45)
    for b in range(6): L.add("tk", lambda: taiko(1.2, .1), .3, b * 4)
    L.tune([(0, 3, 74), (3, 1, 72), (4, 3, 70), (8, 2, 69), (10, 2, 65), (12, 3, 68), (16, 2, 70), (18, 2, 74), (20, 3.5, 73)], .13, "sine", .5)
    save("music_defeat", L.out, .5)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with Pool(6) as pool:
        jobs = [pool.apply_async(f) for f in (effects, track_menu, track_deploy, track_battle, track_victory, track_defeat)]
        for j in jobs: j.get()
    print("wrote", len([f for f in os.listdir(OUT) if f.endswith(".wav")]), "files to", OUT)
