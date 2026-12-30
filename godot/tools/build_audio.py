"""Rendert alle Klänge (audio/*.wav) und Musikschleifen (audio/*.ogg) von Nova Swarm 3D.

Aufruf: python3 tools/build_audio.py [--sfx-only | --music-only]
Benötigt numpy, scipy und soundfile.

Alles entsteht rechnerisch, es werden keine Samples verwendet:
  Klangerzeugung  bandbegrenzte Oszillatoren (PolyBLEP), Supersaw-Flächen, FM-Glocken, Rauschen
  Filter          Biquads mit gleitender Grenzfrequenz (blockweise)
  Raum            Faltungshall mit künstlicher Stereo-Impulsantwort, Ping-Pong-Echo
  Musik           16 Takte je Stück, als Ringpuffer gerechnet -> Hall und Echo laufen nahtlos über die Schleife
"""
import math
import os
import sys

import numpy as np
import soundfile as sf
from scipy.signal import fftconvolve, lfilter

RATE = 44100
TAU = math.tau
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio"))
rng = np.random.default_rng(11)
_cache = {}


def midi(n):
    return 440.0 * 2.0 ** ((n - 69) / 12.0)


def db(x):
    return 10.0 ** (x / 20.0)

# --- Oszillatoren -------------------------------------------------------------


def _blep(p, inc):
    out = np.zeros_like(p)
    a = p < inc
    u = p[a] / inc[a]
    out[a] = u + u - u * u - 1
    b = p > 1 - inc
    u = (p[b] - 1) / inc[b]
    out[b] = u * u + u + u + 1
    return out


def osc(kind, f, n, ph=0.0):
    """Oszillator; f ist eine Zahl oder ein Verlauf mit n Werten (Hz)."""
    inc = np.broadcast_to(np.asarray(f, float), (n,)) / RATE
    p = (ph + np.concatenate(([0.0], np.cumsum(inc)[:-1]))) % 1.0
    if kind == "sine":
        return np.sin(p * TAU)
    if kind == "saw":
        return 2 * p - 1 - _blep(p, inc)
    if kind == "square":
        return np.where(p < 0.5, 1.0, -1.0) + _blep(p, inc) - _blep((p + 0.5) % 1.0, inc)
    return 1 - 4 * np.abs(p - 0.5)


def noise(n):
    return rng.uniform(-1.0, 1.0, n)


def glide(f0, f1, n, curve=1.0):
    """Exponentieller Tonhöhenverlauf von f0 nach f1."""
    t = (np.arange(n) / max(1, n - 1)) ** curve
    return f0 * (f1 / f0) ** t


def decay(n, t60):
    return np.exp(-6.9 * np.arange(n) / RATE / t60)


def ar(n, a, r):
    """Hüllkurve mit linearem Ein- und Ausklang."""
    e = np.ones(n)
    na, nr = min(n, int(a * RATE)), min(n, int(r * RATE))
    if na > 0:
        e[:na] = np.linspace(0.0, 1.0, na)
    if nr > 0:
        e[n - nr:] *= np.linspace(1.0, 0.0, nr)
    return e

# --- Filter und Raum ----------------------------------------------------------


def _coefs(kind, fc, q):
    w = TAU * min(max(fc, 20.0), RATE * 0.45) / RATE
    c, al = math.cos(w), math.sin(w) / (2 * q)
    if kind == "low":
        b = ((1 - c) / 2, 1 - c, (1 - c) / 2)
    elif kind == "high":
        b = ((1 + c) / 2, -(1 + c), (1 + c) / 2)
    else:
        b = (al, 0.0, -al)
    a0 = 1 + al
    return np.array(b) / a0, np.array((1.0, -2 * c / a0, (1 - al) / a0))


def filt(x, kind, fc, q=0.707):
    b, a = _coefs(kind, fc, q)
    return lfilter(b, a, x, axis=0)


def sweep(x, kind, fc, q=0.707, block=48):
    """Filter mit gleitender Grenzfrequenz (fc: Verlauf mit len(x) Werten)."""
    out = np.empty_like(x)
    zi = np.zeros(2)
    for i in range(0, len(x), block):
        b, a = _coefs(kind, float(fc[i]), q)
        out[i:i + block], zi = lfilter(b, a, x[i:i + block], zi=zi)
    return out


def pan(x, p):
    """Mono nach Stereo, p von -1 (links) bis 1 (rechts), gleiche Leistung."""
    a = (np.asarray(p) + 1.0) * math.pi / 4
    return np.stack((x * np.cos(a), x * np.sin(a)), axis=1)


def stereo(x):
    return x if x.ndim == 2 else np.stack((x, x), axis=1)


