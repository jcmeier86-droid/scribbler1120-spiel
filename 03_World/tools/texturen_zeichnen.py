#!/usr/bin/env python3
"""Zeichnet die Kacheln der Spielwelt im Stil „Living Sketchbook“ (Tusche, Schraffur, Aquarell).

Aufruf:  python3 03_World/tools/texturen_zeichnen.py [name ...]
Ergebnis: 03_World/Textures/<name>.png  (alles selbst gezeichnet, keine Fotos, keine Fremdrechte)

Ein Haus-Joch ist 2,8 x 2,8 m groß = 512 x 512 Pixel. Wandkacheln zeigen zwei Joche (1024 x 512).
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Textures")
S = 2  # Überabtastung für weiche Tuschelinien
INK = (30, 30, 28)
BEAM = (52, 44, 40)            # in Adorf sind die Balken fast schwarz und die Gefache weiß (Fotos der Ortschronik)
PLASTER = (250, 247, 240)
RED = (122, 43, 48)
rng = random.Random(1120)


def noise(w, h, cells, seed):
    """Kachelbares weiches Rauschen 0..1"""
    r = np.random.RandomState(seed)
    cy = max(1, round(cells * h / w))
    g = np.tile(r.rand(cy, cells), (3, 3)).astype(np.float32)
    im = Image.fromarray((g * 255).astype(np.uint8)).resize((w * 3, h * 3), Image.BICUBIC)
    a = np.asarray(im.crop((w, h, 2 * w, 2 * h)), dtype=np.float32) / 255.0
    return a


class Sheet:
    def __init__(self, w, h, color, wash=0.12, seed=1, alpha=False):
        self.w, self.h = w, h
        self.im = Image.new("RGB", (w * S, h * S), color)
        self.d = ImageDraw.Draw(self.im)
        self.wash, self.seed = wash, seed
        self.mask = Image.new("L", (w * S, h * S), 0) if alpha else None

    def line(self, a, b, width=3, color=INK, wob=1.2, wrap=False):
        """Tuschelinie mit leichtem Zittern und wechselnder Strichstärke"""
        n = max(2, int(math.dist(a, b) / 14))
        nx, ny = b[1] - a[1], a[0] - b[0]
        ln = math.hypot(nx, ny) or 1
        nx, ny = nx / ln, ny / ln
        off, pts = 0.0, []
        for i in range(n + 1):
            t = i / n
            off = off * 0.7 + rng.uniform(-wob, wob) * 0.6
            pts.append((a[0] + (b[0] - a[0]) * t + nx * off, a[1] + (b[1] - a[1]) * t + ny * off))
        shifts = [(0, 0)]
        if wrap:
            shifts = [(x, y) for x in (-self.w, 0, self.w) for y in (-self.h, 0, self.h)]
        for sx, sy in shifts:
            for i in range(n):
                wd = max(1, width * S * rng.uniform(0.7, 1.15))
                p, q = pts[i], pts[i + 1]
                self.d.line([((p[0] + sx) * S, (p[1] + sy) * S), ((q[0] + sx) * S, (q[1] + sy) * S)], fill=color, width=round(wd))
                r = wd / 2
                cx, cy = (q[0] + sx) * S, (q[1] + sy) * S
                self.d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color)

    def poly(self, pts, fill, outline=INK, width=3, wob=1.0):
        self.d.polygon([(x * S, y * S) for x, y in pts], fill=fill)
        if outline:
            for i in range(len(pts)):
                self.line(pts[i], pts[(i + 1) % len(pts)], width, outline, wob)

    def rect(self, x, y, w, h, fill, outline=INK, width=3, wob=0.8):
        self.poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)], fill, outline, width, wob)

    def hatch(self, x, y, w, h, gap=9, color=INK, width=1.2, density=1.0):
        """Schraffur schräg in einem Rechteck"""
        k = -h
        while k < w:
            a = (x + max(k, 0), y + max(-k, 0))
            t = min(w - k, h)
            b = (x + min(k + h, w), y + t)
            if rng.random() < density and b[0] > a[0]:
                self.line(a, b, width, color, 0.5)
            k += gap * rng.uniform(0.8, 1.2)

    def beam(self, a, b, w=26, color=BEAM):
        """Balken mit Kontur, Maserung und Schattenkante"""
        nx, ny = b[1] - a[1], a[0] - b[0]
        ln = math.hypot(nx, ny) or 1
        nx, ny = nx / ln * w / 2, ny / ln * w / 2
        f = rng.uniform(0.88, 1.12)
        c = tuple(min(255, int(v * f)) for v in color)
        self.poly([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)], c, INK, 3.2)
        for f in (-0.45, 0.1, 0.5):
            if rng.random() < 0.85:
                t0, t1 = sorted((rng.uniform(0, 0.5), rng.uniform(0.5, 1)))
                p = (a[0] + (b[0] - a[0]) * t0 + nx * f, a[1] + (b[1] - a[1]) * t0 + ny * f)
                q = (a[0] + (b[0] - a[0]) * t1 + nx * f, a[1] + (b[1] - a[1]) * t1 + ny * f)
                self.line(p, q, 1.3, (38, 28, 24), 0.8)

    def save(self, name):
        im = self.im.resize((self.w, self.h), Image.LANCZOS)
        a = np.asarray(im, dtype=np.float32)
        cloud = noise(self.w, self.h, 4, self.seed) * 0.5 + noise(self.w, self.h, 11, self.seed + 1) * 0.3 + noise(self.w, self.h, 90, self.seed + 2) * 0.2
        a = a * (1 - self.wash + 2 * self.wash * cloud[..., None])
        # Pigment sammelt sich in den Senken leicht warm
        a[..., 2] *= 1 - 0.05 * (1 - cloud)
        im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
        if self.mask is not None:
            im.putalpha(self.mask.resize((self.w, self.h), Image.LANCZOS))
        os.makedirs(OUT, exist_ok=True)
        im.save(os.path.join(OUT, name + ".png"))
        print(name, im.size)


# ------------------------------------------------------------------ Bausteine
def window(s, cx, y, w=150, h=196, shutter=None, box=False):
    x = cx - w / 2
    if shutter:
        for sx in (x - 78, x + w + 10):
            s.rect(sx, y - 2, 68, h + 6, shutter, INK, 3)
            for k in range(int(h / 15)):
                s.line((sx + 9, y + 10 + k * 15), (sx + 59, y + 10 + k * 15), 1.6, tuple(int(c * 0.5) for c in shutter), 0.6)
    s.rect(x - 9, y - 9, w + 18, h + 18, (250, 247, 240), INK, 3.5)
    s.rect(x, y, w, h, (112, 134, 148), INK, 2.5)
    s.poly([(x + 3, y + 3), (x + w - 3, y + 3), (x + 3, y + h * 0.62)], (158, 178, 188), None)
    s.hatch(x + w * 0.5, y + h * 0.55, w * 0.46, h * 0.42, 10, (52, 66, 78), 1.2)
    for bx in (cx,):
        s.rect(bx - 5, y, 10, h, (250, 247, 240), INK, 1.8)
    s.rect(x, y + h * 0.36, w, 9, (250, 247, 240), INK, 1.8)
    for f in (0.68,):
        s.rect(x, y + h * f, w, 5, (250, 247, 240), INK, 1.2)
    s.rect(x - 16, y + h + 8, w + 32, 13, (214, 206, 190), INK, 2.5)
    if box:
        s.rect(x - 6, y + h - 14, w + 12, 26, (140, 92, 62), INK, 2.5)
        for k in range(26):
            px, py = x + rng.uniform(0, w), y + h - 16 - rng.uniform(0, 26)
            r = rng.uniform(6, 11)
            col = rng.choice([(62, 118, 70), (46, 98, 56), (168, 52, 54), (196, 84, 74), (222, 170, 80)])
            s.d.ellipse([(px - r) * S, (py - r) * S, (px + r) * S, (py + r) * S], fill=col, outline=INK, width=S)


def plaster_marks(s, n=26):
    for _ in range(n):
        x, y = rng.uniform(20, s.w - 60), rng.uniform(20, s.h - 40)
        s.line((x, y), (x + rng.uniform(8, 30), y + rng.uniform(-3, 6)), 1.0, (196, 190, 178), 0.8)


def frame_bays(s, bays, y0=0, sill=True):
    """Ständer, Schwelle und Rähm eines Fachwerkgeschosses"""
    for i in range(bays + 1):
        s.beam((i * 512, -10), (i * 512, 522), 30)
    s.beam((-10, 13), (s.w + 10, 13), 28)
    s.beam((-10, 499), (s.w + 10, 499), 28)


def fw_a():
    s = Sheet(1024, 512, PLASTER, 0.1, 3)
    plaster_marks(s)
    # Joch 1: Mannfigur links und rechts vom Fenster, Joch 2: Riegel und Andreaskreuz in der Brüstung
    s.beam((0, 352), (1024, 352), 22)
    s.beam((30, 486), (128, 30), 22)
    s.beam((482, 486), (384, 30), 22)
    s.beam((158, 26), (158, 486), 22)
    s.beam((354, 26), (354, 486), 22)
    s.beam((670, 26), (670, 486), 22)
    s.beam((866, 26), (866, 486), 22)
    s.beam((682, 480), (854, 362), 17)
    s.beam((854, 480), (682, 362), 17)
    s.beam((527, 180), (670, 180), 20)
    s.beam((866, 180), (1009, 180), 20)
    window(s, 256, 104, 150, 216, None, True)
    window(s, 768, 104, 150, 216)
    frame_bays(s, 2)
    s.save("fachwerk_a")


def fw_b():
    s = Sheet(1024, 512, PLASTER, 0.1, 9)
    plaster_marks(s)
    s.beam((0, 250), (1024, 250), 20)
    s.beam((26, 270), (150, 486), 22)
    s.beam((486, 270), (362, 486), 22)
    s.beam((538, 486), (662, 270), 22)
    s.beam((998, 486), (874, 270), 22)
    for x in (152, 360, 664, 872):
        s.beam((x, 26), (x, 486), 22)
    s.beam((152, 384), (360, 384), 18)
    s.beam((664, 384), (872, 384), 18)
    window(s, 256, 128, 158, 214)
    window(s, 768, 128, 158, 214, None, True)
    frame_bays(s, 2)
    s.save("fachwerk_b")


def door(s, cx, col, w=190, top=96, bottom=498):
    x = cx - w / 2
    s.rect(x - 20, top - 20, w + 40, bottom - top + 20, (196, 188, 170), INK, 3.5)
    s.rect(x, top + 56, w, bottom - top - 56, col, INK, 3.5)
    s.rect(x, top, w, 46, (112, 134, 148), INK, 2.5)
    for k in range(1, 4):
        s.line((x + w * k / 4, top), (x + w * k / 4, top + 46), 3, (250, 247, 240), 0.4)
    dark = tuple(int(c * 0.6) for c in col)
    for (px, py, pw, ph) in ((14, 76, 72, 120), (104, 76, 72, 120), (14, 216, 72, 160), (104, 216, 72, 160)):
        s.rect(x + px, top + py, pw, ph, tuple(int(c * 0.88) for c in col), dark, 2.4)
        s.hatch(x + px + 4, top + py + ph * 0.5, pw - 8, ph * 0.46, 9, dark, 1.2)
    s.d.ellipse([(x + w * 0.5 - 9) * S, (top + 204) * S, (x + w * 0.5 + 5) * S, (top + 218) * S], fill=(196, 156, 74), outline=INK, width=2 * S)


def fw_tuer():
    s = Sheet(512, 512, PLASTER, 0.1, 5)
    plaster_marks(s, 12)
    s.beam((0, 250), (512, 250), 20)
    s.beam((26, 486), (120, 270), 20)
    s.beam((486, 486), (392, 270), 20)
    s.beam((134, 26), (134, 500), 22)
    s.beam((378, 26), (378, 500), 22)
    frame_bays(s, 1)
    door(s, 256, RED)
    s.save("fachwerk_tuer")


def fw_scheune():
    """Scheunenwand: Fachwerk ohne Wohnfenster, ein Feld mit Brettern und kleiner Luke"""
    s = Sheet(1024, 512, (246, 242, 233), 0.12, 21)
    plaster_marks(s)
    for k in range(9):
        s.rect(682 + k * 20, 28, 20, 222, tuple(int(c * rng.uniform(0.88, 1.08)) for c in (150, 116, 82)), INK, 1.6)
    s.rect(730, 96, 84, 92, (58, 46, 40), INK, 3)
    s.beam((0, 256), (1024, 256), 22)
    s.beam((26, 486), (150, 272), 22)
    s.beam((486, 486), (362, 272), 22)
    s.beam((538, 30), (660, 244), 20)
    for x in (170, 342, 670, 874):
        s.beam((x, 26), (x, 486), 22)
    frame_bays(s, 2)
    s.save("fachwerk_scheune")


def scheunentor():
    s = Sheet(512, 512, PLASTER, 0.1, 23)
    s.rect(20, 30, 472, 474, (120, 88, 62), INK, 3)
    for side in (0, 1):
        x = 24 + side * 232
        for k in range(6):
            s.rect(x + k * 38.5, 34, 38.5, 466, tuple(int(c * rng.uniform(0.88, 1.1)) for c in (142, 104, 70)), INK, 1.8)
        s.beam((x + 6, 86), (x + 226, 86), 20)
        s.beam((x + 6, 440), (x + 226, 440), 20)
        s.beam((x + 12, 430) if side else (x + 220, 430), (x + 220, 96) if side else (x + 12, 96), 18)
    s.line((256, 34), (256, 500), 5)
    s.rect(238, 250, 36, 12, (60, 58, 58), INK, 2)
    frame_bays(s, 1)
    s.save("scheunentor")


def putz_a():
    """Helles Putzhaus, wie es in Adorf neben dem Fachwerk steht: glatte Wand, Sprossenfenster mit Faschen"""
    s = Sheet(1024, 512, (247, 243, 233), 0.1, 14)
    plaster_marks(s, 40)
    for cx, box in ((256, False), (768, True)):
        s.rect(cx - 92, 112, 184, 246, (226, 218, 202), (150, 138, 118), 2)
        window(s, cx, 132, 146, 210, None, box)
    s.line((0, 505), (1024, 505), 2.2, (150, 138, 118), 1)
    s.save("putz_a")


def putz_glatt():
    """Fensterlose Putzwand für Garagen, Anbauten und schmale Mauerstücke"""
    s = Sheet(1024, 512, (240, 233, 218), 0.16, 36)
    plaster_marks(s, 90)
    for x, y, w, h in ((90, 400, 150, 70), (610, 60, 120, 60), (820, 330, 140, 90)):
        s.hatch(x, y, w, h, 13, (196, 184, 160), 1.3, 0.8)
    s.line((0, 26), (1024, 26), 2.0, (176, 164, 142), 1)
    s.line((0, 470), (1024, 470), 2.0, (176, 164, 142), 1)
    s.save("putz_glatt")


def putz_tuer():
    s = Sheet(512, 512, (247, 243, 233), 0.1, 15)
    plaster_marks(s, 30)
    door(s, 256, (38, 74, 92))
    s.save("putz_tuer")


def giebel():
    s = Sheet(1024, 512, PLASTER, 0.1, 21)
    plaster_marks(s, 40)
    s.beam((0, 250), (1024, 250), 22)
    for x in (128, 256, 384, 640, 768, 896):
        s.beam((x, 262), (x, 500), 20)
    s.beam((388, 20), (388, 250), 20)
    s.beam((636, 20), (636, 250), 20)
    s.beam((256, 490), (140, 262), 20)
    s.beam((768, 490), (884, 262), 20)
    window(s, 512, 300, 130, 160)
    window(s, 512, 104, 96, 112)
    s.beam((0, 499), (1024, 499), 28)
    # Ortgang: Balken entlang der Dachschrägen
    s.beam((-10, 512), (512, -4), 34)
    s.beam((1034, 512), (512, -4), 34)
    s.save("giebel")


def bretter(s, col, y1, w=32):
    """Senkrechte Verbretterung mit Deckleisten von oben bis y1"""
    n = round(s.w / w)
    for k in range(n):
        f = rng.uniform(0.92, 1.05)
        s.rect(k * s.w / n, -6, s.w / n, y1 + 6, tuple(min(255, int(c * f)) for c in col), INK, 1.8)
        s.line((k * s.w / n + 7, 0), (k * s.w / n + 7, y1 - 4), 1.2, tuple(int(c * 0.72) for c in col), 0.5)


def ortgang(s, col=BEAM):
    s.beam((-10, 512), (512, -4), 34, col)
    s.beam((1034, 512), (512, -4), 34, col)


def giebel_bretter():
    """Weiß verbretterter Giebel wie am Haus Am Kahlenberg (Ortschronik S. 421)"""
    s = Sheet(1024, 512, PLASTER, 0.08, 23)
    bretter(s, (232, 234, 230), 492)
    window(s, 512, 300, 110, 130)
    s.beam((0, 499), (1024, 499), 26)
    ortgang(s, (226, 224, 216))
    s.save("giebel_bretter")


def giebel_dunkel():
    """Dunkel verbretterter Giebel, darunter eine Reihe Fachwerk (Ortschronik S. 67, 420)"""
    s = Sheet(1024, 512, PLASTER, 0.1, 24)
    bretter(s, (92, 74, 60), 330)
    for x in range(0, 1025, 128):
        s.beam((x, 336), (x, 500), 20)
    window(s, 512, 190, 104, 116)
    s.beam((0, 334), (1024, 334), 24)
    s.beam((0, 499), (1024, 499), 28)
    ortgang(s)
    s.save("giebel_dunkel")


def fw_gut():
    """Burggut: strenges Fachwerk mit hohen weißen Fenstern in jedem Joch (Ortschronik S. 385)"""
    s = Sheet(1024, 512, (249, 243, 228), 0.08, 25)
    plaster_marks(s, 14)
    s.beam((0, 128), (1024, 128), 18)
    s.beam((0, 392), (1024, 392), 20)
    s.beam((0, 262), (150, 262), 18)
    s.beam((362, 262), (662, 262), 18)
    s.beam((874, 262), (1024, 262), 18)
    for x in (150, 362, 662, 874):
        s.beam((x, 26), (x, 486), 22)
    for x in (256, 768):
        s.beam((x, 400), (x, 486), 18)
        window(s, x, 142, 164, 226)
    frame_bays(s, 2)
    s.save("fachwerk_gut")


def stein_fenster():
    """Postamt: Bruchsteinwand mit hellen Fenstergewänden (Ortschronik S. 370 und 372)"""
    s = Sheet(1024, 512, (128, 116, 100), 0.12, 26)
    stones(s, (188, 170, 146), 11, 60, 124, 27, 5, 1.8)
    for x in (256, 768):
        s.rect(x - 104, 84, 208, 304, (226, 214, 190), INK, 3)
        window(s, x, 112, 150, 236)
    s.save("stein_fenster")


def stein_tuer():
    s = Sheet(512, 512, (128, 116, 100), 0.12, 28)
    stones(s, (188, 170, 146), 11, 60, 124, 29, 5, 1.8)
    s.rect(124, 44, 264, 468, (226, 214, 190), INK, 3)
    door(s, 256, (58, 66, 62))
    s.save("stein_tuer")


def ziegelwand(s):
    """Dunkler Backstein im Läuferverband"""
    s.d.rectangle([0, 0, s.w * S, s.h * S], fill=(150, 124, 108))
    bw, bh = 64, 21.34
    for r in range(24):
        for k in range(-1, round(s.w / bw) + 1):
            c = rng.choice([(142, 74, 60), (128, 66, 56), (154, 84, 66), (112, 60, 54)])
            x = k * bw + (bw / 2 if r % 2 else 0)
            s.rect(x + 1.5, r * bh + 1.5, bw - 3, bh - 3, c, (74, 40, 36), 1.1, 0.5)


def backstein():
    """Altes Schulhaus: Backstein, Rundbogenstürze, helle Sohlbänke (Ortschronik S. 205 und 207)"""
    s = Sheet(1024, 512, (150, 124, 108), 0.1, 31)
    ziegelwand(s)
    for x in (256, 768):
        for k in range(12):
            q = [(x + (k + e) * 15 - 90 + (k + e - 6) * f * 3, y - 22 * math.sin(math.pi * (k + e) / 12)) for e, f, y in ((0, 0, 106), (1, 0, 106), (1, 1, 66), (0, 1, 66))]
            s.poly(q, rng.choice([(120, 62, 52), (164, 92, 72)]), (74, 40, 36), 1.3, 0.4)
        window(s, x, 116, 144, 256)
    for y in (4, 500):
        s.rect(-6, y - 4, 1036, 14, (170, 96, 76), INK, 1.8)
    s.save("backstein")


def backstein_tuer():
    s = Sheet(512, 512, (150, 124, 108), 0.1, 32)
    ziegelwand(s)
    door(s, 256, (74, 58, 48))
    s.save("backstein_tuer")


def giebel_backstein():
    s = Sheet(1024, 512, (150, 124, 108), 0.1, 33)
    ziegelwand(s)
    window(s, 440, 290, 100, 150)
    window(s, 584, 290, 100, 150)
    s.beam((250, 250), (774, 250), 20)
    s.beam((512, 10), (512, 250), 20)
    ortgang(s)
    s.save("giebel_backstein")


def giebel_hell():
    """Verputzter Giebel mit kleinem Fenster, wie bei der alten Schule (Ortschronik S. 207)"""
    s = Sheet(1024, 512, (247, 243, 233), 0.1, 34)
    plaster_marks(s, 40)
    window(s, 512, 270, 112, 150)
    s.line((0, 507), (1024, 507), 2.2, (150, 138, 118), 1)
    ortgang(s, (196, 178, 152))
    s.save("giebel_hell")


def glastor():
    """Scheunentor mit Glasfüllung und Strahlenfenster (Ortschronik S. 422)"""
    s = Sheet(1024, 1024, (246, 242, 233), 0.1, 35)
    arch(s, 20, 20, 984, 1010, BEAM, INK, 5)
    arch(s, 70, 70, 884, 960, (84, 104, 118), INK, 4)
    bar = (240, 228, 196)
    for k in range(1, 9):
        a = math.pi * k / 9
        s.line((512 + math.cos(a) * 90, 500 - math.sin(a) * 90), (512 + math.cos(a) * 436, 500 - math.sin(a) * 436), 13, bar, 0.6)
    for r in (90, 270):
        p = [(512 + math.cos(math.pi * k / 20) * r, 500 - math.sin(math.pi * k / 20) * r) for k in range(21)]
        for a, b in zip(p, p[1:]):
            s.line(a, b, 12, bar, 0.3)
    s.beam((40, 520), (984, 520), 40)
    for i in range(4):
        x = 80 + i * 218
        s.rect(x, 548, 206, 476, (96, 116, 130), INK, 3)
        s.hatch(x + 90, 780, 104, 220, 13, (52, 66, 78), 1.4)
        for f in (1 / 3, 2 / 3):
            s.line((x + 206 * f, 548), (x + 206 * f, 1020), 10, bar, 0.5)
        for f in (0.25, 0.5, 0.75):
            s.line((x, 548 + 476 * f), (x + 206, 548 + 476 * f), 10, bar, 0.5)
        s.beam((x - 6, 548), (x - 6, 1030), 20)
    s.beam((952, 548), (952, 1030), 20)
    s.save("glastor")


def schaufenster():
    """Ladenfront im Erdgeschoss: Ziegelpfeiler, große Scheiben, Markise (Ladenhäuser am Dorfplatz)"""
    s = Sheet(1024, 512, (150, 98, 78), 0.1, 41)
    for r in range(18):
        y = r * 29
        s.line((0, y), (1024, y), 1.6, (108, 66, 52), 0.6)
        for c in range(17):
            x = c * 64 + (32 if r % 2 else 0)
            s.line((x, y), (x, y + 29), 1.4, (108, 66, 52), 0.6)
    s.rect(0, 0, 1024, 74, (244, 238, 224), (150, 138, 118), 2)
    s.rect(0, 420, 1024, 92, (206, 192, 164), INK, 2)
    for x in (52, 564):
        s.rect(x, 110, 408, 300, (246, 243, 234), INK, 3)
        s.rect(x + 16, 126, 376, 268, (128, 152, 164), INK, 2)
        s.hatch(x + 210, 230, 172, 156, 13, (84, 104, 118), 1.4)
        s.rect(x + 46, 250, 120, 120, (232, 222, 196), (120, 108, 90), 2)
        s.line((x + 204, 126), (x + 204, 394), 9, (246, 243, 234), 0.4)
    for k in range(32):
        s.rect(k * 32, 60, 32, 46, (230, 214, 178) if k % 2 else (247, 243, 233), None)
    s.line((0, 60), (1024, 60), 3, INK, 0.6)
    s.line((0, 106), (1024, 106), 3, INK, 0.8)
    s.save("schaufenster")


def holzfront():
    """Senkrechte braune Holzverschalung mit weißen Fenstern (Haus an der Bredelarer Straße)"""
    s = Sheet(1024, 512, (136, 82, 48), 0.1, 42)
    for k in range(33):
        s.line((k * 32, 0), (k * 32, 512), 3.4, (78, 44, 26), 0.6)
        s.line((k * 32 + 10, 0), (k * 32 + 10, 512), 1.3, (106, 62, 36), 0.8)
    for cx in (256, 768):
        window(s, cx, 124, 150, 226)
    s.line((0, 505), (1024, 505), 3, (78, 44, 26), 0.8)
    s.save("holzfront")


def rolltor():
    """Graue Blechfassade mit roten Rolltoren, oben verglast (Feuerwehrhaus)"""
    s = Sheet(1024, 512, (128, 131, 136), 0.08, 44)
    for k in range(65):
        s.line((k * 16, 0), (k * 16, 512), 1.3, (92, 95, 100), 0.3)
    for x in (56, 568):
        s.rect(x - 14, 84, 428, 428, (92, 95, 100), INK, 3)
        s.rect(x, 98, 400, 414, (178, 42, 44), INK, 3)
        for r in range(3):
            for c in range(4):
                s.rect(x + 14 + c * 95, 108 + r * 66, 88, 56, (150, 172, 184), INK, 2)
                s.line((x + 24 + c * 95, 154 + r * 66), (x + 60 + c * 95, 116 + r * 66), 1.6, (206, 218, 224), 0.4)
        for y in (304, 372, 440):
            s.line((x, y), (x + 400, y), 2.4, (112, 26, 30), 0.5)
    s.save("rolltor")


def schiefer_fenster():
    """Dunkel verschieferte Wand mit weißen Fenstern und Blumenkästen (Gasthof an der Bredelarer Straße)"""
    s = Sheet(1024, 512, (90, 92, 98), 0.12, 45)
    slate(s, (94, 95, 101), 43, 52)
    for cx, box in ((256, True), (768, True)):
        window(s, cx, 126, 156, 214, None, box)
    s.save("schiefer_fenster")


def bretter_fenster():
    """Dunkle Holzverschalung mit schmalem Fensterband (Aufbereitung und Förderturm der Grube Christiane)"""
    s = Sheet(1024, 512, (92, 78, 68), 0.14, 46)
    for k in range(43):
        s.line((k * 24, 0), (k * 24, 512), 3.0, (44, 36, 32), 0.6)
        s.line((k * 24 + 9, 0), (k * 24 + 9, 512), 1.2, (70, 58, 50), 0.8)
    s.line((0, 262), (1024, 262), 4, (44, 36, 32), 0.8)
    for k in range(6):
        x = 44 + k * 170
        s.rect(x, 118, 86, 98, (222, 214, 198), INK, 3)
        s.rect(x + 9, 127, 68, 80, (104, 124, 136), INK, 2)
        s.line((x + 43, 127), (x + 43, 207), 4, (222, 214, 198), 0.3)
        s.line((x + 9, 166), (x + 77, 166), 4, (222, 214, 198), 0.3)
    s.save("bretter_fenster")


def putz_modern():
    """Neubau mit heller Putzwand, dunklen Fensterbändern und ockerfarbenen Feldern (Diakoniehaus)"""
    s = Sheet(1024, 512, (240, 238, 232), 0.08, 47)
    plaster_marks(s, 24)
    for x in (0, 512):
        s.rect(x + 62, 96, 390, 300, (124, 122, 124), INK, 2.5)
        s.rect(x + 300, 96, 152, 300, (226, 178, 74), INK, 2.5)
        s.rect(x + 80, 118, 204, 256, (248, 247, 243), INK, 3)
        for k in (0, 1):
            s.rect(x + 92 + k * 94, 130, 84, 232, (120, 142, 156), INK, 2)
            s.poly([(x + 94 + k * 94, 132), (x + 172 + k * 94, 132), (x + 94 + k * 94, 270)], (164, 184, 194), None)
    s.line((0, 506), (1024, 506), 2.4, (150, 146, 138), 0.8)
    s.save("putz_modern")


def putz_rotziegel():
    """Weiße Putzwand mit roten Ziegelfaschen und Stichbogen (Eckhaus Hauptstraße/Bredelarer Straße)"""
    s = Sheet(1024, 512, (248, 245, 237), 0.1, 43)
    plaster_marks(s, 40)
    red = (158, 66, 56)
    for cx in (256, 768):
        s.rect(cx - 112, 92, 224, 290, red, INK, 2)
        for y in range(92, 382, 24):
            s.line((cx - 112, y), (cx + 112, y), 1.5, (112, 42, 38), 0.5)
        window(s, cx, 128, 154, 222)
        s.rect(cx - 124, 366, 248, 18, red, INK, 2)
    s.rect(0, 0, 1024, 26, red, (112, 42, 38), 2)
    s.save("putz_rotziegel")


def giebel_putz():
    s = Sheet(1024, 512, (236, 226, 204), 0.15, 22)
    # Verschieferung, wie sie an Waldecker Giebeln üblich ist
    slate(s, (104, 110, 122), 30, 34)
    window(s, 512, 280, 130, 170)
    s.beam((-10, 512), (512, -4), 30, (214, 206, 190))
    s.beam((1034, 512), (512, -4), 30, (214, 206, 190))
    s.save("giebel_schiefer")


def slate(s, col, sw, sh):
    rows, cols = round(s.h / sh), round(s.w / sw)
    rw, rh = s.w / cols, s.h / rows
    for r in range(rows - 1, -2, -1):
        for c in range(-1, cols + 1):
            rnd = random.Random((r % rows) * 131 + (c % cols) * 7 + 5)
            f = rnd.uniform(0.82, 1.16)
            x, y = (c + 0.5 * (r % 2)) * rw, r * rh
            fill = tuple(min(255, int(v * f)) for v in col)
            s.poly([(x, y - 4), (x + rw, y - 4), (x + rw, y + rh * 0.7), (x + rw * 0.75, y + rh * 1.12), (x + rw * 0.25, y + rh * 1.12), (x, y + rh * 0.7)], fill, INK, 1.5, 0.5)


def schiefer():
    s = Sheet(512, 512, (90, 96, 108), 0.14, 31)
    slate(s, (92, 98, 111), 43, 52)
    s.save("schiefer")


def dach():
    """Rote Dachziegel (Hohlpfannen) in Reihen, 512 px = 2,4 m"""
    s = Sheet(512, 512, (120, 44, 46), 0.17, 41)
    rows, cols = 8, 11
    rw, rh = 512 / cols, 512 / rows
    for r in range(rows - 1, -2, -1):
        for c in range(-1, cols + 1):
            rnd = random.Random((r % rows) * 57 + (c % cols) * 13)
            f = rnd.uniform(0.84, 1.2)
            base = (156, 60, 54) if rnd.random() < 0.8 else (178, 84, 62)
            fill = tuple(min(255, int(v * f)) for v in base)
            x, y = c * rw, r * rh
            s.poly([(x, y - 6), (x + rw, y - 6), (x + rw, y + rh * 0.86), (x + rw * 0.72, y + rh * 1.08), (x + rw * 0.28, y + rh * 1.08), (x, y + rh * 0.86)], fill, INK, 1.7, 0.6)
            s.line((x + rw * 0.8, y + 4), (x + rw * 0.8, y + rh * 0.8), 2.2, tuple(int(v * 0.62) for v in fill), 0.6)
            if rnd.random() < 0.3:
                s.line((x + rw * 0.35, y + 8), (x + rw * 0.35, y + rh * 0.6), 2.0, tuple(min(255, int(v * 1.3)) for v in fill), 0.6)
    s.save("dachziegel")


def stones(s, base, rows, wmin, wmax, seed, round_=6, width=2.6):
    rnd = random.Random(seed)
    rh = s.h / rows
    for r in range(rows):
        cuts, x = [], 0.0
        while x < s.w - wmin:
            cuts.append(x)
            x += rnd.uniform(wmin, wmax)
        shift = rnd.uniform(0, s.w)
        for i, c in enumerate(cuts):
            x0, x1 = c + shift, (cuts[i + 1] if i + 1 < len(cuts) else s.w) + shift
            f = rnd.uniform(0.84, 1.14)
            warm = rnd.uniform(-7, 9)
            fill = (min(255, int(base[0] * f + warm)), min(255, int(base[1] * f)), min(255, int(base[2] * f - warm)))
            y0, y1 = r * rh, (r + 1) * rh
            j = [rnd.uniform(1.5, round_) for _ in range(8)]
            state = rng.getstate()
            for sx in (-s.w, 0, -2 * s.w):
                rng.setstate(state)
                s.poly([(x0 + sx + j[0] + 3, y0 + j[1]), (x1 + sx - j[2], y0 + j[3]), (x1 + sx - 1, (y0 + y1) / 2), (x1 + sx - j[4], y1 - j[5]), (x0 + sx + j[6] + 2, y1 - j[7]), (x0 + sx + 1, (y0 + y1) / 2)], fill, INK, width, 0.9)
                if f < 0.95:
                    s.hatch(x0 + sx + (x1 - x0) * 0.45, y0 + rh * 0.45, (x1 - x0) * 0.42, rh * 0.38, 8, tuple(int(v * 0.55) for v in fill), 1.1)


def pflaster():
    """Kopfsteinpflaster, 512 px = 3 m"""
    s = Sheet(512, 512, (110, 104, 94), 0.13, 51)
    stones(s, (190, 184, 170), 11, 38, 66, 8, 9, 2.0)
    s.save("pflaster")


def bruchstein():
    """Kalkstein-Mauerwerk der Kirche und der Mauern, 512 px = 3 m"""
    s = Sheet(512, 512, (142, 134, 118), 0.14, 61)
    stones(s, (214, 205, 184), 9, 62, 128, 4, 5, 1.8)
    s.save("bruchstein")


def gras():
    """Wiese mit Tuschehalmen, 512 px = 6 m"""
    s = Sheet(512, 512, (142, 164, 100), 0.2, 71)
    for _ in range(420):
        x, y = rng.uniform(0, 512), rng.uniform(0, 512)
        c = rng.choice([(112, 140, 78), (166, 184, 116), (98, 126, 72), (178, 190, 124)])
        s.line((x, y), (x + rng.uniform(-5, 5), y - rng.uniform(8, 18)), 2.6, c, 0.8, True)
    for _ in range(46):
        x, y = rng.uniform(0, 512), rng.uniform(0, 512)
        for k in (-6, 0, 6):
            s.line((x + k * 0.4, y), (x + k * 1.4, y - rng.uniform(9, 17)), 1.6, (58, 74, 44), 0.5, True)
    for _ in range(16):
        x, y = rng.uniform(10, 502), rng.uniform(10, 502)
        col = rng.choice([(250, 247, 240), (232, 196, 90)])
        s.d.ellipse([(x - 4) * S, (y - 4) * S, (x + 4) * S, (y + 4) * S], fill=col, outline=INK, width=S)
    s.save("gras")


def laub():
    """Laub aus vielen Blattbüscheln, hell genug zum Einfärben"""
    s = Sheet(512, 512, (128, 128, 128), 0.12, 81)
    for i in range(760):
        x, y = rng.uniform(0, 512), rng.uniform(0, 512)
        t = i / 760
        v = int(96 + 120 * t * rng.uniform(0.75, 1.1))
        r = rng.uniform(13, 24)
        rot = rng.uniform(0, 6.28)
        pts = []
        for k in range(10):
            rr = r * (1.0 if k % 2 else 0.68) * rng.uniform(0.85, 1.1)
            pts.append((x + math.cos(rot + k * 0.628) * rr, y + math.sin(rot + k * 0.628) * rr))
        st = rng.getstate()
        for sx in (-512, 0, 512):
            for sy in (-512, 0, 512):
                if -30 < x + sx < 542 and -30 < y + sy < 542:
                    rng.setstate(st)
                    q = [(px + sx, py + sy) for px, py in pts]
                    s.poly(q, (v, v, v), None)
                    # nur die Unterseite des Büschels mit Tusche nachziehen
                    for k in range(10):
                        if math.sin(rot + k * 0.628 + 0.3) > 0.1:
                            s.line(q[k], q[(k + 1) % 10], 1.8, (40, 44, 38), 0.4)
    s.save("laub")


def holz():
    s = Sheet(256, 256, (156, 116, 80), 0.16, 91)
    for r in range(4):
        y = r * 64
        s.line((0, y), (256, y), 3, INK, 0.8, True)
        for k in range(4):
            s.line((rng.uniform(0, 120), y + 12 + k * 13), (rng.uniform(130, 256), y + 12 + k * 13), 1.3, (100, 70, 48), 1)
    s.save("holz")


def arch(s, x, y, w, h, fill, outline=INK, width=4):
    pts = [(x, y + h)]
    for k in range(13):
        a = math.pi - math.pi * k / 12
        pts.append((x + w / 2 + math.cos(a) * w / 2, y + w / 2 - math.sin(a) * w / 2))
    pts.append((x + w, y + h))
    s.poly(pts, fill, outline, width)
    return pts


def kirche_teile():
    """Bogenfenster, Schallöffnung, Turmtür und Uhr mit freigestelltem Hintergrund"""
    def mask_arch(s, x, y, w, h):
        d = ImageDraw.Draw(s.mask)
        d.pieslice([x * S, y * S, (x + w) * S, (y + w) * S], 180, 360, fill=255)
        d.rectangle([x * S, (y + w / 2) * S, (x + w) * S, (y + h) * S], fill=255)

    s = Sheet(256, 512, (190, 182, 162), 0.1, 101, True)
    mask_arch(s, 4, 4, 248, 504)
    arch(s, 6, 6, 244, 500, (226, 218, 198))
    for k in range(9):  # Bogensteine
        a = math.pi * k / 8
        s.line((128 + math.cos(a) * 72, 128 - math.sin(a) * 72), (128 + math.cos(a) * 120, 128 - math.sin(a) * 120), 2.4)
    arch(s, 56, 56, 144, 440, (70, 86, 100))
    for k in range(1, 8):
        s.line((60, 110 + k * 50), (196, 110 + k * 50), 2.2, (30, 38, 46), 0.4)
    for x in (92, 128, 164):
        s.line((x, 74), (x, 492), 2.2, (30, 38, 46), 0.4)
    for _ in range(14):
        x, y = 92 + 36 * rng.randrange(-1, 3), 160 + 50 * rng.randrange(0, 6)
        s.rect(x + 3, y + 3, 30, 44, rng.choice([(122, 68, 62), (88, 116, 138), (176, 146, 84), (84, 112, 92)]), None)
    s.save("bogenfenster")

    s = Sheet(512, 512, (226, 218, 198), 0.1, 102, True)
    mask_arch(s, 4, 4, 504, 504)
    arch(s, 6, 6, 500, 500, (226, 218, 198))
    for x in (66, 272):
        arch(s, x, 120, 174, 372, (44, 44, 46))
        for k in range(7):
            s.line((x + 8, 220 + k * 40), (x + 166, 206 + k * 40), 5, (104, 92, 78), 0.8)
    s.rect(240, 216, 32, 270, (214, 205, 184))
    s.rect(230, 196, 52, 24, (226, 218, 198))
    s.save("schalloeffnung")

    s = Sheet(256, 512, (190, 182, 162), 0.1, 103, True)
    mask_arch(s, 4, 20, 248, 488)
    arch(s, 6, 22, 244, 484, (226, 218, 198))
    arch(s, 40, 58, 176, 448, RED)
    for x in (76, 111, 146, 181):
        s.line((x, 90), (x, 502), 2.4, (70, 22, 26), 0.6)
    for y in (200, 400):
        s.rect(48, y, 130, 13, (48, 46, 46), INK, 1.5)
    s.save("kirchentuer")

    s = Sheet(256, 256, (250, 247, 240), 0.06, 104, True)
    ImageDraw.Draw(s.mask).ellipse([6 * S, 6 * S, 250 * S, 250 * S], fill=255)
    s.d.ellipse([6 * S, 6 * S, 250 * S, 250 * S], fill=(36, 40, 50))
    s.d.ellipse([22 * S, 22 * S, 234 * S, 234 * S], fill=(250, 247, 240), outline=INK, width=3 * S)
    for k in range(12):
        a = math.pi * k / 6
        s.line((128 + math.cos(a) * 82, 128 + math.sin(a) * 82), (128 + math.cos(a) * 98, 128 + math.sin(a) * 98), 8 if k % 3 == 0 else 4)
    s.line((128, 128), (128, 52), 6)
    s.line((128, 128), (176, 156), 9)
    s.save("turmuhr")


def wasser():
    """Bach mit Tuschewellen, 512 px = 5 m"""
    s = Sheet(512, 512, (134, 166, 178), 0.16, 131)
    for _ in range(46):
        x, y, n = rng.uniform(0, 512), rng.uniform(0, 512), rng.randrange(2, 5)
        col = rng.choice([(62, 88, 104), (62, 88, 104), (226, 236, 236)])
        for k in range(n):
            s.line((x + k * 22, y), (x + k * 22 + 11, y - 6), 2.4, col, 0.5, True)
            s.line((x + k * 22 + 11, y - 6), (x + k * 22 + 22, y), 2.4, col, 0.5, True)
    s.save("wasser")


def feder():
    """Schreibfeder zum Einsammeln, freigestellt"""
    s = Sheet(256, 512, (250, 246, 234), 0.08, 111, True)
    left = [(128, 20), (84, 70), (56, 150), (58, 240), (84, 320), (118, 372)]
    right = [(138, 372), (176, 310), (196, 220), (190, 130), (166, 60)]
    m = ImageDraw.Draw(s.mask)
    m.polygon([(x * S, y * S) for x, y in left + right], fill=255)
    m.line([(128 * S, 340 * S), (122 * S, 500 * S)], fill=255, width=22 * S)
    s.d.polygon([(x * S, y * S) for x, y in [(118, 340), (140, 340), (130, 500), (114, 500)]], fill=(216, 176, 96))
    pts = left + right
    for i in range(len(pts)):
        s.line(pts[i], pts[(i + 1) % len(pts)], 7)
    for k in range(17):
        y = 60 + k * 18
        s.line((127, y + 34), (127 - 58 * math.sin(0.35 + k * 0.15), y), 2.2, (150, 60, 62), 1)
        s.line((129, y + 34), (129 + 58 * math.sin(0.35 + k * 0.15), y), 2.2, (150, 60, 62), 1)
    s.line((130, 40), (122, 496), 7, RED, 0.6)
    s.line((114, 470), (124, 500), 9)
    s.save("feder")


def tafel():
    """Schautafel des Schreiberlings (Titel kommt im Spiel dazu)"""
    s = Sheet(512, 384, (250, 246, 236), 0.07, 121)
    s.rect(4, 4, 504, 376, (122, 84, 58), INK, 5)
    s.rect(24, 24, 464, 336, (250, 246, 236), INK, 3)
    for k in range(7):
        s.line((60, 176 + k * 22), (290 if k < 6 else 210, 176 + k * 22), 3, (120, 114, 104), 1.4)
    s.rect(316, 162, 140, 160, (238, 230, 212), INK, 2.5)
    s.poly([(330, 300), (330, 250), (360, 222), (390, 250), (390, 300)], (214, 205, 184), INK, 2.5)
    s.poly([(396, 300), (396, 220), (416, 178), (436, 220), (436, 300)], (92, 98, 111), INK, 2.5)
    s.hatch(332, 254, 56, 44, 8)
    s.save("tafel")


def himmel():
    """Panorama: Papierhimmel mit Aquarellwolken, dahinter die bewaldeten Höhen um Adorf"""
    w, h = 2048, 1024
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    top, hor = np.array([128, 172, 200], np.float32), np.array([222, 230, 226], np.float32)
    t = np.clip(y / 0.5, 0, 1) ** 1.5
    a = (top * (1 - t[..., None]) + hor * t[..., None]) * np.ones((h, w, 1), np.float32)
    n = noise(w, h, 6, 201) * 0.6 + noise(w, h, 15, 202) * 0.4
    a = a * (1 - 0.35 * n[..., None]) + np.array([250, 246, 236], np.float32) * 0.35 * n[..., None]
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    r = random.Random(7)
    # Haufenwolken: flacher Bauch, gebauschter Rücken mit Tuschebögen
    for i in range(17):
        cx, cy = (i + r.uniform(0.15, 0.85)) * w / 17, r.uniform(250, 448)
        size = 0.55 + (448 - cy) / 170
        puffs, x = [], -r.uniform(50, 95) * size
        half = -x
        while x < half:
            k = 1 - abs(x / half) ** 1.6
            rad = (9 + 24 * k * r.uniform(0.75, 1.2)) * size
            puffs.append((x, -rad * 0.55 * (1 + k), rad))
            x += rad * 0.95
        for ox in (-w, 0, w):
            for px, py, rad in puffs:
                d.ellipse([cx + ox + px - rad - 2, cy + py - rad - 2, cx + ox + px + rad + 2, cy + py + rad + 2], fill=(98, 112, 120))
            for px, py, rad in puffs:
                d.ellipse([cx + ox + px - rad, cy + py - rad, cx + ox + px + rad, cy + py + rad], fill=(253, 251, 245))
            for px, py, rad in puffs[::2]:
                d.arc([cx + ox + px - rad * 0.7, cy + py - rad * 0.4, cx + ox + px + rad * 0.7, cy + py + rad * 0.8], 20, 120, fill=(176, 190, 196), width=2)
            d.line([(cx + ox - half, cy + 6), (cx + ox + half * 0.7, cy + 7)], fill=(176, 190, 196), width=2)
    for layer, (base, amp, col, ink) in enumerate((
            (488, 15, (168, 182, 176), (120, 134, 132)),
            (500, 13, (134, 156, 134), (84, 104, 86)),
            (512, 10, (112, 138, 98), (62, 82, 56)))):
        ph = [r.uniform(0, 6.28) for _ in range(5)]
        ridge = [base - amp * (0.5 * math.sin(x / w * 2 * math.pi * 3 + ph[0]) + 0.3 * math.sin(x / w * 2 * math.pi * 7 + ph[1]) + 0.2 * math.sin(x / w * 2 * math.pi * 13 + ph[2])) for x in range(w)]
        d.polygon([(0, h)] + [(x, ridge[x]) for x in range(w)] + [(w, h)], fill=col)
        x = 0
        while x < w:  # Baumkronen auf dem Kamm
            rad = r.uniform(3, 6) + layer
            yy = ridge[min(int(x), w - 1)]
            d.ellipse([x - rad, yy - rad, x + rad, yy + rad], fill=col)
            d.arc([x - rad, yy - rad, x + rad, yy + rad], 180, 360, fill=ink)
            x += rad * 1.5
        for _ in range(500):
            x = r.randrange(w)
            yy = ridge[x] + r.uniform(4, 30)
            d.line([(x, yy), (x + 3, yy - 5)], fill=ink)
    im = im.filter(ImageFilter.GaussianBlur(0.5))
    im.save(os.path.join(OUT, "himmel.png"))
    print("himmel", im.size)


KACHELN = ("fachwerk_a", "fachwerk_b", "fachwerk_scheune", "fachwerk_tuer", "scheunentor", "putz_a", "putz_tuer", "giebel", "giebel_schiefer",
           "schiefer", "dachziegel", "holz", "bruchstein", "pflaster", "wasser", "gras", "giebel_bretter", "giebel_dunkel", "fachwerk_gut", "stein_fenster", "stein_tuer",
           "backstein", "backstein_tuer", "giebel_backstein", "giebel_hell", "glastor", "putz_glatt", "schaufenster", "holzfront", "putz_rotziegel", "rolltor", "schiefer_fenster", "bretter_fenster", "putz_modern")


def kacheln():
    """Alle Kacheln untereinander in einem Bild: das Spiel liest es als Texturstapel und zeichnet damit ganze Straßenzüge
    in einem Aufruf. Reihenfolge wie Batch.KACHELN. Nach jeder Änderung an einer Kachel neu erzeugen."""
    im = Image.new("RGB", (1024, 512 * len(KACHELN)))
    for i, n in enumerate(KACHELN):
        im.paste(Image.open(os.path.join(OUT, n + ".png")).convert("RGB").resize((1024, 512), Image.LANCZOS), (0, 512 * i))
    im.save(os.path.join(OUT, "kacheln.png"))
    print("kacheln", im.size)


def _kachelrauschen(w, h, cx, cy, r):
    """Weiches Rauschen mit cx mal cy Feldern, das nahtlos wiederholt"""
    g = r.random((cy, cx))
    x, y = np.arange(w) * cx / w, np.arange(h) * cy / h
    i, j = x.astype(int), y.astype(int)
    f, k = x - i, (y - j)[:, None]
    f, k = f * f * (3 - 2 * f), k * k * (3 - 2 * k)
    a, b = g[j][:, i], g[j][:, (i + 1) % cx]
    c, d = g[(j + 1) % cy][:, i], g[(j + 1) % cy][:, (i + 1) % cx]
    return (a * (1 - f) + b * f) * (1 - k) + (c * (1 - f) + d * f) * k


def rauschen():
    """Aquarellwolken und Papierkorn als fertige Bilder, damit das Handy sie nicht je Pixel berechnen muss"""
    r = np.random.default_rng(7)
    w = _kachelrauschen(256, 256, 32, 32, r) * 0.65 + _kachelrauschen(256, 256, 99, 99, r) * 0.35
    Image.fromarray((w * 255).astype(np.uint8)).save(os.path.join(OUT, "wolken.png"))
    n = _kachelrauschen(512, 512, 179, 179, r) * 0.6 + _kachelrauschen(512, 512, 41, 41, r) * 0.4
    p = 0.82 + 0.18 * n - 0.015 * _kachelrauschen(512, 512, 10, 461, r)
    Image.fromarray((np.clip(p, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "papier.png"))
    print("wolken, papier")


ALL = {f.__name__: f for f in (fw_a, fw_b, fw_tuer, fw_scheune, scheunentor, putz_a, putz_tuer, giebel, giebel_putz, giebel_bretter, giebel_dunkel, fw_gut, stein_fenster, stein_tuer, backstein, backstein_tuer, giebel_backstein, giebel_hell, glastor, putz_glatt, schaufenster, holzfront, putz_rotziegel, rolltor, schiefer_fenster, bretter_fenster, putz_modern, schiefer, dach, pflaster, bruchstein, gras, laub, holz, kirche_teile, wasser, feder, tafel, himmel, kacheln, rauschen)}
if __name__ == "__main__":
    for key in (sys.argv[1:] or ALL):
        rng.seed(key)
        ALL[key]()
