"""Rendert alle Klänge und Musikschleifen des Synthesizers nach audio/*.wav.

Aufruf: python3 tools/build_audio.py     (benötigt numpy)
Gleiche Klangrezepte wie der WebAudio-Synthesizer der Browser-Version.
"""
import math
import os
import wave

import numpy as np

RATE = 44100
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio"))
FLOOR = 0.0001
GAIN = 0.55 * 1.6          # Master-Pegel mal Sättigung
SFX, MUSIC = 0.7, 0.3
OUT_GAIN = 2.6           # gleichmässig lauter abspeichern, Mischverhältnis bleibt
rng = np.random.default_rng(7)
NOISE = rng.uniform(-1, 1, RATE)
_cache = {}


def _blep(p, inc):
    out = np.zeros_like(p)
    a = p < inc
    u = p[a] / inc[a]
    out[a] = u + u - u * u - 1
    b = p > 1 - inc
    u = (p[b] - 1) / inc[b]
    out[b] = u * u + u + u + 1
    return out


def voice(kind, dur, vol, f=440.0, f2=0.0, a=0.005, ft=None, ff=0.0, ff2=0.0, q=1.0, seed=0):
    key = (kind, dur, vol, f, f2, a, ft, ff, ff2, q, seed)
    if key in _cache:
        return _cache[key]
    n = int(dur * RATE)
    t = np.arange(n)
    if kind == "noise":
        s = NOISE[(t + seed * 7919) % RATE].copy()
    else:
        inc = (f / RATE) * ((max(20.0, f2) / f) ** (t / n) if f2 > 0 else np.ones(n))
        p = np.concatenate(([0.0], np.cumsum(inc)[:-1])) % 1.0
        if kind == "sine":
            s = np.sin(p * math.tau)
        elif kind == "square":
            s = np.where(p < 0.5, 1.0, -1.0) + _blep(p, inc) - _blep((p + 0.5) % 1.0, inc)
        elif kind == "saw":
            s = 2 * p - 1 - _blep(p, inc)
        else:
            s = 1 - 4 * np.abs(p - 0.5)
    if ft:
        # Biquad mit gleitender Grenzfrequenz; wie WebAudio: Q in dB für Tief-/Hochpass
        qq = q if ft == "band" else 10 ** (q / 20)
        fc = ff * ((ff2 / ff) ** (t / n) if ff2 > 0 else np.ones(n))
        w = math.tau * np.minimum(fc, RATE * 0.45) / RATE
        c, al = np.cos(w), np.sin(w) / (2 * qq)
        a0 = 1 + al
        if ft == "low":
            b1 = (1 - c) / a0; b0 = b1 / 2; b2 = b0
        elif ft == "high":
            b1 = -(1 + c) / a0; b0 = -b1 / 2; b2 = b0
        else:
            b0 = al / a0; b1 = np.zeros(n); b2 = -b0
        a1, a2 = -2 * c / a0, (1 - al) / a0
        y = np.zeros(n)
        x1 = x2 = y1 = y2 = 0.0
        for i in range(n):
            x = s[i]
            v = b0[i] * x + b1[i] * x1 + b2[i] * x2 - a1[i] * y1 - a2[i] * y2
            x2, x1, y2, y1 = x1, x, y1, v
            y[i] = v
        s = y
    att = int(a * RATE) if kind != "noise" else 0
    env = np.empty(n)
    if att > 0:
        env[:att] = FLOOR * (vol / FLOOR) ** (np.arange(att) / att)
    env[att:] = vol * (FLOOR / vol) ** (np.arange(n - att) / max(1, n - att))
    out = s * env
    _cache[key] = out
    return out


class Mix:
    def __init__(self, seconds):
        self.buf = np.zeros(int(seconds * RATE) + 1)

    def add(self, at, sig, bus=SFX):
        i = int(at * RATE)
        j = min(len(self.buf), i + len(sig))
        self.buf[i:j] += sig[:j - i] * bus

    def tone(self, kind, f, dur, vol, f2=0.0, delay=0.0, a=0.005, lp=0.0, lp2=0.0, q=4.0, bus=SFX):
        self.add(delay, voice(kind, dur, vol, f, f2, a, "low" if lp else None, lp, lp2, q), bus)

    def noise(self, ft, f, dur, vol, f2=0.0, q=1.0, delay=0.0, bus=SFX, seed=0):
        self.add(delay, voice("noise", dur, vol, ft=ft, ff=f, ff2=f2, q=q, seed=seed), bus)

    def arp(self, kind, base, dur, vol, gap, notes):
        for i, k in enumerate(notes):
            self.tone(kind, midi(base + k), dur, vol, delay=i * gap)


def midi(n):
    return 440 * 2 ** ((n - 69) / 12)