def impulse(t60=1.8, bright=0.5, pre=0.012):
    """Künstliche Stereo-Impulsantwort: frühe Reflexionen plus dichter, dunkler werdender Nachhall."""
    key = ("ir", t60, bright, pre)
    if key in _cache:
        return _cache[key]
    n = int((t60 * 1.15 + pre) * RATE)
    r = np.random.default_rng(5)
    ir = np.zeros((n, 2))
    start = int(pre * RATE)
    tail = n - start
    for ch in range(2):
        w = r.standard_normal(tail)
        dark = filt(w, "low", 1500.0)
        t = np.arange(tail) / RATE
        ir[start:, ch] = w * np.exp(-6.9 * t / (t60 * (0.35 + 0.3 * bright))) * bright + dark * np.exp(-6.9 * t / t60) * 1.6
        for k in range(7):   # frühe Reflexionen
            at = start + int(r.uniform(0.004, 0.07) * RATE)
            ir[at, ch] += r.uniform(0.3, 0.9) * (-1) ** k * 6.0
    ir = filt(ir, "high", 180.0)
    ir /= np.sqrt((ir ** 2).sum(axis=0)).mean()
    _cache[key] = ir
    return ir


def reverb(x, wet=0.25, t60=1.6, bright=0.5):
    """Hall für einzelne Klänge (hängt den Ausklang an)."""
    x = stereo(x)
    ir = impulse(t60, bright)
    out = np.zeros((len(x) + len(ir) - 1, 2))
    out[:len(x)] = x
    for ch in range(2):
        out[:, ch] += fftconvolve(x[:, ch], ir[:, ch]) * wet
    return out


def ring_reverb(x, t60=1.8, bright=0.5):
    """Hall auf einem Ringpuffer (zyklische Faltung): der Ausklang läuft in den Schleifenanfang."""
    ir = impulse(t60, bright)
    n = len(x)
    pad = np.zeros((n, 2))
    m = min(n, len(ir))
    pad[:m] = ir[:m]
    return np.fft.irfft(np.fft.rfft(x, axis=0) * np.fft.rfft(pad, axis=0), n, axis=0)


def ring_echo(x, d, fb=0.4, taps=6):
    """Ping-Pong-Echo auf einem Ringpuffer; d in Samples."""
    out = np.zeros_like(x)
    g = 1.0
    for k in range(1, taps + 1):
        g *= fb
        y = np.roll(x, k * d, axis=0)
        out += (y[:, ::-1] if k % 2 else y) * g
    return out

# --- Instrumente (mono oder stereo, zwischengespeichert) -----------------------


def cached(fn):
    def wrap(*a):
        key = (fn.__name__,) + a
        if key not in _cache:
            _cache[key] = fn(*a)
        return _cache[key]
    return wrap


@cached
def kick(punch=1.0):
    n = int(0.34 * RATE)
    t = np.arange(n) / RATE
    f = 54.0 + 170.0 * np.exp(-t / 0.026) * punch
    s = np.sin(TAU * np.cumsum(f) / RATE) * np.exp(-t / 0.085)
    s += filt(np.random.default_rng(1).uniform(-1, 1, n), "high", 3000.0) * np.exp(-t / 0.004) * 0.35
    return np.tanh(s * 2.2) * ar(n, 0.0005, 0.03)


@cached
def snare():
    n = int(0.26 * RATE)
    t = np.arange(n) / RATE
    w = np.random.default_rng(2).uniform(-1, 1, n)
    s = filt(filt(w, "band", 1900.0, 0.8), "high", 500.0) * np.exp(-t / 0.055) * 2.4
    s += filt(w, "high", 6000.0) * np.exp(-t / 0.03) * 0.5
    s += np.sin(TAU * np.cumsum(glide(230.0, 170.0, n)) / RATE) * np.exp(-t / 0.035) * 0.7
    return np.tanh(s * 1.4)


@cached
def clap():
    n = int(0.3 * RATE)
    t = np.arange(n) / RATE
    w = filt(np.random.default_rng(3).uniform(-1, 1, n), "band", 1300.0, 1.2)
    e = np.exp(-t / 0.09) * 0.6
    for k in range(3):
        e += np.where(t >= k * 0.011, np.exp(-(t - k * 0.011) / 0.006), 0.0)
    return np.tanh(w * e * 3.0)


@cached
def hat(open_):
    n = int((0.3 if open_ else 0.06) * RATE)
    t = np.arange(n) / RATE
    # metallisch: sechs unharmonische Rechtecke plus Rauschen, hochpassgefiltert
    s = sum(osc("square", f, n) for f in (2113.0, 3175.0, 4459.0, 5279.0, 6841.0, 8093.0)) / 6.0
    s = filt(s + np.random.default_rng(4).uniform(-1, 1, n) * 0.6, "high", 7000.0)
    return s * np.exp(-t / (0.085 if open_ else 0.012))


@cached
def tom(f):
    n = int(0.3 * RATE)
    t = np.arange(n) / RATE
    return np.tanh(np.sin(TAU * np.cumsum(glide(f * 1.6, f, n, 0.3)) / RATE) * np.exp(-t / 0.09) * 1.8)


@cached
def crash():
    n = int(1.6 * RATE)
    t = np.arange(n) / RATE
    s = sum(osc("square", f, n) for f in (3011.0, 4217.0, 5381.0, 6733.0, 8501.0)) / 5.0
    s = filt(s * 0.5 + np.random.default_rng(6).uniform(-1, 1, n), "high", 4500.0)
    return s * np.exp(-t / 0.42)


