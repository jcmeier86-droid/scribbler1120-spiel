#!/usr/bin/env python3
"""Erzeugt die Klänge des Spiels rein rechnerisch (keine Aufnahmen, keine Fremdrechte)."""
import os
import wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "02_Game", "Audio")
os.makedirs(OUT, exist_ok=True)
rs = np.random.RandomState(1120)


def t(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, n):
    return np.convolve(x, np.ones(n) / n, "same")


def save(name, x, peak=0.7):
    fade = min(200, len(x) // 4)
    x = x.copy()
    x[-fade:] *= np.linspace(1, 0, fade)
    x = x / np.max(np.abs(x)) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def tone(freqs, sec, decay):
    s = t(sec)
    return sum(a * np.sin(2 * np.pi * f * s) * np.exp(-s * decay * (1 + i * 0.6)) for i, (f, a) in enumerate(freqs))


def bell(f, sec):
    """Kirchenglocke: Unterton, Prime, Mollterz, Quinte, Oktave und hohe Teiltöne"""
    s = t(sec)
    x = np.zeros_like(s)
    for r, a, d in ((0.5, 0.7, 0.55), (1, 0.8, 0.9), (1.19, 0.55, 1.1), (1.5, 0.3, 1.5), (2, 0.9, 1.3), (2.52, 0.3, 2.4), (3.01, 0.28, 2.8), (4.1, 0.18, 4)):
        x += a * np.sin(2 * np.pi * f * r * s + r) * np.exp(-s * d) * (1 + 0.12 * np.sin(2 * np.pi * 1.7 * r * s))
    x += lowpass(rs.randn(len(s)), 4) * np.exp(-s * 60) * 0.6
    return x


for k in (1, 2):
    s = t(0.11)
    save(f"schritt{k}", lowpass(rs.randn(len(s)), 7 + 3 * k) * np.exp(-s * 55) + 0.5 * np.sin(2 * np.pi * (120 - 15 * k) * s) * np.exp(-s * 70), 0.35)
save("feder", np.concatenate([tone([(1175, 1), (2350, 0.3)], 0.08, 14), tone([(1568, 1), (3136, 0.3)], 0.4, 9)]), 0.4)
s = t(0.35)
save("blatt", (rs.randn(len(s)) - lowpass(rs.randn(len(s)), 9)) * np.sin(np.pi * np.clip(s / 0.35, 0, 1)) ** 2 * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * s)), 0.25)
save("richtig", np.concatenate([tone([(f, 1), (2 * f, 0.35), (3 * f, 0.1)], d, 5) for f, d in ((523, 0.13), (659, 0.13), (784, 0.7))]), 0.5)
save("falsch", tone([(196, 1), (185, 0.8), (392, 0.2)], 0.35, 7), 0.4)
ring, out = bell(220, 4.5), np.zeros(int(SR * 9.5))
for i, at in enumerate((0, 1.45, 2.9, 4.35)):
    b = ring if i % 2 == 0 else bell(196, 4.5)
    a = int(at * SR)
    out[a:a + len(b)] += b[: len(out) - a]
save("glocke", out, 0.8)