def write(name, sig):
    sig = np.tanh(sig * GAIN) * 0.9 * OUT_GAIN
    fade = min(len(sig), 200)
    sig[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(ROOT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((sig * 32767).astype("<i2").tobytes())


def sfx():
    def make(name, seconds, fn):
        m = Mix(seconds)
        fn(m)
        write(name, m.buf)
    make("shoot", 0.09, lambda m: m.tone("square", 1100, 0.07, 0.07, 420))
    make("enemy_shoot", 0.14, lambda m: m.tone("saw", 520, 0.12, 0.06, 180))
    make("hit", 0.07, lambda m: m.tone("square", 300, 0.05, 0.08, 160))
    make("armor", 0.07, lambda m: m.tone("tri", 1500, 0.05, 0.08, 1100))
    make("explode", 0.4, lambda m: (m.noise("low", 2600, 0.35, 0.28, 80), m.tone("sine", 200, 0.25, 0.2, 35)))
    make("explode_big", 0.95, lambda m: (m.noise("low", 1800, 0.9, 0.5, 80), m.tone("sine", 120, 0.6, 0.45, 35)))
    make("player_die", 1.45, lambda m: (m.noise("low", 3000, 1.4, 0.55, 60), m.tone("saw", 600, 1.2, 0.25, 40)))
    make("powerup", 0.3, lambda m: m.arp("square", 72, 0.09, 0.09, 0.055, (0, 4, 7, 12)))
    make("steal", 0.65, lambda m: m.tone("saw", 900, 0.6, 0.18, 120))
    make("regain", 0.36, lambda m: m.arp("tri", 76, 0.14, 0.12, 0.06, (0, 7, 12, 19)))
    make("bomb", 1.05, lambda m: (m.noise("band", 400, 0.5, 0.4, 4000, 2), m.tone("sine", 80, 1.0, 0.6, 30)))
    make("dash", 0.2, lambda m: m.noise("band", 600, 0.18, 0.18, 3000, 3))
    make("charge", 0.9, lambda m: m.tone("saw", 150, 0.85, 0.06, 900, lp=600, lp2=3000))
    make("beam", 0.55, lambda m: (m.noise("band", 900, 0.5, 0.25, q=4), m.tone("square", 90, 0.5, 0.12)))
    make("tether", 1.65, lambda m: (m.tone("sine", 220, 1.6, 0.12, 330, a=0.2), m.tone("sine", 223, 1.6, 0.12, 334, a=0.2)))
    make("wave_clear", 0.6, lambda m: m.arp("tri", 69, 0.2, 0.12, 0.09, (0, 3, 7, 10, 12)))
    make("extra_life", 0.5, lambda m: m.arp("square", 72, 0.1, 0.08, 0.07, (0, 4, 7, 12, 16, 19)))
    make("warn", 1.4, lambda m: [m.tone("square", 440, 0.35, 0.12, 330, delay=i * 0.5) for i in range(3)])
    make("overdrive", 0.55, lambda m: m.tone("saw", 200, 0.5, 0.14, 1600, lp=800, lp2=6000))
    make("select", 0.1, lambda m: m.tone("square", 880, 0.08, 0.08, 1320))


BASS = (0, 0, 12, 0, 0, 12, 7, 12)
PROG = {
    "normal": ((45, 41, 48, 43), ((0, 3, 7, 12), (0, 4, 7, 12), (0, 4, 7, 11), (0, 4, 7, 12))),
    "boss": ((45, 46, 45, 40), ((0, 3, 7, 12), (0, 4, 7, 12), (0, 3, 7, 10), (0, 4, 7, 11))),
}


def music(name, mode, tempo):
    """Eine nahtlose Schleife aus 64 Sechzehnteln (4 Takte)."""
    step = round(60 / tempo / 4 * RATE)
    n = 64 * step
    m = Mix(n / RATE + 1.2)
    roots, chords = PROG[mode]
    for s in range(64):
        at = s * step / RATE
        bar, i = (s // 16) % 4, s % 16
        root, ch = roots[bar], chords[bar]
        if i % 2 == 0:
            m.tone("saw", midi(root + BASS[i // 2]), 0.16, 0.22, lp=900, lp2=180, q=6, bus=MUSIC, delay=at)
        if i % 4 == 0:
            m.tone("sine", 150, 0.2, 0.55, 42, bus=MUSIC, delay=at)
        if i % 8 == 4:
            m.noise("high", 1400, 0.13, 0.18, bus=MUSIC, delay=at, seed=s)
        if i % 2 == 1:
            m.noise("high", 7000, 0.03, 0.06, bus=MUSIC, delay=at, seed=s)
        m.tone("tri", midi(root + 24 + ch[(s * 3) % 4]), 0.09, 0.07, bus=MUSIC, delay=at)
        if i == 0:
            m.tone("saw", midi(root + 36 + ch[1]), 0.9, 0.03, a=0.2, lp=1800, bus=MUSIC, delay=at)
    loop = m.buf[:n].copy()
    tail = m.buf[n:]
    loop[:len(tail)] += tail      # Ausklang an den Anfang falten -> nahtlos
    sig = np.tanh(loop * GAIN) * 0.9 * OUT_GAIN
    with wave.open(os.path.join(ROOT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes((sig * 32767).astype("<i2").tobytes())


# Tempo je Welle: 112 + min(Welle, 20) * 2.2 – hier in Stufen
NORMAL_TEMPI = (116, 125, 132, 141, 149, 156)
BOSS_TEMPI = (123, 134, 145, 156)

if __name__ == "__main__":
    os.makedirs(ROOT, exist_ok=True)
    sfx()
    for i, t in enumerate(NORMAL_TEMPI):
        music("music_%d" % i, "normal", t)
    for i, t in enumerate(BOSS_TEMPI):
        music("boss_%d" % i, "boss", t)
    print("Audio:", len(os.listdir(ROOT)), "Dateien")