@cached
def riser(dur):
    n = int(dur * RATE)
    k = np.arange(n) / n
    s = sweep(np.random.default_rng(8).uniform(-1, 1, n), "band", 400.0 * (16.0 ** k), 2.5)
    return s * k * k


@cached
def bass(note, dur, bright, drive):
    n = int(dur * RATE)
    f = midi(note)
    s = osc("saw", f, n) * 0.7 + osc("square", f * 1.003, n, 0.3) * 0.4
    t = np.arange(n) / RATE
    s = sweep(s, "low", 140.0 + 2400.0 * bright * np.exp(-t / 0.07), 2.6)
    s = np.tanh(s * drive) + osc("sine", f, n) * 0.3
    return s * ar(n, 0.003, 0.012)


@cached
def pluck(note, dur, bright):
    n = int(dur * RATE)
    f = midi(note)
    t = np.arange(n) / RATE
    l = osc("saw", f * 0.997, n, 0.1) + osc("square", f * 0.5, n) * 0.25
    r = osc("saw", f * 1.003, n, 0.6) + osc("square", f * 0.5, n) * 0.25
    fc = 420.0 + 5200.0 * bright * np.exp(-t / 0.06)
    e = np.exp(-t / (dur * 0.42)) * ar(n, 0.002, 0.01)
    return np.stack((sweep(l, "low", fc, 2.2) * e, sweep(r, "low", fc, 2.2) * e), axis=1)


@cached
def bell(note, dur):
    """FM-Glocke: Träger und Modulator im Verhältnis 1:3.5, Modulationstiefe klingt ab."""
    n = int(dur * RATE)
    f = midi(note)
    t = np.arange(n) / RATE
    mod = np.sin(TAU * f * 3.5 * t) * 2.4 * np.exp(-t / 0.12)
    s = np.sin(TAU * f * t + mod) * np.exp(-t / (dur * 0.3)) + np.sin(TAU * f * 2.0 * t) * 0.2 * np.exp(-t / 0.05)
    return s * ar(n, 0.002, 0.01)


@cached
def lead(note, dur, voice):
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    vib = 1.0 + 0.006 * np.sin(TAU * 5.6 * t) * np.clip((t - 0.1) / 0.2, 0.0, 1.0)
    f = midi(note) * vib
    if voice == 0:      # weiche Rechteck-Stimme
        s = osc("square", f, n) * 0.6 + osc("saw", f * 1.005, n, 0.4) * 0.4
        s = filt(s, "low", 3000.0, 1.2)
    elif voice == 1:    # schneidende Sägezahn-Stimme
        s = osc("saw", f, n) * 0.6 + osc("saw", f * 1.008, n, 0.5) * 0.5 + osc("saw", f * 0.5, n, 0.2) * 0.25
        s = sweep(s, "low", 1200.0 + 3600.0 * np.exp(-t / 0.25), 1.8)
    else:               # summende «Insektenstimme»: Sägezahn mit schnellem Flügelschlag-Tremolo
        s = osc("saw", f, n) * (0.65 + 0.35 * np.sin(TAU * 31.0 * t)) + osc("square", f * 2.0, n) * 0.2
        s = filt(s, "band", 1700.0, 0.9) * 2.0
    return s * ar(n, 0.008, 0.05)


def pad(notes, dur, seed):
    """Supersaw-Fläche: je Ton fünf verstimmte Sägezähne, im Stereobild verteilt."""
    n = int(dur * RATE)
    r = np.random.default_rng(seed)
    out = np.zeros((n, 2))
    for note in notes:
        for det in (-0.011, -0.005, 0.0, 0.006, 0.012):
            out += pan(osc("saw", midi(note) * (1.0 + det), n, r.uniform()), r.uniform(-0.9, 0.9))
    return out / (len(notes) * 2.2)

# --- Ausgabe ------------------------------------------------------------------


def master(x, peak_db=-1.0, drive=1.0):
    x = np.tanh(stereo(x) * drive)
    return x / max(1e-9, np.abs(x).max()) * db(peak_db)


def write_wav(name, x, level):
    """level: Spitzenpegel in dB – legt die Lautstärke des Klangs im Spiel fest."""
    x = master(x, level)
    loud = np.nonzero(np.abs(x).max(axis=1) > db(-58.0))[0]   # unhörbaren Ausklang abschneiden
    x = x[:min(len(x), loud[-1] + 600)]
    fade = min(len(x), 300)
    x[-fade:] *= np.linspace(1.0, 0.0, fade)[:, None]
    sf.write(os.path.join(ROOT, name + ".wav"), x, RATE, subtype="PCM_16")
    return x


def write_ogg(name, x):
    path = os.path.join(ROOT, name + ".ogg")
    with sf.SoundFile(path, "w", samplerate=RATE, channels=2, format="OGG", subtype="VORBIS", compression_level=0.45) as f:
        for i in range(0, len(x), 16384):   # stückweise: grosse Einzelblöcke vertragen manche libsndfile-Versionen nicht
            f.write(x[i:i + 16384])

# --- Klangeffekte --------------------------------------------------------------


