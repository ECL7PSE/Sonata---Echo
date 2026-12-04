"""Generate the eight duel tracks.

Run with plain Python 3 (stdlib only):

    python tools/gen_battle_music.py

Each species gets its own key, tempo and groove. The tempo here MUST match
SPECIES_STYLE[key]["bpm"] in scripts/battle/battle.gd - the notes fall on this
grid.

Each species also gets its own VOICE, so the duels sound like different
creatures and not one band in eight tempos:

    rat        sewer skitter: swung ticks, woodblock knocks, walking bass
    mushroom   spore dance: deep slow stomp, shaker, choir pads, flute lead
    slime      wet dungeon bounce: water blips, rubbery plop bass, dub echo
    flying_eye floating menace: soft rims, airy swells, drone bass, echo lead
    goblin     junkyard stomp: metal clangs, clanky hats, saw bass, stab lead
    bat        flutter: swung sixteenths, open flutters, pizz lead in echo
    skeleton   bone march: castanets, rattle snare, oom-pah bass, bells
    mimic      cursed music box: plucked arps with tritone bites, detuned chords

The loops are seamless: voices are summed modulo the buffer, so decays and
echo tails that run past the end wrap into the start instead of clicking.
"""

import math
import os
import random
import struct
import wave

SR = 22050
BARS = 8
BEATS_PER_BAR = 4
STEPS_PER_BAR = 16  # sixteenth notes

# semitone offsets from the root
MODES = {
    "minor": [0, 2, 3, 5, 7, 8, 10],
    "harmonic": [0, 2, 3, 5, 7, 8, 11],
    "phrygian": [0, 1, 3, 5, 7, 8, 10],
    "dorian": [0, 2, 3, 5, 7, 9, 10],
}

# One chord per bar, in scale degrees.
PROGRESSIONS = [
    [0, 5, 3, 4],  # i - VI - iv - v
    [0, 3, 4, 0],  # i - iv - v - i
    [0, 5, 2, 4],  # i - VI - III - v
    [0, 2, 5, 4],  # i - III - VI - v
]

# bpm MUST equal SPECIES_STYLE[key]["bpm"] in scripts/battle/battle.gd.
PROFILES = {
    "rat": dict(root=220.00, mode="minor", bpm=124, seed=11),
    "mushroom": dict(root=196.00, mode="dorian", bpm=112, seed=22),
    "slime": dict(root=155.56, mode="phrygian", bpm=128, seed=33),
    "flying_eye": dict(root=233.08, mode="minor", bpm=134, seed=44),
    "goblin": dict(root=130.81, mode="minor", bpm=140, seed=55),
    "bat": dict(root=164.81, mode="harmonic", bpm=144, seed=66),
    "skeleton": dict(root=146.83, mode="minor", bpm=150, seed=77),
    "mimic": dict(root=185.00, mode="harmonic", bpm=156, seed=88),
}


def semis(root, n):
    return root * (2.0 ** (n / 12.0))


def place(buf, start, samples, gain=1.0):
    """Add a rendered voice into the loop, wrapping the tail to the start."""
    n = len(buf)
    for i, v in enumerate(samples):
        buf[(start + i) % n] += v * gain


