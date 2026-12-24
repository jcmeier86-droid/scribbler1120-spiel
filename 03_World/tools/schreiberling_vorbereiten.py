#!/usr/bin/env python3
"""Bereitet den Schreiberling aus dem Charakterbogen fürs Spiel auf:
Rückansicht sauber freistellen und vergrößern, Kopf für die Sprechblase ausschneiden."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
REF = os.path.join(ROOT, "01_Character/Schreiberling/Reference")
OUT = os.path.join(ROOT, "02_Game/UI/bilder")
os.makedirs(OUT, exist_ok=True)

im = Image.open(os.path.join(REF, "rueckansicht_freigestellt.png")).convert("RGBA")
rgb = im.convert("RGB")
# weiße Reste zwischen den Beinen entfernen
key = (255, 0, 255)
for start in ((100, 500), (100, 470), (99, 450)):
    if min(rgb.getpixel(start)) > 200:
        ImageDraw.floodfill(rgb, start, key, thresh=60)
a = np.asarray(im.getchannel("A")).copy()
hit = Image.fromarray(((np.asarray(rgb) == key).all(axis=2) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(3))
a[np.asarray(hit) > 0] = 0
# Bodenstriche unter den Schuhen weglassen, damit die Füße sich bewegen können
m = Image.new("L", im.size, 0)
d = ImageDraw.Draw(m)
d.rectangle([0, 0, im.width, 480], fill=255)
left = [(285, 0), (298, 130), (262, 240), (240, 340), (242, 402), (280, 412), (430, 408), (445, 380), (440, 290), (468, 280), (466, 150), (440, 60), (445, 0)]
right = [(570, 0), (555, 140), (535, 150), (518, 270), (518, 318), (560, 330), (640, 328), (690, 295), (790, 262), (810, 210), (797, 158), (760, 138), (735, 148), (697, 88), (695, 0)]
for p in (left, right):
    d.polygon([(x / 5, 480 + y / 5) for x, y in p], fill=255)
a = np.minimum(a, np.asarray(m))
im.putalpha(Image.fromarray(a))
# Farbe unter die Kante ziehen, dann vergrößern
k = 3
col = im.convert("RGB")
solid = Image.new("RGB", im.size, (30, 30, 28))
solid.paste(col, mask=Image.fromarray(((a > 200) * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)))  # heller Saum wird Tusche
big = solid.resize((im.width * k, im.height * k), Image.LANCZOS).filter(ImageFilter.UnsharpMask(2, 90, 2))
al = Image.fromarray(a).resize(big.size, Image.BICUBIC).filter(ImageFilter.GaussianBlur(1.6))
al = al.point(lambda v: max(0, min(255, int((v - 128) * 3 + 128))))
big.putalpha(al)
big = big.crop((0, 0, big.width, round(562.5 * k)))
big.save(os.path.join(OUT, "schreiberling_rueck.png"))

bogen = Image.open(os.path.join(REF, "charakterbogen.png")).convert("RGB")
s = bogen.crop((672, 1184, 794, 1306)).resize((366, 366), Image.LANCZOS)
c = Image.new("L", (366 * 2, 366 * 2), 0)
ImageDraw.Draw(c).ellipse([10, 10, 722, 722], fill=255)
s.putalpha(c.resize((366, 366), Image.LANCZOS))
s.save(os.path.join(OUT, "schreiberling_kopf.png"))
print(big.size)