def place(parts, seconds):
    """parts: Liste (Startzeit, Signal, Pegel, Panorama oder None für fertiges Stereo)."""
    out = np.zeros((int(seconds * RATE) + 1, 2))
    for at, sig, vol, p in parts:
        s = stereo(sig) if p is None else pan(sig, p)
        i = int(at * RATE)
        j = min(len(out), i + len(s))
        out[i:j] += s[:j - i] * vol
    return out


def tone(kind, f0, f1, dur, t60=None, a=0.002):
    n = int(dur * RATE)
    return osc(kind, glide(f0, f1, n), n) * decay(n, t60 or dur) * ar(n, a, 0.01)


def nz(kind, f0, f1, dur, q=1.0, t60=None):
    n = int(dur * RATE)
    return sweep(noise(n), kind, glide(f0, f1, n), q) * decay(n, t60 or dur)


def buzz(f0, f1, dur, wing):
    """Insektensummen: Sägezahn, im Takt des Flügelschlags moduliert, plus Rauschanteil."""
    n = int(dur * RATE)
    t = np.arange(n) / RATE
    f = glide(f0, f1, n)
    s = osc("saw", f, n) + osc("saw", f * 1.012, n, 0.4) * 0.7 + osc("square", f * 0.5, n) * 0.4
    s *= 0.55 + 0.45 * np.sin(TAU * wing * t)
    s += filt(noise(n), "band", 2600.0, 1.5) * 0.25 * (0.5 + 0.5 * np.sin(TAU * wing * t + 1.0))
    return sweep(s, "band", glide(f0 * 5.0, f1 * 4.0, n), 0.7)


def arp(kind, base, steps, gap, dur, wet=0.0):
    parts = []
    for i, k in enumerate(steps):
        s = bell(base + k, dur) if kind == "bell" else tone(kind, midi(base + k), midi(base + k), dur)
        parts.append((i * gap, s, 1.0, (i % 2) * 0.5 - 0.25))
    x = place(parts, len(steps) * gap + dur)
    return reverb(x, wet, 1.4, 0.7) if wet else x


