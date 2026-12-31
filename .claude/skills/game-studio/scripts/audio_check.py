#!/usr/bin/env python3
"""Messwerte für Spielklang – ersetzt das Anhören nicht, findet aber grobe Fehler.
Aufruf: audio_check.py [--loop] datei.wav|.ogg|.flac …      (braucht numpy und soundfile)
Gibt je Datei aus: Dauer, Spitzenpegel, RMS, Gleichanteil, Stereo-Korrelation, Energie je Frequenzband,
und mit --loop den Sprung an der Nahtstelle einer Schleife im Vergleich zum grössten Sprung im Stück.
Warnungen: Übersteuerung (Spitze >= 0 dBFS), Gleichanteil, fast stumme Datei, harte Schleifennaht,
Stille am Anfang (verzögert den Klang im Spiel)."""
import sys
import numpy as np
import soundfile as sf

BANDS = ((0, 60), (60, 150), (150, 500), (500, 2000), (2000, 6000), (6000, 20000))


def db(x):
    return 20 * np.log10(max(float(x), 1e-9))


def check(path, loop):
    x, sr = sf.read(path, always_2d=True, dtype="float64")
    n, ch = x.shape
    mono = x.mean(axis=1)
    peak = np.abs(x).max()
    rms = np.sqrt((x ** 2).mean())
    dc = abs(mono.mean())
    corr = float(np.corrcoef(x[:, 0], x[:, 1])[0, 1]) if ch > 1 and x[:, 0].std() > 0 and x[:, 1].std() > 0 else 1.0
    spec = np.abs(np.fft.rfft(mono * np.hanning(n))) ** 2
    freq = np.fft.rfftfreq(n, 1 / sr)
    total = spec.sum() or 1.0
    bands = [10 * np.log10(max(spec[(freq >= lo) & (freq < hi)].sum() / total, 1e-12)) for lo, hi in BANDS]
    lead = int(np.argmax(np.abs(mono) > 0.003)) / sr if peak > 0.003 else n / sr
    warn = []
    if peak >= 0.999:
        warn.append("Übersteuerung")
    if dc > 0.01:
        warn.append(f"Gleichanteil {dc:.3f}")
    if db(rms) < -40:
        warn.append("sehr leise")
    if lead > 0.03 and not loop:
        warn.append(f"{lead * 1000:.0f} ms Stille am Anfang")
    line = (f"{path}: {n / sr:6.2f} s  {ch}ch {sr} Hz  Spitze {db(peak):6.1f} dB  RMS {db(rms):6.1f} dB  "
            f"L/R {corr:4.2f}  Bänder " + " ".join(f"{b:5.1f}" for b in bands))
    if loop:
        seam = np.abs(x[0] - x[-1]).max()
        inner = np.abs(np.diff(x, axis=0)).max()
        line += f"  Naht {seam:.3f} / innen {inner:.3f}"
        if seam > max(0.05, 0.5 * inner):
            warn.append("harte Schleifennaht")
    print(line + ("   WARNUNG: " + ", ".join(warn) if warn else ""))
    return bool(warn)


def main():
    args = [a for a in sys.argv[1:] if a != "--loop"]
    loop = "--loop" in sys.argv
    if not args:
        print(__doc__)
        sys.exit(2)
    print("Bänder (dB relativ zur Gesamtenergie): " + " ".join(f"{lo}-{hi}" for lo, hi in BANDS) + " Hz")
    bad = sum(check(p, loop) for p in args)
    print(f"{len(args)} Dateien, {bad} mit Warnung")


main()