def triad(mode, degree):
    """Diatonic triad on a scale degree, as semitone offsets from the root."""
    def at(d):
        return mode[d % 7] + 12 * (d // 7)
    return [at(degree), at(degree + 2), at(degree + 4)]


# ------------------------------------------------------------------ voices

def kick(buf, start, gain, f_start=170.0, f_end=48.0, decay=13.0, dur=0.22):
    """Thump: pitch drops fast, body dies quickly."""
    n = int(dur * SR)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR
        f = f_end + (f_start - f_end) * math.exp(-32.0 * t)
        phase += 2.0 * math.pi * f / SR
        out.append(math.sin(phase) * math.exp(-decay * t) * min(1.0, t / 0.002))
    place(buf, start, out, gain)


def snare(buf, start, gain, rnd, body=190.0, decay=26.0, rattle=False):
    """Backbeat: a body tone plus a short hiss of noise."""
    n = int(0.17 * SR)
    out = []
    for i in range(n):
        t = i / SR
        hiss = rnd.uniform(-1.0, 1.0) * math.exp(-decay * t)
        b = math.sin(2.0 * math.pi * body * t) * math.exp(-30.0 * t) * 0.6
        out.append((hiss * 0.8 + b) * min(1.0, t / 0.002))
    place(buf, start, out, gain)
    if rattle:
        place(buf, start + int(0.013 * SR), out, gain * 0.5)


def hat(buf, start, gain, rnd, open_hat=False):
    """Tick: high noise, no body, gone in a blink."""
    dur = 0.11 if open_hat else 0.035
    n = int(dur * SR)
    out = []
    prev = 0.0
    for i in range(n):
        t = i / SR
        noise = rnd.uniform(-1.0, 1.0)
        bright = noise - prev  # crude high-pass, keeps it sibilant
        prev = noise
        out.append(bright * math.exp(-55.0 * t) * (0.55 if open_hat else 0.4))
    place(buf, start, out, gain)


def shaker(buf, start, gain, rnd):
    """Soft sand tick: slower attack than a hat, gentler hiss."""
    n = int(0.07 * SR)
    out = []
    prev = 0.0
    for i in range(n):
        t = i / SR
        noise = rnd.uniform(-1.0, 1.0)
        bright = 0.6 * (noise - prev) + 0.4 * noise
        prev = noise
        env = min(1.0, t / 0.006) * math.exp(-30.0 * t)
        out.append(bright * env)
    place(buf, start, out, gain)


def tom(buf, start, gain, rnd):
    """Muffled drum: low body with a slight pitch drop."""
    f = rnd.uniform(95.0, 130.0)
    n = int(0.28 * SR)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR
        f2 = f * (1.0 - 0.25 * t / 0.28)
        phase += 2.0 * math.pi * f2 / SR
        out.append(math.sin(phase) * math.exp(-11.0 * t) * min(1.0, t / 0.003))
    place(buf, start, out, gain)


def woodblock(buf, start, gain):
    """Dry knock: one high partial, gone instantly."""
    f = 820.0
    n = int(0.06 * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = math.sin(2.0 * math.pi * f * t) + 0.4 * math.sin(2.0 * math.pi * f * 2.5 * t)
        out.append(s * math.exp(-45.0 * t) * min(1.0, t / 0.001))
    place(buf, start, out, gain)


def castanet(buf, start, gain, rnd):
    """Two wooden clicks, the second softer."""
    for k, (off, g) in enumerate([(0.0, 1.0), (0.019, 0.55)]):
        n = int(0.035 * SR)
        out = []
        for i in range(n):
            t = i / SR
            click = (rnd.uniform(-1.0, 1.0) - 0.5 * math.sin(2.0 * math.pi * 1400.0 * t))
            out.append(click * math.exp(-75.0 * t) * min(1.0, t / 0.0008) * g)
        place(buf, start + int(off * SR), out, gain)


def clang(buf, start, gain, rnd):
    """Junk-yard metal: inharmonic partials with a noisy attack."""
    base = rnd.uniform(240.0, 380.0)
    n = int(0.5 * SR)
    out = []
    parts = [(1.0, 1.0, 9.0), (2.76, 0.5, 12.0), (5.40, 0.3, 16.0), (8.93, 0.18, 21.0)]
    for i in range(n):
        t = i / SR
        s = 0.0
        for mult, amp, dec in parts:
            s += amp * math.sin(2.0 * math.pi * base * mult * t) * math.exp(-dec * t)
        s += 0.3 * rnd.uniform(-1.0, 1.0) * math.exp(-60.0 * t)
        out.append(s * min(1.0, t / 0.002))
    place(buf, start, out, gain)


def blip(buf, start, gain, rnd):
    """Water drip: a sine that dives down, wet and round."""
    f0 = rnd.uniform(700.0, 950.0)
    n = int(0.09 * SR)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / SR
        f = f0 * (1.0 - 0.75 * min(1.0, t / 0.06))
        phase += 2.0 * math.pi * f / SR
        out.append(math.sin(phase) * math.exp(-22.0 * t) * min(1.0, t / 0.002))
    place(buf, start, out, gain)


def rim(buf, start, gain, rnd):
    """Soft rim click: a sliver of noise around a thin tone."""
    n = int(0.05 * SR)
    out = []
    for i in range(n):
        t = i / SR
        s = 0.5 * rnd.uniform(-1.0, 1.0) * math.exp(-70.0 * t)
        s += 0.7 * math.sin(2.0 * math.pi * 900.0 * t) * math.exp(-40.0 * t)
        out.append(s * min(1.0, t / 0.001))
    place(buf, start, out, gain)


def tone(buf, start, dur, freq, gain, partials, decay, attack=0.004,
         glide_from=1.0, glide_time=0.06, vib=0.0, vib_hz=5.5):
    """Generic pitched voice.

    partials: list of (multiplier, amplitude). glide_from > 1 slides down to
    the pitch (the plop). vib is vibrato depth as a fraction of the frequency.
    """
    n = max(1, int(dur * SR))
    out = []
    phase = [0.0] * len(partials)
    for i in range(n):
        t = i / SR
        g = glide_from + (1.0 - glide_from) * min(1.0, t / glide_time) if glide_from != 1.0 else 1.0
        v = 1.0 + vib * math.sin(2.0 * math.pi * vib_hz * t)
        s = 0.0
        for k, (mult, amp) in enumerate(partials):
            phase[k] += 2.0 * math.pi * freq * g * v * mult / SR
            s += amp * math.sin(phase[k])
        env = math.exp(-decay * t) * min(1.0, t / attack)
        out.append(s * env)
    place(buf, start, out, gain)


BASS_TONES = {
    # round electric-ish
    "sine": [(1.0, 1.0), (2.0, 0.28), (3.0, 0.10)],
    # pure sub
    "sub": [(1.0, 1.0)],
    # gritty
    "saw": [(1.0, 1.0), (2.0, 0.45), (3.0, 0.30), (4.0, 0.20),
            (5.0, 0.14), (6.0, 0.10), (7.0, 0.07)],
}


def bass(buf, start, dur, freq, gain, kind="sine", decay=4.2, glide_from=1.0):
    tone(buf, start, dur, freq, gain, BASS_TONES[kind], decay,
         attack=0.004, glide_from=glide_from, glide_time=0.08)


def drone(buf, start, dur, freq, gain):
    """Slow-breathing saw swell: the flying eye's floor."""
    partials = [(n, 1.0 / (n ** 1.4)) for n in range(1, 7)]
    n = int(dur * SR)
    out = []
    phases = [0.0] * len(partials)
    for i in range(n):
        t = i / SR
        s = 0.0
        for k, (mult, amp) in enumerate(partials):
            phases[k] += 2.0 * math.pi * freq * mult / SR
            s += amp * math.sin(phases[k])
        env = min(1.0, t / (0.7 * dur)) * (1.0 - 0.4 * max(0.0, (t - 0.7 * dur) / (0.3 * dur)))
        out.append(s * env)
    place(buf, start, out, gain)


def pad(buf, start, dur, freqs, gain, attack):
    """Detuned-choir pad: three notes, each a tiny chorus of three sines."""
    n = max(1, int(dur * SR))
    out = []
    for i in range(n):
        t = i / SR
        s = 0.0
        for f in freqs:
            s += (math.sin(2.0 * math.pi * f * 0.994 * t)
                  + math.sin(2.0 * math.pi * f * t)
                  + math.sin(2.0 * math.pi * f * 1.007 * t)) / 3.0
        s /= len(freqs)
        env = min(1.0, t / attack) * math.exp(-2.2 * t / dur)
        out.append(s * env)
    place(buf, start, out, gain)


LEAD_TONES = {
    # bright square-ish hum
    "square": [(1.0, 1.0), (3.0, 0.35), (5.0, 0.12)],
    # soft whistle
    "flute": [(1.0, 1.0), (2.0, 0.15)],
    # plucked string / music box
    "box": [(1.0, 1.0), (4.2, 0.40), (6.8, 0.18)],
    # glassy bell
    "bell": [(1.0, 1.0), (2.0, 0.35), (2.76, 0.22), (5.40, 0.10)],
}


def lead(buf, start, dur, freq, gain, kind="square", decay=3.4,
         attack=0.005, vib=0.0, vib_hz=5.5):
    tone(buf, start, dur, freq, gain, LEAD_TONES[kind], decay,
         attack=attack, vib=vib, vib_hz=vib_hz)


def echo_pass(buf, delay_s, fb):
    """Whole-loop feedback delay; the wrap keeps the tail seamless."""
    d = max(1, int(delay_s * SR))
    n = len(buf)
    for i in range(n):
        buf[i] += buf[(i - d) % n] * fb


def swung(step_idx, step_s, swing):
    """Delay every other sixteenth by the swing amount."""
    if step_idx % 2 == 1:
        return step_idx + swing * 0.5
    return float(step_idx)


# ------------------------------------------------------------------ build

def _drums(buf, bar_start, step, rnd, kick_steps, kick_kw, kick_gain,
           snare_steps, snare_gain, snare_kw, hat_steps, hat_gain, hat_swing):
    for s in kick_steps:
        kick(buf, bar_start + int(swung(s, step, 0.0) * step * SR), kick_gain, **kick_kw)
    for s in snare_steps:
        if snare_gain > 0.0:
            snare(buf, bar_start + int(swung(s, step, 0.0) * step * SR), snare_gain, rnd, **snare_kw)
    for s in hat_steps:
        if rnd.random() < 0.86:
            hat(buf, bar_start + int(swung(s, step, hat_swing) * step * SR), hat_gain, rnd)


def _bass_run(buf, bar_start, step, rnd, steps, shape, root_tone, p, kind,
              gain, decay, dur_mult=1.6):
    for i, s in enumerate(steps):
        if rnd.random() > 0.8:
            continue
        n = root_tone + shape[i % len(shape)]
        bass(buf, bar_start + int(s * step * SR), step * dur_mult,
             semis(p["root"], n - 24), gain, kind=kind, decay=decay)


def arrange(key, buf, bar_start, b, bar_len, beat, step, chords, p, rnd):
    """One bar of one species. Everything that makes the creature itself."""
    root_tone = chords[b][0]
    bar = int(bar_len * SR)
    mode = MODES[p["mode"]]

    if key == "rat":
        _drums(buf, bar_start, step, rnd,
               [0, 8] + ([10] if rnd.random() < 0.3 else []), dict(f_start=160.0, decay=15.0),
               0.55, [4, 12], 0.0, dict(), [], 0.0, 0.12)
        for s in [4, 12]:
            woodblock(buf, bar_start + int(s * step * SR), 0.30)
        for s in range(16):
            if rnd.random() < 0.75:
                hat(buf, bar_start + int(swung(s, step, 0.12) * step * SR), 0.12, rnd)
        _bass_run(buf, bar_start, step, rnd, [0, 3, 6, 8, 11, 14],
                  [0, 0, 3, 5, 7, 12], root_tone, p, "sine", 0.40, 5.0)
        for s in [2, 10]:
            if rnd.random() < 0.4:
                freqs = [semis(p["root"], c + 12) for c in chords[b]]
                pad(buf, bar_start + int(s * step * SR), step * 1.1, freqs, 0.10, 0.004)
        for half in range(2):
            if rnd.random() > 0.5:
                continue
            s0 = rnd.choice([0, 2, 4, 6])
            n = chords[min(BARS - 1, b + half)][rnd.randrange(3)] + (12 if half else 0)
            lead(buf, bar_start + int((half * 8 + s0) * step * SR), beat * 0.35,
                 semis(p["root"], n + 24), 0.17, kind="square", decay=8.0)

    elif key == "mushroom":
        for s in [0, 8]:
            kick(buf, bar_start + int(s * step * SR), 0.62,
                 f_start=110.0, f_end=38.0, decay=9.0, dur=0.30)
        if rnd.random() < 0.6:
            tom(buf, bar_start + int(14 * step * SR), 0.22, rnd)
        for s in [2, 6, 10, 14]:
            shaker(buf, bar_start + int(s * step * SR), 0.11, rnd)
        for s in [0, 8]:
            bass(buf, bar_start + int(s * step * SR), beat * 1.6,
                 semis(p["root"], root_tone - 36), 0.50, kind="sub", decay=2.4)
        for s in [0, 8]:
            freqs = [semis(p["root"], c + 12) for c in chords[b]]
            pad(buf, bar_start + int(s * step * SR), beat * 1.7, freqs, 0.15, 0.22)
        if rnd.random() < 0.45:
            n = chords[b][rnd.randrange(3)]
            lead(buf, bar_start + int(rnd.choice([2, 4, 6, 10]) * step * SR), beat * 0.9,
                 semis(p["root"], n + 12), 0.20, kind="flute", decay=1.4,
                 attack=0.07, vib=0.012, vib_hz=4.6)

    elif key == "slime":
        for s in [0, 10]:
            kick(buf, bar_start + int(s * step * SR), 0.62,
                 f_start=100.0, f_end=35.0, decay=8.0, dur=0.30)
        for s in [4, 12]:
            blip(buf, bar_start + int(s * step * SR), 0.28, rnd)
        for s in [0, 7, 8]:
            if rnd.random() < 0.75:
                bass(buf, bar_start + int(s * step * SR), step * 2.2,
                     semis(p["root"], root_tone - 24), 0.48, kind="sub",
                     decay=4.5, glide_from=1.7)
        for s in [6, 14]:
            if rnd.random() < 0.45:
                freqs = [semis(p["root"], c + 12) for c in chords[b][:2]]
                pad(buf, bar_start + int(s * step * SR), step * 1.4, freqs, 0.11, 0.01)
        if rnd.random() < 0.55:
            n = chords[b][rnd.randrange(3)] + 12
            lead(buf, bar_start + int(rnd.choice([0, 3, 6]) * step * SR), beat * 0.5,
                 semis(p["root"], n), 0.16, kind="square", decay=5.0)

    elif key == "flying_eye":
        for s in [0, 8]:
            kick(buf, bar_start + int(s * step * SR), 0.42)
        for s in [4, 12]:
            rim(buf, bar_start + int(s * step * SR), 0.24, rnd)
        for s in [2, 6, 10, 14]:
            shaker(buf, bar_start + int(s * step * SR), 0.09, rnd)
        drone(buf, bar_start, beat * 3.6, semis(p["root"], root_tone - 12), 0.30)
        if b % 2 == 1:
            freqs = [semis(p["root"], c + 12) for c in [chords[b][0], chords[b][1] + 1]]
            pad(buf, bar_start + int(8 * step * SR), beat * 1.8, freqs, 0.10, beat * 0.35)
        if rnd.random() < 0.6:
            n = chords[b][rnd.randrange(3)] + 12
            lead(buf, bar_start + int(rnd.choice([0, 4, 6, 10]) * step * SR), beat * 1.1,
                 semis(p["root"], n + 12), 0.16, kind="flute", decay=1.8,
                 attack=0.10, vib=0.008, vib_hz=5.0)

    elif key == "goblin":
        _drums(buf, bar_start, step, rnd,
               [0, 3, 8, 11], dict(f_start=150.0, decay=12.0),
               0.55, [], 0.0, dict(), [], 0.0, 0.0)
        for s in [4, 12]:
            clang(buf, bar_start + int(s * step * SR), 0.20, rnd)
        for s in range(0, 16, 2):
            if rnd.random() < 0.8:
                hat(buf, bar_start + int(s * step * SR), 0.13, rnd)
        for i, s in enumerate([0, 2, 4, 6, 8, 10, 12, 14]):
            if rnd.random() < 0.3:
                continue
            n = root_tone + [0, 0, 10, 0, 12, 10, 0, 7][i]
            bass(buf, bar_start + int(s * step * SR), step * 1.4,
                 semis(p["root"], n - 24), 0.30, kind="saw", decay=3.6)
        for s in [6, 14]:
            if rnd.random() < 0.55:
                freqs = [semis(p["root"], c + 12) for c in chords[b]]
                pad(buf, bar_start + int(s * step * SR), step * 1.0, freqs, 0.13, 0.004)
        for s in [0, 3, 6, 10]:
            if rnd.random() < 0.6:
                n = chords[b][rnd.randrange(3)] + 12
                lead(buf, bar_start + int(s * step * SR), beat * 0.3,
                     semis(p["root"], n), 0.19, kind="square", decay=9.0)

    elif key == "bat":
        _drums(buf, bar_start, step, rnd,
               [0, 6, 8, 14], dict(f_start=175.0, decay=14.0),
               0.45, [4, 12], 0.22, dict(), [], 0.0, 0.10)
        for s in range(16):
            if rnd.random() < 0.8:
                hat(buf, bar_start + int(swung(s, step, 0.10) * step * SR), 0.14, rnd)
        if b % 2 == 1:
            hat(buf, bar_start + int(14 * step * SR), 0.13, rnd, open_hat=True)
        _bass_run(buf, bar_start, step, rnd, [0, 3, 6, 8, 10, 14],
                  [0, 0, 7, 12, 0, 7], root_tone, p, "sine", 0.40, 4.5)
        for s in [2, 6, 10, 14]:
            if rnd.random() < 0.4:
                freqs = [semis(p["root"], c + 12) for c in chords[b]]
                pad(buf, bar_start + int(s * step * SR), step * 0.9, freqs, 0.11, 0.004)
        for half in range(2):
            if rnd.random() > 0.65:
                continue
            s0 = rnd.choice([0, 2, 4, 6])
            n = chords[min(BARS - 1, b + half)][rnd.randrange(3)] + (12 if half else 0)
            lead(buf, bar_start + int((half * 8 + s0) * step * SR), beat * 0.22,
                 semis(p["root"], n + 24), 0.17, kind="box", decay=14.0)

    elif key == "skeleton":
        _drums(buf, bar_start, step, rnd,
               [0, 8] + ([6] if rnd.random() < 0.35 else []), dict(f_start=140.0, decay=14.0),
               0.50, [4, 12], 0.26, dict(body=180.0, rattle=True), [], 0.0, 0.0)
        for s in [2, 6, 10, 14]:
            if rnd.random() < 0.5:
                castanet(buf, bar_start + int(s * step * SR), 0.12, rnd)
        for s in [0, 8]:
            bass(buf, bar_start + int(s * step * SR), step * 1.8,
                 semis(p["root"], root_tone - 24), 0.42, kind="sine", decay=5.0)
        for s in [4, 12]:
            fifth = root_tone + 7
            bass(buf, bar_start + int(s * step * SR), step * 1.2,
                 semis(p["root"], fifth - 12), 0.30, kind="sine", decay=6.0)
        if rnd.random() < 0.6:
            n = chords[b][rnd.randrange(3)] + 12
            lead(buf, bar_start + int(rnd.choice([2, 6, 10]) * step * SR), beat * 0.55,
                 semis(p["root"], n), 0.16, kind="bell", decay=5.0)

    elif key == "mimic":
        kick(buf, bar_start + int(0 * step * SR), 0.5)
        kick(buf, bar_start + int(8 * step * SR), 0.45)
        for s in [3, 11]:
            if rnd.random() < 0.7:
                tom(buf, bar_start + int(s * step * SR), 0.26, rnd)
        for s in [4, 12]:
            snare(buf, bar_start + int(s * step * SR), 0.24, rnd)
        for s in [7, 15]:
            if rnd.random() < 0.3:
                snare(buf, bar_start + int(s * step * SR), 0.11, rnd)
        arp = [0, 7, 12, 7]
        for i, s in enumerate(range(0, 16, 2)):
            if rnd.random() < 0.25:
                continue
            n = root_tone + arp[i % 4]
            bass(buf, bar_start + int(s * step * SR), step * 1.1,
                 semis(p["root"], n - 12), 0.32, kind="sine", decay=4.0)
        # the music box: a creeping arp that bites with a tritone
        box_steps = [0, 2, 4, 6, 8, 10, 12, 14] if b % 4 in (0, 1) else [0, 4, 8, 12]
        for i, s in enumerate(box_steps):
            if rnd.random() < 0.2:
                continue
            ch = chords[min(BARS - 1, b + 1)]
            n = ch[i % 3] + 24
            if i % 4 == 3:
                n += 6  # the bait: a tritone glint
            lead(buf, bar_start + int(s * step * SR), beat * 0.35,
                 semis(p["root"], n), 0.17, kind="box", decay=9.0)
        for s in [2, 6, 10, 14]:
            if rnd.random() < 0.4:
                freqs = [semis(p["root"], c + 12) for c in chords[b]]
                pad(buf, bar_start + int(s * step * SR), step * 1.2, freqs, 0.10, 0.004)

    _ = bar  # kept for signature clarity; per-bar length is derived above


def build(key):
    p = PROFILES[key]
    mode = MODES[p["mode"]]
    rnd = random.Random(p["seed"])
    beat = 60.0 / p["bpm"]
    step = beat / 4.0
    bar = BEATS_PER_BAR * beat
    total = int(round(BARS * bar * SR))
    buf = [0.0] * total
    prog = random.Random(p["seed"] + 1).choice(PROGRESSIONS)
    chords = [triad(mode, prog[b % len(prog)]) for b in range(BARS)]

    for b in range(BARS):
        bar_start = int(b * bar * SR)
        arrange(key, buf, bar_start, b, bar, beat, step, chords, p, rnd)

    # per-species space: a little echo gives each cave its own room
    if key == "slime":
        echo_pass(buf, beat * 0.75, 0.42)
    elif key == "flying_eye":
        echo_pass(buf, beat * 0.5, 0.40)
    elif key == "bat":
        echo_pass(buf, beat * 0.375, 0.35)

    # Normalise to loudness: gain toward the RMS target, capped so no single
    # transient buys unlimited gain, then a soft knee keeps peaks under 1.0
    # without flat-topping them.
    rms = math.sqrt(sum(v * v for v in buf) / len(buf)) or 1e-9
    peak = max(1e-9, max(abs(v) for v in buf))
    gain = min(TARGET_RMS / rms, PEAK_CAP / peak)
    return [soft_knee(v * gain) for v in buf]


# Master stage targets. Loudness, not peaks: sparse mixes (drips, sparse
# drones) keep a whisper-level RMS after peak-normalising, which is why the
# first pass played near-inaudible in game.
TARGET_RMS = 0.15   # ~ -16 dBFS, where game music usually sits
PEAK_CAP = 3.0      # never let one transient buy more than this much gain
KNEE = 0.78         # soft-clip ceiling for the final peaks


def soft_knee(v: float) -> float:
    """Transparent below the knee, smooth ceiling at ~1.0 above it."""
    if abs(v) <= KNEE:
        return v
    sign = 1.0 if v > 0 else -1.0
    return sign * (KNEE + (1.0 - KNEE) * math.tanh((abs(v) - KNEE) / (1.0 - KNEE)))


def write(path, samples):
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-32767, min(32767, v * 32767)))) for v in samples))


def main():
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(here, "audio", "battle")
    os.makedirs(out_dir, exist_ok=True)
    for key in sorted(PROFILES):
        samples = build(key)
        path = os.path.join(out_dir, key + ".wav")
        write(path, samples)
        rms = math.sqrt(sum(v * v for v in samples) / len(samples))
        print("%-11s %5.1f s  rms %.3f  %d KB"
              % (key, len(samples) / SR, rms, os.path.getsize(path) // 1024))


if __name__ == "__main__":
    main()