def sfx():
    out = {}

    def make(name, level, x):
        out[name] = write_wav(name, x, level)

    # eigener Schuss: kurzer, heller Zapper – leise, weil er pausenlos fällt
    make("shoot", -15.0, place([
        (0.0, sweep(tone("saw", 2100, 520, 0.1, 0.06), "low", glide(7000, 1500, int(0.1 * RATE)), 1.5), 1.0, 0.0),
        (0.0, tone("square", 1050, 260, 0.08, 0.05), 0.35, 0.0),
        (0.0, nz("high", 6000, 6000, 0.02, 0.7, 0.01), 0.5, 0.0)], 0.11))
    # Giftstachel: feuchtes «Spucken»
    make("enemy_shoot", -15.0, reverb(place([
        (0.0, nz("band", 2400, 500, 0.16, 3.0, 0.09), 1.0, 0.0),
        (0.0, tone("sine", 760, 240, 0.15, 0.1), 0.6, 0.0)], 0.17), 0.12, 0.6, 0.6))
    # Treffer auf Chitin
    make("hit", -14.0, place([
        (0.0, nz("high", 3500, 3500, 0.04, 0.7, 0.02), 1.0, 0.0),
        (0.0, tone("square", 420, 190, 0.07, 0.045), 0.7, 0.0)], 0.08))
    # Abpraller am Panzer: unharmonisches metallisches «Ping»
    make("armor", -13.0, reverb(place(
        [(0.0, tone("sine", f, f * 0.995, 0.22, d), v, p) for f, d, v, p in
         ((1480, 0.2, 1.0, -0.3), (2230, 0.16, 0.7, 0.3), (3310, 0.11, 0.5, -0.1), (4930, 0.07, 0.3, 0.2))]
        + [(0.0, nz("high", 5000, 5000, 0.015, 0.7, 0.008), 0.6, 0.0)], 0.24), 0.18, 0.8, 0.9))
    # Insekt zerplatzt: kurzes ersterbendes Summen, feuchter Platscher, Druckstoss
    make("explode", -8.0, reverb(place([
        (0.0, buzz(260, 70, 0.22, 60.0) * decay(int(0.22 * RATE), 0.2), 0.55, -0.2),
        (0.0, nz("low", 3200, 140, 0.4, 1.2, 0.3), 1.0, 0.0),
        (0.01, nz("band", 900, 2600, 0.12, 4.0, 0.08), 0.5, 0.3),
        (0.0, tone("sine", 170, 42, 0.32, 0.26), 1.0, 0.0)], 0.45), 0.2, 1.0, 0.5))
    make("explode_big", -5.0, reverb(place([
        (0.0, buzz(200, 45, 0.5, 44.0) * decay(int(0.5 * RATE), 0.45), 0.5, 0.2),
        (0.0, nz("low", 2600, 70, 1.1, 1.0, 0.9), 1.0, 0.0),
        (0.05, nz("band", 500, 3200, 0.3, 3.0, 0.2), 0.4, -0.4),
        (0.0, tone("sine", 130, 30, 0.9, 0.7), 1.2, 0.0),
        (0.12, nz("low", 1400, 60, 0.9, 1.0, 0.7), 0.7, 0.5),
        (0.25, nz("high", 4000, 9000, 0.5, 0.7, 0.3) * (noise(int(0.5 * RATE)) > 0.92), 0.6, -0.3)], 1.2), 0.3, 1.8, 0.4))
    make("player_die", -4.0, reverb(place([
        (0.0, nz("low", 4000, 60, 1.5, 1.0, 1.2), 1.0, 0.0),
        (0.0, tone("saw", 660, 36, 1.3, 1.0), 0.5, -0.2),
        (0.0, tone("square", 330, 28, 1.3, 1.0), 0.35, 0.2),
        (0.0, tone("sine", 110, 26, 1.2, 0.9), 1.0, 0.0)], 1.6), 0.35, 2.2, 0.4))
    make("powerup", -10.0, arp("bell", 76, (0, 4, 7, 12, 16), 0.055, 0.32, 0.25))
    # Mantis stiehlt die Waffe: abfallendes Jaulen
    n = int(0.7 * RATE)
    wob = 1.0 + 0.06 * np.sin(TAU * 13.0 * np.arange(n) / RATE)
    make("steal", -9.0, reverb(pan(sweep(osc("saw", glide(980, 130, n) * wob, n) * decay(n, 0.6), "low", glide(4000, 500, n), 3.0), 0.0), 0.2, 1.0, 0.5))
    make("regain", -10.0, arp("bell", 72, (0, 7, 12, 16, 19, 24), 0.05, 0.36, 0.3))
    make("bomb", -3.0, reverb(place([
        (0.0, nz("band", 300, 6000, 0.45, 1.5, 0.5), 0.8, 0.0),
        (0.0, tone("sine", 95, 26, 1.3, 1.1), 1.3, 0.0),
        (0.1, nz("low", 5000, 80, 1.3, 1.0, 1.0), 1.0, 0.0),
        (0.0, tone("saw", 55, 40, 0.9, 0.8), 0.4, 0.0)], 1.5), 0.4, 2.4, 0.5))
    make("dash", -12.0, place([(0.0, nz("band", 500, 4200, 0.22, 2.5, 0.2) * ar(int(0.22 * RATE), 0.04, 0.05), 1.0, 0.0)], 0.24))
    # Moskito lädt den Stechstrahl: ansteigendes Sirren
    n = int(0.9 * RATE)
    t = np.arange(n) / RATE
    whine = osc("saw", glide(380, 1500, n) * (1.0 + 0.02 * np.sin(TAU * 27.0 * t)), n) * (0.6 + 0.4 * np.sin(TAU * 52.0 * t))
    make("charge", -13.0, pan(sweep(whine, "band", glide(900, 3800, n), 1.4) * ar(n, 0.3, 0.05) * np.linspace(0.3, 1.0, n), 0.0))
    make("beam", -9.0, reverb(place([
        (0.0, buzz(115, 100, 0.55, 74.0) * ar(int(0.55 * RATE), 0.01, 0.2), 1.0, 0.0),
        (0.0, nz("band", 3200, 1800, 0.5, 2.0, 0.5), 0.5, 0.0),
        (0.0, tone("square", 58, 52, 0.5, 0.5), 0.5, 0.0)], 0.6), 0.15, 0.8, 0.6))
    n = int(1.6 * RATE)
    t = np.arange(n) / RATE
    warble = np.stack((osc("sine", 220 + 110 * t / 1.6, n), osc("sine", 224 + 114 * t / 1.6, n)), axis=1)
    chirp = (np.sin(TAU * 9.0 * t) > 0.7)[:, None] * pan(osc("sine", 1750 + 300 * np.sin(TAU * 3 * t), n), np.sin(TAU * 1.3 * t)) * 0.3
    make("tether", -11.0, reverb((warble + chirp) * ar(n, 0.2, 0.3)[:, None], 0.3, 1.6, 0.7))
    make("wave_clear", -9.0, reverb(place(
        [(i * 0.085, pluck(69 + k, 0.5, 1.0), 1.0, None) for i, k in enumerate((0, 4, 7, 12, 16, 19))]
        + [(0.5, pad((69, 73, 76, 81), 0.6, 3) * ar(int(0.6 * RATE), 0.05, 0.4)[:, None], 0.8, None)], 1.2), 0.35, 1.8, 0.7))
    make("extra_life", -9.0, arp("bell", 72, (0, 4, 7, 12, 7, 12, 16, 24), 0.065, 0.4, 0.3))
    make("warn", -8.0, reverb(place(
        [(i * 0.5, tone("square", 466, 440, 0.34, 0.5, 0.01) + tone("saw", 233, 220, 0.34, 0.5, 0.01), 1.0, 0.0) for i in range(3)]
        + [(i * 0.5 + 0.17, tone("square", 349, 330, 0.17, 0.4, 0.01), 0.7, 0.0) for i in range(3)], 1.5), 0.25, 1.4, 0.5))
    n = int(0.6 * RATE)
    make("overdrive", -9.0, reverb(place([
        (0.0, sweep(osc("saw", glide(180, 1400, n, 0.6), n) + osc("saw", glide(181, 1412, n, 0.6), n, 0.5), "low", glide(700, 7000, n), 2.5) * ar(n, 0.05, 0.1), 0.6, 0.0),
        (0.42, pluck(88, 0.3, 1.0) + pluck(81, 0.3, 1.0) + pluck(76, 0.3, 1.0), 0.6, None)], 0.75), 0.25, 1.2, 0.7))
    make("select", -12.0, place([(0.0, bell(84, 0.12), 1.0, 0.0), (0.03, bell(91, 0.12), 0.8, 0.0)], 0.16))
    # Anflug im Sturzflug: Summen zieht mit fallender Tonhöhe quer durchs Stereobild
    n = int(0.6 * RATE)
    k = np.arange(n) / n
    make("buzz", -16.0, pan(buzz(250, 165, 0.6, 37.0) * np.sin(math.pi * k) ** 0.7, np.linspace(-0.8, 0.8, n) * (1 if rng.uniform() < 0.5 else -1)))
    # Schrei der Königin
    n = int(1.2 * RATE)
    t = np.arange(n) / RATE
    f = np.interp(t, (0.0, 0.18, 0.7, 1.2), (700.0, 1500.0, 1250.0, 480.0)) * (1.0 + 0.05 * np.sin(TAU * 23.0 * t))
    scream = osc("saw", f, n) + osc("saw", f * 1.5, n, 0.3) * 0.6 + osc("square", f * 0.5, n) * 0.5
    scream = sweep(scream, "band", f * 1.9, 1.6) * 2.0 + sweep(noise(n), "band", f * 2.4, 3.0) * 1.2
    make("screech", -6.0, reverb(pan(np.tanh(scream * 1.8) * ar(n, 0.04, 0.5), 0.0), 0.4, 2.2, 0.6))
    # Siegesfanfare
    fan = []
    for at, chord, dur in ((0.0, (60, 64, 67), 0.36), (0.38, (60, 64, 67), 0.18), (0.57, (60, 64, 67), 0.18), (0.76, (65, 69, 72), 0.55),
                           (1.33, (67, 71, 74), 0.55), (1.9, (72, 76, 79, 84), 2.2)):
        for note in chord:
            fan.append((at, lead(note, dur, 1), 0.5, (note % 5 - 2) * 0.25))
        fan.append((at, bass(chord[0] - 24, dur, 0.8, 1.5), 0.9, 0.0))
    fan += [(1.9 + i * 0.07, bell(84 + k, 0.6), 0.5, (i % 2) - 0.5) for i, k in enumerate((0, 4, 7, 12, 16, 19, 24, 19, 16, 12, 7, 12, 16, 24))]
    fan += [(1.9, crash(), 0.5, 0.0), (0.0, kick(), 1.0, 0.0), (0.76, kick(), 1.0, 0.0), (1.33, kick(), 1.0, 0.0), (1.9, kick(), 1.0, 0.0)]
    make("victory", -3.0, reverb(place(fan, 4.3), 0.3, 2.4, 0.6))
    return out

# --- Musik --------------------------------------------------------------------

PENT = (0, 3, 5, 7, 10)
MIN = {"i": (0, (0, 3, 7)), "ii0": (2, (0, 3, 6)), "bII": (1, (0, 4, 7)), "III": (3, (0, 4, 7)), "iv": (5, (0, 3, 7)),
       "v": (7, (0, 3, 7)), "V": (7, (0, 4, 7)), "VI": (8, (0, 4, 7)), "VII": (10, (0, 4, 7)), "bVII": (10, (0, 4, 7))}
BASSLINES = {
    "off": (None, 0, 0, 0) * 4,
    "roll": (0, None, 0, 0, 12, None, 0, 0, 0, None, 0, 12, 0, None, 12, 0),
    "oct": (0, None, 12, None) * 4,
    "gallop": (0, 0, None, 0, 0, None, 0, 0, 12, 0, None, 0, 0, None, 12, 0),
    "slow": (0, None, None, None, None, None, 0, None, 0, None, None, None, None, None, None, None),
}
ARPS = {"up": (0, 1, 2, 3, 2, 1, 2, 3), "wave": (0, 2, 1, 3, 2, 1, 3, 2), "pulse": (0, 0, 3, 0, 2, 0, 3, 1), "fall": (3, 2, 1, 0, 3, 2, 0, 1)}
# Motive: (Sechzehntel im Zweitakter, Länge, Stufe der Moll-Pentatonik)
MOTIFS = (
    ((0, 3, 5), (3, 3, 4), (6, 2, 3), (8, 4, 5), (12, 2, 6), (14, 2, 7), (16, 6, 6), (22, 2, 5), (24, 8, 4)),
    ((0, 2, 7), (2, 2, 6), (4, 4, 5), (8, 2, 7), (10, 2, 8), (12, 4, 6), (16, 3, 5), (19, 3, 6), (22, 2, 7), (24, 8, 8)),
    ((0, 6, 5), (6, 2, 6), (8, 6, 7), (14, 2, 6), (16, 4, 5), (20, 4, 3), (24, 8, 4)),
    ((2, 2, 5), (4, 2, 7), (6, 2, 8), (8, 4, 7), (14, 2, 5), (16, 2, 6), (18, 2, 7), (20, 4, 9), (24, 6, 8)),
)
TRACKS = {
    # Schlüssel: Tempo, Grundton, Akkordfolge (8 Takte), Basslinie, Arpeggio, Motive, Stimme der Melodie, Helligkeit, Schlagzeug
    "title": dict(tempo=96, key=57, prog="i VI III VII i VI iv V", bass="slow", arp="up", motif=(2, 2), voice=0, bright=0.6, drums="soft"),
    "zone_0": dict(tempo=120, key=57, prog="i VI III VII i VI iv V", bass="off", arp="wave", motif=(0, 1), voice=0, bright=0.8, drums="four"),
    "zone_1": dict(tempo=126, key=50, prog="i VII VI VII i III iv V", bass="roll", arp="pulse", motif=(1, 3), voice=1, bright=0.9, drums="four"),
    "zone_2": dict(tempo=132, key=52, prog="i VI III VII iv VI V V", bass="oct", arp="up", motif=(3, 0), voice=0, bright=1.0, drums="break"),
    "zone_3": dict(tempo=138, key=54, prog="i i VI VII i i iv V", bass="roll", arp="fall", motif=(2, 1), voice=1, bright=0.85, drums="four"),
    "zone_4": dict(tempo=144, key=48, prog="i VI iv V i bII VI V", bass="gallop", arp="pulse", motif=(1, 0), voice=2, bright=1.0, drums="drive"),
    "boss_0": dict(tempo=150, key=52, prog="i bII i VII i bII iv V", bass="gallop", arp="fall", motif=(3, 1), voice=2, bright=1.0, drums="drive"),
    "boss_1": dict(tempo=160, key=49, prog="i bII i bII iv bII V V", bass="gallop", arp="pulse", motif=(1, 3), voice=2, bright=1.1, drums="drive"),
}


class Ring:
    """Stereo-Ringpuffer: was über das Ende hinausklingt, landet am Anfang (nahtlose Schleife)."""

    def __init__(self, n):
        self.n = n
        self.buf = np.zeros((n, 2))

    def add(self, at, sig, vol=1.0, p=0.0):
        s = (stereo(sig) if sig.ndim == 2 else pan(sig, p)) * vol
        i = at % self.n
        while len(s) > 0:
            m = min(len(s), self.n - i)
            self.buf[i:i + m] += s[:m]
            s = s[m:]
            i = 0


def music(name):
    tr = TRACKS[name]
    step = round(60.0 / tr["tempo"] / 4.0 * RATE)
    bar = step * 16
    n = bar * 16
    sec = step / RATE
    soft = tr["drums"] == "soft"
    drums, bassb, padb, arpb, leadb = (Ring(n) for _ in range(5))
    chords = [MIN[c] for c in tr["prog"].split()]
    key = tr["key"]
    kicks = []
    r = np.random.default_rng(sum(map(ord, name)))

    for b in range(16):
        root, iv = chords[b % 8]
        tones = [key + root + i for i in iv]
        full = b >= 8                      # zweite Hälfte: Melodie und dichteres Schlagzeug
        fill = b % 8 == 7
        for s in range(16):
            at = b * bar + s * step
            # Schlagzeug
            kick_on = s % 4 == 0 if tr["drums"] in ("four", "drive") else (s in (0, 6, 10) if tr["drums"] == "break" else s in (0, 8))
            if tr["drums"] == "drive" and s in (7, 14) and b % 2 == 1:
                kick_on = True
            if kick_on and not (fill and s >= 12):
                drums.add(at, kick(), 0.95 if not soft else 0.6)
                kicks.append(at)
            if s in (4, 12) and (b >= 4 or tr["drums"] != "four") and not soft:
                drums.add(at, snare(), 0.5)
                drums.add(at, clap(), 0.28, 0.15)
            if soft and s == 8:
                drums.add(at, clap(), 0.2, 0.1)
            if not soft or s % 2 == 0:
                vel = (0.2, 0.09, 0.15, 0.1)[s % 4] * (1.25 if full else 1.0)
                drums.add(at + int(r.uniform(-0.002, 0.002) * RATE), hat(False), vel * r.uniform(0.8, 1.1), 0.3)
            if s % 4 == 2 and (full or tr["drums"] == "drive"):
                drums.add(at, hat(True), 0.14, -0.3)
            if fill and s >= 8 and not soft:   # Wirbel zum Übergang
                if s % 2 == 0 or s >= 12:
                    drums.add(at, snare(), 0.22 + 0.03 * (s - 8))
                if s in (10, 13, 15):
                    drums.add(at, tom(150.0 - (s - 10) * 9.0), 0.4, (s - 12) * 0.2)
            # Bass
            off = BASSLINES[tr["bass"]][s]
            if off is not None:
                low = key + root - 24
                while low < 36:   # nicht tiefer als C2: darunter geben kleine Lautsprecher nichts wieder
                    low += 12
                bassb.add(at, bass(low + off, sec * (3.2 if tr["bass"] == "slow" else 0.9), tr["bright"] * (1.0 if full else 0.75), 1.6), 0.4)
            # Arpeggio (setzt nach vier Takten ein)
            if b >= 4 or soft:
                idx = ARPS[tr["arp"]][s % 8]
                note = (tones + [tones[0] + 12])[idx] + 12 + (12 if (s // 8 + b) % 2 else 0)
                vel = (1.0, 0.55, 0.75, 0.6)[s % 4]
                if soft:
                    if s % 2 == 0:
                        arpb.add(at, bell(note, 0.7), 0.16 * vel, (s % 4 - 1.5) * 0.3)
                else:
                    arpb.add(at, pluck(note, sec * 2.2, tr["bright"]), 0.26 * vel)
        # Fläche: ein Akkord je Takt, weich überblendet
        p = pad([t + 12 for t in tones] + [tones[0]], (bar + step * 2) / RATE, b)
        np_ = len(p)
        t = np.arange(np_) / RATE
        fc = 900.0 + 1500.0 * tr["bright"] * (0.5 + 0.5 * np.sin(TAU * (b * bar / RATE + t) / (bar * 4 / RATE) - 1.2))
        p = np.stack((sweep(p[:, 0], "low", fc, 1.1, 256), sweep(p[:, 1], "low", fc, 1.1, 256)), axis=1) * ar(np_, 0.12, step * 2 / RATE)[:, None]
        padb.add(b * bar, p, 0.38)
        if b % 8 == 0 and not soft:
            drums.add(b * bar, crash(), 0.22)
        if fill:
            rs = riser(bar / RATE)
            drums.add(b * bar, rs, 0.16)

    # Melodie in der zweiten Hälfte: Form A A' B A''
    for ph in range(4):
        m = MOTIFS[tr["motif"][1 if ph == 2 else 0]]
        for s, ln, deg in m:
            if ph == 1 and s >= 24:
                deg += 1
            if ph == 3 and s >= 24:
                deg = 5
            if ph == 2:
                deg += 1
            note = key + 12 + 12 * (deg // 5) + PENT[deg % 5]
            leadb.add((8 + ph * 2) * bar + s * step, lead(note, ln * sec * 0.92, tr["voice"]), 0.3)
    if soft:   # Titelmusik: Melodie leiser und auch in der ersten Hälfte als Glocken
        for ph in range(4):
            for s, ln, deg in MOTIFS[tr["motif"][0]]:
                leadb.add(ph * 2 * bar + s * step, bell(key + 24 + 12 * (deg // 5) + PENT[deg % 5], 1.2), 0.12, 0.2)

    # Pumpen: Bass und Fläche weichen der Bassdrum aus
    duck = np.ones(n)
    t = np.arange(int(0.4 * RATE)) / RATE
    curve = 1.0 - 0.75 * np.exp(-t / 0.09)
    for at in kicks:
        idx = (at + np.arange(len(curve))) % n
        duck[idx] = np.minimum(duck[idx], curve)
    padb.buf *= (0.35 + 0.65 * duck)[:, None]
    bassb.buf *= (0.25 + 0.75 * duck)[:, None]
    arpb.buf += ring_echo(arpb.buf, step * 3, 0.42, 5) * 0.45
    leadb.buf += ring_echo(leadb.buf, step * 3, 0.38, 4) * 0.4
    dry = drums.buf + bassb.buf + padb.buf + arpb.buf + leadb.buf
    send = drums.buf * 0.07 + padb.buf * 0.3 + arpb.buf * 0.35 + leadb.buf * 0.4
    mix = dry + ring_reverb(send, 2.0 if soft else 1.7, 0.55) * 0.5
    # Hochpass gegen Gleichanteil: zwei Durchläufe, der zweite ist eingeschwungen -> Schleife bleibt nahtlos
    mix = filt(np.concatenate((mix, mix)), "high", 38.0)[n:]
    # Pegel so wählen, dass nur die lautesten Spitzen (oberstes Promille) in die Sättigung laufen
    mix = master(mix / np.percentile(np.abs(mix), 99.9) * 0.85, -1.0)
    write_ogg(name, mix)
    return mix


if __name__ == "__main__":
    os.makedirs(ROOT, exist_ok=True)
    if "--music-only" not in sys.argv:
        for k, v in sfx().items():
            print("Klang  %-12s %5.2f s  Spitze %5.1f dB  RMS %5.1f dB" % (k, len(v) / RATE, 20 * math.log10(np.abs(v).max()),
                                                                           10 * math.log10((v ** 2).mean())))
    if "--sfx-only" not in sys.argv:
        for name in TRACKS:
            m = music(name)
            seam = np.abs(m[0] - m[-1]).max()
            print("Musik  %-8s %5.1f s  RMS %5.1f dB  Sprung an der Naht %.4f (grösster Sprung im Stück %.4f)" % (
                name, len(m) / RATE, 10 * math.log10((m ** 2).mean()), seam, np.abs(np.diff(m, axis=0)).max()))
